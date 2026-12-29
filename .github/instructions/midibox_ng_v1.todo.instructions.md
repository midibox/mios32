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

## NG-TODO-2: task stacks too small for some patches (STM32F4)

- **Status:** open. Overflow shown by measurements in the emulation
  (2026-12-30), not seen on hardware. Solution proposed and partly tried out;
  not implemented. Ask the maintainer before changing any stack or heap size.
- **Affected:** MIDIbox NG V1 on MBHP_CORE_STM32F4. MBHP_CORE_LPC17: NG-TODO-5.
- **Background:** all four tasks have 2400 bytes (`APP_BIG_STACK_SIZE` in
  `mios32_config.h`). On the STM32F4 a script started by an event runs in the
  task of the event, and `LOAD` loads the patch there. Three things add up:
  - `LOAD` (`MBNG_PATCH_Load()` with FatFs)
  - scripts that start scripts: `TRIGGER` or `SET` on an element with
    `meta=RunSection` runs `MBNG_FILE_R_Exec()` inside the running one, about
    700 bytes per level, without limit
  - forwarding: up to 5 levels (`MBNG_EVENT_MAX_FWD_RECURSION`), 136 bytes
    each, about 250 bytes each if it goes through radio groups
  The estimates of `make test` count only one level of each, so they
  are too low for such patches.
- **Measured in the emulation** (Renode, 2026-12-30, test build with 6000
  bytes per stack, bytes used by the busiest task, debug messages on):

  | Scenario | V1.038 | With part 1 |
  |---|---|---|
  | button, script, `LOAD` | 1720 | 912 |
  | button, 5 forwards, script, `LOAD` | 2360 | 1552 |
  | button, script, `TRIGGER`, script, `LOAD` | **2416** | 1272 |
  | button, script, 2 x `TRIGGER`, `LOAD` | **3112** | 1296 |
  | CC, 5 forwards, script, `LOAD` | **2504** | 1696 |
  | CC, 5 forwards, script, `TRIGGER`, script, `LOAD` | **3200** | 2072 |
  | CC, 5 forwards through radio groups, script, `TRIGGER`, radio group, SysEx with label | **2896** | **2960** |

  Bold: more than the 2400 bytes of the released firmware. The highest value
  of the uIP task was 344. This is no proven maximum: a rough calculation of
  all call paths gives 5400 to 6800 bytes, including combinations that
  probably can't occur.
- **Measured on hardware** (2026-12-29, MBHP_CORE_STM32F4, V1.038, no
  forwarding, no `LOAD` by a button, no OSC/Ethernet): `TASK_MIDI_Hooks` 1448,
  idle task 1352, `TASK_Hooks` 736, uIP task 344.
- **Proposal, part 1: scripts** (`mbng_file_r.c`, only for `NGR_TOKENIZED`):
  - `LOAD` only sets a request; `MBNG_FILE_R_CheckRequest()` loads the patch in
    the background task, about 1 ms later. Script requests in between are
    ignored.
  - a section requested while a script is running is executed after it instead
    of inside it, in a loop with a limit (32) against endless scripts. Use a
    small queue: in the first try only the last section ran if one command
    requested several (e.g. `TRIGGER` with a range).
  - This also fixes errors: after `LOAD`, `MBNG_EVENT_NotifySendValue()` still
    writes to the pool position of the previous patch; the outer script
    continues at a wrong position ("invalid token"); after `EXIT` in an inner
    section the outer script continues behind that `EXIT`.
  - Tell the users in the CHANGELOG: such a section now runs after the script
    that started it.
- **Proposal, part 2: larger stacks**, only for the STM32F4:
  `APP_BIG_STACK_SIZE` 2400 to 6000, `MIOS32_HEAP_SIZE` 12 to 28 KB. Part 1
  alone isn't enough (last line of the table).
- **Cost:** part 1: 272 bytes of flash, no RAM (without the queue, which needs a
  few bytes). Part 2: 16 KB of the CCM RAM (52 KB free, 36 KB remain), none in
  the main RAM.
- **How to try:** the scenarios of the table as a permanent virtual test, which
  must fail with the V1.038. Then on hardware, with OSC and debug messages
  enabled: the terminal command `memory` dumps the heap blocks, the unused
  part of a stack is still filled with A5.
- **Done when:** the virtual test passes, the free stack of all tasks on
  hardware is noted here with date and is at least 200 bytes in these
  scenarios, and the finding in `review/ai/findings.md` is updated.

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

---

