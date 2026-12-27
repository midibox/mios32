---
name: github-release
description: "Release a change on GitHub when the maintainer asks to \"release it in/on GitHub\", \"publish\" or \"merge and push\": commit on the topic branch, merge into master, push, delete the branch, follow CI. Not a GitHub Releases entry, a tag or a firmware package (that is make release / release.sh)."
argument-hint: "[branch]"
---

In this repository, "release in GitHub" means: the change goes onto `master`
on GitHub. It does **not** mean a GitHub Releases entry (`gh release`), a tag
or uploaded binaries; the repository uses none of them for its tools. Tags
like `midibox_seq_v4_098` are created only when the maintainer asks for a
new release package with `release.sh` (`make release VERSION=<version>`),
and the tag name is the package name (see skill `app-setup`, "release.sh").
For a release package, follow skill `app-setup`, "Release order": the review
is made and committed before the merge, the package and the tag come after.
MIOS Studio has its own release process without review and tag: skill
`mios-studio`, "Release packages".

The request to release is the maintainer's permission to commit, merge and
push this change set. It doesn't cover later change sets: ask again for those.

## Steps

1. **Branch**: the change must be on its own topic branch from master (see
   `.github/copilot-instructions.md`, "Git"). If it was made on master
   without a commit, create the branch now (`git checkout -b <topic>`); the
   uncommitted changes move along. Never commit directly on master.
2. **Check what goes in** (`git status --short`, `git diff --stat`):
   - only the files of this change; no build output (`project_build/`,
     `project.hex`, `release/`, binaries of tools), no `compile_commands.json`,
     no secrets, no unrelated edits of the maintainer
   - line endings unchanged (`git diff --stat` counts only the changed lines)
   - new binaries of a tool are covered by a `.gitignore`
   - the tests of the change have run (`make test` of the application or
     tool, skill `app-tests`); if they couldn't, say so in the report
3. **Commit** on the topic branch: `git add <files>` (named files, not
   `git add -A`), message with a subject `<component>: <summary>` (e.g.
   `mios32_terminal: ...`, `MIDIbox SEQ V4: ...`), a blank line, then short
   lines or bullets with what changed and why, and the attribution lines
   the session prescribes.
4. **Merge** into an up-to-date master:
   ```
   git checkout master
   git pull --ff-only
   git merge --no-ff -m "Merge branch '<topic>'" <topic>
   ```
   On a conflict or if `pull --ff-only` fails: stop (`git merge --abort`)
   and ask the maintainer.
5. **Push**: `git push origin master`. Never force-push.
6. **Delete the branch** locally: `git branch -d <topic>` (`-d`, not `-D`: it
   refuses if the branch isn't merged). If the branch had also been pushed,
   ask before deleting it on GitHub.
7. **CI**: `gh run list --branch master --limit 3`, then
   `gh run watch <id> --exit-status` in the background (see "Git" in
   `.github/copilot-instructions.md`). The workflow
   `.github/workflows/mios32_tests.yml` only runs for changed paths in its
   `on.push.paths` list (firmware, modules, `bin/ci_*.sh`, ...); changes of
   e.g. `tools/` or `.claude/` start no run. Then say so instead of waiting.

## Report

- commit and merge commit (short hashes), pushed range (`<old>..<new>`)
- branch deleted
- CI: passed / failed (cause) / no run for these paths
- what was not done, e.g. tests that couldn't run
