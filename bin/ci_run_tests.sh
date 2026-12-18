#!/bin/bash
###############################################################################
# ci_run_tests.sh: runs the tests of a MIOS32 application
#
# SYNTAX: ci_run_tests.sh [--level <level>] [--all-cores | --cores "<cores>"] [--out <dir>] [<app-dir>] [<test> ...]
#
#   <app-dir>          application folder (default: current folder)
#   <test>             run only these tests: file name in ci/tests/<level>,
#                      with or without .sh, default: all tests of the level
#   --level <level>    test level (default: compile):
#                        compile  builds and static checks, no hardware needed
#                        virtual  tests with a virtual prototype (emulation)
#                        device   tests with a physical device
#                        all      all levels in this order
#   (default)          test the cores of CI_CORES in ci/ci.cfg
#                      (default: MBHP_CORE_STM32F4 MBHP_CORE_LPC17)
#   --all-cores        also test CI_OPTIONAL_CORES (default: MBHP_CORE_STM32)
#   --cores "<cores>"  test only these cores, e.g. --cores MBHP_CORE_STM32F4
#   --out <dir>        output folder (default: $TMPDIR/mios32_test/<app>)
#
# Usually started from the application folder with:
#   make test          compile level, priority cores (= ci_run_tests.sh .)
#   make test-all      compile level, all supported cores
#   make test-virtual  virtual prototype level
#   make test-device   physical device level
#
# Layout of an application:
#   ci/ci.cfg              optional configuration (sourced by bash), see
#                          bin/ci_memcheck.sh for the variables
#   ci/tests/compile/*.sh  compile tests and static checks
#   ci/tests/virtual/*.sh  tests with a virtual prototype
#   ci/tests/device/*.sh   tests with a physical device
#   ci/bin/                helper scripts of the application's tests
#   Generic scripts for all applications are in $MIOS32_PATH/bin.
#   The tests of a level run in alphabetical order.
#
# A test is an executable bash script. It gets these environment variables:
#   MIOS32_PATH        repository root
#   APP_DIR            absolute path of the application folder
#   CI_DIR             $APP_DIR/ci
#   TEST_LEVEL         compile, virtual or device
#   TEST_CORES         cores to test, space separated, in priority order
#   TEST_OUT           empty output folder of this test
#   MIOS32_TEST_DEVICE set by the user for device tests (how to reach the
#                      device, e.g. the MIDI port); device tests skip if empty
# Exit code: 0 = passed, 77 = skipped, anything else = failed.
#
# The exit code of this script is 1 if a test failed. A level without tests
# is reported, but isn't an error.
# Runs with bash 3.2 (macOS) and Linux; requires the tools the tests need
# (for the builds: perl and the ARM toolchain arm-none-eabi-* in PATH).
###############################################################################

set -u

ROOT="$( cd "$( dirname "${BASH_SOURCE[0]}" )/.." && pwd )"
SYNTAX="SYNTAX: $0 [--level compile|virtual|device|all] [--all-cores | --cores \"<cores>\"] [--out <dir>] [<app-dir>] [<test> ...]"
ALL_LEVELS="compile virtual device"
LEVEL="compile"
CORE_SEL=""
OUT=""
APP_DIR=""
TESTS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --level) LEVEL="$2"; shift ;;
    --all-cores) CORE_SEL="all" ;;
    --cores) CORE_SEL="$2"; shift ;;
    --out) OUT="$2"; shift ;;
    -h|--help) echo "$SYNTAX"; exit 0 ;;
    -*) echo "$SYNTAX"; exit 1 ;;
    *) if [[ -z "$APP_DIR" && -d "$1" ]]; then APP_DIR="$1"; else TESTS+=( "${1%.sh}" ); fi ;;
  esac
  shift
done

case "$LEVEL" in
  all) LEVELS="$ALL_LEVELS" ;;
  compile|virtual|device) LEVELS="$LEVEL" ;;
  *) echo "ERROR: unknown level '$LEVEL'"; echo "$SYNTAX"; exit 1 ;;
esac

