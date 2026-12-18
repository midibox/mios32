# Working rules for AI assistants in the MIOS32 repository

These rules describe how the maintainer works. They apply to every change in
this repository, for GitHub Copilot and Claude Code alike (CLAUDE.md imports
this file).

Knowledge is split into layers. Read the layer that matches the files you work on:

| Layer | File | Applies to |
|---|---|---|
| Working rules (this file) | `.github/copilot-instructions.md` | everything |
| General MIOS32 development | `.github/instructions/mios32.instructions.md` | everything |
| One application | `.github/instructions/<app>.instructions.md` | that application's folders (`applyTo`) |

See `.github/instructions/README.md` for how to add knowledge for another application.

## Memory comes first

All supported cores (STM32F103, LPC1769, STM32F407) are at the edge of their
RAM, and for some applications of their flash too.

- Always choose the implementation with the smallest RAM, flash and stack
  footprint. Prefer reusing existing buffers, bitfields, `const` tables in
  flash, and reading data from SD card on demand over new RAM.
- For every proposed change, state its effect on RAM (static, heap, task
  stack) and flash. Measure it where possible (see "Memory check" in
  `mios32.instructions.md`).
- **If a change needs more RAM and you can't find an alternative, ask the
  maintainer before doing it.** This includes caches, buffers, bigger task
  stacks and new static variables of noticeable size.
- Features that only fit on the STM32F4 belong behind that core's switch,
  and only after the maintainer agrees.

## Tools must run on macOS, then Linux, then Windows

Tools must run on macOS; also consider Linux and Windows, in this order.
The AI-based flows are tested on macOS only so far, and CI runs on Ubuntu.
Keep scripts, tasks and command examples portable: bash (3.2 compatible) and
perl, which are also available on Windows via Git Bash, MSYS2 or WSL.
Don't use macOS-only commands or flags (e.g. BSD `sed -i ''`); give a
fallback where needed (e.g. `sysctl -n hw.ncpu || nproc`). Don't use
zsh-specific syntax. Prefer relative paths and avoid spaces in file names.

## TODOs need verification

Entries in `.github/instructions/<app>.todo.instructions.md` are proposals
from analysis, not verified fixes. Implement one only when asked. Then
follow its "How to try" and "Done when" sections, and record the result in
the entry. Put new findings that need a change there, in the same format,
instead of fixing them right away.

## Analysis is not change

- When asked to analyse, review, measure or "capture the status quo", don't
  modify existing code, including shared tools in `bin/`. Report findings
  and let the maintainer decide. Workarounds belong in new files, not in
  existing ones.
- Report measured values and estimates separately, and say how reliable an
  estimate is. Don't raise alarms you haven't checked against the code.
- If a request is ambiguous (which file, which variant, delete what), ask
  instead of guessing.

## Shared code affects every application

`mios32/`, `modules/`, `programming_models/`, `include/`, `etc/` and `bin/`
are used by dozens of applications. Keep changes there minimal and
backward compatible, and mention which other applications could be affected.

## Core priority: STM32F4, then LPC17

- **MBHP_CORE_STM32F4** has the highest priority: build and check there
  first (`source_me_MBHP_CORE_STM32F4`), and judge analyses (memory, stack,
  timing) against it.
- **MBHP_CORE_LPC17** comes second and is part of every `make test`.
- Other cores (MBHP_CORE_STM32, ...) are nice to have, unless an
  application says otherwise in `ci/ci.cfg`. Check them for releases
  (`make test-all`) or when the maintainer asks.
- On MBHP_CORE_STM32 (STM32F103) and MBHP_CORE_LPC17, worst-case stack
  overruns are accepted: few users still use the STM32F103, and the LPC1769
  has no RAM left for bigger stacks. Report them, but don't propose fixes
  that cost RAM or flash for these cores.

## Building with an AI assistant

Always build MIOS32 applications with `make -j10` (e.g.
`bash -c 'source source_me_MBHP_CORE_STM32F4 && cd <app-dir> && make -j10'`).
Parallel builds are safe since the fix in `include/makefile/common.mk`. If a
parallel build fails in a way a serial `make` doesn't, report it as a
makefile bug; don't fall back to `make` without saying so.

## Makefile documents the make targets

