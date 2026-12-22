#!/bin/bash
# Checks how MIDIbox SEQ V4 follows an external MIDI clock at MIDI IN1 on the
# virtual prototype (Renode, MBHP_CORE_STM32F4). The master sends no clocks
# before MIDI Start, then 60 clocks each 15 ms (166.7 BPM) and 60 clocks each
# 20 ms (125 BPM):
#  - each clock is divided into 16 ticks, which have to be evenly distributed:
#    the last one is played 15/16 of the clock interval after the first one
#    (average of 40 clocks, since the sequencer task runs only each ms)
#  - no tick is lost
#  - a delay of 10 ms for MIDI OUT1 is converted into ticks for the tempo of
#    the master: 9 ticks on Start (tempo not known yet: internal 140 BPM), 11
#    ticks at 166.7 BPM, 8 or 9 ticks at 125 BPM (exactly 8.0 + 1)
# The played ticks are the calls of SEQ_CORE_Tick() (r0 = tick), the delays
# the calls of SEQ_MIDI_OUT_DelaySet() (r0 = port, r1 = delay).
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
delay=$(arm-none-eabi-nm "$elf" | awk '$3 == "clk_port_delay" { print "0x" $1; exit }')
[[ -n "$delay" ]] || { echo "clk_port_delay not found in $elf"; exit 1; }
ticks="$TEST_OUT/ticks.txt"
delays="$TEST_OUT/delays.txt"

send() { local b; for b in "$@"; do echo "sysbus.usart2 WriteChar 0x$b"; done; }
wait_ms() { printf 'emulation RunFor "00:00:00.%03d"\n' "$1"; }

{ renode_trace "$elf" SEQ_CORE_Tick "$ticks" || exit 1
  renode_trace "$elf" SEQ_MIDI_OUT_DelaySet "$delays" || exit 1
  echo 'emulation RunFor "00:00:04"'
  echo "sysbus WriteByte $(printf '0x%x' $(( delay + 4 ))) 10"  # index 4: MIDI OUT1, see clk_ports[]
  send fa; wait_ms 15
  for (( i=0; i<60; ++i )); do send f8; wait_ms 15; done
  for (( i=0; i<60; ++i )); do send f8; wait_ms 20; done
  send fc; wait_ms 20
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

# average time from the first to the last tick of the clocks <from>..<to>-1, in us
spread() {
  perl -lane 'BEGIN { ($from, $to) = (shift, shift) }
    my $t = hex($F[1]); my $c = int($t / 16);
    $first[$c] = $F[0] if $t % 16 == 0;
    if( $t % 16 == 15 && $c >= $from && $c < $to ) { $sum += $F[0] - $first[$c]; ++$n; }
    END { print $n ? int(1000 * $sum / $n) : 0 }' "$1" "$2" "$ticks"
}
fast=$(spread 10 50); slow=$(spread 70 110)
check "15 ms clocks: last tick after $fast us (expected 14062 +-600)" $(( fast >= 13462 && fast <= 14662 ))
check "20 ms clocks: last tick after $slow us (expected 18750 +-600)" $(( slow >= 18150 && slow <= 19350 ))
sequence=$(perl -lane 'my $t = hex($F[1]); ++$bad if $t != $n; ++$n; END { print "$n:" . ($bad || 0) }' "$ticks")
check "120 clocks: 1920 ticks, none lost (got <ticks>:<wrong>: $sequence)" $([[ "$sequence" == "1920:0" ]] && echo 1 || echo 0)
d=$(perl -lane 'my $d = hex($F[2]) & 0xff; next if (hex($F[1]) & 0xff) != 0x20 || (!$d && !@d); push @d, $d if !@d || $d[-1] != $d; END { print "@d" }' "$delays")
check "delay of MIDI OUT1 follows the tempo (got: ${d:-0} ticks, expected 9 11 ... 8|9)" $([[ "$d" =~ ^9\ 11\ (.*\ )?[89]$ ]] && echo 1 || echo 0)
exit $fail
