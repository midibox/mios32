# MIDIbox NG Change Log

## MIDIbox NG V1.038

This version contains many corrections: MIDIbox NG runs more reliably.
Existing patches can normally be used without changes, see the notes below ("Please note",
"Please check") for the exceptions.

- new commands in the MIOS Terminal to operate the MIDIbox from the computer, e.g. to test a
  patch before all buttons and encoders are connected. Enter "ai help" for an overview:
  - "ai button button1" has the same effect as pressing the button with id=1. Add "press" or
    "depress" to hold or release it. Buttons of a matrix: e.g. "ai button matrix1_5"
  - "ai enc enc1 5" turns the encoder with id=1 by 5 steps, "ai enc enc1 -5" turns it back
  - "ai button exit" opens and leaves the menu, soft1, soft2, ... are the buttons below the display
  - "ai lcd" shows the content of the display. MBHP_CORE_LPC17 and MBHP_CORE_STM32: only the
    first 80 characters of larger displays (MBHP_CORE_STM32F4: 320)

- the MIDIbox could freeze in rare cases while it was doing two things at the same time,
  so that it had to be switched off and on again. This could happen if:
  - a patch or snapshot was loaded while a command was received from the MIOS Terminal
    (or from the File Browser of MIOS Studio)
  - a .NGR script changed the display while a command was received from the MIOS Terminal
  - OSC messages were received via Ethernet while MIDI events, buttons, encoders or scripts
    sent OSC messages. Please note: OSC messages which are received while a patch is
    loaded (less than a second) can be lost
  - OSC messages were sent and received while the UDP monitor was enabled (set udpmon)
  - USB mass storage was enabled (menu or terminal command `msd on`) at the moment when the
    SD card was accessed

- MBHP_CORE_LPC17, USB mass storage: if the SD card was ejected on a Mac, MIDIbox NG didn't
  switch back to USB MIDI. It had to be switched off and on again

- OSC: if a received packet contains several messages, and the first one is answered via
  OSC, the remaining messages are no longer lost

- MBHP_CORE_STM32F4 and MBHP_CORE_STM32 with Ethernet module (MBHP_ETH): some OSC messages got lost
  (about 1 to 3 %) if the MIDIbox and the computer were sending at the same time

- the MIDIbox could crash if many elements forward to each other in a chain (fwd_id, radio
  groups, or EVENT_RECEIVER which emulates an encoder). This affected especially
  MBHP_CORE_LPC17. Such chains work reliably now, the order of the MIDI events hasn't changed

- the MIDIbox froze if a label or LCD text contained the character @ and it wasn't
  followed by a position like @(1:1:1). Now the character is displayed

- the menu disappeared from the display, or was only partly displayed, if a patch was loaded
  while the menu was open. Now it's displayed again after loading

- MIOS Studio could report errors, or other software could receive wrong MIDI events, if a
  command was sent from MIOS Studio while MIDIbox NG was sending many MIDI events at the same USB
  or MIDI port. The answers to MIOS Studio aren't mixed with other MIDI events any more

- labels of the .NGL file (e.g. "^my_label") could cause problems while another file was read:
  - the MIDIbox froze when a patch was loaded again, if its .NGC file contains an LCD line
    with such a label
  - not all values were restored from a snapshot, if an element sends such a label as SysEx
    string while the snapshot is loaded
  - MBHP_CORE_LPC17 and MBHP_CORE_STM32: a .NGR script which triggers such an element was
    executed again and again

- patches with more than one button matrix (DIN_MATRIX): if buttons of several matrices were
  played at the same time, buttons of the second and the following matrices could be ignored,
  and events of other buttons (EVENT_BUTTON) could be sent by mistake. Patches with a single
  matrix are not affected

- .NGR scripts on MBHP_CORE_LPC17 and MBHP_CORE_STM32: the LOAD command had no effect. Now the
  patch is loaded like on MBHP_CORE_STM32F4. Snapshots can be loaded and saved with exec_meta

- .NGR scripts on MBHP_CORE_STM32F4: the MIDIbox could crash or freeze if a section starts
  other sections (with TRIGGER, SET, CHANGE or EXEC_META RunSection), or if it loads a snapshot.
  This works reliably now. Please note the changed order:
  - the running section is finished first, also if it contains a DELAY_MS. Thereafter the
    started sections are executed one after another. Before, the commands behind the start of
    another section were not executed, or only by chance
  - up to 8 sections can wait. If sections start each other endlessly without a DELAY_MS, the
    script is stopped and an error message is displayed in the MIOS Terminal
  - LOAD: the new patch is loaded immediately after the script has been stopped
  - known limitation: if OSC is used, a very long chain could still crash the MIDIbox: a received
    event which is forwarded 5 times through radio groups, and then starts a script which sends
    a SysEx string with a label of the .NGL file. If this happens, please use less forwards

