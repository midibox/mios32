// $Id$
/*
 * Terminal commands "ai ..." for AI assistants, scripts and tests
 *
 * ==========================================================================
 *
 *  Copyright (C) 2027 Thorsten Klose (tk@midibox.org)
 *  Licensed for personal non-commercial use only.
 *  All other rights reserved.
 * 
 * ==========================================================================
 */

#ifndef _TERMINAL_AI_H
#define _TERMINAL_AI_H


/////////////////////////////////////////////////////////////////////////////
// Global Types
/////////////////////////////////////////////////////////////////////////////

// names of buttons and encoders (see terminal_ai.c), a table ends with { NULL, 0, 0, 0 }
typedef struct {
  const char *name;
  u16 id;    // number of the (first) button or encoder
  u16 first; // number of the first element in the name
  u16 num;   // 1: single element, >1: number of elements, <first>.. is added to the name
} terminal_ai_name_t;


/////////////////////////////////////////////////////////////////////////////
// Prototypes
/////////////////////////////////////////////////////////////////////////////

extern s32 TERMINAL_AI_Init(u32 mode);
extern s32 TERMINAL_AI_Tick(void);
extern s32 TERMINAL_AI_MatrixTick(void);
extern s32 TERMINAL_AI_MenuTick(void);
extern s32 TERMINAL_AI_Parse(void *_output_function, char **brkt);


#endif /* _TERMINAL_AI_H */
