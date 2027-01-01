#!/bin/bash
# Checks on the virtual prototype (Renode, MBHP_CORE_STM32F4) that MIDIO128 V3
# doesn't freeze while it receives and sends OSC messages, and that no part of a
# received OSC packet gets lost (MIOS32-TODO-7). Four runs:
#  - load: OSC messages are forwarded to MIDI OUT1, and at the same time events of
#    MIDI IN2 to OSC1: all are forwarded, and the terminal still answers
#  - locks: no lock (mutex) is taken in a wrong order. Two tasks which take them in
#    different orders can wait for each other endlessly. This check doesn't depend
#    on the timing. Order: SDCard, MIDIOUT, UIP, MIDIIN (src/tasks.h). Also with UDP
#    monitor, which prints each packet
#  - bundle: four SysEx strings (read patch block, ping, read patch block, ping) in a
#    single OSC packet are all answered: the long answer of the first one doesn't
#    overwrite the following strings. Also with UDP monitor, which needs more stack
#  - j16: SD card and Ethernet chip share the SPI port at J16. The Ethernet chip is never
#    accessed during a command of the SD card (MIOS32-TODO-9), while the uIP task asks for packets each ms with the original
#    driver, and the terminal command "sdcard" reads the SD card
# There is no Ethernet chip in the emulation, therefore the functions of the
# network driver (network-device.c) are patched in the flash (not in the run j16):
#  - network_device_read() returns an OSC packet each time it is called while the
#    test runs (the uIP task calls it each ms), after 0.05..0.45 ms: about the time
#    to read it from the ENC28J60
#  - network_device_send() takes 0.4 ms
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

# packet <midi|bundle>: Ethernet, IP (10.1.2.4 -> 10.1.2.3) and UDP header, OSC message(s)
packet() {
  python3 - "$1" <<'PY'
import struct, sys
if sys.argv[1] == "midi":    # CC#1 of channel 2
    osc = b"/midi1\0\0,m\0\0" + bytes([0x00, 0xb1, 0x01, 0x55])
else:                        # commands of MIDIO128: 03 <block> = read patch block, 0F = ping
    def msg(cmd):
        sysex = bytes([0xf0, 0x00, 0x00, 0x7e, 0x44]) + cmd + b"\xf7"
        m = b"/midi1\0\0,b\0\0" + struct.pack(">I", len(sysex)) + sysex + bytes(-len(sysex) % 4)
        return struct.pack(">I", len(m)) + m
    osc = b"#bundle\0" + struct.pack(">II", 0, 1) + 2 * (msg(b"\x03\0") + msg(b"\x0f"))
udp = struct.pack(">HHHH", 10001, 10000, 8 + len(osc), 0) + osc
ip = struct.pack(">BBHHHBBH4B4B", 0x45, 0, 20 + len(udp), 1, 0, 64, 17, 0, 10,1,2,4, 10,1,2,3)
s = sum(struct.unpack(">10H", ip)); s = (s & 0xffff) + (s >> 16); s = ~((s & 0xffff) + (s >> 16)) & 0xffff
print((bytes.fromhex("020000000001020000000002") + b"\x08\x00" + ip[:10] + struct.pack(">H", s) + ip[12:] + udp).hex())
PY
}

poke() { echo "sysbus WriteByte $(addr "$1" "$3") $2"; } # <variable> <value> [<offset>]
patch() { # <function> <opcode>...
  local f=$1 i=0 op; shift
  for op in "$@"; do echo "sysbus WriteWord $(addr "$f" $i) $op"; i=$(( i + 2 )); done
}
hook() { echo "cpu AddHook $(addr "$1") \"$2\""; } # <function> <python>
run() { echo "emulation RunFor \"00:00:0$1\""; } # <seconds>
# F7: the end of the previous command can get lost in the emulation, see etc/renode/README.md
cmd() { echo "sysbus.usart2 WriteChar 0xf7"; renode_terminal_cmd "$1"; run 0.3; }
midi() { printf 'sysbus.usart2 WriteChar %s\n' "$@"; run 0.0041; }   # MIDI IN1
midi2() { printf 'sysbus.usart3 WriteChar %s\n' "$@"; run 0.0041; }  # MIDI IN2
now="machine.LocalTimeSource.ElapsedVirtualTime.TotalMilliseconds"

