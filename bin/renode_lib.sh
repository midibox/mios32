#!/bin/bash
###############################################################################
# renode_lib.sh: helper functions for tests with the virtual prototype
# (Renode emulator), sourced by the tests in <app>/ci/tests/virtual/*.sh
#
#   source "$MIOS32_PATH/bin/renode_lib.sh"
#
#   renode_build <core>
#       builds the application ($APP_DIR) for <core> into $TEST_OUT/<core>
#       (project.hex and the application's project_build aren't touched);
#       prints the path of project.elf
#   renode_run <elf> <commands> <log>
#       starts the firmware <elf> in Renode on the platform of the core
#       (etc/renode/$RENODE_BOARD.repl, default MBHP_CORE_STM32F4) with the
#       SD card image $RENODE_SDCARD (default: a new, empty FAT16 card made
#       by bin/mkfatimg.py; Renode doesn't change the image), and
#       runs the Renode monitor commands of the file <commands>; the output
#       (without colours) goes to <log>. Returns 1 if Renode failed, a
#       command failed (Renode is stopped then) or the run took longer than
#       $RENODE_TIMEOUT seconds (default 600)
#   renode_value <log> <marker>
#       prints the output line that follows the line <marker> in <log>;
#       in the commands: echo "<marker>" before the command that prints
#       the value
#   renode_trace <elf> <function> <file>
#       prints a monitor command for the commands file: each call of the
#       firmware function <function> appends a line to <file>:
#         <emulated time in ms> <r0> <r1> <r2> <r3>   (hex, the first 4 arguments)
#       e.g. to see the MIDI events of a sequencer, also for ports that
#       aren't emulated (USB)
#   renode_bytes <log> <marker>
#       prints the array that follows <marker> (sysbus ReadBytes) as hex bytes
#   renode_text <log> <marker> <columns>
#       prints that array as text lines of <columns> characters (bit 7 ignored),
#       e.g. an LCD buffer
#   renode_lcd_trace <elf> <file>
#       prints monitor commands for the commands file that record the LCD
#       output of the firmware (calls of MIOS32_LCD_*, character LCDs) in
#       <file>, for applications without an own LCD buffer (e.g. MIDIbox NG)
#   renode_lcd_text <file> <ms> [<columns> [<lines> [<device>]]]
#       prints the LCD content at the emulated time <ms> from this record
#       (default: 40 columns, 2 lines, device 0); special characters (0..7,
#       e.g. bars) are shown as '*'
#   renode_j10_open
#       prints monitor commands that set the J10 inputs to high level, like
#       the pull-ups do on the hardware (Renode reads 0). Needed at the start
#       by applications that use J10, e.g. the SCS menu buttons (modules/scs)
#   renode_terminal_cmd <command> [<device id>]
#       prints monitor commands that send <command> as MIOS terminal command
#       (MIOS32 debug SysEx F0 00 00 7E 32 <id> 0D 00 <command> \n F7, like
#       MIOS Studio) to MIDI IN1 (UART0), one byte per ms; device id
#       default 0
#   renode_upload <file> <path>
#       prints monitor commands that write the local <file> to <path> on the SD
#       card, with the protocol of the MIOS Filebrowser (MIDI IN1)
#   renode_terminal_out <midi file>
#       prints the terminal output (debug SysEx strings F0 00 00 7E 32 <id> 0D
#       40 <text> F7) in the MIDI OUT bytes of <midi file> (CreateFileBackend);
#       one line per message; realtime bytes (e.g. MIDI clock) within the
#       SysEx are skipped. The
#       firmware answers on the port that received the command (OUT1)
#
# Useful monitor commands for the commands file:
#   emulation RunFor "00:00:01.5"     run 1.5 s of emulated time
#   sysbus.usart2 WriteChar 0x90      send a byte to MIDI IN1 (UART0)
#   sysbus.usart2 CreateFileBackend @<file> true
#                                     write MIDI OUT1 (UART0) bytes into <file>
#   sysbus ReadDoubleWord 0x40020C14  read a register or a variable
#   sysbus.spi2.srio Press <pin>      press the button at DIN <pin> (Release:
#                                     release it; DoutPin <pin>: LED state)
#   sysbus.spi2.srio Matrix 1 1       8x8 button matrix: rows selected by DOUT
#                                     SR1, columns at DIN SR1; then
#                                     MatrixPress/MatrixRelease <row*8+column>;
#                                     more matrices: see etc/renode/MIOS32_SRIO.cs
#   echo "<marker>"                   mark the next value for renode_value
#
# The firmware boots like on the hardware: bootloader, then application.
# The "fastboot" option of the bootloader is enabled (RENODE_FASTBOOT=0: the
# bootloader waits for an upload request first, as without fastboot).
# The emulated CPU executes 20 MIPS (RENODE_MIPS): the firmware sees the real
# timing (timers and SysTick run with the clocks of the chip), but busy-wait
# loops need less host time. Renode is installed by bin/renode_get.sh.
###############################################################################

