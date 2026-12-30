#!/bin/bash
# Values in scripts on the virtual prototype (Renode, MBHP_CORE_STM32F4), see
# NG-TODO-9. The configuration is ci/config/values:
#  - SysEx variables (^dev, ^chk, ...) in SEND SYSEX
#  - PitchBend and NRPN with values larger than 255
#  - DELAY_MS with more than 32767 mS, negative numbers
#  - results which are out of range when the section is executed: the event is skipped
# Each section is executed with tokens (STM32F4), and with the patch NOTOKEN like on
# the LPC17 and STM32F103 (see errors.sh): both have to send the same MIDI events.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
t="$TEST_OUT/terminal.txt"
cfg="$CI_DIR/config/values"
cp "$cfg/DEFAULT.NGR" "$TEST_OUT/NOTOKEN.NGR"
{ cat "$cfg/DEFAULT.NGC"; echo "TokenizedNgr 0"; } > "$TEST_OUT/NOTOKEN.NGC"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$cfg"/DEFAULT.NG[CR] "$TEST_OUT"/NOTOKEN.NG[CR] || exit 1
# messages of the background task: see errors.sh
debug_port=$("${MIOS32_GCC_PREFIX:-arm-none-eabi}-readelf" -s "$elf" |
  awk '$4 == "FILE" { f = $8 } f == "mios32_midi.c" && $8 == "debug_port" { print "0x" $2 }')
[[ -n "$debug_port" ]] || { echo "ERROR: debug_port not found in $elf"; exit 1; }

run() { echo "emulation RunFor \"00:00:0$1\""; }
terminal() { renode_terminal_cmd "$1"; run $2; }

# section and expected MIDI events
sections=(1 2 3 4 5 6)
names=("SysEx variables: sent once, checksum, string" "SysEx: value and missing label"
  "PitchBend and NRPN with values larger than 255" "DELAY_MS 40000: second event not sent immediately"
  "results out of range: events skipped" "negative numbers")
expected=(
  "f0 7d 03 55 f7 | f0 7d 03 04 05 06 07 f7 | f0 7d 01 02 03 06 f7 | f0 7d 41 42 03 02 01 f7"
  "f0 7d 00 f7 | f0 7d 01 f7 | b0 02 01"
  "e0 00 40 | e0 68 47 | e0 00 00 | b0 63 07 | b0 62 68 | b0 06 0f | b0 26 50 | b0 06 7f | b0 26 7f | e0 68 47"
  "b0 04 01"
  "b0 05 01 | b0 05 04"
  "b0 06 01 | b0 06 02")

# TIM4: see boot.sh
{ renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 4.0
  echo "sysbus WriteByte $debug_port 0x20"
  for patch in DEFAULT NOTOKEN; do
    terminal "load $patch" 1.0
    for s in "${sections[@]}"; do
      [[ $s == 6 ]] && terminal "ngr_value -5" 0.1 || terminal "ngr_value 0" 0.1
      terminal "run $s" 0.7
    done
  done
  terminal "help" 0.5
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
renode_terminal_out "$midi" > "$t"
echo "Terminal output:"; grep -v "^  " "$t" | sed 's/^/  | /' | cut -c1-140 | head -${VALUES_LINES:-60}

# MIDI events without terminal messages, one line per script run
python3 - "$midi" > "$TEST_OUT/runs.txt" <<'P'
import sys
d = bytes(b for b in open(sys.argv[1], "rb").read() if b < 0xf8); i = 0; st = None; runs = []
while i < len(d):
    if d[i] == 0xf0:
        e = d.find(b"\xf7", i); e = len(d) if e < 0 else e
        if d[i+1:i+5] == b"\0\0\x7e\x32":
            if b"Executing" in d[i:e]: runs.append([])
            if b"NGR value set" in d[i:e] and runs: runs.append(None) if runs[-1] is not None else None
        elif runs and runs[-1] is not None: runs[-1].append(d[i:e+1].hex(" "))
        i = e + 1; st = None
    elif d[i] >= 0x80: st = d[i]; i += 1
    elif st:
        n = 1 if st & 0xe0 == 0xc0 else 2
        if runs and runs[-1] is not None: runs[-1].append((bytes([st]) + d[i:i+n]).hex(" "))
        i += n
    else: i += 1
for r in runs:
    if r is not None: print(" | ".join(r))
P

i=0
for mode in "with tokens (STM32F4)" "without tokens (like LPC17)"; do
  for n in "${!sections[@]}"; do
    i=$(( i + 1 )); got=$(sed -n ${i}p "$TEST_OUT/runs.txt")
    check "$mode: ${names[n]}" $([[ "$got" == "${expected[n]}" ]] && echo 1 || echo 0)
    [[ "$got" == "${expected[n]}" ]] || { echo "          sent:     $got"; echo "          expected: ${expected[n]}"; }
  done
done
loading=$(awk '/Executing/ { exit } { print }' "$t" | grep -c "ERROR")
check "no line reported as wrong while loading" $([[ $loading == 0 ]] && echo 1 || echo 0)
ignored=$(grep -c "ERROR: command ignored in section 5" "$t")
check "with tokens: the 4 commands with a value out of range are reported ($ignored)" $([[ $ignored == 4 ]] && echo 1 || echo 0)
check "terminal: 'help' is answered afterwards" $(grep -q 'this page' "$t" && echo 1 || echo 0)
exit $fail
