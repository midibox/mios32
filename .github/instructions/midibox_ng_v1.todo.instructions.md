---
applyTo: "apps/controllers/midibox_ng_v1/**"
description: "Open TODOs of MIDIbox NG: proposals that still have to be tried and verified on hardware"
---

# MIDIbox NG: open TODOs

Each entry is a **proposal, not a verified fix**. Assistants: don't implement
an entry unless the maintainer asks. Format and rules: see
`.github/instructions/README.md`, "TODO lists". Add new entries at the end and
keep the IDs.

---

## NG-TODO-1: deadlock between the terminal and loading files

- **Status:** done (2026-12-30, V1.038), tested in the emulation and on a
  MBHP_CORE_STM32F4 and a MBHP_CORE_LPC17.
- **Affected:** MIDIbox NG V1, all cores
- **Background:** the terminal, the file browser and the script handler take
  MIDIOUT, then SDCARD. Loading files took SDCARD, then MIDIOUT as soon as a
  MIDI event was sent (motorfader, key release, restored snapshot value). If
  both happened at the same time, each task waited for the other one forever.
- **Change:** (LCD was added between them later, see NG-TODO-3) order MIDIOUT,
  SDCARD in `MBNG_PATCH_Load()` and in the SD card
  block of `APP_Background()`, and for the meta function `LoadSnapshot`. `APP_Background()` checks the card each second
  with SDCARD only and takes both mutexes only if the state of the card has
  changed, so MIDI OUT isn't blocked each second. `MBNG_FILE_S_Periodic_1s()`
  is called without mutex, it takes them itself.
- **Results in the emulation** (Renode, MBHP_CORE_STM32F4, 2026-12-29):
  - `sdcard` sent while a card with motorfader events is loaded: the old
    firmware blocks, also `help` isn't answered any
    more; the new firmware finishes loading, then answers.
    Permanent test `ci/tests/virtual/locks.sh`.
  - The way via `LoadSnapshot` couldn't be reproduced with the terminal; it
    is fixed because of the code only.
  - No path from a function that is called with SDCARD only to MIDIOUT is
    left (static call graph).
  - MIDI OUT (and the MIDI task, i.e. MIDI IN) waits while a patch is loaded:
    125 ms with 72 elements, 185 ms with `cfg/default/default.ngc` (120 MIPS).
    The emulated SD card needs no time: add about 0.5 ms per sector (91
    sectors for `default.ngc`). Before, this was only the case for loading
    with the terminal command `load`.
- **Results on hardware** (2026-12-29, MBHP_CORE_STM32F4, 2x20 LCD, LRE8x2,
  SD card 4 GB; patches of 20 KB with 79 elements, 8 of them motorfaders, and
  a snapshot):
  - two patches load each other 20 times in `APP_Background()` (script with
    `DELAY_MS`, then `LOAD`), with `sdcard` and `lcd` sent at the same time: all
    commands answered, no error. In some of the rounds `sdcard` arrived while
    the patch was loading and waited for the end, as intended.
  - loading takes about 0.7 s (0.56 s until the .NGC file is read), longer than
    in the emulation. MIDI IN/OUT waits for this time.
  - also 1579 commands with `load`, scripts and `sdcard` mixed: no error.
  - SD card removed and inserted while `sdcard` and `lcd` were sent (110 and 220
    commands in 4 minutes, all answered): the errors are reported, the DEFAULT
    patch is loaded afterwards.
  - Loading patches in the menu (Disk page) at the same time worked according
    to the maintainer; the recorded terminal messages don't show these loads.
- **MIDI notes while patches are loaded** (2026-12-30, MBHP_CORE_STM32F4 and
  MBHP_CORE_LPC17): two patches with 74 elements and a snapshot load each other by
  script (`ci/config/notes/`), 200 notes per second arrive via USB for 30 s, and the
  terminal commands `system`, `sdcard` and `show id` are sent:

  | | STM32F4 | LPC17 |
  |---|---|---|
  | patches loaded | 39 | 63 |
  | notes sent back by the router, and forwarded | 6000 of 6000 | 6000 of 6000 |
  | longest delay of a note | 554 ms | 353 ms |
  | largest stack use | 1144 of 2400 | 1144 of 2048 |

  - the notes wait while a patch is loaded, as intended, and keep their order
  - not measured: MIDI IN1-4. In the emulation notes got lost there if more than 64
    bytes (about 21 notes) arrive while a patch is loaded: size of the receive buffer
  - the initial query of MIOS Studio can fail at this time ("No response"): try again
  - permanent test in the emulation: `ci/tests/virtual/notes.sh`
  - found by this test: the terminal command `ngr LOAD <patch>` loaded a patch "ngr"
    (fixed, tested in `ci/tests/virtual/files.sh`)
