# MIDIbox SEQ V4 Lite - Review

A compact MIDI step sequencer of the MIDIbox platform without LCD: 2 sequences of 8 tracks, played and recorded with 16 GP buttons and LEDs, built from the MIDIbox SEQ V4 core for the LPC1769, STM32F103 and STM32F407 core modules.

Measured 2027-01-02, commit `76cdc125` + uncommitted changes (`make gen_review`) · ⚠️ AI part 2027-01-01, commit `f2e66b5f`: **1 newer commit(s), may be outdated** (`make gen_review_all`)

## Checklist

| Result | Test | Checks | Note |
|---|---|---|---|
| ✅ passed | `compile/memcheck` | builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate | 10s |
| ✅ passed | `compile/static_check` | each compiler warning of the make output against the baseline; new warnings fail | 7s, 3 of 3 checks ok |
| ✅ passed | `virtual/boot` | virtual prototype (Renode): boot, button/LED matrix, terminal command, SD card auto-format, steps set with GP buttons, PLAY, MIDI clock and notes | 39s, 14 of 14 checks ok |
| ✅ passed | `virtual/osc` | virtual prototype: OSC and MIDI received while the sequencer sends OSC and MIDI, order of the locks | 24s, 6 of 6 checks ok |
| ✅ passed | `virtual/backup` | virtual prototype: terminal command backup, stack use | 31s, 3 of 3 checks ok |
| ✅ passed | `device/boot` | physical device (MIOS Studio): upload, boot message, terminal command | 20s, 7 of 7 checks ok |
| ✅ passed | `virtual/ai_remote` | - | additional test, 25s, 9 of 9 checks ok |

6 expected · 7 passed · 0 failed · 0 not run · cores: STM32F407, LPC1769, STM32F103

<details><summary>Output of <code>compile/memcheck</code>: passed</summary>

