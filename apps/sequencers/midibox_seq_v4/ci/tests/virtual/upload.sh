#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that configuration files
# are loaded after an upload with the MIOS Filebrowser, without a reset (SEQ-TODO-10):
#  - /PRESETS/*.V4P, and MBSEQ_C.V4, MBSEQ_G.V4, MBSEQ_BM.V4 of the current session
#  - MBSEQ_HW.V4, MBSEQ_GC.V4 and MBSEQ_BM.V4 in the root directory
#  - MBSEQ_C.V4: the new tempo is taken over, the selected patterns don't change,
#    because their content isn't loaded
#  - files of another session and files with another name are stored, but not loaded
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
hwcfg="$APP_DIR/hwcfg/standard_v4/MBSEQ_HW.V4"
export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$CI_DIR/bin/session.py" sdcard "$RENODE_SDCARD" "$hwcfg" || exit 1
addr() { arm-none-eabi-nm "$elf" | awk -v s="$1" '$3 == s { print "0x" $1; exit }'; } # <symbol>
presets=$(addr seq_file_presets_info); delays=$(( $(addr seq_groove_templates) + 14 ))   # add_step_delay of the first one

groove() { echo "Delay 0  $(printf ' %d' $1 $1 $1 $1 $1 $1 $1 $1 $1 $1 $1 $1 $1 $1 $1 $1)"; }
content() { printf '%s\n' "${@:2}" > "$TEST_OUT/$1"; }
content labels "Label1" "Label2" "Label3"
content g1 "$(groove 11)"; content g2 "$(groove 22)"; content g3 "$(groove 33)"
content c "BPMx10_P 0 1330 0" "BPM_Preset 0" "LastPattern 1 1:A1" "LastPattern 2 2:A1" "SynchedPatternChange 1"
content text "# nothing"