- **Cost:** 144 bytes of flash, no RAM.

---

## NG-TODO-2: task stacks too small for some patches (STM32F4)

- **Status:** done (2026-12-30, V1.038; part 1, scripts), tested in the
  emulation and on a MBHP_CORE_STM32F4. The remaining limitation is accepted
  (maintainer, 2026-12-30): the stacks stay at 2400 bytes. Don't propose larger
  ones again, unless a crash is reported or a change needs more stack.
- **Affected:** MIDIbox NG V1 on MBHP_CORE_STM32F4. MBHP_CORE_LPC17: scripts
  don't nest there, see NG-TODO-5 for the forwards.
- **Background:** all four tasks have 2400 bytes (`APP_BIG_STACK_SIZE` in
  `mios32_config.h`). On the STM32F4 a script started by an event runs in the
  task of the event. Before part 1, `LOAD` loaded the patch there, and a script
  that starts a section (`TRIGGER`, `SET`, `RunSection`, a loaded snapshot) ran
  `MBNG_FILE_R_Exec()` inside the running one: about 700 bytes per level, without
  limit. The outer script also lost its position and its `^section`/`^value`.
- **Part 1, scripts** (`mbng_file_r.c`, only for `NGR_TOKENIZED`):
  - `MBNG_FILE_R_ReadRequest()`: a section requested by the running script is put
    into a queue (8 entries) and executed by `MBNG_FILE_R_ExecSections()` after the
    running one, incl. its `DELAY_MS`. Without delay it stops after 32 sections.
  - `LOAD` only sets a request; `MBNG_FILE_R_CheckRequest()` loads the patch in the
    background task. Until then other script requests are ignored.
  - a section started from outside replaces a script waiting for a delay (as
    before), and discards the queue; `RunStop` and loading a patch, too
  - the script continues behind `EXEC_META RunSection` (before, it stopped there)
  - difference to scripts that are executed while they are read (LPC17,
    `TokenizedNgr 0`): only the last requested section is executed there, and a
    `DELAY_MS` behind the request is cut off
- **Measured in the emulation** (Renode, 2026-12-30, after NG-TODO-5, test build
  with 6000 bytes per stack, bytes used by the busiest task, debug messages on;
  "part 1" with the prototype):

  | Scenario | Before | Part 1 |
  |---|---|---|
  | button, script, `LOAD` | 1736 | 928 |
  | button, script, `TRIGGER`, script, `LOAD` | **2448** | 1312 |
  | button, script, 2 x `TRIGGER`, `LOAD` | **3160** | 1312 |
  | CC, 5 forwards, script, `TRIGGER`, script, `LOAD` | **2760** | 1624 |
  | button, script, `TRIGGER`, 5 radio group forwards, script | **2688** | 1656 |
  | CC, 5 radio group forwards, script, SysEx with label | 2128 | 2152 |
  | CC, 5 forwards, script that saves and loads a snapshot | 2120 | 2144 |

  Bold: more than the 2400 bytes of the firmware. The final code needs up to 2160
  bytes in the virtual test.
- **Measured on hardware** (2026-12-30, MBHP_CORE_STM32F4, final code, script of
  the virtual test with `USB1` instead of `OUT1`, same MIDI events, no
  OSC/Ethernet): `TASK_MIDI_Hooks` 2160, idle task 912, uIP task 360,
  `TASK_Hooks` 272.
- **Measured on hardware** (2026-12-29, MBHP_CORE_STM32F4, before NG-TODO-5, no
  forwarding, no `LOAD` by a button, no OSC/Ethernet): `TASK_MIDI_Hooks` 1448,
  idle task 1352, `TASK_Hooks` 736, uIP task 344.
- **Accepted limitation:** patches which combine OSC with long chains of forwards,
  scripts and labels can still overflow a stack (crash). Not seen so far.
  OSC isn't covered by the measurements above (measured on the LPC17: NG-TODO-5). Sending an event via
  OSC adds up to about 570 bytes (calculated from the call path). Received OSC
  messages are handled in the uIP task (`osc_server.c` calls
  `APP_MIDI_NotifyPackage()`), which adds roughly 200 bytes. Together with the
  highest scenario this is about 2900 bytes, more than 2400. The calculated
  maximum of all call paths is about 7200 bytes, with chains like five snapshots
  loading each other.
- **Part 2, not implemented: larger stacks**, only for the STM32F4, if it is
  needed one day:
  `APP_BIG_STACK_SIZE` 2400 to 4000, `MIOS32_HEAP_SIZE` 12 to 20 KB: 8 KB of the
  CCM RAM (52 KB free), none in the main RAM.
