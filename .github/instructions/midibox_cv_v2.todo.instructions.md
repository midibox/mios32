---
applyTo: "apps/processing/midibox_cv_v2/**"
description: "Open TODOs of MIDIbox CV V2: checks which still have to be done on hardware"
---

# MIDIbox CV V2: open TODOs

Assistants: don't start an entry unless the maintainer asks. Format and rules: see
`.github/instructions/README.md`, "TODO lists". Add new entries at the end and keep the IDs.

---

## CV-TODO-1: measure the clock outputs with an oscilloscope

- **Status:** open (postponed by the maintainer, 2027-01-01)
- **Affected:** V2.001, all cores
- **Background:** the internal clock ran with 300 instead of 120 BPM, and the pulses were too short or missing (update
  rate 500 Hz). Fixed in V2.001, only tested in the emulation (`virtual/engine`: 48.1 Hz, 2.0 ms).
- **How to try:** with `hwcfg/standard/MBCV_HW.CV2` (`CLK_DOUT_SR 2`) clock 1 is available at output D6 of the second DOUT
  shift register, start/stop at D7. Start the clock (main page: `soft1`, the display shows STOP), 120 BPM. Repeat it with
  `set update_rate 1`, `5` (default) and `10` in the MIOS terminal.
- **Done when:** the scope shows the frequency and pulse width of the emulation with each update rate.

---

## CV-TODO-2: check the CV and gate outputs

- **Status:** open (postponed by the maintainer, 2027-01-01)
- **Affected:** V2.001, all cores
- **Background:** the code for the AOUT modules wasn't changed in V2.001, but it was only tested up to the gate outputs
  in the emulation (Renode has no AOUT module).
- **How to try:** AOUT module connected, `AOUT_IF` set in `MBCV_HW.CV2` and the `.CV2` configuration. Play notes via USB,
  measure the voltage of CV1 (1 V per octave) and the gate (D7 of `GATE_CV_DOUT_SR`) with the oscilloscope.
- **Done when:** pitch and gate follow the notes, also while patches are changed and encoders are turned.

---

## CV-TODO-3: create a missing patch bank on hardware

- **Status:** open (postponed by the maintainer, 2027-01-01)
- **Affected:** V2.001, all cores
- **Background:** since V2.001 the SD card is released after each patch while missing banks are created, and no critical
  section is used anymore. Tested in the emulation only (`virtual/boot`): the files existed on the card of the
  maintainer. `MBCV_B1.V2` on this card is incomplete (804026 instead of 2100258 bytes).
- **How to try:** ask the maintainer whether `MBCV_B1.V2` contains own patches. If not: delete it, restart the core, and
  operate the menu (`ai button`, `ai lcd`) while "Create Files" is displayed.
- **Done when:** the file has 2100258 bytes, the menu and the terminal answered meanwhile, and patch A128 can be loaded.
