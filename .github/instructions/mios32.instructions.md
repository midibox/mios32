---
applyTo: "**"
description: "General MIOS32 development knowledge: repository layout, cores, build, memory accounting, tasks, concurrency, SD card, stack analysis and the memory check"
---

# MIOS32 development knowledge

General facts that apply to every MIOS32 application. Facts about a single
application belong in its own `<app>.instructions.md`.

## Repository layout

| Path | Contents |
|---|---|
| `mios32/` | Hardware abstraction: `common/` plus one folder per family (`STM32F10x`, `STM32F4xx`, `LPC17xx`) |
| `modules/` | Optional modules, included by an app's Makefile via `$(MIOS32_PATH)/modules/<m>/<m>.mk` (fatfs, file, sequencer, blm, aout, uip, ...) |
| `programming_models/traditional/` | `main.c` with the standard FreeRTOS tasks and the `APP_*` hook calls |
| `FreeRTOS/` | RTOS sources |
| `include/makefile/common.mk` | Common build rules (compiler flags, output folders, targets) |
| `etc/ld/<family>/<processor>.ld` | Linker scripts with the memory regions |
| `bin/` | Tools: `avstack.pl`, `memusage.pl`, `ci_memcheck.sh`, `ci_run_tests.sh`, `changelog2md.pl`, `review_gen.sh`, `review_show.sh`, `review_memory_svg.pl`, `review_page.pl` |
| `source_me_<BOARD>` | Environment for one core |
| `apps/<category>/<app>/` | Applications: `Makefile`, `mios32/mios32_config.h`, sources, `release.sh`, `CHANGELOG.md` (older apps: `.txt`), `ci/` (tests), `review/` (review) |

## Cores

| Board (`source_me_*`) | MCU | Flash | Main RAM | Extra RAM |
|---|---|---|---|---|
| `MBHP_CORE_STM32` | STM32F103RE | 512 KB | 64 KB | - |
| `MBHP_CORE_LPC17` | LPC1769 | 512 KB | 32 KB | 32 KB AHB RAM (`RAMAHB`, e.g. via `AHB_SECTION`) |
| `MBHP_CORE_STM32F4` | STM32F407VG | 1 MB (incl. 16 KB bootloader, 2 × 16 KB EEPROM emulation) | 128 KB | 64 KB CCM RAM (`CCMRAM`, no DMA access) |

`source_me_BLUE_PILL` also exists. On the STM32F4 the FPU isn't enabled
(hard-float leads to a crash, see `common.mk`).

**Never upload a `.hex` to a core module of another board.** A firmware
for another `MBHP_CORE_*` board must not reach the device (wrong MCU, pins
and memory layout). Before every upload, ask the device for its board:
`/Applications/MIOS_Studio.app/Contents/MacOS/MIOS_Studio --batch --query`
(Linux: `MIOS_Studio --batch --query`) prints e.g.
`Board: MBHP_CORE_STM32F4`. This line comes from the application on the
device: `MIOS32_MIDI_SYSEX_Cmd_Query()` (`mios32/common/mios32_midi.c`) sends
`MIOS32_BOARD_STR`, which is the `$(BOARD)` of its build
(`-DMIOS32_BOARD_STR` in `mios32/mios32.mk`). Upload only a build for exactly
this board (`source_me_<board>`). Scripts use `device_upload` of
`bin/device_lib.sh`: it queries the board right before the upload and also
checks that the `.hex` contains this `MIOS32_BOARD_STR`; if anything doesn't
match, nothing is uploaded. Never call `--upload_hex` directly in a test.

Another application for the same board may be uploaded (e.g. MIDIbox SEQ
V4 Lite onto a MBHP_CORE_STM32F4 that runs MIDIbox SEQ V4): only the board
decides, not the application on the device.

## Building

- Toolchain: Arm GNU Toolchain 12.3.Rel1 (`arm-none-eabi-gcc 12.3.1`). The
  memory baselines depend on this exact version.
