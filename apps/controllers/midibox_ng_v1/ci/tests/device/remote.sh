#!/bin/bash
# Device test: operates MIDIbox NG with the terminal commands "ai button", "ai enc"
# and "ai lcd" (see src/terminal_ai.c). The application has to be installed already:
# the test device/boot, which runs before this one, uploads the working copy.
# MIOS32_TEST_DEVICE is a part of the MIDI port name of the core.
#  - menu: open it, next page with the encoder, select a page, back to the main page.
#    Buttons of the patch aren't used: nobody knows what they do
#  - many commands in a row: each of them is answered without timeout
#  - free stack of all tasks and free heap afterwards
#  - the files on the SD card haven't changed
# Started by "make test-device", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/device_lib.sh"
device_check

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
device_studio "$TEST_OUT/query.log" --query
board=$(device_board "$TEST_OUT/query.log")
boot_msg=$([[ -n "$board" && -f "$MIOS32_PATH/source_me_$board" ]] && device_define "$board" MIOS32_LCD_BOOT_MSG_LINE1)
ok=$([[ -n "$boot_msg" ]] && grep -qxF "$boot_msg" "$TEST_OUT/query.log" && echo 1 || echo 0)
check "the core runs '${boot_msg:-unknown}'" $ok
[[ $ok -eq 1 ]] || { echo "install it first: run the test device/boot"; exit 1; }

device_ai_cmd main "ai lcd"
device_ai_cmd o "ai button exit"; device_ai_cmd menu "ai lcd"
device_ai_cmd e "ai enc menu 1"; device_ai_cmd menu2 "ai lcd"
device_ai_cmd p "ai button soft1"; device_ai_cmd page "ai lcd"
device_ai_cmd x1 "ai button exit"; device_ai_cmd back1 "ai lcd"; device_ai_cmd x2 "ai button exit"; device_ai_wait 1; device_ai_cmd back "ai lcd"
for (( i=0; i<75; ++i )); do
  device_ai_cmd l "ai button button4095"; device_ai_cmd l "ai lcd"   # without event: only the remote control
done
device_ai_run 128

check "main page is displayed" $(( $(device_ai_has main '^lcd1=') && ! $(device_ai_has main 'Config: ') ))
check "exit: the menu is open" $(device_ai_has menu 'Config: ')
check "encoder: the menu is scrolled" $([[ $(device_ai_has menu2 'Config: ') == 1 && "$(device_ai_lcd menu)" != "$(device_ai_lcd menu2)" ]] && echo 1 || echo 0)
check "soft1: a page is selected" $(( $(device_ai_has page '^lcd1=') && ! $(device_ai_has page 'Config: ') ))
check "exit (2 times): menu, then main page again" $(( $(device_ai_has back1 'Config: ') && ! $(device_ai_has back 'Config: ') ))
exit $fail