# begin <name>: boots and configures the application
begin() {
  : > "$TEST_OUT/$1.received.txt"
  echo "sysbus.usart2 CreateFileBackend @$TEST_OUT/$1.midi.bin true"
  renode_j10_open
  run 5.5   # SD card is checked each second, default files are created
  cmd "set dhcp off"
  cmd "set ip 10.1.2.3"
  cmd "set osc_remote 1 10.1.2.4"
  cmd "set osc_local_port 1 10000"
  cmd "set router 1 IN1 all OSC1 all"
  cmd "set router 2 OSC1 all OUT1 all"
  cmd "set mclk_in IN1 on"
  cmd "set mclk_out OUT1 on"
  poke seq_play_enabled_ports 0x10 1   # the sequencer plays to OSC1
  local i=0 b
  for b in 10 1 2 4 0x02 0 0 0 0 2; do poke arp_table $b $(( i++ )); done   # Ethernet address of 10.1.2.4
}

# receive <name> <packet> <number of packets>: from now on
# (a line of <name>.received.txt has 9 characters: time in ms, 4+3 digits)
receive() {
  local p=$2 v=$(( ${#2} / 2 ))
  patch network_device_available      0x2001 0x4770             # movs r0, #1; bx lr
  if grep -q " network_device_packet_waiting$" "$TEST_OUT/nm.txt"; then   # only with UIP_TASK_MIDIOUT_BEFORE_UIP
    patch network_device_packet_waiting 0x2001 0x4770
  fi
  patch network_device_read    0xbf00 0x3901 0xd1fd 0x4770      # nop; loop: subs r1, #1; bne loop; bx lr
  patch network_device_send    0xf640 0x71a0 0x3901 0xd1fd 0x4770  # movw r1, #4000; loop: ...
  hook network_device_read "import os; from Antmicro.Renode.Peripherals.CPU import RegisterValue as R; t = $now; n = os.path.getsize('$TEST_OUT/$1.received.txt') // 9; v = $v if n < $3 else 0; d = [int('$p'[i:i+2], 16) for i in range(0, 2*v, 2)]; [machine.SystemBus.WriteByte($(addr uip_buf)+i, d[i]) for i in range(v)]; self.SetRegisterUnsafe(0, R.Create(v, 32)); self.SetRegisterUnsafe(1, R.Create(500 + int(t) * 1237 % 4000 if v else 1, 32)); f = open('$TEST_OUT/$1.received.txt', 'a'); f.write('%.3f' % t + chr(10) if v else ''); f.close()"
  # sent packets: time and content behind the UDP header
  : > "$TEST_OUT/$1.sent.txt"
  hook network_device_send "b = machine.SystemBus; n = b.ReadWord($(addr uip_len)); f = open('$TEST_OUT/$1.sent.txt', 'a'); f.write('%.3f ' % $now + ''.join(['%02x' % b.ReadByte($(addr uip_buf)+i) for i in range(42, n)]) + chr(10)); f.close()"
}

locks="SDCard MIDIOUT UIP MIDIIN"   # in the order in which they have to be taken
# each time a lock is taken that the running task doesn't hold yet: which other ones does it
# hold? (Queue_t: pxMutexHolder at offset 4)
record_locks() {
  local l names=""
  for l in $locks; do names="$names('$l', $(addr x${l}Semaphore)),"; done
  : > "$TEST_OUT/locks.txt"; : > "$TEST_OUT/recorded.txt"
  hook xQueueTakeMutexRecursive "b = machine.SystemBus; r = self.GetRegisterUnsafe(0).RawValue; task = b.ReadDoubleWord($(addr pxCurrentTCB)); m = [(n, b.ReadDoubleWord(a)) for n, a in [$names]] if b.ReadDoubleWord(r + 4) != task else []; w = [n for n, h in m if h == r]; o = [n for n, h in m if h and b.ReadDoubleWord(h + 4) == task] if w else []; f = open('$TEST_OUT/locks.txt', 'a') if o else None; f.write('+'.join(o) + ' ' + w[0] + chr(10)) if f else None; f.close() if f else None"
}

delay=0x080f0000; sd_busy=0x10000000   # unused flash and CCM RAM
osc=$(packet midi); bundle=$(packet bundle)
{
  begin load
  # not IN1: in the emulation received bytes can get lost while the OUT of the same port
  # sends, see etc/renode/README.md
  cmd "set router 1 IN2 all OSC1 all"
  receive load "$osc" 400
  for (( i=0; i<200; ++i )); do midi2 0xb0 0x07 $(( i % 128 )); done
  run 0.5
  cmd "help"
  run 0.5
} > "$TEST_OUT/load.cmd" &&
{
  begin locks
  receive locks "$osc" 250
  record_locks
  midi 0xfa                              # start, clocks, stop: note off events are sent to OSC1
  for (( i=0; i<6; ++i )); do midi 0xf8; midi 0xb0 0x07 $i; done
  midi 0xfc
  run 0.25                               # until all note off events are sent
  poke seq_rec_enabled_ports 0xff; poke seq_rec_enabled_ports 0xff 1
  # the recorder writes the event of the OSC messages
  hook MID_FILE_WriteWord "r = self.GetRegisterUnsafe(0).RawValue; f = open('$TEST_OUT/recorded.txt', 'a'); f.write('%06x' % r + chr(10) if r == 0xb10155 else ''); f.close()"
  poke record_mode 1                     # received events are recorded
  run 0.05
  midi 0xfc; run 0.05                    # stops the recorder
  cmd "sdcard"
  cmd "set udpmon 2"
  for (( i=0; i<5; ++i )); do midi 0xb0 0x07 $i; run 0.01; done
  echo "cpu RemoveHooksAt $(addr xQueueTakeMutexRecursive)"   # slow, not needed anymore
  echo "cpu RemoveHooksAt $(addr network_device_send)"
  cmd "help"
} > "$TEST_OUT/locks.cmd" &&
{
  begin bundle
  receive bundle "$bundle" 1
  run 0.2
  cmd "set udpmon 2"
  echo "cpu RemoveHooksAt $(addr network_device_read)"
  echo "cpu RemoveHooksAt $(addr network_device_send)"
  receive bundle2 "$bundle" 1
  run 0.5
} > "$TEST_OUT/bundle.cmd" &&
{
  begin j16
  patch network_device_available 0x2001 0x4770
  # no packet is waiting: the end of network_device_packet_waiting(), behind the original call
  # of MIOS32_ENC28J60_PackageWaiting(), returns 0 (without chip it's undefined)
  echo "sysbus WriteDoubleWord $(addr network_device_packet_waiting 6) 0xbd082000"   # movs r0, #0; pop {r3, pc}
  # the emulated SD card answers at once, a real one needs some time: each SD command starts with
  # a delay of about 1 ms (code in the unused part of the flash, r3 tells that it's done)
  i=0
  for op in 0xf241 0x7370 0x3b01 0xd1fd 0xf645 0x235a 0xf8df 0xf000; do  # movw r3, #6000; loop: subs r3, #1;
    printf 'sysbus WriteWord 0x%08x %s\n' $(( delay + i )) $op            # bne loop; movw r3, #0x5a5a; ldr pc, =<function>
    i=$(( i + 2 ))
  done
  echo "sysbus WriteDoubleWord $(printf '0x%08x' $(( delay + 16 ))) $(addr MIOS32_SDCARD_SendSDCCmd 1)"
  : > "$TEST_OUT/j16.txt"
  log="f = open('$TEST_OUT/j16.txt', 'a'); f.write"
  # $sd_busy is 1 during this delay
  hook MIOS32_SDCARD_SendSDCCmd "from Antmicro.Renode.Peripherals.CPU import RegisterValue as R; d = self.GetRegisterUnsafe(3).RawValue != 0x5a5a; machine.SystemBus.WriteByte($sd_busy, 1 if d else 0); self.PC = R.Create($delay, 32) if d else self.PC; $log('SD' + chr(10) if d else ''); f.close()"
  hook MIOS32_ENC28J60_ReadETHReg "$log('ETH' + ('+SD' if machine.SystemBus.ReadByte($sd_busy) else '') + chr(10)); f.close()"
  cmd "sdcard"
  run 0.3
  echo "cpu RemoveHooksAt $(addr MIOS32_ENC28J60_ReadETHReg)"   # slow
  cmd "help"
} > "$TEST_OUT/j16.cmd" || exit 1

: > "$TEST_OUT/bundle2.received.txt"

pids=""
for t in load locks bundle j16; do
  renode_run "$elf" "$TEST_OUT/$t.cmd" "$TEST_OUT/renode_$t.log" & pids="$pids $!"
done
ok=1; for p in $pids; do wait $p || ok=0; done
[[ $ok == 1 ]] || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
renode_terminal_out "$TEST_OUT/load.midi.bin" > "$TEST_OUT/terminal.txt"
received=$(wc -l < "$TEST_OUT/load.received.txt")
forwarded=$(LC_ALL=C perl -0777 -ne '$n = () = /\x01\x55/g; print $n' "$TEST_OUT/load.midi.bin")  # without status byte: running status
sent=$(grep -c "00b007" "$TEST_OUT/load.sent.txt")
check "400 OSC messages received: $(( received )), forwarded to OUT1: $forwarded" $(( received == 400 && forwarded == received ))
check "200 CCs received at IN2, forwarded to OSC1: $sent" $(( sent == 200 ))
check "terminal still alive: 'help' is answered" $(grep -q 'this page' "$TEST_OUT/terminal.txt" && echo 1 || echo 0)

echo "Locks taken while others were held (<held> <taken>: count):"
sort "$TEST_OUT/locks.txt" | uniq -c | awk '{ print "  " $2 " " $3 ": " $1 }'
has() { grep -qE "^($1)\$" "$TEST_OUT/locks.txt" && echo 1 || echo 0; } # <regular expression>
recorded=$(grep -c . "$TEST_OUT/recorded.txt")
check "the test covers SDCard -> MIDIOUT, SDCard+MIDIOUT -> UIP, MIDIOUT -> UIP and recorded OSC events ($recorded)" \
  $(( $(has 'SDCard MIDIOUT') && $(has 'SDCard\+MIDIOUT UIP') && $(has 'MIDIOUT UIP') && recorded > 0 ))
renode_terminal_out "$TEST_OUT/locks.midi.bin" > "$TEST_OUT/terminal_locks.txt"
check "terminal still alive with UDP monitor" $(grep -q 'this page' "$TEST_OUT/terminal_locks.txt" && echo 1 || echo 0)
check "SDCard is taken first" $(( ! $(has '.* SDCard') ))
check "MIDIOUT isn't taken after UIP or MIDIIN" $(( ! $(has '.*(UIP|MIDIIN).* MIDIOUT') ))
check "UIP isn't taken after MIDIIN" $(( ! $(has '.*MIDIIN.* UIP') ))

# the order of the answers: D = patch block (sent in several packets), P = ping
for t in bundle:off bundle2:on; do
  n=$(grep -oE "f000007e44(0400|0f00f7)" "$TEST_OUT/${t%:*}.sent.txt" | sed 's/.*0400/D/; s/.*0f00f7/P/' | tr -d '\n')
  check "4 SysEx strings in a bundle (UDP monitor ${t#*:}), answers: ${n:-none}" $([[ "$n" == DPDP ]] && echo 1 || echo 0)
done

n() { grep -cx "$1" "$TEST_OUT/j16.txt"; } # <line>
check "J16: $(n SD) SD card commands, Ethernet chip accessed $(n ETH) times, during a command of the SD card: $(n ETH+SD)" \
  $(( $(n SD) > 20 && $(n ETH) > 100 && $(n ETH+SD) == 0 ))
renode_terminal_out "$TEST_OUT/j16.midi.bin" > "$TEST_OUT/terminal_j16.txt"
check "J16: SD card is read, terminal still alive" $(grep -q 'DEFAULT.MIO' "$TEST_OUT/terminal_j16.txt" && grep -q 'this page' "$TEST_OUT/terminal_j16.txt" && echo 1 || echo 0)
exit $fail
