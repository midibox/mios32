#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that a session with
# patterns is read from the SD card, played at MIDI OUT1 and OUT2, and stored:
#  - the patterns selected in MBSEQ_C.V4 are loaded after the start: names, port,
#    channel and notes
#  - notes at OUT1 and OUT2 (track ports) in the right step with channel, note and
#    velocity; the step is known from the MIDI clocks sent in between
#  - pattern change while playing (synchronized): exactly at the end of the pattern,
#    the other group isn't affected
#  - a changed pattern is stored into another slot with the save page (button and
#    encoder), other patterns are unchanged. It's still there after the session has
#    been loaded again
#  - each note gets its note off
# The session is created by ci/bin/session.py, the front panel is operated at the
# pins of hwcfg/standard_v4/MBSEQ_HW.V4 (ci/bin/hwcfg_lib.sh).
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"
HWCFG="$APP_DIR/hwcfg/standard_v4/MBSEQ_HW.V4"
source "$CI_DIR/bin/hwcfg_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
lcd=0x$(arm-none-eabi-nm -l "$elf" | awk '$3 == "lcd_buffer" && $4 ~ /seq_lcd\.c/ { print $1 }')
[[ "$lcd" != "0x" ]] || { echo "lcd_buffer of seq_lcd.c not found in $elf"; exit 1; }
helper="$CI_DIR/bin/session.py"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$helper" sdcard "$RENODE_SDCARD" "$HWCFG" || exit 1
out1="$TEST_OUT/midi_out1.bin"; out2="$TEST_OUT/midi_out2.bin"

state() { hw_run 00.30; hw_state $1 $lcd || exit 1; }
play() { hw_button PLAY; hw_run $1; hw_button STOP; } # <seconds>, a step takes 125 ms
{ echo "sysbus.usart2 CreateFileBackend @$out1 true"
  echo "sysbus.usart3 CreateFileBackend @$out2 true"
  hw_run 05.5                                        # SD card is checked after 3 seconds
  hw_button PATTERN; state loaded
  hw_button PLAY; hw_run 01.0; hw_button GP9; state request    # start 1: 1:A2, then 1:A1
  hw_run 02.8; hw_button STOP; state changed
  hw_button EDIT; hw_button GP6; state edit          # one more step in 1:A1
  hw_button MENU GP14; hw_enc GP7 3; state save
  hw_button GP8; hw_button GP16; hw_run 01.0         # label isn't changed, store into 1:A4
  hw_button PATTERN; hw_button GP9; hw_run 00.3; state a1
  play 02.0                                          # start 2: 1:A1
  renode_terminal_cmd "load DEFAULT"; hw_run 01.5; state reloaded
  hw_button GP12; hw_run 00.3; state a4
  play 02.0                                          # start 3: 1:A4
} > "$TEST_OUT/commands.txt" || exit 1
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
sed -n 's/^LCD_//p' "$TEST_OUT/renode.log" | while read -r m; do
  echo "$m:"; hw_lcd "$TEST_OUT/renode.log" $m | sed 's/^/  | /'
done > "$TEST_OUT/states.txt"
has() { [[ "$(hw_lcd "$TEST_OUT/renode.log" $1)" =~ $2 ]] && echo 1 || echo 0; } # <marker> <regular expression>
# notes <description> <file> <start> <last step> <channel> <expected notes>
notes() {
  local got
  got=$(python3 "$helper" notes "$2" $3 | tr ' ' '\n' | awk -F: -v l=$4 -v c=$5 '$1 <= l && $2 == c' | xargs)
  check "$1 (step:channel:note:velocity): ${got:-none}" $([[ -n "$6" && "$got" == "$6" ]] && echo 1 || echo 0)
}
expected() { python3 "$helper" expected "$@"; }

check "start: 1:A2 and 2:A3 of MBSEQ_C.V4 are loaded" $(has loaded 'G1: Pattern1-2 +G2: Pattern2-3 .*1:A2 .*2:A3 ')
check "playing: 1:A1 is requested, 1:A2 still played" $(has request 'G1: Pattern1-2 ')
check "1:A1 is selected after the end of the pattern" $(has changed 'G1: Pattern1-1 +G2: Pattern2-3 .*1:A1 .*2:A3 ')
notes "OUT1, track 1: 1:A2, from step 17 on 1:A1" "$out1" 1 30 1 "$(expected 1 1 1 16 2) $(expected 1 1 17 30 1)"
notes "OUT2, track 2: the same"                   "$out2" 1 30 2 "$(expected 1 2 1 16 2) $(expected 1 2 17 30 1)"
notes "OUT1, track 5: 2:A3 all the time"          "$out1" 1 30 5 "$(expected 2 1 1 30 3)"
check "edit: port OUT1, channel 1, step 6 is set" $(has edit '^G1T1 +OUT1 Chn\. 1 .*Step  6 ')
check "save page: 1:A4 is selected with the encoder" $(has save 'G1 .Track  1- 4./1:A1 ----> 1:A4 ')
check "1:A1 is selected again" $(has a1 'G1: Pattern1-1 .*1:A1 ')
notes "1:A1 isn't changed on the SD card" "$out1" 2 16 1 "$(expected 1 1 1 16 1)"
check "session loaded again: 1:A2 and 2:A3 of MBSEQ_C.V4" $(has reloaded 'G1: Pattern1-2 +G2: Pattern2-3 ')
check "1:A4 contains the stored pattern" $(has a4 'G1: Pattern1-1 .*1:A4 ')
notes "1:A4 contains the additional step 6" "$out1" 3 16 1 "$(expected 1 1 1 16 1 6)"
for f in "$out1" "$out2"; do
  n=$(python3 "$helper" hanging "$f")
  check "each note of $(basename "$f" .bin) gets its note off ($n hanging)" $(( n == 0 ))
done
[[ $fail -eq 0 ]] || cat "$TEST_OUT/states.txt"
exit $fail
