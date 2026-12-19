#!/bin/bash
################################################################################
# MIOS Studio: tests of the headless batch mode (--batch / --headless)
#
#   ci/test_headless.sh [<binary>]
#
# Without hardware, the tests check that wrong options and unknown MIDI ports
# end with an error message and exit code 1, and that no dialog blocks the run
# (each call has a timeout).
#
# With a core (e.g. a MIDIbox running MIOS32) connected, set
#   MIOS_STUDIO_TEST_PORT=<part of the MIDI port name, e.g. "MIDIbox SEQ">
# to also test a query, a terminal command and missing files. Note: the
# selected ports are stored in the MIOS Studio settings, like in the GUI.
#
# Default binary: the Debug build of `make debug` for this platform.
# Linux without display: the tests run with xvfb-run if it is installed.
# Windows isn't supported by this script.
################################################################################

cd "$(dirname "$0")/.." || exit 1

TIMEOUT=${MIOS_STUDIO_TEST_TIMEOUT:-30}
PORT=${MIOS_STUDIO_TEST_PORT:-}

case "$(uname -s)" in
  Darwin) DEFAULT_BIN=Builds/MacOSX/build/Debug/MIOS_Studio_Debug.app/Contents/MacOS/MIOS_Studio_Debug ;;
  Linux)  DEFAULT_BIN=Builds/Linux/build/MIOS_Studio_Debug ;;
  *)      echo "ERROR: $(uname -s) isn't supported by this script"; exit 1 ;;
esac
BIN=${1:-$DEFAULT_BIN}

if [ ! -x "$BIN" ]; then
  echo "ERROR: $BIN not found - build it first with: make debug"
  exit 1
fi

PREFIX=""
if [ "$(uname -s)" = "Linux" ] && [ -z "$DISPLAY" ]; then
  if command -v xvfb-run >/dev/null 2>&1; then
    PREFIX="xvfb-run -a"
  else
    echo "ERROR: no X display and no xvfb-run - MIOS Studio needs an X server"
    exit 1
  fi
fi

OUT=$(mktemp "${TMPDIR:-/tmp}/mios_studio_test.XXXXXX") || exit 1
trap 'rm -f "$OUT"' EXIT

NUM_PASSED=0
NUM_FAILED=0

# run_test <name> <expected exit code> <text expected in the output> <options...>
run_test()
{
  name=$1; expected_rc=$2; expected_text=$3
  shift 3

  # the alarm kills MIOS Studio if it hangs, e.g. on a dialog (exit code 142)
  $PREFIX perl -e 'alarm shift; exec @ARGV or exit 127' "$TIMEOUT" "$BIN" "$@" >"$OUT" 2>&1
  rc=$?

  if [ $rc -eq 142 ]; then
    result="FAILED (no exit after ${TIMEOUT}s - waiting for a dialog?)"
  elif [ $rc -ne "$expected_rc" ]; then
    result="FAILED (exit code $rc, expected $expected_rc)"
  elif ! grep -q -- "$expected_text" "$OUT"; then
    result="FAILED (output doesn't contain '$expected_text')"
  else
    result="passed"
  fi

  if [ "$result" = "passed" ]; then
    NUM_PASSED=$((NUM_PASSED + 1))
    echo "[passed] $name"
  else
    NUM_FAILED=$((NUM_FAILED + 1))
    echo "[FAILED] $name: $result"
    echo "         options: $*"
    grep -v "Leaked objects\|Assertion failure" "$OUT" | tail -10 | sed 's/^/         | /'
  fi
}

echo "Testing $BIN"

# no hardware needed
run_test "help lists the headless option" 1 "--headless" --headless --help
run_test "unknown option" 1 "unknown command line parameter" --headless --no_such_option
run_test "unknown MIDI IN port, no dialog" 1 "MIDI IN Port '__no_such_port__' not found" --batch --in=__no_such_port__
run_test "unknown MIDI OUT port, no dialog" 1 "MIDI OUT Port '__no_such_port__' not found" --batch --out=__no_such_port__

# with a connected core
if [ -n "$PORT" ]; then
  run_test "query the core" 0 "Operating System:" --batch --in="$PORT" --out="$PORT" --query
  run_test "terminal command" 0 "MIOS Terminal command: help" --batch --in="$PORT" --out="$PORT" --terminal=help --wait=1
  run_test "missing .hex file, later jobs skipped" 1 "Skipping the remaining jobs" --batch --in="$PORT" --out="$PORT" --upload_hex=/__no_such_file__.hex --terminal=help
  run_test "missing .syx file" 1 "doesn't exist" --batch --in="$PORT" --out="$PORT" --send_syx=/__no_such_file__.syx
  run_test "missing SD card file" 1 "doesn't exist" --batch --in="$PORT" --out="$PORT" --upload_file=/__no_such_file__.ngc
else
  echo "(tests with a core skipped: set MIOS_STUDIO_TEST_PORT to run them)"
fi

echo "$NUM_PASSED passed, $NUM_FAILED failed"
[ $NUM_FAILED -eq 0 ]