- .NGR scripts, SEND and SEND_SEQ commands:
  - "SEND SYSEX" sent the variables ^dev, ^pat, ^bnk, ^ins and ^chn twice. Now they are sent once.
    Please check your script if you found a workaround for this
  - "SEND SYSEX" now also supports the other SysEx variables, such as ^chk (checksum) and ^val,
    and ^section and ^bank
  - PitchBend and NRPN events were sent with a wrong value if it was larger than 255 or
    negative, NRPN events also with a wrong number. "SEND_SEQ PitchBend" sent a random value
  - the maximum value 16383 is accepted now

- .NGR scripts on MBHP_CORE_STM32F4:
  - DELAY_MS with more than 32767 milliseconds was ignored (maximum: 65535)
  - if the result of a calculation is out of range, e.g. a negative delay, the command is
    ignored, and an error message is displayed in the MIOS Terminal. Before, a wrong value was used

- .NGR scripts: a mistake in a single line doesn't stop the whole script anymore. The line is
  reported with its number in the MIOS Terminal and skipped, all other lines are executed. If the
  mistake is in the condition of an IF or ELSEIF line, everything up to the ENDIF is skipped

- .NGR scripts on MBHP_CORE_STM32F4: some correct lines were reported as wrong, or stopped the
  script:
  - calculations with a result that is only valid when the section is started,
    e.g. DELAY_MS [^value - 10]
  - SEND and SEND_SEQ with a port number instead of a port name, e.g. SEND CC 0x20 1 7 100

- .NGC: some parameters work now as described in the user manual:
  - ROUTER: the channels can be specified with the names "Off" and "All", e.g. src_chn=All
  - labels and other strings can contain quotes, e.g. label="This is a 'Test'!" or
    label='This is a "Test"!'. Please note: a string has to end with the same type of quote as it
    starts
  - ain_sensor_mode=None is accepted

- buttons and other elements can send the MIDI events Start, Stop, Cont and Clock, e.g.
  EVENT_BUTTON id=1 type=Start. The event is sent once when the button is pressed. Before, nothing
  was sent. Please check your patch if it already contains such an element

- .NGC: conditions such as if_equal support values up to 4095. Larger values are reported as an error
  in the MIOS Terminal now, and the element isn't created. Before, it was created with a wrong value

- when a patch was stored by MIDIbox NG (menu or terminal command "save"), the settings MidiClkInPorts,
  MidiClkOutPorts, BPM_Preset and BPM_Mode got lost. They are stored now. If you have stored a patch
  with an older version, please check if these lines are missing in the .NGC file

- the DecSnapshot function reaches snapshot 0 now. Before, it stopped at snapshot 1

- snapshots: loading or saving a snapshot in the menu could get into conflict with other
  accesses to the SD Card at the same moment, e.g. from the File Browser of MIOS Studio

- file upload with MIOS Studio: an uploaded file could be missing on the SD Card, although the
  upload was reported as finished. This could happen if several files were uploaded in a row.
  If a file can't be written, MIOS Studio displays an error message now

- please note: while a patch is loaded from the menu or by a .NGR script, the MIDIbox now
  always pauses the MIDI communication until all files have been read. This takes less than
  a second (ca. 0.7 seconds for a large patch).
  Before, this was only the case if the patch was loaded with a terminal command.
  Notes and controllers which are received meanwhile are processed afterwards. MIDI IN1-4 can
  store about 20 of them, further ones get lost; via USB nothing gets lost

- the terminal command "ngr LOAD <patch>" tried to load a patch with the name "ngr". Now the
  specified patch is loaded

- MBHP_CORE_STM32F4: the terminal command "sdcard" doesn't freeze the MIDIbox anymore, and it
  shows the correct name and size of the SD Card

- .NGR: "send sysex" with a message of exactly 256 bytes blocked the MIDIbox.
  Now an error message is displayed in the MIOS Terminal instead

- MIDI Clock: if the MIDIbox follows the clock of a DAW, sequencer or drum computer, it stays
  better in time:
  - the notes played with "send_seq" have a more accurate timing (some were played up to
    4 milliseconds too early)
  - the timing is correct from the beginning, even if the other device doesn't send a clock
    while it is stopped
  - the MIDIbox doesn't fall behind anymore if the other device is stopped and continued
  - if the other device sends Stop immediately followed by Start, both are forwarded to the
    MIDI clock outputs. Before, the Stop could get lost

- MBHP_CORE_LPC17: a MIDI clock received at IN2, IN3 or IN4 was handled as if it had been
  received at IN1.
  If you use one of these inputs for the MIDI clock, please check that it is enabled as MIDI
  clock input. By default all inputs are disabled, they are enabled with "MidiClkInPorts" in
  the .NGC file. For a quick test enter in the MIOS Terminal:
  set mclk_in IN2 on

- Ethernet: network settings can be changed in the MIOS Terminal as often as desired. Before,
  OSC could stop working after "set dhcp on" had been entered several times

- Ethernet: if you enter a fixed IP address, it isn't overwritten anymore by an address which
  the router assigns a moment later

