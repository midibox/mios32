# MIDIO128 V3 Change Log

## MIDIO128 V3.022

- new commands in the MIOS Terminal to operate MIDIO128 from the computer, e.g. to test a
  configuration before all buttons are connected. Enter "ai help" for an overview:
  - "ai button din0" has the same effect as pressing the button at the first DIN pin (Pin# 0 in the
    menu). Add "press" or "depress" to hold or release it. Buttons of a scan matrix: e.g.
    "ai button matrix1_5" for the fifth key of matrix 1
  - "ai button exit", "ai button soft1" to "soft4" and "ai button shift" are the menu buttons,
    "ai enc menu 1" turns the menu encoder
  - "ai lcd" shows the content of the display

- the MIDIbox could freeze, so that it had to be switched off and on again. This could happen if:
  - OSC messages were received via Ethernet and forwarded to a MIDI port or recorded, while other
    events were sent to an OSC port
  - a command was received from the MIOS Terminal or from the File Browser of MIOS Studio at the
    moment when a song was started or stopped
  - the UDP monitor was enabled (`set udpmon`) while OSC messages were sent and received

- patch dumps and answers to MIOS Studio could be damaged if a button, a scan matrix, a pot or the
  MIDI file player sent an event to the same port at this moment. Events are now sent before or
  after the SysEx message. While a longer terminal command is answered, they come a bit later

- fast forward and rewind: received MIDI data could get lost, because MIDIO128 didn't react to
  anything else while it was searching the new position in the .MID file

- new or empty SD card: received MIDI data could get lost while the DEFAULT.MIO file was created,
  because MIDIO128 didn't react to anything else at this moment

- buttons at the DIN pins are debounced now: the parameter `DebounceCtr` of the .MIO file had no
  effect, so that a bouncing button could send several events. Default: 20 (milliseconds). If a
  button is pressed within this time after another one, its event is sent when the time is over,
  it doesn't get lost. Add `DebounceCtr;0` to your DEFAULT.MIO file to get the previous behaviour,
  e.g. for contacts which don't bounce and have to react as fast as possible. The value doesn't
  affect the scan matrices, they have their own debouncing

- several scan matrices: if a key was played at one matrix, the keys of the following matrices were
  ignored for a short time, so that notes could get lost or came too late. In addition, these keys
  could send the events of the normal DIN pins (wrong notes)

- the parts of the firmware which handle MIOS Terminal commands, SysEx and OSC now have more
  memory reserve. Before, the MIDIbox crashed if it answered an OSC message while the UDP monitor
  was enabled with `set udpmon 2`

- MBHP_CORE_STM32F4 and MBHP_CORE_STM32 with Ethernet module (MBHP_ETH): some OSC messages got lost
  (about 1 to 3 %) if the MIDIbox and the computer were sending at the same time

- MBHP_CORE_STM32F4 and MBHP_CORE_STM32 with Ethernet module (MBHP_ETH): SD card and Ethernet module
  are connected to the same port (J16) and could be accessed at the same time. This could lead to
  read or write errors on the SD card, or to lost network packets

- MBHP_CORE_LPC17, USB mass storage: if the SD card was ejected on a Mac, MIDIO128 didn't switch
  back to USB MIDI. It had to be switched off and on again

- OSC: if a received packet contains several messages, or SysEx, and the first part is answered via
  OSC, the remaining parts are no longer lost

## MIDIO128 V3.021

- Fixed issue where MIDI file player sent the first note before "All Notes Off" CCs

- "All Notes Off" and "Controller Reset" CCs, which are normally sent when the song is finished,
  can now be optionally disabled:
  - in the SCS, change to .MID->Play, scroll screen right and disable the AlNO flag
  - or in your DEFAULT.MIO file, add following line:
    MidiFileResetWithAllNotesOff;0

  Please note that there will be a negative side effect if this switch is disabled: if the sequence
  is stopped, it might happen that there are "hanging notes" due to unplayed Note Off events.

## MIDIO128 V3.020

- STM32F4: support for bootloader "enforce_usb_device" flag

- MIDI File Recorder now also working for matrix inputs

## MIDIO128 V3.019

- added SysEx support for MIDI file player and recorder

- MIDI file recorder now sets "end of track" marker at the end of a 4/4 bar
  to comply with the MIDI file spec, and to allow proper looping

- support for MBHP_CORE_STM32F4

## MIDIO128 V3.018

- added USB MIDI workaround for Windows

## MIDIO128 V3.017

- the MIDI router forwards SysEx messages regardless if channels are filtered,
  or "All" is used. It's ensured that messages are only sent once if multiple
  router nodes forward to the same destination port.

- corrected MIDI clock output

## MIDIO128 V3.016

- bugfix for "single_usb" option

## MIDIO128 V3.015

- support for the "single_usb" option, which can be enabled with the
  bootloader update application V1.012 ("set usb_single 1")

  Use this option if you are working with a Windows PC which can't handle
  the 4 USB ports correctly (e.g. stucking MIDI, Filebrowser operations are failing, etc.)

## MIDIO128 V3.014

- improved MIDI file loop synchronisation

## MIDIO128 V3.013

- LPC17: robustness of LCD driver has been improved

- The application boots a little bit faster now

- optional support for up to 32 DIN and DOUT shift registers
  (=256 inputs and 256 outputs)
  Currently only provided as compile option; increase
  MIOS32_SRIO_NUM_SR to 32 in mios32_config.h

