# Tests of MIDIbox SEQ V4

Run them before you commit a change:

```
source ../../../source_me_MBHP_CORE_STM32F4   # in bash, from this application folder
make test          # compile tests: MBHP_CORE_STM32F4 (V4+) and MBHP_CORE_LPC17
make test-all      # also MBHP_CORE_STM32 (STM32F103), e.g. before a release
make test-virtual  # virtual prototype: the firmware in the Renode emulator
make test-device   # physical device via MIOS Studio (set MIOS32_TEST_DEVICE)
make upload        # the same: quick upload of a code change to the MIDIbox
```

Requirements: bash, perl, make and the Arm GNU Toolchain 12.3.Rel1
(`arm-none-eabi-*`) in PATH; for `make test-virtual` also python3 and curl
(Renode is installed on the first run, see `etc/renode/README.md` in the
repository root). The builds are done in a temporary folder;
`project.hex` and `project_build/` of this folder are not touched.
A change in `core/` affects MIDIbox SEQ V4 Lite as well: run `make test` in
`../midibox_seq_v4_lite` too.

## Tests

| Level | Test | Checks | Fails when |
|---|---|---|---|
| compile | `tests/compile/memcheck.sh` | Builds the application per core and compares flash, RAM and the number of compiler warnings with `memusage_baseline.txt`; prints the static task stack estimates | a build fails, flash or RAM grew, or there are new compiler warnings |
| compile | `tests/compile/static_check.sh` | Builds the application per core and compares each compiler warning of the make output (file, `-W` option and message, without the line number) with `static_check_baseline.txt` | a build fails, or a warning isn't in the baseline (also if another one is gone, so the number stays the same) |
| compile | `tests/compile/midi_scheduler.sh` | Builds the original MIDI scheduler (`modules/sequencer/seq_midi_out.c`, `seq_bpm.c`) and the event functions of `core/seq_core.c` for the PC/Mac together with `bin/midi_scheduler_test.c` and runs it: sustained notes with port delays, echo, FX channels, shadow out and a full queue, gate lengths, MIDI file player, clocks while the sequencer task is blocked. Locking between the tasks isn't covered. Skipped without a host C compiler (`cc`) | a note hangs or isn't played, an Off event is sent at the wrong time, or clocks are lost |
| virtual | `tests/virtual/boot.sh` | Boots the MBHP_CORE_STM32F4 firmware in Renode with an empty FAT16 SD card: boot message on the LCD, SD card mounted, edit page, the terminal command `help` (debug SysEx at MIDI IN1, like MIOS Studio) prints the help page at MIDI OUT1, the command `network` prints the network info and releases the MIDI OUT mutex (PLAY works after it), PLAY button sends MIDI Start and MIDI clock (140 BPM) at MIDI OUT1, 16 steps of the default pattern play 4 notes (C-3 on steps 1, 5, 9, 13; taken from `SEQ_MIDI_OUT_Send()`, since the track port is USB) | the LCD text, the terminal answer or the MIDI output differ, or the firmware hangs |
| virtual | `tests/virtual/songpos.sh` | Sends MIDI Start, Continue, clock and song position (F2) to MIDI IN1: F2 is ignored in Master mode, Start cancels a pending F2, Continue starts exactly at the song position, with the right position in the measure and without losing clocks; Stop within a clock and Continue doesn't lose ticks; the Start/Continue/Stop events at MIDI OUT1 | the played ticks (`SEQ_CORE_Tick()`), the reference step or the forwarded events differ |
| virtual | `tests/virtual/songmode.sh` | Song position (F2) in song mode: plays 6 songs (loops, jumps, mutes, guide tracks, long measures, jump to another song) from the beginning with an external MIDI clock, then goes to the same positions with F2 and Continue. The songs and the SD card image with patterns of different lengths come from `bin/songmode.py` | song step, loop counters, guide track, mutes, reference steps, patterns or the track steps differ from playback |
| virtual | `tests/virtual/songswitch.sh` | Plays a song which changes the patterns of two groups with each measure at 140, 200, 240 and 300 BPM: all notes of a measure at OUT1, incl. the first step, come from the new pattern |
| virtual | `tests/virtual/clock.sh` | Slave mode: the master sends MIDI Start and clocks at MIDI IN1 without clocks before, then changes the tempo: the ticks are evenly distributed between two clocks, the port delay follows the tempo | the times of the played ticks (`SEQ_CORE_Tick()`) or the port delays (`SEQ_MIDI_OUT_DelaySet()`) differ |
| virtual | `tests/virtual/network.sh` | Changes network settings in the terminal (no Ethernet chip in the emulation): repeated `set dhcp on` uses one UDP connection only, `set dhcp off` releases it and starts the OSC connections, `set ip` and `set osc_remote` take effect | the open connections (`uip_udp_conns`) or the terminal answers differ |
| virtual | `tests/virtual/osc.sh` | Receives OSC messages (each ms) while the sequencer plays to Bus1, and the MIDI router forwards IN1 to OSC1/OSC2 and OSC1 to OUT1 (SEQ-TODO-4). There is no Ethernet chip in the emulation: the functions of the network driver are patched. A second run records the order in which the locks (MIDIOUT, UIP, MIDIIN) are taken | the firmware freezes, received OSC messages aren't forwarded, or a task takes the locks in the wrong order |
| virtual | `tests/virtual/sdlocks.sh` | Changes patterns via MIDI while a session is copied and loaded, once while the sequencer plays with synchronized pattern changes and once while it is stopped (SEQ-TODO-5). Checks that MIDI IN and USB are handled during the copy (SEQ-TODO-6). A third run records whether locks are requested in a critical section | the firmware freezes, the MIDI clock stops, MIDI IN and USB aren't handled, the session isn't copied, or a lock is requested in a critical section |
| virtual | `tests/virtual/ai_remote.sh` | Terminal commands for the remote control of tests (`ai button`, `ai enc`, `ai lcd`, `ai stack`): pages, tracks, steps, tempo, PLAY/STOP and a held MENU button, checked with the content of the display; executed in the same task as real buttons; all button names of the files in `hwcfg/` are known; drum triggers in the display; wrong parameters are rejected | a command isn't answered, or has another effect than the button or encoder |
| virtual | `tests/virtual/hwcfg.sh` | Reads `hwcfg/standard_v4/MBSEQ_HW.V4` from the SD card and operates the front panel at its DIN pins: page buttons, MENU + GP button, TRACK, GROUP, parameter layer, ALL, GP buttons, datawheel and a GP encoder in both directions | the display doesn't show the page, another LED than the one of the page is on, the GP LEDs don't show the steps, or an encoder detent changes a value by more or less than one |
| virtual | `tests/virtual/session.sh` | A session with patterns on the SD card (`bin/session.py`): patterns selected in `MBSEQ_C.V4`, notes at MIDI OUT1 and OUT2, synchronized pattern change while playing, a changed pattern is stored with the save page and read again after the session has been loaded | a note is missing, hangs, or is sent in another step, channel or port, the pattern changes too early or too late, or the stored pattern differs |
| virtual | `tests/virtual/upload.sh` | Uploads configuration files with the protocol of the MIOS Filebrowser (SEQ-TODO-10): `/PRESETS/*.V4P`, `MBSEQ_C.V4`, `MBSEQ_G.V4` and `MBSEQ_BM.V4` of the current session, and the files in the root directory are loaded without a reset; the selected patterns don't change; files of another session are only stored | an uploaded file isn't loaded, a file of another session is loaded, or the patterns change |
| virtual | `tests/virtual/manual.sh` | Functions as documented in the user manual: CV and gate outputs of the channels 1..15 of port CV1 (SEQ-TODO-11), sync mode in the Groove page (SEQ-TODO-12), echo delay `Rnd2` incl. storing and loading the pattern (SEQ-TODO-13) | another output is used, or the page shows something else |
| virtual | `tests/virtual/partitions.sh` | Initialises a track with each configuration of the Event page (SEQ-TODO-14) and compares the partitioning of the parameter and trigger layers with the table `layer_config[]` | a configuration in the menu needs more memory than a track has, or the page still asks for the initialisation |
| device | `tests/device/boot.sh` | Queries the MIDIbox at `MIOS32_TEST_DEVICE`, builds `project.hex` for its core, uploads it with MIOS Studio (batch mode), checks the boot message of the query and the help page of the terminal command `help` | the core doesn't answer, the upload fails, the core runs another firmware, or the help page is missing |
| device | `tests/device/remote.sh` | Operates the core with `ai button`, `ai enc` and `ai lcd` after the upload (pages, tracks, PLAY and STOP), then checks the free stack of all tasks and the free heap with `ai stack`, and that the SD card contains the same files as before. Writes nothing to the SD card. | a command isn't answered or times out, the display shows another page, less than 128 bytes of a stack are free, or files were added or removed. Run `boot.sh` first, it uploads the firmware |

