// $Id$
/*
 * Terminal commands "ai ..." for AI assistants, scripts and tests
 *
 * The output is machine-readable (key=value), every reply ends with the line
 * "#end ok" or "#end error <reason>" (tools/mios32_terminal --send --end).
 * Each line stays below 100 characters (limit of APP_SendDebugMessage).
 *
 * This file has three parts:
 *   1. application interface: adaption of part 2 to the application
 *   2. reusable part: remote control for tests (ai button, ai enc, ai lcd,
 *      ai stack) and help functions. Doesn't depend on MIDIbox SEQ
 *   3. commands of MIDIbox SEQ, and the parser of the "ai" command
 *
 * To use the commands in another application:
 *   - copy part 1 and 2, terminal_ai_name_t of seq_terminal_ai.h, and
 *     the functions *_AI_Init, *_AI_Tick and *_AI_Parse (rename the prefix)
 *   - adapt part 1, and add tables with the names of the buttons and encoders
 *   - call *_AI_Init from the init function of the terminal, *_AI_Tick from
 *     APP_Tick() in app.c, and *_AI_Parse for the terminal command "ai"
 *   - copy ci/tests/virtual/ai_remote.sh, and adapt it
 *
 * ==========================================================================
 *
 *  Copyright (C) 2026 Thorsten Klose (tk@midibox.org)
 *  Licensed for personal non-commercial use only.
 *  All other rights reserved.
 * 
 * ==========================================================================
 */

/////////////////////////////////////////////////////////////////////////////
// Include files
/////////////////////////////////////////////////////////////////////////////

#include <mios32.h>
#include <string.h>
#include <stdlib.h>

#include "tasks.h"
#include "app.h"
#include "seq_terminal.h"
#include "seq_terminal_ai.h"

// used by part 1 and 3
#include <seq_bpm.h>
#include "file.h"
#include "seq_core.h"
#include "seq_cc.h"
#include "seq_layer.h"
#include "seq_par.h"
#include "seq_trg.h"
#include "seq_midi_port.h"
#include "seq_midi_sysex.h"
#include "seq_pattern.h"
#include "seq_scale.h"
#include "seq_groove.h"
#include "seq_chord.h"
#include "seq_hwcfg.h"
#include "seq_file.h"
#include "seq_file_hw.h"
#include "seq_lcd.h"
#include "seq_ui.h"


/////////////////////////////////////////////////////////////////////////////
// Part 1: application interface
/////////////////////////////////////////////////////////////////////////////

// change it with each incompatible change of the commands
// The protocol is described in .claude/skills/seq-compose/SKILL.md
#define AI_PROTOCOL_VERSION 1

// buffer for output lines (min. 100 bytes). To save memory the buffer of the command line
// is used: only write into it once all parameters of the command have been parsed
#define AI_LINE_BUFFER             SEQ_TERMINAL_LineBufferGet()

// ai button: table with the names, offset which is added to the id, and the function which
// is called when a button is pressed (depressed=0) or depressed (1) - usually the DIN hook
#define AI_BUTTON_NAMES            seq_ui_button_names
#define AI_BUTTON_PIN_OFFSET       SEQ_UI_BUTTON_VIRTUAL_PIN
#define AI_BUTTON_NOTIFY(pin, depressed) APP_DIN_NotifyToggle(pin, depressed)

// ai enc: table with the names, and the function which is called for each step (incrementer: -1 or 1)
#define AI_ENC_NAMES               seq_ui_encoder_names
#define AI_ENC_NOTIFY(enc, incrementer) APP_ENC_NotifyChange(enc, incrementer)

// ai lcd: lines and columns (0 lines: no display), function which copies a line as string and
// returns 1 if the display shows it already, and a condition for further pending changes
#ifndef MBSEQV4L
# define AI_LCD_LINES              2
# define AI_LCD_COLUMNS            SEQ_LCD_LINE_LENGTH
# define AI_LCD_LINE_GET(line, str) SEQ_LCD_LineGet(line, str)
# define AI_LCD_UPDATE_PENDING     (seq_ui_display_update_req || seq_ui_display_init_req)
#else
# define AI_LCD_LINES              0
#endif

// ai stack: names (as passed to xTaskCreate) and stack sizes of the tasks
#if !defined(MIOS32_DONT_USE_OSC)
# define AI_STACK_TASK_UIP         { "uIP", UIP_TASK_STACK_SIZE },
#else
# define AI_STACK_TASK_UIP
#endif
#define AI_STACK_TASKS \
    { "MIDI_Hooks",   MIOS32_TASK_MIDI_HOOKS_STACK_SIZE }, \
    { "Hooks",        MIOS32_TASK_HOOKS_STACK_SIZE }, \
    { "MIDI",         MIDI_TASK_STACK_SIZE }, \
    { "Period1mS",    PERIOD1MS_TASK_STACK_SIZE }, \
    { "Period1mS_LP", PERIOD1MS_LOWPRIO_TASK_STACK_SIZE }, \
    AI_STACK_TASK_UIP

// returns the reason if buttons and encoders are ignored by the application, otherwise NULL
static const char *ai_ui_locked(void)
{
  if( !SEQ_FILE_HW_ConfigLocked() || seq_ui_backup_req || seq_ui_format_req )
    return "busy: buttons are disabled (startup, or files are copied)";

  if( seq_midi_sysex_remote_active_mode == SEQ_MIDI_SYSEX_REMOTE_MODE_CLIENT )
    return "not available in remote client mode";

  return NULL;
}


/////////////////////////////////////////////////////////////////////////////
// Part 2: reusable part
/////////////////////////////////////////////////////////////////////////////

#ifndef AHB_SECTION
#define AHB_SECTION
#endif

// for ai stack: same defaults as in programming_models/traditional/main.c
#ifndef MIOS32_TASK_HOOKS_STACK_SIZE
#define MIOS32_TASK_HOOKS_STACK_SIZE (configMINIMAL_STACK_SIZE*4)
#endif
#ifndef MIOS32_TASK_MIDI_HOOKS_STACK_SIZE
#define MIOS32_TASK_MIDI_HOOKS_STACK_SIZE (configMINIMAL_STACK_SIZE*4)
#endif

// request of "ai button" or "ai enc", executed by ai_remote_tick(), 0 if there is none
static volatile u32 AHB_SECTION ai_ui_req; // cleared by ai_remote_init()
#define AI_UI_REQ_PRESS    (1u << 31)
#define AI_UI_REQ_DEPRESS  (1u << 30)
#define AI_UI_REQ_ENC      (1u << 29)
// button: pin in bit 0..23; encoder: number in bit 0..15, increments + 128 in bit 16..23

/////////////////////////////////////////////////////////////////////////////
// Help functions
/////////////////////////////////////////////////////////////////////////////

// a decimal or hex value >= 0, returns -1 if invalid
static s32 get_dec(char *word)
{
  if( word == NULL )
    return -1;

  char *next;
  long l = strtol(word, &next, 0);

  if( word == next )
    return -1;

  return l; // value is valid
}

// a decimal integer with optional sign, the whole string; returns 0 or -1
static s32 ai_parse_int(const char *str, s32 *value)
{
  char *end;
  if( str == NULL || !*str )
    return -1;
  *value = strtol(str, &end, 10);
  return *end ? -1 : 0;
}

// copies max. len characters of a name, without the spaces at both ends
static char *ai_trim(char *dst, const char *src, int len)
{
  int i;
  while( len > 0 && *src == ' ' ) {
    ++src;
    --len;
  }
  for(i=0; i<len && src[i]; ++i)
    dst[i] = src[i];
  while( i > 0 && dst[i-1] == ' ' )
    --i;
  dst[i] = 0;
  return dst;
}

// a name of a table of fixed-size strings, returns the index or -1
static s32 ai_find_name(const char *names, int stride, int num, const char *word)
{
  int i;
  for(i=0; i<num; ++i)
    if( strcmp(&names[i*stride], word) == 0 )
      return i;
  return -1;
}

// the id of a button or encoder, returns -1 if the name isn't in the table (upper or lower case)
static s32 ai_name_parse(const terminal_ai_name_t *t, const char *name)
{
  for(; t->name != NULL; ++t) {
    int len = strlen(t->name);
    s32 offset = -1;

    if( strncasecmp(name, t->name, len) != 0 )
      continue;

    const char *suffix = &name[len];
    if( t->num == 1 ) {
      if( suffix[0] == 0 )
	offset = 0;
    } else if( t->num & 0x80 ) { // letter
      if( suffix[0] && suffix[1] == 0 )
	offset = (suffix[0] & 0xdf) - 'A';
    } else if( suffix[0] >= '1' && suffix[0] <= '9' ) { // number
      char *next;
      offset = strtol(suffix, &next, 10) - 1;
      if( *next )
	offset = -1;
    }

    if( offset >= 0 && offset < (t->num & 0x7f) )
      return t->id + offset;
  }

  return -1; // not found
}

// prints the names of a table, several per line, e.g. "gp1..16 track1..4 par_layer_a..c"
static void ai_name_list(void *_output_function, const terminal_ai_name_t *t)
{
  void (*out)(char *format, ...) = _output_function;
  char *line = AI_LINE_BUFFER;
  int len = 0;

  for(; t->name != NULL; ++t) {
    len += sprintf(&line[len], "%s%s", len ? " " : "", t->name);
    if( t->num & 0x80 )
      len += sprintf(&line[len], "a..%c", 'a' + (t->num & 0x7f) - 1);
    else if( t->num > 1 )
      len += sprintf(&line[len], "1..%d", t->num);

    if( len > 60 ) {
      out("%s", line);
      len = 0;
    }
  }
  if( len )
    out("%s", line);
}


/////////////////////////////////////////////////////////////////////////////
// Remote control for tests: ai button, ai enc, ai lcd, ai stack
/////////////////////////////////////////////////////////////////////////////

static void ai_remote_init(void)
{
  ai_ui_req = 0;
}


// has to be called each mS from APP_Tick(), i.e. from the task which also handles the buttons
// and encoders (TASK_Hooks): so the functions run in the same task and in the same way as if
// the control element is used
static void ai_remote_tick(void)
{
  u32 req = ai_ui_req;

  if( !req )
    return; // nothing to do

  if( req & AI_UI_REQ_ENC ) {
    int inc = (int)((req >> 16) & 0xff) - 128;
    for(; inc > 0; --inc)
      AI_ENC_NOTIFY(req & 0xffff, 1);
    for(; inc < 0; ++inc)
      AI_ENC_NOTIFY(req & 0xffff, -1);
  } else {
    if( req & AI_UI_REQ_PRESS )
      AI_BUTTON_NOTIFY(req & 0xffffff, 0);
    if( req & AI_UI_REQ_DEPRESS )
      AI_BUTTON_NOTIFY(req & 0xffffff, 1);
  }

  ai_ui_req = 0; // done
}


