# AI assistance in MIOS32

This repository carries shared knowledge, skills and checks for AI coding
assistants: **Claude Code** and **GitHub Copilot** (VS Code). Both tools read
the same files, so a rule or finding is written once and used by both.

> **Status**
> - The AI content was created and is used with **Claude Code**. It follows
>   the GitHub Copilot conventions (`.github/copilot-instructions.md`,
>   `*.instructions.md`, `*.prompt.md`) and should work with **Copilot**,
>   but this is **untested**. Please report what works and what doesn't.
> - The AI-based flows (scripts, VS Code tasks, skills) have only been tested
>   on **macOS** so far. Tools must run on macOS. Also consider **Linux** and
>   **Windows**, in this order: the GitHub workflow runs on Ubuntu, and
>   Windows users need a bash environment (Git Bash, MSYS2 or WSL), untested.
>   Keep every change compatible: bash and perl only, no macOS-only commands
>   or flags (e.g. BSD `sed -i ''`), and no zsh-specific syntax.

## Ground rules

A few major applications (e.g. MIDIbox SEQ V4) are at the edge of the RAM
and flash of their core. Assistants and users follow the maintainer's rules in
[.github/copilot-instructions.md](.github/copilot-instructions.md). In short:

- Memory comes first. Ask the maintainer before any change that needs more RAM.
- Core priority: MBHP_CORE_STM32F4 first (`source_me_MBHP_CORE_STM32F4`),
  then MBHP_CORE_LPC17. Other cores are nice to have (releases, on demand).
- Every change is tested with `make test` in the application folder.
- Uploads to a MIDIbox: only a build for the board the device reports
  (`MIOS_Studio --batch --query`, line `Board: MBHP_CORE_...`). AI
  assistants run the virtual prototype first and upload only if the
  firmware boots and answers terminal commands there (see below).
- Analysis is not change. Proposed fixes become TODOs that someone has to
  verify on hardware.

## Where things are

| What | Where |
|---|---|
| General MIOS32 knowledge (cores, build, memory, tasks, safety rules for devices) | [.github/instructions/mios32.instructions.md](.github/instructions/mios32.instructions.md) |
| Knowledge per application | `.github/instructions/<app>.instructions.md`, e.g. [MIDIbox SEQ V4](.github/instructions/midibox_seq_v4.instructions.md) |
| Knowledge about MIOS Studio (host tool, JUCE) | [.github/instructions/mios_studio.instructions.md](.github/instructions/mios_studio.instructions.md) |
| Open TODOs per application (to be tried and verified) | `.github/instructions/<app>.todo.instructions.md`, e.g. [MIDIbox SEQ V4](.github/instructions/midibox_seq_v4.todo.instructions.md) |
| How to add knowledge for another application | [.github/instructions/README.md](.github/instructions/README.md) |
| Procedures (tests, uploads, memory check, review, app setup, MIOS Studio, GitHub release) | [.claude/skills](.claude/skills), see "Skills" |
| Entry points for Claude Code | [CLAUDE.md](CLAUDE.md) and `CLAUDE.md` in application folders (imports the files above) |

## Skills

Procedures are skills in [.claude/skills](.claude/skills), one folder each
with a `SKILL.md`. Claude Code and GitHub Copilot both read them: start one
with `/<name>`, or the assistant loads it when the task matches its
description.

