#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that the terminal
# command "lcd" doesn't block MIDIbox NG while a script with delays runs and the
# LCD is updated (NG-TODO-3: all tasks have to take the mutexes in the order
# MIDIOUT, LCD, SDCARD). The test creates a configuration with 24 elements on the
# LCD and a script that changes all values each millisecond, so that the
# background task needs the LCD nearly all the time. Meanwhile "lcd" commands are
# sent to MIDI IN1 one after another:
#  - the overlap really happens (otherwise the test checks nothing)
#  - the script runs until its end
#  - "help" is answered afterwards
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
lcd="$TEST_OUT/lcd.txt"
t="$TEST_OUT/terminal.txt"

python3 - "$TEST_OUT" <<'PY' || exit 1
import sys
ngc = ['RESET_HW'] + ['EVENT_BUTTON id=%d  type=CC  chn=1  cc=%d  range=0:127  lcd_pos=1:%d:%d  label="%%3d"'
                      % (i, i, 1 + ((i-1) % 12)*3, 1 + (i-1)//12) for i in range(1, 25)]
ngr = []
for n in range(60):
    ngr += ['set BUTTON:%d %d' % (i, (n+i) % 100) for i in range(1, 25)] + ['DELAY_MS 1']
ngr += ['LCD "@(1:1:1)Script finished"']
open(sys.argv[1] + '/DEFAULT.NGC', 'w').write('\n'.join(ngc) + '\n')
open(sys.argv[1] + '/DEFAULT.NGR', 'w').write('\n'.join(ngr) + '\n')
PY
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$TEST_OUT/DEFAULT.NGC" "$TEST_OUT/DEFAULT.NGR" || exit 1

run() { echo "emulation RunFor \"00:00:0$1\""; }

# the script runs from about 2.4 s to 3.2 s after the start. TIM4: see boot.sh
{ renode_lcd_trace "$elf" "$lcd" || exit 1
  renode_j10_open
  renode_trace "$elf" TERMINAL_Parse "$TEST_OUT/parse.txt" || exit 1
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 1.8
  for i in {1..50}; do renode_terminal_cmd "lcd @(1:38:1)N"; done
  run 1.5
  renode_terminal_cmd "help"
  run 1.0
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

renode_terminal_out "$midi" > "$t"
display=$(renode_lcd_text "$lcd" 99999)
echo "LCD at the end:"; echo "$display" | sed 's/^/  | /'
# "N" at column 38 is only printed by the command, the values of the elements only by the script
read -r overlap <<< "$(awk '
  $2 == "CursorSet" { cmd = ($3 == 37 && $4 == 0); next }
  $2 == "PrintChar" && cmd && $3 == 78 { if( values ) n++; cmd = 0; next }
  $2 == "PrintChar" && $1 > 2300 && $3 >= 48 && $3 <= 57 { values = 1 }
  END { print n+0 }' "$lcd")"

check "'lcd' commands executed while the script updates the LCD ($overlap)" $(( overlap >= 1 ))
check "the script runs until its end ('Script finished' on the LCD)" $([[ "$display" == *"Script finished"* ]] && echo 1 || echo 0)
check "terminal still alive: 'help' is answered" $(grep -q 'this page' "$t" && echo 1 || echo 0)
exit $fail
