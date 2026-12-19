---
description: "Build, test, run or install MIOS Studio (JUCE host application), or work on its sources"
---

Work on MIOS Studio in `tools/mios_studio`. Read
`.github/instructions/mios_studio.instructions.md` first: MIOS Studio is a
JUCE application for macOS, Linux and Windows, not MIOS32 firmware, so the
memory budget, cores and MIOS32 tests don't apply.

1. Check the environment:
   - platform (`uname -s`): macOS first, then Linux; Windows only with Visual
     Studio (`Builds/VisualStudio2017/MIOS_Studio.sln`), not from the
     `Makefile`
   - JUCE in `~/JUCE` (version in `~/JUCE/CMakeLists.txt` should match the
     one in the knowledge file); on macOS Xcode in `/Applications/Xcode.app`
   - if something is missing, say what and stop
2. Do what the request asks, from `tools/mios_studio` (`make help` lists the
   targets):
   - `debug` / `release` / no request: `make debug` or `make release`
   - `test`: `make test`; if a core is connected (look at the MIDI port list
     that the test prints, or ask), run it again with
     `MIOS_STUDIO_TEST_PORT=<port name part>`
   - `install`: `make install` (macOS; overwrites
     `/Applications/MIOS_Studio.app`, fails while MIOS Studio is running)
   - `run <options>`: `make run ARGS="<options>"`; for a command line run
     add `--batch`, otherwise the GUI opens
   - a change request: make the change as described in the knowledge file
     (Projucer for new files and settings, batch mode rules, line endings),
     then build Debug and run `make test`; for GUI changes also start
     `make run` and check the changed part by hand or ask the maintainer to
3. Report briefly: what was built or run, build errors and new warnings
   (the known warnings are listed in the knowledge file), the test results
   (passed/failed per test, with and without core), and what wasn't tested
   (e.g. Linux, Windows, GUI parts).
4. Don't commit, push or install unless asked. Don't edit generated files in
   `Builds/` and `JuceLibraryCode/` by hand. New facts about MIOS Studio go
   into `.github/instructions/mios_studio.instructions.md`.
