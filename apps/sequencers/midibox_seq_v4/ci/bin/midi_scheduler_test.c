// Test of the MIDI scheduler on the host, see ../tests/compile/midi_scheduler.sh
//
// Includes the original functions of core/seq_core.c (extracted into
// seq_core_extract.inc by the test script), and is linked with the original
// modules/sequencer/seq_midi_out.c and seq_bpm.c

#include <mios32.h>
#include "seq_midi_out.h"
#include "seq_bpm.h"

// minimal environment for the functions of seq_core.c
typedef union { u8 ALL; struct { u8 DUPLICATE:1; }; } seq_robotize_flags_t;
typedef struct { int fx_midi_ctr; u16 step_length; } seq_core_trk_t;
typedef struct {
  u8 midi_port, midi_chn, fx_midi_port, fx_midi_chn, fx_midi_num_chn;
  struct { u8 beh, fwd_non_notes; } fx_midi_mode;
} seq_cc_trk_t;
enum { SEQ_CORE_FX_MIDI_MODE_BEH_Forward, SEQ_CORE_FX_MIDI_MODE_BEH_Alternate,
       SEQ_CORE_FX_MIDI_MODE_BEH_AlternateSynchedEcho, SEQ_CORE_FX_MIDI_MODE_BEH_Random };
static u8 seq_core_shadow_out_chn, seq_core_shadow_out_port;
static int SEQ_UI_VisibleTrackGet(void) { return 0; }
static int SEQ_RANDOM_Gen_Range(int min, int max) { return max; }

#include "seq_core_extract.inc"

#define PORT1 0x20
#define PORT2 0x21
#define PORT3 0x22

void (*timer_callback)(void);

static u32 now;
static int failed;
static int num_on;                 // number of played notes
static u8  active[256][16][128];   // currently active notes
static u32 last_off[128];          // tick of the last Note Off
static seq_core_trk_t trk;
static seq_robotize_flags_t rflags;

s32 MIOS32_MIDI_SendPackage(mios32_midi_port_t port, mios32_midi_package_t p)
{
  if( p.event == NoteOn ) {
    active[port][p.chn][p.note] = p.velocity ? 1 : 0;
    if( p.velocity )
      ++num_on;
    else
      last_off[p.note] = now;
  }
  return 0;
}

static s32 is_running(void) { return 1; }
static u32 tick_get(void) { return now; }

static void init(void)
{
  SEQ_MIDI_OUT_FlushQueue();
  SEQ_MIDI_OUT_Init(0);
  SEQ_MIDI_OUT_Callback_BPM_IsRunning_Set(is_running);
  SEQ_MIDI_OUT_Callback_BPM_TickGet_Set(tick_get);
  memset(active, 0, sizeof(active));
  memset(last_off, 0, sizeof(last_off));
  now = num_on = seq_core_shadow_out_chn = 0;
}

static void play_until(u32 tick) { for(; now<tick; ++now) SEQ_MIDI_OUT_Handler(); }

static int hanging(void)
{
  int i, sum = 0;
  for(i=0; i<sizeof(active); ++i)
    sum += ((u8 *)active)[i];
  return sum;
}

static void check(int ok, const char *what)
{
  printf("  %s  %s\n", ok ? "ok    " : "FAILED", what);
  if( !ok )
    failed = 1;
}

static mios32_midi_package_t note(u8 tag, u8 n, u8 velocity)
{
  mios32_midi_package_t p;
  p.ALL = 0;
  p.type = p.event = NoteOn;
  p.cable = tag;
  p.note = n;
  p.velocity = velocity;
  return p;
}

static void schedule(seq_cc_trk_t *tcc, u8 n, seq_midi_out_event_type_t type, u32 tick, u32 len)
{
  SEQ_CORE_ScheduleEvent(0, &trk, tcc, note(0, n, 100), type, tick, len, 0, rflags);
}

static void release(u8 tag, u32 tick) { SEQ_MIDI_OUT_ReSchedule(tag, SEQ_MIDI_OUT_OffEvent, tick, NULL); }

