/*
 * MIOS32 Terminal: command line version of the MIOS Terminal of MIOS Studio
 * See README.md for details
 *
 * Modes:
 *   interactive (default): type commands, the output of the core is printed
 *   --server:  keeps the MIDI ports open and serves --send clients via a
 *              local socket (low latency for scripts and AI assistants)
 *   --send:    sends commands via the server and prints the replies
 *
 * ==========================================================================
 *
 *  Copyright (C) 2009 Thorsten Klose (tk@midibox.org)
 *  Licensed for personal non-commercial use only.
 *  All other rights reserved.
 *
 * ==========================================================================
 */

/////////////////////////////////////////////////////////////////////////////
// Include files
/////////////////////////////////////////////////////////////////////////////

#include <portmidi.h>
#include <porttime.h>
#include <stdlib.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <ctype.h>
#include <errno.h>
#ifndef _WIN32
#include <strings.h>
#include <getopt.h>
#include <unistd.h>
#include <signal.h>
#include <pthread.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/un.h>
#define HAS_SERVER 1
#else
#include <getopt_long.h>
#define strcasecmp _stricmp
#define strncasecmp _strnicmp
#define HAS_SERVER 0
#endif


/////////////////////////////////////////////////////////////////////////////
// Local definitions
/////////////////////////////////////////////////////////////////////////////

typedef uint8_t u8;

// MIOS32 SysEx: F0 00 00 7E 32 <device-id> 0D <0x00: input string, 0x40: output string> ... F7
#define MIDI_SYSEX_DEBUG    0x0d
#define DEBUG_INPUT_STRING  0x00
#define DEBUG_OUTPUT_STRING 0x40

#define STRING_MAX 1024 // max. length of a command or of an output line

// the core prints a line starting with this marker at the end of a reply
// (optional, used by the --end option, e.g. "#end ok" or "#end error <reason>")
#define END_MARKER "#end"

// marks the end of a reply in the protocol between server and client
#define STATUS_MARKER "@@mios32_terminal "

static const u8 midi_sysex_header[5] = { 0xf0, 0x00, 0x00, 0x7e, 0x32 };


/////////////////////////////////////////////////////////////////////////////
// Local variables
/////////////////////////////////////////////////////////////////////////////

static PmStream *midi_out;
static PmStream *midi_in;
static volatile int midi_in_open;

static u8 sysex_device_id;
static int verbose;

#if HAS_SERVER
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

// lines received while a command of a client is active (FIFO)
typedef struct line_s {
  struct line_s *next;
  char text[];
} line_t;
static line_t *queue_head, *queue_tail;
static int capture;
static const char *socket_path_cleanup;
#endif


/////////////////////////////////////////////////////////////////////////////
// Help functions
/////////////////////////////////////////////////////////////////////////////

static void lock_output(void)
{
#if HAS_SERVER
  pthread_mutex_lock(&lock);
#endif
}

static void unlock_output(void)
{
#if HAS_SERVER
  pthread_mutex_unlock(&lock);
#endif
}

static int is_number(const char *s)
{
  if( !*s )
    return 0;
  for(; *s; ++s)
    if( !isdigit((unsigned char)*s) )
      return 0;
  return 1;
}

static int contains_nocase(const char *haystack, const char *needle)
{
  size_t n = strlen(needle);
  for(; *haystack; ++haystack)
    if( strncasecmp(haystack, needle, n) == 0 )
      return 1;
  return 0;
}

static void list_ports(FILE *f, int inputs, int outputs)
{
  int i;
  for(i = 0; i < Pm_CountDevices(); ++i) {
    const PmDeviceInfo *info = Pm_GetDeviceInfo(i);
    if( (info->input && inputs) || (info->output && outputs) )
      fprintf(f, "[%2d] %-3s %s\n", i, info->input ? "IN" : "OUT", info->name);
  }
}

