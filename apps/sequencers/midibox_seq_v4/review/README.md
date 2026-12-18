# MIDIbox SEQ V4 - Review

A 16-track MIDI and CV/gate step sequencer of the MIDIbox platform: V4 on the LPC1769 and STM32F103 core modules, V4+ with more memory on the STM32F407; patterns, songs and the hardware setup are stored on an SD card.

Measured 2026-12-18, commit `211afd02` + uncommitted changes (`make gen_review`) · AI part 2026-12-18, commit `211afd02`

## Checklist

| Result | Test | Checks | Note |
|---|---|---|---|
| ✅ passed | `compile/memcheck` | builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate | 13s |
| ⬜ not available | `compile/static_check` | static code analysis of the sources, new findings fail | not written yet (MIOS32-TODO-1) |
| ⬜ not available | `virtual/boot` | virtual prototype: boot, boot message, a button press, a MIDI note out | not written yet (MIOS32-TODO-2) |
| ⬜ not available | `device/boot` | physical device: boot message, minimum free heap | not written yet (MIOS32-TODO-3) |

4 expected · 1 passed · 0 failed · 3 not run · cores: STM32F407, LPC1769, STM32F103

## Findings

- ⬜ 3 of 4 tests didn't run: `compile/static_check`, `virtual/boot`, `device/boot`.
- ⚠️ Memory nearly full (≥ 90 %): LPC1769: RAM 99 % (0.4 KB free), RAMAHB 96 % (1.4 KB free); STM32F103: RAM 93 % (4.7 KB free).
- ⚠️ Stack estimate above the configured size (static worst case): STM32F407 5 of 6 tasks (up to 152 %); LPC1769 6 of 6 tasks (up to 219 %); STM32F103 6 of 6 tasks (up to 219 %). Details: `data/stack_<core>.txt`.
- ℹ️ Compiler warnings: STM32F407 51, LPC1769 8, STM32F103 6.

![Memory consumption](memory.svg)

From the code review (AI, commit `211afd02`):

- The LPC1769 is the memory limit: any new static buffer on V4 must be paid for elsewhere; the STM32F407 (V4+) has plenty of headroom and its 64 KB CCM RAM is unused.
- The stack estimates exceed the configured sizes partly through paths that can't occur together; on the LPC1769 and STM32F103 this is accepted, on the STM32F407 it is open (SEQ-TODO-1).
- The disk page runs SD operations and the MIDI file export inside the button callback, which drives the worst-case stack of `TASK_Hooks` (SEQ-TODO-3).
- Synced pattern changes read the SD card in `TASK_MIDI` with interrupts masked; slow cards can cause MIDI jitter.
- Only compile-level tests exist: sequencing, MIDI timing, UI and SD card behaviour are checked by hand on hardware.
- MIDIbox SEQ V4 Lite shares most of `core/`: test it as well when the core changes; a new source file also goes into the V4 Lite `Makefile` and the macOS Xcode project.

## Architecture overview

![Purpose](ai/purpose.svg)

![Architecture](ai/architecture.svg)

- **Hooks and tasks**: `core/app.c` connects the MIOS32 hooks to the `SEQ_*` modules; `mios32/tasks.c` creates the tasks and 5 mutexes.
- **Sequencer engine**: `core/seq_core.c` (ticks, steps, effects chain), data model in `seq_layer.c`, `seq_par.c`, `seq_trg.c`, `seq_cc.c`.
- **Effects**: `seq_robotize.c`, `seq_humanize.c`, `seq_lfo.c`, `seq_groove.c`, `seq_scale.c`; echo and limit in `seq_core.c`.
- **MIDI and CV**: `seq_midi_in.c`, `seq_midi_router.c`, `seq_record.c`, `seq_live.c`, `seq_cv.c`; MIDI OUT queue and BPM in `modules/sequencer`.
- **User interface**: 53 files `core/seq_ui*.c`, 58 pages; buttons and LEDs mapped at runtime from `MBSEQ_HW.V4` (`hwcfg/`).
- **Storage**: `core/seq_file*.c` (sessions, banks, songs, mixer, grooves, config), `seq_midimp.c`, `seq_midexp.c`.
- **Remote control**: `seq_terminal.c`, `seq_blm.c`, remote UI in `seq_ui.c`, OSC in `modules/uip_task_standard`.
- **Emulation**: `macos/` (maintained), `ipad/` and `gnustep/` run the same core.

| Task | Priority | Job |
|---|---|---|
| `TASK_MIDI` | +4, 1 ms | sequencer engine, MIDI OUT, CV |
| `TASK_Period1mS` | +2 | pattern switch, fast LEDs, BLM scan |
| `TASK_Period1mS_LowPrio` | +2 | LCD/LED redraw, SD card, deferred save |
| uIP task | +3 | Ethernet, OSC |
| `TASK_Hooks`, `TASK_MIDI_Hooks` | MIOS32 | buttons and encoders; MIDI IN and SysEx |