- `source_me_<BOARD>` uses `BASH_SOURCE`, so it must be sourced **from bash**.
  In zsh, `MIOS32_PATH` ends up wrong and the build fails with missing `.mk` files.
  ```
  bash -c 'source ../../../source_me_MBHP_CORE_STM32F4 && make -j10'
  ```
- `make` in the application folder writes `project.hex` into that folder and
  objects to `project_build/`. `make cleanall` is needed when switching cores.
- Parallel builds (`make -j10`) are safe: each object rule creates its own
  output folder, the old `.hex` is removed before linking, and `projectinfo`
  runs after all output files exist (`include/makefile/common.mk`).
- `PROJECT_OUT` can be overridden to build elsewhere. The `all` target still
  deletes and writes `project.hex` in the app folder; to leave the working
  copy untouched, build only `$(PROJECT_OUT)/project.bin`:
  ```
  make PROJECT_OUT=/tmp/x dirs && make -j8 PROJECT_OUT=/tmp/x /tmp/x/project.bin
  ```
- Source files of another folder (e.g. `../other_app/core/x.c`) are compiled
  to `$(PROJECT_OUT)/../other_app/...`, i.e. next to the output folder.
- Editors (IntelliSense of VS Code, clangd): `bin/vscode_intellisense.sh
  [--core <core>]` writes `compile_commands.json` into the repository root
  (not in git, machine specific). It takes the flags of each application
  from `make -s print_compile_info` (`common.mk`, builds nothing), 116 apps
  in about 4 s. `.vscode/c_cpp_properties.json` uses it; the VS Code task
  "MIOS32: IntelliSense" runs it when the folder is opened. Shared files
  (`mios32/`, `modules/`) get the flags of `apps/templates/app_skeleton`,
  then of the apps with `ci/`, so app-specific `mios32_config.h` settings
  of other apps don't apply there. Rerun after Makefile changes.
  An application folder opened as the VS Code workspace needs its own
  `.vscode/` (`c_cpp_properties.json`, `tasks.json`; today MIDIbox SEQ V4,
  V4 Lite and `bootloader/updater`): paths relative to `${workspaceFolder}`, never
  `${env:MIOS32_PATH}` (unknown when VS Code is started from the Dock).
  For another app, copy them from `apps/sequencers/midibox_seq_v4/.vscode`
  and adapt the depth of `../../..` (`bootloader/updater`: `../..`).
- `make release VERSION=<version>` runs the application's `release.sh` and
  creates `release/<app>_<version>` (e.g. `release/midibox_seq_v4_098`), with
  the `.hex` for all cores plus README, CHANGELOG, config files and the
  review pages (`review/index.html`).
  `make release RELEASE_DIR=<dir>` chooses the folder; an existing folder is
  an error. Applications without `release.sh` report that they aren't
  prepared for automated releases. `release.sh` builds serially and ends
  with `make cleanall` in the application folder. Release folders aren't
  committed. Run `make test-all` before a release.
- Every `release.sh` (when you create or edit one) ends, after the builds
  and before `make cleanall`, with `make gen_review || exit 1` (updates the
  measured part of the review and runs all tests) and copies the review
  with `cp -R review $RELEASE_DIR`. `make gen_review` reports if the AI part
  is older than the application; run `make gen_review_all` before the
  release if the purpose or architecture changed. Commit the updated
  `review/` with the release. Reference: `apps/sequencers/midibox_seq_v4/release.sh`.

## Memory accounting

- **Flash used** = size of `project.bin`. The image starts at the beginning
  of flash and includes the MIOS32 bootloader (`.mios32_bsl`).
- **RAM used** = `__ram_end` − origin of the `RAM` region. This includes
  `.data`, `.bss`, the FreeRTOS heap and the `_Minimum_Stack_Size` reserve.
  Free RAM = region end (`_estack`) − `__ram_end`.
- The FreeRTOS heap (`ucHeap[configTOTAL_HEAP_SIZE]`, size `MIOS32_HEAP_SIZE`)
  is a static array in `.bss`, on the LPC17 in `.bss_ahb`. Task stacks are
  allocated from this heap.
