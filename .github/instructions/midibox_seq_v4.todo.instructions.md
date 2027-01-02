---
applyTo: "apps/sequencers/midibox_seq_v4/**,apps/sequencers/midibox_seq_v4_lite/**"
description: "Open TODOs of MIDIbox SEQ V4: proposals that still have to be tried and verified on hardware"
---

# MIDIbox SEQ V4: open TODOs

Each entry is a **proposal, not a verified fix**. It comes from static
analysis or code review. Whoever works on it has to try it and check on
real hardware that it works. Assistants: don't implement an entry unless
the maintainer asks. When you do, follow its "How to try" and "Done when"
sections and report the results. Don't mark an entry done on the basis of
the analysis alone.

Entry format: ID, status, affected builds, background, proposal, cost,
how to try, done when. Status is one of `open`, `in progress (who)`,
`verified (date, hardware, result)`, `rejected (reason)`.
Add new entries at the end and keep the IDs.

---

## SEQ-TODO-1: V4+ task stacks too small for the worst case

- **Status:** done without bigger stacks (2026-12-31, V4.099), tested in the emulation and on
  a MBHP_CORE_STM32F4. The estimates of `ci_memcheck.sh` stay above the stack sizes, see
  "Results".
- **Affected:** MIDIbox SEQ V4+ (MBHP_CORE_STM32F4, `MBSEQV4P`)
- **Background:** the static stack analysis of `bin/ci_memcheck.sh`
  (2026-12-18, V4.098) gives worst-case estimates above the configured
  task stacks:

  | Task | Configured | Worst case | Without debug output |
  |---|---|---|---|
  | `TASK_Hooks` (buttons, encoders) | 2100 | 2732 | 2308 |
  | `TASK_MIDI_Hooks` (MIDI IN, SysEx, terminal) | 2100 | 2880 | 2456 |
  | `TASK_Period1mS` (BLM, BLM8x8) | 2100 | 2748 | 2324 |
  | `TASK_MIDI` (sequencer) | 2100 | 2368 | 1944 |
  | `TASK_Period1mS_LowPrio` (LCD, LED, backup) | 1400 | 2124 | 1568 |
  | uIP task | 2100 | 1116 | 544 |

  The deepest paths come from the disk page: SD operations and the MIDI
  file export (which runs the sequencer core) are executed directly in the
  button/encoder callbacks (`seq_ui_disk.c`). They can be reached from
  `TASK_Hooks`, from remote buttons (`TASK_MIDI_Hooks`) and from BLM8x8
  buttons (`TASK_Period1mS`). Some of the chained paths are probably
  infeasible (see "Known findings" in `midibox_seq_v4.instructions.md`),
  so the real use may be lower. Nobody has seen a crash from this so far.
- **Change:**
  - `SEQ_RECORD_PlayStep()` (`seq_record.c`): the array for 83 events (664 bytes, `MBSEQV4P`
    only) is in a separate function which is only called for notes. Before, each recorded
    event reserved it, e.g. also the CCs of a mixer map which is sent to a bus. This can
    happen deep in the call stack (pattern change during a song export).
  - `SEQ_CORE_Tick()`: no live patterns (`SEQ_LIVE_NewStep()`) during a MIDI file export;
    they also muted the exported step.
- **Results** (bytes): calculated = `avstack.pl` + 64. Not counted, because it can't happen
  together: debug messages of internal errors, notes from the mixer map (sends only CC and
  PC), MIDI clock during an export, the edit page during backup/format (shows the progress).

  | Task | Configured | Calculated before | Calculated now | Highest measured value |
  |---|---|---|---|---|
  | `TASK_MIDI_Hooks` | 2100 | 2332 | 1960 | 1576 (song export) |
  | `TASK_Hooks` | 2100 | 2184 | 1812 | 1380 (song export, started with `ai button`) |
  | `TASK_Period1mS` | 2100 | 2200 | 1828 | 560 (before the change: 932, same actions) |
  | `TASK_MIDI` | 2100 | 1852 | 1700 | 1128 |
  | `TASK_Period1mS_LowPrio` | 1400 | 1236 | 1236 | 1160 (before the change; now 1128) |

  Minimum free heap 2912 of 20480 bytes (the MIDI out queue allocates its 4 KB at once).
  Measured with the terminal command `memory`, buttons via MIDI remote key.
  - Before and after the change: mixer map to Bus4 on pattern changes while recording, song
    export (both files identical), recording of notes.
  - Only before the change: new session, session copy while playing, pattern and session
    import, MIDI file export of all groups, MIDI file import and play, preset store and load,
    live recording.
  - Not covered (calculated only): a song export with pattern changes and such a mixer map,
    a held live pattern during an export, OSC ports, BLM, SD card
    errors.
- **Rejected alternatives:** a static array (+664 bytes RAM); recording disabled during the
  export (the mixer map to a bus while recording is a valid use case, maintainer).

The bigger stacks proposed before (not required anymore):

