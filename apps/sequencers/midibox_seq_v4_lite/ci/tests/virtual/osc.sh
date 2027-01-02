#!/bin/bash
# Test of MIDIbox SEQ V4 Lite: the same as the one of MIDIbox SEQ V4 (both share
# the tasks and the OSC server): receives OSC messages and MIDI events while the
# sequencer sends OSC and MIDI events; the firmware doesn't freeze, and the locks
# are taken in the right order. With a too small stack of the uIP task (512 bytes
# before V4.099) the firmware froze with the first received messages.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
# The session DEF_V4L is created on the empty SD card up to 9.4 s after the boot: the tasks don't
# get enough time for the OSC messages meanwhile
OSC_TEST_BOOT=10000
source "$APP_DIR/../midibox_seq_v4/ci/tests/virtual/osc.sh"
