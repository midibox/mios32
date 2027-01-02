#!/bin/bash
# Initialises a track with each configuration of the Event page on the virtual
# prototype (Renode, MBHP_CORE_STM32F4), see SEQ-TODO-14: the partitioning of the
# parameter and trigger layers has to be the one of layer_config[]
# (core/seq_ui_trkevnt.c), and the page must not ask for the initialisation anymore.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
addr() { arm-none-eabi-nm "$elf" | awk -v s="$1" '$3 == s { print "0x" $1; exit }'; } # <symbol>
# <mode> <par_layers> <par_steps> <trg_layers> <trg_steps> <instruments>
tr -d '\r' < "$APP_DIR/core/seq_ui_trkevnt.c" | sed -n '/^static const layer_config_t layer_config/,/^};/p' |
  sed -n 's/^ *{ SEQ_EVENT_MODE_\([^}]*\)}.*/\1/p' | tr ',' ' ' > "$TEST_OUT/config.txt"
num=$(wc -l < "$TEST_OUT/config.txt")

run() { echo "emulation RunFor \"00:00:$1\""; }
terminal() { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; run ${2:-00.1}; }
value() { echo "echo \"$1\""; echo "sysbus $2 $(addr $3)"; }   # of track 1
{ echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/midi.bin true"
  run 05.5                               # SD card is checked after 3 seconds
  terminal "ai button track1"
  terminal "ai button menu press"; terminal "ai button gp2"; terminal "ai button menu depress"
  terminal "ai enc gp2 -64"
  for (( i=0; i<num; ++i )); do
    [[ $i == 0 ]] || terminal "ai enc gp2 1"
    terminal "ai button gp16 press" 02.10; terminal "ai button gp16 depress" 01.10   # message: 1 second
    terminal "ai lcd" 00.15
    value PL$i ReadByte par_layer_num_layers; value PS$i ReadWord par_layer_num_steps
    value TL$i ReadByte trg_layer_num_layers; value TS$i ReadByte trg_layer_num_steps8
    value PI$i ReadByte par_layer_num_instruments; value TI$i ReadByte trg_layer_num_instruments
  done
} > "$TEST_OUT/commands.txt"
renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
renode_terminal_out "$TEST_OUT/midi.bin" > "$TEST_OUT/terminal.txt"
v() { echo $(( $(renode_value "$TEST_OUT/renode.log" $1) )); }
check "$num configurations found in layer_config[]" $(( num > 0 ))
i=0
while read -r mode pl ps tl ts ins; do
  got="$(v PL$i) $(v PS$i) $(v PI$i) / $(v TL$i) $(( $(v TS$i) * 8 )) $(v TI$i)"
  lcd=$(grep '^lcd1' "$TEST_OUT/terminal.txt" | sed -n "$(( i + 1 ))p")
  ok=$([[ "$got" == "$pl $ps $ins / $tl $ts $ins" && -n "$lcd" && "$lcd" != *"Please initialize"* ]] && echo 1 || echo 0)
  name=$(grep '^lcd2' "$TEST_OUT/terminal.txt" | sed -n "$(( i + 1 ))p" | cut -c12-32)
  check "$name layers/steps/instruments: parameters $got triggers" $ok
  i=$(( i + 1 ))
done < "$TEST_OUT/config.txt"
exit $fail
