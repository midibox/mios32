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
| `bin/` | Tools: `avstack.pl`, `memusage.pl`, `ci_memcheck.sh` |
| `source_me_<BOARD>` | Environment for one core |
| `apps/<category>/<app>/` | Applications: `Makefile`, `mios32/mios32_config.h`, sources, `release.sh`, `CHANGELOG.txt` |

## Cores

| Board (`source_me_*`) | MCU | Flash | Main RAM | Extra RAM |
|---|---|---|---|---|
| `MBHP_CORE_STM32` | STM32F103RE | 512 KB | 64 KB | - |
| `MBHP_CORE_LPC17` | LPC1769 | 512 KB | 32 KB | 32 KB AHB RAM (`RAMAHB`, e.g. via `AHB_SECTION`) |
| `MBHP_CORE_STM32F4` | STM32F407VG | 1 MB (incl. 16 KB bootloader, 2 × 16 KB EEPROM emulation) | 128 KB | 64 KB CCM RAM (`CCMRAM`, no DMA access) |

`source_me_BLUE_PILL` also exists. On the STM32F4 the FPU isn't enabled
(hard-float leads to a crash, see `common.mk`).

## Building

- Toolchain: Arm GNU Toolchain 12.3.Rel1 (`arm-none-eabi-gcc 12.3.1`). The
  memory baselines depend on this exact version.
- `source_me_<BOARD>` uses `BASH_SOURCE`, so it must be sourced **from bash**.
  In zsh, `MIOS32_PATH` ends up wrong and the build fails with missing `.mk` files.
  ```
  bash -c 'source ../../../source_me_MBHP_CORE_STM32F4 && make'
  ```
- `make` in the application folder writes `project.hex` into that folder and
  objects to `project_build/`. `make cleanall` is needed when switching cores.
- `PROJECT_OUT` can be overridden to build elsewhere. The `all` target still
  deletes and writes `project.hex` in the app folder; to leave the working
  copy untouched, build only `$(PROJECT_OUT)/project.bin`:
  ```
  make PROJECT_OUT=/tmp/x dirs && make -j8 PROJECT_OUT=/tmp/x /tmp/x/project.bin
  ```
- Source files of another folder (e.g. `../other_app/core/x.c`) are compiled
  to `$(PROJECT_OUT)/../other_app/...`, i.e. next to the output folder.
- `release.sh <dir>` in an application builds the release `.hex` for all
  cores. Release folders aren't committed.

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

## Memory check (CI)

`bin/ci_memcheck.sh [--all-cores | --cores "<cores>"] [--update] <app-dir>...`
builds each application in a temporary folder, without touching the
working copy: by default for the reference core MBHP_CORE_STM32F4 only;
with `--all-cores` for all cores of the app's `CI_CORES` (releases, or on
demand). It
compares flash and RAM with `<app-dir>/memusage_baseline.txt` and fails on
any growth (`MEM_TOLERANCE` bytes allowed). It also prints a task stack
estimate (warnings only).

- Run it before proposing a change as finished. The full run of two applications takes well under a minute.
- An application takes part by committing `memusage_baseline.txt`
  (`--update --all-cores` for a new app; `--update` keeps the lines of cores
  that weren't built). GitHub Actions (`.github/workflows/mios32_memcheck.yml`)
  checks every application that has one on the STM32F4, and all cores when
  started manually with "all cores".
- Stack estimates above the configured size are reported as "accepted worst
  case" on MBHP_CORE_STM32 (STM32F103, few users left), as WARNING elsewhere.
- `<app-dir>/ci_memcheck.cfg` (optional, sourced by bash) sets `CI_CORES`,
  `CI_STACK_TASKS` (the app's own tasks, `task_function:STACK_SIZE_DEFINE`)
  and `CI_STACK_CALLS` (call edges via function pointers for `avstack.pl
  --calls`, see below). The MIOS32 tasks and hooks are known by the script.
- Update a baseline only for an intended and agreed change, with the same
  toolchain version (the script warns otherwise).
- VS Code: tasks "MIOS32: memory check" in `.vscode/tasks.json`. Prompt
  `/memcheck` for Copilot (`.github/prompts/memcheck.prompt.md`) and Claude
  Code (`.claude/commands/memcheck.md`).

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
- Several applications build for macOS/iOS emulation
  (`MIOS32_FAMILY_EMULATION`), where tasks and mutexes are replaced. Shared
  core code must therefore use the task/mutex macros, never FreeRTOS calls
  directly.