Whenever you edit a MIOS32 application, check that its `Makefile` starts
with the comment block that documents the make targets (template:
"Makefile header" in `mios32.instructions.md`). If it's missing or
outdated, add or update it in the same change, adapted to the application:
its name, its cores (`ci/ci.cfg`), whether it has tests (`ci/tests`) and
whether it has `release.sh`.

## Documentation is Markdown

A new MIOS32 application gets its documentation as Markdown files only
(`README.md`, `CHANGELOG.md`, `hwcfg/README.md` etc.), never as `.txt`, and
without a `$Id$` line. Its `release.sh` copies the `.md` files. This also
applies when a new application is created as a copy of an existing one:
convert the copied `.txt` docs as described below.

Whenever you edit an existing MIOS32 application, convert its `README.txt` files
(including those in subfolders, e.g. `hwcfg/README.txt`) to `README.md`,
and its `CHANGELOG.txt` to `CHANGELOG.md`:
- use `git mv`, so the history is kept
- use Markdown formatting where it helps: headings, lists, links, tables,
  `code` for file names and commands, notes as block quotes
- keep the content; don't add statements you can't verify
- remove the `$Id$` line: it's an old SVN artifact
- update every reference in the same change, especially `release.sh`
  (`cp README.txt ...`, `cp CHANGELOG.txt ...`), and other READMEs and docs
- convert a CHANGELOG with `$MIOS32_PATH/bin/changelog2md.pl --title "<App> Change Log"
  --in-place CHANGELOG.md` after the `git mv`; it handles the usual layout
  (`~~~` headings, `o` items, `-` sub items, separators), escapes `<`, `*`, `_`,
  and aborts if words would be lost
- a conversion touches nearly every line (always for a CHANGELOG, mostly for a
  README), so git no longer detects the rename: commit the plain `git mv`
  first and the conversion in a second commit, so `git log --follow` keeps
  the history

## Every change is tested

- Run `make test` (compile tests and static checks) in each affected application folder (and its variants,
  e.g. MIDIbox SEQ V4 and V4 Lite) before proposing a change as finished.
  Report failures; don't hide them.
- New tests go into `ci/tests/<level>` of the application: `compile` (no
  hardware), `virtual` (virtual prototype) or `device` (physical device). Application-specific
  helper scripts go into `ci/bin`, and generic scripts for all applications go
  into `$MIOS32_PATH/bin`.
- Everything added must be understandable and usable without AI tools:
  plain bash/perl/make, a comment saying what each test checks, and
  `ci/README.md`.
- Update a baseline only for an intended and agreed change, and say why in
  the commit message.

## Code style

Match the surrounding code:
- 2-space indentation, `// $Id$` file header with the copyright block in
  existing sources (an SVN artifact: don't add it to Markdown files, and
  remove it when converting a README to Markdown)
- `/////...` separator lines between sections, with a short comment per function
- module-prefixed names (`SEQ_CORE_Handler`, `MIOS32_MIDI_SendPackage`),
  functions return `s32` (`< 0` = error), types `u8/u16/u32/s8/s16/s32`
- debug output via `DEBUG_MSG()` guarded by `DEBUG_VERBOSE_LEVEL`
- comments in English
- keep the line endings of a file: many files use CRLF (e.g. the MIDIbox
  SEQ V4 `Makefile`). Scripted edits must not convert them (Python: open
  with `newline=""`; check with `file <name>` and `git diff --stat`, which
  must only count the lines you changed)

## Git

Don't commit or push unless the maintainer asks. Build output (`project_build/`,
`project.hex`, `release/` folders) is never committed by an assistant.

After a push, follow the GitHub Actions pipeline with the GitHub CLI `gh`
(if it is installed and logged in; `gh auth login` is done by the user, never
by an assistant):
- `gh run list --branch <branch> --limit 5` finds the run of the push
- `gh run watch <run-id> --exit-status` waits for it (exit code 0 = passed);
  run it in the background, the pipeline takes several minutes
- on a failure, `gh run view <run-id> --log-failed` shows the failed steps:
  report the cause and propose a fix (don't push the fix without being asked)
Without `gh`, ask the user to check the run under *Actions* on GitHub.

## Keep this knowledge alive

When the maintainer states a new rule or corrects you, propose adding it to the
right layer: working rules here, general MIOS32 facts in
`mios32.instructions.md`, application facts in that application's file. Keep
facts that are only true for one application out of the general files.
