---
applyTo: "**"
description: "General MIOS32 development knowledge: repository layout, cores, safety rules for physical devices, build, memory, tasks, concurrency, SD card, debugging, and which skill covers which procedure"
---

# MIOS32 development knowledge

General facts that apply to every MIOS32 application. Facts about a single
application belong in its own `<app>.instructions.md`. Procedures (tests,
uploads, reviews, memory check, application setup) are skills in
`.claude/skills/`, loaded when a task needs them (see "Skills" below).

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

## Physical devices (always)

- **Never upload a `.hex` to a core module of another board.** Before every
  upload ask the device for its board
  (`MIOS_Studio --batch --query`, line `Board: MBHP_CORE_...`) and upload only
  a build for exactly this board. Another application for the same board is
  allowed. Scripts upload only via `device_upload` of `bin/device_lib.sh`,
  which does this check.
- **Virtual prototype first:** upload a changed firmware only after
  `make test-virtual` showed that it boots and answers terminal commands. A
  firmware that hangs during initialisation can only be updated again after
  opening the MIDIbox and pressing the bootloader button.
- **Every firmware change gets a hardware test** on a connected core before it is merged
  (rule of the maintainer): don't propose to skip it. Use test files with own names, so that
  files of the user on the SD card aren't touched.
- Upload, run device tests or write flash outside the application area
  (e.g. with the bootloader updater) only when the maintainer asked for it.
- Details and procedure: skill `device-upload`. GitHub CI never runs device
  tests.

## Building

- Toolchain: Arm GNU Toolchain 12.3.Rel1 (`arm-none-eabi-gcc 12.3.1`). The
  memory baselines depend on this exact version.
- `source_me_<BOARD>` can be sourced from bash and zsh (zsh since 2026-12-29:
  before, `MIOS32_PATH` was wrong there and `make` didn't find `common.mk`).
  Scripts and assistants use bash:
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
  copy untouched, build only `$(PROJECT_OUT)/project.bin` with `KEEP_HEX=1`
  (without it, an existing `project.hex` is deleted):
  ```
  make PROJECT_OUT=/tmp/x dirs && make -j8 KEEP_HEX=1 PROJECT_OUT=/tmp/x /tmp/x/project.bin
  ```
- Source files of another folder (e.g. `../other_app/core/x.c`) are compiled
  to `$(PROJECT_OUT)/../other_app/...`, i.e. next to the output folder.
- Editors (IntelliSense of VS Code, clangd): `bin/vscode_intellisense.sh
  [--core <core>]` writes `compile_commands.json` into the repository root
  (not in git, machine specific) from `make -s print_compile_info`
  (`common.mk`, builds nothing). `.vscode/c_cpp_properties.json` uses it;
  the VS Code task "MIOS32: IntelliSense" runs it when the folder is opened.
  Shared files (`mios32/`, `modules/`) get the flags of
  `apps/templates/app_skeleton`, so app-specific `mios32_config.h` settings
  don't apply there. Rerun after Makefile changes. Application folders opened as the VS Code
  workspace have their own `.vscode/` (MIDIbox SEQ V4, V4 Lite,
  `bootloader/updater`; setup: skill `app-setup`).
- `make test` (skill `app-tests`), `make upload`/`make test-device` (skill
  `device-upload`), `make review`/`make gen_review` (skill `gen-review`),
  `make release VERSION=<version>` (runs `release.sh`, see skill
  `app-setup`). Release order: tests, review (`make gen_review` with the
  device), commit and merge into master, then the package from master, then
  the tag (skill `app-setup`, "Release order"). A release tag (name =
  package name, e.g. `midibox_seq_v4_098`) is created only together with
  such a release package, when the maintainer asks for it. Every application `Makefile` documents its targets in a
  header block (template: skill `app-setup`).

## Memory accounting

- **Flash used** = size of `project.bin` (includes the bootloader,
  `.mios32_bsl`). **RAM used** = `__ram_end` − origin of the `RAM` region,
  including `.data`, `.bss`, the FreeRTOS heap (task stacks are allocated
  from it) and the `_Minimum_Stack_Size` reserve.
- Measure the effect of a change with the memory check (skill `memcheck`:
  `bin/ci_memcheck.sh`, `bin/memusage.pl --top N`, stack analysis with
  `bin/avstack.pl`).

CCM RAM and DMA (STM32F4): a DMA transfer from or to the CCM RAM never
finishes. Local variables are affected, too, if the FreeRTOS heap, and with it
the task stacks, is there (`MIOS32_FREERTOS_HEAP_SECTION`, e.g. MIDIbox NG).
`MIOS32_SPI_TransferBlock()` transfers such buffers with the CPU (with a
callback it returns -4); other DMA code has to avoid them. Renode doesn't model
this restriction, only a device test can find such a mistake.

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

## Wording for hardware

Buttons, encoders and LEDs are connected to **DIN pins** and **DOUT pins**, named by shift
register and pin like in the configuration files ("DIN pin SR 2, D0"). Don't call a pin "register".
The name of a module doesn't tell how it is wired (a MBHP_DIO_MATRIX is also used for buttons at single
DIN pins): ask the user, see skill `hw-troubleshooting`.

## Concurrency

- Shared resources are protected by FreeRTOS recursive mutexes, usually
  wrapped in `MUTEX_*_TAKE/GIVE` macros that poll with a 1-tick timeout.
  Applications that send MIDI from several tasks also map
  `MIOS32_MIDI_MUTEX_TAKE/GIVE` to MIDIOUT in `mios32_config.h` (SysEx
  acknowledges of `mios32_midi.c`, MIOS32-TODO-8).
