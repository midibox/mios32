#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that MIDIbox SEQ
# V4 doesn't freeze if several tasks access the SD card and send MIDI events at
# the same time (locks SDCard and MIDIOUT):
#  - play:  the sequencer plays with synchronized pattern changes, and patterns
#           are changed with CC#112..115 at MIDI IN1. Meanwhile a session is
#           copied, which prints a message for each file, then the session is
#           loaded several times. The MIDI clock is still sent, and MIDI IN and
#           USB are handled during the copy (SEQ-TODO-6)
#  - stop:  the sequencer is stopped, patterns are changed with CC#112..115 while
#           a session is copied. The copy gets finished, the last patterns are
#           selected
#  - locks: records for a short time while playing without synchronized pattern
#           changes that no lock is requested in a critical section: the core
#           would hang if another task holds it. Independent of the timing
# In all cases the terminal has to answer at the end.
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
arm-none-eabi-nm "$elf" > "$TEST_OUT/nm.txt"
addr() { # <symbol> [<offset>]
  local a; a=$(awk -v s="$1" '$3 == s { print $1; exit }' "$TEST_OUT/nm.txt")
  [[ -n "$a" ]] || { echo "$1 not found in $elf" >&2; exit 1; }
  printf '0x%08x' $(( 16#$a + ${2:-0} ))
}
poke() { echo "sysbus WriteByte $(addr "$1" "$3") $2"; } # <variable> <value> [<offset>]
# F7: the end of the previous command can get lost in the emulation, see etc/renode/README.md
cmd() { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; }
run() { echo "emulation RunFor \"00:00:$1\""; }

start() { # <name>
  echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/$1.midi.bin true"
  run 05.5                               # SD card is checked after 3 seconds
}
pattern() { # <group> <pattern>: requests a pattern with CC#112..115
  poke seq_midi_in_ext_ctrl_port 0x20    # external control: IN1, channel 1. Again each time:
  poke seq_midi_in_ext_ctrl_channel 1    # overwritten when a session is loaded
  printf 'sysbus.usart2 WriteChar %s\n' 0xb0 $(( 112 + $1 )) $2
}
finish() {
  run 01.5
  cmd "help"
  run 00.5
  echo "sysbus ReadByte $(addr seq_file_backup_percentage)"
  local g; for g in 0 1 2 3; do echo "sysbus ReadByte $(addr seq_pattern $(( g * pattern_size )))"; done
}
pattern_size=$(( 16#$(arm-none-eabi-nm -S "$elf" | awk '$4 == "seq_pattern" { print $2 }') / 4 ))

commands_play() {
  local i
  start play
  renode_trace "$elf" SEQ_MIDI_ROUTER_SendMIDIClockEvent "$TEST_OUT/clock.txt" || return 1
  renode_trace "$elf" MIOS32_MIDI_Periodic_mS "$TEST_OUT/usb.txt" || return 1
  renode_trace "$elf" FILE_Copy "$TEST_OUT/copy.txt" || return 1
  cmd "play"
  # the copy usually starts within a second, but it can take up to 10 seconds: the task that copies
  # has a low priority, and the LCD update is slow while the message is displayed
  cmd "save COPY"
  poke seq_core_options 1 1              # SYNCHED_PATTERN_CHANGE
  poke seq_core_steps_per_pattern 0      # checked with each step
  for (( i=0; i<85; ++i )); do pattern $(( i % 4 )) $(( i / 4 % 2 + 5 )); run 00.120; done
  echo "cpu RemoveHooksAt $(addr MIOS32_MIDI_Periodic_mS)"
  for (( i=0; i<6; ++i )); do
    cmd "open DEFAULT"
    poke seq_core_options 1 1            # overwritten when a session is loaded
    poke seq_core_steps_per_pattern 0
    pattern $(( i % 4 )) 6
    run 00.400                           # the UART buffer is small: load the session before the next command
  done
  finish
}
commands_stop() {
  local i
  start stop
  cmd "save COPY"
  # the copy starts within a second. Not faster: the task that copies has a low priority
  for (( i=0; i<48; ++i )); do pattern $(( i % 4 )) $(( i / 4 % 2 + 5 )); run 00.041; done
  finish
}
commands_locks() {
  local i l names=""
  start locks
  cmd "play"
  run 00.3
  for l in MIDIOUT SDCard UIP MIDIIN J16 LCD; do names="$names('$l', $(addr x${l}Semaphore)),"; done
  # Queue_t: pxMutexHolder at offset 4
  echo "cpu AddHook $(addr xQueueTakeMutexRecursive) \"b = machine.SystemBus; r = self.GetRegisterUnsafe(0).RawValue; c = b.ReadDoubleWord($(addr uxCriticalNesting)); w = [n for n, a in [$names] if b.ReadDoubleWord(a) == r] if 0 < c < 100 else []; f = open('$TEST_OUT/critical.txt', 'a') if w else None; f.write(w[0] + chr(10)) if f else None; f.close() if f else None\""
  for (( i=0; i<4; ++i )); do pattern $i 6; run 00.015; done
  echo "cpu RemoveHooksAt $(addr xQueueTakeMutexRecursive)"
  finish
}
: > "$TEST_OUT/critical.txt"
pids=""
for s in play stop locks; do
  commands_$s > "$TEST_OUT/$s.txt" || exit 1
  python3 "$CI_DIR/bin/songmode.py" sdcard "$TEST_OUT/$s.img" all || exit 1
  RENODE_SDCARD="$TEST_OUT/$s.img" renode_run "$elf" "$TEST_OUT/$s.txt" "$TEST_OUT/$s.log" & pids="$pids $!"
done
fail=0
for p in $pids; do wait $p || fail=1; done

check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
patterns() { grep -aoE '^0x[0-9A-Fa-f]{2}\b' "$TEST_OUT/$1.log" | tail -4 | tr '\n' ' '; }
for s in play stop locks; do
  renode_terminal_out "$TEST_OUT/$s.midi.bin" > "$TEST_OUT/$s.terminal.txt"
  check "$s: terminal still alive, 'help' is answered" $(grep -q 'this page' "$TEST_OUT/$s.terminal.txt" && echo 1 || echo 0)
done
loaded=$(grep -c "Changed to session 'DEFAULT'" "$TEST_OUT/play.terminal.txt")
clocks=$(awk '{ if( n++ && $1 - t > max ) max = $1 - t; t = $1 } END { printf "%d %d", n, max }' "$TEST_OUT/clock.txt")
check "play: session loaded $loaded times (expected 6)" $(( loaded == 6 ))
check "play: MIDI clock sent ${clocks% *} times, longest gap ${clocks#* } ms" $(( ${clocks% *} >= 600 && ${clocks#* } <= 80 ))
# between the start of the first and of the last file: how long didn't the task run that handles MIDI IN and USB?
usb=$(awk 'NR == FNR { if( !a ) a = $1; e = $1; next } !t { t = a } $1 > a && $1 < e { ++n; if( $1 - t > max ) max = $1 - t; t = $1 }
           END { if( e - t > max ) max = e - t; printf "%d %d %d", n, e - a, max }' "$TEST_OUT/copy.txt" "$TEST_OUT/usb.txt")
read n ms gap <<< "$usb"
check "play: MIDI IN and USB handled $n times in $ms ms while files are copied, longest gap $gap ms" $(( ms > 50 && n * 3 > ms && gap <= 40 ))
for s in play stop; do
  copied=$(( $(grep -aoE '^0x[0-9A-Fa-f]{2}\b' "$TEST_OUT/$s.log" | tail -5 | head -1) ))
  check "$s: session copied, $copied %" $(( copied == 100 ))
done
check "stop: patterns $(patterns stop)(expected 0x06 for each group)" $([[ "$(patterns stop)" == "0x06 0x06 0x06 0x06 " ]] && echo 1 || echo 0)
check "locks: patterns $(patterns locks)(expected 0x06 for each group)" $([[ "$(patterns locks)" == "0x06 0x06 0x06 0x06 " ]] && echo 1 || echo 0)
check "locks requested in a critical section: $(sort "$TEST_OUT/critical.txt" | uniq -c | awk '{ printf "%s %s ", $2, $1 }')" $([[ -s "$TEST_OUT/critical.txt" ]] && echo 0 || echo 1)
exit $fail
