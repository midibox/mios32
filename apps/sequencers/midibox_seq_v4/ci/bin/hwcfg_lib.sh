#!/bin/bash
# Helper of the virtual tests: operates the buttons, encoders and LEDs at the DIN
# and DOUT pins of a MBSEQ_HW.V4 file (HWCFG). The functions print commands of the
# Renode monitor. Matrices (BLM8X8) aren't supported.
#   hw_pin <name>                 pin number of e.g. BUTTON_EDIT, LED_EDIT or ENC_GP1
#   hw_button <name> [<name>]     presses and releases a button, e.g. EDIT or MENU GP2
#                                 (the first one is held while the second one is pressed)
#   hw_enc <name> <n>             turns an encoder by n detents (negative: back), e.g. GP1 -3
#   hw_state <marker> <lcd> <LED names>   prints the display (address of lcd_buffer)
#                                 and the LEDs
#   hw_lcd <log> <marker>         result: the lines of the display
#   hw_leds <log> <marker>        result: names of the LEDs which are on
hw_run() { echo "emulation RunFor \"00:00:$1\""; } # <seconds, two digits>

hw_pin() {
  tr -d '\r' < "$HWCFG" | awk -v n="$1" '$1 == n && $2 > 0 { print ($2-1)*8 + $3; f = 1; exit } END { exit !f }' ||
    { echo "$1 has no pin in $HWCFG" >&2; return 1; }
}

hw_button() {
  local p q
  p=$(hw_pin "BUTTON_$1") || return 1
  echo "sysbus.spi2.srio Press $p"; hw_run 00.05
  if [[ -n "$2" ]]; then
    q=$(hw_pin "BUTTON_$2") || return 1
    echo "sysbus.spi2.srio Press $q";   hw_run 00.05
    echo "sysbus.spi2.srio Release $q"; hw_run 00.05
  fi
  echo "sysbus.spi2.srio Release $p"; hw_run 00.10
}

hw_enc() { # both pins are open (1) in the detent. Slow: the encoder isn't accelerated
  local n=$2 i a b
  a=$(hw_pin "ENC_$1") || return 1
  b=$(( a + 1 ))
  (( n < 0 )) && { b=$a; a=$(( a + 1 )); n=$(( -n )); }
  for (( i=0; i<n; ++i )); do
    echo "sysbus.spi2.srio Press $b";   hw_run 00.02
    echo "sysbus.spi2.srio Press $a";   hw_run 00.02
    echo "sysbus.spi2.srio Release $b"; hw_run 00.02
    echo "sysbus.spi2.srio Release $a"; hw_run 00.25
  done
}

hw_state() {
  local m="$1" l p
  echo "echo \"LCD_$m\""; echo "sysbus ReadBytes $2 160"
  shift 2
  for l in "$@"; do
    p=$(hw_pin "LED_$l") || return 1
    echo "echo \"LED_$m:$l\""; echo "sysbus.spi2.srio DoutPin $p"
  done
}

hw_lcd() { renode_text "$1" "LCD_$2" 80; }
hw_leds() { awk -v m="LED_$2:" 'n != "" { if( $1+0 || $1 == "0x1" || $1 == "0x00000001" ) printf "%s ", n; n = ""; next } index($0, m) == 1 { n = substr($0, length(m)+1) }' "$1" | xargs; }