// passes a request to ai_remote_tick() and waits until it is executed.
// Not longer than 500 mS, because no MIDI events are received meanwhile
// cmd, name, arg: the command as entered, displayed in the answer (arg can be NULL)
static s32 ai_ui_request(void *_output_function, u32 req, const char *cmd, const char *name, const char *arg)
{
  void (*out)(char *format, ...) = _output_function;
  const char *locked = ai_ui_locked();
  int i;

  if( ai_ui_req ) {
    out("#end error busy: the previous button or encoder function is still running");
    return -1;
  }

  if( locked != NULL ) {
    out("#end error %s", locked);
    return -1;
  }

  ai_ui_req = req;
  for(i=0; i<500 && ai_ui_req; ++i)
    vTaskDelay(1 / portTICK_RATE_MS);

  out("done=%d ai %s %s%s%s", ai_ui_req ? 0 : 1, cmd, name, arg ? " " : "", arg ? arg : "");
  out("#end ok");
  return 0;
}


// ai button [<name> [press|depress]]
static s32 ai_button(void *_output_function, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  char *separators = " \t";
  char *name = strtok_r(NULL, separators, brkt);
  char *arg = strtok_r(NULL, separators, brkt);
  u32 req = AI_UI_REQ_PRESS | AI_UI_REQ_DEPRESS;

  if( name == NULL ) {
    ai_name_list(out, AI_BUTTON_NAMES);
    out("#end ok");
    return 0;
  }

  s32 id = ai_name_parse(AI_BUTTON_NAMES, name);
  if( id < 0 ) {
    out("#end error unknown button '%s' (ai button lists the names)", name);
    return -1;
  }

  if( arg ) {
    if( strcasecmp(arg, "press") == 0 )
      req = AI_UI_REQ_PRESS;
    else if( strcasecmp(arg, "depress") == 0 )
      req = AI_UI_REQ_DEPRESS;
    else {
      out("#end error expected press or depress, or nothing for both");
      return -1;
    }
  }

  return ai_ui_request(out, req | (AI_BUTTON_PIN_OFFSET + id), "button", name, arg);
}


// ai enc [<name> <increment>]
static s32 ai_enc(void *_output_function, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  char *separators = " \t";
  char *name = strtok_r(NULL, separators, brkt);
  char *arg = strtok_r(NULL, separators, brkt);

  if( name == NULL ) {
    ai_name_list(out, AI_ENC_NAMES);
    out("#end ok");
    return 0;
  }

  s32 id = ai_name_parse(AI_ENC_NAMES, name);
  if( id < 0 ) {
    out("#end error unknown encoder '%s' (ai enc lists the names)", name);
    return -1;
  }

  s32 inc;
  if( arg == NULL || ai_parse_int(arg, &inc) < 0 || inc == 0 || inc < -64 || inc > 64 ) {
    out("#end error increment: expected -64..-1 or 1..64");
    return -1;
  }

  return ai_ui_request(out, AI_UI_REQ_ENC | ((inc + 128) << 16) | id, "enc", name, arg);
}


// ai lcd
static s32 ai_lcd(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

#if AI_LCD_LINES
  char *line = AI_LINE_BUFFER;
  int i, y;

  // wait until requested changes are displayed, not longer than 200 mS
  int stable = 0;
  for(i=0; i<200 && stable<3; ++i) {
    u8 updated = !AI_LCD_UPDATE_PENDING;
    for(y=0; y<AI_LCD_LINES; ++y)
      if( AI_LCD_LINE_GET(y, line) < 1 )
	updated = 0;
    stable = updated ? (stable+1) : 0;
    if( stable < 3 )
      vTaskDelay(1 / portTICK_RATE_MS);
  }

  for(y=0; y<AI_LCD_LINES; ++y) {
    AI_LCD_LINE_GET(y, line);
    out("lcd%d=|%s|", y+1, line);
  }
  out("#end ok");
  return 0;
#else
  out("#end error no display");
  return -1;
#endif
}


// ai stack
static s32 ai_stack(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

#if !defined(MIOS32_FAMILY_EMULATION)
  static const struct {
    const char *name;
    u16 size;
  } tasks[] = { AI_STACK_TASKS };
  int i;

  for(i=0; i<sizeof(tasks)/sizeof(tasks[0]); ++i) {
    TaskHandle_t task = xTaskGetHandle(tasks[i].name);
    if( task != NULL ) {
      int size = (tasks[i].size / 4) * 4;
      int unused = 4 * uxTaskGetStackHighWaterMark(task);
      out("task=%s size=%d used=%d free=%d", tasks[i].name, size, size - unused, unused);
    }
  }
  out("heap size=%d free=%d min_free=%d", MIOS32_HEAP_SIZE,
      (int)xPortGetFreeHeapSize(), (int)xPortGetMinimumEverFreeHeapSize());
  out("#end ok");
  return 0;
#else
  out("#end error not supported in emulation");
  return -1;
#endif
}


// lines for "ai help"
static void ai_remote_help(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

  out("  ai button [<name> [press|depress]]: press a button, for tests; no name: list");
  out("  ai enc [<name> <-64..64>]: turn an encoder, for tests; no name: list");
#if AI_LCD_LINES
  out("  ai lcd: content of the display");
#endif
  out("  ai stack: highest stack use of the tasks and free heap");
}


// executes a command of this part and writes the result into *status
// returns 0 if it is another command
static u8 ai_remote_parse(void *_output_function, const char *cmd, char **brkt, s32 *status)
{
  if( strcmp(cmd, "button") == 0 )
    *status = ai_button(_output_function, brkt);
  else if( strcmp(cmd, "enc") == 0 )
    *status = ai_enc(_output_function, brkt);
  else if( strcmp(cmd, "lcd") == 0 )
    *status = ai_lcd(_output_function);
  else if( strcmp(cmd, "stack") == 0 )
    *status = ai_stack(_output_function);
  else
    return 0; // another command

  return 1;
}


/////////////////////////////////////////////////////////////////////////////
// Part 3: commands of MIDIbox SEQ
/////////////////////////////////////////////////////////////////////////////

static const char ai_par_type_names[SEQ_PAR_NUM_TYPES][12] = {
  "none", "note", "chord1", "velocity", "length", "cc", "pitchbend", "probability",
  "delay", "roll", "roll2", "progchange", "nth1", "nth2", "chord2", "aftertouch",
  "root", "scale", "chord3", "ctrl"
};

static const char ai_trg_type_names[SEQ_TRG_ASG_NUM][13] = {
  "gate", "accent", "roll", "glide", "skip", "random_gate", "random_value", "no_fx", "roll_gate"
};

static const char ai_event_mode_names[5][9] = { "note", "chord", "cc", "drum", "combined" };
static const char ai_play_mode_names[4][12] = { "off", "normal", "transpose", "arpeggiator" };
static const char ai_direction_names[7][16] = {
  "forward", "backward", "pingpong", "pendulum", "random_dir", "random_step", "random_dir_step"
};

// a track number 1..16, returns 0..15 or -1
static s32 ai_get_track(char *word)
{
  s32 track = get_dec(word);
  return (track >= 1 && track <= SEQ_CORE_NUM_TRACKS) ? (track - 1) : -1;
}

// a layer letter A..P, returns 0..15 or -1
static s32 ai_get_layer(char *word)
{
  if( word == NULL || word[1] != 0 )
    return -1;
  if( word[0] >= 'A' && word[0] <= 'P' )
    return word[0] - 'A';
  if( word[0] >= 'a' && word[0] <= 'p' )
    return word[0] - 'a';
  return -1;
}

// the names of the trigger types assigned to a trigger layer, e.g. "gate,accent"
static void ai_trg_layer_types(u8 track, u8 trg_layer, char *buffer, int size)
{
  unsigned long long asg = seq_cc_trk[track].trg_assignments.ALL;
  int i;

  buffer[0] = 0;
  for(i=0; i<SEQ_TRG_ASG_NUM; ++i) {
    if( ((asg >> (4*i)) & 0xf) == (trg_layer+1) &&
	strlen(buffer) + strlen(ai_trg_type_names[i]) + 2 <= size ) {
      if( buffer[0] )
	strcat(buffer, ",");
      strcat(buffer, ai_trg_type_names[i]);
    }
  }
  if( !buffer[0] )
    strcpy(buffer, "none");
}

static void ai_info_cfg(void *_output_function, u8 track);

static s32 ai_info(void *_output_function, s32 track)
{
  void (*out)(char *format, ...) = _output_function;
  seq_cc_trk_t *tcc = &seq_cc_trk[track];
  u8 drum_mode = tcc->event_mode == SEQ_EVENT_MODE_Drum;
  int bpm10 = (int)(SEQ_BPM_EffectiveGet() * 10.0 + 0.5);
  char buffer[84];
  int i;

  out("ai v%d", AI_PROTOCOL_VERSION);
  out("bpm=%d.%d running=%d selected=%d", bpm10 / 10, bpm10 % 10, SEQ_BPM_IsRunning() ? 1 : 0,
      SEQ_UI_VisibleTrackGet() + 1);
  for(i=0; i<SEQ_CORE_NUM_GROUPS; ++i) {
    seq_pattern_t p = seq_pattern[i];
    out("group=%d pattern=%d:%c%d name=%s", i+1, p.bank+1, (p.lower ? 'a' : 'A') + p.group, p.num+1,
	ai_trim(buffer, SEQ_PATTERN_NameGet(i), 20));
  }

  out("track=%d group=%d mode=%s event=%s port=%s chn=%d muted=%d",
      track+1, track/4 + 1,
      ai_play_mode_names[tcc->playmode & 3],
      ai_event_mode_names[(tcc->event_mode < 5) ? tcc->event_mode : 0],
      SEQ_MIDI_PORT_OutNameGet(SEQ_MIDI_PORT_OutIxGet(tcc->midi_port)),
      tcc->midi_chn + 1,
      (seq_core_trk_muted & (1 << track)) ? 1 : 0);
  out("steps=%d length=%d loop=%d pos=%d dir=%s",
      SEQ_PAR_NumStepsGet(track), tcc->length + 1, tcc->loop + 1, seq_core_trk[track].step + 1,
      ai_direction_names[(tcc->dir_mode < 7) ? tcc->dir_mode : 0]);
  out("step_ticks=%d triplets=%d transpose=%d octave=%d",
      (tcc->clkdiv.value + 1) * (tcc->clkdiv.TRIPLETS ? 4 : 6), tcc->clkdiv.TRIPLETS ? 1 : 0,
      (tcc->transpose_semi >= 8) ? (tcc->transpose_semi - 16) : tcc->transpose_semi,
      (tcc->transpose_oct >= 8) ? (tcc->transpose_oct - 16) : tcc->transpose_oct);
  ai_info_cfg(out, track);
  out("par_layers=%d trg_layers=%d instruments=%d",
      SEQ_PAR_NumLayersGet(track), SEQ_TRG_NumLayersGet(track), SEQ_PAR_NumInstrumentsGet(track));

  if( !drum_mode )
    out("name=%s", ai_trim(buffer, seq_core_trk[track].name, 80));

  for(i=0; i<SEQ_PAR_NumLayersGet(track); ++i) {
    seq_par_layer_type_t type = SEQ_PAR_AssignmentGet(track, i);
    const char *name = (type < SEQ_PAR_NUM_TYPES) ? ai_par_type_names[type] : "none";
    if( !drum_mode && type == SEQ_PAR_Type_CC ) {
      u8 cc = tcc->lay_const[1*16 + i];
      if( cc >= 0x80 )
	out("par %c=%s cc=off", 'A'+i, name);
      else
	out("par %c=%s cc=%d", 'A'+i, name, cc);
    } else {
      out("par %c=%s", 'A'+i, name);
    }
  }

  for(i=0; i<SEQ_TRG_NumLayersGet(track); ++i) {
    ai_trg_layer_types(track, i, buffer, sizeof(buffer));
    out("trg %c=%s", 'A'+i, buffer);
  }

  if( drum_mode ) {
    for(i=0; i<SEQ_PAR_NumInstrumentsGet(track); ++i) {
      out("inst=%d note=%d vel=%d vel_accent=%d name=%s", i+1,
	  tcc->lay_const[0*16 + i], tcc->lay_const[1*16 + i], tcc->lay_const[2*16 + i],
	  ai_trim(buffer, &seq_core_trk[track].name[5*i], 5));
    }
  }

  out("#end ok");
  return 0;
}

