#!/bin/bash
# Builds the application for $TEST_CORES and compares the compiler warnings of
# the make output with ci/static_check_baseline.txt: a warning that isn't in
# the baseline fails the test.
# Started by "make test", see $MIOS32_PATH/bin/ci_run_tests.sh
exec "$MIOS32_PATH/bin/ci_static_check.sh" --cores "$TEST_CORES" --out "$TEST_OUT" "$APP_DIR"
