#!/bin/bash
# Boots MIDIbox CV V2 on the virtual prototype (Renode, MBHP_CORE_STM32F4) with
# hwcfg/standard/MBCV_HW.CV2 and the patch banks 1..3 on the SD card (bank 3 with
# 120 of 128 patches, as if it had been switched off meanwhile), and checks:
#  - the boot message on the LCD, "Create Files" while the missing files are created
#    (DEFAULT.CV2 and bank 4 with 128 patches), main page afterwards
#  - the sound engine, which runs in a timer interrupt, never stops, and the SD card
#    is never accessed in a critical section. Otherwise no task is executed (MIDI, menu,
#    buttons, terminal) as long as the files are created
#  - a terminal command is answered while the files are created
#  - settings which are changed meanwhile don't get into the patches of the new bank,
#    and a patch can't be stored meanwhile (CV-TODO-4)
#  - bank 3 is completed, the existing patches aren't changed (CV-TODO-5)
#  - a received note switches the gate of CV1 (DOUT)
#  - the MIOS terminal answers "help" (sent like MIOS Studio as debug SysEx to MIDI
#    IN1); the precondition for an upload to a physical device by an AI assistant
#  - "sdcard": the files were created
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"
source "$CI_DIR/bin/cv_lib.sh"
RENODE_MIPS=80   # the files are created with low priority beside the sound engine

cv_build || exit $?
cv_sdcard 3 cut=3:120 "$APP_DIR/hwcfg/standard/MBCV_HW.CV2" || exit 1

: > "$TEST_OUT/sdcmd.txt"
{ cv_start
  # critical sections of FreeRTOS (nesting counter) at each command of the SD card
  echo "cpu AddHook $(addr MIOS32_SDCARD_SendSDCCmd) \"f = open('$TEST_OUT/sdcmd.txt', 'a'); f.write('%d' % machine.SystemBus.ReadDoubleWord($(addr uxCriticalNesting)) + chr(10)); f.close()\""
  renode_trace "$elf" _Z28MBCV_FILE_CreateDefaultFilesv "$TEST_OUT/create.txt" || exit 1
  renode_trace "$elf" _Z22MBCV_FILE_B_PatchWritehhh "$TEST_OUT/patch.txt" || exit 1
  renode_trace "$elf" _Z21MBCV_FILE_B_PatchCopyhhhh "$TEST_OUT/patch.txt" || exit 1
  renode_trace "$elf" MBCV_PATCH_Store "$TEST_OUT/store.txt" || exit 1
  run 02.5; lcd LCD_START; run 01.2
  renode_trace "$elf" _Z18CV_TIMER_SE_Updatev "$TEST_OUT/engine.txt" || exit 1
  for i in 1 2 3 4 5 6 7; do run 00.35; lcd LCD_$i; done
  nrpn 0x0010 5; nrpn 0x3c23 $(( 3*128 ))   # CV1: MIDI channel 5, store it as patch D001
  renode_terminal_cmd "set update_rate 5"; run 02.0
  # the files have been created: no traces anymore, they make the emulation slow
  echo "cpu RemoveHooksAt $(addr _Z18CV_TIMER_SE_Updatev)"; echo "cpu RemoveHooksAt $(addr MIOS32_SDCARD_SendSDCCmd)"
  nrpn 0x3c22 0; run 00.2                   # patch A001: MIDI channel 1
  gate GATE_BEFORE; midi 0x90 0x3c 0x7f; gate GATE_ON; midi 0x90 0x3c 0x00; gate GATE_OFF
  renode_terminal_cmd help; run 02.0
  renode_terminal_cmd sdcard; run 01.0; lcd LCD_MAIN
  for p in C001 C128 D001 D128; do   # MIDI channel of CV1: 5 for C001 (see ci/bin/sdcard.py), 1 for the new patches
    bank=2; [[ $p == D* ]] && bank=3
    nrpn 0x3c22 $(( bank*128 + 10#${p:1} - 1 )); run 00.2; lcd LCD_$p
    midi 0x90 0x3c 0x7f; gate GATE1_$p; midi 0x90 0x3c 0x00
    midi 0x94 0x3c 0x7f; gate GATE5_$p; midi 0x94 0x3c 0x00
  done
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
echo "bank 3 and 4: $n patches written from $first to $last ms"
store=$(awk 'NR == 1 { printf "%d", $1 }' "$TEST_OUT/store.txt")
check "a patch is stored while the files are created (at ${store:-?} ms)" $(awk -v s="${store:-0}" -v a="$first" -v b="$last" 'BEGIN { print (s > a && s < b) }')
patch() { echo $(( $(has "$(lcd_text LCD_$1)" $1) && $(pin GATE1_$1) == $2 && $(pin GATE5_$1) == $3 )); }
check "patch C001 of the incomplete bank: not changed (CV1: MIDI channel 5)" $(patch C001 0 1)
check "patch C128: added, default settings (CV1: MIDI channel 1)" $(patch C128 1 0)
for p in D001 D128; do
  check "patch $p: default settings (CV1: MIDI channel 1), not the ones changed meanwhile" $(patch $p 1 0)
done
gap=$(awk 'p && $1 - p > m { m = $1 - p } { p = $1 } END { printf "%.1f", m }' "$TEST_OUT/engine.txt")
check "the sound engine never stops: max. $gap ms between two updates (normal: 0.4)" $(awk -v g="$gap" -v n="$n" 'BEGIN { print (n == 136 && g < 3) }')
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
check "SD card: MBCV_B3.V2 is complete" $(grep -q ' 2100258 MBCV_B3\.V2$' "$t" && echo 1 || echo 0)
check "SD card: DEFAULT.CV2 and MBCV_B4.V2 created" $(grep -q ' DEFAULT\.CV2$' "$t" && grep -q ' 2100258 MBCV_B4\.V2$' "$t" && echo 1 || echo 0)
exit $fail
