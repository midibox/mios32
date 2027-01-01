#!/bin/bash
# Checks the terminal commands for the remote control of tests on the virtual
# prototype (Renode, MBHP_CORE_STM32F4): "ai button", "ai enc", "ai lcd" and
# "ai stack" (configuration: ci/config/ai_remote/DEFAULT.NGC). They are used in
# other tests, also with a physical device:
#  - buttons, encoders and matrix buttons have the same effect as real ones: MIDI
#    events and values on the display; no timeout, although the terminal
#    holds the lock for MIDI OUT while it executes a command
#  - they are executed in the same task as real ones: TASK_Hooks, the
#    menu buttons in the background task
#  - press and depress of a button
#  - "ai lcd" shows the same as the display: main page, menu, main page again
#  - wrong parameters are rejected
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$CI_DIR/config/ai_remote/DEFAULT.NGC" || exit 1
arm-none-eabi-nm "$elf" > "$TEST_OUT/nm.txt"
addr() { awk -v s="$1" '$3 == s { print "0x" $1; exit }' "$TEST_OUT/nm.txt"; } # <symbol>
run() { echo "emulation RunFor \"00:00:$1\""; }
time=0; count=0
# <name> <command> [<time>]: the reply is checked with "has <name>", the display with "same <name>"
cmd() {
  eval "n_$1=$(( ++count ))"
  { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$2"; run "${3:-00.1}"
    echo "echo \"time_$1\""; echo "machine ElapsedVirtualTime"; } >> "$TEST_OUT/commands.txt"
}
task_hook() { # <function>: name of the task (pcTaskName: offset 52 in the TCB of FreeRTOS 9), function, pin, value
  echo "cpu AddHook $(addr $1) \"b = machine.SystemBus; t = b.ReadDoubleWord($(addr pxCurrentTCB)) + 52; c = [b.ReadByte(t + i) for i in range(12)] + [0]; n = ''.join([chr(x) for x in c[:c.index(0)]]); f = open('$TEST_OUT/calls.txt', 'a'); f.write('%s $1 %d %d %d' % (n, self.GetRegisterUnsafe(0).RawValue, self.GetRegisterUnsafe(1).RawValue, self.GetRegisterUnsafe(2).RawValue) + chr(10)); f.close()\""
}

: > "$TEST_OUT/calls.txt"; : > "$TEST_OUT/midi.txt"
{ renode_lcd_trace "$elf" "$TEST_OUT/lcd.txt" || exit 1
  renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/midi.bin true"
  run 00.5
  echo "sysbus WriteDoubleWord 0x40000800 0"  # TIM4: see boot.sh
  run 01.0
} > "$TEST_OUT/commands.txt"
cmd early "ai button button1"                 # before the SD card is checked
{ run 04.0                                    # the configuration is loaded
  renode_trace "$elf" MIOS32_MIDI_SendPackage "$TEST_OUT/midi.txt" || exit 1
  for f in MBNG_DIN_NotifyToggle MBNG_MATRIX_NotifyToggle SCS_DIN_NotifyToggle; do task_hook $f; done
} >> "$TEST_OUT/commands.txt"

cmd main "ai lcd"
cmd b1 "ai button button1"
cmd b1p "ai button button1 press"; cmd lcd1 "ai lcd"; cmd b1d "ai button button1 depress"
cmd b64 "ai button BUTTON64"; cmd b64b "ai button button64"; cmd b64c "ai button button64"
cmd m2 "ai button matrix2_43"
cmd e1 "ai enc enc1 5"; cmd e1b "ai enc enc1 -2"; cmd lcd2 "ai lcd"
cmd x1 "ai button exit"; cmd menu "ai lcd"        # opens the menu: page selection
cmd sh "ai button shift press"; cmd shl "ai lcd"; cmd shd "ai button shift depress"
cmd em "ai enc menu 1"; cmd menu2 "ai lcd"
cmd s1 "ai button soft1"; cmd page "ai lcd"
cmd x2 "ai button exit"; cmd x3 "ai button exit"; cmd back "ai lcd"
cmd stack "ai stack"; cmd help "ai help"; cmd list "ai button"; cmd elist "ai enc"
errors=("ai button foo" "ai button soft0" "ai button soft9" "ai button button0" "ai button button4096" "ai button matrix17_1" \
  "ai button matrix1_257" "ai button button1 down" "ai enc enc1" "ai enc enc1 0" "ai enc enc1 65" "ai enc enc1 1x" \
  "ai enc enc0 1" "ai enc enc999 1" "ai foo")