// a port number, or the name of a port (exact, else a unique part of it, case ignored)
static int find_port(const char *spec, int is_input)
{
  int i, found = -1, matches = 0;

  if( is_number(spec) ) {
    const PmDeviceInfo *info;
    i = atoi(spec);
    info = Pm_GetDeviceInfo(i);
    if( info && (is_input ? info->input : info->output) )
      return i;
    fprintf(stderr, "ERROR: %d is no MIDI %s port\n", i, is_input ? "IN" : "OUT");
    return -1;
  }

  for(i = 0; i < Pm_CountDevices(); ++i) {
    const PmDeviceInfo *info = Pm_GetDeviceInfo(i);
    if( !(is_input ? info->input : info->output) )
      continue;
    if( strcasecmp(info->name, spec) == 0 )
      return i;
    if( contains_nocase(info->name, spec) ) {
      found = i;
      ++matches;
    }
  }

  if( matches == 1 )
    return found;
  fprintf(stderr, "ERROR: %s MIDI %s port matches '%s'; the ports:\n",
          matches ? "more than one" : "no", is_input ? "IN" : "OUT", spec);
  list_ports(stderr, is_input, !is_input);
  return -1;
}

// read a number from the keyboard (interactive port selection)
static int get_number(const char *prompt)
{
  char line[STRING_MAX];
  for(;;) {
    printf("%s", prompt);
    fflush(stdout);
    if( !fgets(line, sizeof(line), stdin) )
      exit(1);
    line[strcspn(line, " \t\r\n")] = 0;
    if( is_number(line) )
      return atoi(line);
  }
}


/////////////////////////////////////////////////////////////////////////////
// A line of the core has been received (called in the receive thread)
/////////////////////////////////////////////////////////////////////////////
static void line_received(const char *text, PtTimestamp timestamp)
{
  lock_output();

  printf("[%u.%03u] %s\n", (unsigned)timestamp / 1000, (unsigned)timestamp % 1000, text);
  fflush(stdout);

#if HAS_SERVER
  if( capture ) {
    size_t len = strlen(text);
    line_t *l = malloc(sizeof(line_t) + len + 1);
    if( l ) {
      l->next = NULL;
      memcpy(l->text, text, len + 1);
      if( queue_tail )
        queue_tail->next = l;
      else
        queue_head = l;
      queue_tail = l;
    }
  }
#endif

  unlock_output();
}


/////////////////////////////////////////////////////////////////////////////
// SysEx parser: collects the debug messages of the core; a message can
// contain several lines
/////////////////////////////////////////////////////////////////////////////
static void sysex_byte(u8 b, PtTimestamp timestamp)
{
  static int ctr;         // received bytes of the current SysEx message, 0: none
  static int active;      // header matched, collecting a debug message
  static char str[STRING_MAX];
  static int str_ix;

  if( b >= 0xf8 ) // realtime messages can be inserted anywhere
    return;

  if( b == 0xf0 ) {
    ctr = 1;
    active = 0;
    str_ix = 0;
    return;
  }

  if( ctr == 0 )
    return; // not in a SysEx message

  if( b >= 0x80 ) { // F7 or any other status: end of message
    if( b == 0xf7 && active && str_ix > 0 && str[0] == DEBUG_OUTPUT_STRING ) {
      // split into lines; a trailing line break doesn't produce an empty line
      char *p = &str[1];
      str[str_ix] = 0;
      while( *p ) {
        char *nl = strpbrk(p, "\r\n");
        if( !nl ) {
          line_received(p, timestamp);
          break;
        }
        {
          char c = *nl;
          *nl = 0;
          line_received(p, timestamp);
          p = nl + 1;
          if( c == '\r' && *p == '\n' )
            ++p;
        }
      }
    }
    ctr = 0;
    active = 0;
    return;
  }

  if( ctr < (int)sizeof(midi_sysex_header) ) {
    if( b != midi_sysex_header[ctr] ) {
      ctr = 0;
      return;
    }
  } else if( ctr == sizeof(midi_sysex_header) ) {
    if( b != sysex_device_id ) {
      ctr = 0;
      return;
    }
  } else if( ctr == sizeof(midi_sysex_header) + 1 ) {
    if( b != MIDI_SYSEX_DEBUG ) {
      ctr = 0;
      return;
    }
    active = 1;
  } else if( str_ix < STRING_MAX - 1 ) {
    str[str_ix++] = b;
  }
  ++ctr;
}


