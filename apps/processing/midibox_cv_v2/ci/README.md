# Tests of MIDIbox CV V2

Run them before you commit a change:

```
source ../../../source_me_MBHP_CORE_STM32F4   # in bash, from this application folder
make test          # compile tests: MBHP_CORE_STM32F4 and MBHP_CORE_LPC17
make test-all      # also MBHP_CORE_STM32 (STM32F103)
make test-virtual  # virtual prototype: the firmware in the Renode emulator
MIOS32_TEST_DEVICE=MIDIboxCV make test-device   # uploads the firmware to a core module
```

| Level | Test | Checks | Fails when |
|---|---|---|---|
| compile | `tests/compile/memcheck.sh` | Builds the application per core and compares flash, RAM and the number of compiler warnings with `memusage_baseline.txt` | a build fails, flash or RAM grew, or there are new compiler warnings |
| compile | `tests/compile/static_check.sh` | Builds the application per core and compares each compiler warning (file, `-W` option and message) with `static_check_baseline.txt` | a build fails, or a warning isn't in the baseline |
| virtual | `tests/virtual/boot.sh` | Boots the firmware with a SD card on which `DEFAULT.CV2` and bank 4 are missing, and bank 3 is incomplete (it has to be completed): boot message, "Create Files", main page, a received note at the gate output, terminal commands `help` and `sdcard`. Settings changed while the files are created don't get into the new patches, and nothing can be stored meanwhile | one of these is missing or wrong, the sound engine stops while the files are created, or the SD card is accessed in a critical section (before V2.001: no task was executed until all files were written) |
| virtual | `tests/virtual/engine.sh` | Tempo and pulse width of the clock output with three update rates, patches of all 4 banks, MIDI port switches, speed of the LRE encoders, wrong lines in `MBCV_HW.CV2` | the tempo isn't 120 BPM, a patch isn't loaded, or a switch or encoder changes another one (before V2.001) |
| virtual | `tests/virtual/midiout.sh` | The parameters of two channels are requested via NRPN, while encoders are turned and MIOS Studio sends `ping` and `help` | the data of two tasks is mixed, or something is missing (before V2.001) |
| virtual | `tests/virtual/ai_remote.sh` | The terminal commands `ai button`, `ai enc`, `ai lcd` and `ai stack`: functions, button matrix, menu, encoders, wrong parameters | a command has another effect than the real button or encoder, runs in another task, times out, or less than 128 bytes of a stack are free |
| device | `tests/device/boot.sh` | Uploads the firmware to a core module (board check): boot message, `help`, `sdcard`. The application creates `DEFAULT.CV2` and the bank files on the SD card if they don't exist (8 MB) | the upload fails, or the core doesn't answer |
| device | `tests/device/remote.sh` | Operates the core with `ai button`, `ai enc` and `ai lcd`, then checks the free stack of all tasks and the free heap with `ai stack`, and that the SD card contains the same files as before. Stores nothing | a command isn't answered or times out, the display shows another page, or less than 128 bytes of a stack are free. Run `boot.sh` first, it uploads the firmware |

Helpers: `bin/cv_lib.sh` (functions for the virtual tests), `bin/sdcard.py` (SD card image with patch banks).

Update the baselines only for an intended change, with
`bin/ci_memcheck.sh --all-cores --update apps/processing/midibox_cv_v2` and
`bin/ci_static_check.sh --all-cores --update apps/processing/midibox_cv_v2`.
