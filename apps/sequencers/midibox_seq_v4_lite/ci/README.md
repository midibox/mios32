# Tests of MIDIbox SEQ V4 Lite

Run them before you commit a change:

```
source ../../../source_me_MBHP_CORE_STM32F4   # in bash, from this application folder
make test          # compile tests: MBHP_CORE_STM32F4 and MBHP_CORE_LPC17
make test-all      # also MBHP_CORE_STM32 (STM32F103), e.g. before a release
make test-virtual  # virtual prototype: the firmware in the Renode emulator
make test-device   # physical device via MIOS Studio (set MIOS32_TEST_DEVICE)
make upload        # the same: quick upload of a code change to the MIDIbox
```

V4 Lite uses most of the code of `../midibox_seq_v4` and its CI
configuration (`ci.cfg` includes `../midibox_seq_v4/ci/ci.cfg`). See
`../midibox_seq_v4/ci/README.md` for requirements and details, and
`etc/renode/README.md` in the repository root for the virtual prototype.

| Level | Test | Checks | Fails when |
|---|---|---|---|
| compile | `tests/compile/memcheck.sh` | Builds the application per core and compares flash, RAM and the number of compiler warnings with `memusage_baseline.txt`; prints the static task stack estimates | a build fails, flash or RAM grew, or there are new compiler warnings |
| compile | `tests/compile/static_check.sh` | Builds the application per core and compares each compiler warning of the make output (file, `-W` option and message, without the line number) with `static_check_baseline.txt` | a build fails, or a warning isn't in the baseline (also if another one is gone, so the number stays the same) |
| virtual | `tests/virtual/boot.sh` | Boots the MBHP_CORE_STM32F4 firmware in Renode with an empty FAT16 SD card: SRIO scan (16 SRs, 1 per ms), the 8x8 button/LED matrix (DOUT SR1 rows, DIN SR1 buttons, DOUT SR2 LEDs), the terminal command `help` (debug SysEx at MIDI IN1) prints the help page at MIDI OUT1, the auto-format of the empty SD card (session DEF_V4L, done in about 9.4 s; the UI doesn't react meanwhile, so the buttons are pressed at 14 s; the session contains the quick selections of MIDIbox SEQ V4), GP1/5/9/13 set 4 steps of the empty default pattern (GP LEDs), PLAY lights its LED and sends MIDI Start and MIDI clock (140 BPM) at MIDI OUT1, 16 steps play 4 notes (C-3 on steps 1, 5, 9, 13; taken from `SEQ_MIDI_OUT_Send()`) | the LEDs, the terminal answer or the MIDI output differ, the session isn't created, or the firmware hangs |
| virtual | `tests/virtual/ai_remote.sh` | Terminal commands for the remote control of tests (`ai button`, `ai enc`, `ai stack`): GP buttons set steps, PLAY/STOP, tempo; all button names of the files in `hwcfg/` are known; wrong parameters are rejected | a command isn't answered, or has another effect than the button or encoder |
| virtual | `tests/virtual/osc.sh` | The test of `../midibox_seq_v4` (sourced): receives OSC messages and MIDI events while the sequencer sends OSC and MIDI events; the order of the locks | the firmware freezes (e.g. stack of the uIP task too small), messages are lost, or a lock is taken in the wrong order |
| virtual | `tests/virtual/backup.sh` | The terminal command `backup` archives the SD card; stack use of `TASK_MIDI_Hooks` | no archive, the terminal doesn't answer anymore, or more than 1200 bytes of stack are used (1400 are configured for MBHP_CORE_LPC17 and MBHP_CORE_STM32) |
| device | `tests/device/boot.sh` | The device test of `../midibox_seq_v4` (sourced): query, board check, upload of `project.hex` with MIOS Studio (batch mode), boot message, help page of the terminal command `help` | the core doesn't answer, the upload fails, the core runs another firmware, or the help page is missing |

The device test replaces the firmware of the connected MIDIbox by the build
of the working copy, e.g. with `MIOS32_TEST_DEVICE="<part of the MIDI port
name>" make upload`, also if the MIDIbox runs another application (e.g.
MIDIbox SEQ V4 on the same core); only the board must match. Details:
`../midibox_seq_v4/ci/README.md`.

Update the baseline only for an intended change, with
`bin/ci_memcheck.sh --all-cores --update apps/sequencers/midibox_seq_v4_lite`
(from the repository root), and give the reason in the commit message.
The same applies to `static_check_baseline.txt` (the accepted compiler
warnings), updated with
`bin/ci_static_check.sh --all-cores --update apps/sequencers/midibox_seq_v4_lite`.
