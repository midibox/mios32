#!/bin/bash
###############################################################################
# review_gen.sh: generates the review of a MIOS32 application in
# <app-dir>/review (started by "make gen_review" and "make gen_review_all")
#
# SYNTAX: bin/review_gen.sh [--all | --data-only | --ai-done] <app-dir>
#
#   (default)    "make gen_review", cheap, no AI:
#                1. collect the measured facts in review/data: builds all
#                   cores of the application with ci_memcheck.sh, writes
#                   memusage/stack/source facts and draws review/memory.svg
#                   (bin/review_memory_svg.pl); runs all tests of the
#                   application (all levels, all cores) and records the
#                   results in review/data/tests.txt, including the tests
#                   that couldn't run (e.g. no device, no tests yet), and the
#                   expected tests in review/data/tests_expected.txt
#                2. assemble review/README.md and review/index.html
#                   (bin/review_page.pl) from the facts and the existing AI
#                   part in review/ai; the page shows which part is current
#                   and which might need a re-generation
#   --all        "make gen_review_all", costly, on demand: step 1, then an AI
#                agent rewrites review/ai following
#                .github/prompts/gen_review.prompt.md, then --ai-done
#   --data-only  only step 1
#   --ai-done    check the files in review/ai, record the commit they were
#                written for (review/ai/meta.txt), then step 2; run it after
#                an AI assistant has written review/ai without this script
#
# The AI agent is the command in MIOS32_AI_CMD; it gets the task as its last
# argument and runs in the repository root, e.g.:
#   MIOS32_AI_CMD="my-agent --non-interactive" make gen_review_all
# Without MIOS32_AI_CMD, a known agent CLI in PATH is used (currently: claude).
# Without any agent, the facts are updated and the script tells how to
# continue with an AI assistant (exit code 2).
#
# "make review" shows the result (bin/review_show.sh) - no AI needed.
#
# Runs with bash 3.2 (macOS) and Linux, requires perl and the ARM toolchain
# (arm-none-eabi-*) in PATH.
###############################################################################

set -u

ROOT="$( cd "$( dirname "${BASH_SOURCE[0]}" )/.." && pwd )"
SYNTAX="SYNTAX: $0 [--all | --data-only | --ai-done] <app-dir>"
MODE=cheap
APP_DIR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --all) MODE=all ;;
    --data-only) MODE=data ;;
    --ai-done) MODE=ai_done ;;
    -*) echo "$SYNTAX"; exit 1 ;;
    *) APP_DIR="$1" ;;
  esac
  shift
done
[[ -n "$APP_DIR" && -d "$APP_DIR" ]] || { echo "$SYNTAX"; exit 1; }
APP_DIR="$( cd "$APP_DIR" && pwd )"
APP=$(basename "$APP_DIR")
REL_DIR="${APP_DIR#$ROOT/}"
REVIEW="$APP_DIR/review"
DATA="$REVIEW/data"
AI="$REVIEW/ai"
PROMPT=".github/prompts/gen_review.prompt.md"

