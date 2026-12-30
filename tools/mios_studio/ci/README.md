# MIOS Studio tests

MIOS Studio runs on a computer, not on a MIOS32 core, so the memory checks
and compile tests of the MIOS32 applications don't apply here.

## `ci/test_install_desktop.sh <package>.tar.gz`

Linux only, runs in the GitHub workflow: unpacks the package, adds the menu
entry with `install_desktop.sh` (in a temporary home directory), validates it
and starts a dummy application through it, also from a folder with special
characters.

## `make test`

Builds the Debug version (`make debug`) and runs `ci/test_headless.sh`, which
tests the headless batch mode (`--batch` / `--headless`, see `../README.md`).

| Test | Hardware | Checks |
|---|---|---|
| help lists the headless option | none | `--help` prints the options |
| unknown option | none | error message, exit code 1 |
| unknown MIDI IN/OUT port, no dialog | none | error message, exit code 1, no dialog blocks the run |
| quit while MIDI messages arrive | none (MacOS, clang) | a virtual MIDI port (`midi_flood.c`) sends messages without a break: MIOS Studio quits without a crash |
| query the core | core | `--query` prints the core information, exit code 0 |
| terminal command | core | `--terminal=help` is sent, exit code 0 |
| missing .hex file, later jobs skipped | core | error, the following jobs are skipped, exit code 1 |
| missing .syx file / SD card file | core | error, exit code 1 |

Every call has a timeout (`MIOS_STUDIO_TEST_TIMEOUT`, default 30 seconds):
if MIOS Studio waits for a dialog, the test fails instead of hanging.

The tests with a core run only if `MIOS_STUDIO_TEST_PORT` is set to a part
of the MIDI port name, e.g.:

```sh
MIOS_STUDIO_TEST_PORT="MIDIbox SEQ" make test
```

Like the GUI, MIOS Studio stores the selected ports in its settings. The test
with the virtual MIDI port restores the settings afterwards.

Another binary can be tested with `ci/test_headless.sh <binary>`, e.g. the
Release build. Supported: MacOS and Linux (without display via `xvfb-run`).
The GUI has no automated tests: start it with `make run` and check it by hand.
