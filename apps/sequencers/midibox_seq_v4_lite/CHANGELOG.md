# MIDIbox SEQ V4 Lite Change Log

## MIDIboxSEQ V4L.099

- the version number matches with MIDIbox SEQ V4 again. Before, V4L.092 was displayed, also by newer
  builds

- the MIDIbox froze if OSC messages were received via Ethernet, and if the terminal command `backup`
  was entered

- sessions are created with the right quick selections for the track length. Before, all eight quick
  selections were "1" if such a session was opened with MIDIbox SEQ V4. To correct an existing
  session, enter these values in its MBSEQ_C.V4 file:
  `QuickSelLength 4 8 16 24 32 64 128 256`, `QuickSelLoopLength 4 8 12 16 16 32 32 32`,
  `QuickSelLoopLoop 1 5 9 13 1 1 17 25`

- **Performance improvement: patterns are loaded from SD Card about twice as fast!** The sequencer has
  to wait for a much shorter time during a pattern change (measured with MIDIbox SEQ V4 on a
  MBHP_CORE_STM32F4, depends on the SD Card)

- CV outputs: notes at MIDI channel 10, 11, 12, 14 and 15 of the port CV1 use their own pair of CV and
  gate outputs again. Only in V4L.097 and V4L.098 these pairs overlapped, so that two sequences at
  neighbouring channels (e.g. 9 and 10) disturbed each other. **Please check your cabling if you have
  used one of these two versions:**

  | MIDI channel | CV and gate outputs in V4L.097 and V4L.098 | CV and gate outputs now |
  |---|---|---|
  | 9 (note/velocity), 13 (velocity/note) | 1 and 2 | 1 and 2 (no change) |
  | 10 (note/velocity), 14 (velocity/note) | 2 and 3 | **3 and 4** |
  | 11 (note/velocity), 15 (velocity/note) | 3 and 4 | **5 and 6** |
  | 12 (note/velocity) | 4 and 5 | **7 and 8** |

- MIDI slave mode: improved synchronisation to an external MIDI clock
  - Start (FA): always starts at the beginning, even if a song position (F2) was received
    immediately before it
  - Song position (F2): no MIDI clocks are lost while the sequencer changes to the new position, and
    the position in the measure is kept when starting within a measure
  - Song position (F2): ignored in Master mode
  - Stop (FC): the sequencer doesn't fall behind the master anymore on Stop/Continue without song
    position
  - Stop (FC) immediately followed by Start: the Stop event is forwarded to the MIDI clock outputs
    as well
  - Clock (F8): events between two MIDI clocks (groove, echo, note lengths, ...) are played with a more
    accurate timing, they came up to 4 mS too early depending on the tempo
  - Clock (F8): the tempo is detected correctly at the start if the master doesn't send clocks
    while stopped
  - MBHP_CORE_LPC17: events received at MIDI IN2..IN4 were handled as if they were received at IN1.
    If the MIDI clock is received at IN2..IN4, this port has to be enabled as MIDI clock input now
    (terminal command `set mclk_in`)

- fixed hanging notes: very short notes on tracks with a fast clock divider (e.g. 64th notes), and
  sustained or glided notes of sequences which were made with MIDIbox SEQ V4

- MIDI clocks don't get lost anymore if the sequencer is blocked for a longer time (more than ca.
  290 mS at 140 BPM)

- IN-OUT forwarding with echo effect, and pressing STOP while the sequencer is already stopped: these
  functions can't disturb the running sequencer anymore

- MIDI IN, USB, Ethernet and the buttons were blocked for several seconds while a session was being
  copied or created (terminal commands `saveas` and `new`), and the MIDI clock was sent in bursts via USB

- the MIDIbox could freeze if patterns were changed while a session was being copied. Now the
  sequencer continues to play, and the new patterns are loaded once the SD Card is available again

- files of the current session which are uploaded with the MIOS Studio Filebrowser are taken over
  without a reset now: MBSEQ_C.V4 (settings), MBSEQ_G.V4 (grooves) and MBSEQ_BM.V4 (bookmarks).
  Please note: an uploaded MBSEQ_C.V4 replaces the current settings, e.g. tempo and MIDI ports, also
  while the sequencer is running. The selected patterns don't change

- MIOS Studio: an uploaded file could be missing on the SD Card, although the upload was reported as
  finished (e.g. if several files were uploaded in a row). If a file can't be written, MIOS Studio
  displays an error message now

- MIOS Studio: the answers to its commands aren't mixed with MIDI events anymore, which are sent to the
  same port at the same time

- terminal: buttons and playback were blocked, and the Ethernet connection could stop working, after
  a network/OSC command (`network`, `set dhcp`, `set osc_remote`, ...) or a CV command had been entered

