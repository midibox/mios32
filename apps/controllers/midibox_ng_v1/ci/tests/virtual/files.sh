#!/bin/bash
# Files which are read while another file is open, on the virtual prototype
# (Renode, MBHP_CORE_STM32F4), see NG-TODO-7 and NG-TODO-8. "TokenizedNgr 0" in
# ci/config/files/DEFAULT.NGC lets the STM32F4 execute the script while it reads
# the .NGR file, like the LPC17 and STM32F103:
#  - "load DEFAULT": the .NGC file prints labels, which are read from the .BIN
#    file, on the LCD; the lines behind them are still executed
#  - section 1: "trigger" of two elements which send their label as SysEx
#  - section 2: "exec_meta SaveSnapshot", the next commands are executed
#  - section 3: "exec_meta LoadSnapshot": all values are restored, although an
#    element sends a label meanwhile
#  - section 4: "LOAD PATCH_12" loads this patch, starts its script, and its
#    button works
#  - terminal command "ngr LOAD PATCH_12" loads this patch (and not "ngr")
#  - stack: the background task, which reads the files and executes the script,
#    may use up to 1800 bytes (the LPC17 has 2048 bytes per task)
# Each section has to be executed exactly once. A CC on channel 2 marks its end.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

max_stack=1800

elf=$(renode_build $core) || exit 1
heap=$("${MIOS32_GCC_PREFIX:-arm-none-eabi}-nm" -S "$elf" | awk '$4 == "ucHeap" { print "0x" $1, "0x" $2 }')
midi="$TEST_OUT/midi_out1.bin"
lcd="$TEST_OUT/lcd.txt"
t="$TEST_OUT/terminal.txt"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$CI_DIR"/config/files/*.NG[CLR] || exit 1

run() { echo "emulation RunFor \"00:00:0$1\""; }
press() { echo "sysbus.spi2.srio Press $1"; run 0.05; echo "sysbus.spi2.srio Release $1"; run 0.5; }

# TIM4: see boot.sh
{ renode_lcd_trace "$elf" "$lcd" || exit 1
  renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"
  run 4.0
  renode_terminal_cmd "load DEFAULT"
  run 1.0
  press 0                                     # section 1: labels
  press 1                                     # section 2: store a snapshot
  press 2                                     # section 3: restore it
  press 3                                     # section 4: LOAD PATCH_12
  run 0.5
  press 0                                     # button of PATCH_12
  renode_terminal_cmd "ngr LOAD PATCH_12"     # starts its script again
  run 1.0
  echo 'echo "HEAP"'
  echo "sysbus ReadBytes ${heap% *} $(( ${heap#* } ))"
  renode_terminal_cmd "help"
  run 1.0
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
has() { [[ "$1" == *"$2"* ]] && echo 1 || echo 0; }

renode_terminal_out "$midi" > "$t"
echo "Terminal output:"; head -40 "$t" | sed 's/^/  | /'
display=$(renode_lcd_text "$lcd" 5550)       # before the first button is pressed
echo "LCD after 'load DEFAULT':"; echo "$display" | sed 's/^/  | /'
# one event per line: channel events with status byte, the SysEx strings of the labels as text
events=$(python3 - "$midi" <<'P'
import sys
d = open(sys.argv[1], "rb").read(); i = 0; st = None; out = []
while i < len(d):
    if d[i] == 0xf0:
        e = d.find(b"\xf7", i); e = len(d) if e < 0 else e
        if d[i+1:i+2] == b"\x7d": out.append("label=" + d[i+2:e].decode("latin1"))
        i = e + 1; st = None
    elif d[i] >= 0xf8: i += 1
    elif d[i] >= 0x80: st = d[i]; i += 1
    elif st and st < 0xf0:
        n = 1 if st >> 4 in (0xc, 0xd) else 2
        out.append("%02x:%s" % (st, ":".join("%d" % x for x in d[i:i+n]))); i += n
    else: i += 1
print(" ".join(out[:200]))
P
)
echo "MIDI OUT1: ${events:-nothing}"
# used stack of the idle task, which runs APP_Background() (see forward.sh)
used=$(renode_bytes "$TEST_OUT/renode.log" HEAP | python3 -c '
import re, sys
h = bytes(int(x, 16) for x in re.findall(r"(?:0x)?([0-9a-fA-F]{2})\b", sys.stdin.read()))
name = h.find(b"IDLE\0")
runs = [m for m in re.finditer(b"\xa5{64,}", h[:name])]
if name < 0 or not runs: sys.exit("stack not found")
start = runs[-1].start()
size = (int.from_bytes(h[start-4:start], "little") & 0x7fffffff) - 8
print(size - (runs[-1].end() - start))')
echo "Stack of the background task: ${used:-?} bytes used"
count() { echo $(( $(echo " $events " | grep -o " $1 " | wc -l) )); }

check "'load DEFAULT': both labels of the .BIN file are on the LCD" $(( $(has "$display" "AAA") && $(has "$display" "BBB") ))
check "section 1: both labels are sent, then the next command is executed" $(has "$events" "label=AAA label=BBB b1:1:1")
check "section 2: the commands behind 'exec_meta SaveSnapshot' are executed" $(has "$events" "b0:5:0 b1:2:2")
check "section 3: the snapshot restores all values, also behind the element with a label" \
  $([[ "$events" =~ \ b0:1:11\ .*b0:4:44\ .*b0:5:55\ b1:3:3 ]] && echo 1 || echo 0)
check "each section is executed once" $(( $(count b1:1:1) == 1 && $(count b1:2:2) == 1 && $(count b1:3:3) == 1 && $(count b1:4:4) == 1 ))
check "section 4: commands behind LOAD aren't executed" $(( $(count b1:4:4) == 1 && $(count b1:4:5) == 0 ))
check "section 4: the script of PATCH_12 is started" $([[ "$events" =~ b1:4:4\ (.*\ )?b1:12:12\ (.*\ )?b2:12:127 ]] && echo 1 || echo 0)
check "section 4: the button of PATCH_12 works" $(( $(count b2:12:127) == 1 ))
check "terminal: 'ngr LOAD PATCH_12' loads this patch and starts its script" \
  $([[ "$events" =~ b2:12:127\ (.*\ )?b1:12:12 && $(count b1:12:12) -eq 2 ]] && echo 1 || echo 0)
check "no error messages" $(grep -q -E 'ERROR|FAILURE' "$t" && echo 0 || echo 1)
check "terminal: 'help' is answered afterwards" $(grep -q 'this page' "$t" && echo 1 || echo 0)
check "stack of the background task: not more than $max_stack bytes" $([[ -n "$used" && $used -gt 0 && $used -le $max_stack ]] && echo 1 || echo 0)
exit $fail
