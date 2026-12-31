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

- **Status:** open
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

- **Status:** open (first clarify whether V4 Lite on the STM32F4 is used)
- **Affected:** MIDIbox SEQ V4 Lite built for MBHP_CORE_STM32F4
- **Background:** `midibox_seq_v4_lite/mios32/mios32_config.h` has no
  STM32F4 switch. Worst case vs configured: `TASK_Hooks` 1624/1000,
  `TASK_MIDI_Hooks` 2080/1200, `TASK_MIDI` 1828/1400, `TASK_Period1mS`
  1760/1400, `TASK_Period1mS_LowPrio` 1968/1400, uIP 1116/512.
- **Proposal:** an `#if defined(MIOS32_FAMILY_STM32F4xx)` block with larger
  stacks (e.g. 1900/2400/2100/2000/2300, uIP 1300) and `MIOS32_HEAP_SIZE`
  13 KB → 18 KB. Measure first (see SEQ-TODO-1, "How to try").
- **Cost:** about +5 KB RAM on the STM32F4 (68.4 KB free).
- **Done when:** as for SEQ-TODO-1.

---

## SEQ-TODO-3: run disk operations outside of the UI callbacks

- **Status:** open (larger change, design to be agreed with the maintainer)
- **Affected:** all variants and cores; the real fix behind SEQ-TODO-1/2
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

- **Status:** done (2026-12-31, V4.099), tested in the emulation only. Not tested on
  hardware with Ethernet.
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

---

## SEQ-TODO-5: the SD card mutex is taken in both orders

- **Status:** done (2026-12-31, V4.099), tested in the emulation only (MBHP_CORE_STM32F4),
  not on hardware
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
- **Not tested:** the dropped OSC packets, `backup`, MIDI export and SysEx dumps (changed
  because of the code), and real SD cards, which are slower when writing.
