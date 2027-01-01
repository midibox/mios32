---
name: hw-troubleshooting
description: "Find out why the hardware of a MIDIbox doesn't work as expected (any MIOS32 application and core module): buttons, encoders, pots, LEDs, LED rings or matrices without reaction or with wrong assignment, order of DIN/DOUT modules in the chain, LCD, SD card, MIDI, a core that hangs or doesn't answer. Step by step with MIOS Studio and the MIOS terminal, together with the user who operates the hardware. Not for OSC/Ethernet (skill osc-setup)."
argument-hint: "[what doesn't work, and what is connected]"
---

Find the cause of a hardware problem together with the user. You see only
what the core reports; the user sees and touches the hardware. So most steps
are: you prepare one check, the user does one thing, both compare the results.
MIOS Studio is enough for most steps, the MIOS32 repository isn't required.

Every MIDIbox is built differently. Never assume modules, their order, pin
numbers or a port name from an example, a template or another user: ask or
measure. This includes the wiring: the name of a module doesn't tell how it is
used. Example: a MBHP_DIO_MATRIX module provides DIN and DOUT pins. They can scan a
button or LED matrix, but also be used for buttons and LEDs which are connected to
single pins. Then the DIN and DOUT pins are independent of each other.

## Wording

Talk about **DIN pins** and **DOUT pins**, and name them like the configuration files:
number of the shift register (SR) in the chain, then the pin, e.g. "DIN pin SR 2, D0".
Don't call a pin "register": SR is the chip which provides 8 pins. Use "matrix",
"row", "column" and "select line" only if the user has confirmed that a matrix is scanned.

## Rules

- Change one thing at a time, and keep facts (seen, measured) apart from
  guesses. If a problem disappears without a known reason, say so; don't
  invent a cause.
- Reading (`--query`, `help`, `system`) is fine. Ask before you write files to
  the SD card, save a configuration, switch outputs or play notes: connected
  gear can react.
- Never overwrite a configuration of the user. Use new file names for tests
  (at most 8 characters), after checking that they don't exist, and tell the
  user at the end which files remain on the card.
- Never use `sdcard_format` for troubleshooting.
- Upload a firmware only if the user asked for it: skill `device-upload` (build
  for exactly this board, virtual prototype first).
- Power off before anything is plugged, unplugged or soldered. Only the user
  does this.
- If the core stops answering, stop sending and tell the user at once: which
  command was the last one, and that a reset or power cycle is needed. Don't
  repeat this command before the reason is known.

## 1. Ask for the setup

Ask only for what is missing in the request:

1. Core module and application with version (`--query` shows both)
2. Which modules are connected, to which connectors, and for DIN/DOUT modules
   **in which order** they are chained, seen from the core
3. How the buttons and LEDs are connected: each one to its own DIN/DOUT pin, or as a
   scanned matrix (rows and columns)? Don't conclude this from the name of the module
4. LCD type, SD card, power supply (USB only, or external)
5. What exactly happens, what is expected, and what does work
6. Did it work before? What was changed since then (wiring, configuration,
   firmware)?

## 2. Does the core answer?

The user can type commands into the MIOS Terminal of MIOS Studio, or you run
them in batch mode:

| System | MIOS Studio |
|---|---|
| macOS | `/Applications/MIOS_Studio.app/Contents/MacOS/MIOS_Studio` |
| Linux | `MIOS_Studio` (without display: `xvfb-run MIOS_Studio`) |
| Windows | `start /wait MIOS_Studio.exe` |

```
MIOS_Studio --batch --in="<port>" --out="<port>" --query
MIOS_Studio --batch --in="<port>" --out="<port>" --terminal="help" --wait=2
```

- Always pass `--batch`, otherwise the GUI opens and the command doesn't return.
- `<port>` is a part of the MIDI port name; each call lists the ports.
- `--wait=<seconds>` also shows what the core sends in this time: use e.g.
  `--wait=30` while the user presses buttons, and tell them **before** you
  start it.
- Commands differ between applications and versions: `help` decides.
- Wait for the answer before the next command. A flood of commands makes the
  core look dead although it only works through the backlog.

| Result | Next step |
|---|---|
| port not listed | USB cable (some only carry power), other USB port, power, LEDs of the core; another program can hold the port (Windows) |
| port listed, no answer | close other programs that use the port, check the device ID, reset; section 5 |
| answer of the bootloader instead of the application | no application on the core, or it was stopped in the bootloader |
| application answers | the core, USB and the firmware work: go on with section 3 |

## 3. Follow the signal

Divide the path and find the first stage that fails:

