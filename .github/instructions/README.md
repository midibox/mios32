# Knowledge for AI assistants

This folder holds the knowledge that GitHub Copilot and Claude Code use when
working in this repository, together with the skills in `/.claude/skills`.
Each fact is written once and read by both tools.

| File | Content | Used by |
|---|---|---|
| `../copilot-instructions.md` | Working rules of the maintainer (memory budget, analysis vs. change, style, git) | Copilot: always. Claude: imported by `/CLAUDE.md` |
| `mios32.instructions.md` | General MIOS32 development knowledge, safety rules for physical devices, list of skills | Copilot: `applyTo: "**"`. Claude: imported by `/CLAUDE.md` |
| `<app>.instructions.md` | Knowledge about one application | Copilot: `applyTo` the app folders. Claude: imported by `CLAUDE.md` in the app folder |
| `mios_studio.instructions.md` | Knowledge about the host tool MIOS Studio (`tools/mios_studio`, JUCE, not firmware) | Copilot: `applyTo: "tools/mios_studio/**"`. Claude: imported by `tools/mios_studio/CLAUDE.md` |
| `mios32.todo.instructions.md` | Open TODOs of the test infrastructure (test levels) | Copilot: `applyTo` `ci/`, `bin/`, `etc/renode/`, workflows. Claude: read on demand (skill `app-tests`) |
| `<app>.todo.instructions.md` | Open TODOs of one application: proposals that still have to be tried and verified on hardware | same as `<app>.instructions.md` |
| `/.claude/skills/<name>/SKILL.md` | Procedures: `app-tests`, `device-upload`, `memcheck`, `gen-review`, `app-setup`, `mios-studio`, `osc-setup`, `hw-troubleshooting`, `github-release` | Claude Code and Copilot: the description always, the text when a task matches or with `/<name>` |
| `<app>/.claude/skills/<name>/SKILL.md` | Procedures of one application, e.g. `seq-compose` (MIDIbox SEQ V4) | Claude Code and Copilot when the application folder is the workspace (as for VS Code) |

Claude Code reads `CLAUDE.md` files and follows their `@path` imports. A
`CLAUDE.md` in an application folder is loaded when Claude works on files in
that folder.

## Instructions or skill?

Instructions are loaded in every session (or for every file of an
application), so they cost context all the time; a skill costs only its
one-line description until a task needs it.

- **Instruction**: facts and rules needed whenever code is read or changed
  (layout, cores, memory, tasks, concurrency, style), and rules that must
  never be missed, even if no skill is loaded: the board check and the
  virtual-first rule for uploads stay in `mios32.instructions.md` as short
  lines, with the details in the skill.
- **Skill**: a procedure for one kind of task (steps, commands, templates,
  how to report). One folder per skill in `/.claude/skills/<name>/` with a
  `SKILL.md` (frontmatter `name` = folder name, lowercase with hyphens,
  `description` saying what it does and when to use it, optional
  `argument-hint`). `.claude/skills` is the only project folder both tools
  read (Copilot also reads `.github/skills` and `.agents/skills`, Claude Code
  doesn't).

## Adding knowledge for another application

Follow the skill `app-setup` (`/.claude/skills/app-setup/SKILL.md`): knowledge
file with `applyTo`, `CLAUDE.md` in the app folder, tests, Makefile header,
Markdown docs, `release.sh`, VS Code, review.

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
