# MIDIbox CV V2 Change Log

## MIDIbox CV V2.001

**Please check after the update:**

- **The tempo of the internal clock is correct now.** Before, the internal clock was 2.5 times too fast:
  with the setting 120 BPM it ran with 300 BPM. If you chose a slow setting to compensate this,
  please change it. The tempo also stays the same when the update rate is changed.
- **MIDI port IN1 (and OSC1) has its own switch.** Before, notes from IN1 were switched on and off together
  with USB1. If a CV channel doesn't react on notes from IN1 anymore, please enable this port in the menu.

New:

- New command `ai` in the MIOS terminal: press buttons, turn encoders and read the display remotely. It's
  made for AI assistants and scripts, e.g. for automatic tests. Enter `ai help` for more information.

Corrections:

- The patches of bank B, C and D can be loaded. Before, they could only be stored.
- Patch A002 isn't selected anymore directly after power-on.
- If a patch can't be loaded, e.g. because the SD Card is missing, a message is displayed.
- MIDI, the menu and the buttons continue to work while the patch banks are created on a new SD Card.
  Before, they stood still until all files were written. The display shows "Create Files" meanwhile. This takes a while, please
  don't switch off the MIDIbox as long as the message is displayed. Patches can be stored once it has disappeared.
- Incomplete patch banks are completed after power-on, e.g. if the MIDIbox has been switched off while "Create Files"
  was displayed. Before, the missing patches could never be loaded. Existing patches aren't changed.
- DIN clock outputs: the pulse has the configured length. Before, it was too short, and there was no pulse at all
  with the lowest update rate.
- Encoders of the LRE modules: the speed is adapted to the value range of the parameter. Before, the speed
  of another encoder was changed.
- LED rings and RGB LEDs show the right position if the smallest value of an encoder isn't 0.
- Keyboard buttons (`BUTTON_KEYBOARD_*`): a hanging note isn't possible anymore, and keys without assignment
  in `MBCV_HW.CV2` don't react on the first button anymore.
- MIDI data which is sent at the same time, e.g. a parameter dump while an encoder is moved, isn't mixed
  anymore.
- The MIDIbox can't freeze anymore if OSC messages are received while the SD Card is used.
- MBHP_CORE_STM32F4 and MBHP_CORE_STM32 with MBHP_ETH module: the SD Card and the Ethernet module don't disturb each other
  anymore.
- Wrong lines in `MBCV_HW.CV2` and in the global configuration file (`*.CV2`) are ignored with a message in the MIOS
  terminal. Before, some of them could crash the application.

## MIDIbox CV V2.000

- initial version
