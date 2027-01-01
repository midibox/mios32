---
applyTo: "apps/controllers/midio128_v3/**"
description: "MIDIO128 V3: tasks, lock order, tests and known findings"
---

# MIDIO128 V3 knowledge

Application-specific facts. General MIOS32 facts are in `mios32.instructions.md`.

## Tasks

| Task | Work |
|---|---|
| `TASK_Hooks` | DIN, encoders, AIN |
| `TASK_MIDI_Hooks` | MIDI IN, SysEx, terminal, file browser |
| `TASK_Period_1mS` | sequencer (MIDI file player/recorder), scheduled MIDI events, matrix, AINSER |
| `TASK_Period_1mS_LP` | menu (SCS), MIDI monitor |
| `TASK_Period_1mS_SD` | SD card check each second, mass storage |
| uIP task | Ethernet, OSC (stack 1024 bytes, 176 free on MBHP_CORE_LPC17 while SysEx is answered) |

- Lock order of all tasks: SDCARD, MIDIOUT, UIP, MIDIIN (`src/tasks.h`). This differs
  from MIDIbox NG and SEQ V4, where MIDIOUT comes before SDCARD. Reason: the sequencer
  sends start/stop, note off and OSC events while it holds SDCARD, and the MIDI router
  (MIDIOUT) shouldn't wait for the SD card.
- The uIP task takes SDCARD and MIDIOUT before it handles a received packet
  (`UIP_TASK_MIDIOUT_BEFORE_UIP`, `UIP_TASK_MUTEX_RECEIVE_TAKE` in `mios32_config.h`),
  because a received event can be recorded (SDCARD) and forwarded (MIDIOUT).
- The terminal takes SDCARD and MIDIOUT for each command line.
- All note off events at song start and stop take about 50 ms (MIDI OUT with 31250
  baud); SDCARD is held meanwhile, so received OSC messages wait, too.

- Stack overflow (open): with UDP monitor level 2 (`set udpmon 2`) the uIP task crashes
  if it answers a received OSC packet via OSC (emulation, also before V3.022).
  Forwarding between MIDI and OSC works with the monitor.
- Lowest free stack measured on MBHP_CORE_LPC17 (2027-01-01, OSC and USB MIDI load,
  `sdcard`, `help`): `TASK_MIDI_Hooks` 88 of 1024 bytes, uIP task 176 of 1024.
- Static stack estimates above the configured size (open, no crash seen on hardware):
  `TASK_MIDI_Hooks` 1612 of 1024 bytes (SysEx patch store), `TASK_Period_1mS` 1416 of 1024
  (song change after recording), `TASK_Hooks` 1272 of 1024 (DIN event while recording).
  Larger stacks need RAM: ask the maintainer. MBHP_CORE_STM32F4 has 82 KB free,
  MBHP_CORE_LPC17 8 KB.

## Tests

See `ci/README.md`. No device test and no review yet.
