// $Id$
/*
 * Song Routines
 *
 * ==========================================================================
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
#include <string.h>
#include "tasks.h"

#include "seq_ui.h"
#include "seq_lcd.h"

#include "seq_song.h"
#include "seq_bpm.h"
#include "seq_core.h"
#include "seq_pattern.h"
#include "seq_mixer.h"
#include "seq_midi_in.h"

#include "seq_file.h"
#include "seq_file_s.h"
#include "seq_file_b.h"
#include "seq_cc.h"


/////////////////////////////////////////////////////////////////////////////
// Global variables
/////////////////////////////////////////////////////////////////////////////

// should only be directly accessed by SEQ_FILE_S, remaining functions should
// use SEQ_SONG_StepEntryGet/Set
seq_song_step_t seq_song_steps[SEQ_SONG_NUM_STEPS];

char seq_song_name[21];

u8 seq_song_guide_track;


/////////////////////////////////////////////////////////////////////////////
// Local variables
/////////////////////////////////////////////////////////////////////////////

static u8 song_num;
static u8 song_active; // switches between song/phrase mode
static u8 song_finished; // don't increment song position anymore

static u8 song_pos;
static u8 song_loop_ctr;
static u8 song_loop_ctr_max;

static u8 something_has_been_changed;


/////////////////////////////////////////////////////////////////////////////
// Initialisation
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_Init(u32 mode)
{
  // init name
  int i;
  for(i=0; i<20; ++i)
    seq_song_name[i] = ' ';
  seq_song_name[i] = 0;
 
  // select initial song number and phrase mode
  song_num = 0;
  song_active = 0;
  song_finished = 0;

  seq_song_guide_track = 0;

  // initialise song steps
  int step;
  for(step=0; step<SEQ_SONG_NUM_STEPS; ++step)
    SEQ_SONG_StepEntryClear(step);

  // don't store these empty entries
  something_has_been_changed = 0;

  // reset the song sequencer
  SEQ_SONG_Reset(0);

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Returns the name of the song (20 characters)
/////////////////////////////////////////////////////////////////////////////
char *SEQ_SONG_NameGet(void)
{
  return seq_song_name;
}


/////////////////////////////////////////////////////////////////////////////
// Get/Set song number
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_NumGet(void)
{
  return song_num;
}

s32 SEQ_SONG_NumSet(u32 song)
{
  if( song >= SEQ_SONG_NUM )
    return -1; // invalid song number

  song_num = song;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Get/Set song active mode
// 0: phrase mode
// 1: song mode
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_ActiveGet(void)
{
  return song_active;
}

s32 SEQ_SONG_ActiveSet(u8 active)
{
  song_active = active ? 1 : 0;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Get/Set guide track
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_GuideTrackGet(void)
{
  return seq_song_guide_track;
}

s32 SEQ_SONG_GuideTrackSet(u8 track)
{
  if( track > SEQ_CORE_NUM_TRACKS ) // 0..16, 0 disables guide track
    return -1; // invalid track

  seq_song_guide_track = track;

  // for auto-save operation
  something_has_been_changed = 1;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Get/Set/Clear step entry of a song
/////////////////////////////////////////////////////////////////////////////
seq_song_step_t SEQ_SONG_StepEntryGet(u32 step)
{
  return seq_song_steps[(step >= SEQ_SONG_NUM_STEPS) ? 0 : step];
}

s32 SEQ_SONG_StepEntrySet(u32 step, seq_song_step_t step_entry)
{
  if( step >= SEQ_SONG_NUM_STEPS )
    return -1; // invalid step number

  seq_song_steps[step] = step_entry;

  // for auto-save operation
  something_has_been_changed = 1;

  return 0; // no error
}

s32 SEQ_SONG_StepEntryClear(u32 step)
{
  if( step >= SEQ_SONG_NUM_STEPS )
    return -1; // invalid step number

  seq_song_step_t *s = (seq_song_step_t *)&seq_song_steps[step];
  s->action = SEQ_SONG_ACTION_End;
  s->action_value = 0;
  s->pattern_g1 = 0x80;
  s->bank_g1 = 0;
  s->pattern_g2 = 0x80;
  s->bank_g2 = 1;
  s->pattern_g3 = 0x80;
  s->bank_g3 = 2;
  s->pattern_g4 = 0x80;
  s->bank_g4 = 3;

  // for auto-save operation
  something_has_been_changed = 1;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Get/Set song position
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_PosGet(void)
{
  return song_pos;
}

s32 SEQ_SONG_PosSet(u32 pos)
{
  song_finished = 0;
  song_pos = pos % SEQ_SONG_NUM_STEPS;
  return SEQ_SONG_FetchPos(0, 0);
}


/////////////////////////////////////////////////////////////////////////////
// Get Song Loop/Loop max counter
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_LoopCtrGet(void)
{
  return song_loop_ctr;
}

s32 SEQ_SONG_LoopCtrMaxGet(void)
{
  return song_loop_ctr_max;
}


/////////////////////////////////////////////////////////////////////////////
// reset the song sequencer
// (bpm_start is ignored: SEQ_SONG_Locate() searches for a position in the song)
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_Reset(u32 bpm_start)
{
  // reset song position and loop counter
  song_pos = (ui_page == SEQ_UI_PAGE_SONG) ? ui_song_edit_pos : 0;
  song_loop_ctr = 0;
  song_loop_ctr_max = 0;

  song_finished = 0;

  // if not in phrase mode: fetch new entries
  if( song_active ) {
    if( SEQ_SONG_FetchPos(1, 1) < 0 ) { // returns -1 if recursion counter reached max position
      // reset song positions and loop counters again
      song_pos = 0;
      song_loop_ctr = 0;
      song_loop_ctr_max = 0;
    }
  }

  return 0; // no error
}



/////////////////////////////////////////////////////////////////////////////
// Help function for pattern switching
/////////////////////////////////////////////////////////////////////////////
static s32 SEQ_SONG_FetchHlp_PatternChange(u8 group, u8 pattern, u8 bank, u8 force_immediate_change)
{
  if( pattern < 0x80 ) {
    seq_pattern_t p;
    p.ALL = 0;
    p.pattern = pattern;
    p.bank = bank;

    if( force_immediate_change || p.pattern != seq_pattern[group].pattern || p.bank != seq_pattern[group].bank ) {
      SEQ_PATTERN_Change(group, p, force_immediate_change);
    }

    // pattern not reloaded... we have to consider the RATOPC flag which is normally done in SEQ_PATTERN_Handler()
    if( seq_core_options.RATOPC ) {
      MIOS32_IRQ_Disable(); // must be atomic
      seq_core_state.reset_trkpos_req |= (0xf << (4*group));
      MIOS32_IRQ_Enable();
    }
  }

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// fetches the pos entries of a song
// returns -1 if recursion counter reached max position
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_FetchPos(u8 force_immediate_change, u8 dont_dump_mixer_map)
{
  int recursion_ctr = 0;

  u8 again;
  do {
    again = 0;

    // stop song once recursion counter reached 64 loops
    if( ++recursion_ctr >= 64 ) {
      SEQ_BPM_Stop();
      return -1; // recursion detected
    }

    // reset song position if we reached the end (loop over 128 steps)
    if( song_pos >= SEQ_SONG_NUM_STEPS )
      song_pos = 0;

    // get step entry
    seq_song_step_t *s = (seq_song_step_t *)&seq_song_steps[song_pos];

    // branch depending on action
    switch( s->action ) {
      case SEQ_SONG_ACTION_End:
#if 0
	if( song_active ) // not in phrase mode
	  SEQ_BPM_Stop();
#else
	song_finished = 1; // deactivate song incrementer
#endif
	break;

      case SEQ_SONG_ACTION_JmpPos:
	song_pos = s->action_value % SEQ_SONG_NUM_STEPS;
	again = 1;
	break;

      case SEQ_SONG_ACTION_JmpSong: {
	if( song_active ) { // not in phrase mode
	  u32 new_song_num = s->action_value % SEQ_SONG_NUM;

	  SEQ_SONG_Save(song_num);
	  SEQ_SONG_Load(new_song_num);
	  song_pos = 0;
	  again = 1;
	}
      } break;

      case SEQ_SONG_ACTION_SelMixerMap:
	SEQ_MIXER_Load(s->action_value);
	SEQ_MIDI_IN_ExtCtrlSend(SEQ_MIDI_IN_EXT_CTRL_MIXER_MAP, s->action_value, 0);
	if( !dont_dump_mixer_map )
	  SEQ_MIXER_SendAll();
	++song_pos;
	again = 1;
	break;

      case SEQ_SONG_ACTION_Tempo: {
	float bpm = (float)s->action_value;
	if( bpm < 25.0 )
	  bpm = 25.0;
	float ramp = (float)s->pattern_g1;
	SEQ_CORE_BPM_Update(bpm, ramp);
	++song_pos;
	again = 1;
      } break;

      case SEQ_SONG_ACTION_Mutes: {
	// access to seq_core_trk[] must be atomic!
	portENTER_CRITICAL();

	seq_core_trk_muted =
	  ((s->pattern_g1 & 0x0f) <<  0) |
	  ((s->pattern_g2 & 0x0f) <<  4) |
	  ((s->pattern_g3 & 0x0f) <<  8) |
	  ((s->pattern_g4 & 0x0f) << 12);

	portEXIT_CRITICAL();

	++song_pos;
	again = 1;
      } break;

      case SEQ_SONG_ACTION_GuideTrack: {
	if( s->action_value <= 16 )
	  seq_song_guide_track = s->action_value;
	++song_pos;
	again = 1;
      } break;

      case SEQ_SONG_ACTION_UnmuteAll: {
	// access to seq_core_trk[] must be atomic!
	portENTER_CRITICAL();

	seq_core_trk_muted = 0x0000;

	{
	  seq_core_trk_t *t = &seq_core_trk[0];
	  u8 track;
	  for(track=0; track<SEQ_CORE_NUM_TRACKS; ++track, ++t) {
	    t->layer_muted = 0x0000;
	  }
	}

	portEXIT_CRITICAL();

	++song_pos;
	again = 1;
      } break;

      default:
	if( s->action >= SEQ_SONG_ACTION_Loop1 && s->action <= SEQ_SONG_ACTION_Loop16 ) {
	  song_loop_ctr = 0;
	  song_loop_ctr_max = s->action - SEQ_SONG_ACTION_Loop1;

	  // TODO: implement prefetching until end of step!
	  
	  SEQ_SONG_FetchHlp_PatternChange(0, s->pattern_g1, s->bank_g1, force_immediate_change);
	  SEQ_SONG_FetchHlp_PatternChange(1, s->pattern_g2, s->bank_g2, force_immediate_change);
	  SEQ_SONG_FetchHlp_PatternChange(2, s->pattern_g3, s->bank_g3, force_immediate_change);
	  SEQ_SONG_FetchHlp_PatternChange(3, s->pattern_g4, s->bank_g4, force_immediate_change);
	}
    }

  } while( again );

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Help function for SEQ_SONG_Locate(): returns the length parameter of the
// guide track with the given pattern (ALL == 0xffff: pattern not changed)
/////////////////////////////////////////////////////////////////////////////
static u8 SEQ_SONG_LocateHlp_GuideLength(u8 track, seq_pattern_t pattern)
{
  if( pattern.ALL != 0xffff && !(seq_pattern_remix_map & (1 << track)) ) {
    MUTEX_SDCARD_TAKE;
    s32 length = SEQ_FILE_B_PatternPeekTrkLength(pattern.bank, pattern.pattern, track % SEQ_CORE_NUM_TRACKS_PER_GROUP);
    MUTEX_SDCARD_GIVE;
    if( length >= 0 )
      return length;
  }

  return seq_cc_trk[track].length;
}


/////////////////////////////////////////////////////////////////////////////
// Song mode: goes to a position (in 16th notes since the beginning of the song,
// must be > 0), and changes to the patterns, mutes, etc. which would be active
// there if the song had been played from the beginning.
// Has to be called before SEQ_CORE_Reset(), since the length of the tracks can change
//
// The song steps are counted in the same way as they are switched by
// SEQ_CORE_Handler() and SEQ_CORE_Tick():
//   - without guide track whenever the reference step reaches the end of the
//     measure (or pattern if it is shorter)
//   - with guide track at the end of this track; the reference step and all
//     tracks are restarted
//
// returns -1 if the song contains an endless loop without patterns
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_Locate(u16 target, seq_song_locate_t *loc)
{
  // everything which has an influence on the duration of the next song steps
  typedef struct {
    seq_pattern_t pattern[SEQ_CORE_NUM_GROUPS]; // ALL == 0xffff: not changed
    u16 ref_step;
    u8 song;
    u8 pos;
    u8 guide_track;
    u8 restart; // reference step and tracks will be restarted
  } locate_state_t;

  locate_state_t state;
  locate_state_t jump_state; // to find out if the song is repeated
  u16 jump_target = 0; // position when jump_state was stored
  u16 jump_ctr = 0;
  u16 jump_ctr_max = 1;
  u8 search_repeat = 1;

  u32 pos = 0; // 16th notes
  u8 no_progress_ctr = 0;
  u8 guide_length = 0;
  u8 guide_length_valid = 0;
  s16 mixer_map = -1;
  s16 tempo = -1;
  s32 muted = -1;
  u8 group;

  u16 steps_per_measure = (u16)seq_core_steps_per_measure + 1;
  u8 song_switch_step = (seq_core_steps_per_measure < seq_core_steps_per_pattern) ? seq_core_steps_per_measure : seq_core_steps_per_pattern;

  memset(&state, 0, sizeof(state)); // no random values in padding bytes (-> memcmp)
  memset(&jump_state, 0, sizeof(jump_state));
  jump_state.song = 0xff; // nothing stored yet
  memset(loc, 0, sizeof(seq_song_locate_t));
  for(group=0; group<SEQ_CORE_NUM_GROUPS; ++group)
    state.pattern[group].ALL = 0xffff;
  state.restart = 1;

  song_pos = 0;
  song_loop_ctr = 0;
  song_loop_ctr_max = 0;
  song_finished = 0;

  u8 found = 0;
  while( !found ) {
    u8 jump = 0;

    // same limit as in SEQ_SONG_FetchPos()
    if( ++no_progress_ctr >= 64 ) {
      SEQ_BPM_Stop();
      song_pos = 0;
      song_loop_ctr = 0;
      song_loop_ctr_max = 0;
      return -1;
    }

    seq_song_step_t *s = (seq_song_step_t *)&seq_song_steps[song_pos];

    switch( s->action ) {
      case SEQ_SONG_ACTION_JmpPos:
	song_pos = s->action_value % SEQ_SONG_NUM_STEPS;
	jump = 1;
	break;

      case SEQ_SONG_ACTION_JmpSong: {
	u32 new_song_num = s->action_value % SEQ_SONG_NUM;
	SEQ_SONG_Save(song_num);
	SEQ_SONG_Load(new_song_num);
	song_pos = 0;
	jump = 1;
      } break;

      case SEQ_SONG_ACTION_SelMixerMap:
	mixer_map = s->action_value;
	break;

      case SEQ_SONG_ACTION_Tempo:
	tempo = s->action_value;
	break;

      case SEQ_SONG_ACTION_Mutes:
	muted =
	  ((s->pattern_g1 & 0x0f) <<  0) |
	  ((s->pattern_g2 & 0x0f) <<  4) |
	  ((s->pattern_g3 & 0x0f) <<  8) |
	  ((s->pattern_g4 & 0x0f) << 12);
	break;

      case SEQ_SONG_ACTION_GuideTrack:
	if( s->action_value <= 16 )
	  seq_song_guide_track = s->action_value;
	guide_length_valid = 0;
	break;

      case SEQ_SONG_ACTION_UnmuteAll: {
	muted = 0;

	portENTER_CRITICAL();
	u8 track;
	for(track=0; track<SEQ_CORE_NUM_TRACKS; ++track)
	  seq_core_trk[track].layer_muted = 0x0000;
	portEXIT_CRITICAL();
      } break;

      default: { // Loop1..Loop16 and End
	if( s->action >= SEQ_SONG_ACTION_Loop1 && s->action <= SEQ_SONG_ACTION_Loop16 ) {
	  song_loop_ctr = 0;
	  song_loop_ctr_max = s->action - SEQ_SONG_ACTION_Loop1;

	  u8 pattern[SEQ_CORE_NUM_GROUPS] = { s->pattern_g1, s->pattern_g2, s->pattern_g3, s->pattern_g4 };
	  u8 bank[SEQ_CORE_NUM_GROUPS] = { s->bank_g1, s->bank_g2, s->bank_g3, s->bank_g4 };
	  for(group=0; group<SEQ_CORE_NUM_GROUPS; ++group) {
	    if( pattern[group] >= 0x80 )
	      continue;

	    seq_pattern_t p;
	    p.ALL = 0;
	    p.pattern = pattern[group];
	    p.bank = bank[group];

	    if( p.ALL != state.pattern[group].ALL ) {
	      state.pattern[group] = p;
	      guide_length_valid = 0;

	      // see SEQ_PATTERN_Load()
	      if( muted >= 0 && seq_core_options.UNMUTE_ON_PATTERN_CHANGE )
		muted &= ~(0xf << (4*group));
	    }

	    if( seq_core_options.RATOPC )
	      loc->trk_start[group] = pos;
	  }
	} else if( s->action == SEQ_SONG_ACTION_End ) {
	  song_finished = 1; // the last patterns are played endless
	}

	// play the patterns
	while( 1 ) {
	  u32 length;
	  u16 ref_step_song;

	  no_progress_ctr = 0;

	  if( state.restart ) {
	    loc->ref_start = pos;
	    for(group=0; group<SEQ_CORE_NUM_GROUPS; ++group)
	      loc->trk_start[group] = pos;
	  }

	  u16 ref_step = (pos - loc->ref_start) % steps_per_measure;

	  if( seq_song_guide_track ) {
	    if( !guide_length_valid ) {
	      u8 track = seq_song_guide_track - 1;
	      guide_length = SEQ_SONG_LocateHlp_GuideLength(track, state.pattern[track / SEQ_CORE_NUM_TRACKS_PER_GROUP]);
	      guide_length_valid = 1;
	    }

	    // guide track has just been enabled: the reference step isn't restarted, but continued
	    ref_step_song = (state.restart || song_switch_step >= guide_length) ? 0 : (song_switch_step + 1);
	    length = guide_length + 1 - ref_step_song;
	  } else {
	    ref_step_song = ref_step;
	    length = song_switch_step + 1 - ref_step;
	    if( ref_step > song_switch_step )
	      length += steps_per_measure;
	  }

	  if( (pos + length) > target ) {
	    loc->ref_step_song = ref_step_song + (target - pos);
	    if( !seq_song_guide_track )
	      loc->ref_step_song %= steps_per_measure;
	    found = 1;
	    break;
	  }

	  pos += length;
	  state.restart = seq_song_guide_track ? 1 : 0;

	  if( !song_finished ) {
	    if( song_loop_ctr >= song_loop_ctr_max )
	      break;
	    ++song_loop_ctr;
	  }
	}
      }
    }

    if( found )
      break;

    if( !jump && ++song_pos >= SEQ_SONG_NUM_STEPS ) {
      song_pos = 0;
      jump = 1;
    }

    // the song is repeated if a jump leads to the same state again: skip the repetitions
    if( jump ) {
      guide_length_valid = 0; // song could have been changed

      if( search_repeat ) {
	state.song = song_num;
	state.pos = song_pos;
	state.guide_track = seq_song_guide_track;
	state.ref_step = (pos - loc->ref_start) % steps_per_measure;

	if( pos > jump_target && memcmp(&state, &jump_state, sizeof(state)) == 0 ) {
	  u32 length = pos - jump_target;
	  u32 skip = ((target - pos) / length) * length;

	  for(group=0; group<SEQ_CORE_NUM_GROUPS; ++group)
	    if( loc->trk_start[group] >= jump_target )
	      loc->trk_start[group] += skip;
	  if( loc->ref_start >= jump_target )
	    loc->ref_start += skip;

	  pos += skip;
	  search_repeat = 0;
	} else if( ++jump_ctr >= jump_ctr_max ) {
	  jump_ctr = 0;
	  jump_ctr_max *= 2;
	  jump_state = state;
	  jump_target = pos;
	}
      }
    }
  }

  // change to the patterns
  for(group=0; group<SEQ_CORE_NUM_GROUPS; ++group)
    if( state.pattern[group].ALL != 0xffff )
      SEQ_SONG_FetchHlp_PatternChange(group, state.pattern[group].pattern, state.pattern[group].bank, 1);

  if( mixer_map >= 0 ) {
    SEQ_MIXER_Load(mixer_map);
    SEQ_MIDI_IN_ExtCtrlSend(SEQ_MIDI_IN_EXT_CTRL_MIXER_MAP, mixer_map, 0);
  }

  if( tempo >= 0 )
    SEQ_CORE_BPM_Update((tempo < 25) ? 25.0 : (float)tempo, 0.0);

  // after the pattern change, since it could unmute the tracks
  if( muted >= 0 ) {
    portENTER_CRITICAL();
    seq_core_trk_muted = muted;
    portEXIT_CRITICAL();
  }

#ifndef MBSEQV4L
  // correct the song position if follow mode is active
  if( seq_core_state.FOLLOW )
    SEQ_UI_SONG_EditPosSet(song_pos);
#endif

  // update display immediately
  seq_ui_display_update_req = 1;

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// fetches the next pos entry of a song
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_NextPos(void)
{
  if( song_finished )
    return 0;

  if( song_loop_ctr < song_loop_ctr_max )
    ++song_loop_ctr;
  else {
    ++song_pos;

    SEQ_SONG_FetchPos(0, 0);

#ifndef MBSEQV4L
    // correct the song position if follow mode is active
    if( seq_core_state.FOLLOW && SEQ_SONG_ActiveGet() )
      SEQ_UI_SONG_EditPosSet(song_pos);
#endif

    // update display immediately
    seq_ui_display_update_req = 1;
  }

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// fetches the previous pos entry of a song
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_PrevPos(void)
{
  song_finished = 0;

  if( song_loop_ctr )
    --song_loop_ctr;
  else {
    u8 reinit_loop_ctr = 1;

    if( song_pos ) {
      --song_pos;

      seq_song_step_t *s = (seq_song_step_t *)&seq_song_steps[song_pos];
      while( song_pos && // on certain actions we should go back one additional step
	     (s->action == SEQ_SONG_ACTION_SelMixerMap ||
	      s->action == SEQ_SONG_ACTION_Tempo ||
	      s->action == SEQ_SONG_ACTION_Mutes ||
	      s->action == SEQ_SONG_ACTION_UnmuteAll ||
	      s->action == SEQ_SONG_ACTION_GuideTrack ) ) {
	--song_pos;
	--s;
      }
    } else if( !song_loop_ctr )
      reinit_loop_ctr = 0; // don't re-init loop counter if we reached the very first song step

    SEQ_SONG_FetchPos(0, 0);

    if( reinit_loop_ctr )
      song_loop_ctr = song_loop_ctr_max;
  }

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// called by the UI to handle the "Fwd" button
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_Fwd(void)
{
  if( ui_page == SEQ_UI_PAGE_SONG ) {
    song_pos = ui_song_edit_pos;
    song_loop_ctr = 0;
    SEQ_SONG_NextPos();
    if( ui_song_edit_pos != song_pos )
      ui_song_edit_pos = song_pos;
    else {
      // increment if possible
      if( song_pos < SEQ_SONG_NUM_STEPS ) {
	++song_pos;
	SEQ_SONG_FetchPos(0, 0);
	ui_song_edit_pos = song_pos;

	// update display immediately
	seq_ui_display_update_req = 1;
      }
    }
  } else {
    u32 bpm_tick = SEQ_BPM_TickGet();
    u32 ticks_per_pattern = ((u32)seq_core_steps_per_pattern+1) * (SEQ_BPM_PPQN_Get()/4);
    u32 measure = bpm_tick / ticks_per_pattern;
    u32 next_bpm_tick = (measure+1) * ticks_per_pattern;

    SEQ_CORE_Reset(next_bpm_tick);
    SEQ_SONG_NextPos();
    SEQ_BPM_TickSet(next_bpm_tick);
  }

  return 0; // no error
}

/////////////////////////////////////////////////////////////////////////////
// called by the UI to handle the "Rew" button
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_Rew(void)
{
  if( ui_page == SEQ_UI_PAGE_SONG ) {
    song_pos = ui_song_edit_pos;
    song_loop_ctr = 0;
    SEQ_SONG_PrevPos();
    ui_song_edit_pos = song_pos;
  } else {
    u32 bpm_tick = SEQ_BPM_TickGet();
    u32 ticks_per_pattern = ((u32)seq_core_steps_per_pattern+1) * (SEQ_BPM_PPQN_Get()/4);
    u32 measure = bpm_tick / ticks_per_pattern;
    u32 next_bpm_tick = measure ? ((measure-1) * ticks_per_pattern) : 0;

    SEQ_CORE_Reset(next_bpm_tick);
    SEQ_SONG_PrevPos();
    SEQ_BPM_TickSet(next_bpm_tick);
  }

  return 0; // no error
}


/////////////////////////////////////////////////////////////////////////////
// Loads a song
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_Load(u32 song)
{
  s32 status;

  if( song >= SEQ_SONG_NUM )
    return -1; // invalid song number

  MUTEX_SDCARD_TAKE;
  if( (status=SEQ_FILE_S_SongRead(song)) < 0 )
    SEQ_UI_SDCardErrMsg(2000, status);
  MUTEX_SDCARD_GIVE;

  // no auto-save required
  something_has_been_changed = 0;

  // new song number
  song_num = song;

  return status;
}


/////////////////////////////////////////////////////////////////////////////
// Stores a song
/////////////////////////////////////////////////////////////////////////////
s32 SEQ_SONG_Save(u32 song)
{
  s32 status;

  if( song >= SEQ_SONG_NUM )
    return -1; // invalid song number

  if( !something_has_been_changed )
    return 0; // no store operation required

  MUTEX_SDCARD_TAKE;
  if( (status=SEQ_FILE_S_SongWrite(seq_file_session_name, song, 0)) < 0 )
    SEQ_UI_SDCardErrMsg(2000, status);
  MUTEX_SDCARD_GIVE;

  // no auto-save required anymore?
  if( status >= 0 )
    something_has_been_changed = 0;

  return status;
}
