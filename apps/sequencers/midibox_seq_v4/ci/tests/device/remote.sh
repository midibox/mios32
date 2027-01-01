#!/bin/bash
# Device test: operates MIDIbox SEQ V4 with the terminal commands "ai button", "ai enc"
# and "ai lcd" (see core/seq_terminal_ai.c). The application has to be installed already:
# the test device/boot, which runs before this one, uploads the working copy.
# MIOS32_TEST_DEVICE is a part of the MIDI port name of the core.
#  - pages and tracks are selected, the sequencer is started and stopped. Only the
#    selection is changed, no steps or parameters
#  - stacks and timeouts while the sequencer is playing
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

device_ai_cmd s0 "ai button stop"
device_ai_cmd b1 "ai button edit"; device_ai_cmd t1 "ai button track1"; device_ai_cmd edit "ai lcd"
device_ai_cmd t2 "ai button track2"; device_ai_cmd track2 "ai lcd"
device_ai_cmd m1 "ai button menu press"; device_ai_cmd m2 "ai button gp2"; device_ai_cmd m3 "ai button menu depress"; device_ai_cmd page "ai lcd"
device_ai_cmd e "ai button edit"; device_ai_cmd play "ai button play"; device_ai_wait 1; device_ai_cmd run "ai info 1"
for (( i=0; i<50; ++i )); do
  device_ai_cmd l "ai button track$(( i % 4 + 1 ))"; device_ai_cmd l "ai enc datawheel $(( i % 2 ? -1 : 1 ))"; device_ai_cmd l "ai lcd"
done
device_ai_cmd t3 "ai button track1"; device_ai_cmd back "ai lcd"
device_ai_cmd s1 "ai button stop"; device_ai_cmd stopped "ai info 1"
device_ai_run 128

check "edit: edit page of track G1T1" $(device_ai_has edit 'lcd1=.G[1-4]T1 .*Step')
check "track2: G1T2" $(device_ai_has track2 'lcd1=.G[1-4]T2 .*Step')
check "gp2 while menu is held: another page" $(( $(device_ai_has page '^lcd1=') && ! $(device_ai_has page 'T2 .*Step') ))
check "play: the sequencer runs" $(device_ai_has run 'running=1')
check "track1: edit page again, after 50 changes of the track" $(device_ai_has back 'lcd1=.G[1-4]T1 .*Step')
check "stop: the sequencer is stopped" $(device_ai_has stopped 'running=0')
exit $fail
