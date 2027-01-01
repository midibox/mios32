- **Hooks and background loop**: `src/app.c` connects the MIOS32 hooks to the `MBNG_*` modules, creates 5 mutexes and does most of the slow work in `APP_Background()`.
- **Event engine**: `src/mbng_event.c` holds all control elements as items in the event pool and handles sending, receiving, forwarding, banks, conditions, maps and meta functions.
- **Inputs**: `mbng_din.c`, `mbng_enc.c`, `mbng_ain.c`, `mbng_ainser.c`, `mbng_matrix.c` (button matrices), `mbng_kb.c`, `mbng_mf.c` (motorfaders).
- **Outputs**: `mbng_dout.c`, `mbng_matrix.c` (LED matrices), `mbng_rgbled.c`, `mbng_cv.c`, `mbng_lcd.c`, `mbng_dio.c`.
- **Hardware configuration**: `mbng_patch.c`, set by the configuration file.
- **SD card files**: `mbng_file_c.c` (`.NGC` configuration), `mbng_file_l.c` (`.NGL` labels), `mbng_file_r.c` (`.NGR` run script), `mbng_file_s.c` (`.NGS` snapshots), `mbng_file_k.c` (`.NGK` keyboard calibration).
- **User access**: MIOS terminal in `terminal.c`, remote control for tests in `terminal_ai.c` (`ai button`, `ai enc`, `ai lcd`, `ai stack`), menu at the J10 buttons in `scs_config.c` (`modules/scs`).
- **MIOS32 modules**: MIDI router and monitor, OSC server and client (`modules/uip_task_standard`), `sequencer` (MIDI clock), `keyboard`, `ainser`, `aout`, `max72xx`, `ws2812`, `fatfs`.

| Task | Priority | Job |
|---|---|---|
| idle task, `APP_Background()` | 0 | menu, LCD, scripts, RGB LEDs, event tick, SD card check and file loading |
| `TASK_Hooks` | +3 | buttons, encoders, analog inputs, CV, keyboards |
| `TASK_MIDI_Hooks` | +3 | MIDI IN, SysEx, terminal, MIDI clock |
| uIP task | +3 | Ethernet, OSC |