- **Proposal** (configuration only, `mios32/mios32_config.h`, inside the
  existing `#ifdef MBSEQV4P` blocks):

  | Define | Now | Proposed |
  |---|---|---|
  | `MIOS32_TASK_HOOKS_STACK_SIZE` | 2100 | 3200 |
  | `MIOS32_TASK_MIDI_HOOKS_STACK_SIZE` | 2100 | 3200 |
  | `PERIOD1MS_TASK_STACK_SIZE` | 2100 | 3200 |
  | `MIDI_TASK_STACK_SIZE` | 2100 | 2700 |
  | `PERIOD1MS_LOWPRIO_TASK_STACK_SIZE` | 1400 | 2400 (V4+ only, keep 1400 otherwise) |
  | `MIOS32_HEAP_SIZE` | 20*1024 | 25*1024 |

  The task stacks are allocated from the FreeRTOS heap (`ucHeap`), which is
  nearly fully used today: ~12.3 KB task stacks plus up to 4 KB for the
  MIDI out queue (256 events × 16 bytes). That's why the heap must grow by
  the sum of the stack increases (+4.9 KB).
  Optional: the uIP task uses at most ~1.1 KB of its 2100 bytes. Reducing it
  to 1200 saves 900 bytes, but only if the measurement below confirms it.
- **Cost:** +5 KB RAM on the STM32F4 (free RAM 55.4 KB → ~50.4 KB). No flash
  change, no code change. STM32F103 and LPC1769 builds are not affected.
- **How to try:**
  1. Build: `bash -c 'source source_me_MBHP_CORE_STM32F4 && cd apps/sequencers/midibox_seq_v4 && make -j10'`
     and check with `make test` in the same folder (expected: the memory check
     fails with RAM +5120 bytes on the STM32F4 only, and the F4 stack table
     has no WARNING; after agreement, update the baseline with
     `bin/ci_memcheck.sh --all-cores --update apps/sequencers/midibox_seq_v4`).
  2. Upload `project.hex` with MIOS Studio to a MIDIbox SEQ V4+.
  3. Measure the real stack use **before and after** the change. The
     FreeRTOS stacks are pre-filled with `0xa5` (because
     `INCLUDE_uxTaskGetStackHighWaterMark` is 1), so untouched stack bytes
     can be seen in a memory dump:
     - In the MIOS Studio terminal, enter `memory`. It lists the heap blocks
       with size and address, and the minimum ever free heap. The task
       stacks are the blocks with the stack sizes (+8 bytes header).
     - Exercise the paths below, then dump each stack block with
       `memory <begin-addr> <end-addr>` (hex addresses like `0x2000a000`
       work). A stack grows downwards: the run of `a5` bytes at the
       **start** of the block is the unused part.
  4. Exercise the worst-case paths, each with a full song or pattern set:
     - Disk page: MIDI file export, session import/export (via buttons and
       encoders, i.e. `TASK_Hooks`).
     - The same disk functions via remote control (MIDI, `TASK_MIDI_Hooks`)
       and via a BLM8x8 button (`TASK_Period1mS`), if available.
     - The maintainer's stack test (comment in `mios32_config.h`): store a
       preset pattern in the Event → Presets page. A too-small stack ends in
       a hard fault.
     - Synced pattern changes while playing, with MIDI IN recording enabled.
     - Automatic backup (`SEQ_FILE_CreateBackup`) while the edit page is shown.
     - The terminal commands that store files.
  5. Check that the minimum ever free heap stays above ~1 KB with all 256
     MIDI out events in use (a dense song with long notes and echo).
- **Done when:** the measured stack use of every task, plus a margin of
  ~10%, fits into the configured size. No hard fault occurs in the tests
  above, the minimum free heap stays positive, and the result is noted here
  with date, hardware and the measured values. If the measurements show
  that the current sizes are enough, set the status to `rejected` with the
  values and add the infeasible paths as `!func` lines with a comment to
  `ci/ci.cfg`.

---

## SEQ-TODO-2: V4 Lite on STM32F4 uses the small stacks of the STM32F103

- **Status:** done (2027-01-01, V4.099), tested in the emulation and on a
  MBHP_CORE_STM32F4 (without Ethernet: OSC only in the emulation)
- **Affected:** MIDIbox SEQ V4 Lite, all cores
- **Found in the emulator:** two freezes with the old sizes: the uIP task
  (512 bytes) as soon as OSC messages were received, and `TASK_MIDI_Hooks`
  (1200 bytes) with the terminal command `backup`, which took 1900 bytes.
- **Solution:** STM32F4: the stacks of V4+ (2100; `TASK_Period1mS_LowPrio` 1400),
  heap 18 KB. LPC1769/STM32F103: uIP 1000, `TASK_MIDI_Hooks` 1400, heap
  14 KB, the others unchanged. `FILE_CreateTar()` (`modules/file/file.c`)
  works with the static `tmp_buffer`, and all directory levels share one path
  and one `FILINFO`: `backup` takes 1150 bytes now.
- **Cost:** +5 KB RAM on the STM32F4 (63.4 KB free), +1 KB on the LPC1769
  (3.1 KB free) and STM32F103 (7.8 KB free).
- **Measured** (lowest free stack, `ai stack`; OSC, terminal commands incl.
  `backup`, session copy, playing): `TASK_MIDI_Hooks` 248 bytes free with 1400.
- **Measured on hardware** (MBHP_CORE_STM32F4, playing, buttons, `backup` of 266 files
  / 14 MB in about 2 to 3 minutes): `TASK_MIDI_Hooks` 1016 of 2100 bytes free, lowest
  other value 656 of 1400 (`TASK_Period1mS_LowPrio`), heap min. 864 bytes free.
