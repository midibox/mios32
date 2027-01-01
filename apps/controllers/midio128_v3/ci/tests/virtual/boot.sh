#!/bin/bash
# Boots MIDIO128 V3 on the virtual prototype (Renode, MBHP_CORE_STM32F4, with an empty
# FAT16 SD card) and checks:
#  - the boot message on the LCD, no SD card error, main page afterwards
#  - button 1 sends Note On/Off C-2 (0x30) at MIDI OUT1 and switches DOUT 1 (ForwardIO)
#  - a received note switches a DOUT pin
#  - the MIOS terminal answers: "help" (sent like MIOS Studio as debug SysEx to MIDI IN1);
#    the precondition for an upload to a physical device by an AI assistant
#  - "sdcard": the default file DEFAULT.MIO was created
#  - the SD card is never accessed in a critical section, also not while the default files
#    are created: with interrupts switched off, received MIDI data gets lost
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
arm-none-eabi-nm "$elf" > "$TEST_OUT/nm.txt"; : > "$TEST_OUT/sdcmd.txt"
addr() { awk -v s="$1" '$3 == s { print "0x" $1; exit }' "$TEST_OUT/nm.txt"; } # <symbol>

midi="$TEST_OUT/midi_out1.bin"
lcd="$TEST_OUT/lcd.txt"
run() { echo "emulation RunFor \"00:00:0$1\""; }
dout() { echo "echo \"$1\""; echo "sysbus.spi2.srio DoutPin $2"; }   # <label> <pin>

{ renode_lcd_trace "$elf" "$lcd" || exit 1
  renode_j10_open
  # critical sections of FreeRTOS (nesting counter) at each command of the SD card
  echo "cpu AddHook $(addr MIOS32_SDCARD_SendSDCCmd) \"f = open('$TEST_OUT/sdcmd.txt', 'a'); f.write('%d' % machine.SystemBus.ReadDoubleWord($(addr uxCriticalNesting)) + chr(10)); f.close()\""
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 5.5                                        # the SD card is checked after 1 s
  echo "sysbus.spi2.srio Press 0"; run 0.1
  dout DOUT1_PRESSED 0
  echo "sysbus.spi2.srio Release 0"; run 0.1
  dout DOUT1_RELEASED 0
  dout DOUT2_BEFORE 1
  printf 'sysbus.usart2 WriteChar %s\n' 0x90 0x31 0x7f; run 0.1
  dout DOUT2_RECEIVED 1
  renode_terminal_cmd help; run 1.5
  renode_terminal_cmd sdcard; run 1.0
} > "$TEST_OUT/commands.txt"
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}

has() { [[ "$1" == *"$2"* ]] && echo 1 || echo 0; }
pin() { echo $(( $(renode_value "$TEST_OUT/renode.log" "$1") )); }

boot=$(renode_lcd_text "$lcd" 500); main=$(renode_lcd_text "$lcd" 5400)
echo "LCD after 0.5 s:"; echo "$boot" | sed 's/^/  | /'
echo "LCD after 5.4 s:"; echo "$main" | sed 's/^/  | /'
msg=$(sed -n 's/^#define MIOS32_LCD_BOOT_MSG_LINE1 *"\(.*\)".*/\1/p' "$APP_DIR/src/mios32_config.h" | tr -d '\r')
check "boot message '$msg'" $([[ -n "$msg" ]] && has "$boot" "$msg" || echo 0)
check "main page: no .MID file on the card, no SD card error" $(( $(has "$main" "No .MID File") && ! $(has "$main" "SD Card") ))

# MIDI OUT1 without the SysEx messages of the terminal; running status is used
bytes=$(od -An -v -tx1 "$midi" 2>/dev/null | tr -s ' \n' ' ' | perl -pe 's/^ //; s/\bf0 (?:(?!f7)[0-9a-f]{2} )*f7\b ?//g; s/ $//')
echo "MIDI OUT1: ${bytes:-nothing}"
check "button 1: Note On and Off (90 30 7f 30 00) at MIDI OUT1" $(has "$bytes" "90 30 7f 30 00")
check "button 1: DOUT 1 on while pressed, off afterwards" $(( $(pin DOUT1_PRESSED) == 1 && $(pin DOUT1_RELEASED) == 0 ))
check "MIDI IN1: the received note 31 switches DOUT 2 on" $(( $(pin DOUT2_BEFORE) == 0 && $(pin DOUT2_RECEIVED) == 1 ))

t="$TEST_OUT/terminal.txt"
renode_terminal_out "$midi" > "$t"
check "terminal: 'help' answers with 'Welcome to $msg!'" $(grep -qxF "Welcome to $msg!" "$t" && echo 1 || echo 0)
check "terminal: the help page lists the commands, from 'system' to 'help'" \
  $(grep -q '^  system: ' "$t" && grep -q '^  help: *this page$' "$t" && echo 1 || echo 0)
check "SD card: default file DEFAULT.MIO created" $(grep -q ' DEFAULT\.MIO$' "$t" && echo 1 || echo 0)
critical=$(grep -cvx 0 "$TEST_OUT/sdcmd.txt")
check "SD card: never accessed with interrupts switched off ($(grep -c . "$TEST_OUT/sdcmd.txt") commands, $critical with interrupts off)" \
  $(( critical == 0 && $(grep -c . "$TEST_OUT/sdcmd.txt") > 100 ))
exit $fail