- Release a mutex on every way out of a function (early `return`, error
  branch, `goto`): a missing `GIVE` blocks all other tasks until the restart,
  while the task that holds it continues (recursive mutex), so the terminal
  still answers. In terminals, take `MUTEX_MIDIOUT` around the call of the
  parse function, not inside of it.
- Two mutexes: every task has to take them in the same order, otherwise they
  can deadlock. Terminals and the file browser handler take MIDIOUT, then
  SDCARD; OSC senders take MIDIOUT, then UIP. Received OSC messages are handled
  with UIP taken: if the application takes MIDIOUT there, set
  `UIP_TASK_MIDIOUT_BEFORE_UIP 1` in its `mios32_config.h` (MIDIOUT is only taken if a
  packet has been received). If it takes another mutex there which is also held while
  other tasks send (MIDIO128 V3: SDCARD), map it to `UIP_TASK_MUTEX_RECEIVE_TAKE/GIVE`.
  MIDIO128 V3 and MIDIbox CV V2 use the order SDCARD, MIDIOUT. So don't send MIDI or print
  debug messages with `MUTEX_MIDIOUT` while holding only SDCARD or UIP. Known
  violations are listed in the TODO files and wishlists of the applications.
- Never take a mutex inside `portENTER_CRITICAL()`: take it first, then enter
  the critical section.
- SD card: the application's SD mutex guards whole file operations. The
  driver's `MIOS32_SDCARD_MUTEX_TAKE` guards each SPI transfer; it is often
  mapped to a J16 mutex because the SD card and the ENC28J60 Ethernet chip
  share that SPI port.

## SD card and files

- CID and CSD: a fast card sends the start token right after the response of
  the command, so `MIOS32_SDCARD_SendSDCCmd()` doesn't clock its extra byte for
  these two commands (else all data are shifted by one byte, which also gave
  mkfs a wrong card size). The emulated card doesn't show this.
- Consecutive sectors: a card needs 0.5 to 1 ms until it answers a read command. Enclose time
  critical reads of a file with `MIOS32_SDCARD_ReadStreamBegin()/End()` (MIDIbox SEQ V4: patterns are
  read in half the time). The SPI port and its mutex are held in between: no waiting for other
  mutexes or tasks, no debug messages, no access to other devices at this port, `End` on each
  exit path.
- `mios32_sdcard.c` transfers 512-byte sectors via SPI DMA but waits for
  completion (no task switch): about 500 µs per sector, about 1 MB/s. The SPI
  prescaler is set again for each sector because the port may be shared.
- `modules/file` (`FILE_*`) wraps FatFS with **one read and one write
  handle**. Several files are used in turn by keeping a `file_t` per
  file: `FILE_ReadOpen` once, then `FILE_ReadReOpen` / `FILE_ReadClose`
  around each access. `FILE_CheckSDCard()` is polled to detect card changes.
  An upload from MIOS Studio keeps the write handle open over many messages,
  while other tasks run: never mount the card again meanwhile, and expect that
  `FILE_WriteOpen()` fails.
- All file access is synchronous and blocks the calling task.

## Debugging

- `DEBUG_MSG()` sends text to the MIOS Studio terminal (usually mapped to a
  mutex-protected `APP_SendDebugMessage`).
  It goes to the debug port (`MIOS32_MIDI_DebugPortGet()`, default USB0).
  A terminal command switches it to the port of the command only while the
  command is parsed (`SEQ_TERMINAL_Parse()`, `mios32/common/mios32_midi.c`): messages
  of other tasks, e.g. from the SD card handler, still go to the default
  port.
- `sprintf`, `vsprintf` and the debug messages use the small MIOS32 printf
  (`mios32/common/printf-stdarg.c`): only `%s %d %u %x %X %b %c` with the
  flags `-` and `0` and a width. No precision (`%.20s`, `%.*s` print
  garbage such as `*s`), no `*`, no `%f`, no `l`/`ll` sizes: trim strings
  into a buffer, print floats as integers (e.g. BPM × 10).- Several applications build for macOS/iOS emulation
  (`MIOS32_FAMILY_EMULATION`), where tasks and mutexes are replaced. Shared
  core code must therefore use the task/mutex macros, never FreeRTOS calls
  directly.


## Skills

Procedures are skills in `.claude/skills/<name>/SKILL.md`, read by Claude
Code and GitHub Copilot (`/<name>`, or loaded automatically when a task
matches the description). Read the skill before doing the task.

| Skill | Use it for |
|---|---|
| `app-tests` | running and writing tests (`make test`, levels, `ci/`, static check, baselines, CI) |
| `device-upload` | any upload to a physical MIDIbox, device tests (board check, virtual first) |
| `memcheck` | flash/RAM/stack measurement, memory baselines, stack analysis |
| `gen-review` | the review of an application (`review/`, AI part) |
| `app-setup` | preparing an application: knowledge file, tests, Makefile header, Markdown docs, `release.sh`, VS Code, review |
| `mios-studio` | MIOS Studio (`tools/mios_studio`) |
| `osc-setup` | OSC/Ethernet of a connected MIDIbox: configure and debug it in the MIOS terminal (for users, works without the repository) |
| `hw-troubleshooting` | a MIDIbox that doesn't work as expected: inputs, outputs, module order, LCD, SD card, hanging core (for users, with MIOS Studio) |
| `github-release` | "release in GitHub": commit, merge into master, push, delete the branch (not a GitHub Releases entry or tag) |

Open TODOs of the test infrastructure: `mios32.todo.instructions.md` (read
it when you work on tests or tools; not loaded by default).
