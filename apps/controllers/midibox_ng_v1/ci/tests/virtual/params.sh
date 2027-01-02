#!/bin/bash
# Parameters of the .NGC file as documented in the user manual on the virtual
# prototype (Renode, MBHP_CORE_STM32F4), see NG-TODO-12..18. The configuration
# is ci/config/params: PARAMS.NGC (all lines are correct), PARERR.NGC (wrong lines).
#  - ROUTER: "Off" and "All" as channel
#  - quotes inside a label, also after the patch has been stored and loaded again
#  - ain_sensor_mode=None
#  - Start, Stop, Cont and Clock are sent once per button press, a received one not at all
#  - conditions with values up to 4095, larger ones are rejected
#  - DecSnapshot reaches snapshot 0
#  - ports of the MIDI clock, tempo and clock mode are stored
# The buttons are operated with "ai button" (see ai_remote.sh).
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
midi="$TEST_OUT/midi_out1.bin"; t="$TEST_OUT/terminal.txt"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$MIOS32_PATH/bin/mkfatimg.py" "$RENODE_SDCARD" 64 "$CI_DIR"/config/params/PAR*.NGC || exit 1

mode_addr=0x$(arm-none-eabi-nm "$elf" | awk '$3 == "bpm_mode" { print $1 }')

run() { echo "emulation RunFor \"00:00:0$1\""; }
terminal() { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; run ${2:-0.1}; }
send() { for b in "$@"; do echo "sysbus.usart2 WriteChar $b"; done; run 0.05; }
send2() { for b in "$@"; do echo "sysbus.usart3 WriteChar $b"; done; run 0.05; }   # IN2
mark() { terminal "ngr_value $1" 0.05; }           # separates the parts of the MIDI output
press() { terminal "ai button $1 press"; terminal "ai button $1 depress"; }

