# MIDIbox SEQ V4 Lite - Review

A compact MIDI step sequencer of the MIDIbox platform without LCD: 2 sequences of 8 tracks, played and recorded with 16 GP buttons and LEDs, built from the MIDIbox SEQ V4 core for the LPC1769, STM32F103 and STM32F407 core modules.

Measured 2026-12-19, commit `6771ce24` + uncommitted changes (`make gen_review`) · ⚠️ AI part 2026-12-19, commit `86ffad43`: **4 newer commit(s), may be outdated** (`make gen_review_all`)

## Checklist

| Result | Test | Checks | Note |
|---|---|---|---|
| ✅ passed | `compile/memcheck` | builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate | 9s |
| ✅ passed | `compile/static_check` | each compiler warning of the make output against the baseline; new warnings fail | 7s, 3 of 3 checks ok |
| ✅ passed | `virtual/boot` | virtual prototype (Renode): boot, button/LED matrix, steps set with GP buttons, PLAY, MIDI clock and notes | 14s, 10 of 10 checks ok |
| ⬜ not available | `device/boot` | physical device: boot, minimum free heap | not written yet (MIOS32-TODO-3) |

4 expected · 3 passed · 0 failed · 1 not run · cores: STM32F407, LPC1769, STM32F103

<details><summary>Output of <code>compile/memcheck</code>: passed</summary>

```text
Building midibox_seq_v4_lite      for MBHP_CORE_STM32F4  ... ok
Building midibox_seq_v4_lite      for MBHP_CORE_LPC17    ... ok
Building midibox_seq_v4_lite      for MBHP_CORE_STM32    ... ok

Toolchain: arm-none-eabi-gcc (Arm GNU Toolchain 12.3.Rel1 (Build arm-12.35)) 12.3.1 20230626

Application              Core                    Flash used     free        RAM used     free     RAM2 used  dFlash    dRAM  warnings
--------------------------------------------------------------------------------------------------------------------------------------
midibox_seq_v4_lite      MBHP_CORE_STM32F4   312.2K/1024.0K   711.8K    59.6K/128.0K    68.4K    0.0K/64.0K       0       0     57/57
midibox_seq_v4_lite      MBHP_CORE_LPC17      245.7K/512.0K   266.3K     28.9K/32.0K     3.1K   30.5K/32.0K       0       0     16/16
midibox_seq_v4_lite      MBHP_CORE_STM32      251.7K/512.0K   260.3K     55.2K/64.0K     8.8K             -       0       0     15/15

(warnings: compiler warnings now/baseline, '!' = more than in the baseline)

Task stacks (static worst-case estimate of avstack.pl, +64 bytes for the context switch):
Application              Core               Task                       est.   size   use  worst-case path
midibox_seq_v4_lite      MBHP_CORE_STM32F4  TASK_Hooks                 1624   1000  162%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>SEQ_UI_Button_GP>...  <-- WARNING
midibox_seq_v4_lite      MBHP_CORE_STM32F4  TASK_MIDI_Hooks            2080   1200  173%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>BLM_SCALAR_MASTER_MIDI_Receive>...  <-- WARNING
midibox_seq_v4_lite      MBHP_CORE_STM32F4  UIP_TASK_Handler           1116    512  217%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...  <-- WARNING
midibox_seq_v4_lite      MBHP_CORE_STM32F4  TASK_MIDI                  1828   1400  130%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_SONG_Reset>SEQ_SONG_FetchPos>...  <-- WARNING
midibox_seq_v4_lite      MBHP_CORE_STM32F4  TASK_Period1mS             1760   1400  125%  SEQ_TASK_Period1mS>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>SEQ_MIXER_Send>...  <-- WARNING
midibox_seq_v4_lite      MBHP_CORE_STM32F4  TASK_Period1mS_LowPrio     1968   1400  140%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_FILE_LoadAllFiles>SEQ_FILE_HW_Load>...  <-- WARNING
midibox_seq_v4_lite      MBHP_CORE_LPC17    TASK_Hooks                 1624   1000  162%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>SEQ_UI_Button_GP>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_LPC17    TASK_MIDI_Hooks            2080   1200  173%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>BLM_SCALAR_MASTER_MIDI_Receive>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_LPC17    UIP_TASK_Handler           1100    512  214%  UIP_TASK_DHCP_EnableSet>dhcpc_init>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_LPC17    TASK_MIDI                  1828   1400  130%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_SONG_Reset>SEQ_SONG_FetchPos>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_LPC17    TASK_Period1mS             1760   1400  125%  SEQ_TASK_Period1mS>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>SEQ_MIXER_Send>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_LPC17    TASK_Period1mS_LowPrio     1968   1400  140%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_FILE_LoadAllFiles>SEQ_FILE_HW_Load>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    TASK_Hooks                 1624   1000  162%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>SEQ_UI_Button_GP>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    TASK_MIDI_Hooks            2080   1200  173%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>BLM_SCALAR_MASTER_MIDI_Receive>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    UIP_TASK_Handler           1116    512  217%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    TASK_MIDI                  1828   1400  130%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_SONG_Reset>SEQ_SONG_FetchPos>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    TASK_Period1mS             1760   1400  125%  SEQ_TASK_Period1mS>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>SEQ_MIXER_Send>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    TASK_Period1mS_LowPrio     1968   1400  140%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_FILE_LoadAllFiles>SEQ_FILE_HW_Load>...  (accepted worst case)

OK: no flash/RAM growth and no new compiler warnings compared to the baseline (missing baselines are reported as 'new')
```

