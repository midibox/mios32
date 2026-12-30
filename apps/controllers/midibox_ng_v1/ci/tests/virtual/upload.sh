#!/bin/bash
# File upload of MIOS Studio on the virtual prototype (Renode,
# MBHP_CORE_STM32F4), see MIOS32-TODO-5. The test sends the commands of the
# MIOS Studio file browser ("write", "writedata", "read"):
#  - while a file is uploaded, the application tries to open a patch that doesn't
#    exist: the uploaded file has to be on the SD card, with the right content
#  - while a second file is uploaded, the application closes it ("save", which
#    can't open its own file meanwhile): the upload must be answered with an
#    error, and not with "finished"
#  - a third upload works again
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$CI_DIR/config/forward/DEFAULT.NGC" || exit 1

run() { echo "emulation RunFor \"00:00:0$1\""; }
# command of the file browser: like a terminal command, but with type 0x01
browser() { renode_terminal_cmd "$1" | awk '/WriteChar/ && ++n == 8 { sub(/0x00/, "0x01") } { print }'; run 0.1; }
terminal() { renode_terminal_cmd "$1"; run 0.5; }
hex() { printf '%s' "$1" | od -An -v -tx1 | tr -d ' \n' | tr a-f A-F; }
A="0123456789 first block of file 1"            # 32 bytes per block, like MIOS Studio
B="0123456789 second one of file 1."

# TIM4: see boot.sh
{ renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 4.0
  browser "write /FILE1.TXT 64"
  terminal "load MISSING"
  browser "writedata 00000000 $(hex "$A")"
  terminal "load MISSING"
  browser "writedata 00000020 $(hex "$B")"
  browser "read /FILE1.TXT"
  browser "write /FILE2.TXT 96"
  browser "writedata 00000000 $(hex "$A")"
  terminal "save FILE2"
  browser "writedata 00000020 $(hex "$B")"
  browser "writedata 00000040 $(hex "$B")"
  browser "write /FILE3.TXT 32"
  browser "writedata 00000000 $(hex "$A")"
  browser "read /FILE3.TXT"
  terminal "help"
  run 0.5
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
has() { [[ "$1" == *"$2"* ]] && echo 1 || echo 0; }

renode_terminal_out "$midi" > "$TEST_OUT/terminal.txt"
echo "Terminal output:"; grep -v "^  " "$TEST_OUT/terminal.txt" | head -30 | sed 's/^/  | /'
# answers to the file browser (type 0x41), in one line
answers=$(python3 - "$midi" <<'P'
import re, sys
d = open(sys.argv[1], "rb").read()
print(" ".join(m.group(1).decode("latin1").strip() for m in
      re.finditer(rb"\xf0\x00\x00\x7e\x32.\x0d\x41([^\xf7]*)\xf7", d, re.S)))
P
)
echo "Answers to the file browser: $answers"

check "file 1: upload finished" $(has "$answers" "W00000000 W00000020 W#")
check "file 1: on the SD card with the right content" $(has "$answers" "W# R64 r00000000 $(hex "$A") r00000020 $(hex "$B") ")
check "file 2: error reported for each block after the file was closed" $(has "$answers" "W00000000 W00000020 W- W- ")
check "file 3: uploaded with the right content" $(has "$answers" "W00000000 W# R32 r00000000 $(hex "$A")")
check "terminal: 'help' is answered afterwards" $(grep -q 'this page' "$TEST_OUT/terminal.txt" && echo 1 || echo 0)
exit $fail