```
input:   control -> wiring/module -> shift register pin -> configuration -> MIDI/function
output:  MIDI/function -> configuration -> shift register pin -> module/wiring -> LED
```

The stage in the middle, the pin, is the best start: it tells whether to search
in the hardware or in the configuration.

If a part has never worked with this application, first read the configuration file
**from the SD card** (File Browser of MIOS Studio) and not the template in the
repository: it can belong to another MIDIbox. Check the entries of this part: 0 means
"not used". Inputs and outputs of the same module have separate entries, so encoders
can work while their LED rings are switched off.

| Application | File for the pins |
|---|---|
| MIDIbox NG | the loaded `.NGC` file |
| MIDIbox SEQ V4 | `MBSEQ_HW.V4`, read after the start only |
| MIDIbox CV V2 | `MBCV_HW.CV2`, read after the start only; e.g. `LRE1_LEDRING_..._DOUT_SR1..2` (LED rings), `LRE1_ENC<n>` (encoders) |
| MIDIO128 | the loaded `.MIO` file |

### Inputs (buttons, encoders)

1. Switch on the debug output of the pins. Look into `help`, for example:

   | Application | Command | Output |
   |---|---|---|
   | MIDIbox NG | `set debug on` | `MBNG_DIN_NotifyToggle(<n>, <value>)`, n starts at 1 |
   | MIDIbox SEQ V4 | `set din_testmode on` | `Pin <n> (SR<register>:D<pin>)`, n starts at 0 |

2. The configuration hides pins: a pin that belongs to a configured encoder or
   matrix isn't reported as a button. For a raw view load a configuration
   without encoders and matrices (e.g. the default one of MIDIbox NG).
3. Let the user operate **one** control and tell you which one it was; note
   the numbers. Start with the first and the last control of each module.
4. Convert them. Shift registers count from 1, their pins from D0 to D7:
   - n starts at 1: register = (n - 1) / 8 + 1 (rounded down), pin = (n - 1) modulo 8
   - n starts at 0: register = n / 8 + 1 (rounded down), pin = n modulo 8
5. Write a table control -> DIN pin (SR, D0..D7) and compare it with the configuration.

| Observation | Meaning |
|---|---|
| all controls of a module are reported, but in other registers | the configuration doesn't match the order of the chain: see "Order" |
| no message, other modules work | wiring, ground or power of this module, or the chain is interrupted in front of it |
| no message from this module and all behind it | cable or shift register at the point where it starts |
| messages without touching anything | open inputs, missing pull-up resistors, missing ground, chain too long or badly connected; also a configured, but not connected module |
| an encoder reports only one of its two pins | broken contact or wiring of the other pin, or missing common ground |
| an encoder reports both pins, but the application does nothing | wrong register/pins in the configuration; if it jumps or needs several steps: wrong encoder type |
| buttons of a matrix show a single pin or nothing | normal in the raw view: rows and columns must be configured first |
| the pin arrives and the event as well, but nothing happens | MIDI port, channel, bank or condition in the configuration |

### Order of the DIN/DOUT modules

The registers are counted from the core through the chain, DIN and DOUT
separately. Modules with both (button/LED matrix, encoder/LED ring boards)
use numbers in both chains. Templates assume that their module is the first.
If other modules are in front of it, add their number of registers to **all**
register numbers of the template: the DIN registers in front to the encoder,
button and matrix column settings, the DOUT registers in front to the LED and
matrix row settings (value 0 means "not used" and stays 0).

Example: a module with 2 DIN and 2 DOUT registers is the first in the chain, an
encoder board follows. Then its first encoder isn't at register 1 but at 3.
MIDIbox NG: `ENC n=1 sr=1 ...` becomes `ENC n=1 sr=3 ...`, and in `DOUT_MATRIX`
all `sr_dout_...` values that aren't 0 increase by 2.

### Outputs (LEDs, LED rings, relays)

1. Ask first, then set a single output without the configuration, e.g.
   MIDIbox NG, MIDIO128 and MIDIbox CV V2: `set dout <pin> 1`, afterwards `set dout <pin> 0`.
   Pins count from 0, and D7 is the first pin of a register:
   pin = (register - 1) * 8 + (7 - D). The answer shows register and pin.
2. LED reacts: the hardware works, check the configuration (order, see above).
   No reaction: module, wiring, LED direction, resistors, chain.
3. LEDs of a matrix can't be tested like this, they need the row and column
   signals. Configure the matrix, then set one LED after the other.
4. Everything inverted, or shifted by one row: `inverted` setting, or rows and
   columns exchanged.

If the rings work, but the encoders on the same board don't, only the DIN
part has to be searched: both chains are independent.

