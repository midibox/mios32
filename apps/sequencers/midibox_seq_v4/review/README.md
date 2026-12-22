# MIDIbox SEQ V4 - Review

A 16-track MIDI and CV/gate step sequencer of the MIDIbox platform: V4 on the LPC1769 and STM32F103 core modules, V4+ with more memory on the STM32F407; patterns, songs and the hardware setup are stored on an SD card, and terminal commands (`ai ...`) let scripts and AI assistants compose on it.

Measured 2026-12-22, commit `0ab84e99` (`make gen_review`) · AI part 2026-12-22, commit `3d25d57c`

## Checklist

| Result | Test | Checks | Note |
|---|---|---|---|
| ✅ passed | `compile/memcheck` | builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate | 14s |
| ✅ passed | `compile/static_check` | each compiler warning of the make output against the baseline; new warnings fail | 9s, 3 of 3 checks ok |
| ✅ passed | `virtual/boot` | virtual prototype (Renode): boot, boot message, terminal command, a button press, MIDI out | 29s, 9 of 9 checks ok |
| ⏭️ skipped | `device/boot` | physical device (MIOS Studio): upload, boot message, terminal command | MIOS32_TEST_DEVICE not set: no device connected |
| ✅ passed | `virtual/clock` | - | additional test, 18s, 4 of 4 checks ok |
| ✅ passed | `virtual/songmode` | - | additional test, 91s, 6 of 6 checks ok |
| ✅ passed | `virtual/songpos` | - | additional test, 15s, 10 of 10 checks ok |

4 expected · 6 passed · 0 failed · 1 not run · cores: STM32F407, LPC1769, STM32F103

<details><summary>Output of <code>compile/memcheck</code>: passed</summary>

```text
Building midibox_seq_v4           for MBHP_CORE_STM32F4  ... ok
Building midibox_seq_v4           for MBHP_CORE_LPC17    ... ok
Building midibox_seq_v4           for MBHP_CORE_STM32    ... ok

Toolchain: arm-none-eabi-gcc (Arm GNU Toolchain 12.3.Rel1 (Build arm-12.35)) 12.3.1 20230626

Application              Core                    Flash used     free        RAM used     free     RAM2 used  dFlash    dRAM  warnings
--------------------------------------------------------------------------------------------------------------------------------------
midibox_seq_v4           MBHP_CORE_STM32F4   491.2K/1024.0K   532.8K    72.6K/128.0K    55.4K    0.0K/64.0K       0       0     51/51
midibox_seq_v4           MBHP_CORE_LPC17      421.6K/512.0K    90.4K     31.6K/32.0K     0.4K   30.6K/32.0K       0       0       8/8
midibox_seq_v4           MBHP_CORE_STM32      428.2K/512.0K    83.8K     59.3K/64.0K     4.7K             -       0       0       6/6

(warnings: compiler warnings now/baseline, '!' = more than in the baseline)

Task stacks (static worst-case estimate of avstack.pl, +64 bytes for the context switch):
Application              Core               Task                       est.   size   use  worst-case path
midibox_seq_v4           MBHP_CORE_STM32F4  TASK_Hooks                 2732   2100  130%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>Button_Handler@seq_ui_disk.o>...  <-- WARNING
midibox_seq_v4           MBHP_CORE_STM32F4  TASK_MIDI_Hooks            2880   2100  137%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>SEQ_UI_REMOTE_MIDI_Receive>...  <-- WARNING
midibox_seq_v4           MBHP_CORE_STM32F4  UIP_TASK_Handler           1116   2100   53%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midibox_seq_v4           MBHP_CORE_STM32F4  TASK_MIDI                  2384   2100  113%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>...  <-- WARNING
midibox_seq_v4           MBHP_CORE_STM32F4  TASK_Period1mS             2748   2100  130%  SEQ_TASK_Period1mS>SEQ_BLM8X8_ButtonHandler>APP_SEQ_BLM8X8_NotifyToggle>SEQ_UI_Button_Handler>...  <-- WARNING
midibox_seq_v4           MBHP_CORE_STM32F4  TASK_Period1mS_LowPrio     2124   1400  151%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_UI_LCD_Handler>LCD_Handler@seq_ui_edit.o>...  <-- WARNING
midibox_seq_v4           MBHP_CORE_LPC17    TASK_Hooks                 2188   1000  218%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>Button_Handler@seq_ui_disk.o>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_LPC17    TASK_MIDI_Hooks            2336   1400  166%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>SEQ_UI_REMOTE_MIDI_Receive>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_LPC17    UIP_TASK_Handler           1100   1000  110%  UIP_TASK_DHCP_EnableSet>dhcpc_init>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_LPC17    TASK_MIDI                  1848   1400  132%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_LPC17    TASK_Period1mS             2204   1400  157%  SEQ_TASK_Period1mS>SEQ_BLM8X8_ButtonHandler>APP_SEQ_BLM8X8_NotifyToggle>SEQ_UI_Button_Handler>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_LPC17    TASK_Period1mS_LowPrio     2124   1400  151%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_UI_LCD_Handler>LCD_Handler@seq_ui_edit.o>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    TASK_Hooks                 2188   1000  218%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>Button_Handler@seq_ui_disk.o>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    TASK_MIDI_Hooks            2328   1400  166%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>SEQ_UI_REMOTE_MIDI_Receive>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    UIP_TASK_Handler           1116   1000  111%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    TASK_MIDI                  1848   1400  132%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    TASK_Period1mS             2204   1400  157%  SEQ_TASK_Period1mS>SEQ_BLM8X8_ButtonHandler>APP_SEQ_BLM8X8_NotifyToggle>SEQ_UI_Button_Handler>...  (accepted worst case)
midibox_seq_v4           MBHP_CORE_STM32    TASK_Period1mS_LowPrio     2124   1400  151%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_UI_LCD_Handler>LCD_Handler@seq_ui_edit.o>...  (accepted worst case)

OK: no flash/RAM growth and no new compiler warnings compared to the baseline (missing baselines are reported as 'new')
```

