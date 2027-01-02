---
applyTo: "apps/sequencers/midibox_seq_v4/**,apps/sequencers/midibox_seq_v4_lite/**"
description: "MIDIbox SEQ V4 / V4+ / V4 Lite: architecture, data model, tasks, storage, variants, memory status and known findings"
---

# MIDIbox SEQ V4 knowledge

Application-specific facts. General MIOS32 facts are in `mios32.instructions.md`.

## Variants

| Variant | How it's selected | Notes |
|---|---|---|
| V4 | default on STM32F103 and LPC1769 | full front panel, 2 × 2×40 LCD |
| V4+ | `MBSEQV4P`, defined automatically on STM32F4 in `mios32/mios32_config.h` | bigger task stacks (2100) and heap (20 KB), extended event handling (`SEQ_LAYER_GetEventsPlus`, up to 83 events per step) |
| V4 Lite | separate app `apps/sequencers/midibox_seq_v4_lite`, defines `MBSEQV4L` | reuses most of `../midibox_seq_v4/core` plus its own `seq_ui*.c` and `seq_hwcfg.c`; about 120 `#ifdef MBSEQV4L` in the shared core |
| Emulation | `macos/` (maintained), `ipad/` and `gnustep/` (outdated, e.g. `seq_tpd.c` missing) | same core, Cocoa tasks |

V4 Lite has no LCD. Its buttons and LEDs are an 8x8 matrix (`seq_blm8x8.c`:
rows at DOUT SR1, buttons at DIN SR1, LEDs at DOUT SR2). As long as no
`MBSEQ_HW.V4L` was read, the pins of SR5..8 are mirrored
(`APP_SEQ_BLM8X8_NotifyToggle()`, `SEQ_LED_PinSet()`), e.g. PLAY (SR5 pin 7)
is matrix button 32. Its default pattern is empty: the note tracks start in
Combined mode without gates (live/step recording), the GP buttons toggle the
16th steps of G1T1. The virtual test `ci/tests/virtual/boot.sh` relies on this.
On an empty SD card V4 Lite (only) creates the session DEF_V4L automatically
(`SEQ_TASK_Period1S()` in `core/app.c`, `SEQ_FILE_Format()`); this takes some
seconds, and the buttons don't react meanwhile (Renode: 6.4 s to 9.4 s after
the start). Its virtual test therefore presses the buttons at 11 s.

A new source file must be added to `Makefile` (`THUMB_SOURCE`), to the V4 Lite
`Makefile` if it is shared, and to the macOS Xcode project.

The version is set in `mios32/mios32_config.h` (`MIOS32_LCD_BOOT_MSG_LINE1`).
Changes are documented in `CHANGELOG.md`; its end holds the feature wishlist.
V4 Lite has its own `CHANGELOG.md` and version number (`mios32/mios32_config.h`): always keep the
version equal to V4 (`V4L.099` = `V4.099`), and add each change of the shared core that is relevant
for V4 Lite there as well (not: display pages, song mode, V4+ functions). Never mention V4 Lite in the
changelog of V4: changes which only concern V4 Lite are listed in its own changelog only. A version without relevant
changes gets the line "this version was created to match with the MIDIbox SEQ V4 build, there are no
relevant changes".
The review (`make review`) is in `review/`.

## Runtime structure

`core/app.c` connects the MIOS32 hooks to the `SEQ_*` modules. `mios32/tasks.c`
creates the application tasks and five recursive mutexes (SD card, MIDI IN,
MIDI OUT, LCD, J16):

