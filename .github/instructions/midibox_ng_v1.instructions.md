---
applyTo: "apps/controllers/midibox_ng_v1/**"
description: "MIDIbox NG: structure, tasks, SD card files, memory status, tests and known findings"
---

# MIDIbox NG knowledge

Application-specific facts. General MIOS32 facts are in `mios32.instructions.md`.
MIDIbox FM V2.1 (`apps/synthesizers/midibox_fm_v2_1`) uses a copy of these
sources, but isn't changed (decision of the maintainer, 2026-12-29): don't port
fixes to it, and don't mention it in the TODO list of MIDIbox NG.

## Structure (`src/`)

- A MIDI controller that the user configures with text files, no compilation.
  Everything is an *event item* (`EVENT_BUTTON`, `EVENT_LED`, `EVENT_ENC`,
  ...) in the event pool of `mbng_event.c`: variable-length entries, 64 KB on
  the STM32F4, 24 KB on the other cores. Items are addressed by `id`, the
  hardware by `hw_id`.
- Event flow: hardware driver (`mbng_din.c`, `mbng_enc.c`, `mbng_ain.c`,
  `mbng_ainser.c`, `mbng_matrix.c`, `mbng_kb.c`, `mbng_mf.c`) →
  `MBNG_EVENT_NotifySendValue()` → MIDI ports, forwarding (`fwd_id`), radio
  groups, meta functions. Received MIDI → `MBNG_EVENT_MIDI_NotifyPackage()` →
  the outputs (`mbng_dout.c`, `mbng_rgbled.c`, `mbng_cv.c`, `mbng_lcd.c`, ...).
- The hardware configuration is in `mbng_patch.c`; `mbng_seq.c` is only the
  MIDI clock/BPM part. The menu at the J10 buttons is `scs_config.c`
  (`modules/scs`).
- Files in the root directory of the SD card, one set per patch: `.NGC`
  (configuration, `mbng_file_c.c`), `.NGL` (labels, `mbng_file_l.c`, compiled
  into `.BIN`), `.NGR` (run script, `mbng_file_r.c`), `.NGS` (128 snapshots,
  `mbng_file_s.c`), `.NGK` (keyboard calibration, `mbng_file_k.c`).
  `DEFAULT.*` is loaded at the start and created if it doesn't exist.

## Tasks

No tasks of its own, but five recursive mutexes (`tasks.h`):

| Task | Work |
|---|---|
| idle task: `APP_Background()` | endless loop, 1 ms by timestamp: SCS menu, LCD, scripts, RGB LEDs, `MBNG_EVENT_Tick()`; every second the SD card check, loading and creating files |
| `TASK_Hooks` | buttons, encoders, AIN; `APP_Tick()`: matrices, CV, MAX72xx, AINSER, keyboards |
| `TASK_MIDI_Hooks` | MIDI IN, SysEx, terminal, MIDI clock |
| uIP task | Ethernet, OSC |

- Lock order of all tasks: `MUTEX_MIDIOUT`, `MUTEX_LCD`, `MUTEX_SDCARD`. `MUTEX_UIP`
  comes after MIDIOUT, too: the uIP task takes MIDIOUT first
  (`UIP_TASK_MIDIOUT_BEFORE_UIP`, NG-TODO-10).
  Reason: scripts and the terminal print with MIDIOUT taken, and labels are
  read from the SD card with LCD taken. Everything that can send MIDI events
  or start scripts while it reads files (`MBNG_FILE_LoadAllFiles()`,
  `MBNG_FILE_CreateDefaultFiles()`, `MBNG_FILE_C_Read()`, `_S_Read()`,
  `_R_Read()`) is called with all three. Never call something that sends MIDI
  with only LCD or SDCARD taken. Tests: `virtual/locks`, `virtual/locks_lcd`,
  `virtual/locks_snapshot`, `virtual/notes`.
- Never access the SD card in a critical section (checked by `virtual/boot` while the default
  files are created): MIDI data gets lost, and the J16 mutex can't be taken there. MIDIOUT is
  held meanwhile, so received MIDI events and SysEx commands wait 1.0 to 2.8 s, depending on
  the SD card (measured on MBHP_CORE_STM32F4, with and without the critical section).
- `SCS_Tick()` runs without mutex: menu functions (`scs_config.c`) take what
  they need; `modules/scs/scs_lcd.c` takes LCD through
  `APP_MUTEX_SCS_LCD_Take()`.
  It only prints changed characters: whoever clears the LCD has to use
  `MBNG_LCD_Clear()`, which also requests a complete menu output (test:
  `virtual/menu_redraw`).
- MIDI OUT waits while files are loaded: 125 ms (72 elements) to 185 ms
  (`cfg/default/default.ngc`) in the emulation, plus about 0.5 ms per SD
  sector on hardware (91 sectors for `default.ngc`).
- The SRIO chain is scanned permanently: `APP_SRIO_ServiceFinish()` starts the
  next scan from the DMA interrupt (`MIOS32_DONT_SERVICE_SRIO_SCAN`).
- On the STM32F4 the `.NGR` script is kept as tokens in RAM
  (`NGR_TOKENIZED`), and `MBNG_FILE_R_ReadRequest()` executes it directly in
  the task of the event, e.g. `TASK_Hooks` for a button. Sections requested by the
  running script wait in a queue (`MBNG_FILE_R_ExecSections()`), and `LOAD` is
  done by `MBNG_FILE_R_CheckRequest()` in the background task. On the other cores
  the script is read from the SD card in `APP_Background()`.