- terminal: a command line longer than 99 characters is no longer executed truncated, it is
  rejected with an error message

- new terminal commands `ai ...` for AI assistants and scripts: read and change the steps, track
  settings and effects of a track, the tempo and the global scale (enter `ai help`). Changes can't be
  undone with `ai undo` in the Lite version. For tests, `ai button` and `ai enc` press buttons and turn
  the encoder

- MBHP_CORE_STM32F4: the terminal command `sdcard` works reliably with fast SD Cards, and it shows the
  correct name and size of the card

- Ethernet and OSC:
  - the MIDIbox could freeze if OSC messages were received while events were sent to an OSC port, and
    the received messages were forwarded to a MIDI port
  - MBHP_CORE_STM32F4 and MBHP_CORE_STM32 with Ethernet module (MBHP_ETH): some OSC messages got lost
    (about 1 to 3 %) if the MIDIbox and the computer were sending at the same time
  - if a received packet contains several messages, or SysEx, and the first part is answered via
    OSC, the remaining parts are no longer lost
  - if a received OSC message was answered or forwarded via OSC, an additional packet was sent to
    a wrong port
  - DHCP and OSC settings can be changed as often as desired. Before, OSC didn't work anymore after
    some repetitions of `set dhcp on`
  - with `set dhcp off`, a late answer of the DHCP server doesn't overwrite the static IP address anymore
  - MBHP_CORE_LPC17: fixed a memory error in the Ethernet driver, which could lead to a crash when
    the MIDIbox is switched on
  - known limitation: the MIDI clock isn't sent to the OSC ports, although it can be enabled for them
    with the terminal command `set mclk_out`

## MIDIboxSEQ V4L.098

- Humanizer: the settings which vary the velocity also vary CC values (this didn't work before)

- it's now possible to play note c-2 (0) by transposing a sequence to lower octaves

- sequences which were made with MIDIbox SEQ V4: the new LFO waveforms (inverted Sine/Triangle/Sawtooth)
  and the LFO clock divider option are played

## MIDIboxSEQ V4L.097

- CV outputs: notes at MIDI channel 10, 11, 12, 14 and 15 use other CV and gate outputs, which overlap
  (corrected in V4L.099, see the table there)

- synchronized pattern switches are now closer to the next measure

- sequences which were made with MIDIbox SEQ V4: the "First Channel" parameter of the Duplicate effect is
  considered in alternate/random modes

## MIDIboxSEQ V4L.096

- the buttons and LEDs keep their assignments if the SD Card is removed

- the AOUT port has been renamed to CV1

- sequences which were made with MIDIbox SEQ V4: the new parameter layer "Ctrl" is played, it changes
  track parameters

## MIDIboxSEQ V4L.095

- new terminal command `backup` creates a .tar file of the entire SD Card (experimental)

- AOUT: MIDI Channel 9..12/13..15 set the gate pins #1/3/5/7 (before: #1/2/3/4, **please check your
  cabling**). The gate pins #2/4/6/8 are set whenever the velocity is >100 (can be used as an accent
  trigger)

- new terminal command `dbg_record` prints the active notes which are recorded

## MIDIboxSEQ V4L.094b

- this version was created to match with the MIDIbox SEQ V4 build, there are no relevant changes

## MIDIboxSEQ V4L.094

- terminal commands `new` and `saveas`: the SESSIONS folder is created if it doesn't exist on the SD Card

## MIDIboxSEQ V4L.093

- MIDI IN is enabled for recording and IN-OUT forwarding by default now.
  In existing setups, please edit the SESSIONS/DEF_V4L/MBSEQ_C.V4 file:
  change `MIDI_BUS_Options 0 0x00` to `MIDI_BUS_Options 0 0x01`

- sequences which were made with MIDIbox SEQ V4: the alternative chords of the new parameter type
  "Chord3" are played

## MIDIboxSEQ V4L.092

- support for frontpanels which are connected to DIN/DOUT shift registers instead of the button/LED
  matrix. The appropriate HW configuration file can be found under hwcfg/srio_v4l/MBSEQ_HW.V4L

- sequences which were made with MIDIbox SEQ V4: track specific root note and scale layers are played,
  and the "Step Trigger" and "Note Last/First" options are considered. Steps of CC, Pitch Bend, Program
  Change and Aftertouch layers can be disabled, so that nothing is sent

## MIDIboxSEQ V4L.091

- fixed recording of chords, and the handling of the first step, if IN-OUT forwarding is disabled

- sequences which were made with MIDIbox SEQ V4: the new parameter types "Chord2" and "Aftertouch" are
  played

## MIDIboxSEQ V4L.090

- a sustained note is stopped if the new pattern doesn't play any step on this track