| Task | Priority | Work |
|---|---|---|
| `TASK_MIDI` → `SEQ_TASK_MIDI` | +4, every 1 ms | holds MIDI OUT mutex; `SEQ_CORE_Handler()`, `SEQ_MIDI_OUT_Handler()`, `SEQ_CV_Update()` |
| `TASK_Period1mS` → `SEQ_TASK_Period1mS` | +2 | pattern switch (not synced), fast LEDs, menu timers, BPM sweep, BLM/BLM8x8 button scan |
| `TASK_Period1mS_LowPrio` | +2, `vTaskDelay` | LCD and LED redraw via page callbacks, TPD, MIDI monitor; every 1000 iterations `SEQ_TASK_Period1S`: SD card detection, session load, deferred format/backup/save-all (`seq_ui_*_req` flags) |
| uIP task (`modules/uip_task_standard`) | +3 | Ethernet/OSC; also started on V4 Lite (uses V4's `tasks.c`). Only this task changes the uIP connections: `UIP_TASK_DHCP_EnableSet()` and `OSC_SERVER_Init()` just leave a request |

Lock order of all tasks: MIDIOUT, UIP, MIDIIN (SEQ-TODO-4). `TASK_MIDI` holds MIDIOUT
when it sends via OSC (UIP) or plays to a Bus (MIDIIN); the uIP task takes MIDIOUT first
if a packet was received (`UIP_TASK_MIDIOUT_BEFORE_UIP`). MIDIIN only protects the note
stacks of `seq_midi_in.c`: never take another mutex while holding it. The test
`ci/tests/virtual/osc.sh` records the order.
Known limitation, accepted by the maintainer (2026-12-31): the MIDI clock isn't sent to OSC
ports. `SEQ_MIDI_ROUTER_SendMIDIClockEvent()` skips them, because `MIOS32_MIDI_CheckAvailable()`
returns 0 for OSC, although the BPM page and `set mclk_out` offer them.

SD card (SEQ-TODO-5): the order is MIDIOUT, SDCARD, e.g. to load patterns, for the MIDI
export and SysEx dumps. A task that uses the card for a long time (session copy, format,
load) holds SDCARD only, since the sequencer needs MIDIOUT; it can still call `DEBUG_MSG`
or send MIDI: if the holder of MIDIOUT waits for the card at this moment,
`TASKS_MUTEX_MIDIOUT_Take()` (`mios32/tasks.c`) lets the task send without the mutex.
Therefore take SDCARD with `MUTEX_SDCARD_TAKE` only, and never in the middle of a MIDI
message. `SEQ_PATTERN_Handler(max_wait_ms)` doesn't wait longer for the card and tries it
again later. To request patterns for several groups at once, hold MIDIOUT (no critical
section). Test: `ci/tests/virtual/sdlocks.sh`.
Long accesses of low priority tasks (SEQ-TODO-6): a task keeps an inherited priority as long
as it holds SDCARD, therefore `TASKS_SDCard_Break()` lets other tasks run each 2 ms.

Plus the MIOS32 `TASK_Hooks` (buttons, encoders) and `TASK_MIDI_Hooks` (MIDI in, SysEx).

Input paths:
- buttons → `APP_DIN_NotifyToggle` → `SEQ_UI_Button_Handler` → page callback
- encoders → `APP_ENC_NotifyChange` → `SEQ_UI_Encoder_Handler` → page callback
- MIDI → `APP_MIDI_NotifyPackage` → BLM scalar master, or remote UI
  (`SEQ_UI_REMOTE_MIDI_Receive`), else router + `SEQ_MIDI_IN_Receive`
  (transposer/arp busses, record, live, page MIDI-in callback)
- MIDI clock bytes go directly to `SEQ_BPM_NotifyMIDIRx` (direct Rx callback)

## Sequencer engine (`core/seq_core.c`)

- 384 ppqn; a 16th note is 96 ticks; MIDI clock every 16 ticks.
- `SEQ_CORE_Handler` handles start/stop/continue/song-position requests from
  `SEQ_BPM` (shared module `modules/sequencer`). It processes all due ticks
  and may prefetch ticks ahead (pattern switch margin, negative port delays).
- `SEQ_CORE_Tick` per track: clock divider → direction and step progression
  (`SEQ_CORE_NextStep`) → `SEQ_LAYER_GetEvents` → effects chain
  **Robotize → Transpose/Arp → Humanize → LFO → Groove → Force-to-Scale → Limit**
  → `SEQ_CORE_ScheduleEvent` (roll, echo, delay, Fx MIDI channels) →
  `SEQ_MIDI_OUT` timestamped queue (256 events).
- Pattern/song changes happen at tick `96 − pre_ticks` of the last step
  (`seq_core_pattern_switch_margin_ms`). In song mode the patterns are loaded with the
  next tick, before it prefetches the first step of the new measure, and not in the same run of the
  handler: loading blocks all tasks with lower priority, also the one which sends the USB buffer
  (test: `virtual/songswitch`).

## Data model

- 4 groups × 4 tracks = 16 tracks; group g owns tracks 4g..4g+3.
- `seq_core_trk[16]`: runtime state. `seq_cc_trk[16]`: track configuration.
- `seq_par_layer_value[16][1024]` (16 KB) and `seq_trg_layer_value[16][256]`
  (4 KB), partitioned per track as steps × layers × instruments
  (e.g. 64 steps × 16 layers or 256 × 4).
- Every track setting is a "CC" `0x00–0x90` (`seq_cc.h`, `SEQ_CC_Set/Get`), used by
  the UI, MIDI remote, SysEx and the bank file format. Robotize CCs
  `0x80–0x90` are **not stored** in bank files.

## UI (`core/seq_ui*.c`, 53 files, about half of all code)

`SEQ_UI_PageSet()` clears all callbacks inside a critical section, then the
page's `*_Init()` installs its button, encoder, LED, LCD, exit, MIDI-in and
delayed-action callbacks. The page table is in `seq_ui_pages.c` (58 entries).
Button and LED wiring is configured at runtime from `MBSEQ_HW.V4`
(`seq_file_hw.c`, examples in `hwcfg/`).

## Storage (`core/seq_file*.c`)

- Session folder `/SESSIONS/<name>/`: `MBSEQ_B1..B4.V4` (pattern banks, 64
  fixed-size slots, about 384 KB each), `_M` (mixer), `_S` (songs), `_G`
  (grooves), `_C` (session config), `_BM` (bookmarks). Outside the session:
  `MBSEQ_GC.V4` (global config), `MBSEQ_HW.V4` (hardware).
- Bank files are opened once at session load; header and `file_t` cursor are
  kept. A pattern read is ReOpen → Seek → read → Close, about 7 ms.
- `SEQ_FILE_B_PatternPeekName` has a one-entry name cache.
- `SEQ_PATTERN_Handler` takes the SD mutex, then reads inside
  `portENTER_CRITICAL()`. In synced mode this happens in `TASK_MIDI`.

## Terminal commands for AI assistants (`ai ...`, since V4.099)

- `core/seq_terminal_ai.c` has three parts: 1. application interface (`AI_*`
  defines), 2. reusable part without any MIDIbox SEQ dependency (help functions,
  `ai button/enc/lcd/stack`), made to be copied into other applications
  (steps: header of the file), 3. commands of MIDIbox SEQ. Keep part 2 free of
  `seq_*` functions, and take over improvements into the copies.
- `SEQ_TERMINAL_AI_Parse()` and the `ai_*` functions in `core/seq_terminal_ai.c`,
  protocol version `AI_PROTOCOL_VERSION` (`ai v1`): machine-readable
  `key=value` lines, every reply ends with `#end ok` or `#end error <reason>`
  (`tools/mios32_terminal --send --end`). Output lines stay below 100
  characters (`APP_SendDebugMessage`); command lines longer than 99
  characters are rejected (`SEQ_TERMINAL_Parse()`, overflow marked by
  `line_ix = STRING_MAX`, no extra RAM).
- `ai set` and `ai cfg` validate everything before they write; writes use the
  same functions as the UI (`SEQ_PAR_Set`, `SEQ_TRG_Set`, `SEQ_CC_Set`,
  `SEQ_LAYER_CopyParLayerPreset` after a layer type change). Not offered:
  event mode, layer partitioning, MIDI port, mute (latched in the UI).
- Layer values: `ai_par_format()`/`ai_par_parse()` convert the values of
  chord1/2, roll, roll2, nth1/2, probability, root and scale into the
  display-like notation (`A/2`, `3D10`, `4x24`, `Pl4`, `75%`, `C#`, `s3`);
  plain numbers stay raw values. A notation that results in the raw value 0
  (off) is rejected. chord3 is limited to `SEQ_CHORD_NumGet(2)-1`:
  `SEQ_CHORD_NoteGet()` doesn't check the chord3 index.
- `ai cfg` keys of the MODE/DIRECTION/DIVIDER pages are in the table
  `ai_cfg_keys[]` (same `ai_fx_key_t` conversion as `ai fx`); `ai cfg`
  writes every key masked (`cc_mask[]`) so flag keys and `step_ticks`/
  `triplets` in one command don't overwrite each other. `semitones=` is
  split like `seq_ui_trktran.c` (octave and semitones -8..7, -104..87).
- `ai fx` is table-driven (`ai_fx_keys[]`: CC, bit mask, conversion kind);
  add a key there, its output and parsing follow. `ai global` sets the tempo
  like the BPM page (`seq_core_bpm_preset_tempo[]` + `SEQ_CORE_BPM_Update()`)
  and the global scale, but never sets `ui_store_file_required` (no SD
  write). The undo buffer covers CCs 0..127: robotize (CCs 0x80+) and the
  globals are not restored by `ai undo`.
- `ai begin`/`ai undo` use the undo buffer of the UTIL page
  (`SEQ_UI_UTIL_UndoUpdate()`, `SEQ_UI_UTIL_UndoTrack()`, which restores the
  CCs regardless of the option `PASTE_CLR_ALL`); not available on LPC17
  (`UNDO_ENABLED 0`) and V4 Lite (undo via SD card files).
- Remote control for tests: `ai button`, `ai enc`, `ai lcd`, `ai stack`
  (documentation: `doc/AI_COMPOSE.md`, section 7). Use them in virtual and
  device tests instead of the MIDI remote key, memory dumps and pin numbers.
  - The request is executed by `SEQ_TERMINAL_AI_Tick()` (`APP_Tick()`,
    `TASK_Hooks`) with `APP_DIN_NotifyToggle()`/`APP_ENC_NotifyChange()`: same
    task, code and stack use as real buttons. The MIDI remote key runs in
    `TASK_MIDI_Hooks` instead.
  - Buttons get a virtual pin (`SEQ_UI_BUTTON_VIRTUAL_PIN` + index in
    `seq_hwcfg_button`); compare pins in the button handlers with
    `IS_BUTTON(<name>)`. A new button also needs an entry in `seq_ui_button_names[]`
    (`seq_ui.c` of V4 and V4 Lite); `ci/tests/virtual/ai_remote.sh` checks the
    names of `hwcfg/`.
  - The terminal waits max. 500 ms for the end of the function: no MIDI is
    received meanwhile. Longer functions answer `done=0`; a MIDI file export
    locks MIDIOUT, all answers come after it (`--timeout`).
- Uploads with the MIOS Filebrowser: `TERMINAL_BrowserUploadCallback()` (`core/seq_terminal.c`)
  loads the changed configuration file again, in `TASK_MIDI_Hooks` with MIDIOUT and SDCARD taken. It
  has to be extended for a new configuration file (`ci/tests/virtual/upload.sh`).
- V4 Lite: `TASK_MIDI_Hooks` has only 1400 bytes on the LPC1769 and STM32F103. The `ai` commands use up to
  1024 (measured in the emulation; floating point adds about 140 bytes on the
  STM32F4). Print long lines from `AI_LINE_BUFFER` instead of a local array, once
  all parameters are parsed (`ai get` left only 24 bytes before).
- The procedure for assistants is the skill `seq-compose` in this app
  folder (`.claude/skills/seq-compose/SKILL.md`). Change it together with
  the protocol, and raise `AI_PROTOCOL_VERSION` on incompatible changes.

## Memory status quo (2026-12-18, V4.098, toolchain 12.3.Rel1)

Exact values: `ci/memusage_baseline.txt` in both app folders. Check with
`make test` in each app folder (tests: `ci/tests`, see `ci/README.md`).

| Build | Flash free | RAM free |
|---|---|---|
| V4, STM32F103 | 101.7 KB | 4.7 KB |
| V4, LPC1769 | 108.3 KB | 0.4 KB main, 1.4 KB AHB |
| V4+, STM32F407 | 550 KB | 55 KB, CCM RAM 64 KB unused |
| V4 Lite, STM32F103 / LPC1769 / STM32F407 | 239 / 245 / 690 KB | 7.8 / 3.1 / 63 KB |

The unused 64 KB of CCM RAM on the STM32F4 is the first choice for V4+-only buffers (no DMA access).

## Known findings (captured, not fixed; decide with the maintainer)

V4+ stacks (also used by V4 Lite on the STM32F4, SEQ-TODO-2):
the calculated worst case fits (SEQ-TODO-1); no large local arrays in functions which are called deep in
the call stack (recording, sequencer core). Don't move disk operations to another task (SEQ-TODO-3, rejected):
they run in the calling task by intention, for the fastest response.

Stack figures are static upper bounds of `ci_memcheck.sh` (`avstack.pl` with
the call edges of `ci/ci.cfg`), judged on MBHP_CORE_STM32F4, the core
with the highest priority. They exceed the configured sizes, partly through paths
that can't occur together; check them with `avstack.pl --path <task>`.
Bytes, configured size in brackets:

| Task | V4+ (F4) | V4+ possible paths (SEQ-TODO-1) | V4 Lite (F4) | V4 Lite without debug output (V4.098) |
|---|---|---|---|---|
| `TASK_Hooks` | 2680 (2100) | 1812 | 1524 (2100) | 1040 |
| `TASK_MIDI_Hooks` | 2828 (2100) | 1960 | 1964 (2100) | 1604 |
| `TASK_MIDI` | 2348 (2100) | 1700 | 1736 (2100) | 1352 |
| `TASK_Period1mS` | 2696 (2100) | 1828 | 1660 (2100) | 1284 |
| `TASK_Period1mS_LowPrio` | 2000 (1400) | 1236 | 1860 (1400) | 1512 |
| uIP task | 1024 (2100) | - | 1040 (2100) | 544 |

("without debug output" = `MIOS32_MIDI_SendDebug*` and `APP_SendDebugMessage`
treated as leaf, +64 for the context switch.) On MBHP_CORE_STM32
(STM32F103) and MBHP_CORE_LPC17 (V4 with 1000/1400 byte stacks, e.g.
`TASK_Hooks` 2188 vs 1000; the LPC1769 is within ±16 bytes of the STM32F103)
the worst case is accepted by the maintainer: few users still use the
STM32F103, and the LPC1769 has only 0.4 KB RAM left.
`avstack.pl` doesn't count recursions: the terminal command `backup`
(`FILE_CreateTar()`, one call per directory level) took 1900 bytes instead of the
estimated value, 1150 since V4.099. Measure such functions with `ai stack`.

- **V4 `TASK_Hooks` (and via remote/BLM buttons `TASK_MIDI_Hooks`,
  `TASK_Period1mS`)**: the disk page runs SD operations and the MIDI file
  export directly in the button/encoder callback (`seq_ui_disk.c`
  `Button_Handler` tail-calls `Encoder_Handler` → `DoMfExport` →
  `SEQ_MIDEXP_GenerateFile`, which runs the sequencer core). Confirm on
  hardware with the terminal `memory` command. The maintainer's own stack
  test (comment in `mios32_config.h`): store a preset pattern in the
  Event → Presets page; a too-small stack ends in a hard fault.
- `SEQ_FILE_CreateBackup` (`TASK_Period1mS_LowPrio`) calls the LCD handler
  of the current page, which can store files itself.
- Paths that are statically possible but likely infeasible, still part of
  the estimates (decide with the maintainer before adding `!func` lines):
  MIDI export → pattern change → mixer → MIDI-IN loopback → recording →
  MIDI out → OSC → `uip_process` → DHCP app call → `OSC_SERVER_InitHandler`.
- `APP_SendDebugMessage` (`app.c`): for format strings over 100 characters,
  an uninitialised buffer is sent; `vsprintf` has no length limit.
- Synced pattern changes do SD reads in the highest-priority task with
  MIDIOUT locked (not in a critical section since V4.099), which can cause MIDI jitter on slow cards.
- `SEQ_PATTERN_PeekPatternsOfGroup()` (new) has no callers yet. It does 8
  uncached SD seeks per call, so cache its bitmask if it's used per redraw.