</details>

<details><summary>Output of <code>compile/static_check</code>: passed</summary>

```text
Building midibox_seq_v4_lite      for MBHP_CORE_STM32F4  ... ok (32 warnings)
Building midibox_seq_v4_lite      for MBHP_CORE_LPC17    ... ok (11 warnings)
Building midibox_seq_v4_lite      for MBHP_CORE_STM32    ... ok (10 warnings)

Warnings in the make output, compared with ci/static_check_baseline.txt:
  ok      MBHP_CORE_STM32F4: no new warnings (32, 4 of them in apps/sequencers/midibox_seq_v4_lite)
  ok      MBHP_CORE_LPC17: no new warnings (11, 1 of them in apps/sequencers/midibox_seq_v4_lite)
  ok      MBHP_CORE_STM32: no new warnings (10, 1 of them in apps/sequencers/midibox_seq_v4_lite)

OK: no new compiler warnings
```

</details>

<details><summary>Output of <code>virtual/boot</code>: passed</summary>

```text
  ok      SRIO: 16 SRs scanned (got: 16)
  ok      SRIO: 1000 scans in 1 s (one per ms, expected 990..1010)
LED rows after 4 s:            0x11 0x00 0x00 0x01 0x0A 0x00 0x00 0x06
LED rows after GP1/5/9/13:     0x11 0x00 0x11 0x01 0x0A 0x00 0x88 0x06
LED rows after PLAY:           0x10 0x01 0x11 0x01 0x0D 0x00 0x88 0x06
  ok      GP LEDs off after 4 s (rows 2/6: 0x00 0x00)
  ok      GP1, GP5, GP9, GP13 set 4 steps: their LEDs are on (rows 2/6: 0x11 0x88, expected 0x11 0x88)
  ok      PLAY LED off before PLAY
  ok      PLAY LED on after PLAY
  ok      PLAY: MIDI Start (FA) is the first byte at MIDI OUT1 (got: fa)
  ok      PLAY: 101 MIDI clocks in 1.8 s (140 BPM, expected 100..103)
Note On events (step:note:velocity): step1:3c:100 step5:3c:100 step9:3c:100 step13:3c:100 step17:3c:100
  ok      16 steps played (last step: 17)
  ok      4 notes in 16 steps: C-3 (3c), velocity 100 on steps 1, 5, 9, 13 (got: step1:3c:100 step5:3c:100 step9:3c:100 step13:3c:100)
```

</details>

## Findings

