---
name: app-setup
description: "Prepare a MIOS32 application for development with AI assistants and without: knowledge file and CLAUDE.md, ci/ tests and baselines, Makefile header, README/CHANGELOG conversion to Markdown, release.sh, VS Code folder setup, review. Also use it when creating a new application or editing one that lacks any of these."
argument-hint: "[app-dir]"
---

Set up an application folder (`apps/<category>/<app>`, `bootloader/updater`)
the way MIDIbox SEQ V4, V4 Lite and the bootloader updater are set up. Do
the parts that are missing; check the existing ones. References:
`apps/sequencers/midibox_seq_v4` and `bootloader/updater`.

## Steps

1. **Branch:** a new branch from `master` (never reuse an old one).
2. **Knowledge file:** `.github/instructions/<app>.instructions.md` with
   frontmatter:
   ```
   ---
   applyTo: "apps/<category>/<app>/**"
   description: "<one line>"
   ---
   ```
   Facts about this application only (what it does, structure, tasks,
   memory status, risks, tests); general MIOS32 facts go to
   `mios32.instructions.md`, procedures to a skill. Then
   `<app>/CLAUDE.md` containing
   `@../../../.github/instructions/<app>.instructions.md` (adapt the depth).
   Open findings that need a change go to `<app>.todo.instructions.md`
   (format: `.github/instructions/README.md`, "TODO lists").
3. **Tests** (skill `app-tests`): `ci/tests/compile/memcheck.sh` and
   `static_check.sh` (copies of the MIDIbox SEQ V4 ones), `ci/README.md`,
   `ci/ci.cfg` if the app has its own tasks, cores or expected tests. Then
   `bin/ci_memcheck.sh --all-cores --update <app-dir>` and
   `bin/ci_static_check.sh --all-cores --update <app-dir>`, and commit the
   baselines. A virtual test (`ci/tests/virtual/boot.sh`) that boots the
   app in Renode and checks `help`; a device test only after that (skill
   `device-upload`). `make test` and CI pick the tests up automatically (CI
   searches `apps` and `bootloader`; for another top folder extend
   `.github/workflows/mios32_tests.yml` and `bin/vscode_intellisense.sh`).
4. **Makefile header** (below). Keep the line endings of the Makefile
   (many use CRLF).
5. **Docs to Markdown** (below), including the references in `release.sh`.
6. **release.sh** (below), if the app has one.
7. **VS Code:** an application folder opened as the VS Code workspace needs
   its own `.vscode/` (`c_cpp_properties.json`, `tasks.json`,
   `settings.json`): copy them from `apps/sequencers/midibox_seq_v4/.vscode`
   and adapt the depth of `../../..` (`bootloader/updater`: `../..`). Paths
   relative to `${workspaceFolder}`, never `${env:MIOS32_PATH}` (unknown when
   VS Code is started from the Dock). `settings.json` sets
   `"chat.useCustomizationsInParentRepositories": true`, so Copilot finds
   the instructions and skills of the repository root. Check that the compile command of a
   source file in `compile_commands.json` (`bin/vscode_intellisense.sh`)
   resolves `mios32.h`.
8. **Review:** `make gen_review`, then the AI part with the skill
   `gen-review`; commit `review/`.
9. **Overview:** add the app to the lists in `README_AI.md` (apps with
   tests, virtual and device tests) and to the test plan in
   `.github/instructions/mios32.todo.instructions.md` if it extends a level.

## Makefile header

