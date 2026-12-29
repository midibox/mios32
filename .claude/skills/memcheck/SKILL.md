---
name: memcheck
description: "Run the MIOS32 memory check (flash, RAM, compiler warnings, task stack estimate) for an application and explain the result; also how memory is accounted, how baselines are updated and how the static stack analysis (avstack.pl) works. Use it to measure the RAM/flash effect of a change."
argument-hint: "[app-dir ...]"
---

Run the MIOS32 memory check and report the result.

1. Find the application: use the one named in the request, or else the
   application folder of the currently open file (`apps/<category>/<app>`).
   For MIDIbox SEQ V4, check `apps/sequencers/midibox_seq_v4` and
   `apps/sequencers/midibox_seq_v4_lite` together. After a change of shared
   code (`mios32/`, `modules/`, ...) check all applications with
   `ci/memusage_baseline.txt` that use it: their values change as well, and
   GitHub CI fails if their baselines aren't updated in the same change.
2. From the repository root run:
   `bin/ci_memcheck.sh <app-dir> [<app-dir> ...]`
   (needs bash, perl and `arm-none-eabi-gcc` 12.3.Rel1 in PATH). It builds
   the priority cores MBHP_CORE_STM32F4 and MBHP_CORE_LPC17. Add `--all-cores`
   only for a release or when the other cores are asked for.
   (`make test` in the application folder runs this check and the
   app's other tests.)
3. Report briefly:
   - per core: flash and RAM free, the change against the baseline, and
     whether there are new compiler warnings
   - whether the check passed; on growth, which build grew and by how much
   - task stack warnings that are new or worse than the known findings in the
     application's `.github/instructions/<app>.instructions.md`, judged on
     MBHP_CORE_STM32F4; on MBHP_CORE_STM32 (STM32F103) and MBHP_CORE_LPC17
     worst-case overruns are accepted
4. Don't change code. If the growth comes from an intended change with no
   RAM growth and at most 50 KB more flash, update the baseline with
   `bin/ci_memcheck.sh --update <app-dir>` and commit it with the change
   (see "Memory comes first" in `.github/copilot-instructions.md`). RAM
   growth or more than 50 KB flash: the maintainer decides first.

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
- Update a baseline only for an intended change (agreed by the maintainer
  if RAM grows or flash grows by more than 50 KB), with the same
  toolchain version (the script warns otherwise).
- VS Code: tasks "MIOS32: make test", "MIOS32: make test-all" and "MIOS32: test
  all applications" in `.vscode/tasks.json`.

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
