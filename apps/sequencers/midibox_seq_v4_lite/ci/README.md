# Tests of MIDIbox SEQ V4 Lite

Run them before you commit a change:

```
source ../../../source_me_MBHP_CORE_STM32F4   # in bash, from this application folder
make test          # compile tests: MBHP_CORE_STM32F4 and MBHP_CORE_LPC17
make test-all      # also MBHP_CORE_STM32 (STM32F103), e.g. before a release
make test-virtual  # virtual prototype: the firmware in the Renode emulator
make test-device   # physical device (no tests yet; set MIOS32_TEST_DEVICE)
```

V4 Lite uses most of the code of `../midibox_seq_v4` and its CI
configuration (`ci.cfg` includes `../midibox_seq_v4/ci/ci.cfg`). See
`../midibox_seq_v4/ci/README.md` for requirements and details, and
`etc/renode/README.md` in the repository root for the virtual prototype.

| Level | Test | Checks | Fails when |
|---|---|---|---|
| compile | `tests/compile/memcheck.sh` | Builds the application per core and compares flash, RAM and the number of compiler warnings with `memusage_baseline.txt`; prints the static task stack estimates | a build fails, flash or RAM grew, or there are new compiler warnings |
| compile | `tests/compile/static_check.sh` | Builds the application per core and compares each compiler warning of the make output (file, `-W` option and message, without the line number) with `static_check_baseline.txt` | a build fails, or a warning isn't in the baseline (also if another one is gone, so the number stays the same) |
| virtual | `tests/virtual/boot.sh` | Boots the MBHP_CORE_STM32F4 firmware in Renode with an empty FAT16 SD card: SRIO scan (16 SRs, 1 per ms), the 8x8 button/LED matrix (DOUT SR1 rows, DIN SR1 buttons, DOUT SR2 LEDs), GP1/5/9/13 set 4 steps of the empty default pattern (GP LEDs), PLAY lights its LED and sends MIDI Start and MIDI clock (140 BPM) at MIDI OUT1, 16 steps play 4 notes (C-3 on steps 1, 5, 9, 13; taken from `SEQ_MIDI_OUT_Send()`) | the LEDs or the MIDI output differ, or the firmware hangs |

Update the baseline only for an intended change, with
`bin/ci_memcheck.sh --all-cores --update apps/sequencers/midibox_seq_v4_lite`
(from the repository root), and give the reason in the commit message.
The same applies to `static_check_baseline.txt` (the accepted compiler
warnings, also make's warning about the `clean` target of the `Makefile`),
updated with
`bin/ci_static_check.sh --all-cores --update apps/sequencers/midibox_seq_v4_lite`.
