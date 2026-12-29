// $Id$
//! \defgroup MIOS32_ENC
//!
//! Rotary Encoder functions for MIOS32
//!
//! \{
/* ==========================================================================
 *
 *  Copyright (C) 2008 Thorsten Klose (tk@midibox.org)
 *  Licensed for personal non-commercial use only.
 *  All other rights reserved.
 * 
 * ==========================================================================
 */

/////////////////////////////////////////////////////////////////////////////
// Include files
/////////////////////////////////////////////////////////////////////////////

#include <mios32.h>

// this module can be optionally disabled in a local mios32_config.h file (included from mios32.h)
#if !defined(MIOS32_DONT_USE_ENC)

/////////////////////////////////////////////////////////////////////////////
// Local types
/////////////////////////////////////////////////////////////////////////////

// detented encoders: a step in the opposite direction which can't be
// distinguished from contact bounce by the position is counted after the
// encoder has stayed in the new state for this number of scans (1..3)
#ifndef MIOS32_ENC_DEBOUNCE_SCANS
#define MIOS32_ENC_DEBOUNCE_SCANS 3
#endif

typedef union {
  unsigned long long ALL;
  struct {
    u8 act1:1;		 // current status of pin 1
    u8 act2:1;		 // current status of pin 2
    u8 last1:1;		 // last status of pin 1
    u8 last2:1;		 // last status of pin 2
    u8 decinc:1;	 // 1 if last action was decrement, 0 if increment
    s8 incrementer:8;	 // the incrementer
    u8 accelerator:8;	 // the accelerator for encoder speed detetion
    u8 prev_state_dec:4; // last INC state
    u8 prev_state_inc:4; // last DEC state	
    u8 prev_acc:8;	 // last acceleration value, for smoothing out sudden acceleration changes
    u8 predivider:4;	 // predivider for SLOW mode
    u8 moved_valid:1;	 // detented only: "moved" is valid (a step has been taken since the init or a missed state)
    u8 moved_dec:1;	 // detented only: 1 if the last step was a DEC, 0 if INC
    u8 pending:1;	 // detented only: a step waits for debouncing
    u8 pending_dec:1;	 // detented only: 1 if the pending step is a DEC, 0 if INC
    u8 pending_count:1;	 // detented only: 1 if the pending step will be counted, 0 if it was dropped by the plausibility check
    s8 moved:4;		 // detented only: edges moved since the last step (-8..7)
    u8 pending_timer:2;	 // detented only: scans until the pending step is counted
  };
  struct {
    u8 act12:2;  // combines act1/act2
    u8 last12:2; // combines last1/last2
  };
  struct {
    u8 state:4;  // combines act1/act2/last1/last2
  };
} enc_state_t;


/////////////////////////////////////////////////////////////////////////////
  // Local variables
  /////////////////////////////////////////////////////////////////////////////

mios32_enc_config_t enc_config[MIOS32_ENC_NUM_MAX];

enc_state_t enc_state[MIOS32_ENC_NUM_MAX];


