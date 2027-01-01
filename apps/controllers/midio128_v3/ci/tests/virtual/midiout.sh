#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that the tasks of MIDIO128 V3
# don't mix their data at the same MIDI OUT port (lock MIDIOUT, see MIOS32-TODO-8).
# The patch is requested block by block via SysEx at IN1 (answers of 265 bytes at OUT1, sent by
# the MIDI task), with a ping of MIOS Studio in between (answer of MIOS32). Meanwhile:
#  - buttons at DIN pins (TASK_Hooks) and of a matrix (TASK_Period_1mS) are played
#  - the sequencer is started and stopped with MIDI Start/Stop at IN2: it sends the
#    "all notes off" and "reset controllers" events (TASK_Period_1mS)
# Nothing may be sent between F0 and F7, and no event of the buttons gets lost.
# Before V3.022 the answers were damaged. The bytes are taken from OUT1 itself.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
patch=$(arm-none-eabi-nm "$elf" | awk '$3 == "midio_patch_matrix" { print $1 }')
[[ -n "$patch" ]] || { echo "midio_patch_matrix not found in $elf"; exit 1; }
midi="$TEST_OUT/midi_out1.bin"; keys="$TEST_OUT/keys.txt"

python3 - "$((16#$patch))" "$keys" > "$TEST_OUT/play.resc" <<'PY'
import sys
patch, keys = int(sys.argv[1]), open(sys.argv[2], "w")
def run(ms): print(f'emulation RunFor "00:00:{ms / 1000:06.3f}"')
def rx(uart, data):
    for b in data: print(f"sysbus.{uart} WriteChar 0x{b:02x}"); run(1)
def key(on, pin, chn, note):
    print(f"sysbus.spi2.srio {'Press' if on else 'Release'} {pin}" if chn == 0 else
          f"sysbus.spi2.srio Matrix{'Press' if on else 'Release'} {pin}")
    print(chn, note, int(on), file=keys)
# matrix 1: ports USB1 and OUT1, mode, channel 3, first note, DIN and DOUT SR 8
for i, b in enumerate([0x11, 0x10, 0, 3, 0x30, 8, 8]): print(f"sysbus WriteByte 0x{patch + i:08x} 0x{b:02x}")
print("sysbus.spi2.srio Matrix 8 8 0"); run(100)
for n in range(24):
    rx("usart2", [0xf0, 0x00, 0x00, 0x7e, 0x44, 0x03, n % 8, 0xf7])     # read patch block
    if n % 3 == 1: rx("usart3", [0xfa])                                 # MIDI Start
    if n % 3 == 2: rx("usart3", [0xfc])                                 # MIDI Stop
    for on in (1, 0):
        key(on, n, 0, 0x30 + n); run(5); key(on, 9 * (n % 8), 2, 0x30 + 9 * (n % 8)); run(20)
    rx("usart2", [0xf0, 0x00, 0x00, 0x7e, 0x32, 0x00, 0x0f, 0xf7]); run(150)   # ping
PY

{ renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  echo 'emulation RunFor "00:00:05.5"'       # the SD card is checked
  echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "set mclk_in IN2 on"
  echo 'emulation RunFor "00:00:00.5"'
  cat "$TEST_OUT/play.resc"
  renode_terminal_cmd help
  echo 'emulation RunFor "00:00:01"'
} > "$TEST_OUT/commands.txt"
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

python3 - "$midi" "$keys" > "$TEST_OUT/result.txt" <<'PY'
import sys
data = [b for b in open(sys.argv[1], 'rb').read() if b < 0xf8]    # without realtime events
keys = [tuple(map(int, l.split())) for l in open(sys.argv[2])]
msg, status, par, mixed, dumps, pings, events, broken = None, 0, [], 0, 0, 0, [], False
for b in data:
    if b == 0xf0:
        mixed += msg is not None or bool(par)
        msg, status, par = [b], 0, []
    elif b == 0xf7:
        if msg is None: mixed += 1; continue
        m = msg + [b]; msg = None
        if m[1:6] == [0, 0, 0x7e, 0x44, 0x04]:
            ok = len(m) == 265 and sum(m[6:-1]) & 0x7f == 0     # block number, 256 bytes, checksum
            dumps += ok; mixed += not ok
        pings += m == [0xf0, 0, 0, 0x7e, 0x32, 0, 0x0f, 0, 0xf7]
    elif b >= 0x80:
        mixed += msg is not None or bool(par)
        broken = msg is not None; msg, status, par = None, b, []
    elif msg is not None: msg.append(b)
    elif not status: mixed += 1
    else:
        par.append(b)
        if len(par) == (1 if status & 0xe0 == 0xc0 else 2): events.append((status, *par)); par = []; status = 0 if broken else status
def notes(c): return [(c, e[1], int(e[2] > 0)) for e in events if e[0] in (0x90 | c, 0x80 | c)]
off = sum(e[0] & 0xf0 == 0xb0 and e[1] == 123 for e in events)
def check(ok, text): print(int(ok), text)
check(mixed == 0, f"no message is mixed with the data of another task: {mixed} errors")
check(dumps == 24, f"patch dump: {dumps} complete blocks (expected: 24)")
check(pings >= 20, f"ping: {pings} answers (24, and 2 of the terminal)")
for c, name in ((0, "DIN pins"), (2, "matrix")):
    e, g = [k for k in keys if k[0] == c], notes(c)
    check(e == g, f"{name}: {len(g)} events in the right order (expected: {len(e)})")
check(off >= 16 * 16, f"sequencer: {off} 'all notes off' events (expected: at least 256)")
PY
fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
while read -r ok text; do check "$text" "$ok"; done < "$TEST_OUT/result.txt"
check "all 6 results available" $(( $(wc -l < "$TEST_OUT/result.txt") == 6 ))
renode_terminal_out "$midi" > "$TEST_OUT/terminal.txt"
check "the terminal still answers ('help')" $(grep -a -c -m1 "this page" "$TEST_OUT/terminal.txt")
exit $fail
