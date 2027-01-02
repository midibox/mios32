#!/bin/bash
# Functions as documented in the user manual on the virtual prototype (Renode,
# MBHP_CORE_STM32F4):
#  - notes at port CV1 (SEQ-TODO-11): channel 1..8 = CV OUT 1..8, channel 9..12 = note/
#    velocity at CV OUT 1/2, 3/4, 5/6, 7/8, channel 13..15 = velocity/note at 1/2, 3/4, 5/6.
#    Gate: the first output of the pair, the second one if the velocity is above 100
#  - Groove page (SEQ-TODO-12): "Trk." if the groove follows the track, otherwise "RefS"
#  - Echo page (SEQ-TODO-13): the last delay value is Rnd2, it's stored in the pattern
# The notes are received at MIDI IN2 and forwarded by the MIDI router.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$CI_DIR/bin/session.py" sdcard "$RENODE_SDCARD" "$APP_DIR/hwcfg/standard_v4/MBSEQ_HW.V4" || exit 1
gates=0x$(arm-none-eabi-nm -l "$elf" | awk '$3 == "gates" && $4 ~ /seq_cv\.c/ { print $1 }')
[[ "$gates" != 0x ]] || { echo "gates of seq_cv.c not found in $elf"; exit 1; }

run() { echo "emulation RunFor \"00:00:$1\""; }
terminal() { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; run ${2:-00.1}; }
send() { for b in "$@"; do echo "sysbus.usart3 WriteChar $b"; done; run 00.05; }       # IN2
state() { echo "echo \"$1\""; echo "sysbus ReadDoubleWord $gates"; }
note() { echo $(( 40 + $1 )); }                     # of a channel, different ones
{ echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/midi.bin true"
  run 05.5                                          # SD card is checked after 3 seconds
  terminal "set router 1 IN2 all CV1 all"
  renode_trace "$elf" AOUT_PinSet "$TEST_OUT/cv.txt"
  for c in $(seq 1 15); do
    s=$(( 0x90 + c - 1 ))
    send $s $(note $c) $(( 101 + c )); state LOUD$c; send $s $(note $c) 0
    send $s $(note $c) 90; state SOFT$c;             send $s $(note $c) 0; state OFF$c
  done
  for c in 9 10 11 12; do send $(( 0x90 + c - 1 )) $(note $c) 90; done; state ALL
  for c in 9 10 11 12; do send $(( 0x90 + c - 1 )) $(note $c) 0; done
  terminal "ai button track1"
  terminal "ai button menu press"; terminal "ai button gp8"; terminal "ai button menu depress"
  terminal "ai lcd" 00.3; terminal "ai enc gp8 1" 00.3; terminal "ai lcd" 00.3; terminal "ai fx 1" 00.5
  terminal "ai button fx"; terminal "ai button gp1"; terminal "ai enc gp5 64"; terminal "ai lcd" 00.3
  terminal "ai enc gp5 -1"; terminal "ai lcd" 00.3; terminal "ai enc gp5 1"
  terminal "ai button menu press"; terminal "ai button gp14"; terminal "ai button menu depress"
  terminal "ai enc gp7 3"; terminal "ai button gp8"; terminal "ai button gp16" 01.0    # into 1:A4
  terminal "ai button pattern"; terminal "ai button gp9" 00.3; terminal "ai fx 1" 00.5
  terminal "load DEFAULT" 01.5; terminal "ai button gp12" 00.5; terminal "ai fx 1" 00.5
} > "$TEST_OUT/commands.txt"
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
t="$TEST_OUT/terminal.txt"
renode_terminal_out "$TEST_OUT/midi.bin" > "$t"
outputs() { # bits -> 1 3 ...
  local i; for (( i=0; i<32; ++i )); do (( ($1 >> i) & 1 )) && printf '%d ' $(( i + 1 )); done | xargs; }
gate() { outputs $(( $(renode_value "$TEST_OUT/renode.log" $1) )); }
cv() { # <value 0..127>: outputs which got this value (16 bit, 7 bit value << 9)
  awk -v v=$(printf '%x' $(( $1 << 9 ))) '{ x = tolower($3); sub(/^(0x)?0*/, "", x) } x == v { print $2 }' "$TEST_OUT/cv.txt" |
    while read -r p; do echo $(( 16#${p#0x} + 1 )); done | sort -nu | xargs
}
for c in $(seq 1 15); do
  if   (( c <= 8 ));  then n=$c; v=""; g=$c; g2=$c
  elif (( c <= 12 )); then g=$(( 2*(c-9)+1 ));  n=$g; v=$(( g+1 )); g2="$g $v"
  else                     g=$(( 2*(c-13)+1 )); v=$g; n=$(( g+1 )); g2="$g $n"; fi
  got="note: CV $(cv $(note $c)), velocity: CV $(cv $(( 101 + c ))), gate: $(gate SOFT$c), velocity > 100: $(gate LOUD$c), off: $(gate OFF$c)"
  want="note: CV $n, velocity: CV $v, gate: $g, velocity > 100: $g2, off: "
  check "channel $c: $got" $([[ "$got" == "$want" ]] && echo 1 || echo 0)
done
check "channel 9..12 at the same time: gates $(gate ALL)" $([[ "$(gate ALL)" == "1 3 5 7" ]] && echo 1 || echo 0)
lcd() { grep '^lcd2' "$t" | sed -n "$1p"; }
check "groove page, reference step: $(lcd 1)" $([[ "$(grep '^lcd1' "$t" | head -1)" == *"Groove Style"* && "$(lcd 1)" == *RefS* ]] && echo 1 || echo 0)
check "groove page, track step:     $(lcd 2)" $([[ "$(lcd 2)" == *" Trk."* ]] && echo 1 || echo 0)
check "track step: $(grep -o 'groove_track=.' "$t" | head -1)" $([[ "$(grep -o 'groove_track=.' "$t" | head -1)" == groove_track=1 ]] && echo 1 || echo 0)
check "echo page, last delay:       $(lcd 3)" $([[ "$(lcd 3)" == *Rnd2* ]] && echo 1 || echo 0)
check "echo page, one step back:    $(lcd 4)" $([[ "$(lcd 4)" == *Rnd1* ]] && echo 1 || echo 0)
d=$(grep -o 'echo_delay=[^ ]*' "$t" | tail -2 | xargs)
check "1:A1 and the stored pattern 1:A4 after loading the session: $d" $([[ "$d" != "echo_delay=rnd2 "* && "$d" =~ ^[^\ ]+\ echo_delay=[Rr]nd2$ ]] && echo 1 || echo 0)
[[ $fail -eq 0 ]] || { cat "$t" | head -80; }
exit $fail
