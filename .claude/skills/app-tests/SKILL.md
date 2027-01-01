---
name: app-tests
description: "Run, write or extend the tests of a MIOS32 application (make test, make test-all, make test-virtual, make test-device; levels compile, virtual with Renode, device with MIOS Studio; ci/ layout, ci.cfg, baselines, static check of compiler warnings, GitHub CI workflow). Use it before proposing a change as finished and when adding tests."
argument-hint: "[app-dir] [compile|virtual|device|all]"
---

Run or write the tests of a MIOS32 application.

## Running the tests

1. Find the application: the one named in the request, or else the
   application folder of the currently open file (`apps/<category>/<app>`,
   `bootloader/updater`). For MIDIbox SEQ V4 also test
   `apps/sequencers/midibox_seq_v4_lite` (it shares the core).
2. From the application folder:
   `bash -c 'source <MIOS32_PATH>/source_me_MBHP_CORE_STM32F4 && make test'`
   (`make test-all` before a release or when other cores are asked for,
   `make test-virtual` for the virtual prototype). `make test-device` and
   `make upload` only as described in the skill `device-upload`.
   After a change of shared code (`mios32/`, `modules/`, `FreeRTOS/`,
   `programming_models/`) also test the other applications with `ci/` that
   use it, at least MIDIbox SEQ V4 and V4 Lite, MIDIbox NG and
   `bootloader/updater`.
3. Report per test: passed, FAILED (with the failed checks and the cause),
   skipped (with the reason). Don't hide failures, don't update a baseline
   to make a test pass (only for an intended and agreed change, with the
   reason in the commit message).

## Writing tests

- Look at the tests of MIDIbox SEQ V4 (`apps/sequencers/midibox_seq_v4/ci`)
  and the bootloader updater (`bootloader/updater/ci`) first and copy their
  style: a comment at the top that says what is checked, one line
  `  ok      <what>` or `  FAILED  <what>` per check, exit 0/77/other.
- Virtual tests: Renode with `bin/renode_lib.sh` (LCD, buttons, MIDI, SD card,
  terminal commands, flash content), see `etc/renode/README.md`. Every
  application with a virtual test also sends `help` and checks the help page,
  so a firmware that doesn't answer is caught before a device upload.
  Use the bootloader's fastboot option in all tests. QEMU is not used.
  - Files on the emulated SD card: `bin/mkfatimg.py <image> <MB> <file>...`
  - LCD of an application without own LCD buffer: `renode_lcd_trace`,
    `renode_lcd_text`; applications with a menu at J10: `renode_j10_open`
  - Front panel of MIDIbox SEQ V4 (buttons, encoders, LEDs by name):
    `apps/sequencers/midibox_seq_v4/ci/bin/hwcfg_lib.sh`; session with
    patterns on the SD card: `ci/bin/session.py`
  - Time of events at a MIDI OUT: count the MIDI clocks in between (6 per
    16th step), as `session.py notes` does
  - Two tasks blocking each other: let both actions overlap, and check in the
    test that they did, otherwise it passes without testing anything. Then
    check that the new test fails with the old code. Examples:
    `apps/controllers/midibox_ng_v1/ci/tests/virtual/locks*.sh`
  - Not modelled, only a device test finds it: DMA from/to the CCM RAM, the
    timing of real SD cards
- Device tests: `bin/device_lib.sh` (`device_check`, `device_studio`,
  `device_board`, `device_build`, `device_upload`, `device_terminal`); they
  exit 77 without `MIOS32_TEST_DEVICE` and in GitHub CI. `boot.sh` uploads the
  firmware and checks that it runs, see skill `device-upload`. `remote.sh` (runs
  after it) operates applications with `ai` terminal commands: `device_ai_cmd`,
  `device_ai_run`, `device_ai_has`, `device_ai_lcd`. It doesn't upload, checks
  first that the core runs this application, and must not change files on the
  SD card or print their names (the review is public).
- Add new tests to `ci/README.md`, to `CI_EXPECTED_TESTS` in `ci/ci.cfg` if
  the app has its own list, and run `make gen_review` afterwards so the
  review shows the results (skill `gen-review`).

## The test system (`make test`)

Every application can have tests that a developer runs to check that a
change works, without any AI tool:

```
source source_me_MBHP_CORE_STM32F4      # sets MIOS32_PATH (bash or zsh)
cd apps/<category>/<app>
make test          # compile tests + static checks, priority cores
make test-all      # the same for all supported cores, e.g. before a release
make test-virtual  # tests with a virtual prototype (Renode, MBHP_CORE_STM32F4)
make test-device   # tests with a physical device (set MIOS32_TEST_DEVICE)
make upload        # the same: build, upload to the device and check that it runs
```

- Three test levels, each in its own folder `ci/tests/<level>`:

  | Level | Checks | Needs |
  |---|---|---|
  | `compile` | build, flash/RAM, compiler warnings, stack estimate, static checks | ARM toolchain only; runs in GitHub CI |
  | `virtual` | behaviour of the original firmware in the Renode emulator: LCD, buttons, LEDs, MIDI IN1/OUT1, SD card | Renode, installed by `bin/renode_get.sh`; runs in GitHub CI; see `etc/renode/README.md` |
  | `device` | behaviour on a physical device: upload, query, MIOS terminal | a MIDIbox via USB MIDI, MIOS Studio installed (`bin/device_lib.sh`); `MIOS32_TEST_DEVICE`; never in GitHub CI |

  Plans and status of the levels: `.github/instructions/mios32.todo.instructions.md`
  (read it before you extend a level). Device
  tests exit with 77 (skipped) if `MIOS32_TEST_DEVICE` is empty, and always
  in GitHub CI (`GITHUB_ACTIONS=true`, `device_check`): there is no physical
  device. The workflow `.github/workflows/mios32_tests.yml` runs only the
  levels `compile` and `virtual`; keep it that way.