/////////////////////////////////////////////////////////////////////////////
// Called periodically by PortTime (own thread): reads the MIDI input
/////////////////////////////////////////////////////////////////////////////
static void receive_poll(PtTimestamp timestamp, void *userData)
{
  PmEvent event;
  int count;
  (void)userData;

  if( !midi_in_open )
    return;

  while( (count = Pm_Read(midi_in, &event, 1)) ) {
    if( count == 1 ) {
      int i;
      if( verbose )
        fprintf(stderr, "[MIDI_IN] %08X\n", (unsigned)event.message);
      for(i = 0; i < 4; ++i)
        sysex_byte((event.message >> (8 * i)) & 0xff, timestamp);
    } else {
      lock_output();
      fprintf(stderr, "ERROR: %s\n", Pm_GetErrorText(count));
      unlock_output();
      break;
    }
  }
}


/////////////////////////////////////////////////////////////////////////////
// Sends a command to the core (the core executes it with the line break)
/////////////////////////////////////////////////////////////////////////////
static void send_command(const char *cmd)
{
  unsigned char msg[STRING_MAX + 20];
  unsigned char *p = msg;
  int i;

  for(i = 0; i < (int)sizeof(midi_sysex_header); ++i)
    *p++ = midi_sysex_header[i];
  *p++ = sysex_device_id;
  *p++ = MIDI_SYSEX_DEBUG;
  *p++ = DEBUG_INPUT_STRING;
  for(i = 0; cmd[i] && i < STRING_MAX - 1; ++i)
    *p++ = cmd[i] & 0x7f; // the MIDI protocol must not be violated
  *p++ = '\n';
  *p++ = 0xf7;

  Pm_WriteSysEx(midi_out, 0, msg);
}


/////////////////////////////////////////////////////////////////////////////
// Opens the MIDI ports
/////////////////////////////////////////////////////////////////////////////
static int open_ports(int in_port, int out_port)
{
  PmError status;

  // it's recommended to start the timer before PortMidi
  Pt_Start(1, receive_poll, NULL);

  status = Pm_OpenInput(&midi_in, in_port, NULL, 4096, NULL, NULL);
  if( status ) {
    fprintf(stderr, "ERROR: MIDI IN: %s\n", Pm_GetErrorText(status));
    return -1;
  }
  // only SysEx is relevant; e.g. the notes and the clock of a sequencer aren't
  Pm_SetFilter(midi_in, PM_FILT_ACTIVE | PM_FILT_CLOCK | PM_FILT_PLAY | PM_FILT_TICK |
               PM_FILT_NOTE | PM_FILT_AFTERTOUCH | PM_FILT_PROGRAM | PM_FILT_CONTROL |
               PM_FILT_PITCHBEND | PM_FILT_SYSTEMCOMMON);
  midi_in_open = 1;

  status = Pm_OpenOutput(&midi_out, out_port, NULL, 0, NULL, NULL, 0);
  if( status ) {
    fprintf(stderr, "ERROR: MIDI OUT: %s\n", Pm_GetErrorText(status));
    return -1;
  }

  printf("MIDI IN  '%s' opened.\n", Pm_GetDeviceInfo(in_port)->name);
  printf("MIDI OUT '%s' opened.\n", Pm_GetDeviceInfo(out_port)->name);
  return 0;
}

static void close_ports(void)
{
  midi_in_open = 0;
  Pt_Stop();
  Pm_Close(midi_out);
  Pm_Close(midi_in);
  Pm_Terminate();
}


