#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that notes which
# are received while patches are loaded don't block MIDIbox NG and don't get
# lost (NG-TODO-1). The patches ci/config/notes/NGN1 and NGN2 load each other
# by script again and again (in the background task, like the menu does), and
# restore a snapshot with motorfader values. Meanwhile a note is sent to MIDI
# IN1 every 50 ms:
#  - the router sends each note to MIDI OUT2, in the same order
#  - each patch is loaded several times (each time the script sends a CC to
#    MIDI OUT2), and "help" is answered afterwards
# Nothing is sent to MIDI OUT1 while the notes are received: in the emulation a
# byte sent to OUT1 can delete the byte received at IN1 (not on the real chip,
# see etc/renode/README.md).
# Loading takes about 0.7 s. Meanwhile the notes wait in the MIDI IN buffer (64
# bytes): if more than 21 notes are received at MIDI IN1-4, the others get lost.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

num_notes=180

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
midi2="$TEST_OUT/midi_out2.bin"
t="$TEST_OUT/terminal.txt"

# snapshot 0 with the values of EVENT_MF 1..8 (see locks.sh)
python3 -c '
import struct, sys
items = b"".join(struct.pack("<HHB", 0xa000 | i, i * 10, 0) for i in range(1, 9))
for f in sys.argv[1:]:
    open(f, "wb").write(struct.pack("<III", 0, 0, 8 + 128*4) + bytes(127*4) + struct.pack("<I", 4 + len(items)) + items)
' "$TEST_OUT/NGN1.NGS" "$TEST_OUT/NGN2.NGS" || exit 1
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$CI_DIR"/config/notes/*.NG[CR] "$TEST_OUT"/NGN?.NGS || exit 1

# TIM4: see boot.sh
{ renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  echo "sysbus.usart3 CreateFileBackend @$midi2 true"
  echo 'emulation RunFor "00:00:00.5"'
  echo "sysbus WriteDoubleWord 0x40000800 0"
  echo 'emulation RunFor "00:00:04"'
  renode_terminal_cmd "load NGN1"
  echo 'emulation RunFor "00:00:00.5"'
  for ((i=0; i<num_notes; ++i)); do
    for b in 0x90 $(( i % 128 )) $(( 1 + i / 128 )); do
      echo "sysbus.usart2 WriteChar $b"
      echo 'emulation RunFor "00:00:00.001"'
    done
    echo 'emulation RunFor "00:00:00.047"'
  done
  echo 'emulation RunFor "00:00:01"'
  renode_terminal_cmd "load DEFAULT"          # stops the script; takes about 3 s
  echo 'emulation RunFor "00:00:05"'
  renode_terminal_cmd "help"
  echo 'emulation RunFor "00:00:01"'
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

renode_terminal_out "$midi" > "$t"
# <notes in the right order> <notes> <forwarded CCs> <loads of NGN1> <loads of NGN2>
read -r ordered notes ccs load1 load2 < <(python3 - "$midi2" <<'P'
import sys
def events(path):
    d = open(path, "rb").read(); i = 0; st = None; ev = []
    while i < len(d):
        if d[i] == 0xf0:
            e = d.find(b"\xf7", i); i = (len(d) if e < 0 else e) + 1; st = None
        elif d[i] >= 0xf8: i += 1
        elif d[i] >= 0x80: st = d[i]; i += 1
        elif st and st < 0xf0:
            n = 1 if st >> 4 in (0xc, 0xd) else 2
            ev.append((st,) + tuple(d[i:i+n])); i += n
        else: i += 1
    return ev
ev = events(sys.argv[1])
notes = [e[1] + 128 * (e[2] - 1) for e in ev if e[0] == 0x90]
ordered = 0
for n in notes:
    if n == ordered: ordered += 1
print(ordered, len(notes), sum(e[0] == 0xb1 for e in ev), sum(e[:2] == (0xb2, 1) for e in ev), sum(e[:2] == (0xb2, 2) for e in ev))
P
)
echo "$notes notes sent to OUT2, $ccs forwarded as CC; NGN1 loaded $load1 times, NGN2 $load2 times"

check "each patch is loaded at least 4 times while the notes are received" $(( load1 >= 4 && load2 >= 4 ))
check "all $num_notes notes are sent to OUT2 in the same order" $(( ordered == num_notes && notes == num_notes ))
check "all $num_notes notes are forwarded by the EVENT_RECEIVER" $(( ccs == num_notes ))
check "no error messages" $(grep -q -E 'ERROR|FAILURE' "$t" && echo 0 || echo 1)
check "terminal still alive: 'help' is answered" $(grep -q 'this page' "$t" && echo 1 || echo 0)
exit $fail
