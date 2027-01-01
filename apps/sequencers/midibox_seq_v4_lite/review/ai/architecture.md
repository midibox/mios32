- **Shared core**: `../midibox_seq_v4/core` (hooks in `app.c`, sequencer engine, effects, MIDI, storage, terminal) and `../midibox_seq_v4/mios32/tasks.c`, built with `-DMBSEQV4L`.
- **User interface**: `core/seq_ui.c` (buttons, LEDs, controller mode), `core/seq_ui_pages.c` (17 pages selected by buttons, shown on the 16 GP LEDs), `core/seq_ui_util.c` (copy, paste, clear, undo).
- **Hardware configuration**: defaults in `core/seq_hwcfg.c`, read from `MBSEQ_HW.V4L` by `core/seq_file_hw.c`; examples in `hwcfg/standard_v4l` and `hwcfg/srio_v4l`.
- **Front panel**: BLM_CHEAPO matrix at J15 (`modules/blm_cheapo`) or the SRIO matrix (`../midibox_seq_v4/core/seq_blm8x8.c`); LED mapping in `seq_led.c`.
- **Tracks**: per sequence, tracks 1-3 hold notes (64 steps), track 4 pitch bend, tracks 5-8 CCs (256 steps); see `SEQ_TRG_Init()` and `CHANGELOG.md`.
- **Storage**: SD card via `../midibox_seq_v4/core/seq_file*.c` (sessions, 64 patterns per sequence); USB mass storage via `modules/msd`.
- **Remote control**: terminal (`seq_terminal.c`, `seq_terminal_ai.c`), BLM (`seq_blm.c`, `modules/blm_scalar_master`), OSC over Ethernet (`modules/uip_task_standard`).
- **Configuration**: `mios32/mios32_config.h` (no LCD, 4 USB MIDI ports, up to 23 SRs, task stacks, heap).

| Task | Priority | Job |
|---|---|---|
| `TASK_MIDI` | +4, 1 ms | sequencer engine, MIDI OUT |
| `TASK_Period1mS` | +2 | pattern switch, button matrices |
| `TASK_Period1mS_LowPrio` | +2 | LED update, SD card, deferred save |
| uIP task | +3 | Ethernet, OSC |
| `TASK_Hooks`, `TASK_MIDI_Hooks` | MIOS32 | buttons and encoder; MIDI IN and SysEx |
