#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that the acknowledge
# which MIOS32 sends for SysEx commands isn't mixed with MIDI data of another task
# (MIOS32_MIDI_SYSEX_SendAck() has to take the MIDIOUT mutex, see MIOS32-TODO-8).
# A script sends SysEx messages of 22 to 98 bytes to OUT1 again and again (background task),
# and "ping" commands are received at IN1 meanwhile (MIDI task, answers at OUT1):
#  - they really arrive while the script sends (otherwise the test checks nothing)
#  - all SysEx messages at OUT1 are complete: nothing between F0 and F7
# Renode's UART drops some of the received bytes while it sends, so not each ping is
# answered. The last command is sent after the end of the script.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
t="$TEST_OUT/terminal.txt"
pings=200

python3 - "$TEST_OUT" <<'PY' || exit 1
import sys
# different lengths, so that the MIDI task interrupts the messages at different positions
ngr = []
for n in range(20, 100, 4):
    ngr += ['SEND SYSEX OUT1 0xf0 0x7d ' + ' '.join(str(i) for i in range(1, n)) + ' 0xf7', 'DELAY_MS 1']
# the script starts itself again, it runs from about 2 s to 7 s after the start: 111 * 20 messages
ngr += ['if ^value < 110', 'exec_meta RunSection:1 [^value + 1]', 'endif']
open(sys.argv[1] + '/DEFAULT.NGC', 'w').write('RESET_HW\n')
open(sys.argv[1] + '/DEFAULT.NGR', 'w').write('\n'.join(ngr) + '\n')
PY
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$TEST_OUT/DEFAULT.NGC" "$TEST_OUT/DEFAULT.NGR" || exit 1

run() { echo "emulation RunFor \"00:00:0$1\""; }

# TIM4: see boot.sh
{ renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 3.0
  for (( i=0; i<pings; ++i )); do
    for b in 0xf0 0x00 0x00 0x7e 0x32 0x00 0x0f 0xf7; do
      echo "sysbus.usart2 WriteChar $b"
      echo 'emulation RunFor "00:00:00.001"'
    done
  done
  run 3.0                                     # the script ends (checked below)
  renode_terminal_cmd "help"
  run 1.0
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

renode_terminal_out "$midi" > "$t"
read -r good ack mixed overlap <<< "$(python3 - "$midi" <<'PY'
import sys
data = bytes(b for b in open(sys.argv[1], 'rb').read() if b < 0xf8)    # without realtime
msg, good, ack, mixed, acks_between, overlap = None, 0, 0, 0, 0, 0
for b in data:
    if b == 0xf0:
        mixed += msg is not None        # new message before the end of the last one
        msg = bytearray([b])
    elif msg is None:
        mixed += 1                      # data outside of a message
    elif b >= 0x80 and b != 0xf7:
        mixed += 1; msg = None
    else:
        msg.append(b)
        if b == 0xf7:
            m = bytes(msg); msg = None
            if m[1] == 0x7d and m[2:-1] == bytes(range(1, len(m)-2)):
                good += 1; overlap += acks_between; acks_between = 0
            elif m == bytes([0xf0, 0, 0, 0x7e, 0x32, 0, 0x0f, 0, 0xf7]):
                ack += 1; acks_between += good > 0
            elif m[1] == 0x7d:
                mixed += 1
print(good, ack, mixed, overlap)
PY
)"
echo "$good complete SysEx messages of the script, $ack acknowledges ($overlap of them while the script sends), $mixed errors"
check "pings arrive while the script sends SysEx messages" $(( overlap >= 50 ))
check "no SysEx message is mixed with other data" $(( mixed == 0 ))
check "the script has ended: $good of 2220 messages" $(( good == 2220 ))
check "terminal: 'help' is answered afterwards" $(grep -q 'this page' "$t" && echo 1 || echo 0)
exit $fail
