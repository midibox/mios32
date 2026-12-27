#!/usr/bin/env bash
# Checks the MIDI scheduler with a small program that runs on the PC/Mac:
# no hanging notes with port delays, echo, FX channels, shadow out and a full
# queue, no lost clocks.
# It is built from the original sources: modules/sequencer/seq_midi_out.c,
# modules/sequencer/seq_bpm.c and the event functions of core/seq_core.c.
# Not covered: locking between the tasks.
# Needs a C compiler of the host (cc), otherwise the test is skipped.

if ! command -v cc >/dev/null; then
  echo "  skipped: no C compiler (cc) for the host found"
  exit 77
fi

SEQ_DIR="$MIOS32_PATH/apps/sequencers/midibox_seq_v4"
MODULE_DIR="$MIOS32_PATH/modules/sequencer"

# minimal replacements for mios32.h and FreeRTOS.h
cat > "$TEST_OUT/mios32.h" <<'EOF'
#ifndef _MIOS32_H
#define _MIOS32_H
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef uint8_t u8;   typedef int8_t s8;
typedef uint16_t u16; typedef int16_t s16;
typedef uint32_t u32; typedef int32_t s32;
typedef u8 mios32_midi_port_t;
typedef union {
  u32 ALL;
  struct { u8 cin_cable, evnt0, evnt1, evnt2; };
  struct { u8 type:4; u8 cable:4; u8 chn:4; u8 event:4; u8 note; u8 velocity; };
} mios32_midi_package_t;
#define NoteOn 0x9
#define MIOS32_IRQ_Disable()
#define MIOS32_IRQ_Enable()
#define MIOS32_IRQ_PRIO_HIGHEST 0
#define MIOS32_MIDI_SendDebugMessage printf
extern s32 MIOS32_MIDI_SendPackage(mios32_midi_port_t port, mios32_midi_package_t package);
extern void (*timer_callback)(void);
#define MIOS32_TIMER_Init(num, period, callback, prio) (timer_callback = (callback))
#define MIOS32_TIMER_ReInit(num, period) ((void)(period))
#define SEQ_BPM_MIOS32_TIMER_NUM 0
#endif
EOF
cat > "$TEST_OUT/FreeRTOS.h" <<'EOF'
#define pvPortMalloc malloc
#define vPortFree free
EOF

# original functions of seq_core.c
for f in SEQ_CORE_ScaledGateLength SEQ_CORE_SendEvent SEQ_CORE_ScheduleEvent; do
  LC_ALL=C awk -v f="$f" '$0 ~ "^[a-z].* " f "\\(" && !/;/ {p=1} p {print} p && /^}/ {exit}' "$SEQ_DIR/core/seq_core.c"
done > "$TEST_OUT/seq_core_extract.inc"

# same configuration as in mios32_config.h
cc -w -g -o "$TEST_OUT/midi_scheduler_test" \
  -DSEQ_MIDI_OUT_MALLOC_METHOD=3 -DSEQ_MIDI_OUT_MAX_EVENTS=256 \
  -DSEQ_MIDI_OUT_MALLOC_ANALYSIS=1 -DSEQ_MIDI_OUT_SUPPORT_DELAY=1 \
  -I"$TEST_OUT" -I"$MODULE_DIR" \
  "$SEQ_DIR/ci/bin/midi_scheduler_test.c" "$MODULE_DIR/seq_midi_out.c" "$MODULE_DIR/seq_bpm.c" || exit 1

"$TEST_OUT/midi_scheduler_test"
