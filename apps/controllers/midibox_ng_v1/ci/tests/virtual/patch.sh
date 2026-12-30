#!/bin/bash
# Loads a patch from the SD card on the virtual prototype (Renode,
# MBHP_CORE_STM32F4) and checks the main functions of MIDIbox NG. The patch is
# ci/config/TEST.NGC (events), TEST.NGL (labels) and TEST.NGR (script):
#  - terminal command "load TEST": no error messages, the script is started
#    (section 0 prints a message on the LCD)
#  - rotary encoder at DIN SR2: 4 edges clockwise send CC#16 up to 4, the LCD
#    shows the value with the label of TEST.NGL
#  - button 1 (toggle mode): CC#20 changes from 127 to 0 with the second press,
#    LED 1 follows (fwd_id)
#  - button 2 runs section 1 of the script: note on, delay of 100 ms, note off,
#    LED 5 is switched on after the delay
#  - a received CC#30 switches LED 9 on and off
#  - terminal command "lcd" with a single "@" in the text (V1.037 and older
#    stopped here in an endless loop), afterwards "help" is answered
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
lcd="$TEST_OUT/lcd.txt"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$CI_DIR"/config/TEST.NG[CLR] || exit 1

run() { echo "emulation RunFor \"00:00:0$1\""; }
mark() { echo "echo \"$1\""; echo "sysbus.spi2.srio DoutPin $2"; }     # LED state
press() { echo "sysbus.spi2.srio Press $1"; run 0.05; echo "sysbus.spi2.srio Release $1"; }
cc() { for b in 0xb0 $1 $2; do echo "sysbus.usart2 WriteChar $b"; done; run 0.05; }

# TIM4: see boot.sh
{ renode_lcd_trace "$elf" "$lcd" || exit 1
  renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 4.0
  renode_terminal_cmd "load TEST"
  run 1.0
  # encoder: pins D0 and D1 of SR2, 10 ms per edge
  for step in "Press 9" "Press 8" "Release 9" "Release 8"; do echo "sysbus.spi2.srio $step"; run 0.01; done
  run 0.09
  press 0; run 0.05; mark LED1_FIRST 0
  press 0; run 0.05; mark LED1_SECOND 0
  press 1; run 0.02; mark LED5_DELAY 4
  run 0.2; mark LED5_AFTER 4
  cc 0x1e 0x7f; mark LED9_ON 8
  cc 0x1e 0x00; mark LED9_OFF 8
  renode_terminal_cmd "lcd @(1:25:2)a@b@@c"
  run 0.2
  renode_terminal_cmd "help"
  run 1.0
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
has() { [[ "$1" == *"$2"* ]] && echo 1 || echo 0; }
led() { echo $(( $(renode_value "$TEST_OUT/renode.log" "$1") )); }

t="$TEST_OUT/terminal.txt"
renode_terminal_out "$midi" > "$t"
echo "Terminal output of 'load TEST':"; sed 's/^/  | /' "$t"
display=$(renode_lcd_text "$lcd" 99999)
echo "LCD at the end:"; echo "$display" | sed 's/^/  | /'
bytes=$(od -An -v -tx1 "$midi" 2>/dev/null | tr -s ' \n' ' ' | perl -pe 's/^ //; s/\bf0 (?:(?!f7)[0-9a-f]{2} )*f7\b ?//g; s/ $//')
echo "MIDI OUT1: ${bytes:-nothing}"

check "patch TEST loaded from the SD card" $(grep -q "^Patch 'TEST' loaded" "$t" && echo 1 || echo 0)
check "no errors or warnings in the .NGC, .NGL and .NGR file" $(grep -q -E 'ERROR|WARNING' "$t" && echo 0 || echo 1)
check "script: section 0 executed after loading ('Script started' on the LCD)" $(has "$display" "Script started")
check "encoder: 4 edges send CC#16 up to 4 (b0 10 ... 10 04) at MIDI OUT1" \
  $([[ "$bytes" =~ b0\ 10\ .*10\ 04 ]] && echo 1 || echo 0)
check "encoder: value and label on the LCD ('Enc   4')" $(has "$display" "Enc   4")
check "button 1 (toggle): CC#20 127, then 0 (b1 14 7f 14 00)" $(has "$bytes" "b1 14 7f 14 00")
check "button 1: LED 1 on after the first, off after the second press" $(( $(led LED1_FIRST) == 1 && $(led LED1_SECOND) == 0 ))
check "button 2: the script sends a note (92 3c 64 3c 00)" $(has "$bytes" "92 3c 64 3c 00")
check "button 2: LED 5 is switched on after the script delay of 100 ms" $(( $(led LED5_DELAY) == 0 && $(led LED5_AFTER) == 1 ))
check "MIDI IN1: received CC#30 switches LED 9 on and off" $(( $(led LED9_ON) == 1 && $(led LED9_OFF) == 0 ))
check "LCD text with '@' is printed ('a@b@c')" $(has "$display" "a@b@c")
check "terminal: 'help' is answered afterwards" $(grep -q 'this page' "$t" && echo 1 || echo 0)
exit $fail
