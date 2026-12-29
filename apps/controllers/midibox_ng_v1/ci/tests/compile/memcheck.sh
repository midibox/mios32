#!/bin/bash
# Builds the application for $TEST_CORES and compares flash/RAM consumption
# and the number of compiler warnings with ci/memusage_baseline.txt.
# Also prints the static task stack estimates (warnings only).
# Started by "make test", see $MIOS32_PATH/bin/ci_run_tests.sh
exec "$MIOS32_PATH/bin/ci_memcheck.sh" --cores "$TEST_CORES" --out "$TEST_OUT" "$APP_DIR"
