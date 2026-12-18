---
applyTo: "**"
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
`bin/ci_run_tests.sh --level <level>` (see "Tests" in `mios32.instructions.md`):

| Level | Make target | Needs | Status |
|---|---|---|---|
| `compile` | `make test`, `make test-all` | ARM toolchain | in use: build, flash/RAM, compiler warnings, stack estimate (`bin/ci_memcheck.sh`); more static checks: MIOS32-TODO-1 |
| `virtual` | `make test-virtual` | a virtual prototype | to be developed: MIOS32-TODO-2 |
| `device` | `make test-device` | a physical device, `MIOS32_TEST_DEVICE` | next step: MIOS32-TODO-3 |

GitHub CI runs the `compile` level only.

---

## MIOS32-TODO-1: more static checks in the compile level

- **Status:** open
- **Affected:** all applications with `ci/tests/compile`
- **Background:** the compile level checks build errors, flash/RAM growth,
  the number of compiler warnings and a worst-case stack estimate. It
  doesn't yet check the source code itself.
- **Proposal:** a generic `bin/ci_static_check.sh <app-dir>` plus
  `ci/tests/compile/static_check.sh` in each app. It would run
  - `cppcheck` (or the clang static analyzer) on the application sources,
    with the MIOS32 include paths and defines of the build
  - a baseline of findings (like `memusage_baseline.txt`), failing only on new
    findings, because the existing code has many
  - an exit with 77 (skipped) if the tool isn't installed, so `make test`
    still works everywhere
- **Cost:** none on the target (host tool only). The tool must run on
  macOS, Linux and, if possible, Windows (bash environment).
- **How to try:** install the tool (e.g. `brew install cppcheck`,
  `apt install cppcheck`). Run it on `apps/sequencers/midibox_seq_v4`, then
  compare the findings with a review of the code; tune the checks so that
  the false positives stay rare.
- **Test name:** `ci/tests/compile/static_check.sh` (expected by the review
  checklist).
- **Done when:** `make test` runs the check for MIDIbox SEQ V4 and V4 Lite,
  a new finding makes it fail, the baseline is committed, and the check is
  described in `ci/README.md`.

---

## MIOS32-TODO-2: virtual prototype for tests without hardware

- **Status:** open (to be developed; choose the approach with the maintainer)
- **Affected:** all applications; first MIDIbox SEQ V4
- **Background:** behaviour (UI, sequencer, MIDI, SD card) can only be
  checked on hardware today. A virtual prototype runs the application on
  the development machine or in CI and checks its outputs.
- **Options:**
  1. **MIOSJUCE / host emulation**: the application code compiled for the
     host, with emulated MIOS32 drivers (`include/makefile/MIOSJUCEcommon.mk`,
     macOS Xcode emulation in `apps/sequencers/midibox_seq_v4/macos`). Fast
     and debuggable. It doesn't test the ARM build, and a headless,
     scriptable variant would still have to be written.
  2. **Renode**: emulates the STM32F4 and runs the real `project.elf`.
     Scriptable (Robot Framework). Board peripherals (SRIO shift registers,
     LCD, SD card, USB MIDI) need models.

  (QEMU isn't considered, by the maintainer's decision.)
- **Requirements:** runs headless from the command line on macOS and Linux
  (then Windows). Can inject button, encoder and MIDI events, and can read
  LCD, LED and MIDI output and the SD card image. Each test is a
  `ci/tests/virtual/*.sh` script with a clear pass/fail result.
- **Cost:** none on the target. Development effort for the emulation layer.
- **How to try:** build a prototype for one simple MIOS32 tutorial first,
  then for MIDIbox SEQ V4: boot, the boot message on the LCD, one button
  press, and one MIDI note out.
- **Test name:** `ci/tests/virtual/boot.sh` (expected by the review
  checklist, see "Reviews" in `mios32.instructions.md`).
- **Done when:** `make test-virtual` runs at least one real test for
  MIDIbox SEQ V4 on macOS and Linux, documented in `ci/README.md`.

---

## MIOS32-TODO-3: tests with a physical device

- **Status:** open (next step)
- **Affected:** all applications; first MIDIbox SEQ V4 on MBHP_CORE_STM32F4
- **Background:** some properties can only be verified on hardware: real
  stack and heap use, timing, SD card, USB MIDI (see SEQ-TODO-1).
- **Building blocks that exist:** `tools/mios32_terminal` (command line
  MIOS terminal: sends terminal commands and prints debug output over
  MIDI). The application terminal commands (MIDIbox SEQ V4: `system`,
  `memory`, `memory <from> <to>`, ...). The MIOS32 bootloader (upload via
  MIDI SysEx, today with MIOS Studio).
- **Proposal:**
  - The user sets `MIOS32_TEST_DEVICE` (e.g. the MIDI port name or device
    ID). Device tests exit with 77 (skipped) if it is empty, so
    `make test-device` is safe without hardware.
  - A generic helper `bin/ci_device.sh` (upload `project.hex`, send a
    terminal command, wait for and return the output), built on
    `tools/mios32_terminal` or a small command line tool.
  - Each test is a `ci/tests/device/*.sh` script. It describes the required
    hardware setup in its header comment.
  - Device tests never run in the GitHub CI (only on a self-hosted runner
    with hardware, if that is set up later).
- **Cost:** none on the target, unless an application needs new terminal
  commands. Those cost flash and must be agreed first.
- **How to try:** connect a MIDIbox SEQ V4+ via USB, build
  `tools/mios32_terminal`, and send `system` and `memory` from a script. Then
  write the first device test: check the boot message and that the minimum
  free heap is above a limit.
- **Test name:** `ci/tests/device/boot.sh` (expected by the review
  checklist).
- **Done when:** `make test-device` with `MIOS32_TEST_DEVICE` set runs the
  first test against a real device and it is reproducible on macOS. The
  setup is documented in `ci/README.md`.
