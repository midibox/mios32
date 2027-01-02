# Tests of MIDIbox NG

Run them before you commit a change:

```
source ../../../source_me_MBHP_CORE_STM32F4   # from this application folder
make test          # compile tests: MBHP_CORE_STM32F4 and MBHP_CORE_LPC17
make test-all      # also MBHP_CORE_STM32 (STM32F103), e.g. before a release
make test-virtual  # virtual prototype: the firmware in the Renode emulator
```

Requirements: bash, perl, make and the Arm GNU Toolchain 12.3.Rel1
(`arm-none-eabi-*`) in PATH; for `make test-virtual` also python3 and curl
(Renode is installed on the first run, see `etc/renode/README.md` in the
repository root). The builds are done in a temporary folder;
`project.hex` and `project_build/` of this folder are not touched.

## Tests

| Level | Test | Checks | Fails when |
|---|---|---|---|
| compile | `tests/compile/memcheck.sh` | Builds the application per core and compares flash, RAM and the number of compiler warnings with `memusage_baseline.txt`; prints the static task stack estimates | a build fails, flash or RAM grew, or there are new compiler warnings |
| compile | `tests/compile/static_check.sh` | Builds the application per core and compares each compiler warning of the make output with `static_check_baseline.txt` | a build fails, or a warning isn't in the baseline |
| virtual | `tests/virtual/boot.sh` | Boots the MBHP_CORE_STM32F4 firmware in Renode with an empty FAT16 SD card: boot message, default files created on the SD card, terminal commands `help`, `system` and `sdcard` (debug SysEx at MIDI IN1, like MIOS Studio), button 1 of the default configuration (note at MIDI OUT1, LED 1, LCD), a received note switches LED 2; no access to the SD card while interrupts are switched off | the LCD text, the terminal answers, the MIDI output or the LEDs differ, the firmware hangs, or the SD card is accessed with interrupts switched off |
| virtual | `tests/virtual/patch.sh` | Loads the patch `config/TEST.NGC` with labels (`.NGL`) and script (`.NGR`) from the SD card: rotary encoder, toggle button, LED forwarding, a script section started by a button (`SEND`, `DELAY_MS`, `set`), a received CC, the label on the LCD, a single `@` in an LCD text | the patch has errors, the MIDI output, the LEDs or the LCD text differ, or the firmware hangs |
| virtual | `tests/virtual/forward.sh` | Received CCs are forwarded up to 5 times, also through radio groups (`config/forward/DEFAULT.NGC`): order of the MIDI events, forwarded value, `stop_on_match`, stack use of the MIDI task (see NG-TODO-5) | the MIDI output differs, or the task needs more than 1000 bytes of stack |
| virtual | `tests/virtual/files.sh` | Files which are read while another one is open (`config/files/`), with a script that is executed while it is read, like on the LPC17: labels in the `.NGC` file, in a script and while a snapshot is restored, `exec_meta SaveSnapshot`/`LoadSnapshot`, `LOAD`, stack use of the background task (see NG-TODO-7 and 8) | labels, values or MIDI events are missing, a script section is executed more than once, the new patch isn't loaded, or the task needs more than 1800 bytes of stack |
| virtual | `tests/virtual/sections.sh` | Script sections which start other sections (`config/sections/`): order and values, with a delay, `EXIT`, endless scripts, too many sections, a snapshot which starts sections, `LOAD` at the end of a chain with 5 forwards, stack use of all tasks (see NG-TODO-2) | sections are missing, executed in another order or behind `EXIT`, the firmware stops, or a task needs more than 2200 of 2400 bytes of stack |
| virtual | `tests/virtual/values.sh` | Values in scripts (`config/values/`), executed with tokens and like on the LPC17: SysEx variables, `PitchBend` and `NRPN` above 255, a delay above 32767 ms, negative numbers, values which are out of range when the section is executed (see NG-TODO-9) | the MIDI events differ, or a value out of range isn't reported |
| virtual | `tests/virtual/upload.sh` | File upload with the commands of the MIOS Studio file browser (see MIOS32-TODO-5): a missing file is opened during an upload, a file is closed during its upload, a normal upload | an uploaded file isn't on the SD card or has a wrong content, or a failed upload is reported as finished |
| virtual | `tests/virtual/errors.sh` | A script with 10 wrong lines (`config/errors/`), executed with tokens and like on the LPC17: wrong commands, a wrong `IF` and `ELSEIF` condition, commands behind `ELSE` and `ENDIF`; correct lines with variables and with a port number (see NG-TODO-6) | a wrong line isn't reported with its line number, a correct line is reported or not executed, or something between a wrong condition and its `ENDIF` is executed |
| virtual | `tests/virtual/notes.sh` | Two patches (`config/notes/`) load each other by script again and again, while a note is received every 50 ms: all notes are sent to MIDI OUT2 by the router and forwarded by an `EVENT_RECEIVER`, nothing blocks (see NG-TODO-1) |
| virtual | `tests/virtual/locks.sh` | Sends the terminal command `sdcard` while a card with motorfader events and a snapshot (`config/locks/DEFAULT.NGC`) is loaded: loading and terminal continue (lock order MIDIOUT before SDCARD, see NG-TODO-1) | a task takes the mutexes in the opposite order and both block each other, or loading and the command don't overlap any more (then adapt the time in the test) |
| virtual | `tests/virtual/locks_lcd.sh` | Sends terminal commands `lcd` while a script with delays changes 24 elements on the LCD: script and terminal continue (lock order MIDIOUT, LCD, SDCARD, see NG-TODO-3) | a task takes the mutexes in another order and both block each other, or no command is executed while the script runs (then adapt the time in the test) |
| virtual | `tests/virtual/locks_snapshot.sh` | Stores and loads a snapshot with the menu buttons and sends the terminal command `sdcard` while it is stored: the command waits for the SD card (see NG-TODO-4) | the menu accesses the SD card without the SDCARD mutex, the menu messages differ, or storing and the command don't overlap any more (then adapt the time in the test) |
| virtual | `tests/virtual/locks_msd.sh` | Sends the terminal command `msd on` so that it interrupts an access to the SD card (lock of J16, see NG-TODO-11) | the command didn't interrupt the access (nothing was checked), or `sdcard` or `help` isn't answered afterwards |
| virtual | `tests/virtual/menu_redraw.sh` | Opens the menu and loads a patch with the terminal command `load DEFAULT` (`config/locks/DEFAULT.NGC`): the LCD is cleared, the menu is displayed again completely (see NG-TODO-3) | parts of the menu are missing after loading, or the menu remains on the main page |
| virtual | `tests/virtual/sysex_ack.sh` | A script sends SysEx messages again and again, while MIOS Studio's `ping` command is received: the acknowledges of MIOS32 and the messages of the script are sent one after another (see MIOS32-TODO-8) | a SysEx message is mixed with other data, no ping arrives while the script sends (then adapt the time in the test), or the firmware hangs |
| virtual | `tests/virtual/matrix.sh` | Two 8x8 button matrices (`config/matrix/DEFAULT.NGC`): a button of matrix 2 is held while matrix 1 is played, then both are played at the same time | a button is lost, reported later than 20 ms, or handled as a normal button (before V1.038 the matrices behind a debounced one weren't scanned) |
| virtual | `tests/virtual/ai_remote.sh` | The terminal commands `ai button`, `ai enc`, `ai lcd` and `ai stack` (`config/ai_remote/DEFAULT.NGC`): buttons, encoder, matrix, menu, wrong parameters | a command has another effect than the real button or encoder, runs in another task, times out, or `ai lcd` differs from the display |
| virtual | `tests/virtual/params.sh` | Parameters as documented in the user manual (`config/params/`, see NG-TODO-12..18), also after the patch has been stored and loaded again: `ROUTER` with `Off` and `All`, quotes inside labels, `ain_sensor_mode=None`, `Start`, `Stop`, `Cont` and `Clock` sent by buttons, a matrix and a sender, conditions with 4095, `DecSnapshot`, ports of the MIDI clock, tempo and clock mode; a patch with wrong lines | a correct line is rejected, a wrong line isn't reported with its line number, or the MIDI output or the LCD differ |
| device | `tests/device/boot.sh` | Uploads the firmware to a connected core module (set `MIOS32_TEST_DEVICE`, SD card in the slot; replaces the firmware on the device): boot message, terminal commands `help` and `sdcard`, and the core still answers afterwards | the core is another board, the upload fails, or a terminal command isn't answered |
| device | `tests/device/remote.sh` | Operates the core with `ai button`, `ai enc` and `ai lcd` after the upload (menu of the SCS, and a button which has no event in the patch), then checks the free stack of all tasks and the free heap with `ai stack`, and that the SD card contains the same files as before. Writes nothing to the SD card. | a command isn't answered or times out, the display shows another page, less than 128 bytes of a stack are free, or files were added or removed. Run `boot.sh` first, it uploads the firmware |

Not covered: AIN, AINSER, AOUT/CV, motorfaders, keyboards, button and LED
matrices, RGB LEDs, OSC/Ethernet, USB, and everything specific to
the LPC1769 and STM32F103.

## Files

- `ci.cfg`: cores, the tasks and the function-pointer calls for the stack
  estimate, the tests the review expects
- `config/TEST.*`: the patch of `tests/virtual/patch.sh`
- `config/forward/DEFAULT.NGC`: the configuration of `tests/virtual/forward.sh`
- `config/matrix/DEFAULT.NGC`: the configuration of `tests/virtual/matrix.sh`
- `config/ai_remote/DEFAULT.NGC`: the configuration of `tests/virtual/ai_remote.sh`
- `config/files/`: the two patches of `tests/virtual/files.sh`
- `config/errors/`: the patch of `tests/virtual/errors.sh`
- `config/sections/`: the two patches of `tests/virtual/sections.sh`
- `config/values/`: the patch of `tests/virtual/values.sh`
- `config/params/`: the two patches of `tests/virtual/params.sh`
- `config/notes/`: the two patches of `tests/virtual/notes.sh`
- `config/locks/DEFAULT.NGC`: the configuration of `tests/virtual/locks.sh`,
  `locks_snapshot.sh` and `menu_redraw.sh`
- `memusage_baseline.txt`: values of the last agreed state. Update it only
  for an intended change, with
  `bin/ci_memcheck.sh --all-cores --update apps/controllers/midibox_ng_v1`
  (from the repository root), and give the reason in the commit message.
- `static_check_baseline.txt`: the accepted compiler warnings. Fix a new
  warning; accept it only for a good reason, with
  `bin/ci_static_check.sh --all-cores --update apps/controllers/midibox_ng_v1`,
  and give the reason in the commit message.

How the tests work and how to add one: `bin/ci_run_tests.sh` and the skill
`.claude/skills/app-tests/SKILL.md` in the repository root.
