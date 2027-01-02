# Helper functions for the virtual tests of MIDIbox CV V2, sourced after bin/renode_lib.sh
#
#   cv_build                     skips (77) or builds the application, sets $elf
#   cv_sdcard <banks> [<file>..] SD card image, see ci/bin/sdcard.py (cut=<bank>:<patches>: incomplete bank)
#   cv_start                     first 0.5 s: boot message ($lcd), MIDI OUT1 ($out1), J10
#   cv_run                       runs $TEST_OUT/commands.txt
# commands for the emulator:
#   run <seconds, 2 digits>      e.g. run 00.1
#   midi <byte> ...              send to MIDI IN1, then wait 50 ms
#   nrpn <number> <value>        send a NRPN to MIDI IN1 (channel 1)
#   lcd <marker>                 content of the display (SCS) for "lcd_text <marker>"
#   gate <marker> [<cv, 1..8>]   state of the gate output at DOUT SR1, for "pin <marker>"
# checks:
#   check <description> <0/1>, has <text> <part>, pin <marker>, lcd_text <marker>, cv_boot_msg, addr <symbol>

# the sound engine needs more than the 20 MIPS of the other tests, otherwise "CV OVERLOAD"
export RENODE_MIPS=40
fail=0

cv_build() {
  local core=MBHP_CORE_STM32F4
  [[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; return 77; }
  elf=$(renode_build $core) || return 1
  arm-none-eabi-nm "$elf" > "$TEST_OUT/nm.txt"
  lcd="$TEST_OUT/lcd.txt"; out1="$TEST_OUT/midi_out1.bin"
}
addr() { awk -v s="$1" '$3 == s { print "0x" $1; exit }' "$TEST_OUT/nm.txt"; }
cv_sdcard() {
  export RENODE_SDCARD="$TEST_OUT/sdcard.img"
  PYTHONDONTWRITEBYTECODE=1 python3 "$CI_DIR/bin/sdcard.py" "$RENODE_SDCARD" "$@"
}
run() { echo "emulation RunFor \"00:00:$1\""; }
cv_start() {
  renode_lcd_trace "$elf" "$lcd" || return 1
  renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$out1 true"
  run 00.5
  # a hook per character is too slow: the display is redrawn each mS. Later see lcd()
  local func
  for func in DeviceSet Clear CursorSet PrintChar; do echo "cpu RemoveHooksAt $(addr MIOS32_LCD_$func)"; done
  # TIM4 clocks the WS2812 LEDs with 800 kHz all the time (started after ca. 0.35 s):
  # this makes the emulation very slow
  echo "sysbus WriteDoubleWord 0x40000800 0"
}
cv_run() { renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log"; }
midi() { printf 'sysbus.usart2 WriteChar %s\n' "$@"; run 00.05; }
nrpn() { midi 0xb0 99 $(( $1 >> 7 )) 0xb0 98 $(( $1 & 127 )) 0xb0 6 $(( $2 >> 7 )) 0xb0 38 $(( $2 & 127 )); }
lcd() { echo "echo \"$1\""; echo "sysbus ReadBytes $(addr lcd_buffer) 40"; }
gate() { echo "echo \"$1\""; echo "sysbus.spi2.srio DoutPin $(( ${2:-1} - 1 ))"; }

check() {
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
has() { [[ "$1" == *"$2"* ]] && echo 1 || echo 0; }
pin() { echo $(( $(renode_value "$TEST_OUT/renode.log" "$1") )); }
lcd_text() { renode_text "$TEST_OUT/renode.log" "$1" 20; }
cv_boot_msg() { sed -n 's/^#define MIOS32_LCD_BOOT_MSG_LINE1 *"\(.*\)".*/\1/p' "$APP_DIR/src/mios32_config.h" | tr -d '\r'; }
