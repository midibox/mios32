#!/bin/bash
# Boots MIDIbox SEQ V4 Lite on the virtual prototype (Renode, MBHP_CORE_STM32F4,
# with an empty FAT16 SD card) and checks:
#  - the SRIO chain is scanned (16 SRs, about one scan per ms)
#  - the MIOS terminal answers: "help" (sent like MIOS Studio as debug SysEx
#    to MIDI IN1) prints the help page at MIDI OUT1
#  - the empty SD card is formatted automatically (V4 Lite only, see
#    SEQ_TASK_Period1S() of ../midibox_seq_v4): the session DEF_V4L is created
#    before the buttons are pressed (in Renode from 6.4 s to 9.4 s, the UI
#    doesn't react meanwhile)
#  - the session contains the quick selections (track length and loop) of
#    MIDIbox SEQ V4, which can open the session as well (SEQ-TODO-7)
#  - the default pattern is empty (V4 Lite tracks start in Combined mode
#    without gates): GP1, GP5, GP9 and GP13 set the steps 1, 5, 9 and 13 of
#    G1T1, the GP LEDs show them
#  - the PLAY button starts the sequencer: the PLAY LED is lit, MIDI Start
#    and MIDI clock at 140 BPM (default) at MIDI OUT1 (UART0)
#  - 16 steps play 4 notes: C-3 (velocity 100) on steps 1, 5, 9 and 13
# V4 Lite has no LCD: buttons and LEDs are an 8x8 matrix (seq_blm8x8.c),
# rows selected by DOUT SR1, buttons at DIN SR1, LEDs at DOUT SR2. Without
# MBSEQ_HW.V4L on the SD card, PLAY (SR5 pin 7 in core/seq_hwcfg.c) is the
# matrix button row 4, column 0 (pin 32, the pins of SR5..8 are mirrored, see
# APP_SEQ_BLM8X8_NotifyToggle() and SEQ_LED_PinSet() of ../midibox_seq_v4),
# GP1..8 are row 2, columns 0..7, GP9..16 row 6, columns 7..0.
# The LED state is read from seq_blm8x8_led_row[0][] (one byte per row).
# The notes go to the track's default port (not emulated), so they are taken
# from the calls of SEQ_MIDI_OUT_Send() (modules/sequencer/seq_midi_out.c):
# r0 = port, r1 = MIDI package, r2 = event type, r3 = timestamp (sequencer
# ticks, 384 per quarter note: a step is 96).
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
leds=0x$(arm-none-eabi-nm "$elf" | awk '$3 == "seq_blm8x8_led_row" { print $1 }')
[[ "$leds" != "0x" ]] || { echo "seq_blm8x8_led_row not found in $elf"; exit 1; }
midi="$TEST_OUT/midi_out1.bin"
events="$TEST_OUT/seq_midi_out_send.txt"
session="$TEST_OUT/seq_file_store_session_name.txt"
play=32 # matrix button and LED: row 4, column 0
gp="16 20 55 51" # GP1, GP5, GP9, GP13

