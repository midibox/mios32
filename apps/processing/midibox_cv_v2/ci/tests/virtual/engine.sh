#!/bin/bash
# Checks the sound engine and the patch handling of MIDIbox CV V2 on the virtual
# prototype (Renode, MBHP_CORE_STM32F4):
#  - internal clock: 120 BPM with each update rate (the clock outputs at DOUT SR2 send
#    24 pulses per quarter note: 96 ppqn with divider 4), pulse width 2 ms
#  - patches of all 4 banks can be loaded (NRPN 0x3c22). In the patches of the image
#    (ci/bin/sdcard.py) CV1 receives different MIDI channels
#  - the MIDI port switches of a channel: IN1 only depends on IN1, not on USB1
#  - an encoder of the LRE module changes the speed of this encoder, not of another one
#  - wrong lines in MBCV_HW.CV2 don't stop the application
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"
source "$CI_DIR/bin/cv_lib.sh"

cv_build || exit $?
{ printf 'LRE3_ENC1 1 0 DETENTED2\nWS2812_LED1 1 FOO\nWS2812_LED1 1\nAOUT_IF\n'; cat "$APP_DIR/hwcfg/standard/MBCV_HW.CV2"; } > "$TEST_OUT/MBCV_HW.CV2"
cv_sdcard 4 "$TEST_OUT/MBCV_HW.CV2" || exit 1

note() { gate $1_0; midi $(( 0x8f + $2 )) 0x3c 0x7f; gate $1_1; midi $(( 0x8f + $2 )) 0x3c 0x00; } # <marker> <channel>
mark() { echo "echo \"time_$1\""; echo "machine ElapsedVirtualTime"; }
enc() { for a in "Press $1" "Press $(( $1 + 1 ))" "Release $1" "Release $(( $1 + 1 ))"; do echo "sysbus.spi2.srio $a"; run 00.01; done; } # <pin>
{ cv_start
  run 06.5
  for b in 0 1 2 3; do nrpn 0x3c22 $(( b * 128 + 1 )); run 00.2; lcd LCD$b; note own$b $(( b * 2 + 2 )); note other$b $(( b * 2 + 1 )); done
  nrpn 0x0000 0; note usb_off 8                 # CV1 (now channel 8): USB1 off, IN1 on
  nrpn 0x0000 1; nrpn 0x0004 0; note in_off 8   # USB1 on, IN1 off
  renode_trace "$elf" MIOS32_ENC_ConfigSet "$TEST_OUT/enc.txt" || exit 1
  enc 16; enc 16                                # LRE1_ENC1: SR 3, pin 0
  # only the clock outputs (shift register 1, counted from 0): a file access for each of them takes too long
  echo "cpu AddHook $(addr MIOS32_DOUT_SRSet) \"if self.GetRegisterUnsafe(0).RawValue == 1: f = open('$TEST_OUT/dout.txt', 'a'); f.write('%.3f 1 %x' % (machine.LocalTimeSource.ElapsedVirtualTime.TotalMilliseconds, self.GetRegisterUnsafe(1).RawValue) + chr(10)); f.close()\""
  for r in 5 1 8; do
    renode_terminal_cmd "set update_rate $r"; run 00.1; mark start$r; run 00.5; mark end$r
  done
} > "$TEST_OUT/commands.txt"
cv_run || exit 1

ms() { renode_value "$TEST_OUT/renode.log" "time_$1" | sed -E 's/.*:([0-9]+)\.([0-9]{3}).*/\1\2/; s/^0*//'; }
renode_terminal_out "$out1" > "$TEST_OUT/terminal.txt"
for b in 0 1 2 3; do
  name="$(printf "\\x$(( 41 + b ))")002"; main=$(lcd_text LCD$b | head -1)
  check "patch $name is loaded and displayed: '$main'" \
    $(( $(has "$main" "$name") && $(pin own${b}_0) == 0 && $(pin own${b}_1) == 1 && $(pin other${b}_1) == 0 ))
done
check "USB1 switched off, IN1 on: the note of IN1 is played" $(( $(pin usb_off_1) == 1 ))
check "USB1 switched on, IN1 off: the note of IN1 is ignored" $(( $(pin in_off_1) == 0 ))
e=$(awk '{ print strtonum("0x" $2) }' "$TEST_OUT/enc.txt" 2>/dev/null || perl -ane 'print hex($F[1]), "\n"' "$TEST_OUT/enc.txt")
e=$(echo $e)
check "LRE1_ENC1 (encoder 4): speed of this encoder is changed (changed: ${e:-none})" $([[ "$e" == 4 ]] && echo 1 || echo 0)
for r in 5 1 8; do
  # bit 1: first clock output; r0: shift register 1 (counted from 0)
  read -r freq width <<< "$(perl -ane 'BEGIN { ($a, $b) = ('$(ms start$r)', '$(ms end$r)') } next if $F[0] < $a || $F[0] > $b || hex($F[1]) != 1;
    $v = hex($F[2]) & 2; if( defined $p && $v && !$p ) { push @t, $F[0]; $on = $F[0] } if( $p && !$v && $on ) { push @w, $F[0] - $on } $p = $v;
    END { printf "%.1f %.1f", @t > 1 ? 1000 * (@t - 1) / ($t[-1] - $t[0]) : 0, @w ? eval(join "+", @w) / @w : 0 }' "$TEST_OUT/dout.txt")"
  # 120 BPM * 24 / 60 s = 48 Hz
  check "update rate $(( r * 500 )) Hz: clock output with $freq Hz (120 BPM: 48), pulse width $width ms (2)" \
    $(awk -v f="$freq" -v w="$width" -v r=$r 'BEGIN { print (f > 46.5 && f < 49.5 && w >= 1.9 && w <= 2 + 2.1/r) }')
done
exit $fail
