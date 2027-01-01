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
| uIP task | Ethernet, OSC (stack 2048 bytes) |

- Lock order of all tasks: SDCARD, MIDIOUT, UIP, MIDIIN, J16 (`src/tasks.h`). This differs
  from MIDIbox NG and SEQ V4, where MIDIOUT comes before SDCARD. Reason: the sequencer
  sends start/stop, note off and OSC events while it holds SDCARD, and the MIDI router
  (MIDIOUT) shouldn't wait for the SD card.
- The uIP task takes SDCARD and MIDIOUT before it handles a received packet
  (`UIP_TASK_MIDIOUT_BEFORE_UIP`, `UIP_TASK_MUTEX_RECEIVE_TAKE` in `mios32_config.h`),
  because a received event can be recorded (SDCARD) and forwarded (MIDIOUT).
- The terminal takes SDCARD and MIDIOUT for each command line.
- Every task takes MIDIOUT before it sends (since V3.022, test `virtual/midiout`): DIN, matrix and
  pots for all ports of an event, `SEQ_PlayOffEvents()`, SysEx dumps and acknowledges
  (`midio_sysex.c`, `MIOS32_MIDI_MUTEX_TAKE` for the ones of MIOS32). Release it before
  `MID_FILE_Receive()`, which takes SDCARD.
- Accepted limitation (maintainer, 2027-01-01): SysEx messages in a .MID file are sent byte by
  byte (`SEQ_PlayEvent()`), and events of other tasks can be sent in between. They can't be
  buffered: such a message can have any length, likely more than free RAM is available.
- `SEQ_SongPos()` takes SDCARD and MIDIOUT instead of a critical section, because it reads the
  .MID file and sends events. Never access the SD card in a critical section (checked by
  `virtual/boot` while `DEFAULT.MIO` is created; MBHP_CORE_STM32F4 didn't answer for 551 ms
  before, max. 24 ms now).
- J16 is taken by the drivers of the SD card and the ENC28J60 for a single transfer
  (`APP_MUTEX_J16_Take()` in `app.c`), not within an interrupt: on MBHP_CORE_STM32 and
  MBHP_CORE_LPC17 the USB mass storage driver accesses the SD card there. On MBHP_CORE_STM32
  with MBHP_ETH both chips can therefore still be accessed at the same time while the SD
  card is mounted via USB (MBHP_CORE_STM32F4 has no USB mass storage).
- All note off events at song start and stop take about 50 ms (MIDI OUT with 31250
  baud); SDCARD is held meanwhile, so received OSC messages wait, too.

- `TASK_MIDI_Hooks` and the uIP task have 2048 bytes stack since V3.022 (before: 1024).
  Don't reduce them:
  - uIP task: needs 1152 bytes if it answers a received OSC packet via OSC while the UDP
    monitor is enabled (`set udpmon 2`); it crashed with 1024 (test `virtual/osc`). The
    static estimate (984) is too low, it doesn't see calls via function pointers.
  - `TASK_MIDI_Hooks`: only 88 of 1024 bytes were free on MBHP_CORE_LPC17 (2027-01-01, OSC
    and USB MIDI load, `sdcard`, `help`), static estimate 1612 (SysEx patch store).
  - Lowest free stack in the emulation: uIP task 896, `TASK_MIDI_Hooks` 1096 bytes.
- `MIOS32_HEAP_SIZE` (16 KB) contains the stacks and the scheduled MIDI events: 1976 bytes
  were free in the emulation while OSC events were recorded. On MBHP_CORE_LPC17 the heap is
  in RAMAHB, where only 352 bytes are left.
- Static stack estimates above the configured size: `TASK_Period_1mS` 1448 of 1024 bytes (song
  change after recording), `TASK_Hooks` 1304 of 1024 (DIN event while recording). Measured in
  the emulation (test `virtual/recorder`, 2027-01-01): only 512 and 400 bytes, so the
  sizes are sufficient. Not covered: errors of the SD card while recording.

## Tests

See `ci/README.md`. Device test passed on MBHP_CORE_STM32F4
(2027-01-01), not run on MBHP_CORE_LPC17 yet. Review: `review/`.

## Terminal commands for remote control (`ai ...`, since V3.022)

`src/terminal_ai.c`: `ai button/enc/lcd/stack`, same replies and protocol as in MIDIbox NG
(`src/terminal_ai.c`) and MIDIbox SEQ V4 (take over improvements in all of them). Use them in
virtual and device tests. Test: `virtual/ai_remote`.

- Names: `din<n>` (from 0, `Pin#` of the DIN page in the menu; `DIN;2.D3` of the .MIO file is
  `din11`), `matrix<m>_<n>` (from 1); menu: `exit`, `soft1..4`, `shift`, encoder `menu`. They call
  the notify functions behind the input drivers: wiring, debouncing and the shift
  registers of a matrix aren't tested.
- `shift` shows its page and `exit` the recorder page only while it's pressed: use `press`,
  then `depress`. Recording: `ai button exit press`, `ai button soft1`, `ai button exit depress`.
- Executed like real ones: DIN and encoder in `TASK_Hooks` (`TERMINAL_AI_Tick()`), matrix in
  `TASK_Period_1mS` (`TERMINAL_AI_MatrixTick()`), menu in `TASK_Period_1mS_LP`
  (`TERMINAL_AI_MenuTick()`). The terminal waits max. 500 ms and releases MIDIOUT and
  SDCARD meanwhile, otherwise an event which is sent or recorded would block. Only in the
  MIOS terminal, not via telnet, and not before the SD card has been checked (`hw_enabled`).
- `done=0`: the function takes longer than 500 ms, but is still executed; the next command is
  rejected as busy until it's finished (wait, then repeat it). Seen at the start of a recording
  with 58 `REC*.MID` files on the card (`FILE_FileExists()` for each of them).
- Tested on MBHP_CORE_STM32F4 (2027-01-01): buttons, matrix, menu, recording; 360 requests in
  a row while a song was played, without timeout. Lowest free stack: `TASK_Hooks` 464,
  `TASK_Period_1mS` 456 of 1024 bytes.
- `ai lcd` takes the content from `scs_lcd.c` (`SCS_LCD_BufferGet()`), which also displays the
  main page.

## Scan matrices

`MIDIO_MATRIX_GetRow()` has to read all matrices in each scan, also while one of them is
debounced: reading clears the change flags of their DIN registers, otherwise the contacts
reach `MIDIO_DIN_NotifyToggle()` as normal buttons (bug until V3.021, test `virtual/matrix`).

## Debouncing

`DebounceCtr` (.MIO file, SysEx address 0x402) is passed to `MIOS32_SRIO_DebounceSet()` since
V3.022 (ignored before). It affects all DIN pins together: changes within this time after
another one are reported when it's over. The matrices use fixed 10 scans. Test:
`virtual/debounce`. Checked by the maintainer with real buttons on MBHP_CORE_STM32F4
(2027-01-01, values 0, 10, 20 and 200): works as expected.