- **Test:** `ci/tests/virtual/sections.sh`; with the firmware before part 1 it
  corrupts the heap and stops answering.

---

## NG-TODO-3: lock order of the LCD mutex

- **Status:** done (2026-12-31), tested on MBHP_CORE_STM32F4 with a character
  and a graphical LCD.
- **Affected:** MIDIbox NG V1, all cores
- **Background:** `APP_Background()` held LCD while it ran the menu (which can
  load a patch) and `MBNG_FILE_R_CheckRequest()`: LCD, then MIDIOUT and SDCARD.
  The terminal command `lcd` and scripts started by an event take MIDIOUT,
  then LCD. While files are loaded, scripts and messages took SDCARD, then
  LCD; labels are read with LCD, then SDCARD. Same effect as NG-TODO-1.
- **Change:** order MIDIOUT, LCD, SDCARD everywhere:
  - `APP_Background()`: `SCS_Tick()` runs without mutex, `modules/scs` takes
    LCD itself for the output (`MUTEX_LCD_TAKE` in `mios32_config.h`; the
    function in `app.c` also selects the normal font). The script handler
    runs after `MUTEX_LCD_GIVE`.
  - all three mutexes for loading files (`MBNG_PATCH_Load()`, SD card block of
    `APP_Background()`, `LoadSnapshot`), reading a script, the file browser
    and `sdcard_format` (there MIDIOUT is taken by the terminal)
  - `DumpSnapshot`: MIDIOUT before LCD