- **Tests:** `virtual/osc` and `virtual/backup` of V4 Lite.
- **Remaining:** the static estimates of LPC1769 and STM32F103 still exceed the
  stacks (accepted, like V4), on the STM32F4 only `TASK_Period1mS_LowPrio` (1860
  vs 1400; 448 bytes were free in the measurement).

---

## SEQ-TODO-3: run disk operations outside of the UI callbacks

- **Status:** rejected (2026-12-31, maintainer): disk operations run in the different tasks
  by intention, e.g. in `TASK_MIDI_Hooks`, to get the fastest response. Don't move them to
  another task; the stacks have to be large enough for them (SEQ-TODO-1/2).
- **Affected:** all variants and cores
- **Background:** `seq_ui_disk.c` runs SD operations and the MIDI file export
  directly in `Button_Handler`/`Encoder_Handler`. Every task that can call
  the UI handlers (hooks, remote, BLM) needs stack for the deepest SD path.
- **Proposal:** the callback only sets a request; an existing task
  executes it, e.g. `TASK_Period1mS_LowPrio`, which already does SD work
  for the backup. Don't create a new task: a new stack costs RAM.
- **Cost:** to be measured; could allow *smaller* stacks for the hooks tasks.
- **How to try:** as for SEQ-TODO-1, plus check that the UI shows progress
  and stays responsive, and that MIDI timing is not disturbed during an export.
- **Done when:** the static worst case of `TASK_Hooks`, `TASK_MIDI_Hooks` and
  `TASK_Period1mS` no longer contains disk paths, all variants build
  (`make test-all`), and the hardware tests pass.

---

## SEQ-TODO-4: freeze when OSC messages are received and sent

- **Status:** done (2026-12-31, V4.099), tested in the emulation, on a MBHP_CORE_LPC17
  with Ethernet and on a MBHP_CORE_STM32F4 with MBHP_ETH module (ENC28J60).
- **Affected:** MIDIbox SEQ V4 and V4+ with Ethernet; the second item without Ethernet, too.
- **Background:** two tasks took two mutexes in opposite order and waited for each other
  endlessly (reproduced in the emulation: frozen after about 10 OSC messages):
  - `TASK_MIDI` holds MIDIOUT and sends via OSC (UIP); the uIP task handled a received
    message with UIP taken, and the MIDI router then took MIDIOUT
  - `TASK_MIDI` holds MIDIOUT and plays to a Bus (MIDIIN); external control and MIDI
    remote took MIDIOUT while MIDIIN was held (order recorded, freeze not reproduced)
- **Change:** order MIDIOUT, UIP, MIDIIN
  - `UIP_TASK_MIDIOUT_BEFORE_UIP 1` for V4 and V4 Lite. `uip_task.c` takes MIDIOUT only if
    a packet is waiting (new `network_device_packet_waiting()`): the ENC28J60 shares J16 with
    the SD card, polling it with MIDIOUT taken would stop the sequencer while a file is written
  - `seq_midi_in.c`: MIDIIN is only taken for the note stacks
  - external pattern and bank changes take MIDIOUT before the critical section (precaution)
- **Drawback:** MIDI OUT waits while a received packet is handled (less than a ms).
- **Test:** `ci/tests/virtual/osc.sh`.
- **Hardware** (MBHP_CORE_LPC17, new firmware only):
  - 200 OSC messages/s for 30 s: 5998 of 6000 forwarded, all terminal commands answered
  - 300 OSC messages/s and 300 USB MIDI events/s to OSC2 for 40 s while playing: 11997 of
    12000 forwarded in each direction, longest gap between two MIDI clocks at USB 19 ms, all
    terminal commands answered, CPU load 28 %, no dropped packets
- **Hardware** (MBHP_CORE_STM32F4 with MBHP_ETH, 2027-01-01): 300 OSC messages/s and 300 USB
  MIDI events/s to OSC2 while playing, with pattern changes, `sdcard` and `system` for 32 s:
  no freeze, all commands answered, delay of OSC to OSC 7.5 ms (max. 30 ms). Longest gap
  between two MIDI clocks at USB (18 ms at 140 BPM): 19 ms with OSC only, 35-37 ms with pattern
  changes, 51 ms with `sdcard`; the same without OSC, so the shared SPI port doesn't matter.
  Lost messages: MIOS32-TODO-11.

---

## SEQ-TODO-5: the SD card mutex is taken in both orders

- **Status:** done (2026-12-31, V4.099), tested in the emulation (MBHP_CORE_STM32F4) and on
  a MBHP_CORE_LPC17
- **Affected:** all variants and cores
- **Background:**
  1. MIDIOUT, then SDCARD: file browser (`TERMINAL_ParseFilebrowser()`),
     `SEQ_MIDPLY_ReadFile()`, song and mixer map changes in `TASK_MIDI`. SDCARD, then MIDIOUT:
     `SEQ_PATTERN_Handler()`, `SEQ_MIDEXP_GenerateFile()`, SysEx dumps (`seq_ui_sysex.c`),
     `SEQ_TASK_Period1S()` (messages while SDCARD is held). Two of them at the same time,
     e.g. an upload with MIOS Studio during an export, can wait for each other endlessly.
  2. mutexes taken in a critical section: `SEQ_PATTERN_Load()` called by
     `SEQ_PATTERN_Handler()` (MIDIOUT), and by external pattern changes while the sequencer
     is stopped (SDCARD). If another task holds the mutex, the core hangs.
