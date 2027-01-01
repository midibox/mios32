#!/bin/bash
# Boots MIDIbox CV V2 on the virtual prototype (Renode, MBHP_CORE_STM32F4) with
# hwcfg/standard/MBCV_HW.CV2 and the patch banks 1..3 on the SD card, and checks:
#  - the boot message on the LCD, "Create Files" while the missing files are created
#    (DEFAULT.CV2 and bank 4 with 128 patches), main page afterwards
#  - the sound engine, which runs in a timer interrupt, never stops, and the SD card
#    is never accessed in a critical section. Otherwise no task is executed (MIDI, menu,
#    buttons, terminal) as long as the files are created
#  - a terminal command is answered while the files are created
#  - a received note switches the gate of CV1 (DOUT)
#  - the MIOS terminal answers "help" (sent like MIOS Studio as debug SysEx to MIDI
#    IN1); the precondition for an upload to a physical device by an AI assistant
#  - "sdcard": the files were created
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"
source "$CI_DIR/bin/cv_lib.sh"
RENODE_MIPS=80   # the files are created with low priority beside the sound engine

cv_build || exit $?
cv_sdcard 3 "$APP_DIR/hwcfg/standard/MBCV_HW.CV2" || exit 1

: > "$TEST_OUT/sdcmd.txt"
{ cv_start
  # critical sections of FreeRTOS (nesting counter) at each command of the SD card
  echo "cpu AddHook $(addr MIOS32_SDCARD_SendSDCCmd) \"f = open('$TEST_OUT/sdcmd.txt', 'a'); f.write('%d' % machine.SystemBus.ReadDoubleWord($(addr uxCriticalNesting)) + chr(10)); f.close()\""
  renode_trace "$elf" _Z28MBCV_FILE_CreateDefaultFilesv "$TEST_OUT/create.txt" || exit 1
  renode_trace "$elf" _Z22MBCV_FILE_B_PatchWritehhh "$TEST_OUT/patch.txt" || exit 1
  run 02.5; lcd LCD_START; run 01.2
  renode_trace "$elf" _Z18CV_TIMER_SE_Updatev "$TEST_OUT/engine.txt" || exit 1
  for i in 1 2 3 4 5 6 7; do run 00.35; lcd LCD_$i; done
  renode_terminal_cmd "set update_rate 5"; run 02.0
  gate GATE_BEFORE; midi 0x90 0x3c 0x7f; gate GATE_ON; midi 0x90 0x3c 0x00; gate GATE_OFF
  renode_terminal_cmd help; run 02.0
  renode_terminal_cmd sdcard; run 01.0; lcd LCD_MAIN
} > "$TEST_OUT/commands.txt"
cv_run || exit 1

boot=$(renode_lcd_text "$lcd" 500); main=$(lcd_text LCD_MAIN)
for i in 1 2 3 4 5 6 7; do create=$(lcd_text LCD_$i); [[ "$create" == *Create* ]] && break; done
for s in "booting:$boot" "creating the files:$create" "main page:$main"; do echo "LCD, ${s%%:*}:"; echo "${s#*:}" | sed 's/^/  | /'; done
msg=$(cv_boot_msg)
check "boot message '$msg'" $([[ -n "$msg" ]] && has "$boot" "$msg" || echo 0)
start=$(lcd_text LCD_START)
check "the menu encoder isn't moved by the start (next patch): '$(echo "$start" | head -1)'" $(( $(has "$start" "MENU") && ! $(has "$start" "Failed") ))
check "'Create Files' is displayed meanwhile" $(has "$create" "Create Files")
check "main page: DEFAULT, patch A001, CV1" $(has "$main" "DEFAULT  A001  [CV1]")

n=$(grep -c . "$TEST_OUT/patch.txt"); read -r first last <<< "$(awk 'NR == 1 { a = $1 } { b = $1 } END { print a, b }' "$TEST_OUT/patch.txt")"
echo "bank 4: $n patches written from $first to $last ms"
gap=$(awk 'p && $1 - p > m { m = $1 - p } { p = $1 } END { printf "%.1f", m }' "$TEST_OUT/engine.txt")
check "the sound engine never stops: max. $gap ms between two updates (normal: 0.4)" $(awk -v g="$gap" -v n="$n" 'BEGIN { print (n == 128 && g < 3) }')
critical=$(grep -cvx 0 "$TEST_OUT/sdcmd.txt")
check "SD card: never accessed in a critical section ($(grep -c . "$TEST_OUT/sdcmd.txt") commands, $critical in a critical section)" \
  $(( critical == 0 && $(grep -c . "$TEST_OUT/sdcmd.txt") > 100 ))

check "MIDI IN1: the received note switches the gate of CV1 on and off" \
  $(( $(pin GATE_BEFORE) == 0 && $(pin GATE_ON) == 1 && $(pin GATE_OFF) == 0 ))
t="$TEST_OUT/terminal.txt"
renode_terminal_out "$out1" > "$t"
check "terminal: a command sent while the files are created is answered" $(grep -q '^Update Rate set to 2500 Hz' "$t" && echo 1 || echo 0)
check "terminal: 'help' answers with 'Welcome to $msg!'" $(grep -qxF "Welcome to $msg!" "$t" && echo 1 || echo 0)
check "terminal: the help page lists the commands, from 'system' to 'help'" \
  $(grep -q '^  system: ' "$t" && grep -q '^  help: *this page$' "$t" && echo 1 || echo 0)
check "SD card: DEFAULT.CV2 and MBCV_B4.V2 created" $(grep -q ' DEFAULT\.CV2$' "$t" && grep -q ' 2100258 MBCV_B4\.V2$' "$t" && echo 1 || echo 0)
exit $fail
