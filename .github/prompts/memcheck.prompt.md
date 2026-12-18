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
   (needs bash, perl and `arm-none-eabi-gcc` 12.3.Rel1 in PATH; takes up to a minute).
3. Report briefly:
   - per core: flash and RAM free, and the change against the baseline
   - whether the check passed; on growth, which build grew and by how much
   - task stack warnings that are new or worse than the known findings in the
     application's `.github/instructions/<app>.instructions.md`
4. Don't change code or baselines. If growth looks intended, say that the
   maintainer can accept it with `bin/ci_memcheck.sh --update <app-dir>` and
   should commit the new `memusage_baseline.txt` with a reason.
