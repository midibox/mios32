- **Hooks and tasks**: `src/app.cpp` connects the MIOS32 hooks to the modules and runs the timer interrupt of the sound engine; `src/tasks.c` creates four tasks and the mutexes, and runs the USB mass storage mode.
- **Sound engine** (`src/components/`, C++): `MbCvEnvironment` holds eight `MbCv` channels, clock, scopes and the patch; a channel consists of `MbCvMidiVoice`, `MbCvVoice`, `MbCvArp`, `MbCvSeqBassline`, `MbCvLfo`, `MbCvEnv`, `MbCvEnvMulti` and a modulation matrix (`MbCvMod`).
- **Parameters**: everything is accessed by NRPN numbers (`setNRPN()`, `getNRPN()` of `MbCvEnvironment`): patches, encoders, menu, MIDI, OSC and the Lemur template in `lemur/`.
- **Outputs**: `mbcv_map.cpp` maps the channels to the AOUT module (`modules/aout`) and the gates and clocks to shift registers.
- **Control surface**: `mbcv_button.cpp` (buttons, matrix, keyboard), `mbcv_lre.cpp` (32 encoders with LED rings, 8 banks), `mbcv_rgb.cpp` (WS2812 LEDs), menu in `scs_config.cpp` (`modules/scs`).
- **Files**: `mbcv_file_b.cpp` (four patch banks), `mbcv_file_p.cpp` (global configuration), `mbcv_file_hw.cpp` (pins, `MBCV_HW.CV2`); examples in `hwcfg/`.
- **Remote access**: MIOS terminal in `terminal.cpp`, commands `ai ...` for tests in `terminal_ai.cpp`, SysEx in `mbcv_sysex.cpp`, Ethernet and OSC with `modules/uip_task_standard`.

| Task | Priority | Job |
|---|---|---|
| timer interrupt | above all tasks | sound engine, CV, gate and clock outputs |
| `TASK_Hooks` | MIOS32 | buttons, matrix, encoders |
| `TASK_MIDI_Hooks` | MIOS32 | MIDI IN, NRPN, SysEx, terminal, file browser |
| `TASK_Period_1mS` | +3 | synchronized patch changes |
| `TASK_Period_1mS_LP` | +2 | menu, display, LED rings, MIDI monitor |
| `TASK_Period_1mS_SD` | +2 | SD card check, missing files, USB mass storage |
| `TASK_Period_1mS_LP2` | +1 | scopes |
| uIP task | +3 | Ethernet, OSC |
