#!/bin/bash
# Changes the network settings in the MIOS terminal on the virtual prototype
# (Renode, MBHP_CORE_STM32F4) and checks modules/uip_task_standard:
#  - "set dhcp on" can be repeated: it doesn't use up the UDP connections of
#    uIP (UIP_UDP_CONNS = 10), so that the 4 OSC connections are created
#  - "set dhcp off" releases the DHCP connection (otherwise the answer of a
#    server could overwrite the static addresses) and starts the services
#  - "set ip" and "set osc_remote" take effect
# There is no Ethernet chip in the emulation: DHCP and OSC packets aren't
# tested. The connections are read from uip_udp_conns (modules/uip/uip/uip.c).
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
read -r conns size <<< "$(arm-none-eabi-nm -S "$elf" | awk '$4 == "uip_udp_conns" { print $1, $2 }')"
[[ -n "$size" ]] || { echo "uip_udp_conns not found in $elf"; exit 1; }
size=$((16#$size))
midi="$TEST_OUT/midi_out1.bin"

cmd() { renode_terminal_cmd "$1"; echo 'emulation RunFor "00:00:00.2"'; }
conns() { echo "echo \"$1\""; echo "sysbus ReadBytes 0x$conns $size"; }

{ echo "sysbus.usart2 CreateFileBackend @$midi true"
  echo 'emulation RunFor "00:00:04"'
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do cmd "set dhcp on"; done
  cmd "set dhcp off"
  cmd "set ip 10.1.2.3"
  cmd "set osc_remote 2 10.1.2.4"
  conns CONNS_STATIC
  cmd "network"
  echo 'emulation RunFor "00:00:01"'
  cmd "set dhcp on"
  conns CONNS_DHCP
} > "$TEST_OUT/commands.txt"

renode_run "$elf" "$TEST_OUT/commands.txt" "$TEST_OUT/renode.log" || exit 1

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
# local ports and remote addresses of the open connections, sorted
# struct uip_udp_conn: ripaddr[4], lport (big endian), rport, ...
ports() {
  renode_bytes "$TEST_OUT/renode.log" "$1" | SIZE=$((size / 10)) perl -lane '
    my @b = map { hex } @F; my @p;
    for (my $i = 0; $i + 5 < @b; $i += $ENV{SIZE}) {
      my $port = $b[$i+4] * 256 + $b[$i+5];
      push @p, "$port:" . join(".", @b[$i..$i+3]) if $port; }
    print join(" ", sort @p);'
}
renode_terminal_out "$midi" > "$TEST_OUT/terminal.txt"
line() { grep -qxF -- "$1" "$TEST_OUT/terminal.txt" && echo 1 || echo 0; }

static=$(ports CONNS_STATIC)
dhcp=$(ports CONNS_DHCP)
echo "Connections, DHCP off: ${static:-none}"
echo "Connections, DHCP on:  ${dhcp:-none}"
answers=$(grep -c '^DHCP enabled - waiting' "$TEST_OUT/terminal.txt")
check "'set dhcp on': 13 commands answered (got: $answers)" $(( answers == 13 ))
check "no failed OSC connection" $(( $(grep -c 'FAILED to create connection' "$TEST_OUT/terminal.txt") == 0 ))
check "DHCP off: 4 OSC connections, no DHCP connection (port 68)" \
  $([[ $(echo "$static" | wc -w) -eq 4 && " $static" != *" 68:"* ]] && echo 1 || echo 0)
check "'set osc_remote 2': a connection to 10.1.2.4" $([[ "$static" == *":10.1.2.4"* ]] && echo 1 || echo 0)
check "'network': services running with the static address 10.1.2.3" \
  $(( $(line "Ethernet services running: yes") && $(line "DHCP: disabled") && $(line "IP address: 10.1.2.3") ))
check "DHCP on: exactly one DHCP connection (port 68)" $(( $(echo "$dhcp" | tr ' ' '\n' | grep -c '^68:') == 1 ))
exit $fail
