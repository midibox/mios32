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

Every MIOS32 core is at the edge of its RAM and flash. Assistants and users
follow the maintainer's rules in
[.github/copilot-instructions.md](.github/copilot-instructions.md). In short:

- Memory comes first. Ask the maintainer before any change that needs more RAM.
- Core priority: MBHP_CORE_STM32F4 first (`source_me_MBHP_CORE_STM32F4`),
  then MBHP_CORE_LPC17. Other cores are nice to have (releases, on demand).
- Every change is tested with `make test` in the application folder.
- Analysis is not change. Proposed fixes become TODOs that someone has to
  verify on hardware.

## Where things are

| What | Where |
|---|---|
| General MIOS32 knowledge (cores, build, memory, tasks, stack analysis) | [.github/instructions/mios32.instructions.md](.github/instructions/mios32.instructions.md) |
| Knowledge per application | `.github/instructions/<app>.instructions.md`, e.g. [MIDIbox SEQ V4](.github/instructions/midibox_seq_v4.instructions.md) |
| Open TODOs per application (to be tried and verified) | `.github/instructions/<app>.todo.instructions.md`, e.g. [MIDIbox SEQ V4](.github/instructions/midibox_seq_v4.todo.instructions.md) |
| How to add knowledge for another application | [.github/instructions/README.md](.github/instructions/README.md) |
| Entry points for Claude Code | [CLAUDE.md](CLAUDE.md) and `CLAUDE.md` in application folders (imports the files above) |

## Skills

| Skill | Claude Code | Copilot | Purpose |
|---|---|---|---|
| memcheck | `/memcheck [app-dir ...]` ([.claude/commands/memcheck.md](.claude/commands/memcheck.md)) | `/memcheck` ([.github/prompts/memcheck.prompt.md](.github/prompts/memcheck.prompt.md)) | Build, compare flash/RAM with the baseline, judge the stack estimates |
| gen_review | `/gen_review [app-dir]` ([.claude/commands/gen_review.md](.claude/commands/gen_review.md)) | `/gen_review` ([.github/prompts/gen_review.prompt.md](.github/prompts/gen_review.prompt.md)) | Write the AI part of an application review: purpose and architecture infographics, texts |

New skills: write the instructions once as `.github/prompts/<name>.prompt.md`
and import them from a thin `.claude/commands/<name>.md`.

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
make test-virtual  # tests with a virtual prototype (to be developed)
make test-device   # tests with a physical device (next step)
make release VERSION=<version>   # release/<app>_<version> via the app's release.sh
make review          # show the review of the app (review/), no AI needed
make gen_review      # update the measured part of the review, runs all tests (no AI, cheap)
make gen_review_all  # also let an AI agent rewrite texts and infographics (costly, MIOS32_AI_CMD)
```

The tests of an application are in `ci/tests/<level>` (`compile`,
`virtual`, `device`), and `ci/README.md` explains them. The plans for
the virtual and device levels are in
[mios32.todo.instructions.md](.github/instructions/mios32.todo.instructions.md). See "Tests" in
[mios32.instructions.md](.github/instructions/mios32.instructions.md) for
how to add tests.

## Tools and checks

- `bin/ci_run_tests.sh` runs the tests of an application (behind `make test`).
- `bin/ci_memcheck.sh <app-dir>...` builds an app and compares flash, RAM and
  compiler warnings with its `ci/memusage_baseline.txt`. It also prints
  worst-case task stack estimates.
- `bin/memusage.pl --top 20 <elf> <bin> <ld>` reports memory per region and
  lists the largest symbols.
- `bin/avstack.pl --calls <file> --path <func> [build-dir]` does static stack
  analysis that includes function-pointer callbacks and prints the worst-case path.
- `bin/review_gen.sh` and `bin/review_show.sh` are behind `make gen_review[_all]`
  and `make review`; `bin/review_memory_svg.pl` draws the memory infographic
  from measured values, `bin/review_page.pl` assembles the review page.
  `release.sh` runs `make gen_review` and copies `review/` into the release.
- `bin/changelog2md.pl` converts a `CHANGELOG.txt` to Markdown.
- GitHub Actions ([.github/workflows/mios32_tests.yml](.github/workflows/mios32_tests.yml))
  runs the tests of all applications on every push or pull request that
  touches the code. With the GitHub CLI (`gh`, logged in with
  `gh auth login`), an assistant follows the run after a push and reads
  the log of failed steps: `gh run watch <run-id> --exit-status`,
  `gh run view <run-id> --log-failed`.
- VS Code: *Terminal → Run Task → MIOS32: ...* ([.vscode/tasks.json](.vscode/tasks.json)).

Requirements: bash, perl, make, Arm GNU Toolchain 12.3.Rel1 (`arm-none-eabi-*`).

## Contributing knowledge

When the maintainer states a new rule or a session finds something worth
keeping, add it to the matching file above:

- general MIOS32 facts → `mios32.instructions.md`
- application facts → `<app>.instructions.md`
- changes still to be tried → `<app>.todo.instructions.md`

Don't duplicate it in `CLAUDE.md` or in private assistant memories.
