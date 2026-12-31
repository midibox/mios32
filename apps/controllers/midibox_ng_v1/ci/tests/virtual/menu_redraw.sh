#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that an open menu is
# still displayed after a patch has been loaded (NG-TODO-3): loading clears the LCD,
# and the menu has to be printed completely again, not only the changed characters.
# The page selection is opened with the menu button (J10), then the terminal command
# "load DEFAULT" loads ci/config/locks/DEFAULT.NGC:
#  - the LCD has been cleared after the command (otherwise the test checks nothing)
#  - both lines of the menu are the same as before
#  - after leaving the menu the main page is displayed, without rests of the menu
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
lcd="$TEST_OUT/lcd.txt"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$CI_DIR/config/locks/DEFAULT.NGC" || exit 1

run() { echo "emulation RunFor \"00:00:0$1\""; }
j10() { echo "sysbus.gpioPortE OnGPIO $(( 8 + $1 )) $2"; }    # J10 D0..7, false = pressed
press() { j10 $1 false; run 0.1; j10 $1 true; run 0.3; }
EXIT=2

# TIM4: see boot.sh
{ renode_lcd_trace "$elf" "$lcd" || exit 1
  renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 3.5
  press $EXIT                                 # 4.0 s: page selection
  renode_terminal_cmd "load DEFAULT"          # 4.4 s
  run 1.5
  press $EXIT                                 # 5.9 s: back to the main page
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

main=$(renode_lcd_text "$lcd" 3990); before=$(renode_lcd_text "$lcd" 4390)
after=$(renode_lcd_text "$lcd" 5900); end=$(renode_lcd_text "$lcd" 9999)
show() { echo "$1:"; echo "$2" | sed "s,^,  | ,"; }
show "main page" "$main"; show "menu" "$before"
show "menu after loading" "$after"; show "main page again" "$end"
check "the menu is displayed: 'Config: DEFAULT'" $([[ "$before" == *"Config: DEFAULT"* ]] && echo 1 || echo 0)
check "loading the patch has cleared the LCD" \
  $(awk '$1 > 4400 && $1 < 5900 && $2 == "Clear" { n = 1 } END { print n + 0 }' "$lcd")
check "the menu is displayed completely after loading" $([[ "$after" == "$before" ]] && echo 1 || echo 0)
check "the main page doesn't show the menu any more" \
  $([[ "$end" != *"Config"* && "$end" != "$before" ]] && echo 1 || echo 0)
exit $fail
