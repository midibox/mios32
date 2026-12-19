# Knowledge for AI assistants

This folder holds the knowledge that GitHub Copilot and Claude Code use when
working in this repository. Each fact is written once and read by both tools.

| File | Content | Used by |
|---|---|---|
| `../copilot-instructions.md` | Working rules of the maintainer (memory budget, analysis vs. change, style, git) | Copilot: always. Claude: imported by `/CLAUDE.md` |
| `mios32.instructions.md` | General MIOS32 development knowledge | Copilot: `applyTo: "**"`. Claude: imported by `/CLAUDE.md` |
| `<app>.instructions.md` | Knowledge about one application | Copilot: `applyTo` the app folders. Claude: imported by `CLAUDE.md` in the app folder |
| `mios_studio.instructions.md` | Knowledge about the host tool MIOS Studio (`tools/mios_studio`, JUCE, not firmware) | Copilot: `applyTo: "tools/mios_studio/**"`. Claude: imported by `tools/mios_studio/CLAUDE.md` |
| `mios32.todo.instructions.md` | Open TODOs for all applications (e.g. the planned test levels) | Copilot: `applyTo: "**"`. Claude: imported by `/CLAUDE.md` |
| `<app>.todo.instructions.md` | Open TODOs of one application: proposals that still have to be tried and verified on hardware | same as `<app>.instructions.md` |

Claude Code reads `CLAUDE.md` files and follows their `@path` imports. A
`CLAUDE.md` in an application folder is loaded when Claude works on files in
that folder.

## Adding knowledge for another application

1. Create `.github/instructions/<app>.instructions.md` with frontmatter:
   ```
   ---
   applyTo: "apps/<category>/<app>/**"
   description: "<one line>"
   ---
   ```
   Keep general MIOS32 facts out of it; add those to `mios32.instructions.md`.
2. Create `apps/<category>/<app>/CLAUDE.md` containing
   `@../../../.github/instructions/<app>.instructions.md`.
3. Tests: create `apps/<category>/<app>/ci/tests/compile/` with at least the
   memory check (copy `ci/tests/compile/memcheck.sh` of MIDIbox SEQ V4), plus `ci/README.md`.
   Add `ci/ci.cfg` if the app has its own tasks or other cores. Then run
   `bin/ci_memcheck.sh --all-cores --update apps/<category>/<app>` and commit
   `ci/memusage_baseline.txt`. `make test` and CI pick it up automatically
   (see "Tests" in `mios32.instructions.md`).
4. Add the make target documentation at the top of the app's `Makefile`
   (see "Makefile header" in `mios32.instructions.md`).
5. Generate the review with `make gen_review_all` (or `/gen_review` in an AI
   assistant) and commit `review/` (see "Reviews" in `mios32.instructions.md`).

## TODO lists

Findings that need a change nobody has tried yet go into
`<app>.todo.instructions.md`, not into the knowledge file. Each entry
is written so that any user can pick it up: an ID (e.g. `SEQ-TODO-1`),
status, affected builds, background, proposal, cost (RAM/flash), "How to
try" and "Done when". The person who tries it records the result
(date, hardware, measured values) in the entry. See
`midibox_seq_v4.todo.instructions.md` for the format. Import the TODO file
in the app's `CLAUDE.md` as well.

## Keeping it current

When the maintainer states a new rule or corrects an assistant, the rule goes
into the matching file, so the next session (with either tool) knows it.