```text
Building midibox_seq_v4_lite      for MBHP_CORE_STM32F4  ... ok
Building midibox_seq_v4_lite      for MBHP_CORE_LPC17    ... ok
Building midibox_seq_v4_lite      for MBHP_CORE_STM32    ... ok

Toolchain: arm-none-eabi-gcc (Arm GNU Toolchain 12.3.Rel1 (Build arm-12.35)) 12.3.1 20230626

Application              Core                    Flash used     free        RAM used     free     RAM2 used  dFlash    dRAM  warnings
--------------------------------------------------------------------------------------------------------------------------------------
midibox_seq_v4_lite      MBHP_CORE_STM32F4   334.1K/1024.0K   689.9K    64.6K/128.0K    63.4K    0.0K/64.0K       0       0     57/57
midibox_seq_v4_lite      MBHP_CORE_LPC17      267.2K/512.0K   244.8K     28.9K/32.0K     3.1K   31.6K/32.0K       0       0     16/16
midibox_seq_v4_lite      MBHP_CORE_STM32      273.4K/512.0K   238.6K     56.2K/64.0K     7.8K             -       0       0     15/15

(warnings: compiler warnings now/baseline, '!' = more than in the baseline)

Task stacks (static worst-case estimate of avstack.pl, +64 bytes for the context switch):
Application              Core               Task                       est.   size   use  worst-case path
midibox_seq_v4_lite      MBHP_CORE_STM32F4  TASK_Hooks                 1540   2100   73%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>SEQ_UI_Button_GP>...
midibox_seq_v4_lite      MBHP_CORE_STM32F4  TASK_MIDI_Hooks            1980   2100   94%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>BLM_SCALAR_MASTER_MIDI_Receive>...  <-- WARNING
midibox_seq_v4_lite      MBHP_CORE_STM32F4  UIP_TASK_Handler           1056   2100   50%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...
midibox_seq_v4_lite      MBHP_CORE_STM32F4  TASK_MIDI                  1752   2100   83%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_CORE_SongPos.isra.0>SEQ_SONG_Reset>...
midibox_seq_v4_lite      MBHP_CORE_STM32F4  TASK_Period1mS             1676   2100   79%  SEQ_TASK_Period1mS>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>SEQ_MIXER_Send>...
midibox_seq_v4_lite      MBHP_CORE_STM32F4  TASK_Period1mS_LowPrio     1876   1400  134%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_FILE_LoadAllFiles>SEQ_FILE_HW_Load>...  <-- WARNING
midibox_seq_v4_lite      MBHP_CORE_LPC17    TASK_Hooks                 1484   1000  148%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>SEQ_UI_Button_GP>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_LPC17    TASK_MIDI_Hooks            1924   1400  137%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>BLM_SCALAR_MASTER_MIDI_Receive>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_LPC17    UIP_TASK_Handler            956   1000   95%  network_device_check>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>MIOS32_MIDI_SendDebugStringBody>...  <-- WARNING
midibox_seq_v4_lite      MBHP_CORE_LPC17    TASK_MIDI                  1696   1400  121%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_CORE_SongPos.isra.0>SEQ_SONG_Reset>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_LPC17    TASK_Period1mS             1620   1400  115%  SEQ_TASK_Period1mS>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>SEQ_MIXER_Send>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_LPC17    TASK_Period1mS_LowPrio     1820   1400  130%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_FILE_LoadAllFiles>SEQ_FILE_HW_Load>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    TASK_Hooks                 1540   1000  154%  MIOS32_DIN_Handler>APP_DIN_NotifyToggle>SEQ_UI_Button_Handler>SEQ_UI_Button_GP>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    TASK_MIDI_Hooks            1980   1400  141%  MIOS32_MIDI_Receive_Handler>MIOS32_MIDI_ReceivePackage>APP_MIDI_NotifyPackage>BLM_SCALAR_MASTER_MIDI_Receive>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    UIP_TASK_Handler           1056   1000  105%  network_device_read>MIOS32_ENC28J60_PackageReceive>MIOS32_MIDI_SendDebugMessage>MIOS32_MIDI_SendDebugString>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    TASK_MIDI                  1752   1400  125%  SEQ_TASK_MIDI>SEQ_CORE_Handler>SEQ_CORE_SongPos.isra.0>SEQ_SONG_Reset>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    TASK_Period1mS             1676   1400  119%  SEQ_TASK_Period1mS>SEQ_PATTERN_Handler>SEQ_MIXER_SendAllByChannel>SEQ_MIXER_Send>...  (accepted worst case)
midibox_seq_v4_lite      MBHP_CORE_STM32    TASK_Period1mS_LowPrio     1876   1400  134%  SEQ_TASK_Period1S>SEQ_FILE_CreateBackup>SEQ_FILE_LoadAllFiles>SEQ_FILE_HW_Load>...  (accepted worst case)

OK: no flash/RAM growth and no new compiler warnings compared to the baseline (missing baselines are reported as 'new')
```

</details>

<details><summary>Output of <code>compile/static_check</code>: passed</summary>

```text
Building midibox_seq_v4_lite      for MBHP_CORE_STM32F4  ... ok (32 warnings)
Building midibox_seq_v4_lite      for MBHP_CORE_LPC17    ... ok (11 warnings)
Building midibox_seq_v4_lite      for MBHP_CORE_STM32    ... ok (10 warnings)

Warnings in the make output, compared with ci/static_check_baseline.txt:
  ok      MBHP_CORE_STM32F4: no new warnings (32, 4 of them in apps/sequencers/midibox_seq_v4_lite)
  ok      MBHP_CORE_LPC17: no new warnings (11, 1 of them in apps/sequencers/midibox_seq_v4_lite)
  ok      MBHP_CORE_STM32: no new warnings (10, 1 of them in apps/sequencers/midibox_seq_v4_lite)

OK: no new compiler warnings
```

</details>

<details><summary>Output of <code>virtual/boot</code>: passed</summary>

