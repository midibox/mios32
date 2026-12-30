#!/bin/bash
# Script with wrong lines on the virtual prototype (Renode, MBHP_CORE_STM32F4),
# see NG-TODO-6: ci/config/errors/DEFAULT.NGR contains wrong commands, a wrong IF
# and ELSEIF condition, and commands behind ELSE and ENDIF.
#  - each wrong line is reported in the MIOS terminal with its line number
#  - no other line is reported, also if it contains variables or a port number
#  - all other lines are executed, in all sections until the end of the script
#  - nothing between a wrong IF or ELSEIF and its ENDIF is executed
# This is checked with tokens (STM32F4), and with the patch NOTOKEN, which is the
# same with "TokenizedNgr 0": the script is executed while it is read, like on the
# LPC17 and STM32F103.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
t="$TEST_OUT/terminal.txt"
cfg="$CI_DIR/config/errors"
cp "$cfg/DEFAULT.NGR" "$TEST_OUT/NOTOKEN.NGR"
{ cat "$cfg/DEFAULT.NGC"; echo "TokenizedNgr 0"; } > "$TEST_OUT/NOTOKEN.NGC"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$cfg"/DEFAULT.NG[CR] "$TEST_OUT"/NOTOKEN.NG[CR] || exit 1

# The messages of the background task go to USB by default, which isn't emulated:
# send them to MIDI OUT1 (UART0) by changing debug_port of mios32_midi.c
debug_port=$("${MIOS32_GCC_PREFIX:-arm-none-eabi}-readelf" -s "$elf" |
  awk '$4 == "FILE" { f = $8 } f == "mios32_midi.c" && $8 == "debug_port" { print "0x" $2 }')
[[ -n "$debug_port" ]] || { echo "ERROR: debug_port not found in $elf"; exit 1; }

run() { echo "emulation RunFor \"00:00:0$1\""; }
terminal() { renode_terminal_cmd "$1"; run $2; }

# TIM4: see boot.sh
{ renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 4.0
  echo "sysbus WriteByte $debug_port 0x20"
  terminal "load DEFAULT" 1.0
  for i in 1 2 3 4 5; do terminal "run $i" 0.5; done
  terminal "load NOTOKEN" 1.0
  for i in 1 2 3 4 5; do terminal "run $i" 0.5; done
  terminal "help" 0.5
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

renode_terminal_out "$midi" > "$t"
echo "Terminal output:"; grep -v "^  " "$t" | sed 's/^/  | /' | head -${ERRORS_LINES:-60}

# MIDI events and terminal messages in the order they were sent, one line per script run
python3 - "$midi" > "$TEST_OUT/runs.txt" <<'P'
import re, sys
d = bytes(b for b in open(sys.argv[1], "rb").read() if b < 0xf8); i = 0; st = None; runs = []; active = False
while i < len(d):
    if d[i] == 0xf0:
        e = d.find(b"\xf7", i); e = len(d) if e < 0 else e
        m = re.search(r"\^section==(\d+)", d[i:e].decode("latin1"))
        if m and b"Executing" in d[i:e]: runs.append([m.group(1)]); active = True
        if b"loaded from SD Card" in d[i:e]: active = False    # section 0 is executed after loading
        i = e + 1; st = None
    elif d[i] >= 0x80: st = d[i]; i += 1
    elif st == 0xb0:
        if active: runs[-1].append("%d:%d" % (d[i], d[i+1]))
        i += 2
    else: i += 1
for r in runs: print(" ".join(r))
P
echo "Sections and their CC events:"; sed 's/^/  | /' "$TEST_OUT/runs.txt"

# line numbers of the wrong lines (the line behind each comment with WRONG)
wrong=$(awk 'w { print NR; w = 0 } /^ *# WRONG/ { w = 1 }' "$cfg/DEFAULT.NGR"; grep -n "^endif SEND" "$cfg/DEFAULT.NGR" | cut -d: -f1)
expected=("1 1:1 1:2 1:3 1:4 1:5 1:6 1:7 4:3 9:1" "2 4:3 9:2" "3 3:1 4:3 9:3" "4 4:1 9:4" "5 4:3 5:1 5:2 5:3 9:5")
i=0
for mode in "with tokens (STM32F4)" "without tokens (like LPC17)"; do
  for section in 1 2 3 4 5; do
    i=$(( i + 1 ))
    check "section $section $mode: ${expected[section-1]#* }" $([[ "$(sed -n ${i}p "$TEST_OUT/runs.txt")" == "${expected[section-1]}" ]] && echo 1 || echo 0)
  done
done
missing=""
for l in $wrong; do awk '/NOTOKEN/ { exit } { print }' "$t" | grep -q "^\[MBNG_FILE_R:$l\] ERROR" || missing+=" $l"; done
check "all $(echo $wrong | wc -w | xargs) wrong lines reported with their line number while loading (missing:${missing:- none})" $([[ -z "$missing" ]] && echo 1 || echo 0)
other=$(awk '/NOTOKEN/ { exit } { print }' "$t" | sed -n 's/^\[MBNG_FILE_R:\([0-9]*\)\] ERROR.*/\1/p' | sort -nu | grep -vxF "$wrong" | xargs)
check "no other lines reported while loading (reported: ${other:-none})" $([[ -z "$other" ]] && echo 1 || echo 0)
check "terminal: 'help' is answered afterwards" $(grep -q 'this page' "$t" && echo 1 || echo 0)
exit $fail
