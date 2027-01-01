- **Hooks and tasks**: `core/app.c` connects the MIOS32 hooks to the `SEQ_*` modules; `mios32/tasks.c` creates the tasks and 5 mutexes.
- **Sequencer engine**: `core/seq_core.c` (ticks, steps, effects chain), data model in `seq_layer.c`, `seq_par.c`, `seq_trg.c`, `seq_cc.c`; songs and patterns in `seq_song.c`, `seq_pattern.c`.
- **Effects**: `seq_robotize.c`, `seq_humanize.c`, `seq_lfo.c`, `seq_groove.c`, `seq_scale.c`; echo and limit in `seq_core.c`.
- **MIDI and CV**: `seq_midi_in.c`, `seq_midi_router.c`, `seq_record.c`, `seq_live.c`, `seq_cv.c`; MIDI OUT queue and BPM in `modules/sequencer`.
- **User interface**: 53 files `core/seq_ui*.c`, 58 pages; buttons and LEDs mapped at runtime from `MBSEQ_HW.V4` (`hwcfg/`).
- **Storage**: `core/seq_file*.c` (sessions, banks, songs, mixer, grooves, config), `seq_midimp.c`, `seq_midexp.c`.
- **Remote control**: terminal in `seq_terminal.c`, its `ai ...` commands for scripts, tests and AI assistants in `seq_terminal_ai.c` (`doc/AI_COMPOSE.md`), `seq_blm.c`, remote UI in `seq_ui.c`, OSC in `modules/uip_task_standard`.
- **Emulation**: `macos/` (maintained), `ipad/` and `gnustep/` run the same core.

| Task | Priority | Job |
|---|---|---|
| `TASK_MIDI` | +4, 1 ms | sequencer engine, MIDI OUT, CV |
| `TASK_Period1mS` | +2 | pattern switch, fast LEDs, BLM scan |
| `TASK_Period1mS_LowPrio` | +2 | LCD/LED redraw, SD card, deferred save |
| uIP task | +3 | Ethernet, OSC |
| `TASK_Hooks`, `TASK_MIDI_Hooks` | MIOS32 | buttons and encoders; MIDI IN and SysEx |
