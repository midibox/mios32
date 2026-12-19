#!/bin/bash
# Runs the bootloader updater on the virtual prototype (Renode, MBHP_CORE_STM32F4)
# in two runs and checks:
#  1. bootloader up-to-date: every MIOS32 build links the same bootloader
#     into flash sector 0 (see compile/bsl_image), so the updater finds no
#     mismatch and doesn't write the flash; the terminal answers "help"
#  2. bootloader damaged: one byte of the bootloader in flash (0x08003a00,
#     unused padding, never executed) is changed before the start. The
#     updater finds the mismatch, erases sector 0 and programs the bootloader
#     again (FLASH_EraseSector/FLASH_ProgramHalfWord, emulated by Renode's
#     STM32F4 flash controller). Checked:
#      - the messages at the MIOS terminal (UART0 = MIDI OUT1, the updater
#        sends them to UART0 and USB0)
#      - sector 0 is the bootloader image again (bsl_image_STM32F4DISCOVERY.inc)
#      - the settings of the info range (0x08003f00..0x08003fff) are kept:
#        fastboot and a USB device name written before the start
#      - terminal "set usb_name" + "store": the new name is in flash, the
#        bootloader code is still the same
# The updater's messages: MIOS32_LCD_BOOT_MSG_LINE1, "Checking Bootloader...",
# "No mismatches found." / "Bootloader requires an update...",
# "The bootloader has been successfully updated!" (see app.c).
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
image="$APP_DIR/bsl_image_STM32F4DISCOVERY.inc"
boot_msg=$(sed -n 's/^#define MIOS32_LCD_BOOT_MSG_LINE1 "\([^"]*\)".*/\1/p' "$APP_DIR/mios32_config.h")

fail=0
check() { # <description> <ok: 0/1>
  if [[ $2 -eq 1 ]]; then echo "  ok      $1"; else echo "  FAILED  $1"; fail=1; fi
}
show() { sed -n '1,40p' "$1" | sed 's/^/  | /'; }
has() { grep -qxF "$2" "$1" && echo 1 || echo 0; }

# the bootloader image and the flash content as hex bytes, one per line
grep -o '0x[0-9a-fA-F][0-9a-fA-F]' "$image" | tr 'A-F' 'a-f' > "$TEST_OUT/bsl_image.txt"
flash() { # <log> <marker>: sector 0 (16 KB) read after <marker>
  renode_bytes "$1" "$2" | tr ' ' '\n' | grep . | tr 'A-F' 'a-f'
}
# bytes outside of the info range (0x3f00..0x3fff), which the updater doesn't compare
code() { sed -n '1,16128p' "$1"; }

# the commands to read the flash of the bootloader (sector 0)
read_flash() { echo "echo \"$1\""; echo "sysbus ReadBytes 0x08000000 16384"; }

###############################################################################
# run 1: the linked bootloader is up-to-date
###############################################################################
midi1="$TEST_OUT/midi_out1_uptodate.bin"
{
  echo "sysbus.usart2 CreateFileBackend @$midi1 true"
  echo 'emulation RunFor "00:00:06"'
  read_flash FLASH_UPTODATE
  renode_terminal_cmd help
  echo 'emulation RunFor "00:00:01"'
  for cmd in "set lcd_type CLCD_PP" "set lcd_type nonsense" "set lcd_type"; do
    renode_terminal_cmd "$cmd"
    echo 'emulation RunFor "00:00:00.5"'
  done
} > "$TEST_OUT/commands_uptodate.txt"
renode_run "$elf" "$TEST_OUT/commands_uptodate.txt" "$TEST_OUT/renode_uptodate.log" || exit 1
renode_terminal_out "$midi1" > "$TEST_OUT/terminal_uptodate.txt"
echo "Run 1 (bootloader up-to-date), terminal:"
show "$TEST_OUT/terminal_uptodate.txt"

check "boot message '$boot_msg' at the terminal" $(has "$TEST_OUT/terminal_uptodate.txt" "$boot_msg")
check "'Checking Bootloader...'" $(has "$TEST_OUT/terminal_uptodate.txt" "Checking Bootloader...")
check "'No mismatches found.' and 'The bootloader is up-to-date!'" \
  $(( $(has "$TEST_OUT/terminal_uptodate.txt" "No mismatches found.") && $(has "$TEST_OUT/terminal_uptodate.txt" "The bootloader is up-to-date!") ))
check "no update started" $(grep -q 'requires an update' "$TEST_OUT/terminal_uptodate.txt" && echo 0 || echo 1)
flash "$TEST_OUT/renode_uptodate.log" FLASH_UPTODATE > "$TEST_OUT/flash_uptodate.txt"
check "flash sector 0 is the bootloader image ($(wc -l < "$TEST_OUT/flash_uptodate.txt" | tr -d ' ') bytes read)" \
  $(cmp -s <(code "$TEST_OUT/flash_uptodate.txt") <(code "$TEST_OUT/bsl_image.txt") && echo 1 || echo 0)
check "terminal: 'help' answers with 'Welcome to $boot_msg!'" $(has "$TEST_OUT/terminal_uptodate.txt" "Welcome to $boot_msg!")
check "terminal: the help page lists the commands, from 'set fastboot' to 'help'" \
  $(grep -q '^  set fastboot ' "$TEST_OUT/terminal_uptodate.txt" && grep -q '^  help: *this page' "$TEST_OUT/terminal_uptodate.txt" && echo 1 || echo 0)
