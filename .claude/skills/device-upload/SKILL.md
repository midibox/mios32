---
name: device-upload
description: "Upload a MIOS32 firmware to a physical MIDIbox core module or run its device tests (make upload, make test-device, MIOS Studio --batch --upload_hex, bin/device_lib.sh). Mandatory before every upload: board check and virtual prototype first."
argument-hint: "[app-dir]"
---

Bring a firmware onto a physical MIDIbox (core module via USB MIDI) with
MIOS Studio in batch mode, safely. The short rules are also in
`.github/instructions/mios32.instructions.md` ("Physical devices"); this
skill has the details.

## Before the upload

1. **Was it asked for?** Upload or run device tests only when the
   maintainer asked for it in this task. A firmware that writes flash
   outside the application area (e.g. the bootloader updater writes sector 0
   with the bootloader) needs an explicit OK for exactly that.
2. **Virtual prototype first.** Run `make test-virtual` in the application
   folder (MBHP_CORE_STM32F4, Renode). The changed firmware must boot and
   answer terminal commands there (the virtual tests send `help` with
   `renode_terminal_cmd` and check the help page with `renode_terminal_out`,
   see `etc/renode/README.md`). Without a virtual test for this, don't
   upload.
   Reason: a firmware that hangs during initialisation can't answer the
   upload request of MIOS Studio any more. Then the MIDIbox can only be
   updated again after opening it and starting the bootloader with the
   bootloader button. The virtual test makes sure that the application is
   responsive, so the next update is possible.
   Limit: Ethernet and USB aren't emulated, so a crash after e.g. the DHCP
   answer isn't found. Example: `apps/examples/ethernet/webserver` passed in
   Renode and hung on the core (2027-01-01). Before the upload of an
   application which hasn't been run on hardware for a long time, or which
   didn't compile, tell the maintainer that a reset at the core can be
   necessary, and ask.
   Recovery of a MBHP_CORE_STM32F4 which hangs: the maintainer holds the blue
   User button and presses Reset (the bootloader waits while the button is
   held). The bootloader reports `STM32F4DISCOVERY` as board, so
   `device_upload` refuses. Compare the serial number of the query with an
   earlier query of this core; if it is the same, `--upload_hex` may be called
   directly on request of the maintainer.
3. **Board check.** Never upload a `.hex` to a core module of another
   board: a firmware for another `MBHP_CORE_*` board must not reach the
   device (wrong MCU, pins and memory layout). Ask the device for its board:
   `/Applications/MIOS_Studio.app/Contents/MacOS/MIOS_Studio --batch --query`
   (Linux: `MIOS_Studio --batch --query`) prints e.g.
   `Board: MBHP_CORE_STM32F4`. This line comes from the application on the
   device: `MIOS32_MIDI_SYSEX_Cmd_Query()` (`mios32/common/mios32_midi.c`)
   sends `MIOS32_BOARD_STR`, which is the `$(BOARD)` of its build
   (`-DMIOS32_BOARD_STR` in `mios32/mios32.mk`). Upload only a build for
   exactly this board (`source_me_<board>`). Scripts use `device_upload` of
   `bin/device_lib.sh`: it queries the board right before the upload and
   also checks that the `.hex` contains this `MIOS32_BOARD_STR`; if anything
   doesn't match, nothing is uploaded. Never call `--upload_hex` directly in
   a test.
   Another application for the same board may be uploaded (e.g. MIDIbox SEQ
   V4 Lite onto a MBHP_CORE_STM32F4 that runs MIDIbox SEQ V4): only the
   board decides, not the application on the device.
   What the emulator can't show, so a passed virtual test is no proof: DMA
   transfers from/to the CCM RAM of the STM32F4 (they never finish on the
   chip), the timing of real SD cards, and the wiring. Be prepared for a
   hanging core after changes of drivers.
4. `MIOS_Studio --help` without `--batch` opens the GUI and doesn't return:
   always pass `--batch`.

## Upload and device tests

- Device tests use `bin/device_lib.sh`: the installed MIOS Studio in batch
  mode (`--batch`, see `tools/mios_studio/README.md`): MacOS
  `/Applications/MIOS_Studio.app/Contents/MacOS/MIOS_Studio`, Linux
  `MIOS_Studio` in PATH (`xvfb-run` without display), Windows
  `MIOS_Studio.exe` in PATH from a shell with a Windows console (untested);
  `MIOS_STUDIO=<binary>` overrides it. `MIOS32_TEST_DEVICE` is a part of the
  MIDI port name (e.g. "MIDIbox SEQ V4+"). A device test replaces the
  firmware of the device by the build of the working copy (built in
  `TEST_OUT`) for the board the device reports, and uploads it only with
  `device_upload` (board check, see above). `make upload` runs the device
  tests. After a boot the core also sends its own messages to the terminal
  (e.g. "Init DHCP"): look for the expected lines, don't rely on their
  position. Example: `apps/sequencers/midibox_seq_v4/ci/tests/device/boot.sh`.
- Upload with `make upload` (runs the device tests of the application,
  which build in a temporary folder and upload with `device_upload`) or
  `make test-device`, with `MIOS32_TEST_DEVICE=<part of the MIDI port name>`.
- `MIOS32_TEST_DEVICE`: the port name is set by the application or its
  configuration; a core with default settings is called "MIOS32". MIOS Studio
  lists the ports with each call.
- Put all checks of an application into one script, `boot.sh`, after the
  upload, and stop if the upload failed. The tests run independently: a second
  script would also run if the first one failed, and then test the old
  firmware on the device. Check with a last `--query` that the core still
  answers.
- Wait for the answer of a terminal command before the next one (`--wait`).
  A flood of commands leaves a backlog, and the core looks as if it hangs.
- Ask before a test writes to the SD card or changes the configuration, use new
  file names, and say at the end which files remain on the card.
- The output of a test is stored in `review/data/tests` and gets public with
  the repository and the release package: don't print personal data of the
  device, e.g. file names of the SD card, serial numbers, network addresses.
- Report the checks of the test. If the device answers no more, stop and say
  so at once, with the last command: after an upload the maintainer has to
  start the bootloader with the bootloader button, otherwise a reset is
  enough in most cases. Finding the cause: skill `hw-troubleshooting`.
- A test that uploads another application (e.g. the bootloader updater)
  leaves it on the device: upload the application the device ran before
  again (`make upload` in its folder) and tell the maintainer.
