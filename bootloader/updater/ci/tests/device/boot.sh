#!/bin/bash
# Device test of the bootloader updater: uploads it to a MIDIbox and checks
# that it checks (and if needed updates) the bootloader of the device.
#
# CAUTION: the updater writes flash sector 0 (the bootloader) if the
# bootloader of the device differs from its image. Don't power off the
# MIDIbox during the test. After the test the device runs the updater:
# upload the application again (e.g. "make upload" in its folder).
#
# Hardware: a MIDIbox with any supported core (MBHP_CORE_STM32F4,
# MBHP_CORE_LPC17, MBHP_CORE_STM32) connected via USB MIDI, with the MIOS32
# bootloader. MIOS32_TEST_DEVICE is a part of its MIDI port name. MIOS Studio
# must be installed (see $MIOS32_PATH/bin/device_lib.sh).
#
#  - query: the core answers, its board selects the core of the build
#  - board check: project.hex contains the board of the device
#    (MIOS32_BOARD_STR); a firmware for another board is never uploaded
#  - upload of project.hex with device_upload (board check again right
#    before); MIOS Studio logs the terminal messages after the start
#  - the updater's result: "The bootloader is up-to-date!" or "The bootloader
#    has been successfully updated!", no error messages
#  - query after the upload: the core runs the updater (boot message)
#  - terminal command "help": the help page of app.c
# The settings of the bootloader (fastboot, USB name, ...) aren't changed.
# Started by "make test-device", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/device_lib.sh"
device_check

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
show() { sed 's/^/  | /' "$1"; }

device_studio "$TEST_OUT/query.log" --query
rc=$?
board=$(device_board "$TEST_OUT/query.log")
check "query: the core at '$MIOS32_TEST_DEVICE' answers (board: ${board:-none})" $(( rc == 0 && ${#board} > 0 ))
[[ $fail -eq 0 && -f "$MIOS32_PATH/source_me_$board" ]] || { show "$TEST_OUT/query.log"; check "board is a supported core" 0; exit 1; }

hex=$(device_build "$board") || exit 1
boot_msg=$(device_define "$board" MIOS32_LCD_BOOT_MSG_LINE1)
[[ -n "$boot_msg" ]] || { check "boot message (MIOS32_LCD_BOOT_MSG_LINE1) found in mios32_config.h" 0; exit 1; }
echo "Build for $board: $hex ($boot_msg)"

hex_board=$(device_hex_board "$hex")
check "board check: project.hex was built for ${hex_board:-unknown}, the device is a $board" $([[ "$hex_board" == "$board" ]] && echo 1 || echo 0)
[[ "$hex_board" == "$board" ]] || exit 1

# device_upload queries the board again and uploads only if it matches;
# the updater checks the bootloader right after its start (an update takes
# a few seconds), MIOS Studio logs its messages meanwhile
device_upload "$hex" "$TEST_OUT/upload.log" --wait=15
rc=$?
check "upload of project.hex (exit code $rc)" $(( rc == 0 ))
[[ $rc -eq 0 ]] || { show "$TEST_OUT/upload.log"; exit 1; }

device_terminal "$TEST_OUT/upload.log" > "$TEST_OUT/start.txt"
echo "Terminal output after the start ($(wc -l < "$TEST_OUT/start.txt" | tr -d ' ') lines):"
show "$TEST_OUT/start.txt"
if grep -qxF "The bootloader has been successfully updated!" "$TEST_OUT/start.txt"; then
  result="updated"
elif grep -qxF "The bootloader is up-to-date!" "$TEST_OUT/start.txt"; then
  result="up-to-date"
else
  result=""
fi
check "the updater checked the bootloader: ${result:-no result}" $([[ -n "$result" ]] && echo 1 || echo 0)
check "no error messages (retry, failed)" $(grep -q -E 'retry|failed|Oh-oh' "$TEST_OUT/start.txt" && echo 0 || echo 1)

for i in 1 2 3 4 5; do
  device_studio "$TEST_OUT/query_new.log" --query && grep -qxF "$boot_msg" "$TEST_OUT/query_new.log" && break
  sleep 2
done
check "query after the upload: the core runs '$boot_msg'" $(grep -qxF "$boot_msg" "$TEST_OUT/query_new.log" && echo 1 || echo 0)

device_studio "$TEST_OUT/help.log" --terminal=help --wait=2
rc=$?
device_terminal "$TEST_OUT/help.log" > "$TEST_OUT/help.txt"
echo "Terminal output of 'help' ($(wc -l < "$TEST_OUT/help.txt" | tr -d ' ') lines):"
show "$TEST_OUT/help.txt"
check "help: sent (exit code $rc)" $(( rc == 0 ))
check "help: 'Welcome to $boot_msg!'" $(grep -qxF "Welcome to $boot_msg!" "$TEST_OUT/help.txt" && echo 1 || echo 0)
check "help: the commands are listed, from 'set fastboot' to 'help'" \
  $(grep -q '^  set fastboot ' "$TEST_OUT/help.txt" && grep -q '^  help: *this page$' "$TEST_OUT/help.txt" && echo 1 || echo 0)
echo "Note: the MIDIbox runs the bootloader updater now; upload the application again."
exit $fail