{ renode_trace "$elf" SEQ_MIDI_OUT_Send "$events" || exit 1
  renode_trace "$elf" SEQ_FILE_StoreSessionName "$session" || exit 1
  cat <<CMDS
sysbus.usart2 CreateFileBackend @$midi true
sysbus.spi2.srio Matrix 1 1
emulation RunFor "00:00:03"
echo "SCANS_START"
sysbus.spi2.srio Scans
emulation RunFor "00:00:01"
echo "SCANS_END"
sysbus.spi2.srio Scans
echo "SCAN_LENGTH"
sysbus.spi2.srio ScanLength
echo "LEDS_READY"
sysbus ReadBytes $leds 8
$(renode_terminal_cmd help)
emulation RunFor "00:00:07"
$(renode_terminal_cmd "read /SESSIONS/DEF_V4L/MBSEQ_C.V4" | awk '/WriteChar/ && ++n == 8 { sub(/0x00/, "0x01") } { print }') # type 0x01: file browser of MIOS Studio
emulation RunFor "00:00:03"
$(for b in $gp; do printf 'sysbus.spi2.srio MatrixPress %d\nemulation RunFor "00:00:00.05"\nsysbus.spi2.srio MatrixRelease %d\nemulation RunFor "00:00:00.05"\n' $b $b; done)
echo "LEDS_GP"
sysbus ReadBytes $leds 8
sysbus.spi2.srio MatrixPress $play
emulation RunFor "00:00:00.05"
sysbus.spi2.srio MatrixRelease $play
emulation RunFor "00:00:01.75"
echo "LEDS_PLAY"
sysbus ReadBytes $leds 8
CMDS
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
led() { # <log marker>: PLAY LED (0/1)
  local b=($(renode_bytes "$TEST_OUT/renode.log" "$1"))
  echo $(( (${b[$((play >> 3))]:-0} >> (play & 7)) & 1 ))
}

num() { # <log marker>: the number (hex) that Renode printed after it
  local v=$(renode_value "$TEST_OUT/renode.log" "$1" | tr -dc '0-9a-fA-Fx')
  echo $(( ${v:-0} ))
}
scans=$(( $(num SCANS_END) - $(num SCANS_START) ))
len=$(num SCAN_LENGTH)
check "SRIO: 16 SRs scanned (got: $len)" $(( len == 16 ))
check "SRIO: $scans scans in 1 s (one per ms, expected 990..1010)" $(( scans >= 990 && scans <= 1010 ))

ready=($(renode_bytes "$TEST_OUT/renode.log" LEDS_READY))
steps=($(renode_bytes "$TEST_OUT/renode.log" LEDS_GP))
echo "LED rows after 4 s:            ${ready[*]}"
echo "LED rows after GP1/5/9/13:     ${steps[*]}"
echo "LED rows after PLAY:           $(renode_bytes "$TEST_OUT/renode.log" LEDS_PLAY)"
# GP LEDs: GP1..8 in row 2 (bit 0 = GP1), GP9..16 in row 6 (mirrored: bit 7 = GP9)
check "GP LEDs off after 4 s (rows 2/6: ${ready[2]:-?} ${ready[6]:-?})" $(( ${ready[2]:-1} == 0 && ${ready[6]:-1} == 0 ))
check "GP1, GP5, GP9, GP13 set 4 steps: their LEDs are on (rows 2/6: ${steps[2]:-?} ${steps[6]:-?}, expected 0x11 0x88)" \
  $(( ${steps[2]:-0} == 0x11 && ${steps[6]:-0} == 0x88 ))
check "PLAY LED off before PLAY" $(( $(led LEDS_GP) == 0 ))
check "PLAY LED on after PLAY" $(led LEDS_PLAY)

# terminal: the answer to "help" (debug SysEx strings at MIDI OUT1)
renode_terminal_out "$midi" > "$TEST_OUT/terminal.txt"
echo "Terminal output of 'help' ($(grep -c . "$TEST_OUT/terminal.txt") lines):"
sed -n '1,3p;$p' "$TEST_OUT/terminal.txt" | sed 's/^/  | /'
check "terminal: 'help' answers with 'Welcome to MIDIbox SEQ V4L'" $(grep -q '^Welcome to MIDIbox SEQ V4L' "$TEST_OUT/terminal.txt" && echo 1 || echo 0)
check "terminal: the help page lists the commands, from 'system' to 'help'" \
  $(grep -q '^  system: ' "$TEST_OUT/terminal.txt" && grep -q '^  help: *this page' "$TEST_OUT/terminal.txt" && echo 1 || echo 0)
# auto-format: the session is stored (virtual time in ms) before the file is read at 11 s
stored=$(awk 'NR == 1 { printf "%d", $1 }' "$session")
check "SD card: initial session created by the auto-format before the buttons are pressed (after ${stored:-?} ms, expected < 11000)" \
  $(( ${stored:-99999} < 11000 ))

# answers of the file browser (type 0x41): "r<address> <32 bytes as hex>"
quicksel=$(python3 - "$midi" <<'P'
import re, sys
d = open(sys.argv[1], "rb").read()
f = b"".join(bytes.fromhex(m.group(1).decode()) for m in
             re.finditer(rb"\xf0\x00\x00\x7e\x32.\x0d\x41r[0-9A-F]{8} ([0-9A-F]+)", d, re.S))
print("\n".join(l for l in f.decode("latin1").splitlines() if l.startswith("QuickSel")))
P
)
echo "$quicksel" | sed 's/^/  | /'
check "SD card: the session contains the quick selections of MIDIbox SEQ V4" \
  $([[ "$quicksel" == "QuickSelLength 4 8 16 24 32 64 128 256
QuickSelLoopLength 4 8 12 16 16 32 32 32
QuickSelLoopLoop 1 5 9 13 1 1 17 25" ]] && echo 1 || echo 0)

# MIDI OUT1 without the SysEx messages of the terminal
bytes=$(od -An -v -tx1 "$midi" 2>/dev/null | tr -s ' \n' ' ' | sed 's/^ //' | perl -pe 's/\bf0 (?:(?!f7)[0-9a-f]{2} )*f7\b ?//g')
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
