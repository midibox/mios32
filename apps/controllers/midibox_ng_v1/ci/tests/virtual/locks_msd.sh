#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that the SD card is
# still accessible if USB mass storage is enabled ("msd on") in the middle of an
# access to the SD card (NG-TODO-11): the lock of the port J16 has to be released
# by the interrupted task. MBHP_CORE_STM32F4 doesn't support USB mass storage, it's
# disabled again immediately, but the locks are the same for all cores.
#  - the SD card is checked each second. The line end of "msd on" is received during
#    such a check: the command has to interrupt it, otherwise the test checks nothing
#  - "sdcard" and "help" are answered afterwards
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"; t="$TEST_OUT/terminal.txt"; log="$TEST_OUT/events.txt"
arm-none-eabi-nm "$elf" > "$TEST_OUT/nm.txt"
addr() { # <symbol> [<offset>]
  local a; a=$(awk -v s="$1" '$3 == s { print $1; exit }' "$TEST_OUT/nm.txt")
  [[ -n "$a" ]] || { echo "$1 not found in $elf" >&2; exit 1; }
  printf '0x%08x' $(( 16#$a + ${2:-0} ))
}
run() { echo "emulation RunFor \"00:00:0$1\""; }
now="machine.LocalTimeSource.ElapsedVirtualTime.TotalMilliseconds"
delay=0x080f0000; busy=0x1000fff0   # unused flash and CCM RAM (behind the data of the application)

[[ $(addr __ram_end_ccm) < $busy ]] || { echo "CCM RAM is used up to $(addr __ram_end_ccm), change \$busy"; exit 1; }

# TIM4: see boot.sh
: > "$log"
{ renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 4.0
  renode_terminal_cmd "msd on" | grep WriteChar | sed '$d' | sed '$d' | while read -r c; do echo "$c"; run 0.001; done
  # the emulated SD card answers at once, a real one needs some time: the next SD command starts
  # with a delay of about 10 ms (r3 tells that it's done), and the line end is received meanwhile
  i=0
  for op in 0xf64f 0x73ff 0x3b01 0xd1fd 0xf645 0x235a 0xf8df 0xf000; do  # movw r3, #65535; loop: subs r3, #1;
    printf 'sysbus WriteWord 0x%08x %s\n' $(( delay + i )) $op            # bne loop; movw r3, #0x5a5a; ldr pc, =<function>
    i=$(( i + 2 ))
  done
  echo "sysbus WriteDoubleWord $(printf '0x%08x' $(( delay + 16 ))) $(addr MIOS32_SDCARD_SendSDCCmd 1)"
  echo "sysbus WriteByte $busy 0"
  # $busy: 0 = before the delay, 1 = delay, 2 = done
  echo "cpu AddHook $(addr MIOS32_SDCARD_SendSDCCmd) \"from Antmicro.Renode.Peripherals.CPU import RegisterValue as R; b = machine.SystemBus; n = min(b.ReadByte($busy) + 1, 2); first = n == 1; b.WriteByte($busy, n); u = machine['sysbus.usart2'] if first else None; u.WriteChar(0x0a) if first else None; u.WriteChar(0xf7) if first else None; self.PC = R.Create($delay, 32) if first else self.PC\""
  echo "cpu AddHook $(addr TASK_MSD_EnableSet) \"f = open('$log', 'a'); f.write('%.0f %d' % ($now, machine.SystemBus.ReadByte($busy)) + chr(10)); f.close()\""
  run 3.5
  for c in sdcard help; do
    echo "sysbus.usart2 WriteChar 0xf7"   # see etc/renode/README.md
    renode_terminal_cmd "$c"
    run 1.0
  done
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
renode_terminal_out "$midi" > "$t"
check "'msd on' interrupts an access to the SD card" $(grep -q '^[0-9]* 1$' "$log" && echo 1 || echo 0)
check "'sdcard' is answered afterwards: DEFAULT.NGC in the directory" $(grep -q '^\[.......\] .*DEFAULT\.NGC$' "$t" && echo 1 || echo 0)
check "terminal still alive: 'help' is answered" $(grep -q 'this page' "$t" && echo 1 || echo 0)
exit $fail
