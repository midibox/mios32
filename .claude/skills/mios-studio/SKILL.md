---
name: mios-studio
description: "Build, test, run, install or release MIOS Studio (JUCE host application in tools/mios_studio; release = new version, packages for Linux, macOS and Windows on the website), or work on its sources"
argument-hint: "[debug|release|test|install|run <options>|packages|<change request>]"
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
   - `debug` / `release` / no request: `make debug` or `make release` (only a
     local Release build)
   - `packages`, "release a new version", "publish the binaries": see
     "Release packages" below
   - `test`: `make test`; if a core is connected (look at the MIDI port list
     that the test prints, or ask), run it again with
     `MIOS_STUDIO_TEST_PORT=<port name part>`
   - `install`: `make install` (macOS; overwrites
     `/Applications/MIOS_Studio.app`, fails while MIOS Studio is running)
   - `run <options>`: `make run ARGS="<options>"`; for a command line run
     add `--batch`, otherwise the GUI opens
   - an upload (`--upload_hex`): first `--batch --query` and compare its
     `Board: MBHP_CORE_...` line with the board the `.hex` was built for;
     never upload a `.hex` for another board; another application for the
     same board is allowed (skill `device-upload`)
   - testing a firmware change on a physical device (headless,
     `make upload` / `make test-device` in the app folder): run the virtual
     prototype first (`make test-virtual`): the firmware must boot and answer
     terminal commands there. Upload only if that passes. A firmware that
     hangs during initialisation can't be updated any more without opening
     the MIDIbox and pressing the bootloader button (skill `device-upload`)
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

## Release packages

`make packages` (`releases/release.sh`) builds Linux, macOS and Windows on
GitHub from `master` (workflow `.github/workflows/mios_studio_build.yml`),
checks the packages and copies them to the download folder of the website,
`~/Sites/ucapps/mios_studio`. No binaries have to be built locally. A request
to create a release covers all steps; otherwise ask before the merge and
before the packages are copied.

1. **Version**, on a topic branch: increment it in `src/version.h` and
   `version=` in `mios_studio.jucer` (CRLF file), then regenerate the build
   setups:
   `~/JUCE/Projucer.app/Contents/MacOS/Projucer --resave "$PWD/mios_studio.jucer"`.
   `git grep` for the old version must find nothing in `Builds/`,
   `JuceLibraryCode/JuceHeader.h` and `src/`. If the diff of
   `project.pbxproj` is large, Xcode had re-saved the file: compare the
   settings (`plutil -convert json`), not the lines.
2. **Test**: `make test` and `make release`.
3. **Merge** into master and push (skill `github-release`): the packages are
   always built from `master` on GitHub, never from local changes.
4. **Rehearsal** in the background (takes about 6 minutes or longer, macOS
   runners can be scarce): `make packages ARGS="--dry-run"` builds and checks,
   but copies nothing. It prints the run ID.
5. **Copy** the packages of this run: `make packages ARGS="--run <id>"`.
   `make packages` without options does steps 4 and 5 in one go.
   Existing packages are not overwritten: to release the same version again,
   use `--rev r2` (adds `_r2` to all three names), or `--overwrite` if the
   maintainer asks to replace them.
6. **Website**: links, requirements and changelog are not changed by the
   script. They belong to the repository `~/Sites/ucapps` (skill `ucapps-web`
   there).
7. **Report**: run ID, commit, the three files, and what wasn't tested. The
   workflow runs the headless tests on Linux and macOS only; Windows, the GUI
   and MIDI with a core need a manual check.

Requirements of the packages (mention changes, users notice them):

| Package | Needs |
|---|---|
| `MIOS_Studio_<version>.app.zip` | macOS 13, Intel or Apple Silicon; ad-hoc signed only (Gatekeeper warning) |
| `MIOS_Studio_<version>.zip` | 64bit Windows, Visual C++ Redistributable 2015-2022 (x64) |
| `MIOS_Studio_<version>.tar.gz` | 64bit Linux as recent as the Ubuntu version of the workflow (24.04) |

If something fails:
- `HTTP 403 ... personal access token`: the token of `gh` needs the permission
  *Actions: Read and write*; the user changes it, never an assistant.
- macOS job cancelled with "not acquired by Runner": GitHub had no free
  Apple Silicon runner. `gh run rerun <id> --failed`, wait for it, then
  `make packages ARGS="--run <id>"`. If this happens often, use
  `macos-26-intel` in the workflow (tested, universal app as well, about
  twice as slow).
- To test a change of the workflow before the merge: add a temporary `push`
  trigger for the topic branch, check the run with `--dry-run --run <id>` (it
  accepts other branches), and remove the trigger before the merge.
