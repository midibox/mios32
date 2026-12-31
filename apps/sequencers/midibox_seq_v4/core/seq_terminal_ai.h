// $Id$
/*
 * Terminal commands "ai ..." for AI assistants, scripts and tests
 *
 * ==========================================================================
 *
 *  Copyright (C) 2026 Thorsten Klose (tk@midibox.org)
 *  Licensed for personal non-commercial use only.
 *  All other rights reserved.
 * 
 * ==========================================================================
 */

#ifndef _SEQ_TERMINAL_AI_H
#define _SEQ_TERMINAL_AI_H


/////////////////////////////////////////////////////////////////////////////
// Global definitions
/////////////////////////////////////////////////////////////////////////////

// for terminal_ai_name_t.num: the letters A, B, C, ... are added to the name instead of numbers
#define TERMINAL_AI_LETTERS(n) (0x80 | (n))


/////////////////////////////////////////////////////////////////////////////
// Global Types
/////////////////////////////////////////////////////////////////////////////

// names of buttons and encoders (reusable, see seq_terminal_ai.c)
// a table ends with { NULL, 0, 0 }
typedef struct {
  const char *name;
  u16 id; // number of the (first) button or encoder
  u8 num; // 1: single element, >1: number of elements, 1..<num> is added to the name, or TERMINAL_AI_LETTERS(<num>)
} terminal_ai_name_t;


/////////////////////////////////////////////////////////////////////////////
// Prototypes
/////////////////////////////////////////////////////////////////////////////

extern s32 SEQ_TERMINAL_AI_Init(u32 mode);
extern s32 SEQ_TERMINAL_AI_Tick(void);
extern s32 SEQ_TERMINAL_AI_Parse(void *_output_function, char **brkt);


/////////////////////////////////////////////////////////////////////////////
// Export global variables
/////////////////////////////////////////////////////////////////////////////


#endif /* _SEQ_TERMINAL_AI_H */