check "terminal: 'set lcd_type CLCD_PP' answers 'LCD type set to 0x02 (CLCD_PP)'" \
  $(grep -qF "LCD type set to 0x02 (CLCD_PP) after 'store'!" "$TEST_OUT/terminal_uptodate.txt" && echo 1 || echo 0)
check "terminal: 'set lcd_type nonsense' and 'set lcd_type' (no value) are rejected twice" \
  $([[ $(grep -cF "Expecting LCD type between 0x00 and 0xff" "$TEST_OUT/terminal_uptodate.txt") -eq 2 ]] && echo 1 || echo 0)

###############################################################################
# run 2: a damaged bootloader is updated
###############################################################################
midi2="$TEST_OUT/midi_out1_update.bin"
name="MIOS32 CI"
{
  echo "sysbus.usart2 CreateFileBackend @$midi2 true"
  echo "sysbus WriteByte 0x08003a00 0x00"   # damage the bootloader (unused padding, 0xff)
  # a USB device name in the info range (0x08003fe0), kept by the update
  i=0; for c in $(printf 'TEST' | od -An -v -tx1); do
    printf 'sysbus WriteByte 0x%08x 0x%s\n' $(( 0x08003fe0 + i )) "$c"; i=$(( i + 1 ))
  done
  echo 'emulation RunFor "00:00:10"'
  read_flash FLASH_UPDATED
  renode_terminal_cmd "set usb_name $name"
  echo 'emulation RunFor "00:00:00.5"'
  renode_terminal_cmd store
  echo 'emulation RunFor "00:00:05"'
  read_flash FLASH_STORED
} > "$TEST_OUT/commands_update.txt"
renode_run "$elf" "$TEST_OUT/commands_update.txt" "$TEST_OUT/renode_update.log" || exit 1
renode_terminal_out "$midi2" > "$TEST_OUT/terminal_update.txt"
echo "Run 2 (damaged bootloader), terminal:"
show "$TEST_OUT/terminal_update.txt"

check "'Mismatch at address 0x3a00'" $(has "$TEST_OUT/terminal_update.txt" "Mismatch at address 0x3a00")
check "'Bootloader requires an update...' and 'Starting Update - don't power off!!!'" \
  $(( $(has "$TEST_OUT/terminal_update.txt" "Bootloader requires an update...") && $(has "$TEST_OUT/terminal_update.txt" "Starting Update - don't power off!!!") ))
check "'The bootloader has been successfully updated!'" $(has "$TEST_OUT/terminal_update.txt" "The bootloader has been successfully updated!")
check "no retries or errors" $(grep -q -E 'retry|failed|Oh-oh' "$TEST_OUT/terminal_update.txt" && echo 0 || echo 1)

flash "$TEST_OUT/renode_update.log" FLASH_UPDATED > "$TEST_OUT/flash_updated.txt"
check "flash sector 0 is the bootloader image again (byte 0x3a00: $(sed -n "$(( 0x3a00 + 1 ))p" "$TEST_OUT/flash_updated.txt"))" \
  $(cmp -s <(code "$TEST_OUT/flash_updated.txt") <(code "$TEST_OUT/bsl_image.txt") && echo 1 || echo 0)
info() { # <flash file> <offset> <count>: bytes of the info range
  sed -n "$(( 0x3f00 + $2 + 1 )),$(( 0x3f00 + $2 + $3 ))p" "$1" | xargs
}
check "info range kept: fastboot (0x3fd2: $(info "$TEST_OUT/flash_updated.txt" 0xd2 2), expected 0x42 0x01)" \
  $([[ "$(info "$TEST_OUT/flash_updated.txt" 0xd2 2)" == "0x42 0x01" ]] && echo 1 || echo 0)
usb_name() { # <flash file>: the USB device name of the info range
  info "$1" 0xe0 32 | perl -ne 'print map { $_ = hex; $_ >= 0x20 && $_ < 0x80 ? chr : "" } split /\s+/; print "\n"' | sed 's/[^ -~].*//'
}
check "info range kept: USB device name '$(usb_name "$TEST_OUT/flash_updated.txt")' (expected 'TEST')" \
  $([[ "$(usb_name "$TEST_OUT/flash_updated.txt")" == TEST ]] && echo 1 || echo 0)

check "terminal: 'set usb_name $name' and 'store' answer 'New settings stored.'" $(has "$TEST_OUT/terminal_update.txt" "New settings stored.")
flash "$TEST_OUT/renode_update.log" FLASH_STORED > "$TEST_OUT/flash_stored.txt"
check "store: USB device name '$(usb_name "$TEST_OUT/flash_stored.txt")' in flash (expected '$name')" \
  $([[ "$(usb_name "$TEST_OUT/flash_stored.txt")" == "$name" ]] && echo 1 || echo 0)
check "store: the bootloader code is unchanged" \
  $(cmp -s <(code "$TEST_OUT/flash_stored.txt") <(code "$TEST_OUT/bsl_image.txt") && echo 1 || echo 0)
exit $fail