```text
  ok      SRIO: 16 SRs scanned (got: 16)
  ok      SRIO: 1000 scans in 1 s (one per ms, expected 990..1010)
LED rows after 4 s:            0x11 0x00 0x00 0x01 0x0A 0x00 0x00 0x06
LED rows after GP1/5/9/13:     0x11 0x00 0x11 0x01 0x0A 0x00 0x88 0x06
LED rows after PLAY:           0x10 0x01 0x11 0x01 0x0D 0x00 0x88 0x06
  ok      GP LEDs off after 4 s (rows 2/6: 0x00 0x00)
  ok      GP1, GP5, GP9, GP13 set 4 steps: their LEDs are on (rows 2/6: 0x11 0x88, expected 0x11 0x88)
  ok      PLAY LED off before PLAY
  ok      PLAY LED on after PLAY
Terminal output of 'help' (50 lines):
  | Welcome to MIDIbox SEQ V4L.092!
  | Following commands are available:
  |   system:         print system info
  |   help:           this page
  ok      terminal: 'help' answers with 'Welcome to MIDIbox SEQ V4L'
  ok      terminal: the help page lists the commands, from 'system' to 'help'
  ok      SD card: initial session created by the auto-format before the buttons are pressed (after 10493 ms, expected < 11000)
  | QuickSelLength 4 8 16 24 32 64 128 256
  | QuickSelLoopLength 4 8 12 16 16 32 32 32
  | QuickSelLoopLoop 1 5 9 13 1 1 17 25
  ok      SD card: the session contains the quick selections of MIDIbox SEQ V4
  ok      PLAY: MIDI Start (FA) is the first byte at MIDI OUT1 (got: fa)
  ok      PLAY: 101 MIDI clocks in 1.8 s (140 BPM, expected 100..103)
Note On events (step:note:velocity): step1:3c:100 step5:3c:100 step9:3c:100 step13:3c:100 step17:3c:100
  ok      16 steps played (last step: 17)
  ok      4 notes in 16 steps: C-3 (3c), velocity 100 on steps 1, 5, 9, 13 (got: step1:3c:100 step5:3c:100 step9:3c:100 step13:3c:100)
```

</details>

<details><summary>Output of <code>virtual/osc</code>: passed</summary>

```text
Locks taken while another one was held (<held> <taken>: count):
  MIDIOUT MIDIIN: 48
  MIDIOUT SDCard: 1
  MIDIOUT UIP: 171
  UIP MIDIIN: 48
  ok      OSC messages received: 302, forwarded to OUT1: 302
  ok      OSC packets sent after this: 60
  ok      the test covers MIDIOUT -> UIP and MIDIOUT -> MIDIIN
  ok      UIP is never held when MIDIOUT is taken
  ok      MIDIIN is never held when MIDIOUT, UIP or SDCard is taken
  ok      terminal still alive: 'help' is answered
```

</details>

<details><summary>Output of <code>virtual/backup</code>: passed</summary>

```text
  ok      backup: [FILE_CreateTar] archived 13 files in 4 directories under /BAK1.TAR (1666560 bytes)
  ok      the terminal still answers after the backup
  ok      stack of TASK_MIDI_Hooks: 1148 bytes used (up to 1200 allowed)
```

</details>

<details><summary>Output of <code>device/boot</code>: passed</summary>