- the release package contains a new folder "review". Open review/index.html in a web browser
  if you are interested in an overview of how MIDIbox NG is built and tested

## MIDIbox NG V1.037

- .NGR: the "send SysEx" command can now also parse ASCII strings.
  This is a comfortable way to send terminal commands to other MIDIboxes.
  E.g. assumed that a MIDIbox SEQ is connected to MIDI OUT1, you could send:
  send sysex OUT1 0xf0 0x00 0x00 0x7e 0x32 0x00 0x0d 0x00 "reset" 0x0a 0xf7
  to reset the MIDIbox, or:
  send sysex OUT1 0xf0 0x00 0x00 0x7e 0x32 0x00 0x0d 0x00 "new sesn42" 0x0a 0xf7
  to create a new session, or:
  send sysex OUT1 0xf0 0x00 0x00 0x7e 0x32 0x00 0x0d 0x00 "lcd Hello!" 0x0a 0xf7
  to display a message on screen.

  Transformation of values to ASCII isn't supported yet.
  If it's a single digit, you could try ..."lcd Value: " [0x30 + ^value]

- .NGR: support for controller ranges.
  E.g. with:
  set_active (id)ENC:1..4095 0
  all encoders can be de-activated

- WS2812: revised version now supports 1024 RGB LEDs by default

- RGBLED: support for "rgbled_pattern"
  See also cfg/tests/rgbled_3.ngc for usage examples

- DIO configuration now allows to mix inputs and outputs for a single port by providing
  an "output_mask"
  An example can be found under cfg/tests/diocfg_3.ngc

- DIO support for J5AB (8 pins available at J5A and J5B)
  It's even possible to mix digital inputs, outputs and analog inputs
  An example can be found under cfg/tests/diocfg_4.ngc

- SysEx streams: added ^chk_roland

- Fixed wrong NRPN number issue

- LED Digits: leading zeros replaced by spaces & support for negative numbers

- Maps: now support up to 256 bytes (or 128 hwords) and negative values

## MIDIbox NG V1.036

- new .NGR script command: send_seq (see cfg/test/seq\* examples)

- added new MIDI event types: Clock, Start, Stop, Cont

- added new meta events to control a MIDI clock divider:
  MClkSetDivider, MClkDecDivider, MClkIncDivider

- added new .NGC file configuration parameters:
  MidiClkOutPorts and MidiClkInPorts

- new LCD format character '%L' allows to display logic control digits
  (MTC and status digits)

- added new .NGR commands SET_KB_TRANSPOSE and SET_KB_VELOCITY_MAP.
  The configuration example can be found under cfg/tests/kb_6.ng\*

- encoder absolute mode: negative ranges are now handled correctly

- .NGR LCD command: %d outputs the ^value

## MIDIbox NG V1.035

- Support for secure keyboard handling if patch is switched: keep original
  MIDI port, note, channel when playing Note Off
  (this feature is not supported for LPC17 due to high memory consumption)

- Fixed encoder incrementer in absolute mode

## MIDIbox NG V1.034

- Support for interpolation tables:
  MAPs can now apply linear interpolation between data points.
  This allows to quickly define curves without the need to enter the values for the complete range.
  E.g. previously it was required to enter 128 values to create a curve for a CC controller,
  now it's mostly sufficient to define the same with 3..4 data points. MBNG will interpolate
  the values between these points.

  Interpolation tables can be defined with following commands:
  MAP\<n>/BYTEI and MAP\<n>/HWORDI

  A BYTEI map can define up to 64 datapoints with 8bit resultion,
  and a HWORDI map can define up to 32 datapoints with 16bit resolution.

  Usage examples can be found under cfg/test/map\* and cfg/test/kb_2.ngc

  See the user manual for further explanations.

- Support for 16bit maps: with MAP\<n>/HWORD 16bit values can be mapped.

- label "std_rgbled" renamed to "std_rgb" to avoid error message

- Cursor handling on SysEx based GLCD output should now work correctly if the big font is activated

## MIDIbox NG V1.033

- with this release, .NGR scripts running on a STM32F4 are directly executed from RAM in a compressed
  format, and therefore they are significantly faster, so that they could even be used for timing
  critical operations.

- added basic support for SPI_MIDI
  This feature requires an update to MIOS32 bootloader v1.018
  In the bootloader update app, enter "set spi_midi 1" to enable the SPI MIDI device at J16 (RC2 chip select line).
  This will also disable the OSC ports via MBHP_ETH module, which is normally connected to this port.