- BLM in keyboard mode: the keys are only transposed if the track is not in normal mode, and the selected
  root note is considered

## MIDIboxSEQ V4L.089

- IN-OUT forwarding: fixed hanging notes if Force-to-Scale or the Humanizer is enabled

- new terminal command `set din_testmode on` displays button and encoder movements

- an output delay can be defined for each MIDI port in the MBSEQ_C.V4 file of the session
  (`MIDI_OUT_MClock_Delay`, experimental)

- sequences which were made with MIDIbox SEQ V4: the new trigger layer "Roll Gate" is considered

## MIDIboxSEQ V4L.088

- new options in the MBSEQ_HW.V4L file: CV_GATE_SR1 and CLK_SR add CV gates and DIN clock/start
  signals to your MIDIbox

- BLM16x16+X: support for Mute and Solo at Extra Row Button #3 and #4 (BLM16x8+X: #1 and #2)

- added DETENTED4/DETENTED5 option for the BPM encoder in the MBSEQ_HW.V4L file

- sequences which were made with MIDIbox SEQ V4: the Robotizer effect and the new parameter layers
  "Nth1" and "Nth2" are played, and the glide function has been improved for polyphonic steps

## MIDIboxSEQ V4L.087

- various improvements for external BLMs with different dimensions
  (previously only BLM16x16+X was properly supported)

- sequences which were made with MIDIbox SEQ V4: the Program Change and Bank which are assigned to a
  track are sent on pattern changes

- MBHP_CORE_STM32F4: support for the bootloader "enforce_usb_device" flag

## MIDIboxSEQ V4L.086

- Step Recording: note length measurements now also working correctly when
  the sequencer is clocked in slave mode.

## MIDIboxSEQ V4L.085

- new parameter LiveKeepChannel in MBSEQ_C.V4 file to change the MIDI forwarding function
  so that the MIDI channel won't be changed according to the selected sequence, but will
  be kept.

- clock divider (configured while pressing the Tempo button) handled correctly for PitchBend and CC tracks

## MIDIboxSEQ V4L.082

- CLEAR button now allows to clear individual tracks with the GP buttons:
  - CLEAR+SEQ1: clear entire Seq1 + configuration (\*)
  - CLEAR+SEQ2: clear entire Seq2 + configuration (\*)
  - CLEAR+GP1: clear note triggers (values are kept but not played)
  - CLEAR+GP2: reset velocity values to 64
  - CLEAR+GP3: reset note length values to half step
  - CLEAR+GP4: clear Track 4 (Pitchbend + last CC lines)
  - CLEAR+GP5: clear CCs of Track 5
  - CLEAR+GP6: clear CCs of Track 6
  - CLEAR+GP7: clear CCs of Track 7
  - CLEAR+GP8: clear CCs of Track 8
  Same for GP9..16 for Seq2

  (\*) track configuration won't be changed if 'PasteClrAll' set to 0 in MBSEQ_GC.V4 file

- changed the track and layer assignment algorithm for CCs in recording mode:
  Previously new CC lines were recorded into Track 4, Layer B upwards.

  Now they are assigned the following way:
  - 1st CC line is recorded into Track 5, Layer A
  - 2nd CC line is recorded into Track 6, Layer A
  - 3rd CC line is recorded into Track 7, Layer A
  - 4th CC line is recorded into Track 8, Layer A
  - 5th CC line is recorded into Track 8, Layer B
  - 6th CC line is recorded into Track 8, Layer C
  - 7th CC line is recorded into Track 8, Layer D
  - 8th CC line is recorded into Track 7, Layer B
  - 9th CC line is recorded into Track 7, Layer C
  - 10th CC line is recorded into Track 7, Layer D
  - 11th CC line is recorded into Track 6, Layer B
  - 12th CC line is recorded into Track 6, Layer C
  - 13th CC line is recorded into Track 6, Layer D
  - 14th CC line is recorded into Track 5, Layer B
  - 15th CC line is recorded into Track 5, Layer C
  - 16th CC line is recorded into Track 5, Layer D
  - 17th CC line is recorded into Track 4, Layer B
  - 18th CC line is recorded into Track 4, Layer C
  - 19th CC line is recorded into Track 4, Layer D
  Same for Track 12..16 for Seq2

  Advantage: if only a few CC lines are recorded, we've dedicated tracks
  for PitchBend and CCs (Track 4-8, Layer A) which can be individually muted
  and cleared.
  Additional CCs populate the remaining layers from Track 8 backwards, so that
  PitchBend remains an individual track if not more than 17 CC lines are recorded.

## MIDIboxSEQ V4L.081

- added USB MIDI workaround for Windows

## MIDIboxSEQ V4L.079

