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

- **Status:** fixed in the code (2026-12-29), partly tested on hardware.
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
  - Open: playing MIDI notes while a patch is loaded.
- **Cost:** 144 bytes of flash, no RAM.
- **How to try:** a patch with motorfaders or a keyboard. Send `sdcard`
  repeatedly with MIOS Studio in batch mode, while patches are loaded at the
  control surface and the SD card is removed and inserted. Play MIDI notes
  through the MIDI router at the same time.
- **Done when:** the test above doesn't block the application, MIDI events
  aren't delayed noticeably while a patch is loaded, and the result is noted
  here with date and hardware.

---

## NG-TODO-2: task stacks smaller than the static worst case

- **Status:** open. Found by the static stack analysis (2026-12-29), an
  overflow was never observed.
- **Affected:** MIDIbox NG V1 on MBHP_CORE_STM32F4. The estimates are also
  above the size on MBHP_CORE_LPC17 and MBHP_CORE_STM32, where the worst case
  is accepted (`bin/ci_memcheck.sh`).
- **Background:** all tasks have 2400 bytes (`APP_BIG_STACK_SIZE` in
  `mios32_config.h`), the estimates (`make test`) are 2576 for `TASK_Hooks`,
  2720 for `TASK_MIDI_Hooks` and 2536 for the idle task (`APP_Background()`).
  The deepest path of the first two: an event starts a script section
  (`MBNG_EVENT_ExecMeta()`, `MBNG_FILE_R_ReadRequest()`), which on the STM32F4
  runs in the task of the event and loads a patch (`MBNG_PATCH_Load()` →
  `generateNglFileMD5()` → FatFs). The last part of the path (error message
  of the SD card driver → OSC → DHCP) is statically possible, but unlikely.
- **Proposal:** first measure the real use. If it is too close to the limit:
  raise `APP_BIG_STACK_SIZE` for the STM32F4 only; the heap with the stacks is
  in the CCM RAM, which has 52 KB left (raise `MIOS32_HEAP_SIZE` by the same
  amount). Alternative: only request the patch in the script, and load it in
  `APP_Background()`.
- **Measured on hardware** (2026-12-29, MBHP_CORE_STM32F4, fill pattern in the
  dump of the terminal command `memory`), after the tests described in
  NG-TODO-1, 3 and 4 and 10 patch loads by a script in the MIDI task, used of
  2400 bytes: `TASK_MIDI_Hooks` 1448, idle task 1352 (after operating the
  menu), `TASK_Hooks` 736 (after turning encoders and pressing buttons), uIP
  task 344. At least 952 bytes were free. Not part of the test: a script with
  `LOAD` started by a button (`TASK_Hooks`), and OSC/Ethernet.
- **Cost:** RAM in the CCM section of the STM32F4 (4 times the increase), none
  in the main RAM; no flash.
- **How to try:** a patch with a button and a received CC that run a script
  section with `LOAD <other patch>`, while OSC and the debug messages are
  enabled; then the terminal command `memory`: it dumps the
  heap blocks, the unused part of a stack (2400 bytes) is still filled with
  A5.
- **Done when:** the measured free stack of all tasks is noted here with date
  and hardware, and is at least 200 bytes in this scenario.

---

## NG-TODO-3: lock order of the LCD mutex

- **Status:** fixed in the code of MIDIbox NG (2026-12-29), partly tested on
  hardware.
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
    the old and the new firmware. Graphical LCDs weren't tested.
  - The other orders were fixed because of the code only.
- **Results on hardware** (2026-12-29, 2x20 LCD, LRE8x2): a script with
  delays changes 16 encoder values 30 times (LCD, LED rings, MIDI) in 10
  rounds; 1000 `lcd` commands arrived while it was running: all executed, the
  script always reached its end. The menu (SCS) was operated while `lcd` and
  `sdcard` were sent, no problem. Open: graphical LCD.
- **Cost:** 96 bytes of flash, no RAM.
- **How to try:** operate the menu (load and save patches and snapshots) while
  a script with delays runs and `lcd` commands are sent with MIOS Studio in
  batch mode; also with a graphical LCD and several fonts.
- **Done when:** nothing blocks, menu, scripts and LCD output work as before,
  and the result is noted here with date and hardware.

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
