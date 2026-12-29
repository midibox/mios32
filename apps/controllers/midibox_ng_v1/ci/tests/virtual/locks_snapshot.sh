#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that the snapshot
# functions of the menu don't share the SD card with another task (NG-TODO-4: they
# have to take the SDCARD mutex). A snapshot is stored with the menu buttons
# (J10: page "Snap", "Save"), and the terminal command "sdcard" arrives meanwhile.
# The card contains ci/config/locks/DEFAULT.NGC (72 elements):
#  - the overlap really happens (otherwise the test checks nothing)
#  - "sdcard" waits until the snapshot is stored: DEFAULT.NGS has its new size
#    (520 bytes header and table + 4 + 72*5 bytes) in the directory
#  - the menu reports "stored!", and "restored!" after "Load"
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
lcd="$TEST_OUT/lcd.txt"
t="$TEST_OUT/terminal.txt"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$CI_DIR/config/locks/DEFAULT.NGC" || exit 1

run() { echo "emulation RunFor \"00:00:0$1\""; }
j10() { echo "sysbus.gpioPortE OnGPIO $(( 8 + $1 )) $2"; }    # J10 D0..7, false = pressed
press() { j10 $1 false; run 0.1; j10 $1 true; run 0.3; }
EXIT=2; SOFT2=4; SOFT3=5

renode_terminal_cmd "sdcard" > "$TEST_OUT/cmd.txt"
# TIM4: see boot.sh
{ renode_lcd_trace "$elf" "$lcd" || exit 1
  renode_j10_open
  for f in MBNG_FILE_S_Write MBNG_FILE_S_Read SCS_Msg; do
    renode_trace "$elf" $f "$TEST_OUT/$f.txt" || exit 1
  done
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 3.5
  press $EXIT                                 # page selection
  press $SOFT3                                # page "Snap"
  sed '$d' "$TEST_OUT/cmd.txt" | sed '$d' | sed '$d' | sed '$d'   # "sdcard" without line end
  echo 'echo "SAVE"'
  j10 $SOFT3 false                            # "Save"
  run 0.004
  tail -4 "$TEST_OUT/cmd.txt"                 # line end
  run 1.5
  j10 $SOFT3 true
  run 0.3
  press $SOFT2                                # "Load"
  run 0.7
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
has() { [[ "$1" == *"$2"* ]] && echo 1 || echo 0; }

renode_terminal_out "$midi" > "$t"
grep 'DEFAULT\.NGS$' "$t" | sed 's/^/  | /'
# the first and the last message of the menu, 0.3 s after they were requested (a "MIDI Protocol
# TIMEOUT" message can appear between them, 1 s after the terminal command)
read -r msg1 msg2 <<< "$(awk '$1 > 4700 { t = int($1 + 300); if( !n++ ) print t } END { print t }' "$TEST_OUT/SCS_Msg.txt" | xargs)"
stored=$(renode_lcd_text "$lcd" "${msg1:-0}"); restored=$(renode_lcd_text "$lcd" "${msg2:-0}")
echo "$stored" | sed 's/^/  | /'; echo "$restored" | sed 's/^/  | /'
start=$(awk '{ s = $1 } END { print s }' "$TEST_OUT/MBNG_FILE_S_Write.txt")
# line end sent: 4.0 s + 2*0.4 s for the buttons + 14 bytes + 4 ms; storing needs 14 ms without the command
sent=4818
echo "storing started at ${start:-?} ms, line end of 'sdcard' sent at $sent ms, stored at $(( ${msg1:-300} - 300 )) ms"

check "'sdcard' was sent while the snapshot is stored" \
  $(awk -v s="${start:-0}" -v c=$sent 'BEGIN { print (s > 0 && c > s && c < s + 14) ? 1 : 0 }')
check "'sdcard' waits until the snapshot is stored: DEFAULT.NGS has 884 bytes" \
  $(grep -q '^\[.......\] .* 884 DEFAULT\.NGS$' "$t" && echo 1 || echo 0)
check "menu: 'Snapshot 0 stored!'" $(( $(has "$stored" "Snapshot 0") && $(has "$stored" "stored!") ))
check "menu: 'Snapshot 0 restored!'" $(( $(has "$restored" "Snapshot 0") && $(has "$restored" "restored!") ))
exit $fail