/////////////////////////////////////////////////////////////////////////////
// Interactive terminal: each line of the keyboard is sent to the core
/////////////////////////////////////////////////////////////////////////////
static void interactive(void)
{
  char line[STRING_MAX];

  printf("MIOS Terminal is running! (end with Ctrl-D)\n");
  fflush(stdout);
  while( fgets(line, sizeof(line), stdin) ) {
    line[strcspn(line, "\r\n")] = 0;
    send_command(line);
  }
}


#if HAS_SERVER
/////////////////////////////////////////////////////////////////////////////
// Server and client
/////////////////////////////////////////////////////////////////////////////

// default: in /tmp, not in $TMPDIR, which can differ between the processes of a user
static const char *default_socket_path(void)
{
  static char path[sizeof(((struct sockaddr_un *)0)->sun_path)];
  const char *env = getenv("MIOS32_TERMINAL_SOCKET");
  if( env && *env )
    return env;
  snprintf(path, sizeof(path), "/tmp/mios32_terminal-%u.sock", (unsigned)getuid());
  return path;
}

static int socket_address(struct sockaddr_un *addr, const char *path)
{
  memset(addr, 0, sizeof(*addr));
  addr->sun_family = AF_UNIX;
  if( strlen(path) >= sizeof(addr->sun_path) ) {
    fprintf(stderr, "ERROR: socket path too long: %s\n", path);
    return -1;
  }
  strcpy(addr->sun_path, path);
  return 0;
}