## NG-TODO-5: task stacks too small for some patches (LPC17)

- **Status:** open, a solution is required (maintainer, 2026-12-30). Nothing
  measured on this core yet, an overflow was never observed.
- **Affected:** MIDIbox NG V1 on MBHP_CORE_LPC17. MBHP_CORE_STM32 has the same
  problem in principle (2400 bytes per task, 1.7 KB of RAM free).
- **Background:** the tasks have 2048 bytes. Scripts aren't tokenized: an event
  only requests a section, the background task reads the file and executes it.
  So scripts don't nest and `LOAD` isn't executed in the task of an event
  (NG-TODO-2, part 1 isn't needed). What remains:
  - forwarding in `TASK_Hooks` and `TASK_MIDI_Hooks`: the functions need as
    much stack as on the STM32F4, i.e. up to 5 levels with 136 bytes, or about
    250 bytes through radio groups. The estimates (2172 and 2316 bytes)
    contain only one level.
  - scripts and `LOAD` in the background task: estimate 2544 bytes, plus the
    forwards started by a script command
- **Why larger stacks aren't the solution here:** only 152 bytes of the main RAM
  and 1096 bytes of the AHB RAM are free. The heap (10 KB) holds the four
  stacks (8 KB), and of the other 2 KB a line buffer of 1 KB is needed while
  files are read.
- **Proposal** (none of this has been tried; order = recommendation):
  1. Measure the real use first, see below.
  2. Forward one after another instead of nested: `MBNG_EVENT_ItemForward()`
     and `MBNG_EVENT_ItemForwardToRadioGroup()` put the next forward into a
     small queue, the outermost call works it off. Then the stack doesn't
     grow with the number of levels. Helps all cores. To be checked: the
     order of the MIDI events changes, the stop condition of `.._stop_on_match`
     and the limit of 5 levels must work as before, the queue must fit into
     the free RAM, and it is used by several tasks.
  3. Smaller stack frames in the deepest paths: the item copies in the
     forward functions, large local buffers in functions that forward.
  4. Distribute the 8 KB differently: the uIP task has 2048 bytes, its estimate
     is 968. Its stack could become smaller in favour of the other tasks. This
     reduces a stack: only with the OK of the maintainer and after a
     measurement with Ethernet, OSC and telnet.
  5. Last resort: less RAM for something else, e.g. the event pool (24 KB, limits
     the size of the patches). Only with the OK of the maintainer.
- **Cost:** 2: some flash, a queue of probably less than 100 bytes RAM
  (estimated; ask first). 3 and 4: no RAM.
- **How to try:** there is no virtual prototype of this core, so the values must
  be measured on a MBHP_CORE_LPC17: the scenarios of NG-TODO-2 (5 forwards, also
  through radio groups, started by a button and by a received CC; script with
  `LOAD`), then the terminal command `memory`. The forwarding itself can be
  tested with the virtual prototype of the STM32F4: same MIDI output before
  and after the change.
- **Done when:** the free stack of all tasks is at least 200 bytes in these
  scenarios on a MBHP_CORE_LPC17, noted here with date, without less event pool
  or a larger static RAM than agreed.

---

## NG-TODO-6: a wrong line in a script stops the other sections

- **Status:** open, seen in the emulation (2026-12-30, V1.038).
- **Affected:** MIDIbox NG V1 on MBHP_CORE_STM32F4 (only there scripts are
  tokenized)
- **Background:** the commands store their tokens while the line is parsed
  (`mbng_file_r.c`, e.g. `parseSend()`, `parseCommand()`). If an error is found
  in the middle of the line, the tokens stored so far stay in the memory. When
  the script runs, the next token is misread: "tried to execute invalid token",
  the script stops and is marked as invalid, also if the wrong line belongs to
  a section that isn't executed.
  Example: `send CC OUT1 1 100 (1 + ^value)` (wrong, operations are written in
  square brackets: `[1 + ^value]`). The wrong line itself is reported correctly
  while the file is loaded ("invalid value for 'CC' event").
- **Proposal** (not tried): remember `ngr_token_mem_end` before a line is parsed
  and restore it if the command returns an error, so the wrong line is
  skipped. `IF`/`ELSEIF` lines need a separate look: without their token the
  `ENDIF` doesn't match any more.
- **Cost:** a few bytes of flash, no static RAM.
- **How to try:** virtual test with a script that contains the line above in one
  section, and run another section behind it.
- **Done when:** the error is reported while loading, all other lines and
  sections are executed, and a virtual test checks it.
