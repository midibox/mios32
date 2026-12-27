---
applyTo: "apps/controllers/midibox_ng_v1/**,apps/synthesizers/midibox_fm_v2_1/**"
description: "Open TODOs of MIDIbox NG and MIDIbox FM V2.1 (which uses a copy of the MIDIbox NG sources): proposals that still have to be tried and verified on hardware"
---

# MIDIbox NG and MIDIbox FM V2.1: open TODOs

Each entry is a **proposal, not a verified fix**. Assistants: don't implement
an entry unless the maintainer asks. Format and rules: see
`.github/instructions/README.md`, "TODO lists". Add new entries at the end and
keep the IDs.

---

## NG-TODO-1: possible deadlock between the terminal and loading files

- **Status:** open. Found by code review (2026-12-27), never observed.
- **Affected:** MIDIbox NG V1 and MIDIbox FM V2.1, all cores
- **Background:** two tasks take the same mutexes in the opposite order:
  - MIDIOUT, then SDCARD: `TERMINAL_Parse()` (all commands that access the SD
    card, e.g. `save`, `load`, `sdcard`), `TERMINAL_ParseFilebrowser()` and
    the script handler `MBNG_FILE_R_CheckRequest()`
  - SDCARD, then MIDIOUT:
    - `APP_Background()` (`app.c`) after an SD card has been inserted:
      `MBNG_FILE_LoadAllFiles()`, `MBNG_FILE_CreateDefaultFiles()` and
      `MBNG_EVENT_SelectedBankSet()` can reach
      `MBNG_MF_NotifyReceivedValue()` (motorfaders), in MIDIbox NG also
      `MBNG_KB_AllNotesOff()`
    - `MBNG_PATCH_Load()` (`mbng_patch.c`), if it isn't started by the
      terminal
    - MIDIbox NG only: `MBNG_EVENT_ExecMeta()` while reading a snapshot, and
      `MBNG_FILE_S_Periodic_1s()`, if the debug messages are enabled

  If both happen at the same time, each task waits for the other one
  forever: MIDI output, SD card and terminal are dead until the restart.
- **Proposal:** use the order MIDIOUT, SDCARD everywhere: take
  `MUTEX_MIDIOUT` before `MUTEX_SDCARD` in the functions listed above. The
  mutexes are recursive, so nested calls are fine. Drawback: MIDI output of
  other tasks waits while files are loaded; measure how long this takes.
- **Cost:** no RAM, a few bytes of flash.
- **How to try:** configure motorfaders or a keyboard, so that loading a
  patch takes `MUTEX_MIDIOUT`. Send `sdcard` repeatedly with MIOS Studio in
  batch mode, while patches are loaded at the control surface and the SD card
  is removed and inserted. Do this before the change (does it block?) and
  after it.
- **Done when:** the test above doesn't block the application, MIDI events
  aren't delayed noticeably while a patch is loaded, and the result is noted
  here with date and hardware.
