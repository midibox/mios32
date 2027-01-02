#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that MIDIbox SEQ
# V4 doesn't freeze if OSC and MIDI events are received while the sequencer
# sends OSC and MIDI events. The locks (mutexes) MIDIOUT, UIP and MIDIIN have to
# be taken in this order by all tasks, otherwise two tasks can wait for each
# other endlessly:
#  - all received OSC messages are forwarded to MIDI OUT1, and events are still
#    sent to OSC1 and OSC2 after the last one
#  - the terminal still answers
#  - no lock is taken while a lock which comes later in the order is held. This is
#    independent of the timing: also found if the tasks don't block each other.
#    Checked in a second, shorter run, because recording the locks is slow
# There is no Ethernet chip in the emulation, therefore the functions of the
# network driver (network-device.c) are patched in the flash:
#  - network_device_read() returns an OSC packet ("/midi1", CC#1 of channel 2)
#    each time it is called while the test runs (the uIP task calls it each ms),
#    after 0.05..0.45 ms: about the time to read it from the ENC28J60
#  - network_device_send() takes 0.4 ms
# Meanwhile the sequencer plays track 1 to Bus1 (the MIDI clock isn't sent via OSC),
# and MIDI IN1 receives CCs: forwarded to OSC1 and OSC2, used as remote control
# (CC#80) and to change the pattern bank of group 1 (CC#116).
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
# offset of seq_cc_trk_t.midi_port, from the debug information
port_offset=$(arm-none-eabi-objdump --dwarf=info "$elf" 2>/dev/null | awk '
  /DW_AT_name/ { name = $NF }
  /DW_AT_data_member_location/ && name == "midi_port" { print $NF; exit }')
[[ -n "$port_offset" ]] || { echo "midi_port not found in $elf"; exit 1; }

# Ethernet, IP (10.1.2.4 -> 10.1.2.3) and UDP header, OSC message
packet=$(python3 -c '
import struct
osc = b"/midi1\0\0,m\0\0" + bytes([0x00, 0xb1, 0x01, 0x55])
udp = struct.pack(">HHHH", 10001, 10000, 8 + len(osc), 0) + osc
ip = struct.pack(">BBHHHBBH4B4B", 0x45, 0, 20 + len(udp), 1, 0, 64, 17, 0, 10,1,2,4, 10,1,2,3)
s = sum(struct.unpack(">10H", ip)); s = (s & 0xffff) + (s >> 16); s = ~((s & 0xffff) + (s >> 16)) & 0xffff
print((bytes(12) + b"\x08\x00" + ip[:10] + struct.pack(">H", s) + ip[12:] + udp).hex())')
len=$(( ${#packet} / 2 ))

poke() { echo "sysbus WriteByte $(addr "$1" "$3") $2"; } # <variable> <value> [<offset>]
patch() { # <function> <opcode>...
  local f=$1 i=0 op; shift
  for op in "$@"; do echo "sysbus WriteWord $(addr "$f" $i) $op"; i=$(( i + 2 )); done
}
hook() { echo "cpu AddHook $(addr "$1") \"$2\""; } # <function> <python>
# F7: the end of the previous command can get lost in the emulation, see etc/renode/README.md
cmd() { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; echo 'emulation RunFor "00:00:00.3"'; }
now="machine.LocalTimeSource.ElapsedVirtualTime.TotalMilliseconds"

boot="${OSC_TEST_BOOT:-5500}"   # ms: the SD card is checked after 3 seconds
begin=$(( boot + 2670 ))        # ms: OSC messages are received from now on. The CCs start 20 ms before, see below
locks="MIDIOUT UIP MIDIIN SDCard"

# commands <name> <number of CCs> <end of the OSC messages in ms> <1: record the locks>
commands() {
  local out="$TEST_OUT/$1" ccs=$2 end=$3 record=$4 i c l names
  : > "$out.received.txt"; : > "$out.locks.txt"
  echo "sysbus.usart2 CreateFileBackend @$out.midi.bin true"
  printf 'emulation RunFor "00:00:%02d.%03d"\n' $(( boot / 1000 )) $(( boot % 1000 ))
  cmd "set dhcp off"
  cmd "set ip 10.1.2.3"
  cmd "set osc_remote 1 10.1.2.4"
  cmd "set osc_local_port 1 10000"
  cmd "set router 1 IN1 all OSC1 all"
  cmd "set router 2 IN1 all OSC2 all"
  cmd "set router 3 OSC1 all OUT1 all"
  poke seq_cc_trk 0xf0 $port_offset      # track 1 plays to Bus1
  poke seq_midi_in_options 0             # Bus1: transposer/arpeggiator instead of live play
  poke seq_midi_in_remote 0xd0           # remote control with CC#80
  poke seq_midi_in_ext_ctrl_port 0x20    # external control: IN1, channel 1
  poke seq_midi_in_ext_ctrl_channel 1

  patch network_device_available      0x2001 0x4770             # movs r0, #1; bx lr
  patch network_device_packet_waiting 0x2001 0x4770
  patch network_device_read    0xbf00 0x3901 0xd1fd 0x4770      # nop; loop: subs r1, #1; bne loop; bx lr
  patch network_device_send    0xf640 0x71a0 0x3901 0xd1fd 0x4770  # movw r1, #4000; loop: ...
  hook network_device_read "from Antmicro.Renode.Peripherals.CPU import RegisterValue as R; t = $now; v = $len if $begin <= t < $end else 0; d = [int('$packet'[i:i+2], 16) for i in range(0, 2*v, 2)]; [machine.SystemBus.WriteByte($(addr uip_buf)+i, d[i]) for i in range(v)]; self.SetRegisterUnsafe(0, R.Create(v, 32)); self.SetRegisterUnsafe(1, R.Create(500 + int(t) * 1237 % 4000 if v else 1, 32)); f = open('$out.received.txt', 'a'); f.write('%.3f' % t + chr(10) if v else ''); f.close()"
  renode_trace "$elf" network_device_send "$out.sent.txt" || return 1
  cmd "play"
  if [[ $record == 1 ]]; then
    # each time a lock is taken that the running task doesn't hold yet: which other ones does it
    # hold? (Queue_t: pxMutexHolder at offset 4)
    names=""; for l in $locks; do names="$names('$l', $(addr x${l}Semaphore)),"; done
    hook xQueueTakeMutexRecursive "b = machine.SystemBus; r = self.GetRegisterUnsafe(0).RawValue; task = b.ReadDoubleWord($(addr pxCurrentTCB)); m = [(n, b.ReadDoubleWord(a)) for n, a in [$names]] if b.ReadDoubleWord(r + 4) != task else []; w = [n for n, h in m if h == r]; o = [n for n, h in m if h and b.ReadDoubleWord(h + 4) == task] if w else []; f = open('$out.locks.txt', 'a') if o else None; [f.write(x + ' ' + w[0] + chr(10)) for x in o]; f.close() if f else None"
  fi
  for (( i=0; i<ccs; ++i )); do
    c=(0xb0 0x07 $(( i % 128 )))
    [[ $(( i % 10 )) == 3 ]] && c=(0xb0 80 0)
    [[ $(( i % 10 )) == 7 ]] && c=(0xb0 116 $(( i / 10 % 2 )))
    printf 'sysbus.usart2 WriteChar %s\n' ${c[@]}
    echo 'emulation RunFor "00:00:00.0041"'
  done
  [[ $record == 1 ]] && return
  echo 'emulation RunFor "00:00:00.5"'
  cmd "help"
  echo 'emulation RunFor "00:00:00.5"'
}

commands load 200 $(( begin + 500 )) 0 > "$TEST_OUT/load.txt" && commands locks 30 $(( begin + 90 )) 1 > "$TEST_OUT/locks.txt" || exit 1
renode_run "$elf" "$TEST_OUT/load.txt" "$TEST_OUT/renode.log" & load=$!
renode_run "$elf" "$TEST_OUT/locks.txt" "$TEST_OUT/renode_locks.log" & locks=$!
wait $load && wait $locks || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
out="$TEST_OUT/load"
renode_terminal_out "$out.midi.bin" > "$TEST_OUT/terminal.txt"
received=$(wc -l < "$out.received.txt")
forwarded=$(LC_ALL=C perl -0777 -ne '$n = () = /\x01\x55/g; print $n' "$out.midi.bin")  # without status byte: running status
after=$(awk -v t=$(( begin + 850 )) '$1 > t' "$out.sent.txt" | wc -l)
order=$(sort -u "$TEST_OUT/locks.locks.txt")
echo "Locks taken while another one was held (<held> <taken>: count):"
sort "$TEST_OUT/locks.locks.txt" | uniq -c | awk '{ print "  " $2 " " $3 ": " $1 }'
has() { grep -qx "$1" <<< "$order" && echo 1 || echo 0; }

check "OSC messages received: $(( received )), forwarded to OUT1: $forwarded" $(( received >= 300 && forwarded == received ))
check "OSC packets sent after this: $(( after ))" $(( after >= 20 ))
check "the test covers MIDIOUT -> UIP and MIDIOUT -> MIDIIN" $(( $(has "MIDIOUT UIP") && $(has "MIDIOUT MIDIIN") ))
check "UIP is never held when MIDIOUT is taken" $(( ! $(has "UIP MIDIOUT") ))
check "MIDIIN is never held when MIDIOUT, UIP or SDCard is taken" $(grep -q "^MIDIIN " <<< "$order" && echo 0 || echo 1)
check "terminal still alive: 'help' is answered" $(grep -q 'this page' "$TEST_OUT/terminal.txt" && echo 1 || echo 0)
exit $fail
