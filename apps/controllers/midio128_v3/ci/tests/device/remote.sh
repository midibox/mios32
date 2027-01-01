#!/bin/bash
# Device test: operates MIDIO128 V3 with the terminal commands "ai button", "ai enc"
# and "ai lcd" (see src/terminal_ai.c). The application has to be installed already:
# the test device/boot, which runs before this one, uploads the working copy.
# MIOS32_TEST_DEVICE is a part of the MIDI port name of the core.
#  - a DIN pin and a matrix button (they send their MIDI events)
#  - menu: open it, next page with the encoder, select a page, back to the main page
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
device_ai_cmd d1 "ai button din0 press"; device_ai_cmd d2 "ai button din0 depress"; device_ai_cmd m "ai button matrix1_1"
device_ai_cmd s1 "ai button shift press"; device_ai_cmd shift "ai lcd"; device_ai_cmd s2 "ai button shift depress"
device_ai_cmd o "ai button soft4"; device_ai_cmd menu "ai lcd"
device_ai_cmd e "ai enc menu 1"; device_ai_cmd menu2 "ai lcd"
device_ai_cmd p "ai button soft1"; device_ai_cmd page "ai lcd"
device_ai_cmd x1 "ai button exit"; device_ai_cmd x2 "ai button exit"; device_ai_wait 2; device_ai_cmd back "ai lcd"
for (( i=0; i<50; ++i )); do
  device_ai_cmd l "ai button din$i"; device_ai_cmd l "ai button matrix2_$(( i + 1 ))"; device_ai_cmd l "ai lcd"
done
device_ai_run 128

main='(PLAY|STOP) +< +> +MENU'
check "main page is displayed" $(device_ai_has main "$main")
check "shift: page for MIDI, tempo, DOUT and mass storage" $(device_ai_has shift 'MIDI BPM  DOUT MSD')
check "soft4: the menu is open" $(device_ai_has menu 'DIN  DOUT')
check "encoder: the menu is scrolled" $(( $(device_ai_has menu2 'DOUT M8x8') && ! $(device_ai_has menu2 'DIN  DOUT') ))
check "soft1: the page DOUT is selected" $(device_ai_has page 'Pin# DOUT')
check "exit (2 times): main page again" $(device_ai_has back "$main")
exit $fail