static const char ai_root_names[13][5] = {
  "keyb", "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"
};

// Nth1/Nth2 modes as on the LCD (mode 1..6, see SEQ_PAR_TYPE_NTH_*)
static const char ai_nth_names[7][3] = { "-", "Mu", "Pl", "Ac", "Ro", "Fx", "Nx" };

// layer types whose values are shown and entered in a notation instead of numbers
static u8 ai_par_is_symbolic(seq_par_layer_type_t type)
{
  switch( type ) {
  case SEQ_PAR_Type_Chord1:
  case SEQ_PAR_Type_Chord2:
  case SEQ_PAR_Type_Roll:
  case SEQ_PAR_Type_Roll2:
  case SEQ_PAR_Type_Nth1:
  case SEQ_PAR_Type_Nth2:
  case SEQ_PAR_Type_Probability:
  case SEQ_PAR_Type_Root:
  case SEQ_PAR_Type_Scale:
    return 1;
  default:
    return 0;
  }
}

// the highest value of a layer type (chord3: number of chords)
static int ai_par_max(seq_par_layer_type_t type)
{
  if( type == SEQ_PAR_Type_Chord3 )
    return SEQ_CHORD_NumGet(2) - 1;
  return SEQ_PAR_MaxValueGet(type);
}

// the value of a step in the notation of its layer type (max. 5 characters)
static char *ai_par_format(char *dst, seq_par_layer_type_t type, u8 value)
{
  switch( type ) {
  case SEQ_PAR_Type_Chord1:
  case SEQ_PAR_Type_Chord2: // chord A..P (0..15), a..p (16..31) / octave 0..3, as on the LCD
    if( !value )
      strcpy(dst, "-");
    else
      sprintf(dst, "%c/%d", ((value & 0x10) ? 'a' : 'A') + (value & 0x0f), value >> 5);
    return dst;

  case SEQ_PAR_Type_Roll: // <triggers 2..5><U|D><attenuation 0..15>
    if( !value )
      strcpy(dst, "-");
    else
      sprintf(dst, "%d%c%02d", ((value & 0x30) >> 4) + 2, (value & 0x40) ? 'U' : 'D', value & 0x0f);
    return dst;

  case SEQ_PAR_Type_Roll2: // <triggers 2..5>x<distance in ticks>
    if( !value )
      strcpy(dst, "-");
    else
      sprintf(dst, "%dx%d", (value >> 5) + 2, (4 - (value >> 5)) * ((value & 0x1f) + 1));
    return dst;

  case SEQ_PAR_Type_Nth1:
  case SEQ_PAR_Type_Nth2: { // <mode><bars 1..16>
    int mode = (value >> 4) & 0x7;
    if( mode == 0 )
      strcpy(dst, "-");
    else if( mode >= 7 )
      sprintf(dst, "%d", value);
    else
      sprintf(dst, "%s%d", ai_nth_names[mode], (value & 0x0f) + 1);
    return dst;
  }

  case SEQ_PAR_Type_Probability: // stored reversed
    sprintf(dst, "%d%%", (value >= 100) ? 0 : (100 - value));
    return dst;

  case SEQ_PAR_Type_Root: // glb, C..B
    strcpy(dst, (value % 13) ? ai_root_names[value % 13] : "glb");
    return dst;

  case SEQ_PAR_Type_Scale: // glb, s<scale>
    if( !value )
      strcpy(dst, "glb");
    else
      sprintf(dst, "s%d", value - 1);
    return dst;

  default:
    sprintf(dst, "%d", value);
    return dst;
  }
}

// a value in the notation of the layer type, or a number (raw value);
// returns the raw value or -1 if invalid
static s32 ai_par_parse_notation(seq_par_layer_type_t type, const char *word);
static s32 ai_par_parse(seq_par_layer_type_t type, const char *word)
{
  int max = ai_par_max(type);
  s32 value;

  if( ai_parse_int(word, &value) == 0 )
    return (value >= 0 && value <= max) ? value : -1;

  if( strcmp(word, "-") == 0 && type != SEQ_PAR_Type_Probability && ai_par_is_symbolic(type) )
    return 0;

  // the raw value 0 means "off": a notation that results in 0 (e.g. A/0, 2D00, 2x4) isn't possible
  value = ai_par_parse_notation(type, word);
  if( value == 0 && type != SEQ_PAR_Type_Probability && type != SEQ_PAR_Type_Root && type != SEQ_PAR_Type_Scale )
    return -1;
  return value;
}

static s32 ai_par_parse_notation(seq_par_layer_type_t type, const char *word)
{
  int max = ai_par_max(type);
  s32 value;
  int a, b;

  switch( type ) {
  case SEQ_PAR_Type_Chord1:
  case SEQ_PAR_Type_Chord2:
    if( word[1] != '/' || word[2] < '0' || word[2] > '3' || word[3] )
      return -1;
    if( word[0] >= 'A' && word[0] <= 'P' )
      return (word[0] - 'A') | ((word[2] - '0') << 5);
    if( word[0] >= 'a' && word[0] <= 'p' )
      return (word[0] - 'a' + 16) | ((word[2] - '0') << 5);
    return -1;

  case SEQ_PAR_Type_Roll:
    if( word[0] < '2' || word[0] > '5' || (word[1] != 'U' && word[1] != 'D') ||
	ai_parse_int(&word[2], &value) < 0 || word[2] == '-' || value < 0 || value > 15 )
      return -1;
    return ((word[0] - '2') << 4) | ((word[1] == 'U') ? 0x40 : 0) | value;

  case SEQ_PAR_Type_Roll2:
    if( word[0] < '2' || word[0] > '5' || word[1] != 'x' ||
	ai_parse_int(&word[2], &value) < 0 || word[2] == '-' )
      return -1;
    a = word[0] - '2';  // 0..3
    b = 4 - a;          // the distance is a multiple of b ticks
    if( value < b || (value % b) != 0 || value / b > 32 )
      return -1;
    return (a << 5) | (value / b - 1);

  case SEQ_PAR_Type_Nth1:
  case SEQ_PAR_Type_Nth2:
    for(a=1; a<7; ++a)
      if( strncmp(word, ai_nth_names[a], 2) == 0 )
	break;
    if( a >= 7 || ai_parse_int(&word[2], &value) < 0 || word[2] == '-' || value < 1 || value > 16 )
      return -1;
    return (a << 4) | (value - 1);

  case SEQ_PAR_Type_Probability: {
    char buffer[8];
    int len = strlen(word);
    if( len < 2 || len > 4 || word[len-1] != '%' )
      return -1;
    memcpy(buffer, word, len-1);
    buffer[len-1] = 0;
    if( ai_parse_int(buffer, &value) < 0 || buffer[0] == '-' || value < 0 || value > 100 )
      return -1;
    return 100 - value;
  }

  case SEQ_PAR_Type_Root:
    if( strcmp(word, "glb") == 0 )
      return 0;
    for(a=1; a<13; ++a)
      if( strcmp(word, ai_root_names[a]) == 0 )
	return a;
    return -1;

  case SEQ_PAR_Type_Scale:
    if( strcmp(word, "glb") == 0 )
      return 0;
    if( word[0] != 's' || ai_parse_int(&word[1], &value) < 0 || word[1] == '-' ||
	value < 0 || value >= SEQ_SCALE_NumGet() || value >= max )
      return -1;
    return value + 1;

  default:
    return -1;
  }
}

// the accepted notation of a layer type for error messages
static const char *ai_par_hint(seq_par_layer_type_t type)
{
  switch( type ) {
  case SEQ_PAR_Type_Chord1:
  case SEQ_PAR_Type_Chord2:      return "- or <A..P|a..p>/<0..3> (ai list chords1|chords2)";
  case SEQ_PAR_Type_Roll:        return "- or <2..5><U|D><0..15>, e.g. 3D10";
  case SEQ_PAR_Type_Roll2:       return "- or <2..5>x<ticks>, e.g. 4x24";
  case SEQ_PAR_Type_Nth1:
  case SEQ_PAR_Type_Nth2:        return "- or <Mu|Pl|Ac|Ro|Fx|Nx><1..16>, e.g. Pl4";
  case SEQ_PAR_Type_Probability: return "<0..100>%";
  case SEQ_PAR_Type_Root:        return "glb or C, C#, ... B";
  case SEQ_PAR_Type_Scale:       return "glb or s<n> (ai list scales)";
  default:                       return "0..max";
  }
}

