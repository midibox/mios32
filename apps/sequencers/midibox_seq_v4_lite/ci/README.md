# Tests of MIDIbox SEQ V4 Lite

Run them before you commit a change:

```
source ../../../source_me_MBHP_CORE_STM32F4   # in bash, from this application folder
make test          # compile tests: MBHP_CORE_STM32F4 and MBHP_CORE_LPC17
make test-all      # also MBHP_CORE_STM32 (STM32F103), e.g. before a release
make test-virtual  # virtual prototype (no tests yet)
make test-device   # physical device (no tests yet)
```

V4 Lite uses most of the code of `../midibox_seq_v4` and its CI
configuration (`ci.cfg` includes `../midibox_seq_v4/ci/ci.cfg`). See
`../midibox_seq_v4/ci/README.md` for requirements and details.

| Level | Test | Checks | Fails when |
|---|---|---|---|
| compile | `tests/compile/memcheck.sh` | Builds the application per core and compares flash, RAM and the number of compiler warnings with `memusage_baseline.txt`; prints the static task stack estimates | a build fails, flash or RAM grew, or there are new compiler warnings |

Update the baseline only for an intended change, with
`bin/ci_memcheck.sh --all-cores --update apps/sequencers/midibox_seq_v4_lite`
(from the repository root), and give the reason in the commit message.
