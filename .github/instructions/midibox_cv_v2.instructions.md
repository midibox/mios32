---
applyTo: "apps/processing/midibox_cv_v2/**"
description: "MIDIbox CV V2: tasks, sound engine, lock order, tests and known limits"
---

# MIDIbox CV V2 knowledge

Application-specific facts. General MIOS32 facts are in `mios32.instructions.md`.
Most files in `src/` and the `Makefile` use CRLF line endings, `src/components/` uses LF.

## Structure

- `src/components/`: sound engine in C++ (`MbCvEnvironment` with 8 `MbCv` channels, clock, scopes, patch).
  All parameters are accessed by NRPN numbers: `<channel> << 10 | parameter`, `0x3c00..` are global
  (dump, load, store, tempo).
- `src/mbcv_*.cpp`: patches, control surface, SD card files. `src/scs_config.cpp`: menu.
- Files on the SD card: `MBCV_HW.CV2` (pins, read once after the start), `DEFAULT.CV2` (global configuration),
  `MBCV_B1.V2`..`MBCV_B4.V2` (patch banks A..D, 128 patches and about 2 MB each).

## Tasks

| Task | Work |
|---|---|
| timer interrupt | sound engine (`CV_TIMER_SE_Update()`), update rate factor 1..: `factor * 500` Hz, default 5 (2500 Hz) |
| `TASK_Hooks` | DIN, button matrix, encoders |
| `TASK_MIDI_Hooks` | MIDI IN, NRPN, SysEx, terminal, file browser |
| `TASK_Period_1mS` | synchronized patch changes |
| `TASK_Period_1mS_LP` | menu (SCS) and display, LED rings, MIDI monitor |
| `TASK_Period_1mS_LP2` | scopes |
| `TASK_Period_1mS_SD` | SD card check, creates missing files, loads `MBCV_HW.CV2`, `DEFAULT.CV2` and patch A001, mass storage |
| uIP task | Ethernet, OSC |

- Lock order of all tasks: LCD, SDCARD, MIDIOUT, UIP, MIDIIN, J16 (`src/tasks.h`). The menu loads patches while it
  holds LCD. This differs from MIDIbox NG and SEQ V4, where MIDIOUT comes before SDCARD.
- Every task takes MIDIOUT before it sends. `midiSendNRPN()` takes it for all CC events of a NRPN. `DEBUG_MSG` is
  `APP_SendDebugMessage()`, which takes it, too.
- The uIP task takes SDCARD and MIDIOUT before it handles a received packet: a NRPN via OSC can load a patch.
- The terminal takes SDCARD and MIDIOUT for each command line.
- Never access the SD card in a critical section: until V2.000 all 512 default patches (8 MB) were written in
  a single one, and no task was executed meanwhile (the sound engine continued: its interrupt has a
  higher priority). Now SDCARD is released after each patch (checked by
  `virtual/boot`).
- Functions which are also used by the sound engine (e.g. note on/off) have to be called with interrupts disabled.
- Values which depend on the update rate have to be calculated again in `updateSpeedFactorSet()` (until V2.000 the
  internal tempo was calculated for factor 2 and used with 5: 300 instead of 120 BPM).

- `MIOS32_HEAP_SIZE` (13 KB) contains the 7 task stacks (1500 bytes each) and the mutexes: only 24 bytes are free
  (`ai stack`). Nothing is allocated after the start. Another task, mutex or a larger stack needs a larger heap (ask the
  maintainer first), otherwise it isn't created.
- Highest stack use in the emulation (2027-01-01): `TASK_MIDI_Hooks` 940, `TASK_Period_1mS_SD` 772, the others below 650 of
  1500 bytes. The static estimate is higher (`TASK_Period_1mS_LP` 1572, `TASK_MIDI_Hooks` 1492): it adds up the worst case
  of each function, e.g. an error message while a patch is loaded with the menu encoder.

## Known limits

- Buttons without assignment in `MBCV_HW.CV2` have the value of the matrix pins from M16.D0 on: SR M16 of the
  button matrix can't be used if functions aren't assigned.
- The SysEx patch dump isn't implemented, an empty dump is sent. Use the NRPN dump (0x3c00).
- `msd` (USB mass storage) has no effect on MBHP_CORE_STM32F4, there is no driver for this core.
- If the power is switched off while a bank file is created for the first time, the file stays incomplete: delete it, then
  it's created again.
- A patch which is edited while the bank files are created is used as content of the remaining new patches.

## Tests

See `ci/README.md`. The virtual tests need `RENODE_MIPS` 40 or 80 (`ci/bin/cv_lib.sh`): with the 20 MIPS of the
other applications the sound engine has too little time, and "CV OVERLOAD" is displayed. TIM4 (WS2812 LEDs) has to be stopped
in the emulation, otherwise it's very slow. Don't use hooks for each character of the LCD: the menu redraws the main page
each mS; read `lcd_buffer` instead (`lcd`, `lcd_text`).

LRE8x2 (encoders and LED rings) checked by the maintainer on MBHP_CORE_STM32F4 (2027-01-01) with `hwcfg/standard/MBCV_HW.CV2`, which
fits the test setup (DIO_MATRIX first, then the LRE8x2). The buttons at the DIO_MATRIX module are connected to single DIN pins, no
matrix is scanned: its DIN and DOUT pins are independent of each other. Buttons, encoders, LED rings and menu checked by the
maintainer. Encoders without LED rings: `LRE*_LEDRING_*_DOUT_SR*` are 0 in the
`MBCV_HW.CV2` of the card.

Device tests passed on MBHP_CORE_STM32F4 (2027-01-01, V2.001): 146 `ai` commands in a row without timeout, highest stack
use `TASK_MIDI_Hooks` 932, `TASK_Period_1mS_SD` 804 of 1500 bytes. Not tested on hardware: creation of missing files (they existed on
the card), CV and clock outputs, Ethernet/OSC, MBHP_CORE_LPC17. Review: `review/`.

## Terminal commands for remote control (`ai ...`, since V2.001)

`src/terminal_ai.cpp`: `ai button/enc/lcd/stack`, same replies and protocol as in MIDIbox SEQ V4, MIDIbox NG and MIDIO128 V3
(take over improvements in all of them). Test: `virtual/ai_remote`.

- Names: functions of `MBCV_HW.CV2`, also if no pin is assigned: `cv1..8`, `encbank1..8`, `cvencbank1..8`, `lfo1..2`,
  `env1..2`, `scope1..4`, `key1..17`; menu: `exit`, `soft1..4`, `shift`, encoder `menu`; `din<n>` and `matrix<n>` (pins from 0);
  encoders `lre1..32`.
- Menu buttons are executed in `TASK_Period_1mS_LP`, the others in `TASK_Hooks`. The terminal waits max. 500 ms and releases
  MIDIOUT and SDCARD meanwhile.
- Not available via telnet, and not before `MBCV_HW.CV2` has been read.