```text
  ok      query: the core at 'MIOS32' answers (board: MBHP_CORE_STM32F4)
Build for MBHP_CORE_STM32F4: <test-output>/device/boot/MBHP_CORE_STM32F4/project.hex (MIDIbox SEQ V4L.092)
  ok      board check: project.hex was built for MBHP_CORE_STM32F4, the device is a MBHP_CORE_STM32F4
  ok      upload of project.hex (exit code 0)
  ok      query after the upload: the core runs 'MIDIbox SEQ V4L.092'
Terminal output of 'help' (50 lines):
  | Welcome to MIDIbox SEQ V4L.092!
  | Following commands are available:
  |   system:         print system info
  |   memory:         print memory allocation info
  |   sdcard:         print SD Card info
  |   sdcard_format:  formats the SD Card (you will be asked for confirmation)
  |   global:         print global configuration
  |   config:         print local session configuration
  |   tracks:         print overview of all tracks
  |   track <track>:  print info about a specific track
  |   ai [help]:      commands for AI assistants and scripts (machine-readable)
  |   mixer:          print current mixer map
  |   song:           print current song info
  |   grooves:        print groove templates
  |   bookmarks:      print bookmarks
  |   router:         print MIDI router info
  |   tpd <string>:   print a scrolled text on the TPD
  |   set router <node> <in-port> <off|channel|all> <out-port> <off|channel|all>: change router setting
  |   set mclk_in  <in-port>  <on|off>: change MIDI IN Clock setting
  |   set mclk_out <out-port> <on|off>: change MIDI OUT Clock setting
  |   set din_testmode <on|off>: change DIN (button/encoder) testmode (current: off)
  |   set blm_port <off|in-port>: change BLM input port (same port is used for output)
  |   set rec_quantisation <1..100>: change record quantisation (default: 10%, current: 10%)
  |   set seq_pattern_log_load_time <on|off>: log pattern load time (current: off)
  |   testaoutpin:    type this command to get further informations about this testmode.
  |   caliaout:       type this command to get further informations about this testmode.
  |   testlcdpin:     type this command to get further informations about this testmode.
  |   network:                          print network info
  |   set dhcp <on|off>:                enables/disables DHCP
  |   set ip <address>:                 changes IP address
  |   set netmask <mask>:               changes netmask
  |   set gateway <address>:            changes gateway address
  |   set osc_remote <con> <address>:   changes OSC Remote Address
  |   set osc_remote_port <con> <port>: changes OSC Remote Port (1024..65535)
  |   set osc_local_port <con> <port>:  changes OSC Local Port (1024..65535)
  |   set osc_mode <con> <mode>:        changes OSC Transfer Mode (0..4)
  |   set udpmon <0..4>:                enables UDP monitor (verbose level: 0)
  |   play or start:  emulates the PLAY button
  |   stop:           emulates the STOP button
  |   store or save:  stores session under the current name on SD Card
  |   restore:        restores complete session from SD Card
  |   saveas <name>:  saves the current session under a new name
  |   new <name>:     creates a new session
  |   delete <name>:  deletes a session
  |   backup:         creates a .tar file of the entire SD card
  |   session:        prints the current session name
  |   sessions:       prints all available sessions
  |   dbg_record:     prints active notes which are recorded
  |   reset:          resets the MIDIbox SEQ (!)
  |   help:           this page
  ok      help: sent (exit code 0)
  ok      help: 'Welcome to MIDIbox SEQ V4L.092!'
  ok      help: 48 commands listed, from 'system' to 'help'
```

</details>

<details><summary>Output of <code>virtual/ai_remote</code>: passed</summary>

```text
  ok      each command is answered: 52 of 52 replies
  ok      the answers show the command (done=1 ai button gp1, done=1 ai enc bpm 10)
  trg A i1 gate 1-16: 1 0 0 0 0 0 0 0 1 0 0 0 0 0 0 1
  #end ok
  ok      gp1, gp9, gp16: steps 1, 9 and 16 are set
  ok      bpm 10: 140 -> 141 BPM (bpm=141.0 preset_bpm=141.0 ramp=0 bpm_mode=auto master=1 preset=14 scale=0 root=keyb name=Major #end ok )
  ok      play: the sequencer runs
  ok      stop: the sequencer is stopped
  task=MIDI_Hooks size=2100 used=1028 free=1072
  task=Hooks size=2100 used=180 free=1920
  task=MIDI size=2100 used=596 free=1504
  task=Period1mS size=2100 used=164 free=1936
  task=Period1mS_LP size=1400 used=920 free=480
  task=uIP size=2100 used=348 free=1752
  heap size=18432 free=864 min_free=864
  #end ok
  ok      stack: 6 tasks with valid values, heap
  ok      wrong parameters are rejected: 6 of 6
  ok      35 button names of hwcfg/*/MBSEQ_HW.V4L are known
```

</details>

## Findings

