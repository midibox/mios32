#!/bin/bash
# Checks the terminal commands for the remote control of tests on the virtual
# prototype (Renode, MBHP_CORE_STM32F4): "ai button", "ai enc", "ai lcd" and
# "ai stack". They are used in other tests, also with a physical device:
#  - DIN pins, matrix buttons, menu buttons and the menu encoder have the same effect as
#    real ones: MIDI events, recorder, menu; no timeout, although the terminal holds the
#    locks for SD card and MIDI OUT while it executes a command
#  - they are executed in the same task as real ones: DIN in TASK_Hooks, matrix in
#    TASK_Period_1mS, menu in TASK_Period_1mS_LP
#  - press and depress of a button
#  - "ai lcd" shows the same as the display: main page, messages, menu
#  - wrong parameters are rejected
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
arm-none-eabi-nm -S "$elf" > "$TEST_OUT/nm.txt"
addr() { awk -v s="$1" '$NF == s { print "0x" $1; exit }' "$TEST_OUT/nm.txt"; } # <symbol>
size=$(awk '$4 == "midio_patch_matrix" { print $2 }' "$TEST_OUT/nm.txt")
matrix2=$(( $(addr midio_patch_matrix) + 16#$size / 16 ))  # midio_patch_matrix[1]
run() { echo "emulation RunFor \"00:00:$1\""; }
count=0
# <name> <command> [<time>]: the reply is checked with "has <name>", the display with "display <name>"
cmd() {
  eval "n_$1=$(( ++count ))"
  { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$2"; run "${3:-00.1}"
    echo "echo \"time_$1\""; echo "machine ElapsedVirtualTime"; } >> "$TEST_OUT/commands.txt"
}
task_hook() { # <function>: name of the task (pcTaskName: offset 52 in the TCB of FreeRTOS 9), function
  echo "cpu AddHook $(addr $1) \"b = machine.SystemBus; t = b.ReadDoubleWord($(addr pxCurrentTCB)) + 52; c = [b.ReadByte(t + i) for i in range(12)] + [0]; n = ''.join([chr(x) for x in c[:c.index(0)]]); f = open('$TEST_OUT/calls.txt', 'a'); f.write(n + ' $1' + chr(10)); f.close()\""
}

: > "$TEST_OUT/calls.txt"; : > "$TEST_OUT/midi.txt"
{ renode_lcd_trace "$elf" "$TEST_OUT/lcd.txt" || exit 1
  renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/midi.bin true"
  run 01.5
} > "$TEST_OUT/commands.txt"
cmd early "ai button din0"                    # before the SD card is checked
{ run 04.0                                    # the default files are created
  # matrix 2: USB1 and OUT1, channel 4, first note 0x30 (no shift registers are needed)
  i=0; for b in 0x11 0x10 0 4 0x30; do echo "sysbus WriteByte $(( matrix2 + i++ )) $b"; done
  renode_trace "$elf" MIOS32_MIDI_SendPackage "$TEST_OUT/midi.txt" || exit 1
  for f in MIDIO_DIN_NotifyToggle MIDIO_MATRIX_NotifyToggle SCS_DIN_NotifyToggle SCS_ENC_MENU_NotifyChange; do task_hook $f; done
} >> "$TEST_OUT/commands.txt"

cmd main "ai lcd"
cmd d0 "ai button din0"
cmd d9p "ai button DIN9 press"; cmd d9d "ai button din9 depress"
cmd m2 "ai button matrix2_43"
cmd e1 "ai enc menu 5"; cmd bpm "ai lcd"            # main page: tempo, a message is displayed
cmd x1 "ai button exit press"; cmd recpage "ai lcd" # recorder page as long as EXIT is pressed
cmd rec "ai button soft1" 00.5; cmd x2 "ai button exit depress"
for (( i=0; i<8; ++i )); do cmd r$i "ai button din$(( 16 + i ))"; done
cmd x3 "ai button exit press"; cmd recstop "ai button soft1" 00.5; cmd x4 "ai button exit depress"
cmd card "sdcard" 00.5; count=$(( count - 1 ))      # this reply doesn't end with "#end"
cmd x7 "ai button exit press"; cmd ff "ai button soft3"; cmd ff2 "ai button soft3"; cmd x8 "ai button exit depress"; cmd fwd "ai lcd"
cmd x9 "ai button exit press"; cmd rw "ai button soft2"; cmd x10 "ai button exit depress"; cmd before "ai lcd"
cmd sh "ai button shift press"; cmd shl "ai lcd"; cmd shd "ai button shift depress"
cmd s4 "ai button soft4"; cmd menu "ai lcd"         # opens the menu: page selection
cmd em "ai enc menu 1"; cmd menu2 "ai lcd"
cmd s1 "ai button soft1"; cmd page "ai lcd"
cmd x5 "ai button exit"; cmd x6 "ai button exit"; { run 02.0; } >> "$TEST_OUT/commands.txt"; cmd back "ai lcd"
cmd stack "ai stack"; cmd help "ai help"; cmd list "ai button"; cmd elist "ai enc"
errors=("ai button foo" "ai button soft0" "ai button soft5" "ai button din" "ai button din128" "ai button din-1" \
  "ai button matrix17_1" "ai button matrix1_0" "ai button matrix1_65" "ai button din0 down" "ai enc menu" "ai enc menu 0" \
  "ai enc menu 65" "ai enc menu 1x" "ai enc enc1 1" "ai foo")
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
  renode_lcd_text "$TEST_OUT/lcd.txt" "$ms" 20 2
}
n=$(grep -c '^#end' "$TEST_OUT/terminal.txt")
check "each command is answered: $n of $count replies" $(( n == count ))
check "rejected before the SD card is checked" $(has early '#end error busy')
n=$(grep -c '^done=1 ai ' "$TEST_OUT/terminal.txt"); e=$(grep -c '^done=0' "$TEST_OUT/terminal.txt")
check "all buttons and encoders are executed without timeout: $n (expected: 33)" $(( n == 33 && e == 0 ))

# MIDI events at OUT1, without the SysEx messages of the terminal
events=$(awk '$2 ~ /20$/ && $3 ~ /^[0-9a-f][0-9a-f][0-9a-f][0-9a-f][9b]/ { print substr($3, 5, 2) substr($3, 3, 2) substr($3, 1, 2) }' "$TEST_OUT/midi.txt")
ev() { echo "$events" | grep -i "^$1" | tr '\n' ' '; }  # <status>
check "din0, din9: note on and off: $(ev 90 | cut -c1-28)" $([[ "$(ev 90)" == "90307f 903000 90397f 903900 "* ]] && echo 1 || echo 0)
# (fast forward sends further note offs: events of the song which are already scheduled)
e=""; for (( i=0; i<8; ++i )); do e+=$(printf "90%02x7f 90%02x00 " $(( 64 + i )) $(( 64 + i ))); done
check "din16..23 while recording: on and off of each: $(ev 90 | cut -c29-140)" $([[ "$(ev 90 | cut -c29-140)" == "$e" ]] && echo 1 || echo 0)
check "pin 43 of matrix 2: note on and off: $(ev 93)" $([[ "$(ev 93)" == "935a7f 935a00 " ]] && echo 1 || echo 0)
check "the recorded file REC1.MID is on the SD card" $(grep -q ' REC1\.MID$' "$TEST_OUT/terminal.txt" && echo 1 || echo 0)
t=$(sort "$TEST_OUT/calls.txt" | uniq -c | awk '{ printf "%s %s: %d, ", $2, $3, $1 }')
check "executed in the same task as real buttons ($t)" \
  $(awk 'BEGIN { t["MIDIO_DIN_NotifyToggle"] = t["SCS_ENC_MENU_NotifyChange"] = "Hooks"; t["MIDIO_MATRIX_NotifyToggle"] = "1mS"; t["SCS_DIN_NotifyToggle"] = "1mS_LP" }
    t[$2] != $1 { ++e } { s[$2] = 1 } END { for( f in s ) ++n; print (!e && n == 4) }' "$TEST_OUT/calls.txt")

for s in main bpm recpage shl menu menu2 page back; do
  a=$(text $s); b=$(display $s)
  echo "$s:"; echo "$a" | sed 's/^/  | /'
  # special characters: '~', '<' and '>', on the display '*'
  check "$s: same content as the display" $([[ -n "$a" && "$(echo "$a" | tr '<>~' '***')" == "$(echo "$b" | tr '<>~' '***')" ]] && echo 1 || echo 0)
done
pos() { text $1 | sed -n '1s/.* \([0-9]*\)\. *\([0-9]*\) *$/\1.\2/p'; } # <name>: song position
check "fast forward (2 times) and rewind in the recorder page: $(pos fwd), $(pos before)" \
  $(awk -v a=$(pos fwd) -v b=$(pos before) 'BEGIN { split(a, x, "."); split(b, y, "."); print (x[1] >= 2 && y[1] >= 1 && y[1] < x[1]) }')
check "menu encoder in the main page: the tempo is displayed" $(has bpm 'Tempo: 125 BPM')
check "exit, shift, soft4, encoder and soft1 change the page" \
  $(( $(for s in before recpage shl menu menu2 page; do text $s | tr '\n' '|'; echo; done | sort -u | wc -l) == 6 ))
check "exit: main page again" $([[ "$(text back | tail -1)" == "$(text main | tail -1)" ]] && echo 1 || echo 0)
reply stack | sed 's/^/  /'
check "stack: 6 tasks with valid values, heap" $(reply stack | awk -F'[ =]' '/^task=/ && $6 > 50 && $8 >= 128 && $6 + $8 == $4 { ++n } /^heap .*min_free=[1-9]/ { ++h } END { print (n == 6 && h == 1) }')
check "ai button and ai enc list the names" $([[ $(has list 'exit soft1\.\.4 shift din0\.\.127') == 1 && $(has list 'matrix16_1\.\.64') == 1 && $(has elist 'menu') == 1 ]] && echo 1 || echo 0)
e=0; for (( i=0; i<${#errors[@]}; ++i )); do [[ $(has err$i '^#end error') == 1 ]] && e=$(( e + 1 )); done
check "wrong parameters are rejected: $e of ${#errors[@]}" $(( e == ${#errors[@]} ))
n=$(awk '/^(ai|  ai|    |lcd|task|heap|done|#end|exit|matrix)/ { if( length($0) > m ) m = length($0) } END { print m + 0 }' "$TEST_OUT/terminal.txt")
check "no output line is longer than 99 characters: $n" $(( n <= 99 ))
exit $fail