/////////////////////////////////////////////////////////////////////////////
//! Initializes encoder driver
//! \param[in] mode currently only mode 0 supported
//! \return < 0 if initialisation failed
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_ENC_Init(u32 mode)
{
  u8 i;

  // currently only mode 0 supported
  if( mode != 0 )
    return -1; // unsupported mode

  // clear encoder variables
  for(i=0; i<MIOS32_ENC_NUM_MAX; ++i) {
    enc_config[i].cfg.type = DISABLED; // disable encoder

    enc_state[i].state = 0xf; // all pins released
    enc_state[i].decinc = 0;
    enc_state[i].incrementer = 0;
    enc_state[i].accelerator = 0;
    enc_state[i].prev_state_dec = 0;
    enc_state[i].prev_state_inc = 0;
    enc_state[i].prev_acc = 0;
    enc_state[i].predivider = 0;
    enc_state[i].moved_valid = 0;
    enc_state[i].moved = 0;
    enc_state[i].moved_dec = 0;
    enc_state[i].pending = 0;
    enc_state[i].pending_dec = 0;
    enc_state[i].pending_count = 0;
    enc_state[i].pending_timer = 0;
  }

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
//! Configures Encoder
//! \param[in] encoder encoder number (0..MIOS32_ENC_NUM_MAX-1)
//! \param[in] config a structure with following members:
//! <UL>
//!   <LI>enc_config.cfg.type: encoder type (DISABLED/NON_DETENTED/DETENTED1..3)<BR>
//!   <LI>enc_config.cfg.speed encoder speed mode (NORMAL/FAST/SLOW)<BR>
//!   <LI>enc_config.cfg.speed_par speed parameter (0-7)<BR>
//!   <LI>enc_config.cfg.sr shift register (1-16) or application control (0) for the case that encoders are directly connected to GPIO pins<BR>
//!   <LI>enc_config.cfg.pos pin position of first pin (0, 2, 4 or 6).<BR>
//!       If an odd number is specified (1, 3, 5 or 7), the pins will be reversed!<BR>
//! </UL>
//! \return < 0 if initialisation failed
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_ENC_ConfigSet(u32 encoder, mios32_enc_config_t config)
{
  // encoder number valid?
  if( encoder >= MIOS32_ENC_NUM_MAX )
    return -1; // invalid number

  // take over new configuration
  enc_config[encoder] = config;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
//! Returns encoder configuration
//! \param[in] encoder encoder number (0..MIOS32_ENC_NUM_MAX-1)
//! \return enc_config.cfg.type encoder type (DISABLED/NON_DETENTED/DETENTED1..3)
//! \return enc_config.cfg.speed encoder speed mode (NORMAL/FAST/SLOW)
//! \return enc_config.cfg.speed_par speed parameter (0-7)
//! \return enc_config.cfg.sr shift register (1-16) or application control (0) for the case that encoders are directly connected to GPIO pins
//! \return enc_config.cfg.pos pin position of first pin (0, 2, 4 or 6)<BR>If an odd number is specified (1, 3, 5 or 7), the pins will be reversed!<BR>

/////////////////////////////////////////////////////////////////////////////
mios32_enc_config_t MIOS32_ENC_ConfigGet(u32 encoder)
{
  // encoder number valid?
  if( encoder >= MIOS32_ENC_NUM_MAX ) {
    const mios32_enc_config_t dummy = { .cfg.type=DISABLED, .cfg.speed=NORMAL, .cfg.speed_par=0, .cfg.sr=0, .cfg.pos=0 };
    return dummy;
  }

  return enc_config[encoder];
}


/////////////////////////////////////////////////////////////////////////////
//! This function can be called from an application to update the state of
//! an encoder that isn't connected to the SRIO chain (in this case, the
//! appr. enc_config.cfg.sr field has to be set to 0!)
//!
//! Usage examples can be found in following tutorials: 014b_enc_j5_relative
//! and 015b_enc_j5_absolute
//! \param[in] encoder encoder number (0..MIOS32_ENC_NUM_MAX-1)
//! \param[in] new_state two bits with the new encoder pin values
//! \return < 0 on errors
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_ENC_StateSet(u32 encoder, u8 new_state)
{
  // encoder number valid?
  if( encoder >= MIOS32_ENC_NUM_MAX )
    return -1; // invalid number

  // this operation should be atomic
  MIOS32_IRQ_Disable();
  enc_state_t *enc_state_ptr = &enc_state[encoder];
  enc_state_ptr->last12 = enc_state_ptr->act12;
  enc_state_ptr->act12 = new_state;
  MIOS32_IRQ_Enable();

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
//! This function is only intented for debugging purposes - it returns
//! the current state of the given encoder.
//! \param[in] encoder encoder number (0..MIOS32_ENC_NUM_MAX-1)
//! \return < 0 on errors
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_ENC_StateGet(u32 encoder)
{
  // encoder number valid?
  if( encoder >= MIOS32_ENC_NUM_MAX )
    return -1; // invalid number

  // return current state
  return enc_state[encoder].act12;
}


/////////////////////////////////////////////////////////////////////////////
// Local function of MIOS32_ENC_UpdateStates(): counts one step
// \param[in] dec 1 for DEC, 0 for INC
/////////////////////////////////////////////////////////////////////////////
static void MIOS32_ENC_CountStep(enc_state_t *enc_state_ptr, mios32_enc_config_t *enc_config_ptr, u8 dec)
{
  s32 predivider;
  s32 acc;

  // memorize DEC/INC
  enc_state_ptr->decinc = dec;

  // limit maximum increase of accelerator
  if( (int)enc_state_ptr->accelerator - (int)enc_state_ptr->prev_acc > 20) {
    enc_state_ptr->accelerator = enc_state_ptr->prev_acc + 20;
  }

  // branch depending on speed mode
  switch( enc_config_ptr->cfg.speed ) {
  case FAST: {
    // this mask leads to an improved "feeling": we've only 4 speed stages anymore, which especially means that the faster increments won't start so early
    // see also http://midibox.org/forums/topic/18820-optimizing-encoder-behavior-in-mbsid-firmware/?p=164539
    u32 speed = enc_state_ptr->accelerator & 0xc0;
    if( (acc=(speed >> (7-enc_config_ptr->cfg.speed_par))) == 0 )
      acc = 1;
    if( dec ) {
      int new_incrementer = enc_state_ptr->incrementer - acc;
      if( new_incrementer < -70 ) // avoid overrun
	new_incrementer = -70;
      enc_state_ptr->incrementer = new_incrementer;
    } else {
      int new_incrementer = enc_state_ptr->incrementer + acc;
      if( new_incrementer > 70 ) // avoid overrun
	new_incrementer = 70;
      enc_state_ptr->incrementer = new_incrementer;
    }
  } break;

  case SLOW:
    if( dec ) {
      predivider = enc_state_ptr->predivider - (enc_config_ptr->cfg.speed_par+1);
      // increment on 4bit underrun
      if( predivider < 0 )
	--enc_state_ptr->incrementer;
    } else {
      predivider = enc_state_ptr->predivider + (enc_config_ptr->cfg.speed_par+1);
      // increment on 4bit overrun
      if( predivider >= 16 )
	++enc_state_ptr->incrementer;
    }
    enc_state_ptr->predivider = predivider;
    break;

  default: // NORMAL
    if( dec )
      --enc_state_ptr->incrementer;
    else
      ++enc_state_ptr->incrementer;
    break;
  }
  // save last acceleration value
  enc_state_ptr->prev_acc = enc_state_ptr->accelerator;

  // set accelerator to max value (will be decremented on each tick, so that the encoder speed can be determined)
  enc_state_ptr->accelerator = 0xff;

  // save last state to compare whether the state changed in the next run
  if( dec )
    enc_state_ptr->prev_state_dec = enc_state_ptr->state;
  else
    enc_state_ptr->prev_state_inc = enc_state_ptr->state;

  // detented encoder: count the movement from here
  enc_state_ptr->moved_valid = 1;
  enc_state_ptr->moved = 0;
  enc_state_ptr->moved_dec = dec;
}


/////////////////////////////////////////////////////////////////////////////
// Local function of MIOS32_ENC_UpdateStates(): takes over the pending step
// of a detented encoder (the encoder hasn't bounced back): counts it as if
// it had been counted at its edge, or - if it was dropped by the plausibility
// check - only counts the movement from there
// \param[in] elapsed scans since the edge
/////////////////////////////////////////////////////////////////////////////
static void MIOS32_ENC_TakePendingStep(enc_state_t *enc_state_ptr, mios32_enc_config_t *enc_config_ptr, u8 elapsed)
{
  enc_state_ptr->pending = 0;

  if( !enc_state_ptr->pending_count ) {
    enc_state_ptr->moved_valid = 1;
    enc_state_ptr->moved = 0;
    enc_state_ptr->moved_dec = enc_state_ptr->pending_dec;
    return;
  }

  // accelerator at the time of the edge
  s32 accelerator = enc_state_ptr->accelerator + elapsed;
  enc_state_ptr->accelerator = (accelerator > 0xff) ? 0xff : accelerator;

  MIOS32_ENC_CountStep(enc_state_ptr, enc_config_ptr, enc_state_ptr->pending_dec);

  // decrement the accelerator for the elapsed scans
  enc_state_ptr->accelerator -= elapsed;
}


/////////////////////////////////////////////////////////////////////////////
//! This function has to be called after a SRIO scan to update encoder states
//! \return < 0 on errors
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_ENC_UpdateStates(void)
{
  u8 enc;

  // check all encoders
  // Note: scanning of 64 encoders takes ca. 30 uS @ 72 MHz :-)
  for(enc=0; enc<MIOS32_ENC_NUM_MAX; ++enc) {
    mios32_enc_config_t *enc_config_ptr = &enc_config[enc];

    // skip if encoder not configured
    if( enc_config_ptr->cfg.type == DISABLED )
      continue;

    enc_state_t *enc_state_ptr = &enc_state[enc];

    // decrement accelerator until it is zero (used to determine rotation speed)
    if( enc_state_ptr->accelerator )
      --enc_state_ptr->accelerator;

    // take over encoder state from SRIO handler if SR != 0
    // (if SR configured with 0 we expect that the state is controlled from application, e.g. by scanning GPIOs)
    if( enc_config_ptr->cfg.sr != 0 ) {
      // check if encoder state has been changed, and clear changed flags, so that the changes won't be propagated to DIN handler
      u8 sr = enc_config_ptr->cfg.sr-1;
      u8 pos = enc_config_ptr->cfg.pos;
      u8 pos_normalized = pos & 6; // (0, 2, 4 or 6)
      u8 changed_mask = 3 << pos_normalized; // note: by checking mios32_srio_din_changed[sr] directly, we speed up the scanning of unmoved encoders by factor 3!
      enc_state_ptr->last12 = enc_state_ptr->act12;
      if( (mios32_srio_din_changed[sr] & changed_mask) && MIOS32_DIN_SRChangedGetAndClear(sr, changed_mask) ) {
	u8 state = (mios32_srio_din[sr] >> pos_normalized) & 3;
	if( pos & 1 ) { // swap pins?
	  state = ((state << 1) & 2) | (state >> 1);
	}
	enc_state_ptr->act12 = state;
      }
    }

    // new encoder state?
    mios32_enc_type_t enc_type = enc_config_ptr->cfg.type;
    u8 changed = enc_state_ptr->last12 != enc_state_ptr->act12;
    s32 edge = 0; // detented only: +1 for an edge in INC direction, -1 for an edge in DEC direction

    // Contact bounce filter for detented encoders:
    // Contact bounce toggles a pin back and forth (S->P->S...). On the edge
    // which counts a step this would count the same step again, and on the
    // edge which leaves a detent the backwards transition can be a counting
    // edge of the opposite direction, so that the value would step back.
    // Therefore the edges moved since the last counted step are tracked
    // (bounce adds +1 and -1, i.e. nothing):
    // - a step in the same direction as the last one is only counted if the
    //   encoder has moved in this direction since then
    // - a step in the opposite direction is counted immediately if the encoder
    //   has moved behind the position of the last step. Otherwise it can't be
    //   distinguished from bounce by the position: it is counted once the
    //   encoder stays MIOS32_ENC_DEBOUNCE_SCANS scans in the new state or moves on
    //   in the same direction, and dropped if the encoder moves back.
    // - a step dropped by the plausibility check (fast direction change) is
    //   not counted, but taken as the last step in the same way
    if( changed && enc_type != NON_DETENTED ) {
      s32 moved = enc_state_ptr->moved;
      switch( enc_state_ptr->state ) {
      case 0x02: case 0x0b: case 0x0d: case 0x04: // one edge in INC direction
	edge = 1;
	if( moved < 7 ) ++moved;
	break;
      case 0x01: case 0x07: case 0x0e: case 0x08: // one edge in DEC direction
	edge = -1;
	if( moved > -8 ) --moved;
	break;
      default: // both pins changed (missed a state): direction unknown
	enc_state_ptr->moved_valid = 0;
      }
      enc_state_ptr->moved = moved;
    }

    // detented encoder: pending step (see above)
    if( enc_state_ptr->pending ) {
      if( !changed ) {
	if( --enc_state_ptr->pending_timer == 0 ) {
	  MIOS32_ENC_TakePendingStep(enc_state_ptr, enc_config_ptr, MIOS32_ENC_DEBOUNCE_SCANS);
	}
      } else if( edge == (enc_state_ptr->pending_dec ? -1 : 1) ) {
	// moved on in the same direction: take the step, the new edge counts from there
	MIOS32_ENC_TakePendingStep(enc_state_ptr, enc_config_ptr, MIOS32_ENC_DEBOUNCE_SCANS + 1 - enc_state_ptr->pending_timer);
	enc_state_ptr->moved = edge;
      } else {
	// moved back: contact bounce, the step is dropped
	enc_state_ptr->pending = 0;
      }
    }

    if( changed ) {
      // State Machine (own Design from 1999)
      // changed 2000-1-5: special "analyse" state which corrects the ENC direction
      // if encoder is rotated to fast - I should patent it ;-)
      // changed 2009-09-14: new ENC_MODE-format, using Bits of ENC_MODE_xx to
      // indicate edges, which trigger Do_Inc / Do_Dec

      // if Bit N of ENC_MODE is set, according ENC_STAT triggers Do_Inc / Do_Dec
      //
      // Bit N     7   6   5   4  
      // ENC_STAT  8   E   7   1
      // DEC      <-  <-  <-  <-  
      // Pin A ____|-------|_______
      // Pin B ________|-------|___
      // INC       ->  ->  ->  ->  
      // ENC_STAT  2   B   D   4
      // Bit N     0   1   2   3 
      // This method is based on ideas from Avogra

      if( (enc_state_ptr->state == 0x01 && (enc_type & (1 << 4))) ||
	  (enc_state_ptr->state == 0x07 && (enc_type & (1 << 5))) ||
	  (enc_state_ptr->state == 0x0e && (enc_type & (1 << 6))) ||
	  (enc_state_ptr->state == 0x08 && (enc_type & (1 << 7))) ) {
	// DEC
	// plausibility check: when accelerator > 0xe0, exit if last event was a INC.
	// if non-detented encoder: only do anything if the state has actually changed
	if( (enc_state_ptr->decinc || enc_state_ptr->accelerator <= 0xe0) && 
	    (enc_type != 0xff || enc_state_ptr->state != enc_state_ptr->prev_state_dec) ) {
	  if( enc_type == NON_DETENTED || !enc_state_ptr->moved_valid || enc_state_ptr->moved < 0 ) {
	    MIOS32_ENC_CountStep(enc_state_ptr, enc_config_ptr, 1);
	  } else if( !enc_state_ptr->moved_dec ) {
	    // detented, opposite direction, not behind the last step: wait (see above)
	    enc_state_ptr->pending = 1;
	    enc_state_ptr->pending_dec = 1;
	    enc_state_ptr->pending_count = 1;
	    enc_state_ptr->pending_timer = MIOS32_ENC_DEBOUNCE_SCANS;
	  }
	  // else detented, same direction, not moved since the last step: contact bounce
	} else if( enc_type != NON_DETENTED ) {
	  // dropped by the plausibility check: not counted, but taken as the last step if it isn't bounce (see above)
	  enc_state_ptr->pending = 1;
	  enc_state_ptr->pending_dec = 1;
	  enc_state_ptr->pending_count = 0;
	  enc_state_ptr->pending_timer = MIOS32_ENC_DEBOUNCE_SCANS;
	}
      } else if( (enc_state_ptr->state == 0x02 && (enc_type & (1 << 0))) ||
		 (enc_state_ptr->state == 0x0b && (enc_type & (1 << 1))) ||
		 (enc_state_ptr->state == 0x0d && (enc_type & (1 << 2))) ||
		 (enc_state_ptr->state == 0x04 && (enc_type & (1 << 3))) ) {
	// INC
	// plausibility check: when accelerator > 0xe0, exit if last event was a DEC
	// if non-detented encoder: only do anything if the state has actually changed
	if( (!enc_state_ptr->decinc || enc_state_ptr->accelerator <= 0xe0) &&
	    (enc_type != 0xff || enc_state_ptr->state != enc_state_ptr->prev_state_inc) ) {
	  if( enc_type == NON_DETENTED || !enc_state_ptr->moved_valid || enc_state_ptr->moved > 0 ) {
	    MIOS32_ENC_CountStep(enc_state_ptr, enc_config_ptr, 0);
	  } else if( enc_state_ptr->moved_dec ) {
	    // detented, opposite direction, not behind the last step: wait (see above)
	    enc_state_ptr->pending = 1;
	    enc_state_ptr->pending_dec = 0;
	    enc_state_ptr->pending_count = 1;
	    enc_state_ptr->pending_timer = MIOS32_ENC_DEBOUNCE_SCANS;
	  }
	  // else detented, same direction, not moved since the last step: contact bounce
	} else if( enc_type != NON_DETENTED ) {
	  // dropped by the plausibility check: not counted, but taken as the last step if it isn't bounce (see above)
	  enc_state_ptr->pending = 1;
	  enc_state_ptr->pending_dec = 0;
	  enc_state_ptr->pending_count = 0;
	  enc_state_ptr->pending_timer = MIOS32_ENC_DEBOUNCE_SCANS;
	}
      }
    }
  }
  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
//! This handler checks for encoder movements, and calls the given callback
//! function with following parameters on encoder movements:
//! \code
//!   void ENC_NotifyToggle(u32 encoder, s32 incrementer)
//! \endcode
//! \param[in] _callback pointer to callback function
//! \return < 0 on errors
/////////////////////////////////////////////////////////////////////////////
s32 MIOS32_ENC_Handler(void *_callback)
{
  u8 enc;
  s32 incrementer;
  void (*callback)(u32 pin, u32 value) = _callback;

  // no callback function?
  if( _callback == NULL )
    return -1;

  // check all encoders
  for(enc=0; enc<MIOS32_ENC_NUM_MAX; ++enc) {

    // following check/modify operation must be atomic
    MIOS32_IRQ_Disable();
    if( (incrementer = enc_state[enc].incrementer) ) {
      enc_state[enc].incrementer = 0;
      MIOS32_IRQ_Enable();

      // call the hook
      callback(enc, incrementer);
    } else {
      MIOS32_IRQ_Enable();
    }
  }

  return 0; // no error
}

//! \}

#endif /* MIOS32_DONT_USE_ENC */
