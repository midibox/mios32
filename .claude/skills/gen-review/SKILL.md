---
name: gen-review
description: "Generate the AI part of the review (texts and infographics in <app>/review/ai) of a MIOS32 application; also explains the review system (make review, make gen_review, make gen_review_all, checklist, test results in the review)"
argument-hint: "[app-dir]"
---

Generate the AI part of the review of a MIOS32 application: a short,
high-level description for people who want to understand or review the
application. It is stored in `<app>/review/ai` and shown by `make review`
without AI.

A review has two parts:
- the measured part (`review/data`, `review/memory.svg`, the memory tables
  in `review/README.md`): written by `make gen_review` without AI; cheap, so
  it is updated often
- the AI part (`review/ai`): written by you; costly, so it is only updated on
  demand (`make gen_review_all`) and must stay valid for a while: describe
  what is stable, and leave exact numbers to the measured part

## Input

- The application folder (`apps/<category>/<app>` or `bootloader/updater`):
  use the one named in the request (the skill argument), or else the
  application of the currently open file.
- `<app>/review/data/` holds the measured facts. If it is missing or older than
  the last change of the application, run `bin/review_gen.sh --data-only <app-dir>`
  first (it builds the cores and needs the ARM toolchain).
  - `meta.txt`: application, date, git commit, toolchain
  - `memusage.txt`: flash and RAM per core (bytes)
  - `memusage_<core>.txt`: sections and largest symbols per memory region
  - `stack_<core>.txt`: task stack estimates (bytes)
  - `facts.txt`: source files and lines per folder, MIOS32 modules,
    FreeRTOS tasks, application hooks
  - `tests.txt`, `tests_expected.txt`: results of all tests (all levels and
    cores) and the tests the checklist expects
- The application's sources, `README.md`/`README.txt`, `CHANGELOG`, `ci/`,
  and its knowledge file `.github/instructions/<app>.instructions.md` if
  there is one.
- An existing `review/ai` from an earlier run: update it, keep what is still
  true.

## Output

The page has the same layout for all MIOS32 applications and is assembled
by `bin/review_page.pl`: title, your one-sentence summary, a freshness line,
then **Checklist** (tests, measured), **Findings** (measured findings, the
memory infographic, then yours), **Architecture overview** (yours). Keep it
crisp: a reader gets the picture in one minute.

Write only these files in `<app>/review/ai/`; don't change anything else in
the repository:

1. `meta.txt`: one line `title=<application name>`, e.g. `title=MIDIbox SEQ V4`
   (date and commit are added by the script).
2. `summary.md`: one sentence: what the application is and what it runs on.
3. `findings.md`: at most 6 list items, one line each, most important
   first: what a reviewer must know before changing the application
   (limits and where the headroom is, known problems, risks, open TODOs
   with their IDs, gaps in the tests and what they mean). Don't repeat the
   measured findings the page already lists (failed or missing tests,
   memory regions over 90 %, stack estimates, compiler warnings): interpret
   them instead. Exact numbers stay in the measured part.
4. `architecture.md`: at most 8 list items, one line each: the building
   blocks with the source files or folders that implement them; then a
   table of the tasks (task, priority if known, job).
5. `purpose.svg`: infographic "what is it": purpose, the main features (at
   most 8), the hardware it runs on and connects to (MIDI, control surface,
   displays, storage, ...).
6. `architecture.svg`: infographic "how is it built": the main building
   blocks (application modules, MIOS32 modules, drivers, hardware), the
   FreeRTOS tasks and the main data or event flows between the blocks.
   Layers from hardware (bottom) to application (top).

The `.md` files have no headings and no images (the page adds them). Use only
this Markdown, which the page also renders as HTML: paragraphs, `-` or `1.`
lists (one level, continuation lines indented), tables, `code`, **bold**,
_italic_, [links](url). No HTML, no nested lists, no code blocks.

## Rules

- Facts only: every statement must follow from the code, the data files or
  the documentation. Numbers come from `review/data`, never estimated. If
  something is unclear, leave it out or mark it as "unclear".
- High level and crisp: no code listings, no per-function details, no
  filler sentences.
- Name the source files and folders so readers can find the details.
- English, plain words, short sentences. No personal data (e-mail addresses,
  user names) other than what the application's own README shows.
- SVG format, the same look as `review/memory.svg`:
  - self-contained: no scripts, no external fonts, images or links;
    `<title>` and `<desc>` for accessibility; must be well-formed XML
  - `viewBox` width 820 to 1000, a background `<rect class="bg">` with
    rounded corners, font `-apple-system, "Segoe UI", Helvetica, Arial, sans-serif`
  - text at least 12px; title 20px semibold; text in `#191919` (secondary
    `#666666`) on `#ffffff`
  - light and dark mode with a `@media (prefers-color-scheme: dark)` block:
    background `#191919`, text `#efefef` (secondary `#9c9c9c`)
  - colors for groups, in this order, never more than 6:
    `#257de0` blue, `#f47230` orange, `#00b894` aqua, `#f2a600` yellow,
    `#ee7fac` magenta, `#008a17` green (dark mode: `#338ced`, `#e76624`,
    `#00a888`, `#d28e05`, `#e24d8b`, `#0aac23`); use them for box borders,
    light fills (or 15 % opacity) and small markers; text stays in the text
    colors; every color is also named by a text label
  - boxes with 6px rounded corners, arrows with 2px lines; no text overlaps,
    nothing runs out of its box or the image
