# Tests of the bootloader updater

Run them before you commit a change:

```
source ../../source_me_MBHP_CORE_STM32F4   # in bash, from this application folder
make test          # compile tests: MBHP_CORE_STM32F4 and MBHP_CORE_LPC17
make test-all      # also MBHP_CORE_STM32 (STM32F103), e.g. before a release
make test-virtual  # virtual prototype: the firmware in the Renode emulator
make test-device   # physical device via MIOS Studio (set MIOS32_TEST_DEVICE)
make upload        # the same: brings the updater onto the MIDIbox
```

| Level | Test | Checks | Fails when |
|---|---|---|---|
| compile | `tests/compile/memcheck.sh` | Builds the application per core and compares flash, RAM and the number of compiler warnings with `memusage_baseline.txt` | a build fails, flash or RAM grew, or there are new compiler warnings |
| compile | `tests/compile/static_check.sh` | Builds the application per core and compares each compiler warning of the make output (file, `-W` option and message, without the line number) with `static_check_baseline.txt` | a build fails, or a warning isn't in the baseline |
| compile | `tests/compile/bsl_image.sh` | The bootloader images of the updater (`bsl_image_*.inc`) have the same bytes as the images that every MIOS32 application links into flash sector 0 (`mios32/<family>/mios32_bsl_*.inc`); every image `app.c` includes is compared | an image differs, so the updater would install another bootloader than the applications carry |
| virtual | `tests/virtual/boot.sh` | Two runs in Renode (MBHP_CORE_STM32F4). 1: the linked bootloader is up-to-date: no update, flash unchanged, terminal `help`. 2: one byte of the bootloader is damaged before the start: the updater reports the mismatch, erases and programs sector 0 (Renode's flash controller), sector 0 is the image again, fastboot and USB name of the info range are kept; `set usb_name` + `store` write the new name, the code stays the same | a message, the flash content or the info range differ, or the firmware hangs |
| device | `tests/device/boot.sh` | Queries the MIDIbox at `MIOS32_TEST_DEVICE`, builds `project.hex` for its core, uploads it with MIOS Studio (batch mode), reads the updater's result after the start ("up-to-date" or "successfully updated"), the boot message and the help page of `help` | the core doesn't answer, the upload fails, the updater reports no result or an error, or the help page is missing |

**Caution with the device test:** the updater writes flash sector 0 (the
bootloader of the MIDIbox) if its bootloader differs from the image. Don't
power off the MIDIbox meanwhile. A damaged bootloader can only be installed
again with a JTAG/SWD programmer or the serial bootloader of the chip. The
test doesn't change the settings (fastboot, USB name, ...). Afterwards the
MIDIbox runs the updater: upload the application again (e.g. `make upload`
in its folder).

```
MIOS32_TEST_DEVICE="<part of the MIDI port name>" make test-device
```

Only the board must match (MIOS32_BOARD_STR of the query and of the
`.hex`); the application on the device doesn't matter. Without
`MIOS32_TEST_DEVICE` or MIOS Studio the device test is skipped, and it never
runs in GitHub CI.

Update the baselines only for an intended change, with
`bin/ci_memcheck.sh --all-cores --update bootloader/updater` and
`bin/ci_static_check.sh --all-cores --update bootloader/updater` (from the
repository root), and give the reason in the commit message.

The virtual prototype is described in `etc/renode/README.md`, the test
levels in `.github/instructions/mios32.todo.instructions.md` (MIOS32-TODO-2,
MIOS32-TODO-3) in the repository root.