- **Reproduced** with the previous firmware (`ci/tests/virtual/sdlocks.sh`), both while a
  session is copied: the sequencer and the terminal stop when it plays with synchronized
  pattern changes; the core hangs when a pattern is changed with a CC while it is stopped.
- **Change:** a common order alone isn't possible: MIDIOUT can't be held while a session is
  copied, but messages are sent meanwhile.
  1. order MIDIOUT, SDCARD for pattern changes, MIDI export and SysEx dumps
  2. a task that holds SDCARD may send without MIDIOUT while the holder of MIDIOUT waits for
     the card (`mios32/tasks.c`). OSC packets are dropped if the uIP task is the one that
     waits (`OSC_SERVER_SEND_BLOCKED`, `osc_server.c`)
  3. patterns aren't loaded in a critical section anymore: J16 and UIP were also taken
     there. MIDIOUT ensures that the sequencer doesn't play partly loaded patterns
  4. the pattern handler only takes the card if a pattern was requested, and tries it again
     later if the card is in use (20 ms at most in the synchronized mode)
  5. terminal command `backup`: no critical section, the MIDIbox isn't blocked meanwhile
- **Results:** both cases of the test pass, no mutex is requested in a critical section.
  Longest gap between two MIDI clocks (17.9 ms at 140 BPM) while patterns are changed,
  previous/new firmware: 57/60 ms (4 patterns at once), 44/46 ms (synchronized). No RAM,
  stack estimates up to 24 bytes lower, flash V4 -1.6 KB, V4 Lite -0.7 KB.
- **Hardware** (MBHP_CORE_LPC17, 1 GB SD card, new firmware only): session copied while 8
  patterns/s were changed with CC#112..115 via USB, while playing with synchronized pattern
  changes and while stopped. No freeze, copy complete (13 s), the last requested patterns were
  selected (stopped). Pattern changes without a copy: longest gap between two MIDI clocks 44 ms.
  During the copy the gaps are up to 286 ms at USB, also without pattern changes: SEQ-TODO-6.
- **Not tested:** the dropped OSC packets, `backup`, MIDI export and SysEx dumps (changed
  because of the code).

---

## SEQ-TODO-6: no MIDI IN, USB, network and buttons while a session is copied

- **Status:** done (2026-12-31, V4.099), tested in the emulation (MBHP_CORE_STM32F4), on
  a MBHP_CORE_LPC17 and on a MBHP_CORE_STM32F4
- **Affected:** all variants and cores (not caused by SEQ-TODO-5, older firmware does the same)
- **Background:** `TASK_Period1mS_LowPrio` (priority 2) copies files while it holds SDCARD.
  If a task with a higher priority waits for a mutex that it holds (e.g. `TASK_MIDI` for
  MIDIOUT during the message "Copy ..."), it inherits the priority. FreeRTOS only restores
  the own priority when **all** mutexes are released, i.e. after the copy. The SD card
  driver waits actively, so the tasks with the same or a lower priority starved:
  `TASK_MIDI_Hooks` (MIDI IN, terminal, sends the USB buffer), `TASK_Hooks`, uIP,
  `TASK_Period1mS`. The sequencer continued to play.
- **Change:** `TASKS_SDCard_Break()` (`mios32/tasks.c`): a task that holds SDCARD with an
  inherited priority sleeps 1 ms after 2 ms. Called after each sector (J16 released) and
  while the card is busy after a write: new optional `MIOS32_SDCARD_BUSY_HOOK` in
  `mios32_sdcard.c`, empty for other applications. A 1 GB card was busy for about 180 ms
  several times in a row; the emulated card is never busy, so the virtual test doesn't
  cover the hook.
  No break if the sequencer waits for the task (it holds MIDIOUT, or the holder of MIDIOUT
  waits for the card).
- **Results** (MBHP_CORE_LPC17, session copied while playing, 8 pattern changes/s via USB):
  longest gap between two MIDI clocks at USB during the copy 286 ms before, below 30 ms
  now. The terminal answers during the copy. Copying takes 14..15 s instead of 13 s.
  Emulation: `ci/tests/virtual/sdlocks.sh`. Flash +176..192 bytes, no RAM.
  MBHP_CORE_STM32F4 with a 4 GB card (new firmware only): copied in 19..20 s while playing
  and while stopped, no gap above 30 ms; the bank 1, mixer and song files of the copy are
  identical to the original.
- **Remaining:** the command `save` itself blocks `TASK_MIDI_Hooks` for about 0.5 s (4 GB
  card: 1.9 s), because it stores the current session first.
  A pattern change via MIDI while the sequencer is **stopped** waits until the copy is
  finished, MIDI IN isn't handled meanwhile.

---

## SEQ-TODO-7: quick selection of the track length only offers "1"

- **Status:** done (2027-01-01, V4.099), tested in the emulation (MBHP_CORE_STM32F4)
- **Affected:** sessions created by V4 Lite and opened with V4 or V4+
- **Background:** on the track length page (MENU + GP6) all eight quick selections were `1`
  in the session `DEF_V4L`. Cause: V4 Lite has no such page and didn't initialize
  `ui_quicksel_*[]` (`seq_ui.c`), but `SEQ_FILE_C_Write()` stores them in `MBSEQ_C.V4` of
  each session: `QuickSelLength 1 1 1 1 1 1 1 1`, the same for `QuickSelLoopLength` and
  `QuickSelLoopLoop`.