for (( i=0; i<${#errors[@]}; ++i )); do cmd err$i "${errors[$i]}"; done
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1
renode_terminal_out "$TEST_OUT/midi.bin" > "$TEST_OUT/terminal.txt"

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
# reply <name>: the lines of the reply, up to "#end"
reply() { local n="n_$1"; awk -v n="${!n}" 'BEGIN { r = 1 } r == n; /^#end/ { ++r }' "$TEST_OUT/terminal.txt"; }
has() { [[ "$(reply "$1")" =~ $2 ]] && echo 1 || echo 0; } # <name> <regular expression>
text() { reply "$1" | sed -n 's/^lcd[0-9]*=|\(.*\)|$/\1/p'; }
display() { # <name>: content of the real display after the command; special characters: '*'
  local ms=$(renode_value "$TEST_OUT/renode.log" "time_$1" | sed -E 's/.*:([0-9]+)\.([0-9]{3}).*/\1\2/; s/^0*//')
  renode_lcd_text "$TEST_OUT/lcd.txt" "$ms" 80 2
}
n=$(grep -c '^#end' "$TEST_OUT/terminal.txt")
check "each command is answered: $n of $count replies" $(( n == count ))
check "rejected before the SD card is checked" $(has early '#end error busy')
n=$(grep -c '^done=1 ai ' "$TEST_OUT/terminal.txt"); e=$(grep -c '^done=0' "$TEST_OUT/terminal.txt")
check "all buttons and encoders are executed without timeout: $n (expected: 16)" $(( n == 16 && e == 0 ))

# MIDI events at OUT1, without the SysEx messages of the terminal
events=$(awk '$2 ~ /20$/ && $3 ~ /^[0-9a-f][0-9a-f][0-9a-f][0-9a-f][9b]/ { print substr($3, 5, 2) substr($3, 3, 2) substr($3, 1, 2) }' "$TEST_OUT/midi.txt")
ev() { echo "$events" | grep -i "^$1" | tr '\n' ' '; }  # <status>
check "button 1: note on and off, 2 times: $(ev 90)" $([[ "$(ev 90)" == "90247f 902400 90247f 902400 " ]] && echo 1 || echo 0)
check "button 64 (toggle): on, off, on: $(ev b1)" $([[ "$(ev b1)" == "b1147f b11400 b1147f " ]] && echo 1 || echo 0)
check "pin 43 of matrix 2: note on and off: $(ev 93)" $([[ "$(ev 93)" == "935a7f 935a00 " ]] && echo 1 || echo 0)
check "encoder 1: 5 up, 2 down: $(ev b0)" $([[ "$(ev b0)" == "b01001 b01002 b01003 b01004 b01005 b01004 b01003 " ]] && echo 1 || echo 0)
t=$(sort "$TEST_OUT/calls.txt" | awk '{ ++n[$1 " " $2] } END { for( t in n ) printf "%s: %d, ", t, n[t] }')
check "executed in the same task as real buttons ($t)" \
  $(awk '($2 ~ /^SCS/) != ($1 == "IDLE") || ($2 !~ /^SCS/ && $1 != "Hooks") { ++e } END { print (!e && NR == 22) }' "$TEST_OUT/calls.txt")

for s in main lcd1 lcd2 menu menu2 shl page back; do
  a=$(text $s); b=$(display $s)
  echo "$s:"; echo "$a" | sed 's/^/  | /'
  # special characters: '~', '<' and '>', on the display '*'
  check "$s: same content as the display" $([[ -n "$a" && "$(echo "$a" | tr '<>~' '***')" == "$(echo "$b" | tr '<>~' '***')" ]] && echo 1 || echo 0)
done
check "main page: text and values of the patch" $([[ $(has main 'AI TEST') == 1 && $(has lcd1 'Btn127') == 1 && $(has lcd2 'Enc  3 .*Btn  0 .*Tgl127') == 1 ]] && echo 1 || echo 0)
check "exit: the menu is open" $(has menu 'Config: DEFAULT')
check "soft1, shift and menu encoder change the menu" \
  $([[ "$(text menu)" != "$(text shl)" && "$(text menu)" != "$(text menu2)" && "$(text menu2)" != "$(text page)" ]] && echo 1 || echo 0)
check "exit: main page again" $([[ "$(text back | tail -1)" == "$(text lcd2 | tail -1)" ]] && echo 1 || echo 0)
reply stack | sed 's/^/  /'
check "stack: 4 tasks with valid values, heap" $(reply stack | awk -F'[ =]' '/^task=/ && $6 > 50 && $6 + $8 == $4 { ++n } /^heap .*min_free=[1-9]/ { ++h } END { print (n == 4 && h == 1) }')
check "ai button and ai enc list the names" $([[ $(has list 'exit soft1\.\.8 shift') == 1 && $(has list 'matrix16_1\.\.256') == 1 && $(has elist 'menu enc1') == 1 ]] && echo 1 || echo 0)
e=0; for (( i=0; i<${#errors[@]}; ++i )); do [[ $(has err$i '^#end error') == 1 ]] && e=$(( e + 1 )); done
check "wrong parameters are rejected: $e of ${#errors[@]}" $(( e == ${#errors[@]} ))
n=$(awk '{ if( length($0) > m ) m = length($0) } END { print m + 0 }' "$TEST_OUT/terminal.txt")
check "no output line is longer than 99 characters: $n" $(( n <= 99 ))
exit $fail
