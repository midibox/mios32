---
applyTo: "**/ci/**,bin/**,etc/renode/**,.github/workflows/**"
description: "Open TODOs for all MIOS32 applications: test infrastructure that is planned but not built yet"
---

# MIOS32: open TODOs

Same format and rules as the application TODO lists (see
`.github/instructions/README.md`, "TODO lists"). Each entry is a plan,
not a finished feature. Whoever builds it has to check that it works and
record the result here. Assistants: don't start an entry unless the
maintainer asks.

## Test levels

Tests of an application are in `ci/tests/<level>/*.sh` and run with
`bin/ci_run_tests.sh --level <level>` (skill `app-tests`):

| Level | Make target | Needs | Status |
|---|---|---|---|
| `compile` | `make test`, `make test-all` | ARM toolchain | in use: build, flash/RAM, compiler warnings, stack estimate (`bin/ci_memcheck.sh`); static check of each compiler warning (`bin/ci_static_check.sh`, MIOS32-TODO-1) |
| `virtual` | `make test-virtual` | Renode (`bin/renode_get.sh`) | in use for MBHP_CORE_STM32F4 (`etc/renode/README.md`); extensions: MIOS32-TODO-2 |
| `device` | `make test-device` | a MIDIbox via USB MIDI, MIOS Studio (`bin/device_lib.sh`), `MIOS32_TEST_DEVICE` | in use for MIDIbox SEQ V4 (MacOS); extensions: MIOS32-TODO-3 |

GitHub CI runs the `compile` and `virtual` levels.

---

## MIOS32-TODO-1: static checks in the compile level

- **Status:** in use for MIDIbox SEQ V4 and V4 Lite since 2026-12-19, for
  MIDIbox NG since 2026-12-29. Open: the other applications.
- **Affected:** all applications with `ci/tests/compile`
- **Done:** `bin/ci_static_check.sh` (behind
  `ci/tests/compile/static_check.sh`) builds the application and compares
  every compiler warning of the make output with
  `ci/static_check_baseline.txt`; a new warning fails, even if the total stays
  the same. No extra tool (cppcheck, clang analyzer): maintainer decision,
  the check uses the make output only. Described in "Static check" of
  `mios32.instructions.md`.
- **Extensions (open):** the other applications with `ci/tests/compile`:
  copy `ci/tests/compile/static_check.sh` of MIDIbox SEQ
  V4, create the baseline with `bin/ci_static_check.sh --all-cores --update
  <app-dir>`, describe the test in `ci/README.md`.
- **Test name:** `ci/tests/compile/static_check.sh` (expected by the review
  checklist).

---

## MIOS32-TODO-2: virtual prototype for tests without hardware

- **Status:** in use for MBHP_CORE_STM32F4 since 2026-12-19 (Renode; QEMU
  isn't considered, by the maintainer's decision). Open: the extensions below.
- **Affected:** all applications; first MIDIbox SEQ V4
- **Done:** `make test-virtual` runs the original `project.elf` in Renode
  (`etc/renode/`, `bin/renode_get.sh`, `bin/renode_lib.sh`,
  `bin/mkfatimg.py`) on macOS and Linux and in GitHub CI. Models: SRIO chain
  (buttons, LEDs, 8x8 button matrix), SD card with FAT16 image, MIDI
  IN1/OUT1. Tests:
  `apps/tutorials/001_forwarding_midi/ci/tests/virtual/boot.sh`,
  `apps/sequencers/midibox_seq_v4/ci/tests/virtual/boot.sh` (boot message,
  SD card, terminal command `help`, PLAY button, MIDI clock, 4 notes in 16
  steps) and
  `apps/sequencers/midibox_seq_v4_lite/ci/tests/virtual/boot.sh` (button/LED
  matrix, terminal command `help`, SD card auto-format, 4 steps entered with
  GP buttons, PLAY, MIDI clock, 4 notes),
  `apps/controllers/midibox_ng_v1/ci/tests/virtual/boot.sh`, `patch.sh`,
  `locks.sh`, `locks_lcd.sh` and `locks_snapshot.sh` (default files, terminal, a patch with labels and script: encoder,
  buttons, LEDs, LCD; terminal commands while files are loaded or the LCD is updated),
  `bootloader/updater/ci/tests/virtual/boot.sh` (bootloader check; update of
  a damaged bootloader with Renode's flash controller; `store`). The terminal check (since
  2026-12-19, `renode_terminal_cmd`/`renode_terminal_out`) is the
  precondition for uploads to a physical device by AI assistants (skill
  `device-upload`).
  Details and limits:
  `etc/renode/README.md`.
- **Extensions (open):**
  1. SEQ V4: more tests (page changes with buttons and encoders, a session
     with patterns on the SD card image, MIDI notes at OUT1 with a track
     port set to OUT1, MBSEQ_HW.V4 with the LED assignment).
  2. Encoders (rotary encoders on DIN pins) as functions of the SRIO model.
  3. Windows host (Renode has a Windows package; `bin/renode_get.sh` doesn't
     support it yet).
  4. MBHP_CORE_LPC17: a Renode platform for the LPC1769 (Renode has no
     ready model), or accept that virtual tests cover the STM32F4 only.
  5. USB MIDI (no model in Renode) and a display model (the tests read the
     LCD buffer in RAM instead).