| Skill | Command | Purpose |
|---|---|---|
| [app-tests](.claude/skills/app-tests/SKILL.md) | `/app-tests [app-dir] [level]` | Run and write tests (`make test`, compile/virtual/device levels, static check, baselines, CI) |
| [device-upload](.claude/skills/device-upload/SKILL.md) | `/device-upload [app-dir]` | Upload to a physical MIDIbox and run device tests: board check, virtual prototype first |
| [memcheck](.claude/skills/memcheck/SKILL.md) | `/memcheck [app-dir ...]` | Build, compare flash/RAM with the baseline, judge the stack estimates |
| [gen-review](.claude/skills/gen-review/SKILL.md) | `/gen-review [app-dir]` | Write the AI part of an application review: purpose and architecture infographics, texts |
| [app-setup](.claude/skills/app-setup/SKILL.md) | `/app-setup [app-dir]` | Prepare an application: knowledge file, tests, Makefile header, Markdown docs, `release.sh`, VS Code, review |
| [mios-studio](.claude/skills/mios-studio/SKILL.md) | `/mios-studio [debug\|release\|test\|install\|run <options>\|<change>]` | Build, test, run or install MIOS Studio (JUCE host application for macOS, Linux, Windows), or change its sources |
| [osc-setup](.claude/skills/osc-setup/SKILL.md) | `/osc-setup [problem]` | Configure and debug OSC and Ethernet of a connected MIDIbox in the MIOS terminal. For users: the folder works without the rest of the repository, MIOS Studio is enough |
| [hw-troubleshooting](.claude/skills/hw-troubleshooting/SKILL.md) | `/hw-troubleshooting [problem]` | Find out step by step why buttons, encoders, LEDs, LCD, SD card or MIDI of a MIDIbox don't work, or why it hangs. For users: MIOS Studio is enough for most steps |
| [github-release](.claude/skills/github-release/SKILL.md) | `/github-release [branch]` | Release a change on GitHub: commit on the topic branch, merge into master, push, delete the branch, follow CI (no GitHub Releases entry, no tag) |
| [seq-compose](apps/sequencers/midibox_seq_v4/.claude/skills/seq-compose/SKILL.md) | `/seq-compose [track] <request>` | MIDIbox SEQ V4 (app folder skill): compose and change tracks of a connected sequencer via the terminal commands `ai ...` and `tools/mios32_terminal` |
| [seq-overview](apps/sequencers/midibox_seq_v4/.claude/skills/seq-overview/SKILL.md) | `/seq-overview [file]` | MIDIbox SEQ V4 (app folder skill): regenerate the application overview (SVG, user point of view) on www.ucapps.de/midibox_seq.html, source `ucapps/midibox_seq.md` in the mios8 repo |
| [seq-lite-overview](apps/sequencers/midibox_seq_v4_lite/.claude/skills/seq-lite-overview/SKILL.md) | `/seq-lite-overview [file]` | MIDIbox SEQ V4 Lite (app folder skill): regenerate the application overview (SVG, user point of view) on www.ucapps.de/midibox_seq_lite.html, source `ucapps/midibox_seq_lite.md` in the mios8 repo |
| [ng-overview](apps/controllers/midibox_ng_v1/.claude/skills/ng-overview/SKILL.md) | `/ng-overview [file]` | MIDIbox NG (app folder skill): regenerate the application overview (SVG, user point of view) on www.ucapps.de/midibox_ng.html, source `ucapps/midibox_ng.md` in the mios8 repository |
| [midio128-overview](apps/controllers/midio128_v3/.claude/skills/midio128-overview/SKILL.md) | `/midio128-overview [file]` | MIDIO128 V3 (app folder skill): regenerate the application overview (SVG, user point of view) on www.ucapps.de/midio128.html, source `ucapps/midio128.md` in the mios8 repository |

Skills that belong to one application are in its folder
(`<app>/.claude/skills/<name>/`); assistants find them when the application
folder is opened as the workspace.

New skills: create `.claude/skills/<name>/SKILL.md` (see
[.github/instructions/README.md](.github/instructions/README.md), "Instructions or skill?").

## Agents

There are no project-specific agents yet. Claude Code's built-in agents
work well here. Use *Explore* for searches across `mios32/`, `modules/` and
`apps/`, and *Plan* for designing a change before touching shared code. If
you add an agent, put it in `.claude/agents/<name>.md` (Claude Code) or
`.github/agents/<name>.agent.md` (Copilot), and list it here.

## Tests (no AI needed)

```
source source_me_MBHP_CORE_STM32F4
cd apps/<category>/<app>
make test          # compile tests + static checks: MBHP_CORE_STM32F4 + MBHP_CORE_LPC17
make test-all      # the same for all supported cores (releases)
make test-virtual  # the firmware in the Renode emulator (MBHP_CORE_STM32F4)
make test-device   # a MIDIbox via MIOS Studio (set MIOS32_TEST_DEVICE)
make upload        # the same: quick upload of a code change to the MIDIbox
make release VERSION=<version>   # release/<app>_<version> via the app's release.sh
make review          # show the review of the app (review/), no AI needed
make gen_review      # update the measured part of the review, runs all tests (no AI, cheap)
make gen_review_all  # also let an AI agent rewrite texts and infographics (costly, MIOS32_AI_CMD)
```