Every application `Makefile` starts (after `# $Id$`) with a comment block
that documents the make targets, so users don't need other documentation.
Reference: `apps/sequencers/midibox_seq_v4/Makefile`. Template (adapt the
parts in `<>`, drop the lines that don't apply):

```
################################################################################
# <Application name> (<variant notes, e.g. V4+ on MBHP_CORE_STM32F4>)
#
# First select the core (sets MIOS32_PATH, the core and the LCD), e.g.:
#   source ../../../source_me_MBHP_CORE_STM32F4
# The targets are defined in $(MIOS32_PATH)/include/makefile/common.mk:
#
#   make -j10           build project.hex for the selected core
#                       (objects in project_build/, parallel builds are safe)
#   make clean          remove project_build/
#   make cleanall       remove project_build/ and project.hex
#                       (needed when switching to another core)
#
#   make test           compile tests and static checks for the priority
#                       cores <CI_CORES>: <what the tests check>
#   make test-all       the same for all supported cores, incl. <CI_OPTIONAL_CORES>
#   make test-virtual   tests with a virtual prototype (<status>)
#   make test-device    tests with a physical device (<status>,
#                       set MIOS32_TEST_DEVICE)
#   make upload         the same, to bring a code change onto the device
#                       (only if the app has device tests)
#                       The tests build in a temporary folder; project.hex
#                       and project_build/ are not touched. See ci/README.md
#
#   make release VERSION=<version>
#                       run release.sh: builds all cores and creates
#                       release/<app>_<version> with the committed
#                       review (order: skill app-setup, "Release order")
#   make release RELEASE_DIR=<directory>
#                       the same with any release folder
#
#   make review         show the review in review/ (purpose, memory and
#                       architecture as infographics), no AI needed;
#                       REVIEW_OPEN=0 prints the text only
#   make gen_review     update the measured part of the review (builds all
#                       cores, memory infographic and tables, runs all
#                       tests), no AI, cheap
#   make gen_review_all also let an AI agent rewrite the texts and
#                       infographics in review/ai (costly, on demand;
#                       agent: MIOS32_AI_CMD)
#
# Helpers for the last build (see $(MIOS32_PATH)/bin):
#   perl $MIOS32_PATH/bin/memusage.pl --top 20 project_build/project.elf \
#        project_build/project.bin $MIOS32_PATH/etc/ld/$MIOS32_FAMILY/$MIOS32_PROCESSOR.ld
#                       flash/RAM per region and the largest symbols
#   perl $MIOS32_PATH/bin/avstack.pl --path <task or function>
#                       static stack analysis with the worst-case call path
################################################################################
```

- Without `ci/tests`: replace the test lines with "make test: no tests yet
  (see the skill app-tests in .claude/skills)".
- Without `release.sh`: replace the release lines with "make release: not
  prepared for automated releases (no release.sh)".
- Targets the application defines itself (e.g. its own `clean`) are
  documented in the block, too.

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
- convert a README the same way with `$MIOS32_PATH/bin/readme2md.pl --in-place README.md`
  (`--title "<text>"` if it has no title); it handles the layout of the
  application template (underlined title, `====` separators, `Required ...:`
  sections, copyright block, `o` and `->` items) and puts tables, diagrams,
  commands and C code into code blocks; check the result, e.g. on GitHub
- a conversion touches nearly every line (always for a CHANGELOG, mostly for a
  README), so git no longer detects the rename: commit the plain `git mv`
  first and the conversion in a second commit, so `git log --follow` keeps
  the history

## release.sh

- `make release VERSION=<version>` runs the application's `release.sh` and
  creates `release/<app>_<version>` (e.g. `release/midibox_seq_v4_098`), with
  the `.hex` for all cores plus README, CHANGELOG, config files and the
  review pages (`review/index.html`).
  `make release RELEASE_DIR=<dir>` chooses the folder; an existing folder is
  an error. Applications without `release.sh` report that they aren't
  prepared for automated releases. `release.sh` builds serially and ends
  with `make cleanall` in the application folder. Release folders aren't
  committed.
- Every `release.sh` (when you create or edit one) refuses to start when
  `review/` has uncommitted changes (`git status --porcelain -- review`,
  right after the check of the release folder), and copies the committed
  review after the builds and before `make cleanall`: `cp -R review
  $RELEASE_DIR`. It doesn't run `make gen_review` itself: the review is made
  and committed before the package (see "Release order").
  Reference: `apps/sequencers/midibox_seq_v4/release.sh`.
- **Tag**: a release tag is created only when the maintainer asks for a new
  release package with `release.sh` (`make release VERSION=<version>`). The
  tag name is the name of the package folder, e.g. `midibox_seq_v4_098` for
  `release/midibox_seq_v4_098`. It is a lightweight tag like the existing ones
  (`git tag <name> <commit>`) on the commit the package was built from (the
  release commit on master, pushed), then `git push origin <name>`. Never
  create a tag for other changes or releases in GitHub (skill
  `github-release`).

## Release order

A release package always contains the review of exactly the commit it was
built from. So the review comes first, the package last:

1. **Branch**: a topic branch from master for the release changes (version
   number, CHANGELOG, baselines, review).
   CHANGELOG: collect the changes since the tag of the last package, also
   those in shared code (`git log <tag>.. -- <app-dir> mios32 modules`), and
   check which of them have an effect in this application. Write for users,
   who are no programmers: what they noticed before, what works now, for which
   core, and what they have to change or to expect; no mutex, DMA or stack.
   Tell the maintainer which statements weren't tested on hardware.
2. **Tests**: `make test-all`. If a memory baseline of a core that `make test`
   doesn't cover is outdated, update it only within the budget (skill
   `memcheck`) and commit it with the release.
3. **Review**: `make gen_review` with the device connected
   (`MIOS32_TEST_DEVICE=<part of the MIDI port name>`, so the device test
   runs and is recorded; it uploads the firmware: skill `device-upload`; stop
   tools that hold the device's MIDI port, e.g. a `mios32_terminal` server).
   If the AI part is older than the application, or the purpose or the
   architecture changed: update it (skill `gen-review`). Check the page
   (`make review`): all expected tests passed, no new findings.
4. **Commit and merge**: commit the release changes incl. `review/` on the
   topic branch, merge into master, push (skill `github-release`), wait for
   CI.
5. **Package**: on the pushed master with a clean working tree:
   `make release VERSION=<version>`. `release.sh` copies the committed
   review; it fails if `review/` has uncommitted changes.
6. **Zip**: pack the folder, for every project with a `release.sh`:
   `cd release && zip -r <package>.zip <package>` (e.g.
   `midibox_seq_v4_099_pre2.zip`), then check it with `unzip -t`. Like the
   folder it stays local (`release/` is ignored by git). `zip -r` adds to an
   existing file: delete an old zip of the same package first. The
   `release.sh` of the tools (`tools/*/releases`) make their archives
   themselves.
7. **Tag**: the package name on this master commit, then push the tag (see
   "Tag" above).

If a package has to be made again (e.g. a review file changed after it was
built): delete the old `release/<app>_<version>` folder and its `.zip`, run
the steps from the first one that is affected, and move the tag to the new commit
(`git tag -f`, `git push -f origin <tag>`) only when the maintainer asked
for the new package.
