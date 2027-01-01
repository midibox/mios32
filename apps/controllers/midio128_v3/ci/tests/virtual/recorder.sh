#!/bin/bash
# Checks the MIDI file recorder and player of MIDIO128 V3 on the virtual prototype (Renode,
# MBHP_CORE_STM32F4), and measures the stacks of the tasks which access the SD card for it:
#  - recording is started in the menu (EXIT + SOFT1), 8 buttons are played 60 times
#    (480 events, more than one cluster of the SD card), a MIDI Stop event finishes it
#  - the recorded file is played with MIDI clock: the same events in the same order
#  - at the end of the song the next file is opened (the same one again)
#  - used stack of the tasks: TASK_Hooks (writes the events of the buttons to the SD card),
#    TASK_Period_1mS (closes the file, opens and plays it). The stacks are filled with
#    0xa5, the unused part is counted
# The MIDI events are taken from the calls of MIOS32_MIDI_SendPackage() for OUT1.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1

heap=$("${MIOS32_GCC_PREFIX:-arm-none-eabi}-nm" -S "$elf" | awk '$4 == "ucHeap" { print "0x" $1, "0x" $2 }')
midi="$TEST_OUT/midi_out1.bin"; sent="$TEST_OUT/sent.txt"
run() { echo "emulation RunFor \"00:00:0$1\""; }
j10() { echo "sysbus.gpioPortE OnGPIO $(( 8 + $1 )) $2"; }   # J10 D0..7, false = pressed
midi2() { echo "sysbus.usart3 WriteChar $1"; }               # MIDI IN2
cmd() { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; run 0.3; }
EXIT=2; SOFT1=3

{ renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 5.5                                    # the SD card is checked
  cmd "set mclk_in IN2 on"
  renode_trace "$elf" MIOS32_MIDI_SendPackage "$sent" || exit 1
  j10 $EXIT false; run 0.1                   # recorder page
  j10 $SOFT1 false; run 0.1; j10 $SOFT1 true; run 0.1
  j10 $EXIT true; run 0.1
  for (( i=0; i<60; ++i )); do               # 8 buttons: one DIN register
    echo "sysbus.spi2.srio SetDin 0 $(( i % 2 ? 0xff : 0x00 ))"; run 0.025
  done
  run 0.1
  midi2 0xfc; run 0.5
  midi2 0xfa                                 # played with 120 BPM, until the next file starts
  for (( i=0; i<130; ++i )); do midi2 0xf8; run 0.020833; done
  midi2 0xfc; run 0.3
  cmd sdcard; run 0.3
  echo 'echo "HEAP"'
  echo "sysbus ReadBytes ${heap% *} $(( ${heap#* } ))"
} > "$TEST_OUT/commands.txt"
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

renode_terminal_out "$midi" > "$TEST_OUT/terminal.txt"
grep ' REC1\.MID$' "$TEST_OUT/terminal.txt" | tail -1 | sed 's/^/  | /'
check "REC1.MID is on the SD card" $(grep -q ' REC1\.MID$' "$TEST_OUT/terminal.txt" && echo 1 || echo 0)

python3 - "$sent" > "$TEST_OUT/result.txt" <<'PY'
import sys
ev = []
for l in open(sys.argv[1]):
    t, port, pkg = l.split()[:3]; pkg = int(pkg, 16)
    if int(port, 16) == 0x20 and (pkg >> 12) & 0xf == 9:
        ev.append((float(t), (pkg >> 16) & 0x7f, pkg >> 24))
e = [x[1:] for x in ev]
rec = e[:480]
play = e[480:]
while play and play[0][1] == 0: play.pop(0)   # note off events which are sent before the song starts
print(len(rec), int(play[:480] == rec), len(play))
PY
read -r n same played < "$TEST_OUT/result.txt"
check "buttons: $n events sent while recording (expected: 480)" $(( n == 480 ))
check "the recorded file is played: the same 480 events in the same order ($played played)" $(( same ))
check "end of the song: the next file is started (more than 480 events played)" $(( played > 480 ))

renode_bytes "$TEST_OUT/renode.log" HEAP | python3 -c '
import re, sys
h = bytes(int(x, 16) for x in re.findall(r"(?:0x)?([0-9a-fA-F]{2})\b", sys.stdin.read()))
for name in ("Hooks", "MIDI_Hooks", "1mS", "1mS_LP", "1mS_SD", "uIP"):
    m = re.search(rb"(?<![A-Za-z_])" + name.encode() + rb"\0", h)
    if not m: print(name, 0, 0); continue
    # task control block: the address of the stack is stored in front of the name
    stack = int.from_bytes(h[m.start()-4:m.start()], "little") - int(sys.argv[1], 16)
    size = (int.from_bytes(h[stack-4:stack], "little") & 0x7fffffff) - 8   # header of the heap block
    free = len(re.match(b"\xa5*", h[stack:stack+size]).group())
    print(name, size - free, size)' ${heap% *} > "$TEST_OUT/stacks.txt"
echo "Stacks (task, used bytes, size):"; sed 's/^/  | /' "$TEST_OUT/stacks.txt"
for t in Hooks 1mS; do
  read -r used size <<< "$(awk -v t=$t '$1 == t { print $2, $3 }' "$TEST_OUT/stacks.txt")"
  check "stack of the task $t: ${used:-?} of ${size:-?} bytes used, at least 128 free" $(( ${used:-0} > 0 && size - used >= 128 ))
done
exit $fail
