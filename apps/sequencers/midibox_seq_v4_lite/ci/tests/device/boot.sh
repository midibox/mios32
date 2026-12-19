#!/bin/bash
# Device test of MIDIbox SEQ V4 Lite: the same as the one of MIDIbox SEQ V4
# (both share core/seq_terminal.c): query, board check, upload of the build
# of the working copy (also if the device runs another application, e.g.
# MIDIbox SEQ V4 on the same board), boot message, terminal command "help".
# MIOS32_TEST_DEVICE is a part of the MIDI port name of the device.
# Started by "make test-device" or "make upload", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$APP_DIR/../midibox_seq_v4/ci/tests/device/boot.sh"
