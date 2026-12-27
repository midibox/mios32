#!/bin/bash
# Boots MIDIbox SEQ V4 on the virtual prototype (Renode, MBHP_CORE_STM32F4,
# with an empty FAT16 SD card) and checks:
#  - the boot message on the LCD
#  - the SD card is mounted (no "SD Card Error") and the edit page is shown
#  - the MIOS terminal answers: "help" (sent like MIOS Studio as debug SysEx
#    to MIDI IN1) prints the help page at MIDI OUT1; the precondition for an
#    upload to a physical device by an AI assistant
#  - the terminal command "network" (handled by modules/uip_task_standard)
#    prints its info and releases the MIDI OUT mutex: otherwise the sequencer
#    and the button task are blocked, and the PLAY checks below fail
#  - the PLAY button (default: DIN SR1 pin 6, see core/seq_hwcfg.c) starts
#    the sequencer: MIDI Start and MIDI clock at 140 BPM (default) at
#    MIDI OUT1 (UART0)
#  - 16 steps of the default pattern play 4 notes: G1T1 has C-3 (velocity
#    100) on steps 1, 5, 9 and 13
# The LCD text is read from the buffer of core/seq_lcd.c. The notes go to the
# track's default port (USB0, not emulated), so they are taken from the
# calls of SEQ_MIDI_OUT_Send() (modules/sequencer/seq_midi_out.c), which
# get every event of the sequencer: r0 = port, r1 = MIDI package, r2 = event
# type, r3 = timestamp (sequencer ticks, 384 per quarter note: a step is 96).
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
lcd=0x$(arm-none-eabi-nm -l "$elf" | awk '$3 == "lcd_buffer" && $4 ~ /seq_lcd\.c/ { print $1 }')
[[ "$lcd" != "0x" ]] || { echo "lcd_buffer of seq_lcd.c not found in $elf"; exit 1; }
midi="$TEST_OUT/midi_out1.bin"
events="$TEST_OUT/seq_midi_out_send.txt"

{ renode_trace "$elf" SEQ_MIDI_OUT_Send "$events" || exit 1
  cat <<CMDS
sysbus.usart2 CreateFileBackend @$midi true
emulation RunFor "00:00:01.5"
echo "LCD_BOOT"
sysbus ReadBytes $lcd 160
emulation RunFor "00:00:02.5"
echo "LCD_READY"
sysbus ReadBytes $lcd 160
$(renode_terminal_cmd help)
emulation RunFor "00:00:02.5"
$(renode_terminal_cmd network)
emulation RunFor "00:00:01.5"
sysbus.spi2.srio Press 6
emulation RunFor "00:00:00.05"
sysbus.spi2.srio Release 6
emulation RunFor "00:00:01.75"
CMDS
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
has() { [[ "$1" == *"$2"* ]] && echo 1 || echo 0; }

boot=$(renode_text "$TEST_OUT/renode.log" LCD_BOOT 80)
ready=$(renode_text "$TEST_OUT/renode.log" LCD_READY 80)
echo "LCD after 1.5 s:"; echo "$boot" | sed 's/^/  | /'
echo "LCD after 4 s:";   echo "$ready" | sed 's/^/  | /'
check "boot message 'MIDIbox SEQ V4' after 1.5 s" $(has "$boot" "MIDIbox SEQ V4")
check "no SD card error after 4 s" $(( $(has "$ready" "SD Card") == 0 ))
check "edit page of G1T1 after 4 s" $(has "$ready" "G1T1")

# terminal: the answer to "help" (debug SysEx strings at MIDI OUT1)
renode_terminal_out "$midi" > "$TEST_OUT/terminal.txt"
echo "Terminal output of 'help' and 'network' ($(grep -c . "$TEST_OUT/terminal.txt") lines):"
sed -n '1,3p;/^  help: /p' "$TEST_OUT/terminal.txt" | sed 's/^/  | /'
check "terminal: 'help' answers with 'Welcome to MIDIbox SEQ V4'" $(grep -q '^Welcome to MIDIbox SEQ V4' "$TEST_OUT/terminal.txt" && echo 1 || echo 0)
check "terminal: the help page lists the commands, from 'system' to 'help'" \
  $(grep -q '^  system: ' "$TEST_OUT/terminal.txt" && grep -q '^  help: *this page$' "$TEST_OUT/terminal.txt" && echo 1 || echo 0)
check "terminal: 'network' prints the network info (PLAY must still work after it)" \
  $(grep -q '^DHCP: ' "$TEST_OUT/terminal.txt" && grep -q '^UDP Monitor: ' "$TEST_OUT/terminal.txt" && echo 1 || echo 0)

# MIDI OUT1 without the SysEx messages of the terminal
bytes=$(od -An -v -tx1 "$midi" 2>/dev/null | xargs | perl -pe 's/\bf0 (?:(?!f7)[0-9a-f]{2} )*f7\b ?//g')
first=${bytes%% *}
clocks=$(echo "$bytes" | tr ' ' '\n' | grep -c '^f8$')
check "PLAY: MIDI Start (FA) is the first byte at MIDI OUT1 (got: ${first:-nothing})" $(( $([[ "$first" == "fa" ]] && echo 1 || echo 0) ))
# 140 BPM * 24 ppqn = 56 clocks/s; the first clock comes with the start, the
# window is 1.8 s (press + 1.75 s): 1 + 1.8 * 56 = 101.8
check "PLAY: $clocks MIDI clocks in 1.8 s (140 BPM, expected 100..103)" $(( clocks >= 100 && clocks <= 103 ))

# Note On events (event type 3 = On, 5 = OnOff) with velocity > 0, per step
notes=$(perl -lane '
  my ($port, $pkg, $type, $ts) = (hex($F[1]) & 0xff, hex($F[2]), hex($F[3]), hex($F[4]));
  my ($status, $note, $vel) = (($pkg >> 8) & 0xff, ($pkg >> 16) & 0xff, ($pkg >> 24) & 0xff);
  next unless ($type == 3 || $type == 5) && ($status & 0xf0) == 0x90 && $vel > 0;
  printf "step%d:%02x:%d ", int($ts / 96) + 1, $note, $vel;' "$events" | xargs)
played=$(echo "$notes" | tr ' ' '\n' | awk -F'[p:]' '$2 <= 16' | xargs)
last=$(perl -lane 'print int(hex($F[4]) / 96) + 1' "$events" | sort -n | tail -1)
echo "Note On events (step:note:velocity): ${notes:-none}"
check "16 steps played (last step: ${last:-none})" $(( ${last:-0} >= 16 ))
check "4 notes in 16 steps: C-3 (3c), velocity 100 on steps 1, 5, 9, 13 (got: ${played:-none})" \
  $([[ "$played" == "step1:3c:100 step5:3c:100 step9:3c:100 step13:3c:100" ]] && echo 1 || echo 0)
exit $fail
