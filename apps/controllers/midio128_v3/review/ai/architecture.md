- **Hooks and tasks**: `src/app.c` connects the MIOS32 hooks to the modules, creates three tasks and four mutexes (`src/tasks.h`), checks the SD card and runs the USB mass storage mode.
- **Patch**: `midio_patch.c` holds the configuration of all pins, matrices, ports and flags; `midio_file.c` and `midio_file_p.c` read and write it as `.MIO` file (text, CSV).
- **Inputs**: `midio_din.c` (buttons: normal, on only, toggle), `midio_matrix.c` (up to 16 matrices of 8x8 contacts), `midio_ain.c` (pots at the core module and at AINSER64 modules).
- **Outputs**: `midio_dout.c` switches the output pins with received MIDI events, and optionally with the input pins.
- **MIDI files**: `seq.c` (player, tempo, song selection) and `mid_file.c` (access to the `.MID` files, recorder) on top of `modules/midifile` and `modules/sequencer`.
- **User access**: menu with LCD, 6 buttons and encoder in `scs_config.c` (`modules/scs`), MIOS terminal in `terminal.c`, remote control for tests (commands `ai ...`) in `terminal_ai.c`, patch dumps via SysEx in `midio_sysex.c` (`doc/midio128_sysex_implementation.txt`).
- **MIOS32 modules**: `midi_router` (16 nodes), `midimon` (MIDI monitor), `uip_task_standard` (Ethernet, OSC), `ainser`, `fatfs`, `file`, `msd` (USB mass storage), `app_lcd`.

| Task | Priority | Job |
|---|---|---|
| `TASK_Hooks` | MIOS32 | buttons, menu encoder, pots at the core module |
| `TASK_MIDI_Hooks` | MIOS32 | MIDI IN, SysEx, terminal, file browser |
| `TASK_Period_1mS` | +3 | MIDI file player and recorder, scheduled MIDI events, matrices, AINSER64 |
| `TASK_Period_1mS_LP` | +2 | menu, MIDI monitor |
| `TASK_Period_1mS_SD` | +2 | SD card check and patch loading, USB mass storage |
| uIP task | +3 | Ethernet, OSC |