- Extra RAM: `__ram_start_ccm/__ram_end_ccm` (STM32F4), `__ram_start_ahb/__ram_end_ahb` (LPC17).
- `bin/memusage.pl <elf> <bin> <ld>` prints all of these values as one
  `key=value` line (used by the memory check), including `heap_size` and
  `msp_reserve`. `--human` prints a readable report with free memory and the
  sections of each region; `--top N` adds the N largest symbols per region,
  which is the place to look for savings.

## Makefile header

Every application `Makefile` starts (after `# $Id$`) with a comment block
that documents the make targets, so users don't need other documentation.
Reference: `apps/sequencers/midibox_seq_v4/Makefile`. Template (adapt the
parts in `<>`, drop the lines that don't apply):

```
################################################################################
# <Application name> (<variant notes, e.g. V4+ on MBHP_CORE_STM32F4>)
#
# First select the core in bash (sets MIOS32_PATH, the core and the LCD), e.g.:
#   source ../../../source_me_MBHP_CORE_STM32F4
# The targets are defined in $(MIOS32_PATH)/include/makefile/common.mk:
#
#   make -j10           build project.hex for the selected core
#                       (objects in project_build/, parallel builds are safe)
#   make clean          remove project_build/
#   make cleanall       remove project_build/ and project.hex
#                       (needed when switching to another core)
#
#   make test           compile tests and static checks for the priority
#                       cores <CI_CORES>: <what the tests check>
#   make test-all       the same for all supported cores, incl. <CI_OPTIONAL_CORES>
#   make test-virtual   tests with a virtual prototype (<status>)
#   make test-device    tests with a physical device (<status>,
#                       set MIOS32_TEST_DEVICE)
#   make upload         the same, to bring a code change onto the device
#                       (only if the app has device tests)
#                       The tests build in a temporary folder; project.hex
#                       and project_build/ are not touched. See ci/README.md
#
#   make release VERSION=<version>
#                       run release.sh: builds all cores and creates
#                       release/<app>_<version> (run make test-all
#                       first; ends with make cleanall)
#   make release RELEASE_DIR=<directory>
#                       the same with any release folder
#
#   make review         show the review in review/ (purpose, memory and
#                       architecture as infographics), no AI needed;
#                       REVIEW_OPEN=0 prints the text only
#   make gen_review     update the measured part of the review (builds all
#                       cores, memory infographic and tables, runs all
#                       tests), no AI, cheap
#   make gen_review_all also let an AI agent rewrite the texts and
#                       infographics in review/ai (costly, on demand;
#                       agent: MIOS32_AI_CMD)
#
# Helpers for the last build (see $(MIOS32_PATH)/bin):
#   perl $MIOS32_PATH/bin/memusage.pl --top 20 project_build/project.elf \
#        project_build/project.bin $MIOS32_PATH/etc/ld/$MIOS32_FAMILY/$MIOS32_PROCESSOR.ld
#                       flash/RAM per region and the largest symbols
#   perl $MIOS32_PATH/bin/avstack.pl --path <task or function>
#                       static stack analysis with the worst-case call path
################################################################################
```

- Without `ci/tests`: replace the test lines with "make test: no tests yet
  (see Tests in .github/instructions/mios32.instructions.md)".
- Without `release.sh`: replace the release lines with "make release: not
  prepared for automated releases (no release.sh)".
- Targets the application defines itself (e.g. its own `clean`) are
  documented in the block, too.

## Tests (`make test`)

Every application can have tests that a developer runs to check that a
change works, without any AI tool:

```
source source_me_MBHP_CORE_STM32F4      # sets MIOS32_PATH (bash)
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

  Plans and status of the levels: `mios32.todo.instructions.md`. Device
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
- AI assistants (Copilot, Claude) may test a change on a physical device
  with MIOS Studio in batch mode (`make upload`, `make test-device`), but
  only in this order:
  1. Virtual prototype first (`make test-virtual`, MBHP_CORE_STM32F4): the
     changed firmware must boot and answer terminal commands (the virtual
     tests send `help` with `renode_terminal_cmd` and check the help page
     with `renode_terminal_out`, see `etc/renode/README.md`). Without a
     virtual test for this, don't upload.
  2. Only if that passes: upload to the device (with the board check).

  Reason: a firmware that hangs during initialisation can't answer the
  upload request of MIOS Studio any more. Then the MIDIbox can only be
  updated again after opening it and starting the bootloader with the
  bootloader button. The virtual test makes sure that the application is
  responsive, so the next update is possible.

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
  working copy are not touched.
- GitHub Actions (`.github/workflows/mios32_tests.yml`) runs the `compile`
  tests of every application that has `ci/tests`. Pushes and pull requests
  test the priority cores. Started manually with "all cores", it tests all
  cores.
- Keep tests understandable without AI help: a comment at the top of each
  test says what it checks, and `ci/README.md` lists the tests.

## Reviews (`make review`)

Every application can have a review in `<app>/review`, committed to the
repo: a short, high-level description for people who want to understand or
review the application. It has two parts:

| Part | Files | Made by | Cost |
|---|---|---|---|
| measured | `data/` (`meta.txt`, `memusage*.txt`, `stack_<core>.txt`, `facts.txt`, `tests.txt`, `tests_expected.txt`), `memory.svg` | `make gen_review`: `bin/review_gen.sh`, `bin/review_memory_svg.pl` | cheap, no AI: run it any time |
| AI | `ai/`: `meta.txt` (title, date, commit), `summary.md` (one sentence), `findings.md` (at most 6 one-liners), `architecture.md` (building blocks, tasks), `purpose.svg`, `architecture.svg` | `make gen_review_all`: AI agent following `.github/prompts/gen_review.prompt.md` | costly: on demand |
| page | `README.md` (texts, tables, infographics), `index.html` (the same, rendered as HTML because browsers like Safari show `.md` as plain text) | `bin/review_page.pl`, after both targets | cheap |

- The page is crisp and has the same layout for all applications: title,
  one-sentence summary, one freshness line (when and for which commit the
  measured and the AI part were generated; a warning if the AI part is
  older than the application), then:
  1. **Checklist**: the expected tests with their results
  2. **Findings**: measured findings (failed or missing tests, memory regions
     at 90 % or more, stack estimates above the configured size, compiler
     warnings), the memory infographic, then the AI findings
  3. **Architecture overview**: purpose and architecture infographics,
     building blocks, tasks
  Details stay in `data/` (largest symbols, stack paths, sources).
- `make review` (`bin/review_show.sh`) prints `README.md`, then the status
  of both parts against the current `HEAD`, and opens `index.html` in the
  browser. No AI and no toolchain needed.
- `make gen_review` builds all cores of the application (with
  `ci_memcheck.sh`, in a temporary folder), writes `data/` and `memory.svg`,
  runs all tests of the application (`ci_run_tests.sh --level all
  --all-cores`: compile, virtual and device level), and assembles the page
  with the existing `ai/` part.
- The checklist shows each expected test with what it checks and its
  result (passed, FAILED, skipped, not available = not written yet, not
  run), plus additional tests that ran but aren't expected, and a summary
  line. The expected tests of every MIOS32
  application (`EXPECTED_TESTS_MIOS32` in `bin/review_gen.sh`) follow the
  plan in `mios32.todo.instructions.md`: `compile/memcheck`,
  `compile/static_check` (MIOS32-TODO-1), `virtual/boot` (MIOS32-TODO-2),
  `device/boot` (MIOS32-TODO-3). An application can replace the list with
  `CI_EXPECTED_TESTS` in `ci/ci.cfg` (one test per line:
  `<level>/<name>|<what it checks>|<TODO if not built yet>`); a new test
  should use the expected name, so the checklist finds it.
- A review always runs all tests. Tests that can't run (no tests for a level
  yet, no device connected for the device level, an aborted run) are listed
  on the page as "not all tests could be run", with the reason; failed tests
  are marked as such. `make gen_review` still finishes, so the review shows
  the state.
- The review always contains the test results: the checklist (one line per
  test, with "<n> of <m> checks ok") and the complete output of each test
  (`review/data/tests/<level>_<name>.txt`, collapsed on the page). A test
  prints each single check as a line `  ok      <what>` or
  `  FAILED  <what>`, so the review can count them. After adding or changing
  tests of an application, run `make gen_review` and commit the updated
  `review/` together with the tests.
- `make gen_review_all` does the same and starts an AI agent in between. The
  agent is the command line in `MIOS32_AI_CMD` (it gets the task as last
  argument and runs in the repository root); without it, a known agent CLI
  in `PATH` is used. Without an agent, the measured part is updated and the
  script prints the task to give to an AI assistant.
- An AI assistant working in the repository follows the prompt file directly
  (Claude Code: `/gen_review`, Copilot: `/gen_review`) and finishes with
  `bin/review_gen.sh --ai-done <app-dir>` (checks `ai/`, records the commit,
  assembles the page). `--data-only` collects the facts only.
- After a change, `make gen_review` can be run freely. Propose
  `make gen_review_all` only when the purpose or the architecture changed
  noticeably, or when the user asks for it. Commit the updated `review/`
  together with the change or right after it.
- Reference: `apps/sequencers/midibox_seq_v4/review`.

## Static check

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

## Memory check

`bin/ci_memcheck.sh [--all-cores | --cores "<cores>"] [--update] <app-dir>...`
is the generic test behind `ci/tests/compile/memcheck.sh`. It builds each
application in a temporary folder and compares flash, RAM and the number of
compiler warnings with `ci/memusage_baseline.txt`. It fails on any growth
(`MEM_TOLERANCE` bytes allowed for flash/RAM). It also prints a task stack
estimate (warnings only).

- A new application takes part with
  `bin/ci_memcheck.sh --all-cores --update <app-dir>`. `--update` keeps the
  baseline lines of cores that weren't built.
- Stack estimates above the configured size are reported as "accepted worst
  case" on MBHP_CORE_STM32 (STM32F103, few users left) and MBHP_CORE_LPC17
  (no RAM left), as WARNING elsewhere (STM32F4).
- `ci/ci.cfg` also sets `CI_STACK_TASKS` (the app's own tasks,
  `task_function:STACK_SIZE_DEFINE`) and `CI_STACK_CALLS` (call edges via
  function pointers for `avstack.pl --calls`, see below). The MIOS32 tasks
  and hooks are known by the script.
- Update a baseline only for an intended and agreed change, with the same
  toolchain version (the script warns otherwise).
- VS Code: tasks "MIOS32: make test", "MIOS32: make test-all" and "MIOS32: test
  all applications" in `.vscode/tasks.json`. Prompt `/memcheck` for Copilot
  (`.github/prompts/memcheck.prompt.md`) and Claude Code
  (`.claude/commands/memcheck.md`).

## Stack analysis

- `common.mk` always compiles with `-fstack-usage` (`.su` files).
- `bin/avstack.pl [options] [build-dir]` (default `./project_build`) builds a
  call graph from the objects and `.su` files and prints the worst-case stack
  cost per function. It follows calls and tail calls (a call as the last
  statement compiles to a jump), resolves static functions in their own file
  first and gives the same result on every run.
- It can't see calls via function pointers (MIOS32 hooks, MIDI/SysEx
  callbacks, UI page callbacks). Add them with `--calls <file>`: one
  `caller callee` line per edge. A callee name matches the functions of this
  name in all files, e.g. the static `Button_Handler` of every UI page.
  A line `!func` ignores the callees of `func`. Use it for fatal error
  paths that never return (`_abort`, FreeRTOS failure hooks) and for
  debug features that are off by default.
- `--path <func>` prints the most expensive call path from a function. Always
  read it before you trust or act on an estimate.
- The estimate is an upper bound. It chains situations that may never occur
  together, e.g. a debug message inside a MIDI send inside a pattern change.
  Debug message output (`MIOS32_MIDI_SendDebugMessage`, ~380 bytes with
  `vsprintf`) adds ~500 bytes to the worst path of most tasks. Decide with the
  maintainer whether a path is real before you change a stack size, and record
  infeasible paths as `!func` lines with a comment.
- Interrupts run on the main stack (MSP), not on the task stack. A context
  switch stores 64 bytes on the task stack (more with an active FPU context on
  the F4), which `ci_memcheck.sh` adds. Task stack sizes are defined in bytes
  in `mios32_config.h` and passed to `xTaskCreate()` divided by 4.
- At runtime, the MIOS Studio terminal command `memory` (where the app
  provides it) shows the real allocation and is the way to confirm an estimate.

## Programming model "traditional"

`programming_models/traditional/main.c` creates these tasks (1 ms period each):

| Task | Calls | Stack define |
|---|---|---|
| `TASK_Hooks` | `MIOS32_DIN_Handler(APP_DIN_NotifyToggle)`, `MIOS32_ENC_Handler(APP_ENC_NotifyChange)`, `MIOS32_AIN_Handler(APP_AIN_NotifyChange)`, COM receive, `APP_Tick()` | `MIOS32_TASK_HOOKS_STACK_SIZE` |
| `TASK_MIDI_Hooks` | `MIOS32_MIDI_Periodic_mS()`, `MIOS32_MIDI_Receive_Handler(APP_MIDI_NotifyPackage)` (SysEx callbacks run here too), `APP_MIDI_Tick()` | `MIOS32_TASK_MIDI_HOOKS_STACK_SIZE` |

Callbacks run **in the task that calls them**, so a slow or stack-hungry
action in a button handler (e.g. SD card access) runs on the hooks task's
stack. Applications create further tasks themselves (often in
`mios32/tasks.c`). `APP_SRIO_ServicePrepare/Finish` run around the shift
register scan; `APP_Background` runs in the idle loop.

Feature switches in `mios32_config.h` (`MIOS32_DONT_USE_*`) remove drivers
and save memory.

## Concurrency

- Shared resources are protected by FreeRTOS recursive mutexes, usually
  wrapped in `MUTEX_*_TAKE/GIVE` macros that poll with a 1-tick timeout.
- Never take a mutex inside `portENTER_CRITICAL()`: take it first, then enter
  the critical section.
- SD card: the application's SD mutex guards whole file operations. The
  driver's `MIOS32_SDCARD_MUTEX_TAKE` guards each SPI transfer; it is often
  mapped to a J16 mutex because the SD card and the ENC28J60 Ethernet chip
  share that SPI port.

## SD card and files

- `mios32_sdcard.c` transfers 512-byte sectors via SPI DMA but waits for
  completion (no task switch): about 500 µs per sector, about 1 MB/s. The SPI
  prescaler is set again for each sector because the port may be shared.
- `modules/file` (`FILE_*`) wraps FatFS with **one read and one write
  handle**. Several files are used in turn by keeping a `file_t` per
  file: `FILE_ReadOpen` once, then `FILE_ReadReOpen` / `FILE_ReadClose`
  around each access. `FILE_CheckSDCard()` is polled to detect card changes.
- All file access is synchronous and blocks the calling task.

## Debugging

- `DEBUG_MSG()` sends text to the MIOS Studio terminal (usually mapped to a
  mutex-protected `APP_SendDebugMessage`).
  It goes to the debug port (`MIOS32_MIDI_DebugPortGet()`, default USB0).
  A terminal command switches it to the port of the command only while the
  command is parsed (`SEQ_TERMINAL_Parse()`, `mios32/common/mios32_midi.c`): messages
  of other tasks, e.g. from the SD card handler, still go to the default
  port.
- Several applications build for macOS/iOS emulation
  (`MIOS32_FAMILY_EMULATION`), where tasks and mutexes are replaced. Shared
  core code must therefore use the task/mutex macros, never FreeRTOS calls
  directly.
