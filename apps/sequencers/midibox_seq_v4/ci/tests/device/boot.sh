#!/bin/bash
# Device test: uploads the application to a MIDIbox and checks that it runs.
#
# Hardware: a MIDIbox SEQ V4 (any supported core) connected via USB MIDI,
# with the MIOS32 bootloader. MIOS32_TEST_DEVICE is a part of its MIDI port
# name, e.g. "MIDIbox SEQ V4+". MIOS Studio must be installed (see
# $MIOS32_PATH/bin/device_lib.sh). The test replaces the firmware of the
# device by the build of the working copy.
# The same test runs for MIDIbox SEQ V4 Lite (../midibox_seq_v4_lite sources
# this file): everything comes from $APP_DIR, nothing here is V4 specific.
#
#  - query: the core answers, its board selects the core of the build
#  - board check: project.hex contains the board of the device
#    (MIOS32_BOARD_STR); a firmware for another board is never uploaded
#    (the application on the device doesn't matter: e.g. V4 Lite may
#    replace SEQ V4 on the same board)
#  - upload of project.hex (built in a temporary folder) with the bootloader,
#    with device_upload, which checks the board again right before
#  - query after the upload: the core runs the new build (boot message)
#  - terminal command "help": the help page of core/seq_terminal.c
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

# device_upload queries the board again and uploads only if it matches
device_upload "$hex" "$TEST_OUT/upload.log"
rc=$?
check "upload of project.hex (exit code $rc)" $(( rc == 0 ))
[[ $rc -eq 0 ]] || { show "$TEST_OUT/upload.log"; exit 1; }

# the application needs a moment to start after the upload
for i in 1 2 3; do
  device_studio "$TEST_OUT/query_new.log" --query && grep -qxF "$boot_msg" "$TEST_OUT/query_new.log" && break
  sleep 2
done
check "query after the upload: the core runs '$boot_msg'" $(grep -qxF "$boot_msg" "$TEST_OUT/query_new.log" && echo 1 || echo 0)

device_studio "$TEST_OUT/help.log" --terminal=help --wait=2
rc=$?
device_terminal "$TEST_OUT/help.log" > "$TEST_OUT/help.txt"
echo "Terminal output of 'help' ($(wc -l < "$TEST_OUT/help.txt" | tr -d ' ') lines):"
show "$TEST_OUT/help.txt"
# other messages of the core (e.g. "Init DHCP" after the boot) can come in between
check "help: sent (exit code $rc)" $(( rc == 0 ))
check "help: 'Welcome to $boot_msg!'" $(grep -qxF "Welcome to $boot_msg!" "$TEST_OUT/help.txt" && echo 1 || echo 0)
cmds=$(grep -c '^  [a-z_]' "$TEST_OUT/help.txt")
check "help: $cmds commands listed, from 'system' to 'help'" \
  $(grep -q '^  system: ' "$TEST_OUT/help.txt" && grep -q '^  help: *this page$' "$TEST_OUT/help.txt" && echo 1 || echo 0)
exit $fail