</details>

<details><summary>Output of <code>compile/static_check</code>: passed</summary>

```text
Building midibox_seq_v4           for MBHP_CORE_STM32F4  ... ok (28 warnings)
Building midibox_seq_v4           for MBHP_CORE_LPC17    ... ok (5 warnings)
Building midibox_seq_v4           for MBHP_CORE_STM32    ... ok (3 warnings)

Warnings in the make output, compared with ci/static_check_baseline.txt:
  ok      MBHP_CORE_STM32F4: no new warnings (28, 0 of them in apps/sequencers/midibox_seq_v4)
  ok      MBHP_CORE_LPC17: no new warnings (5, 1 of them in apps/sequencers/midibox_seq_v4)
  ok      MBHP_CORE_STM32: no new warnings (3, 0 of them in apps/sequencers/midibox_seq_v4)

OK: no new compiler warnings
```

</details>

<details><summary>Output of <code>virtual/boot</code>: passed</summary>

```text
LCD after 1.5 s:
  | MIDIbox SEQ V4+.099 (C) 2026 T. Klose                                           
  | Searching for SD Card...                                                        
LCD after 4 s:
  | G1T1   Def. Chn. 1    PA:Note   TA:Gate Step  1   C-3  Vel:100 Len: 75%    NoCat
  | C-3 <---- ---- ---- C-3  ---- ---- ---- C-3  ---- ---- ---- C-3  ---- ---- ---- 
  ok      boot message 'MIDIbox SEQ V4' after 1.5 s
  ok      no SD card error after 4 s
  ok      edit page of G1T1 after 4 s
Terminal output of 'help' (52 lines):
  | Welcome to MIDIbox SEQ V4+.099!
  | Following commands are available:
  |   system:         print system info
  |   help:           this page
  ok      terminal: 'help' answers with 'Welcome to MIDIbox SEQ V4'
  ok      terminal: the help page lists the commands, from 'system' to 'help'
  ok      PLAY: MIDI Start (FA) is the first byte at MIDI OUT1 (got: fa)
  ok      PLAY: 101 MIDI clocks in 1.8 s (140 BPM, expected 100..103)
Note On events (step:note:velocity): step1:3c:100 step5:3c:100 step9:3c:100 step13:3c:100 step17:3c:100
  ok      16 steps played (last step: 17)
  ok      4 notes in 16 steps: C-3 (3c), velocity 100 on steps 1, 5, 9, 13 (got: step1:3c:100 step5:3c:100 step9:3c:100 step13:3c:100)
```

