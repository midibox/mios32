#!/bin/bash
# Plays a song which changes the patterns of two groups with each measure on the
# virtual prototype (Renode, MBHP_CORE_STM32F4), see SEQ-TODO-15: also at fast tempos
# all notes of a measure, incl. the first step, have to come from the new pattern.
# The session is created by ci/bin/session.py (patterns A1 and A2), song: 1:A1 2:A1,
# 1:A2 2:A2, jump to the first position.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
addr() { arm-none-eabi-nm "$elf" | awk -v s="$1" '$3 == s { print "0x" $1; exit }'; } # <symbol>
active=$(addr song_active)
[[ -n "$active" ]] || { echo "song_active not found in $elf"; exit 1; }
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$CI_DIR/bin/session.py" songswitch "$RENODE_SDCARD" "$APP_DIR/hwcfg/standard_v4/MBSEQ_HW.V4" || exit 1

tempos="140 200 240 300"   # one start of the sequencer for each tempo
run() { echo "emulation RunFor \"00:00:$1\""; }
terminal() { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; run 00.1; }
{ echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/midi_out1.bin true"
  run 05.5                                # SD card is checked after 3 seconds
  echo "sysbus WriteByte $active 1"       # song mode
  for bpm in $tempos; do
    terminal "ai global bpm=$bpm"
    terminal "ai button play"; run 08.0; terminal "ai button stop"; run 00.2
  done
} > "$TEST_OUT/commands.txt"
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

PYTHONPATH="$CI_DIR/bin" python3 - "$TEST_OUT/midi_out1.bin" $tempos <<'PY'
import sys
from session import GATES, events, note

played = list(events(sys.argv[1]))
fail = 0
for start, bpm in enumerate(sys.argv[2:], 1):
    for group in (0, 1):
        got = [n for s, _, status, n, velocity in played if s == start and status == 0x90 + 4 * group and velocity]
        measures = wrong = pos = 0
        other = ""
        while pos + len(GATES[measures % 2]) <= len(got):
            pattern = measures % 2
            gates = GATES[pattern]
            notes = got[pos:pos + len(gates)]
            expected = [note(group, pattern, step) for step in gates]
            wrong += notes[0] != expected[0]
            if notes[1:] != expected[1:]:
                other = ", measure %d: notes %s instead of %s" % (measures + 1, notes, expected)
                break
            pos += len(gates)
            measures += 1
        # 8 seconds, 4 steps per beat
        ok = measures >= int(bpm) * 8 // 240 - 1 and not wrong and not other
        fail |= not ok
        print("  %s %s BPM, group %d: %d measures, first step from the old pattern: %d%s"
              % ("ok     " if ok else "FAILED ", bpm, group + 1, measures, wrong, other))
sys.exit(fail)
PY