- **Change:** V4 Lite has the same default values as V4 (`seq_ui_trklen.c`); keep both equal.
- **Results:** `midibox_seq_v4_lite/ci/tests/virtual/boot.sh` reads the file of the new
  session; the check fails with the old source. Flash +24 bytes, no RAM.
- **Remaining:** existing sessions keep the values `1` (also after a save). Correct the lines
  in `MBSEQ_C.V4` manually, see CHANGELOG. They aren't repaired while loading
  (decision of the maintainer, 2027-01-01).

---

## SEQ-TODO-8: `ai lcd` doesn't show whether a drum trigger is set

- **Status:** done (2027-01-01, V4.099), tested in the emulation (all characters) and on a
  MBHP_CORE_STM32F4 (`.`, `*` and `#`)
- **Affected:** V4 and V4+ (V4 Lite has no display)
- **Background:** in the normal edit view the triggers of a drum track are special
  characters (charset `SEQ_LCD_CHARSET_DrumSymbolsBig`). `SEQ_LCD_LineGet()` returned `~`
  for all of them, so set and unset steps looked the same.
- **Change:** for this charset `SEQ_LCD_LineGet()` returns `.` (off), `*` (gate), `o`
  (accent without gate) and `#` (gate and accent). Also used by the step selection with 64
  steps. Other special characters are still `~`, also the medium and small symbols of the
  step selection with 128 and 256 steps (several steps in one character).
- **Results:** `ci/tests/virtual/ai_remote.sh` checks all four characters. Flash +40..48
  bytes, no RAM.

---

## SEQ-TODO-9: a song export nearly fills the stack of TASK_Hooks (LPC17, STM32F103)

- **Status:** rejected (2027-01-01, maintainer): no change necessary. Measured with V4.099, no
  crash seen. Don't work on it; the values are kept for later changes of the export path
- **Affected:** all builds without `MBSEQV4P` (`MIOS32_TASK_HOOKS_STACK_SIZE` 1000). Measured
  on a MBHP_CORE_LPC17; the STM32F103 has the same stack size (not measured)