The tests of an application are in `ci/tests/<level>` (`compile`,
`virtual`, `device`), and `ci/README.md` explains them. The plans for
the next steps are in
[mios32.todo.instructions.md](.github/instructions/mios32.todo.instructions.md). See the skill
[app-tests](.claude/skills/app-tests/SKILL.md) for how to add tests.

### Virtual prototype (`make test-virtual`)

`make test-virtual` runs the original firmware (`project.elf` for
MBHP_CORE_STM32F4) in the [Renode](https://renode.io) emulator, without
hardware. The firmware boots like on the device: the bootloader with its
"fastboot" option, then the application. A test presses buttons and sends
MIDI IN1, then checks the LCD text, the LEDs, MIDI OUT1 and RAM, e.g. for
MIDIbox SEQ V4: boot message, SD card mounted, the terminal command `help`
answers, PLAY sends MIDI Start and MIDI clock at the right tempo, 16 steps
of the default pattern play 4 notes.

- No setup: `bin/renode_get.sh` installs a pinned Renode version into
  `~/.cache/mios32` on the first run (macOS on Apple silicon, Linux; Windows
  not yet). It also needs python3 and curl.
- Emulated: MIDI IN1/OUT1, the SRIO chain (buttons, LEDs), an SD card with
  an empty FAT16 image. Not emulated: USB MIDI, the LCD (tests read the LCD
  buffer in RAM), MBHP_CORE_LPC17 and MBHP_CORE_STM32.
- The MIOS terminal works like with MIOS Studio: a test sends a command as
  debug SysEx to MIDI IN1 and reads the answer at MIDI OUT1
  (`renode_terminal_cmd`, `renode_terminal_out`). This shows that the
  firmware boots and stays responsive, the precondition for an upload to a
  real MIDIbox. `DEBUG_MSG()` output of other tasks goes to the default
  debug port (USB, not emulated).
- Tests with emulated time give the same result on every machine; about
  15-35 s per test. GitHub CI runs them too.
- An application can be busy for some seconds after the boot and ignore
  buttons meanwhile, e.g. MIDIbox SEQ V4 Lite formats an empty SD card
  automatically. A test presses buttons only after such phases.
- Apps with virtual tests: MIDIbox SEQ V4, MIDIbox SEQ V4 Lite, MIDIbox NG, MIDIO128 V3,
  MIDIbox CV V2, tutorial 001,
  the bootloader updater (`bootloader/updater`: check and update of the
  bootloader in the emulated flash). How it works, the
  models and how to write a test:
  [etc/renode/README.md](etc/renode/README.md).

### Physical device (`make test-device`, `make upload`)

`make test-device` tests the working copy on a real MIDIbox, connected via
USB MIDI. It uses the installed MIOS Studio in batch mode (no GUI): MacOS
`/Applications/MIOS_Studio.app`, Linux `MIOS_Studio` in PATH (with
`xvfb-run` without a display), Windows `MIOS_Studio.exe` (untested);
`MIOS_STUDIO=<binary>` selects another one. The test queries the core,
builds `project.hex` for the board it reports (in a temporary folder),
uploads it, checks the boot message after the upload and runs the terminal
command `help`. `make upload` runs the same test: a quick way to bring a
code change onto the MIDIbox.

```
MIOS32_TEST_DEVICE="MIDIbox SEQ V4+" make upload   # a part of the MIDI port name
```

- The test replaces the firmware of the device.
- Board check: nothing is uploaded unless the `.hex` was built for exactly
  the board the device reports (`MIOS32_BOARD_STR` of the running
  application). Another application for the same board may be uploaded
  (e.g. MIDIbox SEQ V4 Lite onto a MBHP_CORE_STM32F4 that runs SEQ V4).
- AI assistants run `make test-virtual` first. A firmware that hangs during
  initialisation can't answer the next upload request, and the MIDIbox has
  to be opened to start the bootloader with its button.
- Without `MIOS32_TEST_DEVICE` or MIOS Studio the device tests are skipped.
  They never run in GitHub CI, which has no device (`GITHUB_ACTIONS=true`
  skips them, and the workflow runs only the compile and virtual levels).
- Apps with device tests: MIDIbox NG, MIDIO128 V3, MIDIbox CV V2, MIDIbox SEQ V4 and MIDIbox SEQ V4 Lite (tested on
  MBHP_CORE_STM32F4 with MacOS), the bootloader updater (it may write the
  bootloader of the device).

## Tools and checks

- `bin/ci_run_tests.sh` runs the tests of an application (behind `make test`).
- `bin/ci_memcheck.sh <app-dir>...` builds an app and compares flash, RAM and
  compiler warnings with its `ci/memusage_baseline.txt` (make's own warnings
  aren't counted). It also prints worst-case task stack estimates.
- `bin/ci_static_check.sh <app-dir>` builds an app and compares every
  compiler warning of the make output with its `ci/static_check_baseline.txt`:
  a new warning fails, even if the total stays the same.
- `bin/memusage.pl --top 20 <elf> <bin> <ld>` reports memory per region and
  lists the largest symbols.
- `bin/avstack.pl --calls <file> --path <func> [build-dir]` does static stack
  analysis that includes function-pointer callbacks and prints the worst-case path.
- `bin/review_gen.sh` and `bin/review_show.sh` are behind `make gen_review[_all]`
  and `make review`; `bin/review_memory_svg.pl` draws the memory infographic
  from measured values, `bin/review_page.pl` assembles the review page.
  `release.sh` runs `make gen_review` and copies `review/` into the release.
- `bin/device_lib.sh` is behind `make test-device`: it finds the installed
  MIOS Studio and runs it in batch mode (query, upload, terminal commands)
  with the MIDI port `MIOS32_TEST_DEVICE`. It uploads only a build for the
  board the device reports (`device_upload`; never call `--upload_hex`
  directly in a test).
- `bin/vscode_intellisense.sh [--core <core>]` writes `compile_commands.json`
  (include paths and defines of every source file, from the Makefiles of
  all applications), used by the C/C++ extension of VS Code
  (`.vscode/c_cpp_properties.json`) and by clangd. VS Code runs it as a task
  when the folder is opened; rerun it after Makefile changes.
- `bin/changelog2md.pl` converts a `CHANGELOG.txt` to Markdown, `bin/readme2md.pl`
  a `README.txt`.
- `bin/renode_get.sh`, `bin/renode_lib.sh` and `bin/mkfatimg.py` are behind
  `make test-virtual`: install Renode, run the firmware with test commands
  (buttons, MIDI, terminal commands, function traces), create an SD card
  image.
- GitHub Actions ([.github/workflows/mios32_tests.yml](.github/workflows/mios32_tests.yml))
  runs the compile and virtual tests of all applications on every push or pull request that
  touches the code. With the GitHub CLI (`gh`, logged in with
  `gh auth login`), an assistant follows the run after a push and reads
  the log of failed steps: `gh run watch <run-id> --exit-status`,
  `gh run view <run-id> --log-failed`.
- VS Code: *Terminal → Run Task → MIOS32: ...* ([.vscode/tasks.json](.vscode/tasks.json)).

Requirements: bash, perl, make, Arm GNU Toolchain 12.3.Rel1 (`arm-none-eabi-*`);
for `make test-virtual` also python3 and curl; for `make test-device` an
installed MIOS Studio and a MIDIbox with the MIOS32 bootloader.

## Contributing knowledge

When the maintainer states a new rule or a session finds something worth
keeping, add it to the matching file above:

- general MIOS32 facts → `mios32.instructions.md`
- application facts → `<app>.instructions.md`
- steps of a procedure → its skill in `.claude/skills/<name>/SKILL.md`
- changes still to be tried → `<app>.todo.instructions.md`

Don't duplicate it in `CLAUDE.md` or in private assistant memories.
