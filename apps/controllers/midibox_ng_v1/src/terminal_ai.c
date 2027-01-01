// $Id$
/*
 * Terminal commands "ai ..." for AI assistants, scripts and tests: remote control of
 * the buttons, encoders and the menu, and content of the display
 *
 * The output is machine-readable (key=value), every reply ends with the line
 * "#end ok" or "#end error <reason>" (tools/mios32_terminal --send --end).
 * Each line stays below 100 characters (limit of MIOS32_MIDI_SendDebugMessage).
 *
 * Same commands as in MIDIbox SEQ V4 (core/seq_terminal_ai.c). Differences:
 *   - the terminal holds MIDIOUT while it executes a command: it's released as long as
 *     "ai" waits for another task (a button usually sends a MIDI event)
 *   - the menu is handled by the background task
 *
 * ==========================================================================
 *
 *  Copyright (C) 2027 Thorsten Klose (tk@midibox.org)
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
#include <scs.h>

#include "app.h"
#include "tasks.h"
#include "terminal.h"
#include "terminal_ai.h"
#include "mbng_patch.h"
#include "mbng_event.h"
#include "mbng_din.h"
#include "mbng_matrix.h"
#include "mbng_lcd.h"


/////////////////////////////////////////////////////////////////////////////
// Local definitions
/////////////////////////////////////////////////////////////////////////////

// change it with each incompatible change of the commands
#define AI_PROTOCOL_VERSION 1

// max. characters of a display line per output line
#define AI_LCD_MAX_COLUMNS 80

// for ai stack: same defaults as in programming_models/traditional/main.c
#ifndef MIOS32_TASK_HOOKS_STACK_SIZE
#define MIOS32_TASK_HOOKS_STACK_SIZE (configMINIMAL_STACK_SIZE*4)
#endif
#ifndef MIOS32_TASK_MIDI_HOOKS_STACK_SIZE
#define MIOS32_TASK_MIDI_HOOKS_STACK_SIZE (configMINIMAL_STACK_SIZE*4)
#endif

// ids of the buttons
#define AI_ID_BUTTON  0x0000 // + pin
#define AI_ID_SCS     0x1000 // + SCS pin
#define AI_ID_SHIFT   0x10ff // the SCS button behind the soft buttons, depends on their number
#define AI_ID_MATRIX  0x2000 // + 256*matrix + pin

// the names are the ones of the .NGC file: button<n> is hw_id=<n> of EVENT_BUTTON
static const terminal_ai_name_t ai_button_names[] = {
  { "exit",      AI_ID_SCS + SCS_PIN_EXIT,  1 },
  { "soft",      AI_ID_SCS + SCS_PIN_SOFT1, SCS_NUM_MENU_ITEMS },
  { "shift",     AI_ID_SHIFT, 1 },
  { "button",    AI_ID_BUTTON, 4095 },
#define AI_MATRIX(n) { "matrix" #n "_", AI_ID_MATRIX + 256*(n-1), 256 }
  AI_MATRIX(1), AI_MATRIX(2), AI_MATRIX(3), AI_MATRIX(4), AI_MATRIX(5), AI_MATRIX(6), AI_MATRIX(7), AI_MATRIX(8),
  AI_MATRIX(9), AI_MATRIX(10), AI_MATRIX(11), AI_MATRIX(12), AI_MATRIX(13), AI_MATRIX(14), AI_MATRIX(15), AI_MATRIX(16),
  { NULL, 0, 0 }
};
#if MBNG_PATCH_NUM_MATRIX_DIN != 16
# error "Please adapt ai_button_names"
#endif

static const terminal_ai_name_t ai_enc_names[] = {
  { "menu", SCS_ENC_MENU_ID, 1 },
  { "enc",  1, MIOS32_ENC_NUM_MAX-1 },
  { NULL, 0, 0 }
};


/////////////////////////////////////////////////////////////////////////////
// Local variables
/////////////////////////////////////////////////////////////////////////////

// request which is executed by TERMINAL_AI_Tick() or TERMINAL_AI_BackgroundTick(), 0 if there is none
static volatile u32 AHB_SECTION ai_req; // cleared by TERMINAL_AI_Init()
#define AI_REQ_PRESS      (1u << 31)
#define AI_REQ_DEPRESS    (1u << 30)
#define AI_REQ_ENC        (1u << 29)
#define AI_REQ_BACKGROUND (1u << 28) // for the background task; without other flag: nothing to do, just notice it
// button: id in bit 0..15; encoder: number in bit 0..15, increments + 128 in bit 16..23


/////////////////////////////////////////////////////////////////////////////
// Initialisation
/////////////////////////////////////////////////////////////////////////////
s32 TERMINAL_AI_Init(u32 mode)
{
  ai_req = 0;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Called each mS from APP_Tick(), i.e. from the task which also handles the buttons and
// encoders (TASK_Hooks): so the functions run in the same task and in the same way as if
// the control element is used
/////////////////////////////////////////////////////////////////////////////
static void ai_button_notify(u32 id, u32 depressed)
{
  if( id >= AI_ID_MATRIX )
    MBNG_MATRIX_NotifyToggle((id - AI_ID_MATRIX) >> 8, id & 0xff, depressed);
  else
    MBNG_DIN_NotifyToggle(id, depressed);
}

s32 TERMINAL_AI_Tick(void)
{
  u32 req = ai_req;

  if( !req || (req & AI_REQ_BACKGROUND) )
    return 0; // nothing to do

  if( req & AI_REQ_ENC ) {
    int inc = (int)((req >> 16) & 0xff) - 128;
    for(; inc > 0; --inc)
      APP_ENC_NotifyChange(req & 0xffff, 1);
    for(; inc < 0; ++inc)
      APP_ENC_NotifyChange(req & 0xffff, -1);
  } else {
    if( req & AI_REQ_PRESS )
      ai_button_notify(req & 0xffff, 0);
    if( req & AI_REQ_DEPRESS )
      ai_button_notify(req & 0xffff, 1);
  }

  ai_req = 0; // done

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Called from APP_Background() before the display is updated: the menu buttons are
// handled in this task
/////////////////////////////////////////////////////////////////////////////
s32 TERMINAL_AI_BackgroundTick(void)
{
  u32 req = ai_req;

  if( !(req & AI_REQ_BACKGROUND) )
    return 0; // nothing to do

  u32 id = req & 0xffff;
  u8 pin = (id == AI_ID_SHIFT) ? (SCS_PIN_SOFT1 + SCS_NumMenuItemsGet()) : (id - AI_ID_SCS);

  if( req & AI_REQ_PRESS )
    SCS_DIN_NotifyToggle(pin, 0);
  if( req & AI_REQ_DEPRESS )
    SCS_DIN_NotifyToggle(pin, 1);

  ai_req = 0; // done

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Help functions
/////////////////////////////////////////////////////////////////////////////

// the id of a button or encoder, returns -1 if the name isn't in the table (upper or lower case)
static s32 ai_name_parse(const terminal_ai_name_t *t, const char *name)
{
  for(; t->name != NULL; ++t) {
    int len = strlen(t->name);

    if( strncasecmp(name, t->name, len) != 0 )
      continue;

    const char *suffix = &name[len];
    if( t->num == 1 ) {
      if( suffix[0] == 0 )
	return t->id;
    } else if( suffix[0] >= '1' && suffix[0] <= '9' ) {
      char *next;
      long number = strtol(suffix, &next, 10);
      if( *next == 0 && number <= t->num )
	return t->id + number - 1;
    }
  }

  return -1; // not found
}

// prints the names of a table, several per line, e.g. "exit soft1..8 shift"
static void ai_name_list(void *_output_function, const terminal_ai_name_t *t)
{
  void (*out)(char *format, ...) = _output_function;
  char *line = TERMINAL_LineBufferGet();
  int len = 0;

  for(; t->name != NULL; ++t) {
    len += sprintf(&line[len], "%s%s", len ? " " : "", t->name);
    if( t->num > 1 )
      len += sprintf(&line[len], "1..%d", t->num);

    if( len > 60 ) {
      out("%s", line);
      len = 0;
    }
  }
  if( len )
    out("%s", line);
}


// passes a request to another task and waits until it is executed, not longer than 500 mS,
// because no MIDI events are received meanwhile.
// MIDIOUT (taken once by TERMINAL_Parse) is released: the other task needs it for sending
// returns 1 if the request has been executed
static s32 ai_request(u32 req)
{
  int i;

  ai_req = req;
  MUTEX_MIDIOUT_GIVE;
  for(i=0; i<500 && ai_req; ++i)
    vTaskDelay(1 / portTICK_RATE_MS);
  MUTEX_MIDIOUT_TAKE;

  return ai_req ? 0 : 1;
}

// returns the reason if no request is possible, otherwise NULL
static const char *ai_locked(void *_output_function)
{
  if( _output_function != (void *)MIOS32_MIDI_SendDebugMessage )
    return "only available in the MIOS terminal";

  if( ai_req )
    return "busy: the previous function is still running";

  if( !hw_enabled )
    return "busy: the SD card is checked after the startup";

  return NULL;
}


/////////////////////////////////////////////////////////////////////////////
// ai button [<name> [press|depress]]
/////////////////////////////////////////////////////////////////////////////
static s32 ai_button(void *_output_function, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  char *separators = " \t";
  char *name = strtok_r(NULL, separators, brkt);
  char *arg = strtok_r(NULL, separators, brkt);
  u32 req = AI_REQ_PRESS | AI_REQ_DEPRESS;

  if( name == NULL ) {
    ai_name_list(out, ai_button_names);
    out("#end ok");
    return 0;
  }

  s32 id = ai_name_parse(ai_button_names, name);
  if( id < 0 ) {
    out("#end error unknown button '%s' (ai button lists the names)", name);
    return -1;
  }

  if( arg ) {
    if( strcasecmp(arg, "press") == 0 )
      req = AI_REQ_PRESS;
    else if( strcasecmp(arg, "depress") == 0 )
      req = AI_REQ_DEPRESS;
    else {
      out("#end error expected press or depress, or nothing for both");
      return -1;
    }
  }

  const char *locked = ai_locked(out);
  if( locked ) {
    out("#end error %s", locked);
    return -1;
  }

  if( id >= AI_ID_SCS && id < AI_ID_MATRIX )
    req |= AI_REQ_BACKGROUND;

  out("done=%d ai button %s%s%s", ai_request(req | id), name, arg ? " " : "", arg ? arg : "");
  out("#end ok");
  return 0;
}


/////////////////////////////////////////////////////////////////////////////
// ai enc [<name> <increment>]
/////////////////////////////////////////////////////////////////////////////
static s32 ai_enc(void *_output_function, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  char *separators = " \t";
  char *name = strtok_r(NULL, separators, brkt);
  char *arg = strtok_r(NULL, separators, brkt);

  if( name == NULL ) {
    ai_name_list(out, ai_enc_names);
    out("#end ok");
    return 0;
  }

  s32 id = ai_name_parse(ai_enc_names, name);
  if( id < 0 ) {
    out("#end error unknown encoder '%s' (ai enc lists the names)", name);
    return -1;
  }

  char *next = NULL;
  long inc = arg ? strtol(arg, &next, 10) : 0;
  if( inc == 0 || *next || inc < -64 || inc > 64 ) {
    out("#end error increment: expected -64..-1 or 1..64");
    return -1;
  }

  const char *locked = ai_locked(out);
  if( locked ) {
    out("#end error %s", locked);
    return -1;
  }

  out("done=%d ai enc %s %s", ai_request(AI_REQ_ENC | ((inc + 128) << 16) | id), name, arg);
  out("#end ok");
  return 0;
}


/////////////////////////////////////////////////////////////////////////////
// ai lcd
/////////////////////////////////////////////////////////////////////////////
static s32 ai_lcd(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;
  char *line = TERMINAL_LineBufferGet();
  int y;

  const char *locked = ai_locked(out);
  if( locked ) {
    out("#end error %s", locked);
    return -1;
  }

  // wait until the background task has updated the display completely: it notices the first
  // request before the update, and the second one thereafter
  s32 updated = ai_request(AI_REQ_BACKGROUND) && ai_request(AI_REQ_BACKGROUND);

  for(y=0; MBNG_LCD_LineGet(y, line, AI_LCD_MAX_COLUMNS) >= 0; ++y)
    out("lcd%d=|%s|", y+1, line);

  if( !updated ) {
    out("#end error busy: the display isn't updated yet");
    return -1;
  }

  out("#end ok");
  return 0;
}


/////////////////////////////////////////////////////////////////////////////
// ai stack
/////////////////////////////////////////////////////////////////////////////
static s32 ai_stack(void *_output_function)
{
  void (*out)(char *format, ...) = _output_function;

#if !defined(MIOS32_FAMILY_EMULATION)
  // IDLE: APP_Background()
  static const struct {
    const char *name;
    u16 size;
  } tasks[] = {
    { "MIDI_Hooks", MIOS32_TASK_MIDI_HOOKS_STACK_SIZE },
    { "Hooks",      MIOS32_TASK_HOOKS_STACK_SIZE },
    { "uIP",        UIP_TASK_STACK_SIZE },
    { "IDLE",       configMINIMAL_STACK_SIZE*4 },
  };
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


/////////////////////////////////////////////////////////////////////////////
// Parser for the terminal command "ai", brkt: strtok_r() context of the command line
/////////////////////////////////////////////////////////////////////////////
s32 TERMINAL_AI_Parse(void *_output_function, char **brkt)
{
  void (*out)(char *format, ...) = _output_function;
  char *cmd = strtok_r(NULL, " \t", brkt);

  if( cmd == NULL || strcmp(cmd, "help") == 0 ) {
    out("ai v%d: commands for AI assistants, scripts and tests", AI_PROTOCOL_VERSION);
    out("  ai button [<name> [press|depress]]: press a button; no name: list");
    out("    button<n>: hw_id of EVENT_BUTTON; matrix<m>_<n>: pin n of DIN_MATRIX m");
    out("    exit (opens and leaves the menu), soft<n>, shift: buttons of the menu");
    out("  ai enc [<name> <-64..64>]: turn an encoder; no name: list");
    out("    enc<n>: hw_id of EVENT_ENC; menu: encoder of the menu");
    out("  ai lcd: content of the display");
    out("  ai stack: highest stack use of the tasks and free heap");
    out("#end ok");
    return 0;
  }

  if( strcmp(cmd, "button") == 0 )
    return ai_button(out, brkt);
  if( strcmp(cmd, "enc") == 0 )
    return ai_enc(out, brkt);
  if( strcmp(cmd, "lcd") == 0 )
    return ai_lcd(out);
  if( strcmp(cmd, "stack") == 0 )
    return ai_stack(out);

  out("#end error unknown command: ai %s", cmd);
  return -1;
}
