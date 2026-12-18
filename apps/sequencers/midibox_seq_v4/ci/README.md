# Tests of MIDIbox SEQ V4

Run them before you commit a change:

```
source ../../../source_me_MBHP_CORE_STM32F4   # in bash, from this application folder
make test          # compile tests: MBHP_CORE_STM32F4 (V4+) and MBHP_CORE_LPC17
make test-all      # also MBHP_CORE_STM32 (STM32F103), e.g. before a release
make test-virtual  # virtual prototype (no tests yet)
make test-device   # physical device (no tests yet; set MIOS32_TEST_DEVICE)
```

Requirements: bash, perl, make and the Arm GNU Toolchain 12.3.Rel1
(`arm-none-eabi-*`) in PATH. The builds are done in a temporary folder;
`project.hex` and `project_build/` of this folder are not touched.
A change in `core/` affects MIDIbox SEQ V4 Lite as well: run `make test` in
`../midibox_seq_v4_lite` too.

## Tests

| Level | Test | Checks | Fails when |
|---|---|---|---|
| compile | `tests/compile/memcheck.sh` | Builds the application per core and compares flash, RAM and the number of compiler warnings with `memusage_baseline.txt`; prints the static task stack estimates | a build fails, flash or RAM grew, or there are new compiler warnings |
| virtual | (planned) | e.g. boot message on the LCD, button press changes the page, MIDI note out | |
| device | (planned) | e.g. boot message, terminal `system`/`memory` (minimum free heap), real stack use of the tasks (SEQ-TODO-1) | |

The virtual prototype and the device tests are planned in
`.github/instructions/mios32.todo.instructions.md` (MIOS32-TODO-2, -3) in the
repository root.

## Files

- `ci.cfg`: cores, the tasks and the function-pointer calls for the stack
  estimate (also used by V4 Lite)
- `memusage_baseline.txt`: values of the last agreed state. Update it only
  for an intended change, with
  `bin/ci_memcheck.sh --all-cores --update apps/sequencers/midibox_seq_v4`
  (from the repository root), and give the reason in the commit message.
- `tests/<level>/`: the tests, `bin/`: helper scripts of these tests (none yet)

How the tests work and how to add one: `bin/ci_run_tests.sh` and "Tests" in
`.github/instructions/mios32.instructions.md` in the repository root.
