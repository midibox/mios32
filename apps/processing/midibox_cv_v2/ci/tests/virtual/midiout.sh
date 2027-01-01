#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that the tasks of MIDIbox CV V2
# don't mix their data at the same MIDI OUT port (lock MIDIOUT).
# The parameters of CV1 and CV2 are requested with NRPN 0x3c00 at IN1 and sent to OUT1 by the
# MIDI task: first undisturbed (reference), then while
#  - encoders of the LRE modules are turned, each step is sent as NRPN, too (TASK_Hooks)
#  - MIOS Studio sends a ping and the terminal command "help" (answers as SysEx)
# A NRPN consists of 2 to 4 CC events: if one of another NRPN is sent in between, the receiver
# changes the wrong parameter. Nothing may be sent between F0 and F7.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"
source "$CI_DIR/bin/cv_lib.sh"

cv_build || exit $?
cv_sdcard 4 "$APP_DIR/hwcfg/standard/MBCV_HW.CV2" || exit 1
size() { echo "echo \"$1\""; echo "python \"import os; print(os.path.getsize('$out1'))\""; }

{ cv_start; run 06.0
  size START; nrpn 0x3c00 3; run 02.5; size REFERENCE
  nrpn 0x3c00 3
  midi 0xf0 0x00 0x00 0x7e 0x32 0x00 0x0f 0xf7
  renode_terminal_cmd help
  for i in {1..30}; do        # LRE1_ENC1..16: two pins each, from SR 3
    p=$(( 16 + 2 * (i % 16) ))
    for a in "Press $p" "Press $(( p + 1 ))" "Release $p" "Release $(( p + 1 ))"; do echo "sysbus.spi2.srio $a"; run 00.01; done
  done
  midi 0xf0 0x00 0x00 0x7e 0x32 0x00 0x0f 0xf7; run 03.0
} > "$TEST_OUT/commands.txt"
cv_run || exit 1

python3 - "$out1" "$(pin START)" "$(pin REFERENCE)" > "$TEST_OUT/result.txt" <<'PY'
import sys
data = open(sys.argv[1], "rb").read(); start, ref = int(sys.argv[2]), int(sys.argv[3])
def decode(data):
    nrpns, mixed, pings, help_ok = [], 0, 0, False
    msg, status, par, msb, lsb, value, order = None, 0, [], None, None, None, ""
    for b in data:
        if b >= 0xf8: continue
        if b == 0xf0: mixed += msg is not None or bool(par); msg, status, par = [], 0, []
        elif b == 0xf7:
            if msg is None: mixed += 1; continue
            pings += msg == [0, 0, 0x7e, 0x32, 0, 0x0f, 0]; help_ok |= b"this page" in bytes(msg); msg = None
        elif b >= 0x80: mixed += msg is not None or bool(par); msg, status, par = None, b, []
        elif msg is not None: msg.append(b)
        else:
            par.append(b)
            if len(par) < 2: continue
            cc, v = par; par = []
            if status != 0xb0: continue
            # order of a NRPN: [63] [62] 06 26
            if cc == 0x63: mixed += value is not None; msb = v
            elif cc == 0x62: mixed += value is not None; lsb = v
            elif cc == 0x06: mixed += value is not None; value = v
            elif cc == 0x26:
                if value is None: mixed += 1
                else: nrpns.append(((msb or 0) << 7 | (lsb or 0), value << 7 | v)); value = None
    return nrpns, mixed, pings, help_ok
a, mixed_a, _, _ = decode(data[start:ref])
b, mixed_b, pings, help_ok = decode(data[ref:])
def check(ok, text): print(int(ok), text)
numbers = [n for n, v in a]
check(len(a) > 200 and not mixed_a, f"undisturbed: {len(a)} parameters received")
check(mixed_b == 0, f"no message is mixed with the data of another task: {mixed_b} errors")
i, extra = 0, []
for n, v in b:
    if i < len(numbers) and n == numbers[i]: i += 1
    else: extra.append(n)
check(i == len(numbers), f"with encoders and terminal: {i} of {len(numbers)} parameters in the right order")
wrong = [n for n in extra if n not in numbers]
check(len(extra) >= 10 and not wrong, f"encoders: {len(extra)} changes sent (at least 10), {len(wrong)} with a wrong number")
check(pings == 2 and help_ok, f"MIOS Studio: {pings} of 2 pings answered, 'help' complete")
PY
while read -r ok text; do check "$text" "$ok"; done < "$TEST_OUT/result.txt"
check "all 5 results available" $(( $(wc -l < "$TEST_OUT/result.txt") == 5 ))
exit $fail