// prints the steps first..last (0..) of a layer, 16 per line (8 for layer types with a notation)
// overwrites AI_LINE_BUFFER, all parameters of the command have to be parsed before: V4 Lite has a small stack
static void ai_get_layer_steps(void *_output_function, u8 track, u8 is_trg, u8 layer, u8 instrument, int first, int last)
{
  void (*out)(char *format, ...) = _output_function;
  char *line = AI_LINE_BUFFER;
  seq_par_layer_type_t type = SEQ_PAR_Type_None;
  int per_line = 16;
  int step;

  if( !is_trg ) {
    type = SEQ_PAR_AssignmentGet(track, layer);
    if( ai_par_is_symbolic(type) )
      per_line = 8;
  }

  for(step=first; step<=last; step+=per_line) {
    int end = (step + per_line - 1 < last) ? (step + per_line - 1) : last;
    int len = sprintf(line, "%s %c i%d ", is_trg ? "trg" : "par", 'A'+layer, instrument+1);
    int s;
    if( is_trg )
      ai_trg_layer_types(track, layer, &line[len], 40);
    else
      strcpy(&line[len], (type < SEQ_PAR_NUM_TYPES) ? ai_par_type_names[type] : "none");
    len += strlen(&line[len]);
    len += sprintf(&line[len], " %d-%d:", step+1, end+1);
    for(s=step; s<=end; ++s) {
      if( is_trg )
	len += sprintf(&line[len], " %d", SEQ_TRG_Get(track, s, layer, instrument) ? 1 : 0);
      else {
	line[len++] = ' ';
	ai_par_format(&line[len], type, SEQ_PAR_Get(track, s, layer, instrument));
	len += strlen(&line[len]);
      }
    }
    out("%s", line);
  }
}

// ai get <track> [par|trg <layer>] [<from>-<to>] [i<instrument>]
static s32 ai_get(void *_output_function, s32 track, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  char *separators = " \t";
  char *word;
  int is_trg = -1; // -1: all layers
  int layer = 0;
  int instrument = -1; // -1: all instruments
  int num_steps = SEQ_PAR_NumStepsGet(track);
  int first = 0;
  int last = seq_cc_trk[track].length;
  int num_instruments = SEQ_PAR_NumInstrumentsGet(track);

  while( (word = strtok_r(NULL, separators, brkt)) ) {
    if( strcmp(word, "par") == 0 || strcmp(word, "trg") == 0 ) {
      is_trg = word[0] == 't';
      if( (layer = ai_get_layer(strtok_r(NULL, separators, brkt))) < 0 ) {
	out("#end error layer: expected A..P");
	return -1;
      }
    } else if( word[0] == 'i' ) {
      instrument = get_dec(&word[1]) - 1;
      if( instrument < 0 || instrument >= num_instruments ) {
	out("#end error instrument: expected i1..i%d", num_instruments);
	return -1;
      }
    } else {
      char *to = strchr(word, '-');
      first = get_dec(word) - 1;
      last = to ? (get_dec(to+1) - 1) : first;
      if( first < 0 || last < first || last >= num_steps ) {
	out("#end error steps: expected <from>-<to> within 1-%d", num_steps);
	return -1;
      }
    }
  }

  if( is_trg >= 0 && layer >= (is_trg ? SEQ_TRG_NumLayersGet(track) : SEQ_PAR_NumLayersGet(track)) ) {
    out("#end error layer: the track has %d %s layers", is_trg ? SEQ_TRG_NumLayersGet(track) : SEQ_PAR_NumLayersGet(track),
	is_trg ? "trg" : "par");
    return -1;
  }
  if( last >= num_steps )
    last = num_steps - 1;

  {
    int i;
    for(i=0; i<num_instruments; ++i) {
      if( instrument >= 0 && i != instrument )
	continue;
      if( is_trg >= 0 ) {
	ai_get_layer_steps(out, track, is_trg, layer, i, first, last);
      } else {
	int l;
	for(l=0; l<SEQ_PAR_NumLayersGet(track); ++l)
	  ai_get_layer_steps(out, track, 0, l, i, first, last);
	for(l=0; l<SEQ_TRG_NumLayersGet(track); ++l)
	  ai_get_layer_steps(out, track, 1, l, i, first, last);
      }
    }
  }

  out("#end ok");
  return 0;
}

// V4: the undo buffer of the UTIL page (not on LPC17, there SEQ_UI_UTIL_UndoUpdate returns -1)
// V4 Lite has a different undo (SD card files of the selected tracks): not used here
#ifndef MBSEQV4L
# define AI_UNDO 1
#else
# define AI_UNDO 0
#endif

// parses "par|trg <layer>", returns 0 or -1 (error printed)
static s32 ai_parse_layer(void *_output_function, u8 track, char **brkt, u8 *is_trg, u8 *layer)
{
  void (*out)(char *format, ...) = _output_function;
  char *word = strtok_r(NULL, " \t", brkt);
  s32 l, num;

  if( word == NULL || (strcmp(word, "par") != 0 && strcmp(word, "trg") != 0) ) {
    out("#end error expected par or trg");
    return -1;
  }
  *is_trg = word[0] == 't';
  num = *is_trg ? SEQ_TRG_NumLayersGet(track) : SEQ_PAR_NumLayersGet(track);
  if( (l = ai_get_layer(strtok_r(NULL, " \t", brkt))) < 0 || l >= num ) {
    out("#end error layer: the track has %d %s layers (A..%c)", num, *is_trg ? "trg" : "par", 'A'+num-1);
    return -1;
  }
  *layer = l;
  return 0;
}

// ai set <track> par|trg <layer> <step> [i<inst>] <value> ...
static s32 ai_set(void *_output_function, u8 track, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  u8 values[64];
  int num_values = 0;
  int instrument = 0;
  int num_steps = SEQ_PAR_NumStepsGet(track);
  int step, max, i;
  u8 is_trg, layer;
  seq_par_layer_type_t type;
  char *word;

  if( ai_parse_layer(out, track, brkt, &is_trg, &layer) < 0 )
    return -1;
  if( is_trg )
    num_steps = SEQ_TRG_NumStepsGet(track);

  step = get_dec(strtok_r(NULL, " \t", brkt)) - 1;
  if( step < 0 || step >= num_steps ) {
    out("#end error step: expected 1..%d", num_steps);
    return -1;
  }

  type = is_trg ? SEQ_PAR_Type_None : SEQ_PAR_AssignmentGet(track, layer);
  max = is_trg ? 1 : ai_par_max(type);
  while( (word = strtok_r(NULL, " \t", brkt)) ) {
    s32 value;
    if( word[0] == 'i' && num_values == 0 ) {
      instrument = get_dec(&word[1]) - 1;
      if( instrument < 0 || instrument >= SEQ_PAR_NumInstrumentsGet(track) ) {
	out("#end error instrument: expected i1..i%d", SEQ_PAR_NumInstrumentsGet(track));
	return -1;
      }
      continue;
    }
    if( is_trg ) {
      if( ai_parse_int(word, &value) < 0 || value < 0 || value > 1 ) {
	out("#end error value %d: '%s', expected 0 or 1", num_values+1, word);
	return -1;
      }
    } else if( (value = ai_par_parse(type, word)) < 0 ) {
      if( type == SEQ_PAR_Type_Chord3 )
	out("#end error value %d: '%s', expected 0..%d (ai list chords3)", num_values+1, word, max);
      else if( ai_par_is_symbolic(type) )
	out("#end error value %d: '%s', expected %s", num_values+1, word, ai_par_hint(type));
      else
	out("#end error value %d: '%s', expected 0..%d", num_values+1, word, max);
      return -1;
    }
    if( num_values >= (int)sizeof(values) || step + num_values >= num_steps ) {
      out("#end error too many values: the track has %d steps", num_steps);
      return -1;
    }
    values[num_values++] = value;
  }
  if( num_values == 0 ) {
    out("#end error no values");
    return -1;
  }

  for(i=0; i<num_values; ++i) {
    if( is_trg )
      SEQ_TRG_Set(track, step+i, layer, instrument, values[i]);
    else
      SEQ_PAR_Set(track, step+i, layer, instrument, values[i]);
  }

  out("#end ok");
  return 0;
}

// ai clear <track> [par|trg <layer>] [i<inst>]: initial values (triggers: 0)
static s32 ai_clear(void *_output_function, u8 track, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  int instrument = -1; // all
  int num_instruments = SEQ_PAR_NumInstrumentsGet(track);
  s32 only_trg = -1; // all layers
  u8 is_trg = 0, layer = 0;
  char *word;
  int i, l, s;

  // "par|trg <layer>" first, then "i<inst>"
  char *rest = *brkt;
  while( rest && (*rest == ' ' || *rest == '\t') )
    ++rest;
  if( rest && (strncmp(rest, "par", 3) == 0 || strncmp(rest, "trg", 3) == 0) ) {
    if( ai_parse_layer(out, track, brkt, &is_trg, &layer) < 0 )
      return -1;
    only_trg = is_trg;
  }
  if( (word = strtok_r(NULL, " \t", brkt)) ) {
    instrument = (word[0] == 'i') ? (get_dec(&word[1]) - 1) : -1;
    if( instrument < 0 || instrument >= num_instruments ) {
      out("#end error instrument: expected i1..i%d", num_instruments);
      return -1;
    }
  }

  for(i=0; i<num_instruments; ++i) {
    if( instrument >= 0 && i != instrument )
      continue;
    for(l=0; l<SEQ_PAR_NumLayersGet(track); ++l) {
      if( only_trg == 1 || (only_trg == 0 && l != layer) )
	continue;
      u8 value = SEQ_PAR_InitValueGet(SEQ_PAR_AssignmentGet(track, l), l);
      for(s=0; s<SEQ_PAR_NumStepsGet(track); ++s)
	SEQ_PAR_Set(track, s, l, i, value);
    }
    for(l=0; l<SEQ_TRG_NumLayersGet(track); ++l) {
      if( only_trg == 0 || (only_trg == 1 && l != layer) )
	continue;
      for(s=0; s<SEQ_TRG_NumStepsGet(track); ++s)
	SEQ_TRG_Set(track, s, l, i, 0);
    }
  }

  out("#end ok");
  return 0;
}


// the name of an echo delay (internal value 0..22) in lower case, e.g. "16t", "rnd1"
static char *ai_echo_delay_name(char *dst, u8 value)
{
  const char *src = SEQ_CORE_Echo_GetDelayModeName(value);
  char *p = dst;
  int i;
  for(i=0; i<4 && src[i]; ++i)
    if( src[i] != ' ' )
      *p++ = (src[i] >= 'A' && src[i] <= 'Z') ? (src[i] + 'a' - 'A') : src[i];
  *p = 0;
  return dst;
}

// the name of a LFO waveform (0..25): off sine tri saw r5..r95 isine itri isaw
static char *ai_lfo_wave_name(char *dst, u8 value)
{
  static const char names[7][6] = { "off", "sine", "tri", "saw", "isine", "itri", "isaw" };
  if( value <= 3 )
    strcpy(dst, names[value]);
  else if( value >= 23 && value <= 25 )
    strcpy(dst, names[value - 23 + 4]);
  else
    sprintf(dst, "r%d", (value - 3) * 5);
  return dst;
}