</details>

<details><summary>Output of <code>device/boot</code>: skipped</summary>

```text
MIOS32_TEST_DEVICE isn't set (part of the MIDI port name of the device), skipped
```

</details>

<details><summary>Output of <code>virtual/clock</code>: passed</summary>

```text
  ok      15 ms clocks: last tick after 14048 us (expected 14062 +-600)
  ok      20 ms clocks: last tick after 18954 us (expected 18750 +-600)
  ok      120 clocks: 1920 ticks, none lost (got <ticks>:<wrong>: 1920:0)
  ok      delay of MIDI OUT1 follows the tempo (got: 9 11 10 8 ticks, expected 9 11 ... 8|9)
```

</details>

<details><summary>Output of <code>virtual/songmode</code>: passed</summary>

```text
  ok      measures: same state as in playback at 10 song positions (3 song steps)
  ok      ratopc: same state as in playback at 10 song positions (3 song steps)
  ok      guide: same state as in playback at 12 song positions (3 song steps)
  ok      guideswitch: same state as in playback at 9 song positions (4 song steps)
  ok      longmeasure: same state as in playback at 8 song positions (3 song steps)
  ok      songjump: same state as in playback at 10 song positions (3 song steps)
```

</details>

<details><summary>Output of <code>virtual/songpos</code>: passed</summary>

```text
Played ticks (<first tick>:<number>): 0:225 0:105 480:105 1536:137 0:256 0:56
  ok      Master mode: F2 is ignored, no jump (got: 0:225, expected tick 0 and more than 150 ticks)
  ok      F2 + Start: starts at tick 0 (got: 0:105)
  ok      F2 + Continue + clock: starts at tick 480 (got: 480:105)
  ok      F2 + Continue: reference step 5 (got: 0x05 0x00)
  ok      F2 + Continue + 3 clocks: starts at tick 1536 (got: 1536:137)
  ok      F2 + Continue + 3 clocks: no clock is lost (got: 1536:137, expected at least 129 ticks)
  ok      Start, 16 clocks interrupted by 3 x Stop/Continue: 256 ticks from tick 0 (got: 0:256)
  ok      Stop + Start while running: starts at tick 0 (got: 0:56)
  ok      MIDI OUT1: Start/Continue/Stop events (got: fa fc fa fc fb fc fb fc fa fc fb fc fb fc fb fc fa fc, expected: fa fc fa fc fb fc fb fc fa fc fb fc fb fc fb fc fa fc)
  ok      no further jumps (got: none)
```

</details>

## Findings

- ⬜ 1 of 7 tests didn't run: `device/boot`.
- ⚠️ Memory nearly full (≥ 90 %): LPC1769: RAM 99 % (0.4 KB free), RAMAHB 96 % (1.4 KB free); STM32F103: RAM 93 % (4.7 KB free).
- ⚠️ Stack estimate above the configured size (static worst case): STM32F407 5 of 6 tasks (up to 152 %); LPC1769 6 of 6 tasks (up to 219 %); STM32F103 6 of 6 tasks (up to 219 %). Details: `data/stack_<core>.txt`.
- ℹ️ Compiler warnings: STM32F407 51, LPC1769 8, STM32F103 6.