- added new MIOS Terminal commands:
  new, saveas, save, load, delete, session, sessions

  Similar to "the big brother" MIDIbox SEQ V4, you are now able to create multiple
  sessions on SD Card, or to create a backup of your current session.

## MIDIboxSEQ V4L.076

- the MIDI router forwards SysEx messages regardless if channels are filtered,
  or "All" is used. It's ensured that messages are only sent once if multiple
  router nodes forward to the same destination port.

## MIDIboxSEQ V4L.075

- MIDI remote keyboard function now also deactivated when Note On with velocity 0 received

## MIDIboxSEQ V4L.074

- added "set rec_quantisation" command to set the quantisation used for
  recording Note On/Off events from MIOS Terminal.

## MIDIboxSEQ V4L.073

- bugfix for "single_usb" option

- Martijn adapted the MIDI Remote Keyboard functions for MBSEQV4L
  The key assignments are documented in doc/mbseq_lite_remote_functions.pdf

## MIDIboxSEQ V4L.072

- support for the "single_usb" option, which can be enabled with the
  bootloader update application V1.012 ("set usb_single 1")

  Use this option if you are working with a Windows PC which can't handle
  the 4 USB ports correctly (e.g. stucking MIDI, Filebrowser operations are failing, etc.)

## MIDIboxSEQ V4L.071

- enabled 4 USB-MIDI ports

## MIDIboxSEQ V4L.069

- USB MSD driver: changed endpoint to avoid conflict with MIDI driver.
  Note that it's still not possible to use MSD and MIDI in parallel,
  but Windows and MacOS should accept the connection (again).

- corrected tap tempo function

## MIDIboxSEQ V4L.068

- support for GM5 driver under Windows.
  MacOS and Linux users: just install this update, no additional changes required.
  Windows users:
  - upload the application with MIOS Studio
  - close MIOS Studio
  - install the GM5 driver which can be downloaded from http://www.ucapps.de/mios32_download.html
  - start MIOS Studio -> 4 "GM5" USB ports should be visible

## MIDIboxSEQ V4L.067

- USB device settings have been changed.
  IMPORTANT: please install MIOS32 Bootloader V1.010 before uploading
  the application! Otherwise code upload via USB won't work anymore!
  (Backup: upload via MIDI IN1/OUT1)

- support for MIOS Filebrowser, which will be part of MIOS Studio 2.4

## MIDIboxSEQ V4L.064

- corrected tap tempo function

## MIDIboxSEQ V4L.059

- fixed stack overflow which happened when incoming OSC messages were forwarded
  to OSC in Live mode (they are now automatically filtered to avoid feedback loops)

## MIDIboxSEQ V4L.058

- corrected SysEx output for LPC17

## MIDIboxSEQ V4L.057

- improved MIDI OUT throughput

## MIDIboxSEQ V4L.056

- the step lengths (clock divider) can now be configured in new "Tempo" page
  (press Tempo button)
  Following step lengths are available:
  GP button 1..7: 64th, 32th, 16th (default), 8th, 4th, 2th, 1
  GP button 9..15: 64T, 32T, 16T, 8T, 4T, 2T, 1T (triplets)
  The tracks will be automatically re-synchronized to the measure on divider changes.

## MIDIboxSEQ V4L.055

- LPC17 build: optimized MIDI IN handling

- LPC17 build: MIDI clock can now be received over MIDI IN1..4

- SysEx forwarding via MIDI router working (again)

- MIDI router supports 16 nodes now! (previously only 8)

- added new MIOS terminal commands:
  - display network informations, modify network and OSC settings
  - display MIDI router informations, modify MIDI router settings
  - change BLM port remotely
  - "store" and "restore" the session remotely

- it's now possible to set the loop point of a track:
  press&hold the LENGTH button, thereafter select the loop point with a GP button.

- BLM now supports Lemur on iPad
  Example configuration (we assume that iPad IP address is 192.168.1.110):
  - set osc_remote 3 192.168.1.110
  - set osc_local_port 3 8000
  - set osc_remote_port 3 8000
  - set osc_mode 3 1
  - set blm_port OSC3
  - store
  These commands can be entered in MIOS terminal
  On your iPad, set the IP address of your MIDIbox with port 8000

- BLM now allows to record MIDI notes in the keyboard page

## MIDIboxSEQ V4L.052

- initial version (aligned with MIDIbox SEQ V4.052)

## Wishlist (TODO)

- https://forum.midibox.org/t/drum-mode-seqv4l/17211

I understand the SeqV4 has the option to run a track in 'drum mode' to trigger up to sixteen different sounds.
Would it be possible to modify the firmware to be in this mode, and just use one of the buttons as a part selector?
(I was thinking the Echo/LFO ones would be less useful for something that just acted like a simple trigger sequencer).