RENODE_BOARD="${RENODE_BOARD:-MBHP_CORE_STM32F4}"
RENODE_TIMEOUT="${RENODE_TIMEOUT:-600}"
RENODE_MIPS="${RENODE_MIPS:-20}"
RENODE_FASTBOOT="${RENODE_FASTBOOT:-1}"

renode_build() {
  local core="$1"
  local T="$TEST_OUT/$core"
  local O="$T/project_build/p"
  mkdir -p "$O"
  (
    source "$MIOS32_PATH/source_me_$core"
    cd "$APP_DIR" || exit 1
    make -s PROJECT_OUT="$O" dirs > /dev/null 2>&1
    make -s -j"${JOBS:-10}" KEEP_HEX=1 PROJECT_OUT="$O" "$O/project.elf" > "$T/build.log" 2>&1
  ) || { echo "ERROR: build for $core failed, see $T/build.log" >&2; return 1; }
  echo "$O/project.elf"
}

renode_run() {
  local elf="$1" commands="$2" log="$3"
  local renode
  renode=$("$MIOS32_PATH/bin/renode_get.sh") || return 1
  local resc="${log%.*}.resc"
  # SD card at J16 (SPI1, chip select RC1): the image of $RENODE_SDCARD, or a new, empty
  # FAT16 card. Renode works on a copy, the image isn't changed
  local sdimg="${RENODE_SDCARD:-${log%.*}.sdcard.img}"
  if [[ -z "${RENODE_SDCARD:-}" ]]; then
    python3 "$MIOS32_PATH/bin/mkfatimg.py" "$sdimg" 64 || return 1
  fi
  local sdrepl="${log%.*}.sdcard.repl"
  printf 'sdCard: SD.MIOS32_SDCard @ spi1mux 0\n    imageFile: "%s"\n    capacity: %d\n' \
    "$sdimg" "$(wc -c < "$sdimg")" > "$sdrepl"
  {
    echo "include @$MIOS32_PATH/etc/renode/MIOS32_SRIO.cs"    # model of the SRIO chain
    echo "include @$MIOS32_PATH/etc/renode/MIOS32_SDCard.cs"  # SD card with the read timing of real cards
    echo "mach create \"$RENODE_BOARD\""
    echo "machine LoadPlatformDescription @$MIOS32_PATH/etc/renode/$RENODE_BOARD.repl"
    echo "machine LoadPlatformDescription @$MIOS32_PATH/etc/renode/${RENODE_BOARD}_srio.repl"
    echo "machine LoadPlatformDescription @$sdrepl"
    echo "sysbus LoadELF @$elf"
    # boot like the hardware: the bootloader (linked into project.elf, flash
    # sector 0) starts from the reset vector and then starts the application.
    # Fastboot in the bootloader info block (as "set fastboot 1" of the
    # bootloader updater): no wait phase for an upload request
    echo "cpu VectorTableOffset 0x08000000"
    if [[ "$RENODE_FASTBOOT" == 1 ]]; then
      echo "sysbus WriteByte 0x08003fd2 0x42"  # MIOS32_SYS_ADDR_FASTBOOT_CONFIRM
      echo "sysbus WriteByte 0x08003fd3 0x01"  # MIOS32_SYS_ADDR_FASTBOOT
    fi
    echo "cpu PerformanceInMips $RENODE_MIPS"
    echo "logLevel 3"                          # errors only
    cat "$commands"
    echo
    echo "quit"
  } > "$resc"
  # Renode runs from its own folder, the platform files are found there.
  # If a command fails, Renode stops the commands and waits at its prompt:
  # the log is watched, and Renode is stopped on an error or the timeout
  local raw="${log%.*}.raw"
  ( cd "$(dirname "$renode")" &&
    exec "$renode" --disable-gui --console --plain -e "include @$resc" < /dev/null > "$raw" 2>&1 ) &
  local pid=$! secs=0 err=""
  touch "$raw"
  while kill -0 $pid 2>/dev/null; do
    if grep -q -E "There was an error executing command|No such command or device|Could not find file|Python runtime error" "$raw"; then
      err="a Renode command failed"; break
    fi
    if [[ $secs -ge $RENODE_TIMEOUT ]]; then
      err="timeout after ${RENODE_TIMEOUT}s"; break
    fi
    sleep 1; secs=$(( secs + 1 ))
  done
  if [[ -n "$err" ]]; then
    kill $pid 2>/dev/null; sleep 1; kill -9 $pid 2>/dev/null
  fi
  wait $pid 2>/dev/null
  local rc=$?
  perl -pe 's/\e\[[0-9;]*m//g; s/\r//g' "$raw" > "$log"
  rm -f "$raw"
  if [[ -z "$err" ]] && grep -q -E "There was an error executing command|No such command or device|Could not find file|Python runtime error" "$log"; then
    err="a Renode command failed"
  fi
  if [[ -n "$err" ]]; then
    echo "ERROR: $err, see $log" >&2
    return 1
  fi
  if [[ $rc -ne 0 ]]; then
    echo "ERROR: Renode exited with code $rc, see $log" >&2
    return 1
  fi
  return 0
}

