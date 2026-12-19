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
| `virtual` | `make test-virtual` | Renode (`bin/renode_get.sh`) | in use for MBHP_CORE_STM32F4 (`etc/renode/README.md`); extensions: MIOS32-TODO-2 |
| `device` | `make test-device` | a physical device, `MIOS32_TEST_DEVICE` | next step: MIOS32-TODO-3 |

GitHub CI runs the `compile` and `virtual` levels.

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
  SD card, PLAY button, MIDI clock, 4 notes in 16 steps) and
  `apps/sequencers/midibox_seq_v4_lite/ci/tests/virtual/boot.sh` (button/LED
  matrix, 4 steps entered with GP buttons, PLAY, MIDI clock, 4 notes).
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
  checklist, see "Reviews" in `mios32.instructions.md`).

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
