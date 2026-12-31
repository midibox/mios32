#!/bin/bash
# Checks the terminal commands for the remote control of tests on the virtual
# prototype (Renode, MBHP_CORE_STM32F4): "ai button", "ai enc" and "ai stack"
# (V4 Lite has no display: "ai lcd" is rejected). The commands are shared with
# ../midibox_seq_v4, the buttons are different:
#  - GP1, GP9 and GP16 set steps of G1T1, shown by "ai get"
#  - PLAY and STOP, the BPM encoder
#  - all button names of the MBSEQ_HW.V4L files in hwcfg/ are known
#  - wrong parameters are rejected
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
run() { echo "emulation RunFor \"00:00:$1\""; }
commands=() # the replies are checked in this order
cmd() { # <command>. F7: see etc/renode/README.md
  commands+=("$1")
  { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; run "${2:-00.05}"; } >> "$TEST_OUT/commands.txt"
}
{ echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/midi.bin true"
  run 11                                 # the empty SD card is formatted first, see boot.sh
} > "$TEST_OUT/commands.txt"

cmd "ai button gp1"; cmd "ai button gp9"; cmd "ai button gp16"; cmd "ai get 1 trg A" 00.2
cmd "ai enc bpm 10"; cmd "ai global"
cmd "ai button play"; cmd "ai info 1" 00.2
cmd "ai button stop"; cmd "ai info 1" 00.2
cmd "ai stack" 00.1
for c in "ai button foo" "ai button gp17" "ai button edit" "ai enc datawheel 1" "ai enc bpm" "ai lcd"; do cmd "$c"; done
errors=6
names=$(cat "$APP_DIR"/hwcfg/*/MBSEQ_HW.V4L | tr -d '\r' | awk '$1 ~ /^BUTTON_/ && $1 !~ /^BUTTON_BEH_/ { print tolower(substr($1, 8)) }' | sort -u)
for n in $names; do cmd "ai button $n ?"; done  # known name, but wrong parameter: not executed
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
renode_terminal_out "$TEST_OUT/midi.bin" > "$TEST_OUT/terminal.txt"
# reply <n>: the lines of the n-th reply (from 1), up to "#end"
reply() { awk -v n="$1" 'BEGIN { r = 1 } r == n; /^#end/ { ++r }' "$TEST_OUT/terminal.txt"; }
has() { [[ "$(reply "$1")" =~ $2 ]] && echo 1 || echo 0; } # <n> <regular expression>
n=$(grep -c '^#end' "$TEST_OUT/terminal.txt")
check "each command is answered: $n of ${#commands[@]} replies" $(( n == ${#commands[@]} ))
check "the answers show the command ($(reply 1 | head -1), $(reply 5 | head -1))" \
  $([[ $(has 1 '^done=1 ai button gp1') == 1 && $(has 5 '^done=1 ai enc bpm 10') == 1 ]] && echo 1 || echo 0)
reply 4 | sed 's/^/  /'
check "gp1, gp9, gp16: steps 1, 9 and 16 are set" $(has 4 ' 1-16: 1 0 0 0 0 0 0 0 1 0 0 0 0 0 0 1')
check "bpm 10: 140 -> 141 BPM ($(reply 6 | tr '\n' ' '))" $(has 6 'preset_bpm=141')
check "play: the sequencer runs" $(has 8 'running=1')
check "stop: the sequencer is stopped" $(has 10 'running=0')
reply 11 | sed 's/^/  /'
check "stack: 6 tasks with valid values, heap" $(reply 11 | awk -F'[ =]' '/^task=/ && $6 > 50 && $6 <= $4 && $6 + $8 == $4 { ++n } /^heap .*min_free=[1-9]/ { ++h } END { print (n == 6 && h == 1) }')
e=0; for (( i=12; i<12+errors; ++i )); do [[ $(has $i '^#end error') == 1 ]] && e=$(( e + 1 )); done
check "wrong parameters are rejected: $e of $errors" $(( e == errors ))
unknown=""; i=$(( 12 + errors ))
for b in $names; do [[ $(has $i 'expected press or depress') == 1 ]] || unknown="$unknown$b "; i=$(( i + 1 )); done
check "$(echo $names | wc -w | xargs) button names of hwcfg/*/MBSEQ_HW.V4L are known${unknown:+, except: $unknown}" $([[ -n "$names" && -z "$unknown" ]] && echo 1 || echo 0)
exit $fail
