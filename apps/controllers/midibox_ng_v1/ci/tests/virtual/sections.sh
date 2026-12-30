#!/bin/bash
# Script sections which start other sections, on the virtual prototype (Renode,
# MBHP_CORE_STM32F4), see NG-TODO-2. The configuration is ci/config/sections:
#  - sections which are started by a section are executed after it, in the
#    requested order and with their own value, also if it contains a delay
#  - endless scripts are stopped, too many requested sections are reported
#  - a script loads a snapshot which starts sections
#  - LOAD in a script which was started by other sections and 5 forwards
#  - stack: each task may use up to 2200 of 2400 bytes. The stacks are filled
#    with 0xa5, the unused part is counted afterwards.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }
max_stack=2200

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
t="$TEST_OUT/terminal.txt"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$CI_DIR"/config/sections/* || exit 1
bin=${MIOS32_GCC_PREFIX:-arm-none-eabi}
heap=$($bin-nm -S "$elf" | awk '$4 == "ucHeap" { print "0x" $1, "0x" $2 }')
# messages of the background task: see errors.sh
debug_port=$($bin-readelf -s "$elf" |
  awk '$4 == "FILE" { f = $8 } f == "mios32_midi.c" && $8 == "debug_port" { print "0x" $2 }')
[[ -n "$debug_port" && -n "$heap" ]] || { echo "ERROR: debug_port or ucHeap not found in $elf"; exit 1; }

run() { echo "emulation RunFor \"00:00:0$1\""; }
cc() { echo "echo \"STEP $1\""; for b in 0xb0 $1 0x7f; do echo "sysbus.usart2 WriteChar $b"; done; run $2; renode_terminal_cmd "ngr_value $1"; run 0.1; }

# TIM4: see boot.sh
{ renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 4.0
  echo "sysbus WriteByte $debug_port 0x20"
  cc 1 0.3; cc 2 0.4; cc 3 0.3; cc 4 0.3; cc 5 0.3; cc 6 0.7
  cc 7 0.45; cc 1 0.4
  cc 31 0.5; cc 32 1.5
  echo 'echo "HEAP"'
  echo "sysbus ReadBytes ${heap% *} $(( ${heap#* } ))"
  renode_terminal_cmd "help"
  run 0.5
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
renode_terminal_out "$midi" > "$t"
echo "Terminal output:"; grep -v "^  " "$t" | sed 's/^/  | /' | cut -c1-140 | head -${SECTIONS_LINES:-40}

# CC events of the script (channel 2), one line per step: the answer of the
# terminal command "ngr_value" is sent after each step
python3 - "$midi" > "$TEST_OUT/steps.txt" <<'P'
import re, sys
d = bytes(b for b in open(sys.argv[1], "rb").read() if b < 0xf8); i = 0; st = None; cur = []
while i < len(d):
    if d[i] == 0xf0:
        e = d.find(b"\xf7", i); e = len(d) if e < 0 else e
        if d[i+1] == 0x7d: cur.append("label=" + d[i+2:e].decode("latin1"))
        if b".NGR value set" in d[i:e]: print(" ".join(cur)); cur = []
        i = e + 1; st = None
    elif d[i] >= 0x80: st = d[i]; i += 1
    elif 0xb0 <= (st or 0) <= 0xbf:
        if st == 0xb1: cur.append("%d:%d" % (d[i], d[i+1]))
        i += 2
    else: i += 1
P
echo "CC events per step:"; sed 's/^/  | /' "$TEST_OUT/steps.txt" | cut -c1-160
step() { sed -n "$1p" "$TEST_OUT/steps.txt"; }
is() { [[ "$1" == "$2" ]] && echo 1 || echo 0; }

# used stack: the task control block with the name of the task follows its stack
stacks=$(renode_bytes "$TEST_OUT/renode.log" HEAP | python3 -c '
import re, sys
h = bytes(int(x, 16) for x in re.findall(r"(?:0x)?([0-9a-fA-F]{2})\b", sys.stdin.read()))
for m in re.finditer(rb"(?<![A-Za-z_])(Hooks|MIDI_Hooks|uIP|IDLE)\0", h):
    # walk through the heap blocks: 8 bytes header (next free, size with allocation flag)
    pos, prev = 0, None
    while pos + 8 <= len(h):
        size = int.from_bytes(h[pos+4:pos+8], "little") & 0x7fffffff
        if size < 8: break
        if pos <= m.start() < pos + size: break
        prev = (pos + 8, size - 8); pos += size
    if not prev or prev[1] < 1000: print(m.group(1).decode(), 99999); continue
    n = 0
    while n < prev[1] and h[prev[0]+n] == 0xa5: n += 1
    print(m.group(1).decode(), prev[1] - n)')
echo "Used stack:"; echo "$stacks" | sed 's/^/  | /'

check "started sections are executed afterwards, with their values" $(is "$(step 1)" "1:1 1:2 1:127 11:5 12:6")
check "section with delay is finished before the started section" $(is "$(step 2)" "2:1 2:2 13:7")
check "nothing is executed behind EXIT" $(is "$(step 3)" "3:1 21:1")
check "endless script: stopped after 32 sections" $(is "$(step 4 | wc -w | xargs) $(grep -c 'start each other endlessly' "$t")" "32 1")
check "more than 8 started sections: the 9th is reported and ignored" $(is "$(step 5) $(grep -c 'section 22 ignored, the script already requested 8 sections' "$t")" "22:1 22:2 22:3 22:4 22:5 22:6 22:7 22:8 1")
check "snapshot loaded by a script: the script is executed once" $(is "$(step 6 | grep -o '\b6:[0-9]*' | xargs)" "6:1 6:2")
check "section which starts itself with a delay: continues until another section is started" \
  $([[ "$(step 7)" =~ ^7:1( 7:1){3,4}$ && "$(step 8 | sed 's/^\(7:1 \)*//')" == "1:1 1:2 1:127 11:5 12:6" ]] && echo 1 || echo 0)
check "5 forwards through radio groups, script, SysEx with label" $(is "$(step 9)" "label=Label")
check "5 forwards, 3 sections, LOAD: new patch loaded, its script executed" $(is "$(step 10)" "32:1 33:1 34:1 100:1")
check "terminal: 'help' is answered afterwards" $(grep -q 'this page' "$t" && echo 1 || echo 0)
check "4 tasks found" $(is "$(echo "$stacks" | grep -c .)" 4)
while read -r name used; do
  check "stack of $name: $used bytes used, not more than $max_stack" $([[ ${used:-99999} -le $max_stack ]] && echo 1 || echo 0)
done <<< "$stacks"
exit $fail
