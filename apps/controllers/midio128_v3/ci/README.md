# Tests of MIDIO128 V3

Run them before you commit a change:

```
source ../../../source_me_MBHP_CORE_STM32F4   # in bash, from this application folder
make test          # compile tests: MBHP_CORE_STM32F4 and MBHP_CORE_LPC17
make test-all      # also MBHP_CORE_STM32 (STM32F103), e.g. before a release
make test-virtual  # virtual prototype: the firmware in the Renode emulator
MIOS32_TEST_DEVICE=MIDIO128 make test-device   # uploads the firmware to a core module
```

| Level | Test | Checks | Fails when |
|---|---|---|---|
| compile | `tests/compile/memcheck.sh` | Builds the application per core and compares flash, RAM and the number of compiler warnings with `memusage_baseline.txt` | a build fails, flash or RAM grew, or there are new compiler warnings |
| compile | `tests/compile/static_check.sh` | Builds the application per core and compares each compiler warning (file, `-W` option and message) with `static_check_baseline.txt` | a build fails, or a warning isn't in the baseline |
| virtual | `tests/virtual/boot.sh` | Boots the firmware with an empty SD card: boot message and main page on the LCD, button 1 at MIDI OUT1 and DOUT, a received note at DOUT, terminal commands `help` and `sdcard`, default file `DEFAULT.MIO`; no access to the SD card while interrupts are switched off | one of these is missing or wrong |
| virtual | `tests/virtual/osc.sh` | Four runs in Renode (MBHP_CORE_STM32F4) with patched network driver functions. 1: OSC messages are forwarded to MIDI OUT1 and MIDI IN2 to OSC at the same time. 2: the order in which the tasks take the locks SDCARD, MIDIOUT, UIP, MIDIIN, also with the sequencer, the recorder, the terminal command `sdcard` and the UDP monitor. 3: four SysEx strings in a single OSC packet are all answered, also after a long answer and with UDP monitor (stack of the uIP task). 4: the Ethernet chip is never accessed during a command of the SD card (both are connected to J16) | a message is lost, the terminal doesn't answer (freeze), a lock is taken in the wrong order, or both chips at J16 are accessed at the same time |
| virtual | `tests/virtual/matrix.sh` | Two 8x8 scan matrices: keys of matrix 2 are held or played while matrix 1 is played and debounced; the MIDI events at OUT1 | an event is lost, doubled or later than 20 ms, or a contact is handled as normal button |
| virtual | `tests/virtual/debounce.sh` | Bouncing buttons with the default `DebounceCtr` (20) and with `DebounceCtr;0` in `DEFAULT.MIO` | a bouncing button sends more than one Note On and Off, a second button is lost or reported too late, or the value of the file is ignored (before V3.022) |
| virtual | `tests/virtual/recorder.sh` | 480 events of buttons are recorded to a .MID file (started in the menu, stopped with MIDI Stop) and played again with MIDI clock; stack use of all tasks | an event is lost or changed, the next song isn't started, or a task has less than 128 bytes stack left |
| virtual | `tests/virtual/midiout.sh` | The patch is requested via SysEx and MIOS Studio's `ping` is answered at OUT1, while buttons, a matrix and the start and stop of the sequencer send events to the same port | something is sent in the middle of a SysEx message, or an event of the buttons gets lost (before V3.022) |
| virtual | `tests/virtual/ai_remote.sh` | The terminal commands `ai button`, `ai enc`, `ai lcd` and `ai stack`: DIN pins, a matrix button, menu buttons and encoder, recording, wrong parameters | a command has another effect than the real button or encoder, runs in another task, times out, or `ai lcd` differs from the display |
| device | `tests/device/boot.sh` | Uploads the firmware to a core module (board check, the SD card isn't written by the test): boot message, `help`, `sdcard` | the upload fails, or the core doesn't answer |
| device | `tests/device/remote.sh` | Operates the core with `ai button`, `ai enc` and `ai lcd` after the upload (menu buttons and encoder, DIN pins), then checks the free stack of all tasks and the free heap with `ai stack`, and that the SD card contains the same files as before. Writes nothing to the SD card. | a command isn't answered or times out, the display shows another page, less than 128 bytes of a stack are free, or files were added or removed. Run `boot.sh` first, it uploads the firmware |

Update the baselines only for an intended change, with
`bin/ci_memcheck.sh --all-cores --update apps/controllers/midio128_v3` and
`bin/ci_static_check.sh --all-cores --update apps/controllers/midio128_v3`.
