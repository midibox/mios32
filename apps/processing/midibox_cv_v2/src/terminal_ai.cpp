// $Id$
/*
 * Terminal commands "ai ..." for AI assistants, scripts and tests: remote control of
 * the buttons, encoders and the menu, and content of the display
 *
 * The output is machine-readable (key=value), every reply ends with the line
 * "#end ok" or "#end error <reason>" (tools/mios32_terminal --send --end).
 * Each line stays below 100 characters (limit of MIOS32_MIDI_SendDebugMessage).
 *
 * Same commands as in MIDIbox SEQ V4 (core/seq_terminal_ai.c), MIDIbox NG and MIDIO128 V3
 * (src/terminal_ai.c). Differences:
 *   - the terminal holds SDCARD and MIDIOUT while it executes a command: they are released
 *     as long as "ai" waits for another task (a button can load a patch and send NRPNs)
 *   - buttons and encoders are handled by TASK_Hooks, the menu buttons by TASK_Period_1mS_LP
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
#include <scs_lcd.h>

#include "app.h"
#include "tasks.h"
#include "terminal.h"
#include "terminal_ai.h"
#include "uip_task.h"
#include "mbcv_button.h"
#include "mbcv_enc.h"
#include "mbcv_lre.h"
#include "mbcv_file_hw.h"


/////////////////////////////////////////////////////////////////////////////
// Local definitions
/////////////////////////////////////////////////////////////////////////////

// change it with each incompatible change of the commands
#define AI_PROTOCOL_VERSION 1

// for ai stack: same defaults as in programming_models/traditional/main.c
#ifndef MIOS32_TASK_HOOKS_STACK_SIZE
#define MIOS32_TASK_HOOKS_STACK_SIZE (configMINIMAL_STACK_SIZE*4)
#endif
#ifndef MIOS32_TASK_MIDI_HOOKS_STACK_SIZE
#define MIOS32_TASK_MIDI_HOOKS_STACK_SIZE (configMINIMAL_STACK_SIZE*4)
#endif

// ids of the buttons
#define AI_ID_DIN      0x0000 // + pin, the button matrix starts at 16*8
#define AI_ID_SCS      0x1000 // + SCS pin
#define AI_ID_FUNCTION 0x2000 // + 64*function + index

// buttons with the function names of MBCV_HW.CV2 (also if no pin is assigned):
//   exit, shift, soft1..4, cv1..8, encbank1..8, cvencbank1..8 (CV_AND_ENCBANK), lfo1..2, env1..2,
//   scope1..4, key1..17 (KEYBOARD_C1..KEYBOARD_E2)
// din<n>: pin of the DIN shift registers, counted from 0 (SR 1, pin 0: din0)
// matrix<n>: pin of the button matrix, counted from 0 (SR M1, pin 0: matrix0)
#define AI_FUNCTION(name) (AI_ID_FUNCTION + 64*MBCV_BUTTON_FUNCTION_##name)
static const terminal_ai_name_t ai_button_names[] = {
  { "exit",      AI_ID_SCS + SCS_PIN_EXIT,    1, 1 },
  { "soft",      AI_ID_SCS + SCS_PIN_SOFT1,   1, SCS_NUM_MENU_ITEMS },
  { "shift",     AI_ID_SCS + SCS_PIN_SOFT5,   1, 1 },
  { "cv",        AI_FUNCTION(CV),             1, CV_SE_NUM },
  { "encbank",   AI_FUNCTION(ENCBANK),        1, MBCV_LRE_NUM_BANKS },
  { "cvencbank", AI_FUNCTION(CV_AND_ENCBANK), 1, CV_SE_NUM },
  { "lfo",       AI_FUNCTION(LFO),            1, 2 },
  { "env",       AI_FUNCTION(ENV),            1, 2 },
  { "scope",     AI_FUNCTION(SCOPE),          1, CV_SCOPE_NUM },
  { "key",       AI_FUNCTION(KEYBOARD),       1, MBCV_BUTTON_KEYBOARD_KEYS_NUM },
  { "din",       AI_ID_DIN,                   0, 16*8 },
  { "matrix",    AI_ID_DIN + 16*8,            0, MBCV_BUTTON_MATRIX_ROWS*MBCV_BUTTON_MATRIX_COLUMNS },
  { NULL, 0, 0, 0 }
};
#if SCS_NUM_MENU_ITEMS != 4
# error "Please adapt ai_button_names"
#endif

// lre1..32: LRE1_ENC1..16 and LRE2_ENC1..16, function of the selected encoder bank
static const terminal_ai_name_t ai_enc_names[] = {
  { "menu", SCS_ENC_MENU_ID,  1, 1 },
  { "lre",  1 + MBCV_ENC_NUM, 1, MBCV_LRE_NUM_ENC },
  { NULL, 0, 0, 0 }
};


/////////////////////////////////////////////////////////////////////////////
// Local variables
/////////////////////////////////////////////////////////////////////////////

// request which is executed by one of the TERMINAL_AI_*Tick() functions, 0 if there is none
static volatile u32 ai_req;
#define AI_REQ_PRESS      (1u << 31)
#define AI_REQ_DEPRESS    (1u << 30)
#define AI_REQ_ENC        (1u << 29)
#define AI_REQ_MENU       (1u << 28) // for TERMINAL_AI_MenuTick(); without other flag: nothing to do, just notice it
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
// Same as if the button is pressed or depressed
/////////////////////////////////////////////////////////////////////////////
static void ai_button_toggle(u16 id, u8 depressed)
{
  if( id >= AI_ID_FUNCTION ) {
    id -= AI_ID_FUNCTION;
    MBCV_BUTTON_FunctionExec((mbcv_button_function_t)(id / 64), id % 64, depressed);
  } else {
    APP_DIN_NotifyToggle(id - AI_ID_DIN, depressed);
  }
}


/////////////////////////////////////////////////////////////////////////////
// Called each mS from APP_Tick(), i.e. from the task which also handles the DIN pins and
// encoders (TASK_Hooks): so the functions run in the same task and in the same way as if
// the control element is used
/////////////////////////////////////////////////////////////////////////////
s32 TERMINAL_AI_Tick(void)
{
  u32 req = ai_req;

  if( !req || (req & AI_REQ_MENU) )
    return 0; // nothing to do

  if( req & AI_REQ_ENC ) {
    int inc = (int)((req >> 16) & 0xff) - 128;
    for(; inc > 0; --inc)
      APP_ENC_NotifyChange(req & 0xffff, 1);
    for(; inc < 0; ++inc)
      APP_ENC_NotifyChange(req & 0xffff, -1);
  } else {
    if( req & AI_REQ_PRESS )
      ai_button_toggle(req & 0xffff, 0);
    if( req & AI_REQ_DEPRESS )
      ai_button_toggle(req & 0xffff, 1);
  }

  ai_req = 0; // done

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Called each mS from TASK_Period_1mS_LP, which also handles the menu buttons at J10 and
// the display
/////////////////////////////////////////////////////////////////////////////
s32 TERMINAL_AI_MenuTick(void)
{
  u32 req = ai_req;

  if( !(req & AI_REQ_MENU) )
    return 0; // nothing to do

  if( req & AI_REQ_PRESS )
    SCS_DIN_NotifyToggle((req & 0xffff) - AI_ID_SCS, 0);
  if( req & AI_REQ_DEPRESS )
    SCS_DIN_NotifyToggle((req & 0xffff) - AI_ID_SCS, 1);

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
    } else if( suffix[0] >= '0' && suffix[0] <= '9' ) {
      char *next;
      long number = strtol(suffix, &next, 10);
      if( *next == 0 && number >= t->first && number < (t->first + t->num) )
	return t->id + number - t->first;
    }
  }

  return -1; // not found
}

// prints the names of a table, several per line, e.g. "exit soft1..8 shift"
static void ai_name_list(void *_output_function, const terminal_ai_name_t *t)
{
  void (*out)(const char *format, ...) = (void (*)(const char *, ...))_output_function;
  char *line = TERMINAL_LineBufferGet();
  int len = 0;

  for(; t->name != NULL; ++t) {
    len += sprintf(&line[len], "%s%s", len ? " " : "", t->name);
    if( t->num > 1 )
      len += sprintf(&line[len], "%d..%d", t->first, t->first + t->num - 1);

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
// SDCARD and MIDIOUT (taken once by TERMINAL_Parse) are released: the other task needs them
// for sending and recording
// returns 1 if the request has been executed
static s32 ai_request(u32 req)
{
  int i;

  ai_req = req;
  MUTEX_MIDIOUT_GIVE;
  MUTEX_SDCARD_GIVE;
  for(i=0; i<500 && ai_req; ++i)
    vTaskDelay(1 / portTICK_RATE_MS);
  MUTEX_SDCARD_TAKE;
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

  if( !MBCV_FILE_HW_ConfigLocked() )
    return "busy: MBCV_HW.CV2 is read after the startup";

  return NULL;
}


/////////////////////////////////////////////////////////////////////////////
// ai button [<name> [press|depress]]
/////////////////////////////////////////////////////////////////////////////
static s32 ai_button(void *_output_function, char **brkt)
{
  void (*out)(const char *format, ...) = (void (*)(const char *, ...))_output_function;
  char *separators = " \t";
  char *name = strtok_r(NULL, separators, brkt);
  char *arg = strtok_r(NULL, separators, brkt);
  u32 req = AI_REQ_PRESS | AI_REQ_DEPRESS;

  if( name == NULL ) {
    ai_name_list((void *)out, ai_button_names);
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

  const char *locked = ai_locked((void *)out);
  if( locked ) {
    out("#end error %s", locked);
    return -1;
  }

  if( id >= AI_ID_SCS && id < AI_ID_FUNCTION )
    req |= AI_REQ_MENU;

  out("done=%d ai button %s%s%s", ai_request(req | id), name, arg ? " " : "", arg ? arg : "");
  out("#end ok");
  return 0;
}


/////////////////////////////////////////////////////////////////////////////
// ai enc [<name> <increment>]
/////////////////////////////////////////////////////////////////////////////
static s32 ai_enc(void *_output_function, char **brkt)
{
  void (*out)(const char *format, ...) = (void (*)(const char *, ...))_output_function;
  char *separators = " \t";
  char *name = strtok_r(NULL, separators, brkt);
  char *arg = strtok_r(NULL, separators, brkt);

  if( name == NULL ) {
    ai_name_list((void *)out, ai_enc_names);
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

  const char *locked = ai_locked((void *)out);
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
  void (*out)(const char *format, ...) = (void (*)(const char *, ...))_output_function;
  char *line = TERMINAL_LineBufferGet();
  int columns = SCS_NumMenuItemsGet() * SCS_MENU_ITEM_WIDTH;
  int i, y;
  s32 updated = 0;

  const char *locked = ai_locked((void *)out);
  if( locked ) {
    out("#end error %s", locked);
    return -1;
  }

  // wait until the display has been updated completely: the menu task notices the first request
  // before the update, and the second one thereafter. Repeat it if the next update has
  // already been started meanwhile
  for(i=0; i<10 && !updated; ++i) {
    if( !ai_request(AI_REQ_MENU) || !ai_request(AI_REQ_MENU) )
      break;

    s32 status;
    updated = 1;
    for(y=0; (status=SCS_LCD_BufferGet(line, y, columns)) >= 0; ++y)
      if( !status )
	updated = 0;
  }

  for(y=0; SCS_LCD_BufferGet(line, y, columns) >= 0; ++y) {
    line[columns] = 0;
    out("lcd%d=|%s|", y+1, line);
  }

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
  void (*out)(const char *format, ...) = (void (*)(const char *, ...))_output_function;

#if !defined(MIOS32_FAMILY_EMULATION)
  static const struct {
    const char *name;
    u16 size;
  } tasks[] = {
    { "MIDI_Hooks", MIOS32_TASK_MIDI_HOOKS_STACK_SIZE },
    { "Hooks",      MIOS32_TASK_HOOKS_STACK_SIZE },
    { "1mS",        configMINIMAL_STACK_SIZE*4 }, // see tasks.c
    { "1mS_LP",     configMINIMAL_STACK_SIZE*4 },
    { "1mS_LP2",    configMINIMAL_STACK_SIZE*4 },
    { "1mS_SD",     configMINIMAL_STACK_SIZE*4 },
    { "uIP",        UIP_TASK_STACK_SIZE },
  };
  int i;

  for(i=0; i<(int)(sizeof(tasks)/sizeof(tasks[0])); ++i) {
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
  void (*out)(const char *format, ...) = (void (*)(const char *, ...))_output_function;
  char *cmd = strtok_r(NULL, " \t", brkt);

  if( cmd == NULL || strcmp(cmd, "help") == 0 ) {
    out("ai v%d: commands for AI assistants, scripts and tests", AI_PROTOCOL_VERSION);
    out("  ai button [<name> [press|depress]]: press a button; no name: list");
    out("    exit, soft<n>, shift: menu; cv<n>, key<n>, ...: functions as in MBCV_HW.CV2");
    out("    din<n>, matrix<n>: pin of the shift registers, of the button matrix, from 0");
    out("  ai enc [<name> <-64..64>]: turn an encoder (menu, lre<n>); no name: list");
    out("  ai lcd: content of the display");
    out("  ai stack: highest stack use of the tasks and free heap");
    out("#end ok");
    return 0;
  }

  if( strcmp(cmd, "button") == 0 )
    return ai_button((void *)out, brkt);
  if( strcmp(cmd, "enc") == 0 )
    return ai_enc((void *)out, brkt);
  if( strcmp(cmd, "lcd") == 0 )
    return ai_lcd((void *)out);
  if( strcmp(cmd, "stack") == 0 )
    return ai_stack((void *)out);

  out("#end error unknown command: ai %s", cmd);
  return -1;
}
