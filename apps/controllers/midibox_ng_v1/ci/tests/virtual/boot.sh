#!/bin/bash
# Boots MIDIbox NG on the virtual prototype (Renode, MBHP_CORE_STM32F4, with an
# empty FAT16 SD card) and checks:
#  - the boot message on the LCD
#  - the SD card is mounted and the default files are created (terminal
#    command "sdcard")
#  - the MIOS terminal answers: "help" (sent like MIOS Studio as debug SysEx to
#    MIDI IN1) prints the help page at MIDI OUT1; the precondition for an
#    upload to a physical device by an AI assistant
#  - "system" shows the event pool with the items of the default configuration
#  - default configuration (MBNG_EVENT_Init() and MBNG_PATCH_Init(), the same
#    events as in cfg/default/default.ngc): button 1 sends Note On/Off C-2
#    (0x24) at MIDI OUT1, switches LED 1 and is shown on the LCD; a received
#    note C#2 (0x25) switches LED 2
# The LCD content is recorded from the calls of MIOS32_LCD_* (no LCD in the
# emulation).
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

# TIM4 (0x40000800) clocks the WS2812 LEDs with 800 kHz, all the time: this makes
# the emulation about 10 times slower. It's stopped, the LEDs aren't tested
{ renode_lcd_trace "$elf" "$lcd" || exit 1
  renode_j10_open
  # critical sections of FreeRTOS (nesting counter) at each command of the SD card
  echo "cpu AddHook $(addr MIOS32_SDCARD_SendSDCCmd) \"f = open('$TEST_OUT/sdcmd.txt', 'a'); f.write('%d' % machine.SystemBus.ReadDoubleWord($(addr uxCriticalNesting)) + chr(10)); f.close()\""
  cat <<CMDS
sysbus.usart2 CreateFileBackend @$midi true
emulation RunFor "00:00:00.5"
sysbus WriteDoubleWord 0x40000800 0
emulation RunFor "00:00:04"
sysbus.spi2.srio Press 0
emulation RunFor "00:00:00.1"
echo "LED1_PRESSED"
sysbus.spi2.srio DoutPin 0
sysbus.spi2.srio Release 0
emulation RunFor "00:00:00.1"
echo "LED1_RELEASED"
sysbus.spi2.srio DoutPin 0
echo "LED2_BEFORE"
sysbus.spi2.srio DoutPin 1
sysbus.usart2 WriteChar 0x90
sysbus.usart2 WriteChar 0x25
sysbus.usart2 WriteChar 0x7f
emulation RunFor "00:00:00.1"
echo "LED2_RECEIVED"
sysbus.spi2.srio DoutPin 1
$(renode_terminal_cmd help)
emulation RunFor "00:00:02.5"
$(renode_terminal_cmd system)
emulation RunFor "00:00:00.5"
$(renode_terminal_cmd sdcard)
emulation RunFor "00:00:01.5"
CMDS
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
has() { [[ "$1" == *"$2"* ]] && echo 1 || echo 0; }
led() { echo $(( $(renode_value "$TEST_OUT/renode.log" "$1") )); }

boot=$(renode_lcd_text "$lcd" 1000)
button=$(renode_lcd_text "$lcd" 4600)
echo "LCD after 1 s:";                   echo "$boot" | sed 's/^/  | /'
echo "LCD while button 1 is pressed:";   echo "$button" | sed 's/^/  | /'
check "boot message 'MIDIbox NG' after 1 s" $(has "$boot" "MIDIbox NG V")
check "no SD card error on the LCD" $(( $(has "$button" "SD Card") == 0 ))

# MIDI OUT1 without the SysEx messages of the terminal; running status is used
bytes=$(od -An -v -tx1 "$midi" 2>/dev/null | tr -s ' \n' ' ' | perl -pe 's/^ //; s/\bf0 (?:(?!f7)[0-9a-f]{2} )*f7\b ?//g; s/ $//')
echo "MIDI OUT1: ${bytes:-nothing}"
check "button 1: Note On and Off C-2 (90 24 7f 24 00) at MIDI OUT1" $(has "$bytes" "90 24 7f 24 00")
check "button 1: shown on the LCD ('Button #  1 127')" $(has "$button" "Button #  1 127")
check "button 1: LED 1 on while pressed, off afterwards" $(( $(led LED1_PRESSED) == 1 && $(led LED1_RELEASED) == 0 ))
check "MIDI IN1: received note C#2 switches LED 2 on" $(( $(led LED2_BEFORE) == 0 && $(led LED2_RECEIVED) == 1 ))

t="$TEST_OUT/terminal.txt"
renode_terminal_out "$midi" > "$t"
echo "Terminal output ($(grep -c . "$t") lines), excerpt:"
grep -E '^Welcome|^  system: |^  help: |^Application|^Event Pool|DEFAULT\.' "$t" | sed 's/^/  | /'
check "terminal: 'help' answers with 'Welcome to MIDIbox NG'" $(grep -q '^Welcome to MIDIbox NG' "$t" && echo 1 || echo 0)
check "terminal: the help page lists the commands, from 'system' to 'help'" \
  $(grep -q '^  system: ' "$t" && grep -q '^  help: *this page$' "$t" && echo 1 || echo 0)
items=$(sed -n 's/^Event Pool Number of Items: //p' "$t")
check "terminal: 'system' shows the event pool of the default configuration (${items:-0} items)" $(( ${items:-0} > 100 ))
missing=""
for ext in NGC NGL NGS NGK; do grep -q " DEFAULT\.$ext\$" "$t" || missing="$missing DEFAULT.$ext"; done
check "SD card: default files .NGC .NGL .NGS .NGK created (missing:${missing:- none})" $([[ -z "$missing" ]] && echo 1 || echo 0)
critical=$(grep -cvx 0 "$TEST_OUT/sdcmd.txt")
check "SD card: never accessed with interrupts switched off ($(grep -c . "$TEST_OUT/sdcmd.txt") commands, $critical with interrupts off)" \
  $(( critical == 0 && $(grep -c . "$TEST_OUT/sdcmd.txt") > 100 ))
exit $fail