- Check the result: the SVG files parse as XML (e.g. `xmllint --noout`), and
  if a renderer is available (e.g. `rsvg-convert`), render them and look at
  them for overlaps and cut text.
- Finally run `bin/review_gen.sh --ai-done <app-dir>`: it checks the files,
  records the commit the AI part was written for, and assembles
  `review/README.md` and `review/index.html` (when started by
  `make gen_review_all` this also happens afterwards; running it twice is
  fine).

## Background: the review system (`make review`)

Every application can have a review in `<app>/review`, committed to the
repo: a short, high-level description for people who want to understand or
review the application. It has two parts:

| Part | Files | Made by | Cost |
|---|---|---|---|
| measured | `data/` (`meta.txt`, `memusage*.txt`, `stack_<core>.txt`, `facts.txt`, `tests.txt`, `tests_expected.txt`), `memory.svg` | `make gen_review`: `bin/review_gen.sh`, `bin/review_memory_svg.pl` | cheap, no AI: run it any time |
| AI | `ai/`: `meta.txt` (title, date, commit), `summary.md` (one sentence), `findings.md` (at most 6 one-liners), `architecture.md` (building blocks, tasks), `purpose.svg`, `architecture.svg` | `make gen_review_all`: AI agent following this skill (`.claude/skills/gen-review/SKILL.md`) | costly: on demand |
| page | `README.md` (texts, tables, infographics), `index.html` (the same, rendered as HTML because browsers like Safari show `.md` as plain text) | `bin/review_page.pl`, after both targets | cheap |

- The page is crisp and has the same layout for all applications: title,
  one-sentence summary, one freshness line (when and for which commit the
  measured and the AI part were generated; a warning if the AI part is
  older than the application), then:
  1. **Checklist**: the expected tests with their results
  2. **Findings**: measured findings (failed or missing tests, memory regions
     at 90 % or more, stack estimates above the configured size, compiler
     warnings), the memory infographic, then the AI findings
  3. **Architecture overview**: purpose and architecture infographics,
     building blocks, tasks
  Details stay in `data/` (largest symbols, stack paths, sources).
- `make review` (`bin/review_show.sh`) prints `README.md`, then the status
  of both parts against the current `HEAD`, and opens `index.html` in the
  browser. No AI and no toolchain needed.
- `make gen_review` builds all cores of the application (with
  `ci_memcheck.sh`, in a temporary folder), writes `data/` and `memory.svg`,
  runs all tests of the application (`ci_run_tests.sh --level all
  --all-cores`: compile, virtual and device level), and assembles the page
  with the existing `ai/` part.
- The checklist shows each expected test with what it checks and its
  result (passed, FAILED, skipped, not available = not written yet, not
  run), plus additional tests that ran but aren't expected, and a summary
  line. The expected tests of every MIOS32
  application (`EXPECTED_TESTS_MIOS32` in `bin/review_gen.sh`) follow the
  plan in `mios32.todo.instructions.md`: `compile/memcheck`,
  `compile/static_check` (MIOS32-TODO-1), `virtual/boot` (MIOS32-TODO-2),
  `device/boot` (MIOS32-TODO-3). An application can replace the list with
  `CI_EXPECTED_TESTS` in `ci/ci.cfg` (one test per line:
  `<level>/<name>|<what it checks>|<TODO if not built yet>`); a new test
  should use the expected name, so the checklist finds it.
- A review always runs all tests. Tests that can't run (no tests for a level
  yet, no device connected for the device level, an aborted run) are listed
  on the page as "not all tests could be run", with the reason; failed tests
  are marked as such. `make gen_review` still finishes, so the review shows
  the state.
- The review always contains the test results: the checklist (one line per
  test, with "<n> of <m> checks ok") and the complete output of each test
  (`review/data/tests/<level>_<name>.txt`, collapsed on the page). A test
  prints each single check as a line `  ok      <what>` or
  `  FAILED  <what>`, so the review can count them. After adding or changing
  tests of an application, run `make gen_review` and commit the updated
  `review/` together with the tests.
- `make gen_review_all` does the same and starts an AI agent in between. The
  agent is the command line in `MIOS32_AI_CMD` (it gets the task as last
  argument and runs in the repository root); without it, a known agent CLI
  in `PATH` is used. Without an agent, the measured part is updated and the
  script prints the task to give to an AI assistant.
- An AI assistant working in the repository follows this skill directly
  (Claude Code and Copilot: `/gen-review`) and finishes with
  `bin/review_gen.sh --ai-done <app-dir>` (checks `ai/`, records the commit,
  assembles the page). `--data-only` collects the facts only.
- After a change, `make gen_review` can be run freely. Propose
  `make gen_review_all` only when the purpose or the architecture changed
  noticeably, or when the user asks for it. Commit the updated `review/`
  together with the change or right after it.
- Reference: `apps/sequencers/midibox_seq_v4/review`.