run() { echo "emulation RunFor \"00:00:$1\""; }
terminal() { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; run ${2:-00.1}; }
upload() { renode_upload "$TEST_OUT/$1" "$2"; }      # <file> <path>
bytes() { echo "echo \"$1\""; echo "sysbus ReadBytes $2 $3"; }
{ echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/midi.bin true"
  run 05.5                               # SD card is checked after 3 seconds
  # a line for each upload ("start" with the file name in r0, "end" if it's 0), and for each load function
  : > "$TEST_OUT/calls.txt"
  for f in TERMINAL_BrowserUploadCallback SEQ_FILE_{HW,GC,C,G,BM,PRESETS}_Load; do
    echo "cpu AddHook $(addr $f) \"f = open('$TEST_OUT/calls.txt', 'a'); f.write('$f %d' % (self.GetRegisterUnsafe(0).RawValue != 0) + chr(10)); f.close()\""
  done
  terminal "ai button pattern"; terminal "ai lcd" 00.3; terminal "ai global" 00.3
  bytes PRESETS0 $presets 4
  upload labels /PRESETS/TRKLABEL.V4P
  bytes PRESETS1 $presets 4
  upload g1 /SESSIONS/DEFAULT/MBSEQ_G.V4;  bytes GROOVE1 $delays 16
  echo "sysbus.usart2 WriteChar 0xf7"; renode_sysex_cmd "mkdir /SESSIONS/OTHER" 0 0x01; run 00.2
  upload g2 /SESSIONS/OTHER/MBSEQ_G.V4;  bytes GROOVE2 $delays 16
  upload g3 /MBSEQ_G.V4;                   bytes GROOVE3 $delays 16
  upload c /sessions/default/mbseq_c.v4;   terminal "ai global" 00.3; terminal "ai lcd" 00.3
  cp "$TEST_OUT/text" "$TEST_OUT/bm";    upload bm /SESSIONS/DEFAULT/MBSEQ_BM.V4
  cp "$TEST_OUT/text" "$TEST_OUT/bmr";   upload bmr /MBSEQ_BM.V4
  cp "$TEST_OUT/text" "$TEST_OUT/gc";    upload gc /MBSEQ_GC.V4
  cp "$TEST_OUT/text" "$TEST_OUT/short"; upload short /PRESETS/A
  cp "$TEST_OUT/text" "$TEST_OUT/hw";    upload hw /MBSEQ_HW.V4
  terminal "ai stack" 00.5; terminal "help" 01.0
} > "$TEST_OUT/commands.txt"
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
t="$TEST_OUT/terminal.txt"
renode_terminal_out "$TEST_OUT/midi.bin" > "$t"
uploads="labels g1 g2 g3 c bm bmr gc short hw"
loaded() { # <description> <upload> <expected load function>
  local m
  m=$(awk -v f="$2" -v l="$uploads" 'BEGIN { split(l, u, " ") } /^TERM.* 1/ { ++i; next } u[i] == f { print $1 }' "$TEST_OUT/calls.txt" | uniq | xargs)
  [[ "$m" == TERMINAL_BrowserUploadCallback* ]] || m="upload failed"
  m=${m#TERMINAL_BrowserUploadCallback}; m=${m# }
  check "$1: ${m:-not loaded}" $([[ "$m" == "$3" ]] && echo 1 || echo 0)
}
delay() { renode_bytes "$TEST_OUT/renode.log" GROOVE$1 | xargs -n1 | sort -u | xargs; }   # of the 16 steps
loaded "/PRESETS/TRKLABEL.V4P" labels SEQ_FILE_PRESETS_Load
p0=$(renode_bytes "$TEST_OUT/renode.log" PRESETS0 | xargs); p1=$(renode_bytes "$TEST_OUT/renode.log" PRESETS1 | xargs)
check "number of labels (presets info $p0 -> $p1)" $([[ "$p0" != "$p1" && " $p1 " == *" 0x03 "* ]] && echo 1 || echo 0)
loaded "MBSEQ_G.V4 of the session" g1 SEQ_FILE_G_Load
check "the new groove is active: $(delay 1)" $([[ "$(delay 1)" == 0x0B ]] && echo 1 || echo 0)
loaded "MBSEQ_G.V4 of another session" g2 ""
check "the groove hasn't changed: $(delay 2)" $([[ "$(delay 2)" == 0x0B ]] && echo 1 || echo 0)
loaded "MBSEQ_G.V4 in the root directory" g3 ""
check "the groove hasn't changed: $(delay 3)" $([[ "$(delay 3)" == 0x0B ]] && echo 1 || echo 0)
loaded "MBSEQ_C.V4 of the session, lower case" c SEQ_FILE_C_Load
tempo=$(grep -o 'preset_bpm=[0-9.]*' "$t" | sed -n 2p)
check "the new tempo is active: $tempo" $([[ "$tempo" == preset_bpm=133* ]] && echo 1 || echo 0)
l0=$(grep '^lcd' "$t" | head -2); l1=$(grep '^lcd' "$t" | sed -n 3,4p)
check "the selected patterns haven't changed" $([[ "$l0" =~ 1:A2.*2:A3 && "$l1" =~ 1:A2.*2:A3 ]] && echo 1 || echo 0)
loaded "MBSEQ_BM.V4 of the session" bm SEQ_FILE_BM_Load
loaded "/MBSEQ_BM.V4" bmr SEQ_FILE_BM_Load
loaded "/MBSEQ_GC.V4" gc SEQ_FILE_GC_Load
loaded "/PRESETS/A" short ""
loaded "/MBSEQ_HW.V4" hw SEQ_FILE_HW_Load
grep "MIDI_Hooks" "$t" | head -1
check "help is answered" $(grep -q 'Following commands are available' "$t" && echo 1 || echo 0)
[[ $fail -eq 0 ]] || { echo "$l0"; echo "$l1"; grep -v '^  ' "$t" | head -60; }
exit $fail