APP_DIR="$( cd "${APP_DIR:-.}" && pwd )"
CI_DIR="$APP_DIR/ci"
app=$(basename "$APP_DIR")
if [[ ! -d "$CI_DIR/tests" ]]; then
  echo "No tests found: $CI_DIR/tests doesn't exist."
  echo "See $ROOT/bin/ci_run_tests.sh for how to add tests."
  exit 1
fi

# cores (same defaults as bin/ci_memcheck.sh)
CI_CORES="MBHP_CORE_STM32F4 MBHP_CORE_LPC17"
CI_OPTIONAL_CORES="MBHP_CORE_STM32"
[[ -f "$CI_DIR/ci.cfg" ]] && source "$CI_DIR/ci.cfg"
case "$CORE_SEL" in
  "")  TEST_CORES="$CI_CORES" ;;
  all) TEST_CORES="$CI_CORES $CI_OPTIONAL_CORES" ;;
  *)   TEST_CORES="$CORE_SEL" ;;
esac
TEST_CORES=$(echo $TEST_CORES) # normalize spaces

OUT="${OUT:-${TMPDIR:-/tmp}/mios32_test/$app}"
# only one run per output folder: parallel runs would delete each other's builds
mkdir -p "$(dirname "$OUT")"
LOCK="$OUT.lock"
if ! mkdir "$LOCK" 2>/dev/null; then
  echo "ERROR: another run is using $OUT"
  echo "       Wait until it has finished, use --out <dir>, or remove the lock"
  echo "       if no run is active: rmdir $LOCK"
  exit 1
fi
trap 'rmdir "$LOCK" 2>/dev/null' EXIT
mkdir -p "$OUT"

export MIOS32_PATH="$ROOT"
export APP_DIR CI_DIR TEST_CORES
export MIOS32_TEST_DEVICE="${MIOS32_TEST_DEVICE:-}"

echo "Application: $APP_DIR"
echo "Levels:      $LEVELS"
echo "Cores:       $TEST_CORES"
echo "Output:      $OUT"

passed=(); failed=(); skipped=(); empty=()
for level in $LEVELS; do
  export TEST_LEVEL="$level"
  found=0
  for t in "$CI_DIR/tests/$level"/*.sh; do
    [[ -f "$t" ]] || continue
    name=$(basename "$t" .sh)
    if [[ ${#TESTS[@]} -gt 0 ]]; then
      match=0
      for sel in "${TESTS[@]}"; do [[ "$sel" == "$name" || "$sel" == "$level/$name" ]] && match=1; done
      [[ $match -eq 1 ]] || continue
    fi
    found=1

    echo
    echo "=== $level/$name ==="
    export TEST_OUT="$OUT/$level/$name"
    rm -rf "$TEST_OUT"
    mkdir -p "$TEST_OUT"
    start=$(date +%s)
    bash "$t"
    rc=$?
    secs=$(( $(date +%s) - start ))
    case $rc in
      0)  passed+=( "$level/$name" );  echo "=== $level/$name: PASSED (${secs}s)" ;;
      77) skipped+=( "$level/$name" ); echo "=== $level/$name: SKIPPED" ;;
      *)  failed+=( "$level/$name" );  echo "=== $level/$name: FAILED (exit code $rc, ${secs}s)" ;;
    esac
  done
  [[ $found -eq 1 ]] || empty+=( "$level" )
done

total=$(( ${#passed[@]} + ${#failed[@]} + ${#skipped[@]} ))
echo
echo "Summary for $app ($TEST_CORES):"
echo "  passed:  ${#passed[@]}${passed[*]+ (${passed[*]})}"
echo "  skipped: ${#skipped[@]}${skipped[*]+ (${skipped[*]})}"
echo "  failed:  ${#failed[@]}${failed[*]+ (${failed[*]})}"
[[ ${#empty[@]} -gt 0 ]] && echo "  no tests yet for level: ${empty[*]} (see .github/instructions/mios32.todo.instructions.md)"
if [[ $total -eq 0 && ${#TESTS[@]} -gt 0 ]]; then
  echo "No test matched: ${TESTS[*]}"
  exit 1
fi
[[ ${#failed[@]} -eq 0 ]] || exit 1
exit 0