{ renode_j10_open
  echo "sysbus.usart2 CreateFileBackend @$midi true"
  run 0.5
  echo "sysbus WriteDoubleWord 0x40000800 0"        # TIM4: see boot.sh
  run 4.0
  terminal "load PARAMS" 1.0
  for pass in 0 1; do                               # 1: after the patch has been stored
    terminal "ai lcd"
    echo "echo \"MODE$pass\""; echo "sysbus ReadByte $mode_addr"
    for id in AIN:1 AINSER:1 AIN:2; do terminal "show id $id" 0.5; done   # long output
    mark $(( pass*100 + 1 )); send2 0x90 0x30 0x7f; send2 0x94 0x31 0x7f
    mark $(( pass*100 + 2 )); press button8
    mark $(( pass*100 + 3 )); press button1
    mark $(( pass*100 + 4 )); press button2; press button3; press button3; press button4; press matrix2_5
    mark $(( pass*100 + 5 )); send 0xfc; send 0xb1 0x1f 0x01; send 0xfb
    mark $(( pass*100 + 6 )); send 0xe9 0x7f 0x1f; send 0xe9 0x00 0x20
    mark $(( pass*100 + 7 )); send 0xea 0x01 0x02
    terminal "ai button button1 press"; mark $(( pass*100 + 8 )); send 0xea 0x01 0x02; mark $(( pass*100 + 9 ))
    terminal "ai button button1 depress"
    mark $(( pass*100 + 10 )); press button5; press button6; press button6; press button6
    mark $(( pass*100 + 11 ))
    [[ $pass == 1 ]] || { terminal "save PARAMS2" 1.0; terminal "load PARERR" 1.0; terminal "load PARAMS2" 1.0; }
  done
  terminal "help" 0.5
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
renode_terminal_out "$midi" > "$t"
grep -E "ERROR|WARNING|loaded|stored" "$t" | sed 's/^/  | /'

# MIDI events per mark: "<mark>: <event> ...", without the messages of the terminal
python3 - "$midi" > "$TEST_OUT/events.txt" <<'P'
import re, sys
d = open(sys.argv[1], "rb").read(); i = 0; st = None; part = "0"; out = {}; syx = None; data = []
def add(s): out.setdefault(part, []).append(s)
for b in d:
    if b >= 0xf8: add("%02x" % b)
    elif b == 0xf0: syx = [b]; st = None
    elif syx is not None and b < 0x80: syx.append(b)
    elif b == 0xf7 and syx is not None:
        s = bytes(syx); syx = None
        if s[1:5] == b"\0\0\x7e\x32":
            m = re.search(rb"\^value set to (\d+)|value.*?(\d+)", s) if b"NGR value" in s else None
            if m: part = (m.group(1) or m.group(2)).decode()
        elif s[1] == 0x7d: add("label=" + s[2:].decode("latin1"))
    elif b >= 0x80: st = b; syx = None; data = []
    elif st:
        data.append(b)
        if len(data) == (1 if st >> 4 in (0xc, 0xd) else 2): add("%02x:%s" % (st, ":".join("%02x" % x for x in data))); data = []
for p in out: print(p + ": " + " ".join(out[p]))
P
ev() { sed -n "s/^$1: //p" "$TEST_OUT/events.txt"; }
is() { # <description> <mark> <expected events>
  local got=$(ev $2); check "$1: ${got:-nothing}" $([[ "$got" == "$3" ]] && echo 1 || echo 0)
  [[ "$got" == "$3" ]] || echo "          expected: ${3:-nothing}"
}
# part <1|2|e>: terminal output of the first pass, the second pass, and of loading PARERR
part() { awk -v p=$1 'BEGIN { n = "1" } /^Patch .PARAMS2. stored/ { n = "e" } /^Patch .PARAMS2. loaded/ { n = "2" } n == p' "$t"; }
has() { part $1 | grep -q -F -- "$2" && echo 1 || echo 0; }
mode() { part $1 | awk -F= '/ain_sensor_mode=/ && !/ERROR/ { printf "%s ", $2 }'; }

check "PARAMS: all lines accepted" $([[ $(part 1 | grep -c -E "ERROR|WARNING") == 0 && $(has 1 "'PARAMS' loaded") == 1 ]] && echo 1 || echo 0)
for p in 0 1; do
  n=$(( p + 1 )); [[ $p == 0 ]] && w="PARAMS" || w="stored and loaded again"
  check "$w: label with single quotes on the LCD" $(has $n "This is a 'Test'!")
  check "$w: label with double quotes on the LCD" $(has $n 'Also a "Test"!')
  is "$w: label without quotes around it" $(( p*100 + 2 )) "label=a'b\"c"
  is "$w: router, channel names and numbers" $(( p*100 + 1 )) "90:30:7f 94:31:7f 95:31:7f"
  is "$w: Start sent once per press, both values forwarded" $(( p*100 + 3 )) "fa b0:1e:7f b0:1e:00"
  is "$w: Stop, Cont (toggle, 2 times), Clock, Stop of the matrix" $(( p*100 + 4 )) "fc fb fb f8 fc"
  # received Stop and Cont: accepted by the clock input, and not sent by the clock output (USB2 only)
  is "$w: Start of a sender, received Cont forwarded as CC, not sent back" $(( p*100 + 5 )) "fa b0:20:00"
  is "$w: if_equal=4095" $(( p*100 + 6 )) "b0:0a:7f"
  is "$w: if_equal=BUTTON:1:4095, button released" $(( p*100 + 7 )) "fa b0:1e:7f"
  is "$w: if_equal=BUTTON:1:4095, button pressed" $(( p*100 + 8 )) "b0:0b:01"
  check "$w: BPM_Preset 87 on the LCD" $([[ "$(part $n | grep -F 'Also a')" == *' 87 '* ]] && echo 1 || echo 0)
  m=$(( $(renode_value "$TEST_OUT/renode.log" MODE$p) )); check "$w: BPM_Mode 2 ($m)" $(( m == 2 ))
  check "$w: ain_sensor_mode of AIN, AINSER and AIN: $(mode $n)" $([[ "$(mode $n)" == "None None NoteOnOff " ]] && echo 1 || echo 0)
  is "$w: DecSnapshot 2 -> 1, 0, 0" $(( p*100 + 10 )) "b0:06:01 b0:06:00 b0:06:00"
done
for l in "3: invalid source channel" "4: invalid source channel" "5: invalid destination channel" "6: invalid ain_sensor_mode" \
    "7: invalid value|0..4095" "8: expecting valid value|0..4095" "9: invalid value|0..4095"; do
  e=$(part e | grep -F "MBNG_FILE_C:${l%%:*}] ERROR")
  m="${l#*: }"
  check "PARERR: line ${l%%:*} is rejected: ${m%%|*}" $([[ "$e" == *"${m%%|*}"* && "$e" == *"${m##*|}"* ]] && echo 1 || echo 0)
done
check "PARERR: all other lines are accepted, also if_less=4095" $([[ $(part e | grep -c ERROR) == 7 ]] && echo 1 || echo 0)
check "terminal: 'help' is answered afterwards" $(grep -q 'this page' "$t" && echo 1 || echo 0)
exit $fail
