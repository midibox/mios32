# Knowledge for AI assistants

This folder holds the knowledge that GitHub Copilot and Claude Code use when
working in this repository. Each fact is written once and read by both tools.

| File | Content | Used by |
|---|---|---|
| `../copilot-instructions.md` | Working rules of the maintainer (memory budget, analysis vs. change, style, git) | Copilot: always. Claude: imported by `/CLAUDE.md` |
| `mios32.instructions.md` | General MIOS32 development knowledge | Copilot: `applyTo: "**"`. Claude: imported by `/CLAUDE.md` |
| `<app>.instructions.md` | Knowledge about one application | Copilot: `applyTo` the app folders. Claude: imported by `CLAUDE.md` in the app folder |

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
3. Optional memory check: add `apps/<category>/<app>/ci_memcheck.cfg` if the
   app has its own tasks or other cores, run
   `bin/ci_memcheck.sh --update apps/<category>/<app>` and commit
   `memusage_baseline.txt`. CI picks it up automatically.

## Keeping it current

When the maintainer states a new rule or corrects an assistant, the rule goes
into the matching file, so the next session (with either tool) knows it.