// kinds of the ai fx keys: how a value is converted into the bits of the CC
#define AI_FX_NUM      0 // raw = value - min
#define AI_FX_PCT5     1 // percent 0..200 in steps of 5: raw = value / 5
#define AI_FX_BOOL     2 // 0|1, one bit
#define AI_FX_BOOL_INV 3 // 0|1, one bit, inverted (bit set = off)
#define AI_FX_DELAY    4 // echo delay name, raw 0..22
#define AI_FX_WAVE     5 // LFO waveform name, raw 0..25
#define AI_FX_PPQN     6 // 1 3 6 12 24 48 96 192 384, raw 0..8
#define AI_FX_FBNOTE   7 // -24..24 or rnd, raw 0..49
#define AI_FX_GROOVE   8 // groove name or number

typedef struct {
  char name[18];
  u8   cc;
  u8   mask;
  u8   kind;
  s16  min;
  s16  max;
} ai_fx_key_t;

static const ai_fx_key_t ai_fx_keys[] = {
  { "echo",             SEQ_CC_ECHO_REPEATS,          0x40, AI_FX_BOOL_INV, 0, 1 },
  { "echo_repeats",     SEQ_CC_ECHO_REPEATS,          0x3f, AI_FX_NUM,      0, 15 },
  { "echo_delay",       SEQ_CC_ECHO_DELAY,            0xff, AI_FX_DELAY,    0, SEQ_CORE_NUM_ECHO_DELAY_VALUES-1 },
  { "echo_vel",         SEQ_CC_ECHO_VELOCITY,         0xff, AI_FX_PCT5,     0, 200 },
  { "echo_fb_vel",      SEQ_CC_ECHO_FB_VELOCITY,      0xff, AI_FX_PCT5,     0, 200 },
  { "echo_fb_note",     SEQ_CC_ECHO_FB_NOTE,          0xff, AI_FX_FBNOTE, -24, 24 },
  { "echo_fb_gate",     SEQ_CC_ECHO_FB_GATELENGTH,    0xff, AI_FX_PCT5,     0, 200 },
  { "echo_fb_ticks",    SEQ_CC_ECHO_FB_TICKS,         0xff, AI_FX_PCT5,     0, 200 },
  { "humanize",         SEQ_CC_HUMANIZE_VALUE,        0xff, AI_FX_NUM,      0, 127 },
  { "humanize_note",    SEQ_CC_HUMANIZE_MODE,         0x01, AI_FX_BOOL,     0, 1 },
  { "humanize_vel",     SEQ_CC_HUMANIZE_MODE,         0x02, AI_FX_BOOL,     0, 1 },
  { "humanize_len",     SEQ_CC_HUMANIZE_MODE,         0x04, AI_FX_BOOL,     0, 1 },
  { "robotize",         SEQ_CC_ROBOTIZE_ACTIVE,       0xff, AI_FX_NUM,      0, 1 },
  { "robotize_prob",    SEQ_CC_ROBOTIZE_PROBABILITY,  0xff, AI_FX_NUM,      0, 31 },
  { "robotize_skip",    SEQ_CC_ROBOTIZE_SKIP_PROBABILITY, 0xff, AI_FX_NUM,  0, 31 },
  { "robotize_oct",     SEQ_CC_ROBOTIZE_OCT,          0xff, AI_FX_NUM,      0, 7 },
  { "robotize_note",    SEQ_CC_ROBOTIZE_NOTE,         0xff, AI_FX_NUM,      0, 15 },
  { "robotize_vel",     SEQ_CC_ROBOTIZE_VEL,          0xff, AI_FX_NUM,      0, 127 },
  { "robotize_len",     SEQ_CC_ROBOTIZE_LEN,          0xff, AI_FX_NUM,      0, 127 },
  { "robotize_sustain", SEQ_CC_ROBOTIZE_SUSTAIN_PROBABILITY, 0xff, AI_FX_NUM, 0, 31 },
  { "robotize_nofx",    SEQ_CC_ROBOTIZE_NOFX_PROBABILITY, 0xff, AI_FX_NUM,  0, 31 },
  { "robotize_echo",    SEQ_CC_ROBOTIZE_ECHO_PROBABILITY, 0xff, AI_FX_NUM,  0, 31 },
  { "robotize_dupl",    SEQ_CC_ROBOTIZE_DUPLICATE_PROBABILITY, 0xff, AI_FX_NUM, 0, 31 },
  { "limit_lower",      SEQ_CC_LIMIT_LOWER,           0xff, AI_FX_NUM,      0, 127 },
  { "limit_upper",      SEQ_CC_LIMIT_UPPER,           0xff, AI_FX_NUM,      0, 127 },
  { "force_scale",      SEQ_CC_MODE_FLAGS,            0x08, AI_FX_BOOL,     0, 1 },
  { "groove",           SEQ_CC_GROOVE_STYLE,          0x3f, AI_FX_GROOVE,   0, SEQ_GROOVE_NUM_PRESETS+SEQ_GROOVE_NUM_TEMPLATES-1 },
  { "groove_value",     SEQ_CC_GROOVE_VALUE,          0xff, AI_FX_NUM,      0, 127 },
  { "groove_track",     SEQ_CC_GROOVE_STYLE,          0x40, AI_FX_BOOL,     0, 1 },
  { "lfo_wave",         SEQ_CC_LFO_WAVEFORM,          0xff, AI_FX_WAVE,     0, 25 },
  { "lfo_amp",          SEQ_CC_LFO_AMPLITUDE,         0xff, AI_FX_NUM,   -128, 127 },
  { "lfo_phase",        SEQ_CC_LFO_PHASE,             0xff, AI_FX_NUM,      0, 99 },
  { "lfo_steps",        SEQ_CC_LFO_STEPS,             0xff, AI_FX_NUM,      1, 256 },
  { "lfo_rst",          SEQ_CC_LFO_STEPS_RST,         0xff, AI_FX_NUM,      1, 256 },
  { "lfo_oneshot",      SEQ_CC_LFO_ENABLE_FLAGS,      0x01, AI_FX_BOOL,     0, 1 },
  { "lfo_clkdiv",       SEQ_CC_LFO_ENABLE_FLAGS,      0x40, AI_FX_BOOL,     0, 1 },
  { "lfo_note",         SEQ_CC_LFO_ENABLE_FLAGS,      0x02, AI_FX_BOOL,     0, 1 },
  { "lfo_vel",          SEQ_CC_LFO_ENABLE_FLAGS,      0x04, AI_FX_BOOL,     0, 1 },
  { "lfo_len",          SEQ_CC_LFO_ENABLE_FLAGS,      0x08, AI_FX_BOOL,     0, 1 },
  { "lfo_cc",           SEQ_CC_LFO_ENABLE_FLAGS,      0x10, AI_FX_BOOL,     0, 1 },
  { "lfo_cc_num",       SEQ_CC_LFO_CC,                0xff, AI_FX_NUM,      0, 127 },
  { "lfo_cc_extra",     SEQ_CC_LFO_ENABLE_FLAGS,      0x20, AI_FX_BOOL_INV, 0, 1 },
  { "lfo_cc_offset",    SEQ_CC_LFO_CC_OFFSET,         0xff, AI_FX_NUM,      0, 127 },
  { "lfo_cc_ppqn",      SEQ_CC_LFO_CC_PPQN,           0xff, AI_FX_PPQN,     0, 8 },
  { "dupl",             SEQ_CC_FX_MIDI_NUM_CHANNELS,  0x40, AI_FX_BOOL_INV, 0, 1 },
  { "dupl_chns",        SEQ_CC_FX_MIDI_NUM_CHANNELS,  0x3f, AI_FX_NUM,      0, 16 },
  { "dupl_first",       SEQ_CC_FX_MIDI_CHANNEL,       0xff, AI_FX_NUM,      1, 16 },
};
#define AI_FX_NUM_KEYS ((int)(sizeof(ai_fx_keys) / sizeof(ai_fx_key_t)))

// further keys of ai cfg (pages MODE, DIRECTION, DIVIDER), same conversion as ai fx
static const ai_fx_key_t ai_cfg_keys[] = {
  { "bus",              SEQ_CC_BUSASG,                0xff, AI_FX_NUM,      1, 4 },
  { "hold",             SEQ_CC_MODE_FLAGS,            0x02, AI_FX_BOOL,     0, 1 },
  { "sort",             SEQ_CC_MODE_FLAGS,            0x01, AI_FX_BOOL_INV, 0, 1 },
  { "restart",          SEQ_CC_MODE_FLAGS,            0x04, AI_FX_BOOL,     0, 1 },
  { "first_note",       SEQ_CC_MODE_FLAGS,            0x20, AI_FX_BOOL,     0, 1 },
  { "step_trg",         SEQ_CC_MODE_FLAGS,            0x40, AI_FX_BOOL,     0, 1 },
  { "sustain",          SEQ_CC_MODE_FLAGS,            0x10, AI_FX_BOOL,     0, 1 },
  { "fwd",              SEQ_CC_STEPS_FORWARD,         0xff, AI_FX_NUM,      1, 8 },
  { "back",             SEQ_CC_STEPS_JMPBCK,          0xff, AI_FX_NUM,      0, 7 },
  { "replay",           SEQ_CC_STEPS_REPLAY,          0xff, AI_FX_NUM,      1, 8 },
  { "repeat",           SEQ_CC_STEPS_REPEAT,          0xff, AI_FX_NUM,      0, 16 },
  { "skip",             SEQ_CC_STEPS_SKIP,            0xff, AI_FX_NUM,      0, 16 },
  { "interval",         SEQ_CC_STEPS_RS_INTERVAL,     0xff, AI_FX_NUM,      1, 64 },
  { "sync_measure",     SEQ_CC_CLKDIV_FLAGS,          0x01, AI_FX_BOOL,     0, 1 },
  { "manual",           SEQ_CC_CLKDIV_FLAGS,          0x04, AI_FX_BOOL,     0, 1 },
};
#define AI_CFG_NUM_KEYS ((int)(sizeof(ai_cfg_keys) / sizeof(ai_fx_key_t)))

// a groove name in lower case without spaces, e.g. "shuffle", "inv.shuffle", "custom#1"
static char *ai_groove_name(char *dst, u8 groove)
{
  const char *src = (groove == 0) ? "off" : SEQ_GROOVE_NameGet(groove);
  char *p = dst;
  int i;
  for(i=0; i<12 && src[i]; ++i)
    if( src[i] != ' ' )
      *p++ = (src[i] >= 'A' && src[i] <= 'Z') ? (src[i] + 'a' - 'A') : src[i];
  *p = 0;
  return dst;
}

