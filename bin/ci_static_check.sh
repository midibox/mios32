#!/bin/bash
###############################################################################
# ci_static_check.sh: builds a MIOS32 application and checks the compiler
# warnings of the make output against a baseline: every warning that isn't in
# the baseline fails the check, even if the total number stays the same.
#
# SYNTAX: bin/ci_static_check.sh [--all-cores | --cores "<cores>"] [--update] [--out <dir>] <app-dir>
#
#   (default)          build the cores of CI_CORES (ci/ci.cfg)
#   --all-cores        build CI_CORES and CI_OPTIONAL_CORES
#   --cores "<cores>"  build only these cores (space separated)
#   --update           store the warnings as new baseline
#                      (baseline lines of cores that weren't built are kept)
#   --out <dir>        build directory (default: $TMPDIR/mios32_static_check)
#
#   e.g. bin/ci_static_check.sh --update apps/sequencers/midibox_seq_v4
#
# Usually started by "make test" (see bin/ci_run_tests.sh), through
# <app>/ci/tests/compile/static_check.sh.
#
# Per application directory:
#   ci/static_check_baseline.txt  the accepted warnings, committed to the repo
#                                 (create/update with --update), one per line:
#                                 <core>|<file>|<-W option>|<message>
#   ci/ci.cfg                     optional: CI_CORES, CI_OPTIONAL_CORES (see
#                                 bin/ci_memcheck.sh)
#
# A warning is identified by core, file (relative to the repository root),
# -W option and message, without the line number, so that the baseline stays
# valid when code above it moves. A warning in a header file is counted once,
# even if several source files include it. The build runs with LC_ALL=C, so
# that the messages are the same on every machine (no localized quotes).
# Warnings of make itself (Makefile, *.mk) are ignored: their text differs
# between make versions (3.81 on macOS, 4.x on Linux).
# build.log holds the compiler messages only (stderr of make).
#
# The builds are done in a separate directory, project.hex and project_build/
# of the working copy are not touched.
#
# Exit code is 1 if a build failed, if there is a warning that isn't in the
# baseline, or if there is no baseline for a core.
#
# Runs with bash 3.2 (macOS) and Linux, requires perl and the ARM toolchain
# (arm-none-eabi-*) in PATH.
###############################################################################

set -u

ROOT="$( cd "$( dirname "${BASH_SOURCE[0]}" )/.." && pwd )"
OUT="${TMPDIR:-/tmp}/mios32_static_check"
UPDATE=0
APP_DIR=""
CORE_SEL=""   # "" = CI_CORES, "all" = CI_CORES + CI_OPTIONAL_CORES, else list of cores
SYNTAX="SYNTAX: $0 [--all-cores | --cores \"<cores>\"] [--update] [--out <dir>] <app-dir>"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --update) UPDATE=1 ;;
    --out) OUT="$2"; shift ;;
    --all-cores) CORE_SEL="all" ;;
    --cores) CORE_SEL="$2"; shift ;;
    -*) echo "$SYNTAX"; exit 1 ;;
    *) [[ -d "$1" ]] || { echo "ERROR: directory '$1' not found"; exit 1; }
       [[ -z "$APP_DIR" ]] || { echo "$SYNTAX"; exit 1; }
       APP_DIR="$( cd "$1" && pwd )" ;;
  esac
  shift
done
[[ -n "$APP_DIR" ]] || { echo "$SYNTAX"; exit 1; }

CI_CORES="MBHP_CORE_STM32F4 MBHP_CORE_LPC17"
CI_OPTIONAL_CORES="MBHP_CORE_STM32"
[[ -f "$APP_DIR/ci/ci.cfg" ]] && source "$APP_DIR/ci/ci.cfg"
if [[ "$CORE_SEL" == "all" ]]; then
  BUILD_CORES="$CI_CORES $CI_OPTIONAL_CORES"
elif [[ -n "$CORE_SEL" ]]; then
  BUILD_CORES="$CORE_SEL"
else
  BUILD_CORES="$CI_CORES"
fi

app=$(basename "$APP_DIR")
rel_app=${APP_DIR#$ROOT/}
BASELINE="$APP_DIR/ci/static_check_baseline.txt"
JOBS=$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4)
mkdir -p "$OUT"

# warnings of a build log: "<core>|<file>|<-W option>|<message>\t<file>:<line>"
# sorted; one line per warning (a header warning only once)
extract() { # <core> <build.log>
  LC_ALL=C perl -e '
    use strict; use Cwd qw(realpath);
    my ($core, $log, $root, $app) = @ARGV;
    my %seen;
    open(my $h, "<", $log) or die "$log: $!\n";
    while( <$h> ) {
      chomp;
      next unless /^(\S.*?):(\d+):(?:(\d+):)? warning: (.*?)(?: \[(-W[^\]]+)\])?$/;
      my ($file, $line, $col, $msg, $opt) = ($1, $2, $3 // 0, $4, $5 // "-");
      # warnings of make itself (e.g. a Makefile overrides a target) are no
      # compiler warnings; their text differs between make versions
      next if $file =~ m{(^|/)(GNUmakefile|[Mm]akefile|[^/]+\.mk)$};
      my $abs = ($file =~ m|^/|) ? $file : "$app/$file";
      $abs = realpath($abs) // $abs;
      (my $rel = $abs) =~ s|^\Q$root\E/||;
      next if $seen{"$rel:$line:$col:$msg"}++;
      print "$core|$rel|$opt|$msg\t$rel:$line\n";
    }' "$1" "$2" "$ROOT" "$APP_DIR" | LC_ALL=C sort
}