- **Test name:** `ci/tests/virtual/boot.sh` (expected by the review
  checklist, see skill `gen-review`).

---

## MIOS32-TODO-3: tests with a physical device

- **Status:** in use for MIDIbox SEQ V4 and V4 Lite since 2026-12-19 (MacOS).
  Open: the extensions below.
- **Affected:** all applications; first MIDIbox SEQ V4 on MBHP_CORE_STM32F4
- **Background:** some properties can only be verified on hardware: real
  stack and heap use, timing, SD card, USB MIDI (see SEQ-TODO-1).
- **Done:** `bin/device_lib.sh` runs the installed MIOS Studio in batch mode
  (query, upload, terminal commands) with the MIDI port
  `MIOS32_TEST_DEVICE`; the tests skip (77) without it or without MIOS
  Studio. `apps/sequencers/midibox_seq_v4/ci/tests/device/boot.sh`: query,
  build and upload of `project.hex` for the core of the device, boot message
  after the upload, terminal `help`; `apps/sequencers/midibox_seq_v4_lite`
  sources the same test; `bootloader/updater/ci/tests/device/boot.sh`
  checks the updater's result after the upload (`device_upload ...
  --wait=15`); `apps/controllers/midibox_ng_v1` also checks `sdcard`
  (since 2026-12-29). `device_upload` checks the board. Device tests
  never run in GitHub CI: the workflow runs only `compile` and `virtual`,
  and `device_check` skips them if `GITHUB_ACTIONS=true`.
- **Extensions (open):**
  1. SEQ V4: tests which operate the device with the terminal commands
     `ai button`, `ai enc`, `ai lcd` and check the stacks and the free heap
     with `ai stack` (available since V4.099). Other applications should use
     the same command names and replies (`#end ok`, `#end error <reason>`);
     copy the reusable part of
     `apps/sequencers/midibox_seq_v4/core/seq_terminal_ai.c`. For MIDIbox NG: SCS buttons, and elements by their id in the .NGC file.
  2. Device tests for other applications (copy `boot.sh`, adapt the
     expected terminal output).
  3. Linux (`MIOS_Studio` in PATH, `xvfb-run`) and Windows (Git Bash with a
     Windows console) are untested.
  4. A self-hosted GitHub runner with a MIDIbox, if wanted (then
     `device_check` of `bin/device_lib.sh` must allow it: today it skips all
     device tests if `GITHUB_ACTIONS=true`).
- **Cost:** none on the target, unless an application needs new terminal
  commands. Those cost flash and must be agreed first.
- **Test name:** `ci/tests/device/boot.sh` (expected by the review
  checklist).

---

## MIOS32-TODO-4: tests delete project.hex

- **Status:** done (2026-12-29).
- **Affected:** `make test`, `make test-virtual`, `make test-device` and
  `make gen_review` of all applications.
- **Background:** linking always ran `cleanhex` (`include/makefile/common.mk`),
  which removed `project.hex` in the application folder, also for the builds of
  the tests in a temporary folder.
- **Done:** `cleanhex` does nothing with `KEEP_HEX=1`; `bin/ci_memcheck.sh`,
  `ci_static_check.sh`, `renode_lib.sh` and `device_lib.sh` set it. New test
  scripts that build with `PROJECT_OUT=<folder>` have to set it, too.
- **Found on the way and fixed:** `make -j10` without changes since the last
  build could remove `project.hex` without creating it again: make had checked
  the file before `cleanhex` removed it. `$(PROJECT).hex` depends on
  `cleanhex` now, so it's always created again.
- **Result:** `project.hex` of MIDIbox NG unchanged after all compile and
  virtual tests and after `device_build` (without upload). Normal builds:
  `project.hex` exists after repeated `make` and `make -j10`, and no old file is
  left after a compiler or linker error (macOS, GNU Make 3.81).

---

## MIOS32-TODO-5: a missing file can destroy a running upload

- **Status:** done (2026-12-30), tested in the emulation and on a MBHP_CORE_LPC17.
- **Affected:** all applications which use `modules/file` and read files in
  another task while MIOS Studio uploads a file.
- **Background:** `FILE_ReadOpen()` handled each error of `f_open()` with
  `FILE_MountFS()`, also if the file just didn't exist. Mounting gives the file
  system a new ID: FatFs rejects the file that is open for writing, and its
  directory entry is lost. The SDCARD mutex doesn't help: an upload consists of
  many messages, and the mutex is only taken for each of them.
  `FILE_BrowserHandler()` ignored the errors and reported "finished". Seen on a
  MBHP_CORE_LPC17, when five files were uploaded with one call of `MIOS_Studio
  --batch --upload_file=...`; reproduced in the emulation.