// a note value as step length: <1|2|4|8|16|32|64>[t|d]; returns the ticks or -1, *triplets 0/1
static s32 ai_div_parse(const char *str, int *triplets)
{
  char buffer[4];
  int len = strlen(str);
  char suffix = (len > 1 && (str[len-1] == 't' || str[len-1] == 'd')) ? str[len-1] : 0;
  s32 n, ticks;

  if( len < 1 || len > 3 || (len - (suffix ? 1 : 0)) < 1 )
    return -1;
  memcpy(buffer, str, len - (suffix ? 1 : 0));
  buffer[len - (suffix ? 1 : 0)] = 0;
  if( ai_parse_int(buffer, &n) < 0 || n < 1 || n > 64 || (n & (n-1)) )
    return -1;
  ticks = 1536 / n; // whole note = 4 * 384 ticks
  *triplets = suffix == 't';
  if( suffix == 't' )
    ticks = ticks * 2 / 3;
  else if( suffix == 'd' )
    ticks = ticks * 3 / 2;
  return ticks;
}

// the note value of a step length, or "-" if there is none
static char *ai_div_name(char *dst, int ticks, int triplets)
{
  int n;
  for(n=1; n<=64; n*=2) {
    int base = 1536 / n;
    if( triplets ? (base * 2 / 3 == ticks && (base % 3) == 0) : (base == ticks) ) {
      sprintf(dst, "%d%s", n, triplets ? "t" : "");
      return dst;
    }
    if( !triplets && base * 3 / 2 == ticks && (base % 2) == 0 ) {
      sprintf(dst, "%dd", n);
      return dst;
    }
  }
  strcpy(dst, "-");
  return dst;
}

// prints the keys of a table as key=value lines, a new line for each group (prefix up to '_')
// or when the line gets long; with group_lines=0 only when the line gets long
static void ai_print_keys(void *_output_function, u8 track, const ai_fx_key_t *keys, int num_keys, u8 group_lines);

static u8 ai_mask_shift(u8 mask)
{
  u8 shift = 0;
  while( mask && !(mask & 1) ) {
    mask >>= 1;
    ++shift;
  }
  return shift;
}

// the current value of a key as text
static char *ai_fx_value_str(char *dst, u8 track, const ai_fx_key_t *k)
{
  u8 raw = (SEQ_CC_Get(track, k->cc) & k->mask) >> ai_mask_shift(k->mask);

  switch( k->kind ) {
  case AI_FX_PCT5:     sprintf(dst, "%d", raw * 5); break;
  case AI_FX_BOOL:     sprintf(dst, "%d", raw ? 1 : 0); break;
  case AI_FX_BOOL_INV: sprintf(dst, "%d", raw ? 0 : 1); break;
  case AI_FX_DELAY:    ai_echo_delay_name(dst, raw); break;
  case AI_FX_WAVE:     ai_lfo_wave_name(dst, raw); break;
  case AI_FX_PPQN:     sprintf(dst, "%d", raw ? (3 << (raw-1)) : 1); break;
  case AI_FX_GROOVE:   ai_groove_name(dst, raw); break;
  case AI_FX_FBNOTE:
    if( raw >= 49 )
      strcpy(dst, "rnd");
    else
      sprintf(dst, "%d", (int)raw - 24);
    break;
  default:             sprintf(dst, "%d", (int)raw + k->min);
  }
  return dst;
}

// converts the text of a value into the raw value, returns -1 if invalid
static s32 ai_fx_value_parse(const ai_fx_key_t *k, const char *str)
{
  char name[8];
  s32 value;
  int i;

  switch( k->kind ) {
  case AI_FX_DELAY:
    for(i=k->min; i<=k->max; ++i)
      if( strcmp(ai_echo_delay_name(name, i), str) == 0 )
	return i;
    return -1;

  case AI_FX_WAVE:
    for(i=k->min; i<=k->max; ++i)
      if( strcmp(ai_lfo_wave_name(name, i), str) == 0 )
	return i;
    return -1;

  case AI_FX_FBNOTE:
    if( strcmp(str, "rnd") == 0 )
      return 49;
    break;

  case AI_FX_GROOVE: {
    char gname[16];
    for(i=k->min; i<=k->max; ++i)
      if( strcmp(ai_groove_name(gname, i), str) == 0 )
	return i;
  } break;
  }

  if( ai_parse_int(str, &value) < 0 )
    return -1;

  switch( k->kind ) {
  case AI_FX_PPQN:
    for(i=k->min; i<=k->max; ++i)
      if( value == (i ? (3 << (i-1)) : 1) )
	return i;
    return -1;
  case AI_FX_PCT5:
    if( value < k->min || value > k->max )
      return -1;
    return (value + 2) / 5;
  }

  if( value < k->min || value > k->max )
    return -1;
  return value - k->min;
}

static void ai_print_keys(void *_output_function, u8 track, const ai_fx_key_t *keys, int num_keys, u8 group_lines)
{
  void (*out)(char *format, ...) = _output_function;
  char *line = AI_LINE_BUFFER; // all parameters of the command are already parsed (V4 Lite has a small stack)
  char value[16];
  int len = 0;
  int i;

  for(i=0; i<num_keys; ++i) {
    const char *name = keys[i].name;
    int prefix = strcspn(name, "_");
    int item_len = strlen(name) + 1 + strlen(ai_fx_value_str(value, track, &keys[i]));
    if( len && ((group_lines && (strncmp(line, name, prefix) != 0 || (line[prefix] != '=' && line[prefix] != '_'))) ||
		len + 1 + item_len > 80) ) {
      out("%s", line);
      len = 0;
    }
    len += sprintf(&line[len], "%s%s=%s", len ? " " : "", name, value);
  }
  if( len )
    out("%s", line);
}

// further lines of ai info: note value of the steps, transpose in semitones, MODE and DIRECTION keys
static void ai_info_cfg(void *_output_function, u8 track)
{
  void (*out)(char *format, ...) = _output_function;
  seq_cc_trk_t *tcc = &seq_cc_trk[track];
  char div[8];
  int semi = (tcc->transpose_semi >= 8) ? (tcc->transpose_semi - 16) : tcc->transpose_semi;
  int oct = (tcc->transpose_oct >= 8) ? (tcc->transpose_oct - 16) : tcc->transpose_oct;

  out("div=%s semitones=%d",
      ai_div_name(div, (tcc->clkdiv.value + 1) * (tcc->clkdiv.TRIPLETS ? 4 : 6), tcc->clkdiv.TRIPLETS),
      12*oct + semi);
  ai_print_keys(out, track, ai_cfg_keys, AI_CFG_NUM_KEYS, 0);
}

// ai fx <track> [<key>=<value> ...]
// without keys: prints all FX values; all keys are checked before anything is changed
#define AI_FX_MAX 16
static s32 ai_fx(void *_output_function, u8 track, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  u8 key[AI_FX_MAX];
  u8 raw[AI_FX_MAX];
  int num = 0;
  char *word;
  int i;

  while( (word = strtok_r(NULL, " \t", brkt)) ) {
    char *value_str = strchr(word, '=');
    s32 value;
    if( value_str == NULL ) {
      out("#end error expected <key>=<value>: '%s'", word);
      return -1;
    }
    *value_str++ = 0;

    for(i=0; i<AI_FX_NUM_KEYS; ++i)
      if( strcmp(ai_fx_keys[i].name, word) == 0 )
	break;
    if( i >= AI_FX_NUM_KEYS ) {
      out("#end error unknown key '%s' (ai help)", word);
      return -1;
    }
    if( (value = ai_fx_value_parse(&ai_fx_keys[i], value_str)) < 0 ) {
      out("#end error %s: invalid value '%s'", word, value_str);
      return -1;
    }
    if( num >= AI_FX_MAX ) {
      out("#end error too many keys (max. %d)", AI_FX_MAX);
      return -1;
    }
    key[num] = i;
    raw[num++] = value;
  }

  if( num ) {
    for(i=0; i<num; ++i) {
      const ai_fx_key_t *k = &ai_fx_keys[key[i]];
      u8 old = SEQ_CC_Get(track, k->cc);
      u8 bits = raw[i];
      if( k->kind == AI_FX_BOOL_INV )
	bits = bits ? 0 : 1;
      SEQ_CC_Set(track, k->cc, (old & ~k->mask) | ((bits << ai_mask_shift(k->mask)) & k->mask));
    }
  } else {
    ai_print_keys(out, track, ai_fx_keys, AI_FX_NUM_KEYS, 1);
  }

  out("#end ok");
  return 0;
}