static int socket_connect(const char *path)
{
  struct sockaddr_un addr;
  int fd;
  if( socket_address(&addr, path) < 0 )
    return -1;
  if( (fd = socket(AF_UNIX, SOCK_STREAM, 0)) < 0 )
    return -1;
  if( connect(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0 ) {
    close(fd);
    return -1;
  }
  return fd;
}

// a socket as two streams (a stream for both directions would need fseek in between)
static int socket_streams(int fd, FILE **in, FILE **out)
{
  int fd2 = dup(fd);
  *in = fdopen(fd, "r");
  *out = fd2 >= 0 ? fdopen(fd2, "w") : NULL;
  if( *in && *out )
    return 0;
  if( *in ) fclose(*in); else close(fd);
  if( *out ) fclose(*out); else if( fd2 >= 0 ) close(fd2);
  return -1;
}

static long now_ms(void)
{
  struct timeval tv;
  gettimeofday(&tv, NULL);
  return tv.tv_sec * 1000L + tv.tv_usec / 1000;
}

static void server_exit(int sig)
{
  (void)sig;
  if( socket_path_cleanup )
    unlink(socket_path_cleanup);
  _exit(0);
}

// executes one request of a client:
//   <e|-> <timeout_ms> <idle_ms> <command>
// e: the reply ends with the "#end" line of the core, else after idle_ms
// without output. The reply: the lines of the core, then
// STATUS_MARKER <ok|error|idle|timeout>
static void server_request(FILE *out, char *request)
{
  char *mode = strtok(request, " ");
  char *timeout_str = strtok(NULL, " ");
  char *idle_str = strtok(NULL, " ");
  char *cmd = strtok(NULL, "");
  int wait_end, timeout, idle;
  long start, last = 0;
  const char *status = NULL;

  if( !mode || !timeout_str || !idle_str ) {
    fprintf(out, STATUS_MARKER "error\n");
    fflush(out);
    return;
  }
  wait_end = mode[0] == 'e';
  timeout = atoi(timeout_str);
  idle = atoi(idle_str);
  if( !cmd )
    cmd = "";

  pthread_mutex_lock(&lock);
  while( queue_head ) {
    line_t *l = queue_head;
    queue_head = l->next;
    free(l);
  }
  queue_tail = NULL;
  capture = 1;
  printf("> %s\n", cmd);
  fflush(stdout);
  pthread_mutex_unlock(&lock);

  send_command(cmd);
  start = now_ms();

  while( !status ) {
    line_t *l;
    long t;

    pthread_mutex_lock(&lock);
    l = queue_head;
    if( l ) {
      queue_head = l->next;
      if( !queue_head )
        queue_tail = NULL;
    }
    pthread_mutex_unlock(&lock);

    t = now_ms();
    if( l ) {
      fprintf(out, "%s\n", l->text);
      last = t;
      if( wait_end && strncmp(l->text, END_MARKER, strlen(END_MARKER)) == 0 ) {
        const char *s = l->text + strlen(END_MARKER);
        while( *s == ' ' )
          ++s;
        status = strncmp(s, "error", 5) == 0 ? "error" : "ok";
      }
      free(l);
      continue;
    }

    if( wait_end || !last ) {
      if( t - start >= timeout )
        status = (wait_end || last) ? "timeout" : "idle"; // idle: no output at all
    } else if( t - last >= idle ) {
      status = "idle";
    }
    if( !status ) {
      fflush(out);
      usleep(1000);
    }
  }

  pthread_mutex_lock(&lock);
  capture = 0;
  pthread_mutex_unlock(&lock);

  fprintf(out, STATUS_MARKER "%s\n", status);
  fflush(out);
}

static int server(const char *path)
{
  struct sockaddr_un addr;
  int fd;

  if( socket_address(&addr, path) < 0 )
    return 1;

  // another server running? else remove a stale socket
  if( (fd = socket_connect(path)) >= 0 ) {
    close(fd);
    fprintf(stderr, "ERROR: a server is already running on %s\n", path);
    return 1;
  }
  unlink(path);

  if( (fd = socket(AF_UNIX, SOCK_STREAM, 0)) < 0 ||
      bind(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0 ||
      listen(fd, 4) < 0 ) {
    fprintf(stderr, "ERROR: socket %s: %s\n", path, strerror(errno));
    return 1;
  }
  chmod(path, 0600); // only for this user

  socket_path_cleanup = path;
  signal(SIGINT, server_exit);
  signal(SIGTERM, server_exit);
  signal(SIGHUP, server_exit);
  signal(SIGPIPE, SIG_IGN); // a client that disconnects mustn't end the server

  printf("MIOS Terminal server is running on %s (end with Ctrl-C)\n", path);
  fflush(stdout);

  for(;;) {
    char request[STRING_MAX + 64];
    FILE *in, *out;
    int cfd = accept(fd, NULL, NULL);
    if( cfd < 0 ) {
      if( errno == EINTR )
        continue;
      fprintf(stderr, "ERROR: accept: %s\n", strerror(errno));
      return 1;
    }
    // one client at a time: the requests of other clients wait
    if( socket_streams(cfd, &in, &out) < 0 )
      continue;
    while( fgets(request, sizeof(request), in) ) {
      request[strcspn(request, "\r\n")] = 0;
      server_request(out, request);
    }
    fclose(in);
    fclose(out);
  }
}

// sends the commands via the server; returns the exit code
static int client(const char *path, char **cmds, int num_cmds, int wait_end, int timeout, int idle)
{
  char line[STRING_MAX + 64];
  char reply[STRING_MAX + 64];
  FILE *in, *out;
  int fd, i = 0, rc = 0;

  if( (fd = socket_connect(path)) < 0 ) {
    fprintf(stderr, "ERROR: no MIOS Terminal server running on %s\n"
            "Start it with: mios32_terminal --server --in <port> --out <port>\n", path);
    return 3;
  }
  if( socket_streams(fd, &in, &out) < 0 ) {
    fprintf(stderr, "ERROR: %s\n", strerror(errno));
    return 3;
  }
  signal(SIGPIPE, SIG_IGN);

  for(;;) {
    const char *cmd, *status = NULL;
    if( num_cmds ) {
      if( i >= num_cmds )
        break;
      cmd = cmds[i++];
    } else {
      // commands from stdin, one per line; empty lines and comments (#) are skipped
      if( !fgets(line, sizeof(line), stdin) )
        break;
      line[strcspn(line, "\r\n")] = 0;
      if( line[0] == 0 || line[0] == '#' )
        continue;
      cmd = line;
    }
    if( strlen(cmd) >= STRING_MAX || strpbrk(cmd, "\r\n") ) {
      fprintf(stderr, "ERROR: command too long or with a line break: %.40s...\n", cmd);
      rc = 1;
      break;
    }

    fprintf(out, "%c %d %d %s\n", wait_end ? 'e' : '-', timeout, idle, cmd);
    fflush(out);

    while( fgets(reply, sizeof(reply), in) ) {
      if( strncmp(reply, STATUS_MARKER, strlen(STATUS_MARKER)) == 0 ) {
        status = reply + strlen(STATUS_MARKER);
        break;
      }
      fputs(reply, stdout);
    }
    fflush(stdout);

    if( !status ) {
      fprintf(stderr, "ERROR: connection to the server lost\n");
      rc = 3;
      break;
    }
    if( strncmp(status, "error", 5) == 0 ) {
      rc = 1; // the core reported an error: the remaining commands aren't sent
      break;
    }
    if( strncmp(status, "timeout", 7) == 0 ) {
      fprintf(stderr, "ERROR: no reply of the core within %d ms: %s\n", timeout, cmd);
      rc = 2;
      break;
    }
  }

  fclose(in);
  fclose(out);
  return rc;
}
#endif


/////////////////////////////////////////////////////////////////////////////
// main
/////////////////////////////////////////////////////////////////////////////

static int usage(const char *program_name, int rc)
{
  printf("SYNTAX: %s [options]\n"
         "\n"
         "Modes:\n"
         "  (none)            interactive terminal\n"
         "  --list            list the MIDI ports\n"
#if HAS_SERVER
         "  --server          keep the MIDI ports open and serve --send clients;\n"
         "                    prints everything the core sends\n"
         "  --send [<cmd>...] send the commands (else one per line of stdin) via\n"
         "                    the server, print the replies of the core\n"
#endif
         "\n"
         "Options:\n"
         "  --in <port>       MIDI IN: number or (part of the) name, see --list\n"
         "  --out <port>      MIDI OUT: number or (part of the) name\n"
         "  --device_id <id>  SysEx device ID of the core (0..127, default 0)\n"
#if HAS_SERVER
         "  --socket <path>   socket of the server (default $MIOS32_TERMINAL_SOCKET,\n"
         "                    else /tmp/mios32_terminal-<uid>.sock)\n"
         "  --end             --send: a reply ends with the line \"" END_MARKER " ok\" or\n"
         "                    \"" END_MARKER " error <reason>\" of the core\n"
         "  --timeout <ms>    --send: max. wait for the first line, with --end for\n"
         "                    the " END_MARKER " line (default 2000)\n"
         "  --idle <ms>       --send: without --end a reply ends after <ms>\n"
         "                    without output (default 300)\n"
#endif
         "  --verbose         print the received MIDI events (stderr)\n"
#if HAS_SERVER
         "\n"
         "Exit codes of --send: 0 ok, 1 the core reported an error (" END_MARKER " error),\n"
         "2 timeout, 3 no server\n"
#endif
         , program_name);
  return rc;
}

int main(int argc, char *argv[])
{
  enum { MODE_INTERACTIVE, MODE_LIST, MODE_SERVER, MODE_SEND } mode = MODE_INTERACTIVE;
  const char *opt_in = NULL, *opt_out = NULL;
  int wait_end = 0, timeout = 2000, idle = 300;
  int in_port, out_port, ch, rc = 0;
#if HAS_SERVER
  const char *opt_socket = NULL;
#endif
  const struct option longopts[] = {
    { "in",        required_argument, NULL, 'i' },
    { "out",       required_argument, NULL, 'o' },
    { "device_id", required_argument, NULL, 'd' },
    { "list",      no_argument,       NULL, 'l' },
    { "server",    no_argument,       NULL, 'S' },
    { "send",      no_argument,       NULL, 's' },
    { "socket",    required_argument, NULL, 'k' },
    { "end",       no_argument,       NULL, 'e' },
    { "timeout",   required_argument, NULL, 't' },
    { "idle",      required_argument, NULL, 'I' },
    { "verbose",   no_argument,       NULL, 'v' },
    { "help",      no_argument,       NULL, 'h' },
    { NULL,        0,                 NULL,  0  }
  };

  while( (ch = getopt_long(argc, argv, "i:o:d:h", longopts, NULL)) != -1 ) {
    switch( ch ) {
    case 'i': opt_in = optarg; break;
    case 'o': opt_out = optarg; break;
    case 'd':
      if( !is_number(optarg) || atoi(optarg) > 127 ) {
        fprintf(stderr, "ERROR: SysEx Device ID must be between 0 and 127!\n");
        return 1;
      }
      sysex_device_id = atoi(optarg);
      break;
    case 'l': mode = MODE_LIST; break;
    case 'S': mode = MODE_SERVER; break;
    case 's': mode = MODE_SEND; break;
#if HAS_SERVER
    case 'k': opt_socket = optarg; break;
#endif
    case 'e': wait_end = 1; break;
    case 't': timeout = atoi(optarg); break;
    case 'I': idle = atoi(optarg); break;
    case 'v': ++verbose; break;
    case 'h': return usage(argv[0], 0);
    default: return usage(argv[0], 1);
    }
  }

  if( mode != MODE_SEND && optind < argc ) {
    fprintf(stderr, "ERROR: unexpected argument '%s'\n", argv[optind]);
    return usage(argv[0], 1);
  }

#if HAS_SERVER
  if( !opt_socket )
    opt_socket = default_socket_path();

  if( mode == MODE_SEND ) // no MIDI ports needed
    return client(opt_socket, &argv[optind], argc - optind, wait_end, timeout, idle);

  if( mode == MODE_SERVER ) {
    int fd = socket_connect(opt_socket);
    if( fd >= 0 ) { // before the MIDI ports are opened
      close(fd);
      fprintf(stderr, "ERROR: a server is already running on %s\n", opt_socket);
      return 1;
    }
  }
#else
  (void)wait_end; (void)timeout; (void)idle;
  if( mode == MODE_SERVER || mode == MODE_SEND ) {
    fprintf(stderr, "ERROR: --server and --send aren't available under Windows\n");
    return 1;
  }
#endif

  Pm_Initialize();

  if( mode == MODE_LIST ) {
    list_ports(stdout, 1, 1);
    Pm_Terminate();
    return 0;
  }

  if( mode == MODE_SERVER && (!opt_in || !opt_out) ) {
    fprintf(stderr, "ERROR: --server needs --in and --out, the ports:\n");
    list_ports(stderr, 1, 1);
    Pm_Terminate();
    return 1;
  }

  if( opt_in ) {
    if( (in_port = find_port(opt_in, 1)) < 0 )
      return 1;
  } else {
    list_ports(stdout, 1, 0);
    in_port = get_number("Type input number: ");
  }

  if( opt_out ) {
    if( (out_port = find_port(opt_out, 0)) < 0 )
      return 1;
  } else {
    list_ports(stdout, 0, 1);
    out_port = get_number("Type output number: ");
  }

  if( !opt_in || !opt_out )
    printf("HINT: next time you could select the MIDI ports from the command line with: %s --in %d --out %d\n",
           argv[0], in_port, out_port);

  if( open_ports(in_port, out_port) < 0 )
    return 1;

#if HAS_SERVER
  if( mode == MODE_SERVER )
    rc = server(opt_socket);
  else
#endif
    interactive();

  close_ports();
  return rc;
}