## Terminal commands for remote control (`ai ...`, since V1.038)

`src/terminal_ai.c`: `ai button/enc/lcd/stack`, same names, replies and protocol as in
MIDIbox SEQ V4 (`core/seq_terminal_ai.c`; take over improvements in both). Use them in
virtual and device tests. Test: `virtual/ai_remote`.

- Names: `button<n>` (`hw_id` of `EVENT_BUTTON`), `matrix<m>_<pin>`, `enc<n>`; menu: `exit` (also
  opens it), `soft<n>`, `shift`, encoder `menu`. They call the notify functions behind
  the input drivers, so wiring, `ENC` and `DIN_MATRIX` definitions aren't tested.
- Executed like real ones: in `TASK_Hooks` (`TERMINAL_AI_Tick()`), menu buttons in the idle
  task (`TERMINAL_AI_BackgroundTick()`). The terminal waits max. 500 ms and releases
  MIDIOUT meanwhile, otherwise a button which sends MIDI would block. Only in the MIOS
  terminal, not via telnet, and not before the SD card has been checked (`hw_enabled`).
- `ai lcd`: the main page is written directly to the display, so `mbng_lcd.c` keeps a copy
  (`lcd_copy`, filled by `MBNG_LCD_PrintChar()`): 320 characters on the STM32F4, 80 on the
  LPC17 (AHB RAM) and STM32F103. The menu is taken from `scs_lcd.c` (`SCS_LCD_BufferGet()`).
  Characters printed with `MIOS32_LCD_*` directly aren't in the copy. GLCDs are handled as
  6x8 characters.
- Tested on MBHP_CORE_LPC17 (2027-01-01): buttons, menu, `ai lcd`, 400 requests in a row
  without timeout; `TASK_Hooks` used 688 of 2048 bytes. Encoders with an event only in the
  emulation.
- Hints for tests: the ids are listed by `show pool`; a label with `lcd_pos` outside of the
  connected display isn't visible in `ai lcd`. The terminal command `ngc <line>` removes all
  other events and doesn't update the lookup table of the `hw_id`s: use a `.NGC` file
  instead. `tools/mios32_terminal --verbose` shows only SysEx, no notes or CCs.

## Memory

Exact values: `ci/memusage_baseline.txt`; check with `make test`.

- LPC1769: practically no RAM left (main and AHB). Any new static buffer must
  be paid for elsewhere.
- STM32F103: less than 2 KB of RAM left.
- STM32F407: about 16 KB of RAM left, of the 64 KB CCM RAM only the FreeRTOS
  heap (12 KB) is used: first choice for new buffers (no DMA access).

## Tests

`ci/README.md`. In the virtual tests stop TIM4 after the start (`sysbus
WriteDoubleWord 0x40000800 0`): it clocks the WS2812 LEDs with 800 kHz and
slows the emulation down by a factor of 10. `renode_j10_open` is needed, or
the SCS sees pressed menu buttons.

Device test: `ci/tests/device/boot.sh` (port name of a core with default
settings: "MIOS32"), then `remote.sh` (menu operated with `ai` commands, stacks, heap). For stress tests with MIOS Studio: wait after `load`, the
`.NGR` file is only read afterwards by `APP_Background()` (`run` reports it as
missing until then), and don't send `sdcard` faster than its directory listing
is printed. `load` of a patch with `.NGL` file can write its `.BIN` file.

Button matrices: `MBNG_MATRIX_GetRow()` has to read all matrices in every scan, also
while one of them is debounced (`continue`, not `break`). Otherwise the DIN changes of
the following ones aren't cleared and reach the normal button handler. Test:
`virtual/matrix`.

Input debugging on hardware: with `set debug on` and a patch without `ENC` and
matrix definitions each DIN pin change prints `MBNG_DIN_NotifyToggle(<pin>, ..)`
(pin 1 = D0 of the first DIN register). Test setup of the maintainer: DIO_MATRIX
(2 DIN, 2 DOUT shift registers; the buttons are connected to single DIN pins, no matrix) first, then the LRE8x2, so all register numbers of
`cfg/templates/lre8x2.ngc` have to be increased by 2.

## Known findings (captured, not fixed; decide with the maintainer)

- One read handle for all files (`modules/file`): a function that reads a file
  and can be called while another one is read must close the open file and
  reopen it afterwards, like `MBNG_FILE_L_GetLabel()` (NG-TODO-8). The virtual test
  `files` covers this. `TokenizedNgr 0` in a `.NGC` file lets the STM32F4 execute
  scripts like the LPC17: use it to test this path in the emulation.
- Task stacks on the STM32F4: up to 2160 of 2400 bytes measured, without OSC.
  Accepted limitation: OSC together with long chains of forwards, scripts and
  labels can overflow the stack (about 2900 bytes calculated, NG-TODO-2). Scripts don't nest any more: never call `MBNG_FILE_R_Exec()`
  from a script command. Nested forwards are solved (NG-TODO-5): `MBNG_EVENT_FwdRun()`
  works off a list of levels (`fwd_list`, protected by MIDIOUT) instead of
  recursive calls. Keep it like this: no recursion with a
  `mbng_event_item_t` on the stack.
- `mbng_event.c`: `sprintf(str, "%s...", str, ...)` with the same buffer as
  source and destination (4 places, `-Wrestrict`), used for the output of
  `show pool`: undefined behaviour in C, works with newlib so far.
- `terminal.c` calls `MBNG_FILE_K_Write()` (command `save_ngk`) without
  including `mbng_file_k.h` (implicit declaration).