- ⚠️ Memory nearly full (≥ 90 %): LPC1769: RAM 90 % (3.1 KB free), RAMAHB 99 % (0.4 KB free).
- ⚠️ Stack estimate above the configured size (static worst case): STM32F407 1 of 6 tasks (up to 134 %); LPC1769 5 of 6 tasks (up to 148 %); STM32F103 6 of 6 tasks (up to 154 %). Details: `data/stack_<core>.txt`.
- ℹ️ Compiler warnings: STM32F407 57, LPC1769 16, STM32F103 15.

![Memory consumption](memory.svg)

From the code review (AI, commit `f2e66b5f`):

- Almost all code is shared with MIDIbox SEQ V4 (`../midibox_seq_v4/core`, built with `MBSEQV4L`): a change there affects both applications, so run `make test` in both folders.
- The LPC1769 is the memory limit (the AHB RAM is nearly full, the main RAM has a small reserve); the STM32F407 has plenty of headroom and its 64 KB CCM RAM is unused.
- The STM32F407 uses the task stacks of MIDIbox SEQ V4+ (SEQ-TODO-2); only the estimate of `TASK_Period1mS_LowPrio` exceeds its size there. On the LPC1769 and STM32F103 the stacks are smaller, and estimates above them are accepted.
- Two front panels are supported, the BLM_CHEAPO matrix at J15 and the SRIO matrix (`seq_blm8x8.c`); until `MBSEQ_HW.V4L` is read, `app.c` and `seq_led.c` mirror the pins of SR5..8, so check both cases when changing a pin mapping.
- The virtual tests (Renode, STM32F407 only) cover the SRIO front panel without `MBSEQ_HW.V4L`, the creation of the first session, OSC and `backup`; the J15 panel, USB MIDI, recording, a real Ethernet chip and the other cores are checked by hand.
- The default pattern is empty (tracks in Combined mode without gates); the "all gates enabled" line for track 1 in `SEQ_TRG_Init()` (`seq_trg.c`) is unreachable.

## Architecture overview

![Purpose](ai/purpose.svg)

![Architecture](ai/architecture.svg)

- **Shared core**: `../midibox_seq_v4/core` (hooks in `app.c`, sequencer engine, effects, MIDI, storage, terminal) and `../midibox_seq_v4/mios32/tasks.c`, built with `-DMBSEQV4L`.
- **User interface**: `core/seq_ui.c` (buttons, LEDs, controller mode), `core/seq_ui_pages.c` (17 pages selected by buttons, shown on the 16 GP LEDs), `core/seq_ui_util.c` (copy, paste, clear, undo).
- **Hardware configuration**: defaults in `core/seq_hwcfg.c`, read from `MBSEQ_HW.V4L` by `core/seq_file_hw.c`; examples in `hwcfg/standard_v4l` and `hwcfg/srio_v4l`.
- **Front panel**: BLM_CHEAPO matrix at J15 (`modules/blm_cheapo`) or the SRIO matrix (`../midibox_seq_v4/core/seq_blm8x8.c`); LED mapping in `seq_led.c`.
- **Tracks**: per sequence, tracks 1-3 hold notes (64 steps), track 4 pitch bend, tracks 5-8 CCs (256 steps); see `SEQ_TRG_Init()` and `CHANGELOG.md`.
- **Storage**: SD card via `../midibox_seq_v4/core/seq_file*.c` (sessions, 64 patterns per sequence); USB mass storage via `modules/msd`.
- **Remote control**: terminal (`seq_terminal.c`, `seq_terminal_ai.c`), BLM (`seq_blm.c`, `modules/blm_scalar_master`), OSC over Ethernet (`modules/uip_task_standard`).
- **Configuration**: `mios32/mios32_config.h` (no LCD, 4 USB MIDI ports, up to 23 SRs, task stacks, heap).

| Task | Priority | Job |
|---|---|---|
| `TASK_MIDI` | +4, 1 ms | sequencer engine, MIDI OUT |
| `TASK_Period1mS` | +2 | pattern switch, button matrices |
| `TASK_Period1mS_LowPrio` | +2 | LED update, SD card, deferred save |
| uIP task | +3 | Ethernet, OSC |
| `TASK_Hooks`, `TASK_MIDI_Hooks` | MIOS32 | buttons and encoder; MIDI IN and SysEx |
