---
description: "Run the MIOS32 memory check for an application and explain the result"
---

Run the MIOS32 memory check and report the result.

1. Find the application: use the one named in the request, or else the
   application folder of the currently open file (`apps/<category>/<app>`).
   For MIDIbox SEQ V4, check `apps/sequencers/midibox_seq_v4` and
   `apps/sequencers/midibox_seq_v4_lite` together.
2. From the repository root run:
   `bin/ci_memcheck.sh <app-dir> [<app-dir> ...]`
   (needs bash, perl and `arm-none-eabi-gcc` 12.3.Rel1 in PATH). It builds
   the priority cores MBHP_CORE_STM32F4 and MBHP_CORE_LPC17. Add `--all-cores`
   only for a release or when the other cores are asked for.
   (`make test` in the application folder runs this check and the
   app's other tests.)
3. Report briefly:
   - per core: flash and RAM free, the change against the baseline, and
     whether there are new compiler warnings
   - whether the check passed; on growth, which build grew and by how much
   - task stack warnings that are new or worse than the known findings in the
     application's `.github/instructions/<app>.instructions.md`, judged on
     MBHP_CORE_STM32F4; on MBHP_CORE_STM32 (STM32F103) and MBHP_CORE_LPC17
     worst-case overruns are accepted
4. Don't change code or baselines. If growth looks intended, say that the
   maintainer can accept it with `bin/ci_memcheck.sh --update <app-dir>` and
   should commit the new `ci/memusage_baseline.txt` with a reason.