- ⬜ 1 of 4 tests didn't run: `device/boot`.
- ⚠️ Memory nearly full (≥ 90 %): LPC1769: RAM 90 % (3.1 KB free), RAMAHB 95 % (1.5 KB free).
- ⚠️ Stack estimate above the configured size (static worst case): STM32F407 6 of 6 tasks (up to 218 %); LPC1769 6 of 6 tasks (up to 215 %); STM32F103 6 of 6 tasks (up to 218 %). Details: `data/stack_<core>.txt`.
- ℹ️ Compiler warnings: STM32F407 57, LPC1769 16, STM32F103 15.

![Memory consumption](memory.svg)

From the code review (AI, commit `86ffad43`):

- Almost all code is shared with MIDIbox SEQ V4 (`../midibox_seq_v4/core`, built with `MBSEQV4L`): a change there affects both applications, so run `make test` in both folders.
- The LPC1769 is the memory limit (both RAM banks nearly full); the STM32F407 has plenty of headroom and its 64 KB CCM RAM is unused.
- On the STM32F407 the task stacks keep the small STM32F103 sizes, and the estimates exceed them (SEQ-TODO-2); the root cause, SD card access from UI callbacks, is SEQ-TODO-3.
- Two front panels are supported, the BLM_CHEAPO matrix at J15 and the SRIO matrix (`seq_blm8x8.c`); until `MBSEQ_HW.V4L` is read, `app.c` and `seq_led.c` mirror the pins of SR5..8, so check both cases when changing a pin mapping.
- The virtual test covers the SRIO front panel without `MBSEQ_HW.V4L` on the STM32F407 only: the J15 panel, USB MIDI, the other cores, recording and SD sessions are checked by hand.
- The default pattern is empty (tracks in Combined mode without gates); the "all gates enabled" line for track 1 in `SEQ_TRG_Init()` (`seq_trg.c`) is unreachable.

## Architecture overview

![Purpose](ai/purpose.svg)

![Architecture](ai/architecture.svg)

- **Shared core**: `../midibox_seq_v4/core` (hooks in `app.c`, sequencer engine, effects, MIDI, storage, terminal) and `../midibox_seq_v4/mios32/tasks.c`, built with `-DMBSEQV4L`.
- **User interface**: `core/seq_ui.c` (buttons, LEDs, controller mode), `core/seq_ui_pages.c` (17 pages selected by buttons, shown on the 16 GP LEDs), `core/seq_ui_util.c` (copy, paste, clear, undo).
- **Hardware configuration**: defaults in `core/seq_hwcfg.c`, read from `MBSEQ_HW.V4L` by `core/seq_file_hw.c`; examples in `hwcfg/standard_v4l` and `hwcfg/srio_v4l`.
- **Front panel**: BLM_CHEAPO matrix at J15 (`modules/blm_cheapo`) or the SRIO matrix (`../midibox_seq_v4/core/seq_blm8x8.c`); LED mapping in `seq_led.c`.
- **Tracks**: per sequence, tracks 1-3 hold notes (64 steps), track 4 pitch bend, tracks 5-8 CCs (256 steps); see `SEQ_TRG_Init()` and `CHANGELOG.md`.
- **Storage**: SD card via `../midibox_seq_v4/core/seq_file*.c` (sessions, 64 patterns per sequence); USB mass storage via `modules/msd`.
- **Remote control**: terminal (`seq_terminal.c`), BLM (`seq_blm.c`, `modules/blm_scalar_master`), OSC over Ethernet (`modules/uip_task_standard`).
- **Configuration**: `mios32/mios32_config.h` (no LCD, 4 USB MIDI ports, up to 23 SRs, task stacks, heap).

| Task | Priority | Job |
|---|---|---|
| `TASK_MIDI` | +4, 1 ms | sequencer engine, MIDI OUT |
| `TASK_Period1mS` | +2 | pattern switch, button matrices |
| `TASK_Period1mS_LowPrio` | +2 | LED update, SD card, deferred save |
| uIP task | +3 | Ethernet, OSC |
| `TASK_Hooks`, `TASK_MIDI_Hooks` | MIOS32 | buttons and encoder; MIDI IN and SysEx |