- **Background:** the MIDI file export runs in the task of the button, normally `TASK_Hooks`.
  Measured with `ai stack` after `ai button gp15` (disk page, MIDI file export), with a
  temporary build: stack of `TASK_Hooks` 1800 bytes, taken from `TASK_Period1mS` (BLM only).

  | Export on the LPC17 | Highest use of `TASK_Hooks` |
  |---|---|
  | song with pattern changes, mixer map to Bus4, echo, humanize, robotize, LFO | 952 |
  | the same, overwrites a file; recording on; group; all groups | not higher (952) |

  So 48 of 1000 bytes are left. The calculated worst case of `ci_memcheck.sh` is 2060 bytes
  (see SEQ-TODO-1, some paths can't happen). Not covered: OSC ports, SD card errors, a real
  button (`ai button` has nearly the same path), recorded events of a bus.
  An overflow isn't detected and can destroy data on the SD card, because the export writes files.
  The heap has no reserve either: 56 of 13312 bytes free once the MIDI out queue is allocated
  (4 KB at once, no further allocations expected). About 0.4 KB RAM is free on the LPC17.
- **Proposal** (no RAM, stack sizes unchanged): smaller stack frames in the export path. Put the
  text buffers, which are only needed for a short time, into own functions (`noinline`):
  `mid_file[]` in `DoMfExport()` (`seq_ui_disk.c`, frame 92 bytes), `str_buffer[]` and
  `buffer[]` in `SEQ_MIDEXP_GenerateFile()` (`seq_midexp.c`, frame 100 bytes). Expected:
  about 70 bytes less (estimated, not tried). Then check `SEQ_FILE_B_PatternRead()` (196 bytes).
- **How to try:** compare the frames with `bin/avstack.pl`, the exported files in the
  emulation before and after (identical), then repeat the measurement above on the LPC17.
  Use a session of its own, and a temporary build with a bigger stack until the result is known.
- **Done when:** the measured use is at most 900 of 1000 bytes, and the exported files are
  identical.

## SEQ-TODO-10: uploaded presets and session files aren't loaded automatically

- **Status:** done (2027-01-02, V4.099), tested in the emulation
  (`ci/tests/virtual/upload.sh`, fails with the old code) and on a MBHP_CORE_STM32F4
  (also while the sequencer plays). Both proposals are implemented. In addition the numbers of the current patterns, song and mixer map are kept when
  `MBSEQ_C.V4` is loaded: their content isn't loaded, so that the current patterns could have been
  stored at the wrong place. Files named `MBSEQ_C.V4` or `MBSEQ_G.V4` in the root directory are
  ignored now, before they loaded the file of the session. Stack: `TASK_MIDI_Hooks` uses 1052 bytes
  (emulation), not more than an upload of `MBSEQ_HW.V4`.
- **Affected:** MIDIbox SEQ V4 and V4 Lite, all cores
- **Background:** after an upload with the MIOS Filebrowser `TERMINAL_BrowserUploadCallback()`
  (`core/seq_terminal.c`) loads some configuration files again. It compares the complete path
  of the file:
  - Presets: `strcasecmp(filename, "/presets/") == 0` together with the check for the extension
    `.V4P` can never be true, so that `/PRESETS/*.V4P` files are never reloaded. The change log
    says "Uploaded changes are immediately taken over".
  - `MBSEQ_C.V4` and `MBSEQ_G.V4` are only recognized in the root directory, but they are
    located in `/SESSIONS/<name>/`. The same for the session bookmarks (`MBSEQ_BM.V4`).
  - `MBSEQ_HW.V4`, `MBSEQ_GC.V4` and the global `MBSEQ_BM.V4` are located in the root directory,
    the comparison matches.
- **Proposal:**
  - Presets: only compare the beginning of the path, e.g. `strncasecmp(filename, "/presets/", 9)`,
    and check before that the name is long enough for the extension.
  - Session files: compare with the path of the current session
    (`SEQ_FILE_SESSION_PATH`, `seq_file_session_name`). Files of other sessions are ignored.
- **Drawback:** loading `MBSEQ_C.V4` also changes settings like the tempo and the MIDI ports
  while the sequencer is running, and replaces changes which haven't been stored. Accepted by
  the maintainer (2027-01-01).
- **Cost:** some bytes of flash (not measured), no RAM.
- **How to try:** edit `/PRESETS/TRKLABEL.V4P` with the MIOS Filebrowser and save it, then check the
  labels in the "Edit Name" page. Change `MBSEQ_G.V4` of the current session in the same way, and
  enter `grooves` in the MIOS Terminal.
- **Done when:** the `AUTOLOAD` message is displayed and the changes are active without a reset,
  files of another session aren't loaded, and `MBSEQ_HW.V4`, `MBSEQ_GC.V4` and `MBSEQ_BM.V4` in
  the root directory are still loaded.

---

## SEQ-TODO-11: CV note channels 10..15 use overlapping CV and gate pairs

- **Status:** done (2027-01-02, V4.099), tested in the emulation
  (`ci/tests/virtual/manual.sh`, fails with the old code) and on a MBHP_CORE_STM32F4 (notes at all
  channels). The maintainer accepted that existing cabling has to be changed, the change log contains a table.
- **Measured (2027-01-02):** by the maintainer with an oscilloscope, V4+.099 on a MBHP_CORE_STM32F4 with MBHP_AOUT
  (MAX525), gates and clocks at DOUT shift registers:
  - channel 9..12 and 13..15 use the pairs 1/2, 3/4, 5/6, 7/8 with the expected voltages and gates; the
    velocity gate is on with velocity 108 and off with 96 (channel 12)
  - clock outputs: 48 Hz at 120 BPM, ca. 2 ms pulses, no pulses after stop; start/stop follows the sequencer
  - a track at port CV1 with a pattern change every second: pitch and gate without errors. The same patterns at
    USB1: 85 notes with 40 pattern changes, distance 498..502 ms, no note missing or hanging
  - not measured: port CV2..CV4, channel 16 (DOUT triggers), other AOUT modules, LPC17, V4 Lite
- **Affected:** V4 and V4+; V4 Lite compiles the same `seq_cv.c`
- **Background:** the comment in `SEQ_CV_SendPackage()` (`core/seq_cv.c`) and the user manual
  describe pin pairs: channel 9..12 = CV OUT 1/2, 3/4, 5/6, 7/8 (note/velocity), channel 13..15 =
  CV OUT 1/2, 3/4, 5/6 (velocity/note). Since commit `80e84180` ("Fix CV channel assignments to
  match docs", 2020-06-21) the channel isn't multiplied by 2 anymore:

  | Channel | Manual and comment | Code |
  |---|---|---|
  | 9 / 13 | 1/2 | 1/2 |
  | 10 / 14 | 3/4 | 2/3 |
  | 11 / 15 | 5/6 | 3/4 |
  | 12 | 7/8 | 4/5 |

  The gates have the same offset. Two tracks at neighbouring channels (e.g. 9 and 10) overwrite
  each other.
- **Proposal:** `((package.chn & 3) << 1)` again in the four lines of both branches. Keep the other
  part of the commit (the velocity gate is cleared if the velocity isn't above 100). Correct the
  comment of the gates at the top of the function.
- **Drawback:** setups which have been wired for the current assignment have to be changed.
- **Cost:** some bytes of flash (not measured), no RAM.
- **How to try:** play notes at channel 9..15 of port CV1 and check the CV and gate outputs.
- **Done when:** each channel uses the pair of the manual, channel 1..8 and 16 are unchanged.

---

## SEQ-TODO-12: the groove page shows the sync mode inverted

- **Status:** done (2027-01-02, V4.099), tested in the emulation
  (`ci/tests/virtual/manual.sh`, fails with the old code) and on a MBHP_CORE_STM32F4.
- **Affected:** V4 and V4+ (V4 Lite has no such page)
- **Background:** the page shows `RefS` if `sync_to_track` is set, otherwise `Trk.`
  (`LCD_Handler()` in `core/seq_ui_trkgrv.c`). `core/seq_core.c` does the opposite: with
  `sync_to_track` the groove follows the step of the track (`t->step`), otherwise the global
  reference step (`seq_core_state.ref_step`).
- **Proposal:** swap the two strings in the page. Don't change `seq_core.c`: stored patterns
  would sound different.
- **Drawback:** the display changes for existing patterns, the sound doesn't.
- **Cost:** none.
- **How to try:** track with length 15 and a shuffle groove, compare both settings.
- **Done when:** with `Trk.` the groove follows the steps of the track, with `RefS` the
  reference step.

---

## SEQ-TODO-13: echo delay "Rnd2" can't be selected

- **Status:** done (2027-01-02, V4.099), tested in the emulation
  (`ci/tests/virtual/manual.sh`, fails with the old code) and on a MBHP_CORE_STM32F4. The
  limit is derived from `SEQ_CORE_NUM_ECHO_DELAY_VALUES` (`seq_core.h`).
- **Affected:** V4 and V4+ (V4 Lite has no such page)
- **Background:** `delay_value_map[]` (`core/seq_core.c`) has 23 entries, the last one (22) is
  `Rnd2`. The Echo page limits the value to 0..21 (`ITEM_DELAY` in `core/seq_ui_fx_echo.c`), so that
  the list ends with `Rnd1`.
- **Proposal:** upper limit 22, better derived from the number of entries.
- **Drawback:** none known.
- **Cost:** none.
- **How to try:** turn the encoder of the delay up to the end.
- **Done when:** `Rnd2` can be selected, and is still selected after the pattern has been stored and
  loaded again.

---

## SEQ-TODO-14: two drum partitionings need more trigger memory than available

- **Status:** done (2027-01-02, V4.099): the maintainer decided to remove both entries. Tested in the
  emulation (`ci/tests/virtual/partitions.sh`, fails with the old code) and on a
  MBHP_CORE_STM32F4 (drum configurations). Stored patterns aren't affected: the number of a configuration isn't stored, and a track never had one of these
  partitionings.
- **Affected:** V4 and V4+ (V4 Lite has no such page)
- **Background:** `layer_config[]` (`core/seq_ui_trkevnt.c`) contains two drum configurations with
  16 instruments which need 512 bytes for the triggers, `SEQ_TRG_MAX_BYTES` is 256:
  - 4 parameter layers with 16 steps, 2 trigger layers with 128 steps: 16 * 2 * 128/8 = 512
  - 4 parameter layers with 16 steps, 1 trigger layer with 256 steps: 16 * 1 * 256/8 = 512

  `SEQ_TRG_TrackInit()` rejects them with -1, but `CopyPreset()` ignores the result. The parameter
  layers are already changed then, while the trigger layers keep the partitioning and the content
  of the previous configuration. The manual doesn't list these two configurations.
- **Proposal:** remove both entries from `layer_config[]`. Alternative: replace them by
  configurations which fit, e.g. 1 trigger layer with 128 steps (256 bytes).
  In addition `CopyPreset()` could check the sizes before anything is changed.
- **Drawback:** the configurations disappear from the menu. More trigger memory would need
  additional RAM for each track and is no option for the STM32F1 and LPC17.
- **Cost:** saves some bytes of flash.
- **How to try:** select each drum configuration in the event page, initialize the track, and set
  triggers for the first and the last instrument.
- **Done when:** the selected partitioning is active for all offered configurations.

---

## SEQ-TODO-15: song mode plays the first step from the old pattern at fast tempos

- **Status:** done (2027-01-02, V4.099), tested in the emulation (`ci/tests/virtual/songswitch.sh`,
  fails with the old code) and on a MBHP_CORE_STM32F4: no wrong first step at 100 to 300 BPM
  (2 changed groups) and at 120 to 300 BPM (4 changed groups).
- **Affected:** V4 and V4+, song mode only (V4 Lite has no song mode). STM32F103 and LPC1769 use the same
  code, not measured.
- **Background:** the song position changes at tick `96 - pre_ticks` of the last step (50 ms before
  the measure). `SEQ_SONG_NextPos()` only requests the patterns: `SEQ_PATTERN_Change()` sets `REQ`
  and `bpm_tick_prefetch_req` (= first tick of the new measure). The patterns are loaded by
  `SEQ_PATTERN_Handler()` in the task `Period1mS`. With the next BPM tick `SEQ_CORE_Handler()` generates all
  ticks up to and **including** the first tick of the new measure. If `Period1mS` hasn't taken MIDIOUT by
  then, the first step is generated from the old pattern, all following steps from the new one.
  A tick is shorter than 1 ms above 156 BPM (384 ppqn).
- **Measured before the fix** (V4.099, session with two patterns, 2 groups changed with each measure; notes at USB):

  | BPM | 100 | 120 | 140 | 160 | 180 | 200 | 240 | 300 |
  |---|---|---|---|---|---|---|---|---|
  | pattern changes | 4 | 17 | 26 | 23 | 34 | 29 | 12 | 15 |
  | first step from the old pattern | 0 | 0 | 0 | 2 | 0 | 8 | 6 | 13 |

  Always exactly the first step, and always in both groups. The errors come in series, because they
  depend on the phase between the BPM timer and the 1 ms task. Loading 2 groups takes 30 to 31 ms
  (`set seq_pattern_log_load_time on`).
- **Solution** (`SEQ_CORE_Handler()`): in song mode the requested patterns are loaded at the next tick,
  before the prefetch starts. The run in which the song position changes is ended first
  (`again = 0`): the MIDI task has a higher priority than the hooks, so nothing else runs while it
  loads. Loading directly after `SEQ_SONG_NextPos()` was tried and rejected: at 300 BPM (margin = one
  step) step 16 was played 35 ms (2 groups) to 65 ms (4 groups) late. The call in `Period1mS`
  remains for requests of the user interface, and if the SD card is in use.
- **Cost:** 16 bytes of flash, no RAM, stack estimate unchanged.
- **Known limitations** (measured at USB, STM32F4):
  - if all 4 groups change, loading takes about 65 ms, more than the margin of 50 ms: the first step is
    played 12 to 17 ms late, at all tempos. This was the same before the fix. 2 groups (30 ms): not late
    (solved by SEQ-TODO-16)
  - 300 BPM: with about 1 of 16 pattern changes, step 16 is still sent late at USB (not seen at 280 BPM).
    The USB buffer is sent by `TASK_MIDI_Hooks`, which doesn't always get its turn within the 1 ms
  - not changed: synchronized pattern changes without song load directly in the tick, so the
    late step 16 has to be expected there at about 300 BPM, too (from the code, not measured)
- **How to try:** session with the patterns A1 and A2 (different notes on each step), song: pos. 1 = A1,
  pos. 2 = A2, pos. 3 = jump to pos. 1, 240 BPM; record the notes at USB.
- **Done when:** no wrong first step at 100 to 300 BPM on the hardware, and a virtual test at 240 BPM
  passes which fails with the old code.

---

## SEQ-TODO-16: first step is late if the patterns of all 4 groups change

- **Status:** done (2027-01-02, V4.099), on a MBHP_CORE_STM32F4 with one SD card: with 4 groups the
  first step isn't late anymore at 120 to 300 BPM (like with 2 groups: 0.4 to 2.5 ms early).
  Storing and copying a session and playing the copy work. Also on a MBHP_CORE_LPC17 with another SD
  card: 4 groups take ca. 26 ms, first step 1 to 3 ms early at 120 to 300 BPM, none of 39 changes wrong or late
  (the old driver wasn't measured there). MIDIbox NG reads and writes files with the new driver there.
- **Affected:** V4 and V4+, song mode (measured). Pattern changes of 4 groups without song use the same
  margin and the same load function, so the same is expected there and in V4 Lite (not measured). Also
  MBHP_CORE_LPC17 (see above) and MBHP_CORE_STM32 (not measured).
- **Background:** the patterns are loaded 50 ms before the measure
  (`seq_core_pattern_switch_margin_ms`). Loading 4 groups takes about 60 ms, MIDIOUT is taken
  meanwhile. The first step is played 12 to 17 ms late at 120 to 300 BPM.
- **Measured** (4 groups, 48 to 52 sectors of 512 bytes, one SD card):

  | [ms] | total | command | waiting for the card | data transfer | rest |
  |---|---|---|---|---|---|
  | today: each sector with its own command (CMD17) | 61 to 63 | 0.7 | 32.5 | 20 to 22 | 7 |
  | trial: read multiple blocks (CMD18/CMD12) | 32 to 33 | 0.1 to 0.2 | 3 to 5 | 20 to 22 | 5 to 7 |

  The card needs about 0.63 ms until it sends the first byte of a sector; the sectors of a pattern
  follow each other, so this is only needed once per group with CMD18. Both variants were alternated
  in the same firmware, the checksums of the data were identical.
- **Solution:** `MIOS32_SDCARD_ReadStreamBegin()` and `MIOS32_SDCARD_ReadStreamEnd()`
  (`mios32/common/mios32_sdcard.c`). In between, `MIOS32_SDCARD_SectorRead()` uses CMD18 and continues
  with the next block as long as the sectors follow each other; each other command stops the
  transfer first (CMD12). If this fails, the sectors are read with CMD17 as before (checked in the
  emulation with a card that rejects CMD18). Used by `SEQ_FILE_B_PatternRead()` only, and not if tracks are
  remixed: the debug messages there could take other mutexes while J16 is held.
- **Drawback:** the SPI port (mutex J16) is taken for the whole group (ca. 8 ms) instead of one sector
  (ca. 1.2 ms): an ENC28J60 at the same port has to wait meanwhile. The gain depends on the SD card.
- **Cost:** about 350 bytes of flash and 8 bytes of RAM for SEQ V4 (agreed), stack estimate unchanged.
- **Tests:** `virtual/session`, `virtual/songswitch` (FAT sectors are read in between there). The emulated SD
  card had to be corrected (`etc/renode/MIOS32_SDCard.cs`): the virtual DMA doesn't send 0xff
  while a sector is received, and the card took these bytes as commands.
  Two other tests failed after the change, but also with the old driver and 8 unused bytes of RAM: they
  depended on the exact timing of the emulation. `virtual/notes` of MIDIbox NG: a byte received at IN1 gets
  lost if a byte is sent to OUT1 at the same moment (only in Renode, see `etc/renode/README.md`), everything
  is sent to OUT2 now. `virtual/osc` of V4 Lite: measured while the first session was still being created.
- **Not chosen:** a larger margin (70 ms): only helps up to about 210 BPM (a step is shorter above), and
  MIDIOUT would still be blocked for 60 ms. A faster SPI clock: depends on the wiring of the module.
- **How to try:** song which changes the patterns of all 4 groups with each measure,
  `set seq_pattern_log_load_time on`, 120 BPM; record the notes at USB with time stamps.
- **Done when:** the first step is no more than 3 ms late on the hardware with 4 groups at 120 to 300 BPM,
  all virtual tests pass, and reading, writing and session backup work with the SD card.
