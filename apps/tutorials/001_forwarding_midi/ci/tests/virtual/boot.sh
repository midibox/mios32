#!/bin/bash
# Boots the firmware on the virtual prototype (Renode, MBHP_CORE_STM32F4) and
# checks:
#  - FreeRTOS runs with the right tick rate (1000 xTickCount per second;
#    the scheduler starts after ~2.5 s: the USB and LCD initialisation wait,
#    no LCD is connected)
#  - a MIDI message at MIDI IN1 (UART0) toggles the status LED (PD12),
#    see APP_MIDI_NotifyPackage() in app.c
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
tick=0x$(arm-none-eabi-nm "$elf" | awk '$3 == "xTickCount" { print $1 }')

cat > "$TEST_OUT/commands.txt" <<CMDS
emulation RunFor "00:00:03"
echo "TICKS_START"
sysbus ReadDoubleWord $tick
emulation RunFor "00:00:01"
echo "TICKS_END"
sysbus ReadDoubleWord $tick
echo "LED_START"
sysbus ReadDoubleWord 0x40020C14
sysbus.usart2 WriteChar 0x90
sysbus.usart2 WriteChar 0x3c
sysbus.usart2 WriteChar 0x7f
emulation RunFor "00:00:00.1"
echo "LED_NOTE_ON"
sysbus ReadDoubleWord 0x40020C14
sysbus.usart2 WriteChar 0x80
sysbus.usart2 WriteChar 0x3c
sysbus.usart2 WriteChar 0x00
emulation RunFor "00:00:00.1"
echo "LED_NOTE_OFF"
sysbus ReadDoubleWord 0x40020C14
CMDS

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
led() { echo $(( ($(renode_value "$TEST_OUT/renode.log" "$1") >> 12) & 1 )); }

t0=$(( $(renode_value "$TEST_OUT/renode.log" TICKS_START) ))
ticks=$(( $(renode_value "$TEST_OUT/renode.log" TICKS_END) - t0 ))
check "FreeRTOS started within 3 s" $(( t0 > 0 ))
check "FreeRTOS tick rate: $ticks ticks in 1 s (expected: 999..1001)" $(( ticks >= 999 && ticks <= 1001 ))
check "status LED off after boot" $(( $(led LED_START) == 0 ))
check "status LED on after a Note On at MIDI IN1" $(( $(led LED_NOTE_ON) == 1 ))
check "status LED off after a Note Off at MIDI IN1" $(( $(led LED_NOTE_OFF) == 0 ))
exit $fail