FAILED=0
ALL="$OUT/$app/warnings.txt"
mkdir -p "$OUT/$app"
: > "$ALL"
for core in $BUILD_CORES; do
  T="$OUT/$app/$core"
  O="$T/project_build/p"
  rm -rf "$T"
  mkdir -p "$O"
  printf "Building %-24s for %-18s ... " "$app" "$core"
  if (
    source "$ROOT/source_me_$core"
    cd "$APP_DIR" || exit 1
    export LC_ALL=C
    make -s PROJECT_OUT="$O" dirs > /dev/null 2>&1
    # compiler messages (stderr) apart from the progress lines of make
    # (stdout): with -j, both would mix within a line (make 3.81 of macOS
    # has no --output-sync)
    make -s -j"$JOBS" KEEP_HEX=1 PROJECT_OUT="$O" "$O/project.elf" > "$T/make.log" 2> "$T/build.log"
  ); then
    extract "$core" "$T/build.log" > "$T/warnings.txt"
    cat "$T/warnings.txt" >> "$ALL"
    echo "ok ($(wc -l < "$T/warnings.txt" | tr -d ' ') warnings)"
  else
    echo "FAILED (see $T/build.log)"
    tail -20 "$T/build.log"
    FAILED=1
  fi
done
[[ $FAILED -eq 0 ]] || { echo "FAILED: build error"; exit 1; }

if [[ $UPDATE -eq 1 ]]; then
  {
    echo "# compiler warnings accepted by bin/ci_static_check.sh: <core>|<file>|<-W option>|<message>"
    echo "# update with: bin/ci_static_check.sh --all-cores --update $rel_app"
    echo "# toolchain: $(${MIOS32_GCC_PREFIX:-arm-none-eabi}-gcc --version | head -1)"
    if [[ -f "$BASELINE" ]]; then
      grep -v '^#' "$BASELINE" | while IFS= read -r l; do
        [[ " $BUILD_CORES " == *" ${l%%|*} "* ]] || echo "$l"
      done
    fi
    cut -f1 "$ALL"
  } > "$BASELINE.new"
  { grep '^#' "$BASELINE.new"; grep -v '^#' "$BASELINE.new" | LC_ALL=C sort; } > "$BASELINE"
  rm -f "$BASELINE.new"
  echo "Baseline updated: $BASELINE"
  exit 0
fi

echo
echo "Warnings in the make output, compared with ci/static_check_baseline.txt:"
for core in $BUILD_CORES; do
  W="$OUT/$app/$core/warnings.txt"
  total=$(wc -l < "$W" | tr -d ' ')
  in_app=$(cut -f1 "$W" | cut -d'|' -f2 | grep -c "^$rel_app/")
  if ! grep -q "^$core|" "$BASELINE" 2>/dev/null && [[ $total -gt 0 ]]; then
    echo "  FAILED  $core: $total warnings, but no baseline for this core"
    FAILED=1
    continue
  fi
  grep "^$core|" "$BASELINE" 2>/dev/null | LC_ALL=C sort > "$OUT/$app/$core/baseline.txt"
  cut -f1 "$W" > "$OUT/$app/$core/now.txt"
  new=$(LC_ALL=C comm -13 "$OUT/$app/$core/baseline.txt" "$OUT/$app/$core/now.txt")
  gone=$(LC_ALL=C comm -23 "$OUT/$app/$core/baseline.txt" "$OUT/$app/$core/now.txt" | grep -c .)
  if [[ -z "$new" ]]; then
    echo "  ok      $core: no new warnings ($total, $in_app of them in $rel_app)"
  else
    echo "  FAILED  $core: $(echo "$new" | grep -c .) new warnings:"
    # with the location of the first warning of each kind
    echo "$new" | LC_ALL=C sort -u | while IFS= read -r k; do
      loc=$(awk -F'\t' -v k="$k" '$1 == k { print $2; exit }' "$W")
      rest=${k#*|*|}
      echo "            $loc: ${rest#*|} [${rest%%|*}]"
    done
    FAILED=1
  fi
  if [[ $gone -gt 0 ]]; then
    echo "          $gone warnings of the baseline are gone: update it with"
    echo "          bin/ci_static_check.sh --all-cores --update $rel_app"
  fi
done

echo
if [[ $FAILED -ne 0 ]]; then
  echo "FAILED: new compiler warnings (build logs in $OUT/$app). Fix them, or, if"
  echo "a warning is accepted, update the baseline and give the reason in the commit message."
  exit 1
fi
echo "OK: no new compiler warnings"
exit 0