int main(void)
{
  char str[100];
  int i;

  // sustained note with port delay
  int delays[] = { -128, -5, 0, 5, 127 };
  for(i=0; i<5; ++i) {
    seq_cc_trk_t tcc = { .midi_port = PORT1 };
    init();
    SEQ_MIDI_OUT_DelaySet(PORT1, delays[i]);
    schedule(&tcc, 60, SEQ_MIDI_OUT_OnEvent, 200, 0);
    play_until(150);
    release(0, 295);
    play_until(600);
    sprintf(str, "sustained note, port delay %d ticks", delays[i]);
    check(num_on == 1 && !hanging() && last_off[60] == 295+delays[i], str);
  }

  // sustained note while the Off event of an echo is pending
  {
    seq_cc_trk_t tcc = { .midi_port = PORT1 };
    init();
    schedule(&tcc, 60, SEQ_MIDI_OUT_OnEvent, 0, 0);
    schedule(&tcc, 72, SEQ_MIDI_OUT_OnOffEvent, 64, 40);
    play_until(97);
    release(0, 96+71);
    play_until(600);
    check(num_on == 2 && !hanging() && last_off[72] == 104 && last_off[60] == 167, "sustained note and echo");
  }

  // sustained notes on two ports with different delays
  {
    seq_cc_trk_t tcc = { .midi_port = PORT1, .fx_midi_port = PORT2, .fx_midi_num_chn = 2 };
    init();
    SEQ_MIDI_OUT_DelaySet(PORT1, 20);
    SEQ_MIDI_OUT_DelaySet(PORT2, -20);
    schedule(&tcc, 60, SEQ_MIDI_OUT_OnEvent, 30, 0);
    play_until(96);
    release(0, 120);
    play_until(600);
    check(num_on == 3 && !hanging(), "sustained note, FX channels with another port delay");
  }

  // all gate lengths and clock dividers
  {
    int len, clkdiv, ok = 1;
    for(clkdiv=0; clkdiv<256; ++clkdiv)
      for(len=1; len<96; ++len) {
	trk.step_length = (clkdiv+1) * 4;
	u16 ticks = SEQ_CORE_ScaledGateLength(&trk, len);
	if( ticks < 1 || ticks > trk.step_length || (clkdiv == 23 && ticks != len) )
	  ok = 0;
      }
    check(ok, "gate length is never 0");
  }

  // shadow out
  {
    seq_cc_trk_t tcc = { .midi_port = PORT1 };
    init();
    seq_core_shadow_out_chn = 16;
    seq_core_shadow_out_port = PORT2;
    schedule(&tcc, 60, SEQ_MIDI_OUT_OnEvent, 0, 0);
    play_until(50);
    int played = active[PORT2][15][60];
    release(0, 95);
    play_until(200);
    check(played && !hanging(), "sustained note is played on shadow out");
  }

  // sustained note with FX channels while the queue is nearly full
  {
    int fill, ok = 1;
    for(fill=240; fill<=SEQ_MIDI_OUT_MAX_EVENTS; ++fill) {
      seq_cc_trk_t tcc = { .midi_port = PORT1, .fx_midi_port = PORT2, .fx_midi_num_chn = 3 };
      init();
      for(i=0; i<fill; ++i)
	SEQ_MIDI_OUT_Send(PORT3, note(1, 10, 100), SEQ_MIDI_OUT_OnOffEvent, 5000+i, 5);
      schedule(&tcc, 60, SEQ_MIDI_OUT_OnEvent, 0, 0);
      play_until(96);
      release(0, 95);
      play_until(200);
      if( hanging() )
	ok = 0;
    }
    check(ok, "no hanging note if the queue is full");
  }

  // MIDI file player uses the same tag as track 16
  {
    init();
    SEQ_MIDI_OUT_Send(PORT1, note(15, 50, 100), SEQ_MIDI_OUT_OnEvent, 120, 0);
    SEQ_MIDI_OUT_Send(PORT1, note(15, 50, 0), SEQ_MIDI_OUT_FixedOffEvent, 130, 0);
    play_until(96);
    release(15, 95);
    play_until(300);
    check(num_on == 1 && last_off[50] == 130, "track 16 doesn't change notes of the MIDI file player");
    init();
    SEQ_MIDI_OUT_Send(PORT1, note(15, 50, 100), SEQ_MIDI_OUT_OnEvent, 0, 0);
    SEQ_MIDI_OUT_Send(PORT1, note(15, 50, 0), SEQ_MIDI_OUT_FixedOffEvent, 130, 0);
    play_until(10);
    SEQ_MIDI_OUT_FlushQueue();
    check(num_on == 1 && !hanging(), "Stop turns off notes of the MIDI file player");
  }

  // clock requests while the sequencer task is blocked
  {
    int ticks[] = { 1, 255, 256, 1000 };
    int k;
    for(k=0; k<4; ++k) {
      SEQ_BPM_Init(0);
      SEQ_BPM_ModeSet(SEQ_BPM_MODE_Master);
      SEQ_BPM_Cont();
      SEQ_BPM_ChkReqCont();
      for(i=0; i<ticks[k]; ++i)
	timer_callback();
      u32 tick;
      int handled = 0, ok = 1;
      while( SEQ_BPM_ChkReqClk(&tick) > 0 )
	if( tick != handled++ )
	  ok = 0;
      sprintf(str, "no clock lost if sequencer task is blocked for %d ticks", ticks[k]);
      check(ok && handled == ticks[k], str);
    }
  }

  return failed;
}
