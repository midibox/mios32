#!/bin/bash
# Checks the debouncing of the buttons (DebounceCtr of the .MIO file) of MIDIO128 V3 on
# the virtual prototype (Renode, MBHP_CORE_STM32F4). Each button bounces: its contact
# toggles 7 times with 2 ms distance when it is pressed, and when it is released. Two runs:
#  - default (DebounceCtr 20): a button sends a single Note On and Off; also two buttons
#    which are pressed with a distance of 5 ms are both reported, within 25 ms
#  - "DebounceCtr;0" in DEFAULT.MIO: no debouncing, all changes are sent (this shows that
#    the test bounces, and that the value of the file is used)
# Before V3.022 the value was ignored, and buttons weren't debounced.
# The MIDI events are taken from the calls of MIOS32_MIDI_SendPackage() for OUT1.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1

mkdir -p "$TEST_OUT/sd"
echo "DebounceCtr;0" > "$TEST_OUT/sd/DEFAULT.MIO"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$TEST_OUT/off.img" 64 "$TEST_OUT/sd/DEFAULT.MIO" || exit 1

run() { echo "emulation RunFor \"00:00:0$1\""; }
pin() { echo "sysbus.spi2.srio $1 $2"; }   # <Press|Release> <pin>
bounce() { # <Press|Release> <pin>: 7 changes, the last one is the final state
  local i other=Press; [[ $1 == Press ]] && other=Release
  for i in 1 2 3; do pin $1 $2; run 0.002; pin $other $2; run 0.002; done
  pin $1 $2; run 0.1
}
commands() { # <name>
  renode_j10_open
  run 5.5                    # the SD card is checked, DEFAULT.MIO is read or created
  : > "$TEST_OUT/$1.txt"
  renode_trace "$elf" MIOS32_MIDI_SendPackage "$TEST_OUT/$1.txt" || exit 1
  bounce Press 0             # at 5500 ms
  bounce Release 0           # at 5612 ms
  pin Press 1; run 0.005     # at 5724 ms
  pin Press 2; run 0.1       # at 5729 ms
  pin Release 1; pin Release 2; run 0.1
}
commands on > "$TEST_OUT/on.cmd"; commands off > "$TEST_OUT/off.cmd"
renode_run "$elf" "$TEST_OUT/on.cmd" "$TEST_OUT/renode_on.log" & p1=$!
RENODE_SDCARD="$TEST_OUT/off.img" renode_run "$elf" "$TEST_OUT/off.cmd" "$TEST_OUT/renode_off.log" & p2=$!
wait $p1 && wait $p2 || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

# events at OUT1 (port 0x20): <ms> <note> <on|off>
events() {
  python3 -c '
import sys
for l in open(sys.argv[1]):
    t, port, pkg = l.split()[:3]; pkg = int(pkg, 16)
    if int(port, 16) == 0x20 and (pkg >> 12) & 0xf == 9:
        print("%.0f %02x %s" % (float(t), (pkg >> 16) & 0x7f, "on" if pkg >> 24 else "off"))' "$TEST_OUT/$1.txt"
}
list() { events $1 | awk -v n="$2" '$2 == n { printf "%s%s", s, $3; s = " " }'; }  # <run> <note>
a=$(list on 30)
check "DebounceCtr 20: a bouncing button sends: ${a:-nothing} (expected: on off)" $([[ "$a" == "on off" ]] && echo 1 || echo 0)
b=$(list on 31); c=$(list on 32)
late=$(events on | awk '$2 == "32" && $3 == "on" { print $1 - 5729 }')
check "two buttons with a distance of 5 ms: $b, $c; the second one after ${late:-?} ms (allowed: 25)" \
  $([[ "$b" == "on off" && "$c" == "on off" && ${late:-99} -le 25 ]] && echo 1 || echo 0)
n=$(list off 30 | wc -w | tr -d ' ')
check "DebounceCtr 0: each change is sent: $n events (expected: 14)" $(( n == 14 ))
late=$(events off | awk '$2 == "32" && $3 == "on" { print $1 - 5729 }')
check "DebounceCtr 0: no delay of the second button: ${late:-?} ms (allowed: 3)" $(( ${late:-99} <= 3 ))
exit $fail
