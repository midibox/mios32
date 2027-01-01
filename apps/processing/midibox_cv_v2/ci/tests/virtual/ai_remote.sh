#!/bin/bash
# Checks the terminal commands for the remote control of tests on the virtual
# prototype (Renode, MBHP_CORE_STM32F4): "ai button", "ai enc", "ai lcd" and
# "ai stack". They are used in other tests, also with a physical device:
#  - functions (cv, encbank, lfo, env, scope, key), pins of the button matrix, menu buttons, menu
#    encoder and the encoders of the LRE modules have the same effect as real ones, no timeout
#  - they are executed in the same task as real ones: TASK_Hooks, menu in TASK_Period_1mS_LP
#  - press and depress of a button
#  - "ai lcd" shows the same as the display: main page, messages, menu
#  - wrong parameters are rejected
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"
source "$CI_DIR/bin/cv_lib.sh"

cv_build || exit $?
cv_sdcard 4 "$APP_DIR/hwcfg/standard/MBCV_HW.CV2" || exit 1
count=0
# <name> <command> [<time>]: the reply is checked with "has <name>", the display with "lcd_text <name>"
cmd() {
  eval "n_$1=$(( ++count ))"
  { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$2"; run "${3:-00.06}"; } >> "$TEST_OUT/commands.txt"
}
show() { cmd "$1" "ai lcd"; lcd "$1" >> "$TEST_OUT/commands.txt"; }
task_hook() { # <function>: name of the task (pcTaskName: offset 52 in the TCB of FreeRTOS 9), function
  echo "cpu AddHook $(addr $1) \"b = machine.SystemBus; t = b.ReadDoubleWord($(addr pxCurrentTCB)) + 52; c = [b.ReadByte(t + i) for i in range(12)] + [0]; n = ''.join([chr(x) for x in c[:c.index(0)]]); f = open('$TEST_OUT/calls.txt', 'a'); f.write(n + ' $1 %d %d' % (self.GetRegisterUnsafe(0).RawValue, self.GetRegisterUnsafe(1).RawValue) + chr(10)); f.close()\""
}

: > "$TEST_OUT/calls.txt"
{ cv_start; run 01.0; } > "$TEST_OUT/commands.txt"
cmd early "ai button cv2"                     # before MBCV_HW.CV2 is read
{ run 05.8
  for f in APP_DIN_NotifyToggle APP_ENC_NotifyChange SCS_DIN_NotifyToggle; do task_hook $f; done
} >> "$TEST_OUT/commands.txt"

show main
cmd cv3 "ai button cv3"; show cv3; cmd m "ai button matrix126"  # BUTTON_SCS_EXIT in MBCV_HW.CV2, no effect in the main page
cmd cv1 "ai button CV1"; cmd eb "ai button encbank2"; cmd cb "ai button cvencbank1"
gate G0 >> "$TEST_OUT/commands.txt"; cmd kp "ai button key5 press"; gate G1 >> "$TEST_OUT/commands.txt"
cmd kd "ai button key5 depress"; gate G2 >> "$TEST_OUT/commands.txt"
cmd enc "ai enc lre2 5"; show enc; cmd enc2 "ai enc lre2 -3"; { run 01.5; } >> "$TEST_OUT/commands.txt"
cmd play "ai button soft1"; show play; cmd stop "ai button soft1"
cmd next "ai button soft3" 00.3; show next; cmd prev "ai enc menu -1" 00.3; show prev
cmd sh "ai button shift press"; show shift; cmd shd "ai button shift depress"
cmd s4 "ai button soft4"; show menu
cmd em "ai enc menu 1"; show menu2
cmd s1 "ai button soft1"; show page
cmd x1 "ai button exit"; cmd x2 "ai button exit"; show back
cmd lfo "ai button lfo2"; show lfo; cmd env "ai button env1"; show env; cmd sc "ai button scope2"; cmd din "ai button din0"
cmd x3 "ai button exit"; cmd x4 "ai button exit"; show back2
cmd card "sdcard" 00.5; count=$(( count - 1 ))      # this reply doesn't end with "#end"
cmd stack "ai stack"; cmd help "ai help"; cmd list "ai button"; cmd elist "ai enc"
errors=("ai button foo" "ai button soft0" "ai button soft5" "ai button cv9" "ai button key" "ai button key18" "ai button din128" \
  "ai button matrix-1" "ai button matrix128" "ai button cv1 down" "ai enc menu" "ai enc menu 0" "ai enc menu 65" "ai enc menu 1x" "ai enc lre33 1" "ai foo")
for (( i=0; i<${#errors[@]}; ++i )); do cmd err$i "${errors[$i]}" 00.03; done
cv_run || exit 1
renode_terminal_out "$out1" > "$TEST_OUT/terminal.txt"

# reply <name>: the lines of the reply, up to "#end"
reply() { local n="n_$1"; awk -v n="${!n}" 'BEGIN { r = 1 } r == n; /^#end/ { ++r }' "$TEST_OUT/terminal.txt"; }
has() { [[ "$(reply "$1")" =~ $2 ]] && echo 1 || echo 0; } # <name> <regular expression>
text() { reply "$1" | sed -n 's/^lcd[0-9]*=|\(.*\)|$/\1/p'; }
n=$(grep -c '^#end' "$TEST_OUT/terminal.txt")
check "each command is answered: $n of $count replies" $(( n == count ))
check "rejected before MBCV_HW.CV2 is read" $(has early '#end error busy')
n=$(grep -c '^done=1 ai ' "$TEST_OUT/terminal.txt"); e=$(grep -c '^done=0' "$TEST_OUT/terminal.txt")
check "all buttons and encoders are executed without timeout: $n (expected: 26)" $(( n == 26 && e == 0 ))
for s in main cv3 enc play next prev shift menu menu2 page back lfo env back2; do
  echo "$s:"; text $s | sed 's/^/  | /'
  # the display uses special characters instead of '~', '<' and '>'
  check "$s: same content as the display" $([[ -n "$(text $s)" && "$(text $s | tr -d ' <>~')" == "$(lcd_text $s | tr -d ' <>~')" ]] && echo 1 || echo 0)
done
check "cv3: CV3 is selected" $(has cv3 '\[CV3\]')
check "key5: gate of CV1 on as long as the key is pressed" $(( $(pin G0) == 0 && $(pin G1) == 1 && $(pin G2) == 0 ))
check "lre2: the changed parameter is displayed" $([[ "$(text enc)" != "$(text main)" && "$(text enc)" == *CV* ]] && echo 1 || echo 0)
# the clock runs after the start: the button displays STOP
check "soft1 in the main page: clock stopped and started" $(( $(has main 'STOP') && $(has play 'PLAY') && $(has next 'STOP') ))
check "soft3 and menu encoder: next and previous patch" $(( $(has next 'A002') && $(has prev 'A001') ))
check "shift, soft4, encoder and soft1 change the page, lfo2 and env1 select their page" \
  $(( $(for s in main shift menu menu2 page lfo env; do text $s | tr '\n' '|'; echo; done | sort -u | wc -l) == 7 ))
check "exit: main page again" $(( $(has back 'A001') && $(has back2 'A001') ))
t=$(awk '{ print $1, $2 }' "$TEST_OUT/calls.txt" | sort | uniq -c | awk '{ printf "%s %s: %d, ", $2, $3, $1 }')
check "executed in the same task as real buttons (${t%, })" \
  $(awk 'BEGIN { t["APP_DIN_NotifyToggle"] = t["APP_ENC_NotifyChange"] = "Hooks" } $2 in t { if( t[$2] != $1 ) ++e; s[$2] = 1 }
    $2 == "SCS_DIN_NotifyToggle" && $1 == "1mS_LP" { ++m } END { for( f in s ) ++n; print (!e && n == 2 && m >= 10) }' "$TEST_OUT/calls.txt")
reply stack | sed 's/^/  /'
check "stack: 7 tasks with valid values and at least 128 bytes free, heap" $(reply stack | awk -F'[ =]' '/^task=/ && $6 > 50 && $8 >= 128 && $6 + $8 == $4 { ++n } /^heap .*min_free=[1-9]/ { ++h } END { print (n == 7 && h == 1) }')
check "ai button and ai enc list the names" $(( $(has list 'exit soft1\.\.4 shift cv1\.\.8') && $(has list 'matrix0\.\.127') && $(has elist 'menu lre1\.\.32') ))
e=0; for (( i=0; i<${#errors[@]}; ++i )); do [[ $(has err$i '^#end error') == 1 ]] && e=$(( e + 1 )); done
check "wrong parameters are rejected: $e of ${#errors[@]}" $(( e == ${#errors[@]} ))
n=$(awk '/^(ai|  ai|    |lcd|task|heap|done|#end|exit|matrix)/ { if( length($0) > m ) m = length($0) } END { print m + 0 }' "$TEST_OUT/terminal.txt")
check "no output line is longer than 99 characters: $n" $(( n <= 99 ))
exit $fail
