#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that a terminal
# command which arrives while the SD card is loaded doesn't block MIDIbox NG
# (NG-TODO-1: the mutexes MIDIOUT and SDCARD have to be taken in this order by
# all tasks). The card contains ci/config/locks/DEFAULT.NGC and a snapshot with
# motorfader values: they are sent as MIDI events while the files are loaded.
# "sdcard" is sent at MIDI IN1 so that the end of the line arrives during loading:
#  - the overlap really happens (otherwise the test checks nothing)
#  - loading is finished: all 8 motorfader values are sent
#  - "sdcard" is answered after loading, and "help" after this
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
t="$TEST_OUT/terminal.txt"

# DEFAULT.NGS: format 0, last snapshot 0, 128 positions, then snapshot 0 with
# <id> <value> <secondary value> of EVENT_MF 1..8 (see src/mbng_file_s.c)
python3 -c '
import struct, sys
items = b"".join(struct.pack("<HHB", 0xa000 | i, i * 10, 0) for i in range(1, 9))
open(sys.argv[1], "wb").write(struct.pack("<III", 0, 0, 8 + 128*4) + bytes(127*4) + struct.pack("<I", 4 + len(items)) + items)
' "$TEST_OUT/DEFAULT.NGS" || exit 1
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$CI_DIR/config/locks/DEFAULT.NGC" "$TEST_OUT/DEFAULT.NGS" || exit 1

run() { echo "emulation RunFor \"00:00:0$1\""; }

# The card is loaded from 1.51 s to 1.79 s after the start; the line end of
# "sdcard" is sent at 1.60 s. TIM4: see boot.sh
{ renode_j10_open
  for f in MBNG_FILE_C_Read MBNG_MF_NotifyReceivedValue; do
    renode_trace "$elf" $f "$TEST_OUT/$f.txt" || exit 1
  done
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 1.085
  renode_terminal_cmd "sdcard"
  run 3.0
  renode_terminal_cmd "help"
  run 1.0
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

renode_terminal_out "$midi" > "$t"
load=$(awk '{ print $1; exit }' "$TEST_OUT/MBNG_FILE_C_Read.txt")
mf=$(awk '{ print $1; exit }' "$TEST_OUT/MBNG_MF_NotifyReceivedValue.txt")
num=$(wc -l < "$TEST_OUT/MBNG_MF_NotifyReceivedValue.txt")
sent=1599  # line end of "sdcard": 0.5 s + 1.085 s + 14 bytes, 1 ms each (the time when it is parsed depends on the locks)
echo "loading started at ${load:-?} ms, line end of 'sdcard' sent at $sent ms, first motorfader value at ${mf:-?} ms"

check "line end of 'sdcard' sent while the files were loaded" \
  $(awk -v l="${load:-0}" -v c="$sent" -v m="${mf:-0}" 'BEGIN { print (l > 0 && c > l && c < m) ? 1 : 0 }')
check "loading isn't blocked: all 8 motorfader values sent ($(( num )))" $(( num >= 8 ))
check "'sdcard' is answered: DEFAULT.NGS in the directory" $(grep -q '^\[.......\] .*DEFAULT\.NGS$' "$t" && echo 1 || echo 0)
check "terminal still alive: 'help' is answered" $(grep -q 'this page' "$t" && echo 1 || echo 0)
exit $fail