- support for WS2812 LED strips (currently only for the MBHP_CORE_STM32F4 module).
  The data input has to be connected to J4B.SC, ground to J4B.VS and +5V to an external PSU (required, since
  each RGB LED can consume up to 20 mA!)

  Following meta event commands are available:
  - RgbLedClearAll (clears all LEDs)
  - RgbLedSetRgb:\<led>:\<r>:\<g>:\<b> (led=1..64, r/g/b=0..255)
  - RgbLedSetHsv:\<led>:\<h>:\<s>:\<v> (led=1..64, h=0..359, s=0..100, v=0..100)
  - RgbLedRainbow:\<speed>:\<brightness> (speed=1..255, brightness=0..100)

  Most simple way to test a LED strip: enter following command in MIOS Terminal
  ngr exec_meta RgbLedRainbow:9:100
  (don't forget to wear sunglasses, or start with brightness 20!!! ;-)

- added EVENT_RGBLED
  See cfg/test/rgbled_1.ngc for usage examples

- .NGR file: added "set_hsv" command which allows to control the hue parameters of a RGBLED

- SRIO num_sr=\<value> reconfiguration works correctly with DIN/DOUT matrices now

- added "inverted=1" to EVENT_BUTTON and EVENT_LED

- .NGR file: added "load \<setup>" command which allows to switch to another setup (.NGC, .NGS, .NGR, ... files)

- implemented new meta command "SendEvent" which allows to remote control one or more events from a single event
  within a given value range and direction.
  See cfg/test/metalrn.ngc for a usage example

- implemented new meta command "LearnEvent" which allows to learn SendEvent based controller assignments during runtime.
  See cfg/test/metalrn.ngc for a usage example

- added new meta command "SaveDelayedSnapshot:\<seconds>"
  It will request to store a snapshot after at least the given seconds.

- added new event type "NoteOnOff", which will send a NoteOff event immediately after NoteOn (resp. actually it will
  send Note On with velocity 0 for runtime event optimisation)

- added possibility to calibrate the delay_slowest values for each individual key of a keyboard.
  New terminal commands:
  - set kb \<1|2> key_calibration on: delay values will be measured (method described at the MIDIbox KB webpage)
  - set kb \<1|2> key_calibration off: captured delay values will be used: (\<measured-delay> \* delay_slowest / 1000)
  - set kb \<1|2> key_calibration clean: shows the captured measurement values
  - set kb \<1|2> key_calibration_value \<key> \<value>: allows to modify a calibration value directly
  - kb \<1|2> delays: shows the measured delay values

- keyboard calibration values are stored in a new file: .NGK, and can also be edited there

- bugfix for DELAY_MS

- bugfix for fwd_id to a non-existing ID with specific value

- bugfix for maps with duplicated values

- bugfix for sporadic file access errors reported during snapshot restore

## MIDIbox NG V1.032

- support for mathematical operations in .NGR script.
  They have to be surrounded with square-brackets ([...])
  Syntax: [\<left-operand>\<operator>\<right-operand>]
  Example:
  - set LED:2000 [LED:2000 + 1]
    will increment the value stored in LED:2000
  - set LED:2000 [LED:2000 - 1]
    will decrement the value stored in LED:2000

  Note that nested operations are supported as well, such as:
  - send CC USB1 1 [LED:2000 + [LED:2001 + [LED:2002 + LED:2003]]]

  More examples in cfg/tests/runscr5.ngc

  Support operators: + - \* / % & | ^

- number of scanned SRIOs now configurable in .NGC file
  with 'SRIO num_sr=\<1..32>'

  By default 32 DIN and DOUT shift registers are scanned, which
  result into an update rate of ca. 420 uS on a STM32F4 based core.

  With (for example) 'sr_num=8' only up to 8 DIN and 8 DOUT SRs will
  be scanned anymore, but the update rate is reduced to ca. 110..120 uS
  (a little bit more than a quarter due to SR handling overhead)

- corrected DebounceCtr parameter (value was not passed to MIOS32)
  Now also part of the SRIO configuration, use:
  SRIO debounce_cycles=\<1..255>

- added new meta event "KbBreakIsMake:\<keyboard-number>" which will
  already trigger a note event when the break contact is activated
  (nice for playing organ style).
  Trigger it from a toggle button function as shown in cfg/test/kb_5.ngc
  Can be optionally set from the terminal as well with following
  command: "set kb \<keyboard-number> break_is_make \<on|off>"
  (e.g. "set kb 1 break_is_make on")

- added ain_mode=Toggle for AIN and AINSER events.
  Similar to ain_mode=Switch it can be used if buttons are connected to analog inputs.
  The event will toggle between the min and max value.

- .NGR: added "set_no_dump" command. It allows to change the "no_dump" flag
  which specifies if an EVENT_xxx should be sent during a DumpSnapshot.
  This feature can be used to handle different snapshot setups.

- STM32F4: support for bootloader "enforce_usb_device" flag

## MIDIbox NG V1.031

- the STM32F4 variant of the firmware supports USB Host mode!
  See also http://midibox.org/forums/topic/18906-usb-host-support-for-mbhp-core-stm32f4/

- MIDI clock input ports now disabled by default to avoid feedback loops
  in various setups

- improved "ain_filter_delay_ms" implementation to support sensors (experimental stage)

- Covered new use case which allows to transform velocity values of incoming notes.
  See cfg/test/conev_6.ngc
  EVENT_RECEIVER and EVENT_SENDER have to be specified with "key=any", so that any
  key will be received and sent.

- support for DIN/DOUT emulation on digital IO ports J10A/J10B (LPC17: J10/J28)
  See examples in cfg/test/diocfg_1.ngc and cfg/test/diocfg_2.ngc

## MIDIbox NG V1.030

- increased event pool size to 64k for MBHP_CORE_STM32F4

- added ain_mode=Switch for AIN and AINSER events.
  Can be used if buttons are connected to analog inputs. The event will send the
  min value if a 30% threshold is reached, and the max value if a 70% threshold
  is reached.
  Schematic:  Ground |----o Button o-----> analog input + 10k Pull-Up resistor to 3.3V (AIN) resp. 5V (AINSER)

- .ngr: added "change" command. It works similar to the "set" command, but
  only changes the value, and doesn't generate a MIDI event.

- .ngr: added "set_min" and "set_max" command which allows to modify the
  min/max range of a EVENT

- added new meta events to control the internal MIDI clock generator:
  MClkPlay, MClkStop, MClkPlayStop, MClkPause, MClkDecTempo, MClkIncTempo, MClkSetTempo.
  Example can be found under cfg/test/midiclk.ngc

- added new string formatting items:
  %t to display MIDI clock state (Play/Stop)
  %T to display tempo (BPM)

- added new MClk menu page to SCS to control the tempo w/o dedicated controllers

- fixed AOUT_NG module communication issue if AINSER was used in addition

- added new meta events:
  - CvPitchBend14Bit:\<cv-channel>
  - CvPitchBend7Bit:\<cv-channel>
  - CvPitchRange:\<cv-channel>
  - CvTransposeOctave:\<cv-channel>
  - CvTransposeSemitones:\<cv-channel>
  see cfg/test/cvtransp.ngc for usage examples

- BUTTON toggle function can now also handle with inverted and reduced value ranges

## MIDIbox NG V1.029

- added USB MIDI workaround for Windows

- if a EVENT_SENDER is part of a radio group, and got a new value, it will only
  send the MIDI event if the new value is matching with the specified range.
  Usage example: cfg/templates/pg300.ngc

- if EVENT_RECEIVER forwarded to EVENT_AIN, EVENT_AINSER or EVENT_BUTTON,
  send also MIDI event.
  Usage example: cfg/templates/pg300.ngc

- support for MBHP_CORE_STM32F4 module

## MIDIbox NG V1.028

- DOUT_MATRIX n=8 properly supported

- now up to 16 DOUT_MATRIX and DIN_MATRIX can be configured

## MIDIbox NG V1.027

- .NGR: added "set_active" command. It can be alternatively used
  instead of the bank mechanism to activate/deactivate events,
  e.g. if the same events should be activated in multiple banks under
  certain conditions.
  A demo can be found under cfg/tests/multibnk.\*

- it's now possible to set a static forward value independent from the
  actual value of the event which initiates the forwarding.

  E.g. with
  EVENT_xxx fwd_id=SENDER:1:42
  the SENDER:1 will always get value 42 for additional processing

- support for multiple MBHP_MF_NG modules in a chain.
  See cfg/test/mf_multi.ngc for a configuration example

- support for Logic Control Meters
  Configuration example: see cfg/templates/logictrl.ngc
  (search for "meter")

- added new GLCD fonts (provided by Pcbatterij): Inverted and Tiny.
  In order to test these fonts, try following commands in the MIOS Terminal:
  lcd %C&t@(1:1:1)Tiny Font
  lcd %C&i@(1:1:1)Inverted Font

- fixed OSC receiver (avoided stack overflow)

- various minor bugfixes

## MIDIbox NG V1.026

- support for nrpn_format=MsbOnly (e.g. for MBSEQ V4 NRPNs)

- new EVENT parameter ain_sensor_mode:

  With ain_sensor_mode=NoteOnOff, AIN and AINSER events, which are
  assigned to Note events, send velocity 0 before a new Note is sent
  with velocity > 0 to avoid hanging notes.

  With ain_sensor_mode=None (default if no sensor mode specified),
  Note events will be generated as a continuous stream like CCs

## MIDIbox NG V1.025

- new terminal commands:
  - ngc: allows to execute a .NGC command directly
  - ngr: allows to execute a .NGR command directly
  - ngr_section: sets the ^section for .NGR execution
  - ngr_value: sets the ^value for .NGR execution
  - run: can now also executed without specified \<section> \<value>
    (the previously set values will be taken in this case)

- inofficial support for MAX72xx chains - see cfg/tests/max72xx.ngc for
  a configuration example (no schematic available yet)

- .NGR: fixed "delay statements in if branches" issue

- .NGR: added "set_lock" command. It allows to prevent, that received
  events will overwrite a value of an event.

- .NGR: the "set" command now also allows to change variables, e.g.:
  set ^value 1
  set ^section 2
  set ^bank 3
  (etc...)
  the last one (^bank) will also switch MBNG to the specified bank

- .NGR: added variables ^dev, ^pat, ^bnk, ^ins, ^chn
  These are the same which can be used in SysEx strings, and which can
  be changed in a SCS page (e.g. the variables could also be used for
  different purposes)

- added new SCS menu page to execute the .NGR file with given
  ^section and ^value

- the AIN command now supports the "resolution" parameter

- the AINSER command now supports the "muxed" parameter.
  Use muxed=1 for the AINSER64 module (default), and muxed=0 for the AINSER8 module.

- AIN and AINSER events, which are assigned to Note events, send velocity 0
  before a new Note is sent with velocity > 0 to avoid hanging notes.

- added "ain_filter_delay_ms" to support sensors (experimental stage)

- EVENT_RECEIVER in conjunction with ^txt or ^txt56: if ^cursor is not specified
  in the SysEx stream, it will start at offset 0 from the specified lcd_pos=\<device>:\<x>:\<y>

- EVENT ... syxdumppos now supports the full receiver range 1..4095 (previously
  only 1..15)

- the MIDI router forwards SysEx messages regardless if channels are filtered,
  or "All" is used. It's ensured that messages are only sent once if multiple
  router nodes forward to the same destination port.

## MIDIbox NG V1.024

- bugfix for "single_usb" option

- support for LED Digits (7-segment displays).
  Configuration examples can be found under cfg/tests/leddig\*.ngc

- the DIN_MATRIX and DOUT_MATRIX configuration command now allows to
  mirror the row pattern with "mirrored_row=1"

- added EVENT_RECEIVER emu_enc_mode and emu_enc_hw_id parameters.
  See cfg/tests/emu_enc.ngc for an usage example

- .NGR now allows to cast the ID type: (id) or (hw_id).
  E.g. (id)LED:1 will search for the EVENT specified with id=1, and
  (hw_id)LED:1 will search for the EVENT specified with hw_id=1

  if (hw_id) is used (default if no type specified), and no EVENT with
  a matching hw_id can be found, a virtual event will access the control
  element directly. This is currently only relevant for the SET command.

  This matches with the behaviour of the "EVENT ... fwd_id=\<id>" function.

- added RunStop meta event to stop the execution of a .NGR file

- added "runstop" terminal command

- new .NGR command: set_rgb \<id> \<r:g:b>
  E.g. "set_rgb (id)LED:1001 15:8:4"

## MIDIbox NG V1.023

- the current AIN/AINSER pot values can now be taken over by the meta events
  RetrieveAinValues and RetrieveAinserValues

- new .NGR command: EXEC_META

## MIDIbox NG V1.022

- support for run scripts.
  See also the new manual page: http://www.ucapps.de/midibox_ng_manual_ngr.html

- the new SysEx command ^label has been added. It allows to insert the ASCII code
  of a label string into a SysEx stream.
  See also cfg/tests/syxlabel.ngc

- big GLCD font now correctly handled by ^txt and ^txt56 SysEx command

- line number now displayed on errors in .NGC, .NGL or .NGR file

- various bugfixes and improvements

## MIDIbox NG V1.021

- support for the "single_usb" option, which can be enabled with the
  bootloader update application V1.012 ("set usb_single 1")

  Use this option if you are working with a Windows PC which can't handle
  the 4 USB ports correctly (e.g. stucking MIDI, Filebrowser operations are failing, etc.)

- added .NGS file which allows to store and restore values into
  up to 128 snapshots (0..127).
  The snapshot can be changed in the "Snap" menu in the SCS

- the "Snap" menu also allows to dump all events (e.g. after a new
  snapshot has been loaded)

- added new (hopefully selfexplaining) meta events:
  SetSnapshot, DecSnapshot, IncSnapshot, CycleSnapshot, LoadSnapshot,
  SaveSnapshot and DumpSnapshot
  Note that multiple meta commands can be assigned to an event, e.g.
  to set, auto-load and dump a snapshot from an encoder write:
  EVENT_ENC ... type=Meta meta=SetSnapshot meta=LoadSnapshot meta=DumpSnapshot

- added "no_dump" parameter to EVENT_xxx
  It specifies if an EVENT_xxx should be sent during a DumpSnapshot.

  no_dump=1 is set for EVENT_RECEIVER and EVENT_KB and events which are using
  type=Meta by default.
  If such events should be part of the dump, set no_dump=0

  For all other events/types no_dump=0 is set by default, set no_dump=1 if
  they shouldn't send MIDI events on a snapshot dump.

- new label printf-control "%S" prints the snapshot number 0..127

## MIDIbox NG V1.020

- added "rgb" parameter.
  See cfg/tests/rgb_\*.ngc for various examples.

- added "spread_center" option to AIN/AINSER calibration.
  See cfg/tests/kb_1.ngc for an usage example.

- reduced memory consumption of EVENT_\* definitions

- added MIOS Terminal commands: "show id" and "show hw_id"

## MIDIbox NG V1.019

- added "Autoload" function: whenever a .NGC file has been uploaded via the
  MIOS Filebrowser, it will be automatically loaded, so that "load \<file>"
  doesn't need to be entered in the MIOS Terminal anymore.

- EVENT_LED_MATRIX: now expects the 'colour' parameter to address the
  red (colour=0), green (colour=1) or blue (colour=2) LED.

  Note that it's still possible to control the LEDs from a single incoming
  MIDI message, e.g. by assigning the 3 EVENT_LED_MATRIX entries to the
  same CC number.

  But now it's also possible to address the LEDs independent from each other.

- LEDs can now be dimmed with 16 brightness levels over the value range.
  This feature has to be enabled with dimmed=1 in the EVENT_\* definition.
  Configuration example: cfg/tests/dimled.ngc

- LEDs in a matrix configuration can be dimmed as well. The dim range is the
  same (0..15), but the effective dim level is limited by the number of
  scanned rows:
  - 4  rows: only 8 levels (0..1, 2..3, 4..5, 6..7, 8..9, 10..11, 12..13, 14..15)
  - 8  rows: only 4 levels (0..3, 4..7, 8..11, 12..15)
  - 16 rows: only 2 levels (0..7, 8..15)
  Configuration example: cfg/tests/dimled_m.ngc

- the new MIOS Terminal command "lcd" allows to directly output a (formatted)
  string to the LCD(s).
  E.g. try "lcd @(1:1:1)Hello World!"

  Note that terminal strings can also be sent via SysEx from a DAW:
  F0 00 00 7E 32 00 0D 00 \<ascii-text> 0A F7

  Accordingly, this SysEx string will print "Hello World!" as well:
  F0 00 00 7E 32 00 0D 00 6C 63 64 20 40 28 31 3A 31 3A 31 29 48 65 6C 6C 6F 20 57 6F 72 6C 64 21 0A F7

## MIDIbox NG V1.018

- added EVENT_KB. See cfg/tests/kb_\*.ngc for usage examples

- new LCD formats: %N prints the note name based on the specified MIDI event,
  and %n based on the event value

- new meta event: SwapValues - it swaps the primary and secondary value of an event.
  E.g. on a note event, velocity can be swapped with the key value.
  A usage example can be found in cfg/tests/kb_4.ngc, where the key and velocity
  value should be output by separate CV channels

- AIN/AINSER configuration: added pinrange parameter.
  It allows to specify individual ranges for the connected pots to calibrate
  the physical min/max limits.

- SCS configuration: added SCS num_items and lcd_pos parameters

## MIDIbox NG V1.017

- it's now possible to use the same hw_id in multiple event definitions.
  This allows for example to send multiple MIDI events from a single
  control element (e.g. from a single button)

- the fwd_id now forwards to the event(s) with the given hw_id
  (which is the same like the "normal id" if not explicitely specified)

- implemented "conditional events".
  See the user manual (.NGC chapter) for details and examples.

- the new meta event UpdateLcd allows to force a refresh of the complete
  LCD content. This is especially useful in conjunction with conditional
  events: whenever a source value has been changed (e.g. a button state),
  all events which have this value in their condition will print out the
  label if the specified condition matches.

## MIDIbox NG V1.016

- LPC17: robustness of LCD driver has been improved

## MIDIbox NG V1.015

- support for GLCD_SSD1306_ROTATED

- the ^txt and ^txt56 SysEx command now allows to map incoming characters to
  different cursor positions. An example can be found in cfg/templates/logictrl.ngc

- independent from this map feature, ^txt and ^txt56 now also take lcd_pos=... and
  label=... into account to set the initial LCD and cursor position, at which the
  message will start. The label can be used to change the GLCD font before the
  characters will be print.
  An example can be found in cfg/templates/logictrl.ngc as well.

## MIDIbox NG V1.014

- the keyboard handler of MIDIbox KB has been integrated.
  The configuration commands are identical "set kb..." as documented at
  the MIDIbox KB page: http://www.ucapps.de/midibox_kb.html

- keyboard parameters are also stored in the .NGC file, and can be
  configured from there.

- please note that the latency is 10 times higher than in the MIDIbox KB
  application! Each row is scanned in 320 uS (instead of 32 uS).
  This has to be considered in the velocity delay configuration.
  delay_slowest should be 100 (instead of 1000), and delay_fastest should
  be 5 (instead of 50)

- DOGM and SSD1306 GLCDs: support for more than 12 displays via DOUT shift
  registers connected to J28

## MIDIbox NG V1.013

- overworked LCD handling: there is no buffer limitation anymore, any LCD and GLCD size
  is accepted, which especially means that GLCD fonts are displayed correctly
  independent from the specified number of connected devices.

- this change has freed some RAM which can be used for other purposes in future

## MIDIbox NG V1.012

- The application boots a little bit faster now

- support for more than 2 LCDs.
  A documentation can be found under http://www.ucapps.de/midibox_ng_manual_lcd.html

## MIDIbox NG V1.011

- EVENT_SENDER and EVENT_RECEIVER can now also be assigned to a radio_group.
  This can not only be used in conjunction with BUTTON/LED radio groups, but also
  to distribute MIDI events to from receiver to multiple senders without
  forwarding chains (which then can be used for a different purpose)

- the "sdcard_format" command allows to format the connected SD Card with FAT32
  from the MIOS Terminal

## MIDIbox NG V1.010

- SysEx: added ^cursor, ^txt and ^txt56 identifiers.
  They allow to send messages to the LCD via SysEx.
  A usage example can be found under cfg/templates/logictrl.ngc

- Labels: ^# allows to terminate a label.
  E.g. "^label^#MyText" prints "MyText" directly after the specified ^label

## MIDIbox NG V1.009

- with a button assigned to 'type=Meta meta=MidiLearn range=0:1' it's now possible
  to activate a MIDI Learn mode which allows to assign an incoming MIDI event to any
  control element

- with 'type=Meta meta=MidiLearn range=0:2' also NRPN events can be learned (in this case,
  CC#62 and CC#63 will be ignored!)

- MIDI Learn mode can also be activated in the SCS menu

## MIDIbox NG V1.008

- DIN_MATRIX with rows=4 now properly supported

- DIN_MATRIX/DOUT_MATRIX: it's now possible to invert the rows as well:
  inverted=1 or inverted_sel=1 will invert the selection lines
  inverted_row=1 will invert the row pattern

- configuration examples for the 16x4 Button/Duo-LED matrix are now
  available under cfg/tests/blm16x4\*.ngc

## MIDIbox NG V1.007

- changed bank concept: the BANK command has been removed, instead the EVENT
  command got a new "hw_id" and "bank" parameter.
  A simple configuration example can be found under cfg/tests/encbanks.ngc
  More complex configuration examples under cfg/tests/bnk\*.ngc

- added meta=CycleBank (increments bank, resets to 1 if last bank reached)

- additional new metas: SetBankOfHwId, DecBankOfHwId, IncBankOfHwId, CycleBankOfHwId

## MIDIbox NG V1.006

- corrected LED pattern output for the case that the selection lines are inverted.

- the new SCS command allows to assign emulated button/encoder functions if the SCS
  shows the mainpage.
  A usage example can be found under cfg/templates/lre8x2.ngc

## MIDIbox NG V1.005

- support for value MAPs.
  Various examples can be found under cfg/tests/map\*.ngc

- support for EVENT_CV
  Various examples can be found under cfg/tests/cv\*.ngc

- AINSER modules now disabled after RESET_HW
  They have to be explicitely enabled with the AINSER command

- the AINSER command now supports the "resolution" and "num_pins" parameters

## MIDIbox NG V1.004

- some minor code cleanup

## MIDIbox NG V1.003

- added "enc_speed_mode" parameter to EVENT_ENC
  Valid modes are Auto (speed automatically adapted according to the value range),
  Slow:0 .. Slow:7 (divides the increments),
  Normal (no special measure) and
  Fast:0 .. Fast:7 (accelerates the increments)
  A configuration example can be found under cfg/tests/encspeed.ngc

## MIDIbox NG V1.002

- the patterns specified with LED_MATRIX_PATTERN are now reversed so that the
  bit orientation matches with the hardware.

- reversed value ranges (min value greater than max value) now properly supported

- support for ain_mode Direct/Snap/Relative/Parallax

- incoming MIDI values can now trigger the output of EVENT labels if the "fwd_to_lcd"
  option is set to 1 in the related EVENT_\* definitions.

- support for "Radio Groups": button and LEDs can now be assigned to groups, which
  handle the same value over multiple elements.
  A configuration example can be found under: cfg/tests/radiogrp.ngc

## MIDIbox NG V1.001

- maximum length of DIN/DOUT shift register chain increased to 32.
  This means that up to 256 digital inputs, and 256 digital outputs are available.

- Number of virtual button and LED functions increased to 1024

- New meta event for speeding up ENC movements (EncFast, see .NGC documentation)

- New meta events for emulating SCS buttons/encoder (see .NGC documentation)

- Ethernet and OSC setup now stored with ETH/OSC commands in .NGC file

- SysEx variables are now stored with a SYSEX_VAR command in .NGC file

- EVENT_BUTTON_MATRIX and EVENT_LED_MATRIX now properly supported
  See cfg/tests/blm8x8.ngc for a simple configuration example

## MIDIbox NG V1.000

- initial version

---

## Wishlist

---

automatic .NGC backup: http://midibox.org/forums/topic/18819-enable-midi-in4-and-midi-routing

---

AOUT mapping: http://midibox.org/forums/topic/17498-midibox-ng-release-feedback/?p=167869

---

Allow to directly select SCS pages with meta events: http://midibox.org/forums/topic/17498-midibox-ng-release-feedback/?p=168793

---

Add "delete" option to SCS disk page

---

KEYBOARD: allow individual delay settings for all keys

---

Display timecode on LCD: http://midibox.org/forums/topic/17498-midibox-ng-release-feedback/?p=170513