- **Results in the emulation** (Renode, MBHP_CORE_STM32F4, 2026-12-29):
  - `lcd` commands while a script updates 24 elements: the old firmware
    blocks (script stops, `help` isn't answered), the new one doesn't.
    Permanent test: `ci/tests/virtual/locks_lcd.sh`.
  - Menu (page selection, disk page, loading a patch): same LCD output with
    the old and the new firmware.
  - The other orders were fixed because of the code only.
- **Results on hardware** (2026-12-29, 2x20 LCD, LRE8x2): a script with
  delays changes 16 encoder values 30 times (LCD, LED rings, MIDI) in 10
  rounds; 1000 `lcd` commands arrived while it was running: all executed, the
  script always reached its end. The menu (SCS) was operated while `lcd` and
  `sdcard` were sent, no problem.
- **Results on hardware with a graphical LCD** (2026-12-31, MBHP_CORE_STM32F4,
  GLCD_DOG 128x64): two patches with 7 fonts load each other by script, the
  script changes 9 values 24 times per run; meanwhile 9 `lcd` commands per
  second and `sdcard` every 4 s, and the menu was operated (pages, patch,
  snapshot). 3 minutes: 139 script starts, 1613 `lcd` and 48 `sdcard`
  commands executed, 45 patches loaded by script, no error, right fonts. 8
  scripts were replaced by the next start while they waited for a delay, as
  intended (see NG-TODO-2). Stack: at most 1680 of 2400 bytes.
- **Found with this test:** an open menu disappeared when a patch was loaded:
  loading clears the LCD, but `modules/scs` only prints changed characters (in
  older versions, too). `MBNG_LCD_Clear()` now requests a complete output of
  the menu. Permanent test: `ci/tests/virtual/menu_redraw.sh`. 16 bytes of
  flash, no RAM. Confirmed on the hardware above.
- **Cost:** 96 bytes of flash, no RAM.

---

## NG-TODO-4: snapshots accessed without SD card mutex

- **Status:** done (2026-12-29), tested on hardware.
- **Affected:** MIDIbox NG V1, all cores: snapshot load/save in the menu
  (`selectSnapshotLOAD()`, `selectSnapshotSAVE()` in `scs_config.c`)
- **Background:** they called `MBNG_FILE_S_Read()`/`_Write()` without
  `MUTEX_SDCARD`. `modules/file` has only one read and one write handle: if
  another task uses the SD card at the same time, files can be read wrongly
  or damaged.
- **Change:** load takes MIDIOUT, LCD, SDCARD (the restored values can be sent
  and start scripts), save takes SDCARD only.
- **Results in the emulation** (Renode, MBHP_CORE_STM32F4, 2026-12-29):
  - `sdcard` sent while a snapshot is stored: the old firmware reads the
    directory in the middle of it (old file size of `DEFAULT.NGS`), the new
    one waits until the snapshot is stored. A damaged file wasn't seen.
    Permanent test: `ci/tests/virtual/locks_snapshot.sh`.
  - No other access to the SD card without mutex is left (static call graph).
- **Results on hardware** (2026-12-29, LRE8x2, SD card 4 GB): 6 snapshots saved
  and loaded with the meta functions `SaveSnapshot` and `LoadSnapshot` (in the
  background and in the MIDI task) while `sdcard` was sent: all 16 encoder
  values restored each time. In the menu (`scs_config.c`) a snapshot was saved
  and loaded while `sdcard` was sent: values restored.
- **Cost:** 112 to 128 bytes of flash, no RAM.
- **How to try:** load and save snapshots in the menu while `sdcard` is sent
  repeatedly with MIOS Studio in batch mode.
- **Done when:** the snapshots are restored correctly in this test, and the
  result is noted here with date and hardware.

---

## NG-TODO-5: nested forwards need too much stack (LPC17)

- **Status:** done (2026-12-31, V1.038), tested in the emulation and on a
  MBHP_CORE_LPC17, with OSC/Ethernet.
- **Affected:** MIDIbox NG V1, all cores; critical on MBHP_CORE_LPC17 with 2048
  bytes per task and no free RAM for larger stacks.
- **Background:** each forward (`fwd_id`, up to 5 levels) called the functions
  recursively, with a copy of the item on the stack: 136 bytes per level,
  about 250 through radio groups, about 350 through a RECEIVER that emulates
  an encoder.
- **Change:** `MBNG_EVENT_FwdRun()` in `mbng_event.c` works off a list with 16
  bytes per level, in the same order as before. If the 10 levels of the static
  list aren't enough, a second list on the stack is used. The list is
  protected by MIDIOUT, which is now held while an event is forwarded.
  `MBNG_ENC_ItemChange()` was split from `MBNG_ENC_NotifyChange()`.
- **Results in the emulation** (Renode, STM32F4 build with large stacks which
  executes scripts like the LPC17; bytes used, limit 2048):

  | Scenario | before | after |
  |---|---|---|
  | received CC, 5 forwards through radio groups | 1800 | 888 |
  | script, 5 forwards through radio groups | 2008 | 1472 |
  | highest value of 26 random patches (debug messages on) | 2632 | 1400 |

  The values of the first two lines were measured with a first version of the
  change. The MIDI output of the random patches is identical, byte for byte
  (the final code was compared with 14 of them).
  Permanent test: `ci/tests/virtual/forward.sh` (old 1752, new 704 bytes).
- **Results on hardware** (2026-12-30, MBHP_CORE_LPC17, button matrix and LRE8x2,
  a patch with 113 elements plus test elements, no Ethernet cable), highest
  use of 2048 bytes:

  | Task | Scenario | Used |
  |---|---|---|
  | `TASK_MIDI_Hooks` | received CC, 5 forwards through radio groups | 712 |
  | `TASK_MIDI_Hooks` | the same, an emulated encoder and other terminal commands, debug messages on | 1088 |
  | `TASK_Hooks` | buttons, 5 forwards through radio groups | 656, with debug messages 832 |
  | `TASK_Hooks` | encoders, 5 forwards through radio groups | 720 |
  | idle task (`APP_Background()`) | patch loaded at start | 832 |
  | uIP task | without cable | 384 |

  400 CCs at intervals of 10 ms: all 3000 forwarded events correct.
- **Cost:** about 920 bytes of flash; 168 bytes of AHB RAM on the LPC17, 160 bytes
  of RAM on the other cores.
- **Results on hardware with OSC/Ethernet** (2026-12-31, MBHP_CORE_LPC17, all events
  sent to USB1 and OSC1, transfer mode TouchOSC, debug messages on except for the
  buttons and encoders), highest use of 2048 bytes:

  | Task | Scenario | Used |
  |---|---|---|
  | idle task | script saves and restores a snapshot | 1672 |
  | idle task | script, 2 x 5 forwards through radio groups, SysEx with label | 1344 |
  | `TASK_MIDI_Hooks` | patch loaded; received CC, 5 forwards, SysEx with label | 1416 |
  | uIP task | received OSC message, 5 forwards, SysEx with label | 1384 |
  | `TASK_Hooks` | buttons and encoders, 5 forwards, SysEx with label | 1088 |

  At least 376 bytes stay free. The freeze found by this test: NG-TODO-10.

---

## NG-TODO-6: a wrong line in a script stops the other sections

- **Status:** done (2026-12-30, V1.038), tested in the emulation and on a
  MBHP_CORE_STM32F4 and a MBHP_CORE_LPC17.
- **Affected:** wrong commands: MBHP_CORE_STM32F4 (only there scripts are stored
  as tokens). Wrong `IF`/`ELSEIF` conditions, commands behind `ELSE`/`ENDIF`: all
  core modules.
- **Background:** the commands store their tokens while the line is parsed
  (`mbng_file_r.c`, e.g. `parseSend()`, `parseCommand()`). After an error in the
  middle of a line the tokens stored so far stayed in the memory, the next token
  was misread ("tried to execute invalid token") and the script stopped, also if
  the line belongs to another section. A wrong condition, or a command behind
  `ELSE`/`ENDIF`, stopped reading the script at this line.
- **Change** (`MBNG_FILE_R_Parser()`, `parseValue()`, `parsePortNumber()`):
  - if a command reports an error, `ngr_token_mem_end` is set back to the start of
    the line
  - a wrong condition is stored as `TOKEN_COND_INVALID`; everything up to the
    `ENDIF` is skipped, incl. `ELSE`: nobody knows which branch was meant
  - commands behind `ELSE`/`ENDIF` are reported and ignored, `ELSE`/`ENDIF` is
    executed
  - while tokens are stored, results of variables and calculations aren't range
    checked: they are only known when the script runs (`DELAY_MS [^value - 10]`)
  - `SEND`/`SEND_SEQ` with a port number (`0x20`) stored the number in front of
    the command, which stopped the script
- **Limits:**
  - if the token memory is full or IFs are nested too deep (16), reading still
    stops at this line
  - a port given by a variable is reported as an error with tokens (it never
    worked there), but works while the script is read (LPC17)
- **Cost:** see the flash baseline; no static RAM.
- **Test:** `ci/tests/virtual/errors.sh`. On hardware the same script was used
  with `USB1` instead of `OUT1`: same MIDI events and reported lines on both cores.

## NG-TODO-7: LOAD in a script has no effect (LPC17, STM32F103)

- **Status:** done (2026-12-30), tested in the emulation and on a MBHP_CORE_LPC17.
- **Affected:** MIDIbox NG V1 on MBHP_CORE_LPC17 and MBHP_CORE_STM32, and on the
  STM32F4 with `TokenizedNgr 0`
- **Background:** `parseLoad()` stored the file name and the script ended, but
  `MBNG_FILE_R_Read()` never used the name.
- **Change:** `MBNG_FILE_R_Read()` returns the name, `MBNG_FILE_R_CheckRequest()`
  calls `MBNG_PATCH_Load()` after the script file has been closed and the mutexes
  were given. Names with 8 characters are terminated.
- **Cost:** together with NG-TODO-8 about 130 bytes of flash, no static RAM.
- **Test:** `ci/tests/virtual/files.sh`, section 4.
- **Result on hardware** (2026-12-30, MBHP_CORE_LPC17): the patch was loaded and its
  script started, also with a name of 8 characters.

---

## NG-TODO-8: files which are read while another file is open

- **Status:** done (2026-12-30), tested in the emulation and on a MBHP_CORE_LPC17.
- **Affected:** MIDIbox NG V1, all cores
- **Background:** `modules/file` has only one read handle. `MBNG_FILE_L_GetLabel()`
  reads labels from the `.BIN` file, also while another file is read, and left
  this file at a wrong position. Reproduced with the old code:
  - all cores: `LCD "^label"` in a `.NGC` file: endless loop when the patch is
    loaded a second time (the labels are valid then)
  - all cores: values missing after a snapshot was restored, if an element
    sends a SysEx `^label` meanwhile (e.g. with `fwd_id`)
  - LPC17, STM32F103: a script with `trigger` of an element with SysEx `^label`, or
    with `exec_meta SaveSnapshot`, was executed again and again
- **Change:** `MBNG_FILE_L_GetLabel()` closes the open file and opens it again at the
  same position (new function `FILE_ReadIsOpen()`). `MBNG_FILE_R_Read()` closes the
  script while a line is executed, so that snapshots can be used in it.
- **Results in the emulation:** `ci/tests/virtual/files.sh` passes, fails with the old
  code. The background task needs up to 1592 bytes of stack (snapshot restored
  by a script, forward to an element with SysEx `^label`); the LPC17 has 2048.
- **Results on hardware** (2026-12-30, MBHP_CORE_LPC17, the files of `ci/config/files`
  with USB1 as output): all sections executed exactly once with the right labels
  and values, also with debug messages on; the patch with `LCD "^label"` was loaded
  twice. Highest stack use of 2048 bytes: background task 1600, `TASK_MIDI_Hooks`
  1416 (patch loaded by a terminal command).

## NG-TODO-9: wrong values in scripts

- **Status:** done (2026-12-30, V1.038), tested in the emulation and on a
  MBHP_CORE_STM32F4 and a MBHP_CORE_LPC17.
- **Affected:** `.NGR` scripts (`mbng_file_r.c`); 1 and 4 all core modules, 2 and 3
  MBHP_CORE_STM32F4
- **Findings**, all reproduced with the old code:
  1. `SEND SYSEX` sent `^dev`, `^pat`, `^bnk`, `^ins`, `^chn` twice, other SysEx
     variables (`^chk`, `^val`, ...) were rejected: a missing `else` in `parseSend()`
  2. constants above 32767 were read as negative numbers: `DELAY_MS 40000` was
     ignored. Now they have an own token (`TOKEN_VALUE_CONST16U`)
  3. values weren't range checked when tokens are executed. Now
     `checkTokenizedRange()` reports them, and the command is ignored
  4. `SEND` and `SEND_SEQ` stored all values in 8 bits: wrong `PitchBend` and `NRPN`
     events; the high byte of `SEND_SEQ PitchBend` was random. Now 16 bits
     (`streamValueSet()`, `streamValueGet()`), SysEx still 8 bits
- **Also changed:** 16383 is accepted (was rejected, although the message named
  it as maximum); `DELAY_MS` is limited to 65535 (`u16` counter), before up to
  100000 was accepted without tokens, but was much shorter.
- **Limit:** a calculation can't start with a negative number (`[-5 + 10]`): the
  `-` is taken as operator. Reported as an error.
- **Test:** `ci/tests/virtual/values.sh`. On hardware the same script was used with
  `USB1` instead of `OUT1`: same MIDI events, only the NRPN number is repeated for
  each event (`MBNG_EVENT_SendOptimizedNRPN()` leaves it out at MIDI OUT1-4 only).

---

## NG-TODO-10: freeze when OSC messages are received and sent

- **Status:** done (2026-12-31, V1.038), tested on a MBHP_CORE_LPC17 and on a
  MBHP_CORE_STM32F4 with MBHP_ETH module; the emulation has no Ethernet.
- **Affected:** MIDIbox NG V1, all cores with Ethernet, if OSC messages are received
  while another task sends via OSC (OSC1 is a default port of all elements).
- **Background:** the uIP task handles a received OSC message with `MUTEX_UIP` taken;
  the event handler then takes MIDIOUT. All other tasks take MIDIOUT, then UIP.
  Each task waited for the other one: no USB, no ping, reset required.
- **Change:**
  - `UIP_TASK_MIDIOUT_BEFORE_UIP` (`uip_task.h`, default 0, set in `mios32_config.h` of
    MIDIbox NG): the uIP task takes MIDIOUT before UIP if a packet has been received (until
    2026-12-31 also without a packet; this version was tested on hardware, see below)
  - `OSC_SERVER_SendPacket()` clears `uip_slen`: otherwise uIP would send an answer to
    a received message a second time, to port 0 (found in the code, not observed)
  - `network-device.c` of the LPC17: the buffer for the serial number was one byte too
    small. The terminating zero changed a saved register of the uIP task; depending
    on the compiled code this led to a hard fault at the start
- **Drawback:** no network packets are handled while a patch is loaded (up to 0.9 s).
- **Results on hardware** (300 CCs and 300 OSC messages at the same time, 15 OSC
  messages sent for each): the old firmware froze after about 2500 of 9000 messages.
  The new one returned all 36000 messages of a run with 1200 + 1200, and
  kept answering with scripts, snapshots and OSC messages at the same time.
- **Results with MBHP_ETH** (MBHP_CORE_STM32F4, 2027-01-01, new firmware only): 450 received
  OSC messages/s (150 of them forwarded twice to USB1 and OSC1), 300 USB MIDI events/s to
  OSC2, scripts, `ai button`, `ai enc` and `sdcard` for 30 s: no freeze, all commands answered.
  Highest stack use: uIP task 1216, `TASK_MIDI_Hooks` 1392 of 2400 bytes. While a patch is
  loaded 12 times within 16 s, 25 % of the received OSC messages are lost (known drawback).
  Lost messages because of collisions: MIOS32-TODO-11.
- **Cost:** 40 bytes of flash, no RAM.
- Several messages in one OSC packet, other applications: MIOS32-TODO-7 (fixed).

## NG-TODO-11: J16 lock stays locked when USB mass storage is enabled

- **Status:** done (2027-01-01, V1.038), tested in the emulation and on a MBHP_CORE_LPC17
  (`msd on`, disk ejected on a Mac, `sdcard`). MBHP_CORE_STM32F4 has no USB mass storage
  driver, `msd on` switches back to USB MIDI at once: 6 of 6 times with MBHP_ETH module and
  200 OSC messages/s.
- **Affected:** all cores, if USB mass storage is enabled (menu or terminal command
  `msd on`) at the moment when another task accesses the SD card or the ENC28J60. Rare.
- **Finding:** `APP_J16SemaphoreTake/Give()` (`app.c`) did nothing unless `msd_state` was
  `MSD_DISABLED`. If `msd_state` changed between take and give, the lock wasn't released.
  E.g. the check of the SD card each second was interrupted by `msd on`: the next access of
  another task (e.g. `sdcard`) waited endlessly, and with it all tasks which need the same
  locks.
- **Solution:** always take and give it, except within an interrupt
  (`xPortIsInsideInterrupt()`), where the USB mass storage driver accesses the SD card.
  Same code as in MIDIO128 V3. No RAM.
- **Test:** `virtual/locks_msd`, the old firmware fails.

## NG-TODO-12: ROUTER command doesn't accept "Off" and "All" as channel

- **Status:** open, found by comparing the user manual with the code (2027-01-01), not
  tried yet.
- **Affected:** MIDIbox NG V1, all cores
- **Background:** the user manual (`midibox_ng_manual_ngc.html`, ROUTER command) documents
  `src_chn` and `dst_chn` with `0 or Off`, `1..16` and `17 or All`. `parseRouter()`
  (`mbng_file_c.c`) only accepts numbers (`get_dec()`): with `Off` or `All` the line is
  rejected with "ERROR: invalid source channel", and the router node isn't changed.
  The terminal command `set router` accepts both names already (`midi_router.c`).
  The documentation is kept (maintainer, 2027-01-01), the firmware has to be adapted.
- **Proposal:**
  - `parseRouter()`: check for `off` (-> 0) and `all` (-> 17) with `strcasecmp()` before
    `get_dec()`, for both parameters. Numbers are still accepted, so that existing .NGC
    files work like before.
  - write the values as numbers like before when a patch is stored: such files can also be
    loaded by older firmwares.
  - correct the messages for `dst_port` and `dst_chn` on this occasion: they say "invalid
    source port" and "invalid source channel".
- **Cost:** some bytes of flash (not measured), no RAM.
- **How to try:** load a patch with
  `ROUTER n=1 src_port=USB1 src_chn=All dst_port=OUT1 dst_chn=All` and
  `ROUTER n=2 src_port=USB1 src_chn=Off dst_port=OUT2 dst_chn=All`, enter `router` in the
  MIOS Terminal and send notes to USB1.
- **Done when:** `router` displays `all` and `off` for these nodes, the notes are only sent to
  OUT1 with unchanged channel, numbers (0, 1..16, 17) still work, and invalid names are
  still rejected with an error message. Checked by a test in `ci/tests/virtual`.

## NG-TODO-13: quotes inside a string cut the string

- **Status:** open, found by comparing the user manual with the code (2027-01-01), not
  tried yet.
- **Affected:** MIDIbox NG V1, all cores
- **Background:** the user manual (`midibox_ng_manual_ngc.html`) allows single quotes inside
  double quotes and vice versa, e.g. `label="This is a 'Test'!"`. `getQuotedString()`
  (`mbng_file_c.c`) doesn't store which quote has opened the string, and stops at the next
  quote of either type. According to the code the label would be `This is a `, and the rest
  of the line would be parsed as the next parameter.
  The documentation is kept (maintainer, 2027-01-01), the firmware has to be adapted.
- **Proposal:** store the opening quote in `getQuotedString()`, and search only for the same
  quote. Check if the .NGL and .NGR parsers have the same problem. Check also that a label
  which contains a double quote is stored in single quotes when a patch is saved, otherwise
  it can't be loaded again.
- **Drawback:** a string which is opened with one type of quote and closed with the other is
  accepted today, and wouldn't be anymore.
- **Cost:** some bytes of flash (not measured), no RAM.
- **How to try:** load a patch with `label="This is a 'Test'!"` and
  `label='This is a "Test"!'`, move the elements and check the LCD. Save the patch, load it
  again and compare.
- **Done when:** both labels are displayed completely, also after save and load, and the
  patches in `cfg` are loaded without new error messages. Checked by a test in
  `ci/tests/virtual`.

## NG-TODO-14: ain_sensor_mode=None is rejected

- **Status:** open, found by comparing the user manual with the code (2027-01-01), not
  tried yet.
- **Affected:** MIDIbox NG V1, all cores
- **Background:** the user manual documents `ain_sensor_mode=None` (default) and `NoteOnOff`.
  `MBNG_EVENT_ItemAinSensorModeFromStrGet()` (`mbng_event.c`) returns
  `MBNG_EVENT_AIN_SENSOR_MODE_NONE` for "None", but also for unknown names. The parser
  (`mbng_file_c.c`) handles this value as an error, so that the EVENT line is rejected.
  Saved patches aren't affected: the parameter is only written if it isn't `None`.
- **Proposal:** keep the documentation, and accept "None": e.g. return a negative value for
  unknown names, and only reject this one.
- **Cost:** some bytes of flash (not measured), no RAM.
- **How to try:** load a patch with an `EVENT_AIN` and an `EVENT_AINSER` with
  `ain_sensor_mode=None`, enter `show id AIN:1` in the MIOS Terminal.
- **Done when:** both events are created without an error message, and an unknown name is
  still rejected. Checked by a test in `ci/tests/virtual`.

## NG-TODO-15: Clock, Start, Stop and Cont events aren't sent

- **Status:** open, found by reading the code (2027-01-01), not tried yet.
- **Affected:** MIDIbox NG V1, all cores
- **Background:** EVENTs with `type=Clock`, `Start`, `Stop` or `Cont` can be received, e.g. by
  an `EVENT_RECEIVER` (`cfg/tests/seq1.ngc`). `MBNG_EVENT_ItemSend()` (`mbng_event.c`) also
  contains the code to send them, but it's never reached: the condition before the
  `switch` only allows types up to `MBNG_EVENT_TYPE_PITCHBEND` and `NOTE_ON_OFF`. All others
  end with "unsupported".
- **Proposal:** allow these four types in the condition. Check before that the package is
  complete (`p.type` is taken from the first stream byte, the channel must not be written
  into the status byte), and that no event is sent when a button is depressed.
- **Risk:** patches which contain such an event will send it after the update. An event which
  is received and sent at the same port could result in a feedback loop.
- **Cost:** some bytes of flash (not measured), no RAM.
- **How to try:** assign `type=Start` and `type=Stop` to two buttons, and press them while a
  MIDI monitor is connected to the output.
- **Done when:** 0xf8, 0xfa, 0xfb and 0xfc are sent once per button press as a single byte via
  USB and MIDI OUT, and `cfg/tests/seq1.ngc` works like before. Checked by a test in
  `ci/tests/virtual`. Mention in the user manual that these events can be sent.

## NG-TODO-16: condition values above 4095 are cut

- **Status:** open, found by reading the code (2027-01-01), not tried yet. Decided by the
  maintainer (2027-01-01): values above 4095 are reported as an error. Don't propose 14bit
  condition values again.
- **Affected:** MIDIbox NG V1, all cores, `if_*` conditions of EVENTs with 14bit values
  (e.g. NRPN, PitchBend)
- **Background:** the parser (`mbng_file_c.c`) accepts condition values from 0..16383, but
  `mbng_event_cond_t` (`mbng_event.h`) only has 12 bits for the value. E.g. `if_equal=4096`
  is stored as 0, without an error message.
- **Proposal:** reject values above 4095 with an error message, for both formats
  (`if_equal=<value>` and `if_equal=<element>:<id>:<value>`): the checks compare with 16384,
  and the messages display 16383. The user manual mentions the limit already.
- **Drawback:** an EVENT with such a value isn't created anymore. Before, it was created
  with a wrong condition.
- **Cost:** none expected (only constants are changed), no RAM.
- **How to try:** load a patch with `if_equal=4095`, `if_equal=4096`, `if_equal=BUTTON:1:4095`
  and `if_equal=BUTTON:1:4096`.
- **Done when:** an error message with the range 0..4095 is displayed for both lines with
  4096, and the other two events work. Checked by a test in `ci/tests/virtual`.

## NG-TODO-17: DecSnapshot doesn't reach snapshot 0

- **Status:** open, found by reading the code (2027-01-01), not tried yet. Not
  intended (maintainer, 2027-01-01), to be fixed.
- **Affected:** MIDIbox NG V1, all cores
- **Background:** the snapshots are numbered from 0..127. `DecSnapshot` (`mbng_event.c`) only
  decrements if the current number is greater than 1, so that it stops at snapshot 1.
  `SetSnapshot` and `CycleSnapshot` (after 127) select snapshot 0.
- **Proposal:** compare with `snapshot > 0`.
- **Risk:** who uses the buttons for the snapshots 1..127 only will get snapshot 0 in addition.
- **Cost:** none.
- **How to try:** assign `meta=DecSnapshot` to a button, select snapshot 2 and press the button
  three times. The label `%S` displays the current number.
- **Done when:** 1, 0, 0 is displayed.
