#!/bin/bash
# Checks the terminal command "backup" on the virtual prototype (Renode,
# MBHP_CORE_STM32F4): it writes all files of the SD card into a .tar file, and
# needs the most stack of all terminal commands (TASK_MIDI_Hooks):
#  - the files are archived
#  - the terminal still answers ("help")
#  - at least 200 bytes of the smallest configured stack (1400 bytes on
#    MBHP_CORE_LPC17 and MBHP_CORE_STM32) would be left
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
cmd() { # <command> <time>. F7: see etc/renode/README.md
  echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; echo "emulation RunFor \"00:00:$2\""
}
{ echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/midi.bin true"
  echo 'emulation RunFor "00:00:11"'     # the empty SD card is formatted first, see boot.sh
  cmd "backup" 08
  cmd "ai stack" 00.3
  cmd "help" 00.5
} > "$TEST_OUT/commands.txt"
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
renode_terminal_out "$TEST_OUT/midi.bin" > "$TEST_OUT/terminal.txt"
archived=$(grep -a -i "archived" "$TEST_OUT/terminal.txt" | tail -1)
check "backup: ${archived:-no result}" $(grep -a -c -i -m1 "archived [1-9][0-9]* files" "$TEST_OUT/terminal.txt")
check "the terminal still answers after the backup" $(grep -a -c -m1 "this page" "$TEST_OUT/terminal.txt")
used=$(awk -F'[ =]' '/^task=MIDI_Hooks/ { print $6 }' "$TEST_OUT/terminal.txt")
check "stack of TASK_MIDI_Hooks: ${used:-?} bytes used (up to 1200 allowed)" $(( ${used:-9999} <= 1200 ))
exit $fail