- Device tests use `bin/device_lib.sh`: the installed MIOS Studio in batch
  mode (`--batch`, see `tools/mios_studio/README.md`): MacOS
  `/Applications/MIOS_Studio.app/Contents/MacOS/MIOS_Studio`, Linux
  `MIOS_Studio` in PATH (`xvfb-run` without display), Windows
  `MIOS_Studio.exe` in PATH from a shell with a Windows console (untested);
  `MIOS_STUDIO=<binary>` overrides it. `MIOS32_TEST_DEVICE` is a part of the
  MIDI port name (e.g. "MIDIbox SEQ V4+"). A device test replaces the
  firmware of the device by the build of the working copy (built in
  `TEST_OUT`) for the board the device reports, and uploads it only with
  `device_upload` (board check, see "Cores"). `make upload` runs the device
  tests. After a boot the core also sends its own messages to the terminal
  (e.g. "Init DHCP"): look for the expected lines, don't rely on their
  position. Example: `apps/sequencers/midibox_seq_v4/ci/tests/device/boot.sh`.
- Physical devices: before any upload (`make upload`, `make test-device`,
  `device_upload`) follow the skill `device-upload` (board check, virtual
  prototype first).

- Core priority for all applications, unless the app's `ci/ci.cfg` says
  otherwise: MBHP_CORE_STM32F4 first, then MBHP_CORE_LPC17. Other cores
  (MBHP_CORE_STM32, ...) are nice to have and only run with `make test-all`.
- Layout in the application folder:

  | Path | Content |
  |---|---|
  | `ci/ci.cfg` | Configuration (bash): `CI_CORES` (tested by `make test`), `CI_OPTIONAL_CORES` (added by `make test-all`), stack analysis settings, `CI_EXPECTED_TESTS` (the review checklist) |
  | `ci/tests/<level>/*.sh` | The tests of a level (`compile`, `virtual`, `device`), run in alphabetical order |
  | `ci/bin/` | Helper scripts used only by this application's tests |
  | `ci/memusage_baseline.txt` | Flash/RAM/compiler-warning baseline of the memory check |
  | `ci/static_check_baseline.txt` | Accepted compiler warnings of the static check |
  | `ci/README.md` | What the tests check, for humans |

  Scripts that are useful for all applications go into `$MIOS32_PATH/bin`.
- A test is a bash script. It exits with 0 = passed, 77 = skipped, anything
  else = failed. `bin/ci_run_tests.sh` (behind `make test`) runs it with
  `MIOS32_PATH`, `APP_DIR`, `CI_DIR`, `TEST_LEVEL`, `TEST_CORES`, `TEST_OUT`
  (an empty output folder) and `MIOS32_TEST_DEVICE`.
  `ci_run_tests.sh --level <level> <app-dir> <test>` runs a single test.
- Builds run in a temporary folder. `project.hex` and `project_build/` of the
  working copy are not touched. A script with an own build has to call make
  with `KEEP_HEX=1 PROJECT_OUT=<folder>`, otherwise `project.hex` is deleted.
- Two runs for the same application at the same time need different output
  folders: `ci_run_tests.sh --out <dir> ...`.
- GitHub Actions (`.github/workflows/mios32_tests.yml`) runs the `compile`
  tests of every application that has `ci/tests`. Pushes and pull requests
  test the priority cores. Started manually with "all cores", it tests all
  cores.
- Keep tests understandable without AI help: a comment at the top of each
  test says what it checks, and `ci/README.md` lists the tests.

## Static check (`bin/ci_static_check.sh`)

`bin/ci_static_check.sh [--all-cores | --cores "<cores>"] [--update] <app-dir>`
is the generic test behind `ci/tests/compile/static_check.sh`. No extra tool:
it builds the application and compares every compiler warning of the make
output with `ci/static_check_baseline.txt` (lines
`<core>|<file>|<-W option>|<message>`). A warning that isn't in the baseline
fails, even if the number of warnings stays the same.

- No line numbers in the baseline: it stays valid when code moves. A warning
  in a header counts once, however many files include it.
- Warnings of make itself (from a `Makefile` or `*.mk`, e.g. the V4 Lite
  `Makefile` overrides `clean`) are ignored: their text differs between make
  3.81 (macOS) and make 4.x (Linux, GitHub CI).
- The build runs with `LC_ALL=C` (same messages on macOS and Linux) and keeps
  the compiler messages (stderr) apart from the progress lines of make
  (stdout): with `-j` they mix within a line, and make 3.81 of macOS has no
  `--output-sync`.
- A new application takes part with
  `bin/ci_static_check.sh --all-cores --update <app-dir>` and a
  `ci/tests/compile/static_check.sh` like the one of MIDIbox SEQ V4.
- Fix a new warning; update the baseline only for a good reason, given in the
  commit message.
