#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that several button
# matrices of MIDIO128 V3 don't disturb each other. Two 8x8 matrices are
# connected (1: DOUT/DIN SR1, MIDI channel 3; 2: DOUT/DIN SR2, channel 4):
#  - hold:  a key of matrix 2 is held while keys of matrix 1 are played. Each key
#           sends a single Note On and Off
#  - play:  keys of matrix 2 are played while matrix 1 has permanent changes (and is
#           debounced): each key is reported within 20 ms, and none gets lost
#  - the contacts are never handled as normal buttons (DIN pins: channel 1)
# Before V3.022 the matrices behind a debounced one weren't scanned.
# The MIDI events are taken from the calls of MIOS32_MIDI_SendPackage() for OUT1.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
patch=$(arm-none-eabi-nm "$elf" | awk '$3 == "midio_patch_matrix" { print $1 }')
size=$(arm-none-eabi-nm -S "$elf" | awk '$4 == "midio_patch_matrix" { print $2 }')
[[ -n "$patch" && -n "$size" ]] || { echo "midio_patch_matrix not found in $elf"; exit 1; }
entry=$(( 16#$size / 16 )) # size of midio_patch_matrix_entry_t (16 matrices)
rec="$TEST_OUT/midi.txt"; : > "$rec"
keys="$TEST_OUT/keys.txt"; : > "$keys"   # <hold|play> <time in ms> <on|off> <matrix> <key>

python3 - "$((16#$patch))" "$entry" "$keys" > "$TEST_OUT/keys.resc" <<'PY'
import sys
patch, entry = int(sys.argv[1]), int(sys.argv[2])
out, keys = [], open(sys.argv[3], "w")
# ports (USB1, OUT1, OSC1 as default), mode, channel, first note, DIN and DOUT SR
for m in (0, 1):
    for i, b in enumerate([0x11, 0x10, 0, 3 + m, 0x30, 1 + m, 1 + m]):
        out.append(f"sysbus WriteByte 0x{patch + m * entry + i:08x} 0x{b:02x}")
    out.append(f"sysbus.spi2.srio Matrix {1 + m} {1 + m} {m}")
t = 0
def run(ms):
    global t
    out.append(f'emulation RunFor "00:00:{ms / 1000:06.3f}"'); t += ms
def key(phase, on, m, k):
    out.append(f"sysbus.spi2.srio Matrix{'Press' if on else 'Release'} {m * 64 + k}")
    print(phase, t, "on" if on else "off", m + 1, k, file=keys)
run(300)
key("hold", 1, 1, 42); run(50)
for k in (0, 9, 18, 27, 36, 45, 54, 63):
    key("hold", 1, 0, k); run(37); key("hold", 0, 0, k); run(41)
key("hold", 0, 1, 42); run(100)
# matrix 1: a change each 11 ms (toggles 8 keys in turn); matrix 2: 32 key presses, 22 ms each
state, n, note = [0] * 8, 0, None
for i in range(128):
    k = n % 8; state[k] ^= 1; key("play", state[k], 0, k * 9); n += 1
    if i % 4 == 1: note = (i // 4 * 5 + 3) % 64; key("play", 1, 1, note)
    if i % 4 == 3 and note is not None: key("play", 0, 1, note)
    run(11)
run(200)
print("\n".join(out))
PY

{ echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/midi.bin true"
  renode_j10_open
  echo 'emulation RunFor "00:00:05.5"'  # SD card is checked, default files are created
  renode_trace "$elf" MIOS32_MIDI_SendPackage "$rec" || exit 1
  cat "$TEST_OUT/keys.resc"
  echo "sysbus.usart2 WriteChar 0xf7"    # see etc/renode/README.md
  renode_terminal_cmd help
  echo 'emulation RunFor "00:00:00.5"'
} > "$TEST_OUT/commands.txt"
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

# one line per check: <ok 0/1> <description>
python3 - "$keys" "$rec" > "$TEST_OUT/result.txt" <<'PY'
import sys
START = 5500   # time of the first key list entry
keys = [l.split() for l in open(sys.argv[1])]
keys = [(p, START + int(t), on == "on", int(m), int(k)) for p, t, on, m, k in keys]
ev = []        # events at OUT1 (port 0x20): time, channel, note, on
for l in open(sys.argv[2]):
    t, port, pkg = l.split()[:3]; pkg = int(pkg, 16)
    if int(port, 16) == 0x20 and (pkg >> 12) & 0xf == 9:
        ev.append((float(t), ((pkg >> 8) & 0xf) + 1, (pkg >> 16) & 0x7f, (pkg >> 24) > 0))
def check(ok, text): print(int(ok), text)
split = min(t for p, t, *_ in keys if p == "play")
def expected(phase, m): return sorted((0x30 + k & 0x7f, on) for p, t, on, mm, k in keys if p == phase and mm == m)
def got(phase, m): return sorted((n, on) for t, c, n, on in ev if c == m + 2 and (t < split) == (phase == "hold"))
for m, text in ((2, "held key of matrix 2"), (1, "8 keys of matrix 1")):
    e, g = expected("hold", m), got("hold", m)
    check(e == g, f"hold: {text}: {len(g)} events (expected: {len(e)})")
e, g = expected("play", 2), got("play", 2)
check(e == g, f"play: 32 key presses of matrix 2 while matrix 1 changes permanently: {len(g)} events (expected: {len(e)})")
delay = []
for p, t, on, m, k in keys:
    if p == "play" and m == 2:
        d = [x - t for x, c, n, o in ev if c == 4 and n == (0x30 + k & 0x7f) and o == on and x >= t]
        delay.append(min(d) if d else 9999)
check(max(delay) <= 20, f"play: keys of matrix 2 are reported after max. {max(delay):.0f} ms (allowed: 20)")
din = [x for x in ev if x[1] == 1]
check(not din, f"no contact is handled as normal button: {len(din)} events")
PY
fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
while read -r ok text; do check "$text" "$ok"; done < "$TEST_OUT/result.txt"
check "all 5 results available" $(( $(wc -l < "$TEST_OUT/result.txt") == 5 ))
renode_terminal_out "$TEST_OUT/midi.bin" > "$TEST_OUT/terminal.txt"
check "the terminal still answers ('help')" $(grep -a -c -m1 "this page" "$TEST_OUT/terminal.txt")
exit $fail
