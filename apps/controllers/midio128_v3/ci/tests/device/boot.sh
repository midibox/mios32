#!/bin/bash
# Device test: uploads MIDIO128 V3 to a core module and checks that it runs.
# MIOS32_TEST_DEVICE is a part of the MIDI port name of the core, e.g. "MIDIO128".
# The test replaces the firmware of the device; it writes nothing to the SD card.
#
#  - the checks of MIDIbox SEQ V4 (nothing there is specific for this
#    application): board check, upload, boot message, terminal command "help"
#  - "sdcard" (needs a card in the slot): the data of the card is shown, and the
#    core still answers afterwards. This can't be checked on the virtual
#    prototype: the command reads the card registers into a buffer on the task
#    stack, which is located in the CCM RAM of the STM32F4, and the emulator
#    doesn't know that the DMA has no access to this RAM. The core stopped
#    answering until this was solved in mios32/STM32F4xx/mios32_spi.c, so this
#    is only sent after a successful upload.
# Started by "make test-device", see $MIOS32_PATH/bin/ci_run_tests.sh
( source "$MIOS32_PATH/apps/sequencers/midibox_seq_v4/ci/tests/device/boot.sh" )
rc=$?
[[ $rc -eq 0 ]] || exit $rc

source "$MIOS32_PATH/bin/device_lib.sh"
fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

device_studio "$TEST_OUT/sdcard.log" --terminal=sdcard --wait=4
device_terminal "$TEST_OUT/sdcard.log" > "$TEST_OUT/sdcard.txt"
# the output is stored in the review, which is public: no serial number of the
# card and no file names of the user, only the number of directory entries
echo "Terminal output of 'sdcard' (card data only, without serial number):"
sed -n '/Reading Root Directory/q; /ProdSN/d; s/^/  | /p' "$TEST_OUT/sdcard.txt"
echo "  | ... root directory: $(grep -c '^\[[^]]*\] [0-9][0-9]/' "$TEST_OUT/sdcard.txt") entries"
check "sdcard: card registers shown (CID and CSD)" \
  $(grep -q 'ManufacturerID' "$TEST_OUT/sdcard.txt" && grep -q 'DeviceSize:' "$TEST_OUT/sdcard.txt" && echo 1 || echo 0)

device_studio "$TEST_OUT/query_sdcard.log" --query
rc=$?
check "query: the core still answers after sdcard" $(( rc == 0 ))
exit $fail