### Pots and other analog inputs

- Debug output as above (MIDIbox NG: `MBNG_AIN_NotifyChange`). Values that
  change without touching the pot: open inputs (connect unused ones to
  ground), power supply, ground. Values that don't reach both ends: wiring.
- For a precise check there are the applications `ain_jitter_mon` and
  `ainser_jitter_mon` in `apps/troubleshooting` (this replaces the firmware).

### LCD

- `lcd Hello` (if listed in `help`) shows whether the display is reached.
- Dark or only blocks: contrast, backlight, power, then the wiring. The LCD type
  is stored in the core and set in the terminal of the bootloader update
  application (this replaces the firmware and can write the bootloader, so it
  needs an explicit OK of the user); a wrong type shows nothing or garbage.
- Lines at the wrong place: number of columns/rows of the configured type.

### SD card

- The File Browser of MIOS Studio is the best test: list the files, read one.
  If this works, the card and its wiring are fine.
- `sdcard` prints name, size and directory. It hangs the core with MIDIbox NG
  before V1.038 on MBHP_CORE_STM32F4: use the File Browser there.
- Not detected: format FAT/FAT32, contacts, short cables, another card.
- Read errors now and then: cable length and power supply.

### MIDI

- MIDI Monitor of MIOS Studio: does the event arrive at USB? Then compare with
  the other ports (OUT1, ...).
- MIDI IN: test one port at a time, and check it with a second source.
- Loops (output routed back to the input) look like stuck or repeated events.

## 4. Test with a small configuration

If the application is configured with files, separate the user's configuration
from the hardware with a minimal one, only with the control in question:

1. Show the user the content and the file names, and ask before you write it.
2. Upload it with `--upload_file=<file>` or the File Browser, load it, and read
   the messages: every `ERROR` or `WARNING` names the line.
3. MIDIbox NG: write all files of the set (`.NGC`, and `.NGL`, `.NGR`, `.NGS` if
   used), or parts of the previous patch may stay active. `load` first,
   then wait a moment before you use the script.
4. Works: add the next module, until the problem appears. Doesn't work:
   section 3 for this control.
5. Load the original configuration again and check that it is unchanged.

## 5. The core hangs or restarts

First ask what the user sees: LCD, LEDs, does it react to buttons?

| LCD or terminal | Meaning |
|---|---|
| `HARD FAULT ... PC=0x...` | crash of the firmware: note the complete output, the version and what was done before; a developer finds the line with the `project.elf` of exactly this build (`arm-none-eabi-addr2line -e project.elf <PC>`) |
| `STACK OVERFLOW ...` with a task name | firmware error: note the task (only shown if the firmware was built with this check) |
| `Malloc Error` | not enough memory for the firmware as it was built |
| nothing, but everything stands still | endless loop, or two tasks wait for each other |
| restarts, or USB disappears | power supply, short circuit |

1. Reset, wait for the boot message, and check with `--query`.
2. Repeat the last action **once**, only with the user's OK. Reproducible:
   shorten it to the smallest sequence. Not reproducible: note it as such.
3. Does it also hang without the external modules (power off, unplug, one
   module after the other)? If not, it's the module, its cable or the power.
4. Does it hang at the start? An SD card without the configuration files, or
   no card at all, shows whether the configuration is the reason.
5. Neither reset nor power cycle helps: the user starts the bootloader hold mode
   (button or jumper, depending on the core module, see ucapps.de), then a
   working firmware can be uploaded (skill `device-upload`).

With the repository (for developers):

- Try the same steps on the virtual prototype (Renode, skill `app-tests`). It
  finds errors in the logic of the firmware, but it doesn't model everything:
  timing, real SD cards, electrical problems, and the DMA that can't reach the
  CCM RAM of the STM32F4. "Works in the emulator, hangs on the core" points to
  one of these.
- "One command hangs, similar functions work" (e.g. `sdcard` hangs, the File
  Browser works) is a good hint: compare what the two do differently, e.g.
  where their buffers are.
- After the fix: a virtual test if the emulator can show the error, else a
  device test in `ci/tests/device`.

## Report

In a few lines:

- the cause, or the stage where the signal gets lost, and how it was proven
- the table control -> DIN/DOUT pin (SR, D0..D7), if it was measured
- the fix: wiring (the user), configuration (exact lines) or firmware
- what isn't explained or wasn't tested
- debug output switched off again (`set debug off`, `set din_testmode off`),
  original configuration loaded, test files that remain on the SD card

Offer to write down the setup of the user (modules, order, wiring, pins) next to
their own configuration files. It doesn't belong into this skill: keep it free
of the hardware of a single user.