renode_value() {
  awk -v m="$2" 'f { print; exit } $0 == m { f = 1 }' "$1"
}

# renode_bytes <log> <marker>
#   prints the bytes of the array that follows the line <marker> in <log>
#   (output of "sysbus ReadBytes <address> <count>"), as hex, one line
renode_bytes() {
  awk -v m="$2" '
    f && /\]/ { exit }
    f { gsub(/[ ,\[]/, " "); printf "%s", $0 }
    $0 == m { f = 1 }' "$1" | xargs
}

# renode_text <log> <marker> <columns>
#   prints the bytes of renode_bytes as text lines of <columns> characters;
#   bit 7 is ignored (SEQ_LCD and MIOS32_LCD use it as "already sent" flag)
renode_text() {
  local cols="$3"
  renode_bytes "$1" "$2" | perl -ne '
    my $cols = '"$cols"'; my $s = "";
    for (split) { my $c = hex($_) & 0x7f; $s .= ($c >= 0x20 && $c < 0x7f) ? chr($c) : " "; }
    print substr($s, $_, $cols), "\n" for map { $_ * $cols } 0 .. int((length($s) - 1) / $cols);'
}

renode_trace() {
  local elf="$1" func="$2" file="$3"
  local addr
  addr=$(arm-none-eabi-nm "$elf" | awk -v f="$func" '$3 == f && ($2 == "T" || $2 == "t") { print $1; exit }')
  [[ -n "$addr" ]] || { echo "ERROR: function $func not found in $elf" >&2; return 1; }
  : > "$file"
  # one line of Python, compiled once by Renode (execfile() per call is slow)
  echo "cpu AddHook 0x$addr \"r = [self.GetRegisterUnsafe(i).RawValue for i in range(4)]; f = open('$file', 'a'); f.write('%.3f %08x %08x %08x %08x' % (machine.LocalTimeSource.ElapsedVirtualTime.TotalMilliseconds, r[0], r[1], r[2], r[3]) + chr(10)); f.close()\""
}