- the "sdcard_format" command allows to format the connected SD Card with FAT32
  from the MIOS Terminal

## MIDIO128 V3.012

- USB MSD driver: changed endpoint to avoid conflict with MIDI driver.
  Note that it's still not possible to use MSD and MIDI in parallel,
  but Windows and MacOS should accept the connection (again).

- the .MID menu got a subhierarchy to improve the oversight: Play and Ports

- with the new ConvertNoteOffToOn0 setting in the .MIO file incoming
  Note Off events will now be converted to Note On with velocity 0.
  This change is active by default - means: it can be optionally
  displayed in the .MIO file

## MIDIO128 V3.011

- USB device settings have been changed.
  IMPORTANT: please install MIOS32 Bootloader V1.010 before uploading
  the application! Otherwise code upload via USB won't work anymore!
  (Backup: upload via MIDI IN1/OUT1)

- 4 USB ports are enabled now.
  Note: if your operating system still displays only a single MIDI port for USB,
  then unplug the USB cable and remove the USB MIDI driver in your system setup,
  so that the driver be installed again once the core module has been re-connected.
  E.g. under MacOS this can be done with the Audio-MIDI Setup application
  (search for "Audio" in Spotlight)

- support for GM5 driver under Windows.
  - upload the application with MIOS Studio
  - close MIOS Studio
  - install the GM5 driver which can be downloaded from http://www.ucapps.de/mios32_download.html
  - start MIOS Studio -> 4 "GM5" USB ports should be visible

- 4 MIDI IN/OUT ports are enabled now.
  Pin mapping for LPC17 (see also http://www.ucapps.de/mbhp/mbhp_core_lpc17_midi3_midi4_extension.pdf):
  - MIDI OUT3 is available at J5B.A7
  - MIDI IN3 is available at J5B.A6
  - MIDI OUT4 is available at J4B.SD
  - MIDI IN4 is available at J4B.SC

  since MIDI IN3/OUT3 allocate analog input pins, AIN Pin #6 and #7 is
  not available anymore!

- Matrix DINs are now also inverted with the InverseDIN flag in the
  .MIO configuration file

- support for MIOS Filebrowser, which will be part of MIOS Studio 2.4

- It's now possible to record MIDI files!
  Press EXIT + first softbutton (under REC)

- Fast Forward and Fast Rewind are now available by pressing EXIT

- rotary encoder now selects the tempo (BPM) in main page

- BPM mode can be switched between Auto/Master/Slave/Lock by pressing
  shift button + soft button 2
  "Lock" prevents tempo changes from the MIDI file. The BPM generator
  is always in master mode.

- play modes: aside from All and Single, we've now also a "Loop" mode
  which repeats the selected song

- first MIDI song already selected after boot

- if you scroll the .MID page to the right side, you will find configuration
  options for MIDI ports assigned to the Rec/Play/Clock IN and Clock OUT functions

- a couple of minor bugfixes

## MIDIO128 V3.010

- MIDI Router: corrected editing of node entries from SCS

## MIDIO128 V3.009

- MIDI file player: in single mode the player now doesn't loop the song anymore

## MIDIO128 V3.008

- MIDI file player: accept invalid .mid files when they contain at least one valid track

- MIDI file player: selected All/Single mode stored in .MIO file

- MIDI file player: no auto-play if sequencer is stopped and the next file is selected

## MIDIO128 V3.007

- corrected SysEx output for LPC17

## MIDIO128 V3.006

- support for two MBHP_AINSER64 modules: up to 128 analog pins can be scanned!

- improved MIDI OUT throughput

## MIDIO128 V3.005

- fixed "out of memory" issue in MIDI player

## MIDIO128 V3.004

- MIDI router supports 16 nodes now! (previously only 8)

- added new MIOS terminal commands:
  - display network informations, modify network and OSC settings
  - display MIDI router informations, modify MIDI router settings

## MIDIO128 V3.003

- MSD mode (SD Card Reader) can now also be enabled with the "msd" command
  in MIOS Terminal

## MIDIO128 V3.002

- adaptions for new MIOS32 Bootloader V1.005
  You can safely enable the "fastboot" option of the bootloader, so that
  the application starts immediately after power-on

## MIDIO128 V3.001

- integrated MSD (Mass Storage Device) driver, so that SD Card can be accessed
  from a computer via USB (like from a SD Card Reader).

  Press SHIFT and hold MSD (3rd soft button) for two seconds to enable the driver.
  Your computer should automatically mount the SD Card.
  USB MIDI won't be available anymore.

  After disk operations, don't forget to unmount the SD Card on your computer
  first, thereafter disable MSD in the SHIFT menu.
  Thereafter USB-MIDI will be available again.

- added integrated MIDI monitor for USB/MIDI/OSC ports (-> "Mon." page)

- support for up to 8 analog inputs which are available at J5A and J5B
  of the MBHP_CORE_LPC17 module.

  Pins are disabled by default - once a MIDI port (such as USB1, OUT1
  or OSC1) has been assigned to the pin in the AIN page, or in an AIN entry
  of the .MIO file, the pin will send MIDI events on pot position changes.

## MIDIO128 V3.000

- initial version

## Wishlist

support for AINSER8 module: http://midibox.org/forums/topic/17813-ainser-problem/#entry163612