- **Change** (`modules/file/file.c`):
  - `FILE_ReadOpen()` doesn't mount again if the file doesn't exist and another
    file is open for writing
  - `FILE_BrowserHandler()` answers `-` if a block couldn't be written, or if the
    file was closed by another function: MIOS Studio displays an error
- **Limit:** a function that wants to write a file during an upload can't open it,
  and many of them call `FILE_WriteClose()` in this case, which closes the
  uploaded file. The upload fails then, but this is reported now.
- **Cost:** about 200 bytes of flash, no RAM.
- **Test:** `apps/controllers/midibox_ng_v1/ci/tests/virtual/upload.sh` (fails with
  the old code).
- **Result on hardware** (2026-12-30, MBHP_CORE_LPC17, MIDIbox NG): five small files
  uploaded in one call, five times. Each time a missing `.NGR` file was opened
  during the uploads, and all files were on the card with the right size.

---

## MIOS32-TODO-6: MIOS Studio crashes if a MIDI message arrives while it quits

- **Status:** done (2026-12-30), tested on macOS. Not in a released version yet
  (V2.4.10 still has the error).
- **Affected:** MIOS Studio, mostly in batch mode, e.g. `--batch` with five
  `--upload_file=...` parameters: exit code 139 although everything was done.
- **Background:** the destructor of `MiosStudio` deleted the upload handler first and
  closed the MIDI ports last. In between, the MIDI input thread still called
  `handleIncomingMidiMessage()`, which uses the upload handler: access to address 0
  (seen in both crash reports).
- **Change:** the destructor first stops the timer and removes the MIDI input
  callback; JUCE waits until a running callback is finished.
- **Test:** `ci/test_headless.sh` (`make test` in `tools/mios_studio`): a virtual MIDI
  port sends messages without a break while MIOS Studio quits. Before the change it
  crashed in 5 of 5 runs, afterwards in none. Only on macOS.

---

## MIOS32-TODO-7: received OSC messages which are answered via OSC

- **Status:** open, found in the code (2026-12-31), not reproduced.
- **Affected:** applications with `modules/uip_task_standard`.
- **Findings:**
  1. `uip_buf` is used for received and sent packets. If a received OSC packet
     contains several messages (bundle) or a SysEx string, and the first part is
     answered via OSC, the answer overwrites the parts which aren't handled yet.
     The fix needs a copy of the received data: RAM, ask the maintainer.
  2. lock order: an application that takes MIDIOUT while it handles a received OSC
     message, and sends OSC messages from other tasks, can freeze like MIDIbox NG
     (NG-TODO-10). MIDIO128 V3, LoopA and MB909 have to be checked (MIDIbox SEQ V4 was
     affected, too: fixed, SEQ-TODO-4). `UIP_TASK_MIDIOUT_BEFORE_UIP 1` solves it, but delays
     the network, and MIDI OUT waits while packets are handled. Such a freeze can be
     reproduced in the emulation: `ci/tests/virtual/osc.sh` of MIDIbox SEQ V4.
- **Done when:** each application is checked, and a bundle of two messages which are
  both answered works on hardware.

---

## MIOS32-TODO-8: SysEx acknowledges mixed with MIDI events of other tasks

- **Status:** fixed (2026-12-31) for MIDIbox NG, MIDIbox SEQ V4 and V4 Lite, tested
  in the emulation and with MIDIbox NG on MBHP_CORE_LPC17.
- **Affected:** applications which send MIDI events from several tasks.
- **Background:** the answers of `mios32_midi.c` to SysEx commands (acknowledge of a
  terminal command, `ping`, query) were sent without MIDIOUT mutex. An event of
  another task at the same port could be sent between F0 and F7. Seen on a
  MBHP_CORE_LPC17 (MIDIbox NG, USB, 109 terminal commands in 80 s while 400 OSC
  messages per second were forwarded to USB): once.
- **Change:** `MIOS32_MIDI_SYSEX_SendAck()` and `_SendAckStr()` use
  `MIOS32_MIDI_MUTEX_TAKE/GIVE` (default: empty). The three applications map them to
  their MIDIOUT mutex in `mios32_config.h`.
- **Cost:** up to 32 bytes of flash, no RAM.
- **Test:** `apps/controllers/midibox_ng_v1/ci/tests/virtual/sysex_ack.sh` (836 errors
  with the old code, 0 with the new one).
- **Result on hardware** (2026-12-31, MBHP_CORE_LPC17, MIDIbox NG, 5 minutes): 670
  MIDI messages per second received via USB and 400 via OSC, 424 terminal commands:
  no damaged message, no USB MIDI message and no sent OSC message lost, at most 1056
  of 2048 bytes of stack used. 3.7 % of the received OSC messages were lost, about 10
  per terminal command: the uIP task waits for MIDIOUT while the terminal answers,
  and the network driver has only a few buffers (without commands: none lost).
- **Open:** other applications with a MIDIOUT mutex (e.g. MIDIO128 V3) can define the
  macros the same way when they are changed. The mutex must not be taken after LCD,
  SDCARD or UIP: `MIOS32_MIDI_Receive_Handler()` has to be called without them (the
  case in `programming_models/traditional`).
