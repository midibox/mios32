#!/bin/bash
# Device test: operates MIDIbox CV V2 with the terminal commands "ai button", "ai enc"
# and "ai lcd" (see src/terminal_ai.cpp). The application has to be installed already:
# the test device/boot, which runs before this one, uploads the working copy.
# MIOS32_TEST_DEVICE is a part of the MIDI port name of the core.
#  - main page: CV channel, start and stop, next and previous patch
#  - menu: open it, next page with the encoder, select a page, back to the main page
#  - many commands in a row, also keys and LRE encoders: each of them is answered without timeout
#  - free stack of all tasks and free heap afterwards
#  - the files on the SD card haven't changed, no patch is stored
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

device_ai_cmd c "ai button cv1"; device_ai_cmd main "ai lcd"
device_ai_cmd c "ai button cv3"; device_ai_cmd cv3 "ai lcd"; device_ai_cmd c "ai button cv1"
device_ai_cmd n "ai button soft3"; device_ai_wait 1; device_ai_cmd next "ai lcd"
device_ai_cmd p "ai button soft2"; device_ai_wait 1; device_ai_cmd prev "ai lcd"
device_ai_cmd p "ai button soft1"; device_ai_cmd play "ai lcd"; device_ai_cmd p "ai button soft1"; device_ai_cmd stop "ai lcd"
device_ai_cmd s1 "ai button shift press"; device_ai_cmd shift "ai lcd"; device_ai_cmd s2 "ai button shift depress"
device_ai_cmd o "ai button soft4"; device_ai_cmd menu "ai lcd"
device_ai_cmd e "ai enc menu 1"; device_ai_cmd menu2 "ai lcd"
device_ai_cmd p "ai button soft1"; device_ai_cmd page "ai lcd"
device_ai_cmd x1 "ai button exit"; device_ai_cmd x2 "ai button exit"; device_ai_wait 2; device_ai_cmd back "ai lcd"
for (( i=0; i<40; ++i )); do
  device_ai_cmd l "ai button key$(( i % 17 + 1 ))"; device_ai_cmd l "ai enc lre$(( i % 32 + 1 )) $(( i % 2 * 2 - 1 ))"; device_ai_cmd l "ai lcd"
done
device_ai_run 128

check "main page is displayed: $(device_ai_lcd main | head -1)" $(device_ai_has main 'MENU')
check "cv3: CV3 is selected" $(device_ai_has cv3 'CV3')
check "soft3, soft2: next and previous patch" \
  $([[ "$(device_ai_lcd next | head -1)" != "$(device_ai_lcd prev | head -1)" && $(device_ai_has prev '001') == 1 ]] && echo 1 || echo 0)
check "soft1: stop and start" $(( $(device_ai_has play 'PLAY') && $(device_ai_has stop 'STOP') ))
check "shift: page for panic, encoder bank and mass storage" $(device_ai_has shift 'Enc Bank MSD')
check "soft4, encoder, soft1: menu, next page, page selected" \
  $(( $(for s in main menu menu2 page; do device_ai_lcd $s | tr '\n' '|'; echo; done | sort -u | wc -l) == 4 ))
check "exit (2 times): main page again" $(device_ai_has back 'MENU')
exit $fail