The device test `boot.sh` replaces the firmware of the connected MIDIbox by the build
of the working copy. It needs MIOS Studio (`bin/device_lib.sh` in the
repository root finds it) and is skipped without `MIOS32_TEST_DEVICE`:

```
MIOS32_TEST_DEVICE="MIDIbox SEQ V4+" make test-device
```

`make upload` runs the same test: a quick way to bring a code change onto
the MIDIbox. It stops with a hint if `MIOS32_TEST_DEVICE` isn't set. Tip:
`export MIOS32_TEST_DEVICE="MIDIbox SEQ V4+"` in your shell.

Nothing is uploaded if the device is another board (MBHP_CORE_*). Another
application for the same board is replaced, e.g. MIDIbox SEQ V4 Lite.

The virtual prototype is described in `etc/renode/README.md`, more device
tests are planned in `.github/instructions/mios32.todo.instructions.md`
(MIOS32-TODO-3) in the repository root.

## Files

- `ci.cfg`: cores, the tasks and the function-pointer calls for the stack
  estimate (also used by V4 Lite)
- `memusage_baseline.txt`: values of the last agreed state. Update it only
  for an intended change, with
  `bin/ci_memcheck.sh --all-cores --update apps/sequencers/midibox_seq_v4`
  (from the repository root), and give the reason in the commit message.
- `static_check_baseline.txt`: the accepted compiler warnings (almost all in
  MIOS32 drivers and modules). Fix a new warning; accept it only for a good
  reason, with
  `bin/ci_static_check.sh --all-cores --update apps/sequencers/midibox_seq_v4`,
  and give the reason in the commit message.
- `tests/<level>/`: the tests, `bin/`: helper scripts of these tests

How the tests work and how to add one: `bin/ci_run_tests.sh` and the skill
`.claude/skills/app-tests/SKILL.md` in the repository root.
