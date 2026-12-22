#!/bin/bash
# Checks how MIDIbox SEQ V4 handles MIDI Start and the song position pointer
# (MIDI spec: F2 <lsb> <msb>, in 16th notes) at MIDI IN1 on the virtual
# prototype (Renode, MBHP_CORE_STM32F4). The bytes of a line are sent without
# a pause, so that they arrive before the sequencer has handled them:
#  - Master mode: F2 is ignored, the running sequencer doesn't jump
#  - F2 (16) + Start + clock: starts at the beginning, the song position is
#    cancelled
#  - F2 (5) + Continue + clock: starts exactly at step 6 (tick 5*96), and the
#    reference step (position in the measure) is 5 instead of 0
#  - F2 (16) + Continue + 3 clocks: starts at tick 16*96, the clocks received
#    while the sequencer locates the position are counted
# The played ticks (384 per quarter note, a step is 96) are the calls of
# SEQ_CORE_Tick(): r0 = tick. Each jump in the tick sequence is a (re)start.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
address() { arm-none-eabi-nm "$elf" | awk -v s="$1" '$3 == s { print "0x" $1; exit }'; }
bpm_mode=$(address bpm_mode)            # seq_bpm.c: 0 = Auto, 1 = Master
state=$(address seq_core_state)         # seq_core.h: starts with u16 ref_step
[[ -n "$bpm_mode" && -n "$state" ]] || { echo "bpm_mode or seq_core_state not found in $elf"; exit 1; }
ticks="$TEST_OUT/ticks.txt"

send() { local b; for b in "$@"; do echo "sysbus.usart2 WriteChar 0x$b"; done; }
wait_ms() { printf 'emulation RunFor "00:00:00.%03d"\n' "$1"; }
clocks() { local i; for (( i=0; i<$1; ++i )); do wait_ms 20; send f8; done; }  # 125 BPM

{ renode_trace "$elf" SEQ_CORE_Tick "$ticks" || exit 1
  echo 'emulation RunFor "00:00:04"'
  # Master mode (set before the first clock was received, as in the BPM page)
  echo "sysbus WriteByte $bpm_mode 1"
  echo "sysbus.spi2.srio Press 6"; wait_ms 50; echo "sysbus.spi2.srio Release 6"
  wait_ms 100; send f2 10 00; wait_ms 100
  # Auto mode: the first clock/stop changes to slave mode
  echo "sysbus WriteByte $bpm_mode 0"
  send fc; clocks 30
  send f2 10 00 fa f8;       clocks 6; wait_ms 10; send fc; clocks 3
  # the change to the new position takes about 10 ms in Renode; without further
  # clocks not more than 16 ticks are played, so the step doesn't change meanwhile
  send f2 05 00 fb f8; wait_ms 50
  echo 'echo "REF_STEP"'; echo "sysbus ReadBytes $state 2"
  clocks 6; wait_ms 10; send fc; clocks 3
  send f2 10 00 fb f8 f8 f8; clocks 6; wait_ms 10; send fc; wait_ms 20
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

# start tick and number of ticks of each part that was played without a jump
parts=$(perl -lane '
  my $t = hex($F[1]);
  if( !defined $last || $t != $last + 1 ) { print "$start:$n" if defined $last; $start = $t; $n = 0; }
  $last = $t; ++$n;
  END { print "$start:$n" if defined $last }' "$ticks" | xargs)
echo "Played ticks (<first tick>:<number>): ${parts:-none}"
read -r master start cont locate more <<< "$parts"

ticks_of() { local n="${1#*:}"; echo "${n:-0}"; }
check "Master mode: F2 is ignored, no jump (got: ${master:-none}, expected tick 0 and more than 150 ticks)" \
  $(( $([[ "$master" == 0:* ]] && echo 1 || echo 0) && $(ticks_of "$master") > 150 ))
check "F2 + Start: starts at tick 0 (got: ${start:-none})" $([[ "$start" == 0:* ]] && echo 1 || echo 0)
check "F2 + Continue + clock: starts at tick 480 (got: ${cont:-none})" $([[ "$cont" == 480:* ]] && echo 1 || echo 0)
ref=$(renode_bytes "$TEST_OUT/renode.log" REF_STEP)
check "F2 + Continue: reference step 5 (got: ${ref:-none})" $([[ "$ref" == "0x05 0x00" ]] && echo 1 || echo 0)
check "F2 + Continue + 3 clocks: starts at tick 1536 (got: ${locate:-none})" $([[ "$locate" == 1536:* ]] && echo 1 || echo 0)
# 3 + 6 clocks: at least 8 complete clocks (16 ticks each) + 1
check "F2 + Continue + 3 clocks: no clock is lost (got: ${locate:-none}, expected at least 129 ticks)" $(( $(ticks_of "$locate") >= 129 ))
check "no further jumps (got: ${more:-none})" $([[ -z "$more" ]] && echo 1 || echo 0)
exit $fail
