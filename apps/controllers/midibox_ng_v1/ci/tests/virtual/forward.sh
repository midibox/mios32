#!/bin/bash
# Nested forwards on the virtual prototype (Renode, MBHP_CORE_STM32F4), see
# NG-TODO-5. The configuration is ci/config/forward/DEFAULT.NGC:
#  - a received CC is forwarded 5 times, each time through a radio group:
#    all elements send in the right order, the 6th forward is ignored
#  - several elements with the same hw_id: the forwards of the first one come
#    before the second one; the forwarded value (fwd_id=SENDER:34:5) is used
#  - "if_less_stop_on_match": the following elements with the same hw_id are skipped
#  - stack: the task which receives MIDI events may use up to 1000 bytes. The
#    stack is filled with 0xa5, the unused part is counted afterwards. If each
#    forward calls the functions recursively, it needs much more than this; the
#    LPC17 only has 2048 bytes per task.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }
max_stack=1000

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$CI_DIR/config/forward/DEFAULT.NGC" || exit 1
heap=$("${MIOS32_GCC_PREFIX:-arm-none-eabi}-nm" -S "$elf" | awk '$4 == "ucHeap" { print "0x" $1, "0x" $2 }')

run() { echo "emulation RunFor \"00:00:0$1\""; }
cc() { for b in 0xb0 $1 $2; do echo "sysbus.usart2 WriteChar $b"; done; run 0.2; }

# TIM4: see boot.sh
{ renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 4.0
  cc 0x01 0x64
  cc 0x02 0x50
  cc 0x03 0x20
  cc 0x03 0x60
  echo 'echo "HEAP"'
  echo "sysbus ReadBytes ${heap% *} $(( ${heap#* } ))"
  renode_terminal_cmd "help"
  run 1.0
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
has() { [[ "$1" == *"$2"* ]] && echo 1 || echo 0; }

# MIDI OUT without SysEx, all channel events of the test have a status byte 0xb1..0xb3
bytes=$(od -An -v -tx1 "$midi" 2>/dev/null | tr -s ' \n' ' ' | perl -pe 's/^ //; s/\bf0 (?:(?!f7)[0-9a-f]{2} )*f7\b ?//g; s/ $//')
echo "MIDI OUT1: ${bytes:-nothing}"
renode_terminal_out "$midi" > "$TEST_OUT/terminal.txt"

# used stack of TASK_MIDI_Hooks: the task control block with the name follows the stack
used=$(renode_bytes "$TEST_OUT/renode.log" HEAP | python3 -c '
import re, sys
h = bytes(int(x, 16) for x in re.findall(r"(?:0x)?([0-9a-fA-F]{2})\b", sys.stdin.read()))
name = h.find(b"MIDI_Hooks\0")
runs = [m for m in re.finditer(b"\xa5{64,}", h[:name])]
if name < 0 or not runs: sys.exit("stack not found")
# the block of the heap starts with the free part; the size is in the 4 bytes before the block
start = runs[-1].start()
size = (int.from_bytes(h[start-4:start], "little") & 0x7fffffff) - 8
print(size - (runs[-1].end() - start))')
echo "Stack of the MIDI task: ${used:-?} bytes used"

# CC numbers in hex, MIDI OUT sends with running status
check "5 forwards through radio groups: order of the MIDI events, 6th forward ignored" $(has "$bytes" "b1 0b 64 0b 64 15 64 0c 64 0c 64 16 64 0d 64 0d 64 17 64 0e 64 0e 64 18 64 0f 64 0f 64 19 64 b2")
check "elements with the same hw_id: forwards of the first element before the second one" $(has "$bytes" "b2 1f 50 21 50 22 05 20 50 b3")
check "stop_on_match: following element skipped if the condition matches" $(has "$bytes" "b3 29 20 2b 20 2a 60")
check "terminal: 'help' is answered afterwards" $(grep -q 'this page' "$TEST_OUT/terminal.txt" && echo 1 || echo 0)
check "stack of the MIDI task: not more than $max_stack bytes" $([[ -n "$used" && $used -gt 0 && $used -le $max_stack ]] && echo 1 || echo 0)

exit $fail