// ai cfg <track> <key>=<value> ...
// all keys are checked before anything is changed
#define AI_CFG_MAX 16
static s32 ai_cfg(void *_output_function, u8 track, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  seq_cc_trk_t *tcc = &seq_cc_trk[track];
  u8 drum_mode = tcc->event_mode == SEQ_EVENT_MODE_Drum;
  int num_steps = SEQ_PAR_NumStepsGet(track);
  u8 cc[AI_CFG_MAX];
  u8 cc_value[AI_CFG_MAX];
  u8 cc_mask[AI_CFG_MAX];
  u16 preset_layers = 0; // layers with a new type get the preset values
  int num = 0;
  int ticks = -1, triplets = -1;
  char *word;
  int i;

  while( (word = strtok_r(NULL, " \t", brkt)) ) {
    char *value_str = strchr(word, '=');
    s32 value, id = -1, min = 0, max = 127;
    if( value_str == NULL ) {
      out("#end error expected <key>=<value>: '%s'", word);
      return -1;
    }
    *value_str++ = 0;
    value = get_dec(value_str);

    if( strcmp(word, "length") == 0 ) {
      id = SEQ_CC_LENGTH; min = 1; max = num_steps; value -= 1; min -= 1; max -= 1;
    } else if( strcmp(word, "loop") == 0 ) {
      id = SEQ_CC_LOOP; min = 1; max = num_steps; value -= 1; min -= 1; max -= 1;
    } else if( strcmp(word, "chn") == 0 ) {
      id = SEQ_CC_MIDI_CHANNEL; value -= 1; max = 15;
    } else if( strcmp(word, "dir") == 0 ) {
      id = SEQ_CC_DIRECTION; max = 6;
      value = ai_find_name(&ai_direction_names[0][0], sizeof(ai_direction_names[0]), 7, value_str);
    } else if( strcmp(word, "mode") == 0 ) {
      id = SEQ_CC_MODE; max = 3;
      value = ai_find_name(&ai_play_mode_names[0][0], sizeof(ai_play_mode_names[0]), 4, value_str);
    } else if( strcmp(word, "transpose") == 0 || strcmp(word, "octave") == 0 ) {
      id = (word[0] == 't') ? SEQ_CC_TRANSPOSE_SEMI : SEQ_CC_TRANSPOSE_OCT;
      char *end;
      value = strtol(value_str, &end, 10);
      if( end == value_str || *end || value < -8 || value > 7 ) {
	out("#end error %s: expected -8..7", word);
	return -1;
      }
      value &= 0xf; max = 15;
    } else if( strcmp(word, "step_ticks") == 0 ) {
      ticks = value;
      continue;
    } else if( strcmp(word, "div") == 0 ) {
      int t;
      if( (ticks = ai_div_parse(value_str, &t)) < 0 ) {
	out("#end error div: expected 1, 2, 4, 8, 16, 32 or 64, optional t (triplet) or d (dotted)");
	return -1;
      }
      triplets = t;
      continue;
    } else if( strcmp(word, "semitones") == 0 ) {
      // split into octave and semitones (-8..7), like the TRANSPOSE page
      s32 t, o;
      if( ai_parse_int(value_str, &t) < 0 || t < -104 || t > 87 ) {
	out("#end error semitones: expected -104..87");
	return -1;
      }
      o = (t >= -8 && t <= 7) ? 0 : ((t + 8 + 120) / 12 - 10); // floor((t+8)/12)
      if( num + 2 > AI_CFG_MAX ) {
	out("#end error too many keys (max. %d)", AI_CFG_MAX);
	return -1;
      }
      cc[num] = SEQ_CC_TRANSPOSE_OCT; cc_mask[num] = 0xff; cc_value[num++] = o & 0xf;
      cc[num] = SEQ_CC_TRANSPOSE_SEMI; cc_mask[num] = 0xff; cc_value[num++] = (t - 12*o) & 0xf;
      continue;
    } else if( strcmp(word, "triplets") == 0 ) {
      if( value < 0 || value > 1 ) {
	out("#end error triplets: expected 0 or 1");
	return -1;
      }
      triplets = value;
      continue;
    } else if( strncmp(word, "par_", 4) == 0 && word[5] == 0 ) {
      s32 layer = ai_get_layer(&word[4]);
      if( layer < 0 || layer >= SEQ_PAR_NumLayersGet(track) ) {
	out("#end error %s: the track has %d par layers", word, SEQ_PAR_NumLayersGet(track));
	return -1;
      }
      id = drum_mode ? (SEQ_CC_PAR_ASG_DRUM_LAYER_A + layer) : (SEQ_CC_LAY_CONST_A1 + layer);
      value = ai_find_name(&ai_par_type_names[0][0], sizeof(ai_par_type_names[0]), SEQ_PAR_NUM_TYPES, value_str);
      max = SEQ_PAR_NUM_TYPES - 1;
      preset_layers |= 1 << layer;
    } else if( strncmp(word, "cc_", 3) == 0 && word[4] == 0 && !drum_mode ) {
      s32 layer = ai_get_layer(&word[3]);
      if( layer < 0 || layer >= SEQ_PAR_NumLayersGet(track) ) {
	out("#end error %s: the track has %d par layers", word, SEQ_PAR_NumLayersGet(track));
	return -1;
      }
      id = SEQ_CC_LAY_CONST_B1 + layer;
      if( strcmp(value_str, "off") == 0 )
	value = max = 0x80;
    } else if( drum_mode && word[0] && strchr(word, '_') && strncmp(strchr(word, '_'), "_i", 2) == 0 ) {
      // note_i<n>, vel_i<n>, accent_i<n>
      s32 inst = get_dec(strchr(word, '_') + 2) - 1;
      int row = (strncmp(word, "note_", 5) == 0) ? 0 : (strncmp(word, "vel_", 4) == 0) ? 1 : (strncmp(word, "accent_", 7) == 0) ? 2 : -1;
      if( row < 0 || inst < 0 || inst >= SEQ_PAR_NumInstrumentsGet(track) ) {
	out("#end error %s: expected note_i<n>, vel_i<n> or accent_i<n>, n=1..%d", word, SEQ_PAR_NumInstrumentsGet(track));
	return -1;
      }
      id = SEQ_CC_LAY_CONST_A1 + 16*row + inst;
    } else {
      // keys of the MODE, DIRECTION and DIVIDER pages
      for(i=0; i<AI_CFG_NUM_KEYS; ++i)
	if( strcmp(ai_cfg_keys[i].name, word) == 0 )
	  break;
      if( i >= AI_CFG_NUM_KEYS ) {
	out("#end error unknown key '%s'", word);
	return -1;
      }
      if( (value = ai_fx_value_parse(&ai_cfg_keys[i], value_str)) < 0 ) {
	out("#end error %s: invalid value '%s'", word, value_str);
	return -1;
      }
      if( num >= AI_CFG_MAX ) {
	out("#end error too many keys (max. %d)", AI_CFG_MAX);
	return -1;
      }
      if( ai_cfg_keys[i].kind == AI_FX_BOOL_INV )
	value = value ? 0 : 1;
      cc[num] = ai_cfg_keys[i].cc;
      cc_mask[num] = ai_cfg_keys[i].mask;
      cc_value[num++] = value;
      continue;
    }

    if( value < min || value > max ) {
      out("#end error %s: invalid value '%s'", word, value_str);
      return -1;
    }
    if( num >= AI_CFG_MAX ) {
      out("#end error too many keys (max. %d)", AI_CFG_MAX);
      return -1;
    }
    cc[num] = id;
    cc_mask[num] = 0xff;
    cc_value[num++] = value;
  }

  if( ticks >= 0 || triplets >= 0 ) {
    seq_core_clkdiv_t clkdiv = tcc->clkdiv;
    if( triplets >= 0 )
      clkdiv.TRIPLETS = triplets;
    if( ticks >= 0 ) {
      int unit = clkdiv.TRIPLETS ? 4 : 6;
      if( (ticks % unit) != 0 || ticks < unit || ticks > 256*unit ) {
	out("#end error step_ticks: expected a multiple of %d, %d..%d", unit, unit, 256*unit);
	return -1;
      }
      clkdiv.value = ticks / unit - 1;
    }
    if( num + 2 > AI_CFG_MAX ) {
      out("#end error too many keys (max. %d)", AI_CFG_MAX);
      return -1;
    }
    cc[num] = SEQ_CC_CLK_DIVIDER;
    cc_mask[num] = 0xff;
    cc_value[num++] = clkdiv.value;
    cc[num] = SEQ_CC_CLKDIV_FLAGS; // only the triplet flag (sync_measure/manual are separate keys)
    cc_mask[num] = 0x02;
    cc_value[num++] = clkdiv.TRIPLETS;
  }

  for(i=0; i<num; ++i) {
    u8 old = SEQ_CC_Get(track, cc[i]);
    SEQ_CC_Set(track, cc[i], (old & ~cc_mask[i]) | ((cc_value[i] << ai_mask_shift(cc_mask[i])) & cc_mask[i]));
  }
  for(i=0; i<16; ++i)
    if( preset_layers & (1 << i) )
      SEQ_LAYER_CopyParLayerPreset(track, i);

  out("#end ok");
  return 0;
}

// ai global [bpm=<2.5..300>] [ramp=<0..99>] [scale=<n>] [root=keyb|C..B]
// without keys: prints the values; all keys are checked before anything is changed
// the values are not stored on the SD card (only with the session/config by "store")
static s32 ai_global(void *_output_function, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  int bpm10 = -1, ramp = -1, scale = -1, root = -1;
  char *word;

  while( (word = strtok_r(NULL, " \t", brkt)) ) {
    char *value_str = strchr(word, '=');
    s32 value;
    if( value_str == NULL ) {
      out("#end error expected <key>=<value>: '%s'", word);
      return -1;
    }
    *value_str++ = 0;

    if( strcmp(word, "bpm") == 0 ) {
      // <n> or <n>.<d>
      char *dot = strchr(value_str, '.');
      s32 frac = 0, ok = 1;
      if( dot ) {
	*dot++ = 0;
	if( dot[0] >= '0' && dot[0] <= '9' && !dot[1] )
	  frac = dot[0] - '0';
	else
	  ok = 0;
      }
      if( !ok || ai_parse_int(value_str, &value) < 0 || value < 0 || value > 300 ||
	  (value = value * 10 + frac) < 25 || value > 3000 ) {
	out("#end error bpm: expected 2.5..300.0 (one decimal)");
	return -1;
      }
      bpm10 = value;
    } else if( strcmp(word, "ramp") == 0 ) {
      if( ai_parse_int(value_str, &value) < 0 || value < 0 || value > 99 ) {
	out("#end error ramp: expected 0..99 (seconds)");
	return -1;
      }
      ramp = value;
    } else if( strcmp(word, "scale") == 0 ) {
      if( ai_parse_int(value_str, &value) < 0 || value < 0 || value >= SEQ_SCALE_NumGet() ) {
	out("#end error scale: expected 0..%d (ai list scales)", SEQ_SCALE_NumGet()-1);
	return -1;
      }
      scale = value;
    } else if( strcmp(word, "root") == 0 ) {
      if( (root = ai_find_name(&ai_root_names[0][0], sizeof(ai_root_names[0]), 13, value_str)) < 0 ) {
	out("#end error root: expected keyb, C, C#, D, D#, E, F, F#, G, G#, A, A# or B");
	return -1;
      }
    } else {
      out("#end error unknown key '%s' (bpm ramp scale root)", word);
      return -1;
    }
  }

  if( bpm10 >= 0 && !SEQ_BPM_IsMaster() ) {
    out("#end error bpm: an external MIDI clock sets the tempo (BPM mode slave or auto)");
    return -1;
  }

  if( ramp >= 0 )
    seq_core_bpm_preset_ramp[seq_core_bpm_preset_num] = (float)ramp;
  if( bpm10 >= 0 ) {
    seq_core_bpm_preset_tempo[seq_core_bpm_preset_num] = (float)bpm10 / 10.0;
    SEQ_CORE_BPM_Update(seq_core_bpm_preset_tempo[seq_core_bpm_preset_num], seq_core_bpm_preset_ramp[seq_core_bpm_preset_num]);
  }
  if( scale >= 0 )
    seq_core_global_scale = scale;
  if( root >= 0 )
    seq_core_global_scale_root_selection = root;

  if( bpm10 < 0 && ramp < 0 && scale < 0 && root < 0 ) {
    static const char mode_names[3][7] = { "auto", "master", "slave" };
    int bpm = (int)(SEQ_BPM_EffectiveGet() * 10.0 + 0.5);
    int preset = (int)(seq_core_bpm_preset_tempo[seq_core_bpm_preset_num] * 10.0 + 0.5);
    seq_bpm_mode_t mode = SEQ_BPM_ModeGet();
    char buffer[24];
    out("bpm=%d.%d preset_bpm=%d.%d ramp=%d bpm_mode=%s master=%d preset=%d",
	bpm / 10, bpm % 10, preset / 10, preset % 10,
	(int)seq_core_bpm_preset_ramp[seq_core_bpm_preset_num],
	mode_names[(mode <= 2) ? mode : 0], SEQ_BPM_IsMaster() ? 1 : 0, seq_core_bpm_preset_num + 1);
    out("scale=%d root=%s name=%s", seq_core_global_scale,
	ai_root_names[(seq_core_global_scale_root_selection <= 12) ? seq_core_global_scale_root_selection : 0],
	ai_trim(buffer, SEQ_SCALE_NameGet(seq_core_global_scale), 20));
  }

  out("#end ok");
  return 0;
}