![Memory consumption](memory.svg)

From the code review (AI, commit `3d25d57c`):

- The LPC1769 is the memory limit: any new static buffer on V4 must be paid for elsewhere; the STM32F407 (V4+) has plenty of headroom and its 64 KB CCM RAM is unused.
- The stack estimates exceed the configured sizes partly through paths that can't occur together; on the LPC1769 and STM32F103 this is accepted, on the STM32F407 it is open (SEQ-TODO-1); the worst case of `TASK_Hooks` comes from SD operations and the MIDI file export inside the button callback of the disk page (SEQ-TODO-3).
- Pattern changes in song mode: the ticks of the next step can be generated before the new pattern has been loaded (`SEQ_CORE_AddForwardDelay()` in `core/seq_core.c`, loading in `TASK_Period1mS`); then the first step comes from the old pattern and "Restart all Tracks on Pattern Change" takes effect one step late (seen in Renode, not checked on hardware).
- The `ai` terminal commands (`core/seq_terminal.c`) are an interface for scripts and the skill `seq-compose`: an incompatible change of their output needs a new `AI_PROTOCOL_VERSION` and an update of the skill and `doc/AI_COMPOSE.md`; `ai undo` isn't available on the LPC1769 and in V4 Lite.
- Beyond build and boot, the virtual tests (Renode) cover the MIDI clock slave mode: Start/Stop/Continue, clock timing, song position, also in song mode; the effects chain, UI, SD card writing and everything specific to the LPC1769 and STM32F103 are still checked by hand.
- MIDIbox SEQ V4 Lite shares most of `core/`: test it as well when the core changes; a new source file also goes into the V4 Lite `Makefile` and the macOS Xcode project.

## Architecture overview

![Purpose](ai/purpose.svg)

![Architecture](ai/architecture.svg)

- **Hooks and tasks**: `core/app.c` connects the MIOS32 hooks to the `SEQ_*` modules; `mios32/tasks.c` creates the tasks and 5 mutexes.
- **Sequencer engine**: `core/seq_core.c` (ticks, steps, effects chain), data model in `seq_layer.c`, `seq_par.c`, `seq_trg.c`, `seq_cc.c`; songs and patterns in `seq_song.c`, `seq_pattern.c`.
- **Effects**: `seq_robotize.c`, `seq_humanize.c`, `seq_lfo.c`, `seq_groove.c`, `seq_scale.c`; echo and limit in `seq_core.c`.
- **MIDI and CV**: `seq_midi_in.c`, `seq_midi_router.c`, `seq_record.c`, `seq_live.c`, `seq_cv.c`; MIDI OUT queue and BPM in `modules/sequencer`.
- **User interface**: 53 files `core/seq_ui*.c`, 58 pages; buttons and LEDs mapped at runtime from `MBSEQ_HW.V4` (`hwcfg/`).
- **Storage**: `core/seq_file*.c` (sessions, banks, songs, mixer, grooves, config), `seq_midimp.c`, `seq_midexp.c`.
- **Remote control**: terminal in `seq_terminal.c` (incl. the `ai ...` commands for scripts and AI assistants, `doc/AI_COMPOSE.md`), `seq_blm.c`, remote UI in `seq_ui.c`, OSC in `modules/uip_task_standard`.
- **Emulation**: `macos/` (maintained), `ipad/` and `gnustep/` run the same core.

| Task | Priority | Job |
|---|---|---|
| `TASK_MIDI` | +4, 1 ms | sequencer engine, MIDI OUT, CV |
| `TASK_Period1mS` | +2 | pattern switch, fast LEDs, BLM scan |
| `TASK_Period1mS_LowPrio` | +2 | LCD/LED redraw, SD card, deferred save |
| uIP task | +3 | Ethernet, OSC |
| `TASK_Hooks`, `TASK_MIDI_Hooks` | MIOS32 | buttons and encoders; MIDI IN and SysEx |