renode_lcd_trace() {
  local elf="$1" file="$2" func addr args
  : > "$file"
  # one line per call: <ms> <function> <arguments>
  for func in DeviceSet Clear CursorSet PrintChar; do
    addr=$(arm-none-eabi-nm "$elf" | awk -v f="MIOS32_LCD_$func" '$3 == f { print $1; exit }')
    [[ -n "$addr" ]] || { echo "ERROR: function MIOS32_LCD_$func not found in $elf" >&2; return 1; }
    echo "cpu AddHook 0x$addr \"r = [self.GetRegisterUnsafe(i).RawValue for i in range(2)]; f = open('$file', 'a'); f.write('%.3f $func %d %d' % (machine.LocalTimeSource.ElapsedVirtualTime.TotalMilliseconds, r[0], r[1]) + chr(10)); f.close()\""
  done
}

renode_lcd_text() {
  perl -e '
    my ($file, $ms, $cols, $lines, $device) = @ARGV;
    my @lcd = map { " " x $cols } 1 .. $lines;
    my ($dev, $x, $y) = (0, 0, 0);
    open(my $f, "<", $file) or die "$file: $!\n";
    while( <$f> ) {
      my ($t, $func, $a, $b) = split;
      last if $t > $ms;
      if( $func eq "DeviceSet" )    { $dev = $a; }
      elsif( $func eq "Clear" )     { ($x, $y) = (0, 0); @lcd = map { " " x $cols } 1 .. $lines if $dev == $device; }
      elsif( $func eq "CursorSet" ) { ($x, $y) = ($a & 0xffff, $b & 0xffff); }
      elsif( $func eq "PrintChar" ) {
        $a &= 0xff;
        my $c = $a < 8 ? "*" : ($a >= 0x20 && $a < 0x7f) ? chr($a) : " ";
        substr($lcd[$y], $x, 1) = $c if $dev == $device && $y < $lines && $x < $cols;
        ++$x;
      }
    }
    print "$_\n" for @lcd;' "$1" "$2" "${3:-40}" "${4:-2}" "${5:-0}"
}

renode_j10_open() {
  local pin
  for pin in 8 9 10 11 12 13 14 15; do echo "sysbus.gpioPortE OnGPIO $pin true"; done   # J10A
  for pin in 13 14 15; do echo "sysbus.gpioPortC OnGPIO $pin true"; done                 # J10B
  for pin in 2 4 5 6 7; do echo "sysbus.gpioPortE OnGPIO $pin true"; done
}

renode_sysex_cmd() { # <command> <device id> <type: 0x00 terminal, 0x01 filebrowser>
  local b
  for b in 0xf0 0x00 0x00 0x7e 0x32 $(printf '0x%02x' "$2") 0x0d $3 \
           $(printf '%s\n' "$1" | od -An -v -tx1 | sed 's/[0-9a-f][0-9a-f]/0x&/g') 0xf7; do
    echo "sysbus.usart2 WriteChar $b"
    echo 'emulation RunFor "00:00:00.001"'   # like MIDI: 0.32 ms per byte
  done
}

renode_terminal_cmd() { renode_sysex_cmd "$1" "${2:-0}" 0x00; }

renode_upload() {
  local hex pos=0
  hex=$(od -An -v -tx1 "$1" | tr -d ' \n' | tr a-f A-F)
  echo "sysbus.usart2 WriteChar 0xf7"        # F7 of the previous command could be lost, see README.md
  renode_sysex_cmd "write $2 $(( ${#hex} / 2 ))" 0 0x01
  echo 'emulation RunFor "00:00:00.1"'
  while (( pos < ${#hex} )); do
    echo "sysbus.usart2 WriteChar 0xf7"
    renode_sysex_cmd "writedata $(printf '%08X' $(( pos / 2 ))) ${hex:pos:64}" 0 0x01
    echo 'emulation RunFor "00:00:00.03"'
    pos=$(( pos + 64 ))
  done
  echo 'emulation RunFor "00:00:00.3"'
}

renode_terminal_out() {
  LC_ALL=C perl -0777 -ne '
    s/[\xf8-\xff]//g;                     # realtime bytes may come anywhere
    while( /\xf0\x00\x00\x7e\x32.\x0d\x40([^\xf0\xf7]*)\xf7/gs ) {
      my $l = $1; $l =~ s/[\x00-\x08\x0b-\x1f\x7f]//g; $l =~ s/\s+$//;
      print "$l\n";                       # one line per message, without control chars
    }' "$1"
}