// ai list scales|grooves|delays|waves
static s32 ai_list(void *_output_function, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  char *what = strtok_r(NULL, " \t", brkt);
  char buffer[24];
  int i;

  if( what && strcmp(what, "scales") == 0 ) {
    for(i=0; i<SEQ_SCALE_NumGet(); ++i)
      out("scale=%d name=%s", i, ai_trim(buffer, SEQ_SCALE_NameGet(i), 20));
  } else if( what && strcmp(what, "grooves") == 0 ) {
    for(i=0; i<SEQ_GROOVE_NUM_PRESETS+SEQ_GROOVE_NUM_TEMPLATES; ++i)
      out("groove=%d name=%s", i, ai_groove_name(buffer, i));
  } else if( what && strcmp(what, "groove") == 0 ) {
    // ai list groove <n|name>: delay (ticks), length and velocity offsets per step;
    // + and - stand for +/- groove_value (the intensity)
    const ai_fx_key_t *k = NULL;
    const seq_groove_entry_t *g;
    s32 groove;
    int row;
    for(i=0; i<AI_FX_NUM_KEYS; ++i)
      if( ai_fx_keys[i].kind == AI_FX_GROOVE )
	k = &ai_fx_keys[i];
    char *arg = strtok_r(NULL, " \t", brkt);
    if( k == NULL || arg == NULL || (groove = ai_fx_value_parse(k, arg)) < 0 ) {
      out("#end error expected ai list groove <number|name> (ai list grooves)");
      return -1;
    }
    g = (groove >= SEQ_GROOVE_NUM_PRESETS) ? &seq_groove_templates[groove - SEQ_GROOVE_NUM_PRESETS] : &seq_groove_presets[groove];
    out("groove=%d name=%s steps=%d", groove, ai_groove_name(buffer, groove), g->num_steps);
    for(row=0; row<3; ++row) {
      static const char row_names[3][9] = { "delay", "length", "velocity" };
      const s8 *v = (row == 0) ? g->add_step_delay : ((row == 1) ? g->add_step_length : g->add_step_velocity);
      char line[100];
      int len = sprintf(line, "%s:", row_names[row]);
      for(i=0; i<g->num_steps && i<16; ++i) {
	if( v[i] == 127 )
	  len += sprintf(&line[len], " +");
	else if( v[i] == -128 )
	  len += sprintf(&line[len], " -");
	else
	  len += sprintf(&line[len], " %d", v[i]);
      }
      out("%s", line);
    }
  } else if( what && strcmp(what, "delays") == 0 ) {
    // in the order of the FX ECHO page
    for(i=0; i<SEQ_CORE_NUM_ECHO_DELAY_VALUES; ++i) {
      u8 value = SEQ_CORE_Echo_MapUserToInternal(i);
      out("echo_delay=%s", ai_echo_delay_name(buffer, value));
    }
  } else if( what && strncmp(what, "chords", 6) == 0 && what[6] >= '1' && what[6] <= '3' && !what[7] ) {
    // chord sets 0..2 of the layer types chord1, chord2, chord3: name and intervals from the root
    // chord1/chord2: the value is <A..P|a..p>/<octave>, octave 2 = root C-2 (48), 3 = C-3 (60)
    u8 set = what[6] - '1';
    int num = SEQ_CHORD_NumGet(set);
    for(i=(set == 2) ? 1 : 0; i<num; ++i) {
      char keys[24];
      int k, len = 0;
      u8 chord = (set == 2) ? i : (i | (2 << 5)); // octave 2: root 48
      keys[0] = 0;
      for(k=0; k<6; ++k) {
	s32 note = SEQ_CHORD_NoteGet(k, set, chord);
	if( note < 0 )
	  break;
	len += sprintf(&keys[len], "%s%d", k ? "," : "", (int)note - 48);
      }
      // SEQ_CHORD_NameGet() returns "------" for index 0
      const char *name = (i == 0) ? ((set == 0) ? "Maj.I" : "Pwr5") : SEQ_CHORD_NameGet(set, i);
      if( set == 2 )
	out("chord3=%d name=%s keys=%s", i, ai_trim(buffer, name, 6), keys);
      else
	out("chord%d=%c name=%s keys=%s", set+1, ((i & 0x10) ? 'a' : 'A') + (i & 0x0f), ai_trim(buffer, name, 6), keys);
    }
  } else if( what && strcmp(what, "waves") == 0 ) {
    for(i=0; i<=25; ++i)
      out("lfo_wave=%s", ai_lfo_wave_name(buffer, i));
  } else {
    out("#end error expected scales, grooves, groove <n>, delays, waves, chords1, chords2 or chords3");
    return -1;
  }

  out("#end ok");
  return 0;
}


/////////////////////////////////////////////////////////////////////////////
// Initialisation, called from SEQ_TERMINAL_Init()
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_TERMINAL_AI_Init(u32 mode)
{
  ai_remote_init();

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Called each mS from APP_Tick()
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_TERMINAL_AI_Tick(void)
{
  ai_remote_tick();

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Parser for the terminal command "ai", brkt: strtok_r() context of the command line
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_TERMINAL_AI_Parse(void *_output_function, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  char *separators = " \t";
  char *cmd = strtok_r(NULL, separators, brkt);
  char *arg;
  s32 track;

  if( cmd == NULL || strcmp(cmd, "help") == 0 ) {
    out("ai v%d: commands for AI assistants and scripts", AI_PROTOCOL_VERSION);
    out("  ai info [<track>]: transport, patterns, track settings and layers");
    out("  ai get <track> [par|trg <A..P>] [<from>-<to>] [i<inst>]: step values");
    out("  ai begin <track>: save the track for ai undo (undo=0: not available)");
    out("  ai undo: restore the track saved by ai begin");
    out("  ai set <track> par|trg <A..P> <step> [i<inst>] <value> ...: write steps");
    out("  ai clear <track> [par|trg <A..P>] [i<inst>]: initial values, triggers off");
    out("  ai cfg <track> <key>=<value> ...: length loop dir mode chn transpose octave");
    out("    step_ticks triplets par_<A..P>=<type> cc_<A..P>=<cc|off> note|vel|accent_i<n>");
    out("    div=<16|8t|8d|..> semitones sync_measure manual bus hold sort restart first_note");
    out("    step_trg sustain fwd back replay repeat skip interval (see ai info <track>)");
    out("  ai fx <track> [<key>=<value> ...]: show or set the track effects (echo humanize");
    out("    robotize limit force_scale groove lfo dupl); keys: the output of ai fx <track>");
    out("  ai global [bpm=<2.5..300>] [ramp=<s>] [scale=<n>] [root=keyb|C..B]: show or set");
    out("  ai list scales|grooves|delays|waves|chords1|chords2|chords3: names of the values");
    out("  ai list groove <n|name>: delay, length and velocity offsets of a groove style");
    ai_remote_help(out);
    out("  values of par layers: numbers, or chord1/2 A/2, roll 3D10, roll2 4x24, nth Pl4,");
    out("    probability 75%%, root C#, scale s3, - (off) as shown by ai get");
    out("#end ok");
    return 0;
  }

  if( strcmp(cmd, "info") == 0 ) {
    arg = strtok_r(NULL, separators, brkt);
    track = arg ? ai_get_track(arg) : SEQ_UI_VisibleTrackGet();
    if( track < 0 ) {
      out("#end error track: expected 1..%d", SEQ_CORE_NUM_TRACKS);
      return -1;
    }
    return ai_info(out, track);
  }

  if( strcmp(cmd, "get") == 0 ) {
    if( (track = ai_get_track(strtok_r(NULL, separators, brkt))) < 0 ) {
      out("#end error track: expected 1..%d", SEQ_CORE_NUM_TRACKS);
      return -1;
    }
    return ai_get(out, track, brkt);
  }

  // ai button, enc, lcd, stack
  s32 status;
  if( ai_remote_parse(out, cmd, brkt, &status) )
    return status;

  if( strcmp(cmd, "global") == 0 )
    return ai_global(out, brkt);

  if( strcmp(cmd, "list") == 0 )
    return ai_list(out, brkt);

  if( strcmp(cmd, "fx") == 0 ) {
    if( (track = ai_get_track(strtok_r(NULL, separators, brkt))) < 0 ) {
      out("#end error track: expected 1..%d", SEQ_CORE_NUM_TRACKS);
      return -1;
    }
    return ai_fx(out, track, brkt);
  }

  if( strcmp(cmd, "undo") == 0 ) {
#if AI_UNDO
    s32 undo_track = SEQ_UI_UTIL_UndoTrack();
    if( undo_track >= 0 ) {
      out("track=%d", undo_track+1);
      out("#end ok");
      return 0;
    }
#endif
    out("#end error nothing to undo (ai begin; not available on LPC17 and V4 Lite)");
    return -1;
  }

  if( strcmp(cmd, "begin") == 0 || strcmp(cmd, "set") == 0 || strcmp(cmd, "clear") == 0 || strcmp(cmd, "cfg") == 0 ) {
    if( (track = ai_get_track(strtok_r(NULL, separators, brkt))) < 0 ) {
      out("#end error track: expected 1..%d", SEQ_CORE_NUM_TRACKS);
      return -1;
    }
    if( cmd[0] == 's' )
      return ai_set(out, track, brkt);
    if( cmd[0] == 'c' && cmd[1] == 'l' )
      return ai_clear(out, track, brkt);
    if( cmd[0] == 'c' )
      return ai_cfg(out, track, brkt);
#if AI_UNDO
    out("undo=%d", (SEQ_UI_UTIL_UndoUpdate(track) >= 0) ? 1 : 0);
#else
    out("undo=0");
#endif
    out("#end ok");
    return 0;
  }

  out("#end error unknown command: ai %s", cmd);
  return -1;
}