###############################################################################
# step 1: measured facts
###############################################################################
collect_data() {
  local out="${TMPDIR:-/tmp}/mios32_review"
  mkdir -p "$DATA"

  echo "Collecting the facts of $REL_DIR (builds all cores, takes a few minutes) ..."
  "$ROOT/bin/ci_memcheck.sh" --all-cores --out "$out" "$APP_DIR" > "$out.log" 2>&1
  local res="$out/$APP/memusage.txt"
  if [[ ! -s "$res" ]]; then
    echo "ERROR: no build succeeded, see $out.log"
    exit 1
  fi
  grep -q "FAILED (" "$out.log" && echo "WARNING: not all cores could be built, see $out.log"

  # flash/RAM per core, details per core, stack estimates
  cp "$res" "$DATA/memusage.txt"
  rm -f "$DATA"/memusage_*.txt "$DATA"/stack_*.txt
  local core
  for core in $(cut -d' ' -f1 "$res"); do
    (
      source "$ROOT/source_me_$core"
      O="$out/$APP/$core/project_build/p"
      perl "$ROOT/bin/memusage.pl" --top 15 "$O/project.elf" "$O/project.bin" \
        "$ROOT/etc/ld/$MIOS32_FAMILY/$MIOS32_PROCESSOR.ld"
    ) > "$DATA/memusage_$core.txt" 2>&1
    {
      echo "# task stack_define estimate size use worst_case_path"
      echo "# estimate: static worst case of bin/avstack.pl + 64 bytes for the context switch"
      echo "# (bytes, as reported by make test); size: configured stack size (bytes);"
      echo "# use above 100 % = the worst case could overflow the stack"
      awk 'NF >= 4 { e = $3 + 64; printf "%s %s %d %d %d%% %s\n", $1, $2, e, $4, e * 100 / $4, (NF >= 5 ? $5 : "-") }' "$out/$APP/$core.stack" 2>/dev/null
    } > "$DATA/stack_$core.txt"
  done

  # sources, modules, tasks, entry points
  (
    cd "$APP_DIR" || exit 1
    echo "# source files and lines per folder (application folder only)"
    find . -type d \( -name project_build -o -name review -o -name release -o -name ci -o -name .git \) -prune -o \
         -type f \( -name '*.c' -o -name '*.cpp' -o -name '*.h' -o -name '*.s' -o -name '*.inc' \) -print |
      sed 's|^\./||' | sort | while read -r f; do
        printf "%s %s\n" "$(dirname "$f")" "$(wc -l < "$f" | tr -d ' ')"
      done | awk '{ n[$1]++; l[$1] += $2 } END { for (d in n) printf "%-40s files=%d lines=%d\n", d, n[d], l[d] }' | sort
    echo
    echo "# MIOS32 modules and other makefiles included by the Makefile"
    grep -E '^[[:space:]]*-?include ' Makefile | sed 's/^[[:space:]]*-\{0,1\}include[[:space:]]*//'
    echo
    echo "# source files of other folders (Makefile)"
    grep -o -E '\.\./[^ \\]+\.(c|cpp|s)' Makefile | sort -u
    echo
    echo "# FreeRTOS tasks created by the application (file:line: call)"
    grep -rn --include='*.c' --include='*.cpp' -E 'xTaskCreate[[:space:]]*\(' . 2>/dev/null |
      grep -v -E '^\./(project_build|review|release)/' | sed 's/[[:space:]]\{2,\}/ /g'
    echo
    echo "# application hooks (APP_*) implemented in the application folder"
    grep -rhn --include='*.c' --include='*.cpp' -o -E '^(void|s32|extern "C" void|extern "C" s32) APP_[A-Za-z0-9_]+' . 2>/dev/null |
      sed 's/^[0-9]*://' | sort -u
  ) > "$DATA/facts.txt"

  # meta data
  local commit dirty toolchain
  commit=$(git -C "$ROOT" log -1 --format=%h -- "$APP_DIR" ":(exclude)$REL_DIR/review" 2>/dev/null)
  dirty=no
  [[ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no -- "$APP_DIR" 2>/dev/null | grep -v -E ' [^ ]*/review/')" ]] && dirty=yes
  toolchain=$(arm-none-eabi-gcc --version 2>/dev/null | head -1)
  {
    echo "app=$REL_DIR"
    echo "generated=$(date -u +%Y-%m-%d)"
    echo "commit=${commit:-unknown}"
    echo "uncommitted_changes=$dirty"
    echo "toolchain=$toolchain"
  } > "$DATA/meta.txt"

  local tc_short
  tc_short=$(echo "$toolchain" | sed -n 's/.*(\(Arm GNU Toolchain [^ )]*\).*/\1/p')
  perl "$ROOT/bin/review_memory_svg.pl" \
    --subtitle "Measured on $(date -u +%Y-%m-%d) for commit ${commit:-unknown}, built with ${tc_short:-${toolchain:-unknown toolchain}}" \
    "$DATA/memusage.txt" > "$REVIEW/memory.svg" || exit 1
  echo "Facts written to ${REVIEW#$ROOT/}/data, memory chart to ${REVIEW#$ROOT/}/memory.svg"
}

###############################################################################
# tests every MIOS32 application is expected to have (the plan of
# .github/instructions/mios32.todo.instructions.md); an application can
# replace the list with CI_EXPECTED_TESTS in ci/ci.cfg (same format:
# one test per line, "level/name|what it checks|plan (TODO) if not built yet")
###############################################################################
EXPECTED_TESTS_MIOS32="compile/memcheck|builds all cores; flash/RAM and compiler warnings against the baseline; task stack estimate|
compile/static_check|each compiler warning of the make output against the baseline; new warnings fail|MIOS32-TODO-1
virtual/boot|virtual prototype (Renode): boot, boot message, terminal command, a button press, MIDI out|MIOS32-TODO-2
device/boot|physical device (MIOS Studio): upload, boot message, terminal command|MIOS32-TODO-3"

###############################################################################
# all tests of the application (all levels, all cores) -> review/data/tests.txt
###############################################################################
run_tests() {
  local out="${TMPDIR:-/tmp}/mios32_review_test/$APP" log cores
  log="${TMPDIR:-/tmp}/mios32_review_test/$APP.log"
  mkdir -p "$(dirname "$out")"
  echo "Running all tests of $REL_DIR (all levels, all cores) ..."
  "$ROOT/bin/ci_run_tests.sh" --level all --all-cores --out "$out" "$APP_DIR" > "$log" 2>&1
  cores=$(sed -n 's/^Cores:[[:space:]]*//p' "$log")
  {
    echo "# results of: bin/ci_run_tests.sh --level all --all-cores (make test-all, test-virtual, test-device)"
    echo "# generated=$(date -u +%Y-%m-%d)"
    echo "# cores=$cores"
    echo "# level|test|result|note   (result: passed, failed, skipped, no-tests, not-run)"
    if grep -q "^No tests found" "$log"; then
      local level
      for level in compile virtual device; do
        echo "$level|-|no-tests|the application has no tests (ci/tests is missing)"
      done
    else
      awk -v dev="${MIOS32_TEST_DEVICE:-}" '
        /^=== [a-z]+\/[^ ]+: (PASSED|SKIPPED|FAILED)/ {
          split($2, lt, "/"); name = lt[2]; sub(/:$/, "", name)
          res = tolower($3); note = $0; sub(/^[^(]*/, "", note); gsub(/[()]/, "", note)
          if( res == "skipped" && lt[1] == "device" && dev == "" ) note = "MIOS32_TEST_DEVICE not set: no device connected"
          r[lt[1]] = r[lt[1]] lt[1] "|" name "|" res "|" note "\n"
        }
        /no tests yet for level:/ {
          s = $0; sub(/.*level: */, "", s); sub(/ *\(.*/, "", s)
          n = split(s, lv, " ")
          for(i = 1; i <= n; ++i) r[lv[i]] = lv[i] "|-|no-tests|no tests for this level yet\n"
        }
        END {
          split("compile virtual device", order, " ")
          for(i = 1; i <= 3; ++i) {
            if( order[i] in r ) printf "%s", r[order[i]]
            else print order[i] "|-|not-run|the test run ended early, see the log of make gen_review"
          }
        }' "$log"
    fi
  } > "$DATA/tests.txt"

  # output of each test -> review/data/tests/<level>_<name>.txt (shown on the
  # review page; the lines "  ok  ..." and "  FAILED  ..." are counted as checks)
  rm -rf "$DATA/tests"
  mkdir -p "$DATA/tests"
  awk -v dir="$DATA/tests" '
    /^=== [a-z]+\/[^ ]+ ===$/ { split($2, lt, "/"); f = dir "/" lt[1] "_" lt[2] ".txt"; printf "" > f; next }
    /^=== [a-z]+\/[^ ]+: / { if( f != "" ) close(f); f = ""; next }
    f != "" { print >> f }' "$log"
  # absolute paths of the machine aren't useful in the review
  local t
  for t in "$DATA"/tests/*.txt; do
    [[ -f "$t" ]] || continue
    perl -pi -e 's|\Q'"$out"'\E|<test-output>|g; s|\Q'"$ROOT"'\E|\$MIOS32_PATH|g' "$t"
  done

  # expected tests: CI_EXPECTED_TESTS of ci/ci.cfg, else the MIOS32 default
  local expected
  expected=$(CI_EXPECTED_TESTS=""; [[ -f "$APP_DIR/ci/ci.cfg" ]] && source "$APP_DIR/ci/ci.cfg" > /dev/null 2>&1; echo "$CI_EXPECTED_TESTS")
  {
    echo "# expected tests: level/name|what it checks|plan (TODO) if not built yet"
    if [[ -n "$expected" ]]; then
      echo "# from: CI_EXPECTED_TESTS in ci/ci.cfg"
    else
      echo "# from: the MIOS32 default in bin/review_gen.sh"
    fi
    printf "%s\n" "${expected:-$EXPECTED_TESTS_MIOS32}" | sed 's/^[[:space:]]*//' | grep -v '^$'
  } > "$DATA/tests_expected.txt"

  if grep -q '|failed|' "$DATA/tests.txt"; then
    echo "WARNING: tests failed (recorded in the review), see $log"
  elif grep -q -E '\|(skipped|no-tests|not-run)\|' "$DATA/tests.txt"; then
    echo "Not all tests could be run (recorded in the review), see $log"
  else
    echo "All tests passed."
  fi
}

###############################################################################
# AI part: the agent rewrites review/ai
###############################################################################
run_agent() {
  local task="Generate the review of the MIOS32 application in $REL_DIR: follow the instructions in $PROMPT. The measured facts in $REL_DIR/review/data are up to date."
  local cmd=()

  if [[ -n "${MIOS32_AI_CMD:-}" ]]; then
    read -r -a cmd <<< "$MIOS32_AI_CMD"
  elif command -v claude > /dev/null 2>&1; then
    cmd=(claude -p --allowedTools "Read,Glob,Grep,Write,Edit,Bash(xmllint:*),Bash(rsvg-convert:*),Bash(ls:*),Bash(git log:*),Bash(bin/review_gen.sh --ai-done:*)")
  fi
  if [[ ${#cmd[@]} -eq 0 ]]; then
    assemble
    echo
    echo "No AI agent found. The measured part is updated; to update the AI part, ask an AI assistant:"
    echo "  \"$task\""
    echo "or set MIOS32_AI_CMD to the command line of an AI agent that takes a task"
    echo "as its last argument, and run make gen_review_all again."
    exit 2
  fi

  echo "Writing the AI part of the review with: ${cmd[0]} ..."
  ( cd "$ROOT" && "${cmd[@]}" "$task" ) || { echo "ERROR: the AI agent failed"; exit 1; }
}

# check the AI files and record the commit they were written for
ai_done() {
  local ok=1 f title commit
  for f in meta.txt summary.md findings.md architecture.md purpose.svg architecture.svg; do
    [[ -s "$AI/$f" ]] || { echo "ERROR: ${AI#$ROOT/}/$f is missing"; ok=0; }
  done
  for f in "$AI"/*.svg; do
    [[ -f "$f" ]] || continue
    if command -v xmllint > /dev/null 2>&1; then
      xmllint --noout "$f" 2>/dev/null || { echo "ERROR: $f is no well-formed XML"; ok=0; }
    fi
    if grep -q -i -E '<script|(href|src)="(https?:|//)' "$f"; then
      echo "ERROR: $f contains scripts or external resources"; ok=0
    fi
  done
  [[ $ok -eq 1 ]] || exit 1

  title=$(sed -n 's/^title=//p' "$AI/meta.txt")
  commit=$(git -C "$ROOT" log -1 --format=%h -- "$APP_DIR" ":(exclude)$REL_DIR/review" 2>/dev/null)
  {
    echo "title=${title:-$APP}"
    echo "generated=$(date -u +%Y-%m-%d)"
    echo "commit=${commit:-unknown}"
  } > "$AI/meta.txt"
}

###############################################################################
# README.md and index.html
###############################################################################
assemble() {
  local fc ac behind=-1
  fc=$(sed -n 's/^commit=//p' "$DATA/meta.txt" 2>/dev/null)
  ac=$(sed -n 's/^commit=//p' "$AI/meta.txt" 2>/dev/null)
  if [[ -n "$fc" && -n "$ac" && "$fc" != unknown && "$ac" != unknown ]]; then
    behind=$(git -C "$ROOT" rev-list --count "$ac..$fc" -- "$APP_DIR" ":(exclude)$REL_DIR/review" 2>/dev/null || echo -1)
  fi
  perl "$ROOT/bin/review_page.pl" --ai-behind "$behind" "$REVIEW" || exit 1
  echo "Review ready: ${REVIEW#$ROOT/} - show it with: make review"
  [[ ! -f "$AI/meta.txt" ]] && echo "The AI part (texts, purpose and architecture) is not generated yet: make gen_review_all"
  [[ "$behind" -gt 0 ]] && echo "The AI part is $behind commit(s) older than the application: regenerate it with make gen_review_all"
  return 0
}

case "$MODE" in
  cheap)   collect_data; run_tests; assemble ;;
  data)    collect_data ;;
  ai_done) ai_done; assemble ;;
  all)     collect_data; run_tests; run_agent; ai_done; assemble ;;
esac
