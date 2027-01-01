#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that the hardware
# configuration hwcfg/standard_v4/MBSEQ_HW.V4 is read from the SD card, and that
# pages are changed with the buttons and encoders at its DIN pins:
#  - buttons EDIT, MUTE, PATTERN, SONG, and MENU + GP button: the display shows the
#    page, and only the LED of this page is on
#  - TRACK, GROUP, parameter layer and ALL buttons with their LEDs
#  - encoders: step selection with the datawheel, note value with a GP encoder, in
#    both directions, one change per detent
#  - the 16 GP LEDs (two DOUT shift registers) show the steps, GP buttons toggle them
# The pins are taken from the file (ci/bin/hwcfg_lib.sh), they differ from the
# defaults in core/seq_hwcfg.c.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"
HWCFG="$APP_DIR/hwcfg/standard_v4/MBSEQ_HW.V4"
source "$CI_DIR/bin/hwcfg_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
lcd=0x$(arm-none-eabi-nm -l "$elf" | awk '$3 == "lcd_buffer" && $4 ~ /seq_lcd\.c/ { print $1 }')
[[ "$lcd" != "0x" ]] || { echo "lcd_buffer of seq_lcd.c not found in $elf"; exit 1; }
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$CI_DIR/bin/session.py" sdcard "$RENODE_SDCARD" "$HWCFG" || exit 1

leds="EDIT MUTE PATTERN SONG ALL TRACK1 TRACK2 TRACK3 TRACK4 GROUP1 GROUP2 GROUP3 GROUP4 PAR_LAYER_A PAR_LAYER_B PAR_LAYER_C"
gp_l=$(( ($(tr -d '\r' < "$HWCFG" | awk '$1 == "GP_DOUT_L_SR" { print $2 }') - 1) * 8 ))
gp_r=$(( ($(tr -d '\r' < "$HWCFG" | awk '$1 == "GP_DOUT_R_SR" { print $2 }') - 1) * 8 ))
state() { # <marker>
  hw_run 00.35; hw_state $1 $lcd $leds || exit 1
  local i
  for i in 0 1 2 3 4 5 6 7; do echo "echo \"LED_$1:GP$(( i+1 ))\"";  echo "sysbus.spi2.srio DoutPin $(( gp_l + i ))"; done
  for i in 0 1 2 3 4 5 6 7; do echo "echo \"LED_$1:GP$(( i+9 ))\"";  echo "sysbus.spi2.srio DoutPin $(( gp_r + i ))"; done
}
{ hw_run 05.5                     # SD card is checked after 3 seconds
  hw_button EDIT;         state edit
  hw_button TRACK3;       state track3
  hw_button TRACK1
  hw_button GROUP2;       state group2
  hw_button GROUP1
  hw_button PAR_LAYER_B;  state layer_b
  hw_button PAR_LAYER_A
  hw_button ALL;          state all
  hw_button ALL;          state all_off
  hw_button GP3;          state gp3
  hw_button GP16;         state gp16
  hw_button GP3;          state gp3_on
  hw_enc DATAWHEEL 4;     state wheel_up
  hw_enc DATAWHEEL -2;    state wheel_down
  hw_enc GP5 2;           state enc_up
  hw_enc GP5 -3;          state enc_down
  hw_button MUTE;         state mute
  hw_button PATTERN;      state pattern
  hw_button SONG;         state song
  hw_button MENU GP6;     state menu6
  hw_button EDIT;         state back
} > "$TEST_OUT/commands.txt" || exit 1
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
show() { hw_lcd "$TEST_OUT/renode.log" $1; }
led() { hw_leds "$TEST_OUT/renode.log" $1; }
sed -n 's/^LCD_//p' "$TEST_OUT/renode.log" | while read -r m; do
  echo "$m: LEDs $(led $m)"; show $m | sed 's/^/  | /'
done > "$TEST_OUT/states.txt"
page() { # <marker> <text in the display> <LEDs without GP LEDs and parameter layer> <description>
  local l; l=$(led $1 | sed 's/ GP.*//; s/ PAR_LAYER_.//')
  check "$4: '$2', LEDs $l" $([[ "$(show $1)" =~ $2 && "$l" == "$3" ]] && echo 1 || echo 0)
}
gps() { led $1 | tr ' ' '\n' | grep '^GP' | xargs; } # <marker>
steps() { # <marker> <selected step> <GP LEDs> <description>
  check "$4: step $2, $(gps $1)" $([[ "$(show $1)" =~ "Step "\ ?$2\  && "$(gps $1)" == "$3" ]] && echo 1 || echo 0)
}
# the session starts with pattern 1:A2, see ci/bin/session.py
page edit   "^G1T1 .*TA:Gate Step" "EDIT TRACK1 GROUP1" "EDIT"
page track3 "^G1T3 "               "EDIT TRACK3 GROUP1" "TRACK3"
page group2 "^G2T1 "               "EDIT TRACK1 GROUP2" "TRACK1, GROUP2"
check "PAR_LAYER_B: 'PB:Vel.', LED" $([[ "$(show layer_b)" == *"PB:Vel."* && "$(led layer_b)" == *PAR_LAYER_B* && "$(led layer_b)" != *PAR_LAYER_A* ]] && echo 1 || echo 0)
page all     "RELATIVE VALUES"     "EDIT ALL TRACK1 GROUP1" "ALL"
page all_off "^G1T1 +OUT1"         "EDIT TRACK1 GROUP1" "ALL again"
steps edit    1 "GP1 GP3 GP4 GP11 GP16" "pattern of the session"
steps gp3     3 "GP1 GP4 GP11 GP16"     "GP3 clears a step"
steps gp16   16 "GP1 GP4 GP11"          "GP16 clears a step"
steps gp3_on  3 "GP1 GP3 GP4 GP11"      "GP3 sets it again"
steps wheel_up   7 "GP1 GP3 GP4 GP11"   "datawheel +4"
steps wheel_down 5 "GP1 GP3 GP4 GP11"   "datawheel -2"
check "encoder GP5 +2: A-1 -> B-1" $([[ "$(show enc_up)" == *"Step  5   B-1 "* ]] && echo 1 || echo 0)
check "encoder GP5 -3: B-1 -> G#1" $([[ "$(show enc_down)" == *"Step  5   G#1 "* ]] && echo 1 || echo 0)
page mute    "> 1<   2    3 "       "MUTE TRACK1 GROUP1"    "MUTE"
page pattern "G1: .*G2: .*G3: .*>>> " "PATTERN TRACK1 GROUP1" "PATTERN"
page song    "^Song  Pos  Actn"     "SONG"                  "SONG"
page menu6   "Length  Loop "        "TRACK1 GROUP1"         "MENU + GP6"
page back    "^G1T1 .*Step  5   G#1 " "EDIT TRACK1 GROUP1"  "EDIT, nothing has changed"
[[ $fail -eq 0 ]] || cat "$TEST_OUT/states.txt"
exit $fail
