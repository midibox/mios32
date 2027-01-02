// $Id$
/*
 * File access functions for MIDIbox CV
 *
 * NOTE: before accessing the SD Card, the upper level function should
 * synchronize with the SD Card semaphore!
 *   MUTEX_SDCARD_TAKE; // to take the semaphore
 *   MUTEX_SDCARD_GIVE; // to release the semaphore
 *
 * ==========================================================================
 *
 *  Copyright (C) 2011 Thorsten Klose (tk@midibox.org)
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

#include "file.h"
#include "tasks.h"
#include "mbcv_file.h"
#include "mbcv_file_b.h"
#include "mbcv_file_p.h"
#include "mbcv_file_hw.h"


/////////////////////////////////////////////////////////////////////////////
// for optional debugging messages via DEBUG_MSG (defined in mios32_config.h)
/////////////////////////////////////////////////////////////////////////////

// Note: verbose level 1 is default - it prints error messages
// and useful info messages during backups
#define DEBUG_VERBOSE_LEVEL 1


/////////////////////////////////////////////////////////////////////////////
// Global variables
/////////////////////////////////////////////////////////////////////////////


/////////////////////////////////////////////////////////////////////////////
// Local variables
/////////////////////////////////////////////////////////////////////////////

static char sd_card_msg[13];


/////////////////////////////////////////////////////////////////////////////
// Initialisation
/////////////////////////////////////////////////////////////////////////////
s32 MBCV_FILE_Init(u32 mode)
{
  s32 status = 0;

  strcpy(sd_card_msg, "SD Card?"); // 12 chars maximum

  status |= FILE_Init(0);
  status |= MBCV_FILE_B_Init(0);
  status |= MBCV_FILE_P_Init(0);
  status |= MBCV_FILE_HW_Init(0);

  return status;
}


/////////////////////////////////////////////////////////////////////////////
// Loads all files
/////////////////////////////////////////////////////////////////////////////
s32 MBCV_FILE_LoadAllFiles(u8 including_hw)
{
  s32 status = 0;

  if( including_hw ) {
    status |= MBCV_FILE_HW_Load();
  }

  status |= MBCV_FILE_B_LoadAllBanks();
  status |= MBCV_FILE_P_Load("DEFAULT");

  return status;
}


/////////////////////////////////////////////////////////////////////////////
// invalidate all file infos
/////////////////////////////////////////////////////////////////////////////
s32 MBCV_FILE_UnloadAllFiles(void)
{
  s32 status = 0;
  status |= MBCV_FILE_B_UnloadAllBanks();
  status |= MBCV_FILE_P_Unload();
  status |= MBCV_FILE_HW_Unload();
  return status;
}


/////////////////////////////////////////////////////////////////////////////
// creates the default files if they don't exist on SD Card
// MUTEX_SDCARD must be taken once by the caller: it's released after each patch, so that
// other tasks don't have to wait until all files are created.
// Don't use a critical section here: no task would be executed until all files are written
/////////////////////////////////////////////////////////////////////////////
s32 MBCV_FILE_CreateDefaultFiles(void)
{
  s32 status;

  // check if patch file exists
  if( !MBCV_FILE_P_Valid() ) {
    // create new one
    DEBUG_MSG("Creating initial DEFAULT.CV2 file\n");

    if( (status=MBCV_FILE_P_Write("DEFAULT")) < 0 ) {
      DEBUG_MSG("Failed to create file! (status: %d)\n", status);
    }
  }

  // check if bank files exist
  // The current settings are only stored once, into the first patch. It's copied into all others:
  // the settings can be changed while the files are created, and this shouldn't affect the patches
  int first_bank = -1;
  int bank;
  for(bank=0; bank<MBCV_FILE_B_NUM_BANKS; ++bank) {
    // less patches if the creation of the file has been interrupted, e.g. by power-off
    int first_patch = MBCV_FILE_B_NumPatchesInFile(bank);

    if( !first_patch || first_patch < MBCV_FILE_B_NumPatches(bank) ) {
      status = 0;
      if( first_patch ) {
	// only add the missing patches, the existing ones aren't touched
	DEBUG_MSG("Completing MBCV_B%d.V2 file\n", bank+1);
      } else {
	// create new one
	DEBUG_MSG("Creating MBCV_B%d.V2 file\n", bank+1);
	status = MBCV_FILE_B_Create(bank);
      }

      if( status < 0 ) {
	DEBUG_MSG("Failed to create file! (status: %d)\n", status);
      } else {
	int patch;
	for(patch=first_patch; patch<MBCV_FILE_B_NumPatches(bank); ++patch) {
	  DEBUG_MSG("Creating MBCV_B%d.V2 patch %c%03d\n", bank+1, 'A'+bank, patch);
	  if( first_patch ) {
	    // normally a default patch. The current settings can't be taken: patch A001 has been loaded
	    status = MBCV_FILE_B_PatchCopy(bank, first_patch-1, bank, patch);
	  } else if( first_bank >= 0 ) {
	    status = MBCV_FILE_B_PatchCopy(first_bank, 0, bank, patch);
	  } else if( (status=MBCV_FILE_B_PatchWrite(bank, patch, 0)) >= 0 && (status=MBCV_FILE_B_Open(bank)) >= 0 ) {
	    first_bank = bank; // the patch can be read now
	  }

	  if( status < 0 ) {
	    DEBUG_MSG("Failed to create patch! (status: %d)\n", status);
	    break; // e.g. SD Card full or removed
	  }

	  MUTEX_SDCARD_GIVE;
	  vTaskDelay(1 / portTICK_RATE_MS);
	  MUTEX_SDCARD_TAKE;
	}
      }
      DEBUG_MSG("done!\n");
    }
  }

  MBCV_FILE_B_LoadAllBanks();

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// sets the SD Card status
// 12 characters max.
// if msg == NULL: ok, no special status, print filename
/////////////////////////////////////////////////////////////////////////////
s32 MBCV_FILE_StatusMsgSet(char *msg)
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
// returns the current SD Card status
// if NULL: ok, no special status, print filename
/////////////////////////////////////////////////////////////////////////////
char *MBCV_FILE_StatusMsgGet(void)
{
  return sd_card_msg[0] ? sd_card_msg : NULL;
}

