#!/bin/bash
# Checks the terminal commands for the remote control of tests on the virtual
# prototype (Renode, MBHP_CORE_STM32F4): "ai button", "ai enc", "ai lcd" and
# "ai stack". They are used in other tests, also with a physical device:
#  - buttons and encoders have the same effect as real ones: pages, tracks,
#    steps and PLAY, shown by "ai lcd" and "ai info"
#  - they are executed in TASK_Hooks like real ones, not in the task of the
#    terminal: the stack use is the same (SEQ-TODO-1)
#  - press and depress: MENU is held while GP2 is pressed
#  - all button names of the MBSEQ_HW.V4 files in hwcfg/ are known
#  - wrong parameters are rejected
#  - the display shows which drum triggers are set
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
arm-none-eabi-nm "$elf" > "$TEST_OUT/nm.txt"
addr() { awk -v s="$1" '$3 == s { print "0x" $1; exit }' "$TEST_OUT/nm.txt"; } # <symbol>
run() { echo "emulation RunFor \"00:00:$1\""; }
commands=() # the replies are checked in this order
cmd() { # <command>. F7: see etc/renode/README.md
  commands+=("$1")
  { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; run "${2:-00.05}"; } >> "$TEST_OUT/commands.txt"
}

{ echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/midi.bin true"
  run 05.5                               # SD card is checked after 3 seconds
  # each call: name of the task (pcTaskName: offset 52 in the TCB of FreeRTOS 9), pin, value
  : > "$TEST_OUT/calls.txt"
  echo "cpu AddHook $(addr SEQ_UI_Button_Handler) \"b = machine.SystemBus; t = b.ReadDoubleWord($(addr pxCurrentTCB)) + 52; c = [b.ReadByte(t + i) for i in range(12)] + [0]; n = ''.join([chr(x) for x in c[:c.index(0)]]); f = open('$TEST_OUT/calls.txt', 'a'); f.write('%s %x %d' % (n, self.GetRegisterUnsafe(0).RawValue, self.GetRegisterUnsafe(1).RawValue) + chr(10)); f.close()\""
} > "$TEST_OUT/commands.txt"

cmd "ai button edit";       cmd "ai lcd" 00.3
cmd "ai button track2";     cmd "ai lcd" 00.3
cmd "ai enc datawheel 4";   cmd "ai lcd" 00.3
cmd "ai button gp9";        cmd "ai lcd" 00.3
cmd "ai button menu press"; cmd "ai button gp2"; cmd "ai button menu depress"; cmd "ai lcd" 00.3
cmd "ai enc bpm 10";        cmd "ai global"
cmd "ai button PLAY";       cmd "ai info 1" 00.2
cmd "ai button stop";       cmd "ai info 1" 00.2
cmd "ai stack" 00.1
for c in "ai button foo" "ai button gp17" "ai button gp0" "ai button par_layer_d" "ai button edit down" "ai enc gp17 1" \
         "ai enc datawheel" "ai enc datawheel 0" "ai enc datawheel 65" "ai enc datawheel 1x"; do cmd "$c"; done
errors=10
names=$(cat "$APP_DIR"/hwcfg/*/MBSEQ_HW.V4 | tr -d '\r' | awk '$1 ~ /^BUTTON_/ && $1 !~ /^BUTTON_BEH_/ { print tolower(substr($1, 8)) }' | sort -u)
for n in $names; do cmd "ai button $n ?"; done  # known name, but wrong parameter: not executed
cmd "ai button" 00.3
# drum track (16 instruments, gate and accent), INIT is held for 2 seconds and sets step 1, 5, 9 and 13
cmd "ai button menu press"; cmd "ai button gp2"; cmd "ai button menu depress"
cmd "ai enc gp2 -64"; cmd "ai enc gp2 9"; cmd "ai button gp16 press" 02.20; cmd "ai button gp16 depress" 01.20
cmd "ai button edit"; cmd "ai button gp1"; cmd "ai button gp3"; cmd "ai lcd" 00.3
cmd "ai button trg_layer_b"; cmd "ai button gp3"; cmd "ai button gp1"; cmd "ai lcd" 00.3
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
for i in 2 4 6 8 12; do reply $i | sed -n 's/^lcd/  lcd/p'; done
e=0; for (( i=0; i<18; ++i )); do # the answer shows the command (nothing else to do for ai lcd, global, info)
  c=${commands[$i]}; [[ $c != "ai button"* && $c != "ai enc"* ]] || reply $(( i + 1 )) | grep -qxF "done=1 $c" || e=$(( e + 1 ))
done
check "executed buttons and encoders are answered with done=1 and the command ($(reply 9 | head -1))" $(( e == 0 ))
check "edit: edit page of G1T1" $(has 2 'lcd1=\|G1T1 .*Step  1 ')
check "track2: G1T2" $(has 4 'lcd1=\|G1T2 ')
check "datawheel 4: step 5" $(has 6 'Step  5 ')
check "gp9: step 9" $(has 8 'Step  9 ')
check "gp2 while menu is held: another page" $([[ $(has 12 '^lcd1=') == 1 && $(has 12 'G1T2 .*Step') == 0 ]] && echo 1 || echo 0)
check "bpm 10: 140 -> 141 BPM ($(reply 14 | tr '\n' ' '))" $(has 14 'preset_bpm=141')
check "play: the sequencer runs" $(has 16 'running=1')
check "stop: the sequencer is stopped" $(has 18 'running=0')
reply 19 | sed 's/^/  /'
check "stack: 6 tasks with valid values, heap" $(reply 19 | awk -F'[ =]' '/^task=/ && $6 > 50 && $6 <= $4 && $6 + $8 == $4 { ++n } /^heap .*min_free=[1-9]/ { ++h } END { print (n == 6 && h == 1) }')
calls=$(sort "$TEST_OUT/calls.txt" | awk '{ ++n[$1] } END { for( t in n ) printf "%s:%d ", t, n[t] }')
check "buttons are executed in TASK_Hooks, pressed and depressed ($calls)" \
  $(awk '$1 != "Hooks" { ++e } { ++v[$3] } END { print (!e && v[0] == 16 && v[1] == 16) }' "$TEST_OUT/calls.txt")
e=0; for (( i=20; i<20+errors; ++i )); do [[ $(has $i '^#end error') == 1 ]] && e=$(( e + 1 )); done
check "wrong parameters are rejected: $e of $errors" $(( e == errors ))
unknown=""; i=$(( 20 + errors ))
for b in $names; do [[ $(has $i 'expected press or depress') == 1 ]] || unknown="$unknown$b "; i=$(( i + 1 )); done
check "$(echo $names | wc -w | xargs) button names of hwcfg/*/MBSEQ_HW.V4 are known${unknown:+, except: $unknown}" $([[ -n "$names" && -z "$unknown" ]] && echo 1 || echo 0)
check "ai button lists the names" $([[ $(has $i 'gp1\.\.16') == 1 && $(has $i 'pattern_rmx') == 1 ]] && echo 1 || echo 0)
drums() { reply $1 | sed -n 's/^lcd2=|//p' | awk '{ s = ""; for( k=0; k<16; ++k ) s = s substr($0, 5*k + 3, 1); print s }'; } # <n>: symbols of the steps
g=$(drums $(( i + 11 ))); a=$(drums $(( i + 15 )))
check "drum triggers: step 1 off, step 3 on ($g)" $([[ "$g" == "..*.*...*...*..." ]] && echo 1 || echo 0)
check "drum triggers: accent for step 1 and 3 ($a)" $([[ "$a" == "o.#.*...*...*..." ]] && echo 1 || echo 0)
exit $fail
