// $Id$
//! \defgroup MBNG_FILE
//! File access functions for MIDIbox NG
//! 
//! NOTE: before accessing the SD Card, the upper level function should
//! synchronize with the SD Card semaphore!
//!   MUTEX_SDCARD_TAKE; // to take the semaphore
//!   MUTEX_SDCARD_GIVE; // to release the semaphore
//! \{
/* ==========================================================================
 *
 *  Copyright (C) 2012 Thorsten Klose (tk@midibox.org)
 *  Licensed for personal non-commercial use only.
 *  All other rights reserved.
 * 
 * ==========================================================================
 */

/////////////////////////////////////////////////////////////////////////////
//! Include files
/////////////////////////////////////////////////////////////////////////////

#include <mios32.h>
#include <string.h>
#include <tasks.h>

#include "file.h"
#include "mbng_file.h"
#include "mbng_file_c.h"
#include "mbng_file_l.h"
#include "mbng_file_s.h"
#include "mbng_file_k.h"
#include "mbng_file_r.h"
#include "mbng_event.h"


/////////////////////////////////////////////////////////////////////////////
//! for optional debugging messages via DEBUG_MSG (defined in mios32_config.h)
/////////////////////////////////////////////////////////////////////////////

// Note: verbose level 1 is default - it prints error messages
// and useful info messages during backups
#define DEBUG_VERBOSE_LEVEL 1


/////////////////////////////////////////////////////////////////////////////
//! Global variables
/////////////////////////////////////////////////////////////////////////////


/////////////////////////////////////////////////////////////////////////////
//! Local variables
/////////////////////////////////////////////////////////////////////////////

static char sd_card_msg[13];


/////////////////////////////////////////////////////////////////////////////
//! Initialisation
/////////////////////////////////////////////////////////////////////////////
s32 MBNG_FILE_Init(u32 mode)
{
  s32 status = 0;

  strcpy(sd_card_msg, "SD Card?"); // 12 chars maximum

  status |= FILE_Init(0);
  status |= MBNG_FILE_C_Init(0);
  status |= MBNG_FILE_L_Init(0);
  status |= MBNG_FILE_S_Init(0);
  status |= MBNG_FILE_R_Init(0);

  return status;
}


/////////////////////////////////////////////////////////////////////////////
//! Loads all files
/////////////////////////////////////////////////////////////////////////////
s32 MBNG_FILE_LoadAllFiles(u8 including_hw)
{
  s32 status = 0;

  if( including_hw ) {
    //status |= MBNG_FILE_HW_Load();
  }

  status |= MBNG_FILE_C_Load("DEFAULT");
  status |= MBNG_FILE_L_Load("DEFAULT");
  status |= MBNG_FILE_S_Load("DEFAULT", -1);
  status |= MBNG_FILE_K_Load("DEFAULT");
  //status |= MBNG_FILE_R_Load("DEFAULT");
  status |= MBNG_FILE_R_ReadRequest("DEFAULT", 0, 0, 0);

  return status;
}


/////////////////////////////////////////////////////////////////////////////
//! invalidate all file infos
/////////////////////////////////////////////////////////////////////////////
s32 MBNG_FILE_UnloadAllFiles(void)
{
  s32 status = 0;
  status |= MBNG_FILE_C_Unload();
  status |= MBNG_FILE_L_Unload();
  status |= MBNG_FILE_S_Unload();
  status |= MBNG_FILE_K_Unload();
  status |= MBNG_FILE_R_Unload();
  return status;
}


/////////////////////////////////////////////////////////////////////////////
//! creates the default files if they don't exist on SD Card
//! MIDIOUT, LCD and SDCARD have to be taken by the caller. No critical section: writing takes
//! some time, received MIDI data would get lost
/////////////////////////////////////////////////////////////////////////////
s32 MBNG_FILE_CreateDefaultFiles(void)
{
  s32 status;

  // check if configuration file exists
  if( !MBNG_FILE_C_Valid() ) {
    // create new one
    DEBUG_MSG("Creating initial DEFAULT.NGC file\n");

    if( (status=MBNG_FILE_C_Write("DEFAULT")) < 0 ) {
      DEBUG_MSG("Failed to create file! (status: %d)\n", status);
    } else {
      DEBUG_MSG("Initial DEFAULT.NGC file has been created.\n");
    }
  }

  // check if label file exists
  if( !MBNG_FILE_L_Valid() ) {
    // create new one
    DEBUG_MSG("Creating initial DEFAULT.NGL file\n");

    if( (status=MBNG_FILE_L_Write("DEFAULT")) < 0 ) {
      DEBUG_MSG("Failed to create file! (status: %d)\n", status);
    } else {
      DEBUG_MSG("Initial DEFAULT.NGL file has been created.\n");
    }
  }

  // check if snapshot file exists
  if( !MBNG_FILE_S_Valid() ) {
    // create new one
    DEBUG_MSG("Creating initial DEFAULT.NGS file\n");

    if( (status=MBNG_FILE_S_Write("DEFAULT", -1)) < 0 ) {
      DEBUG_MSG("Failed to create file! (status: %d)\n", status);
    } else {
      DEBUG_MSG("Initial DEFAULT.NGS file has been created.\n");
    }
  }

  // check if snapshot file exists
  if( !MBNG_FILE_K_Valid() ) {
    // create new one
    DEBUG_MSG("Creating initial DEFAULT.NGK file\n");

    if( (status=MBNG_FILE_K_Write("DEFAULT")) < 0 ) {
      DEBUG_MSG("Failed to create file! (status: %d)\n", status);
    } else {
      DEBUG_MSG("Initial DEFAULT.NGK file has been created.\n");
    }
  }

  // check if snapshot file exists
  if( !MBNG_FILE_R_Valid() ) {
    // nothing to do - run scripts are optional
  }

  // select the first bank
  MBNG_EVENT_SelectedBankSet(1);

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
//! sets the SD Card status
//! 12 characters max.
//! if msg == NULL: ok, no special status, print filename
/////////////////////////////////////////////////////////////////////////////
s32 MBNG_FILE_StatusMsgSet(char *msg)
{
  if( msg == NULL ) {
    sd_card_msg[0] = 0;
  } else {
    memcpy(sd_card_msg, msg, 13);
    sd_card_msg[12] = 0; // ensure that terminator set
  }

  return 0;
}

/////////////////////////////////////////////////////////////////////////////
//! \returns the current SD Card status
//! if NULL: ok, no special status, print filename
/////////////////////////////////////////////////////////////////////////////
char *MBNG_FILE_StatusMsgGet(void)
{
  return sd_card_msg[0] ? sd_card_msg : NULL;
}


//! \}
