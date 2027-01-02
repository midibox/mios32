---
applyTo: "apps/processing/midibox_cv_v2/**"
description: "TODOs of MIDIbox CV V2: results of the checks on hardware"
---

# MIDIbox CV V2: open TODOs

Assistants: don't start an entry unless the maintainer asks. Format and rules: see
`.github/instructions/README.md`, "TODO lists". Add new entries at the end and keep the IDs.

---

## CV-TODO-1: measure the clock outputs with an oscilloscope

- **Status:** done (2027-01-02, V2.001), measured by the maintainer on a MBHP_CORE_STM32F4.
- **Result:** 48 Hz at 120 BPM with `set update_rate 1`, `5` and `10`, as in the emulation. Pulse width 2 ms with `5`,
  1.8 to 2 ms with `1` and `10`. All 7 clock outputs send the same frequency (same default divider). The start/stop
  output was seen too; stopping and starting the clock was not tested.
- **Affected:** V2.001, all cores
- **Background:** the internal clock ran with 300 instead of 120 BPM, and the pulses were too short or missing (update
  rate 500 Hz). Fixed in V2.001, only tested in the emulation (`virtual/engine`: 48.1 Hz, 2.0 ms).
- **How to try:** with `hwcfg/standard/MBCV_HW.CV2` (`CLK_DOUT_SR 2`) clock 1 is available at output D6 of the second DOUT
  shift register, start/stop at D7. The clock runs after power-on
  (main page: the display shows STOP, `soft1` stops it), 120 BPM. Repeat it with
  `set update_rate 1`, `5` (default) and `10` in the MIOS terminal.
- **Done when:** the scope shows the frequency and pulse width of the emulation with each update rate.

---

## CV-TODO-2: check the CV and gate outputs

- **Status:** done (2027-01-02, V2.001), measured by the maintainer on a MBHP_CORE_STM32F4 with MBHP_AOUT (MAX525).
- **Result:** CV1 follows the notes with 1 V per octave (notes 24, 36, 48, 60, 72 = 2 to 6 V), the gate is at D7 of
  `GATE_CV_DOUT_SR`. Five patch changes during a held note interrupt neither the gate nor the voltage.
  Not measured: the voltages of CV2 to CV8, other AOUT modules, other cores, turning encoders while notes are played.
- **Note for tests:** in the default patch all 8 channels receive MIDI channel 1, so a note switches all gates. A new note
  while another one is held switches the gate off for one update cycle (0.4 ms at the default rate): this is intended
  (retrigger).
- **Affected:** V2.001, all cores
- **Background:** the code for the AOUT modules wasn't changed in V2.001, but it was only tested up to the gate outputs
  in the emulation (Renode has no AOUT module).
- **How to try:** AOUT module connected, `AOUT_IF` set in `MBCV_HW.CV2` and the `.CV2` configuration. Play notes via USB,
  measure the voltage of CV1 (1 V per octave) and the gate (D7 of `GATE_CV_DOUT_SR`) with the oscilloscope.
- **Done when:** pitch and gate follow the notes, also while patches are changed and encoders are turned.

---

## CV-TODO-3: create a missing patch bank on hardware

- **Status:** done (2027-01-02, V2.001), tested on a MBHP_CORE_STM32F4. Found CV-TODO-4.
- **Result:** `MBCV_B1.V2` with 2100258 bytes was created in 29.5 s, patch A128 can be loaded. All
  125 terminal commands sent meanwhile were answered, but often only after ca. 0.4 s (max. ca. 2 s).
  Afterwards the patches of the maintainer were written back to the card (A1 to A3 with own values).
- **Affected:** V2.001, all cores
- **Background:** since V2.001 the SD card is released after each patch while missing banks are created, and no critical
  section is used anymore. Tested in the emulation only (`virtual/boot`): the files existed on the card of the
  maintainer. `MBCV_B1.V2` on this card is incomplete (804026 instead of 2100258 bytes).
- **How to try:** ask the maintainer whether `MBCV_B1.V2` contains own patches. If not: delete it, restart the core, and
  operate the menu (`ai button`, `ai lcd`) while "Create Files" is displayed.
- **Done when:** the file has 2100258 bytes, the menu and the terminal answered meanwhile, and patch A128 can be loaded.

---

## CV-TODO-4: changes made while the patch banks are created get into the default patches

- **Status:** done (2027-01-02, V2.001), tested in the emulation (`virtual/boot`, fails with the old code) and on a
  MBHP_CORE_STM32F4: all 128 patches are identical although settings were changed during the whole time.
- **Affected:** V2.001 (not released yet), all cores. Not before: no task was executed until all files were written.
- **Background:** `MBCV_FILE_CreateDefaultFiles()` stores the current settings 128 times with
  `MBCV_FILE_B_PatchWrite()`. Since V2.001 buttons, encoders and MIDI work meanwhile (ca. 30 s per bank). Whatever
  is changed gets into all following patches: with the menu operated, the patches from A028, A073 and A108 on
  differed from the first ones.
- **Solution:** the current settings are only stored once, as the first patch. `MBCV_FILE_B_PatchCopy()` copies it
  in the file to all other slots, also of the next banks (existing `patch_buffer`, no additional RAM, 320 bytes of
  flash). `MBCV_PATCH_Store()` returns an error as long as "Create Files" is displayed ("store FAILED!").
- **Limits:** a setting which is changed in the first 1 to 2 seconds after power-on, before the first patch is
  written, gets into all patches of a new bank (as in the versions before).
  If the MIDIbox is switched off while a bank is created, the file stays incomplete (solved by CV-TODO-5).
- **How to try:** delete a `MBCV_B<n>.V2`, restart the core, change values with the encoders while "Create Files" is
  displayed, then compare the patches in the file.
- **Done when:** all 128 patches of a new bank are identical although values have been changed meanwhile (new check in
  `virtual/boot`, and on hardware).

---

## CV-TODO-5: incomplete patch banks are never completed

- **Status:** done (2027-01-02, V2.001), tested in the emulation (`virtual/boot`, fails with the old code) and on a
  MBHP_CORE_STM32F4 with a bank of 49 patches, also with a restart while it was completed.
- **Affected:** all versions before, all cores
- **Background:** if the MIDIbox is switched off while "Create Files" is displayed, the bank file contains less than 128
  patches. The file was accepted after the next start, the missing patches couldn't be loaded.
- **Solution:** `MBCV_FILE_B_NumPatchesInFile()` gets the number of patches from the size of the file.
  `MBCV_FILE_CreateDefaultFiles()` adds the missing ones as copies of the last existing patch, normally a default patch.
  The current settings can't be taken: patch A001 has already been loaded. 160 bytes of flash, no additional RAM.
- **Limits:** if the last existing patch has been changed by the user, the added patches are copies of it.
- **Done when:** the bank is complete after the start, and the existing patches haven't been changed.
