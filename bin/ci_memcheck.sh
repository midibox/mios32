#!/bin/bash
###############################################################################
# ci_memcheck.sh: builds MIOS32 applications and checks their flash/RAM
# consumption and the number of compiler warnings against a baseline. Also
# prints a static estimate of the FreeRTOS task stack usage.
#
# SYNTAX: bin/ci_memcheck.sh [--all-cores | --cores "<cores>"] [--update] [--out <dir>] <app-dir> [<app-dir> ...]
#
#   (default)          build the cores of CI_CORES
#   --all-cores        build CI_CORES and CI_OPTIONAL_CORES
#   --cores "<cores>"  build only these cores (space separated)
#   --update           store the measured values as new baseline of each app
#                      (baseline lines of cores that weren't built are kept)
#   --out <dir>        build directory (default: $TMPDIR/mios32_memcheck)
#
#   e.g. bin/ci_memcheck.sh apps/sequencers/midibox_seq_v4 apps/sequencers/midibox_seq_v4_lite
#
# Usually started by "make test" (see bin/ci_run_tests.sh).
#
# Per application directory:
#   ci/memusage_baseline.txt  measured values, committed to the repo
#                             (create/update with --update)
#   ci/ci.cfg                 optional, sourced by this script:
#                               CI_CORES="MBHP_CORE_STM32F4 MBHP_CORE_LPC17"
#                                 cores tested by default, in priority order
#                               CI_OPTIONAL_CORES="MBHP_CORE_STM32"
#                                 further supported cores, only with --all-cores
#                               CI_STACK_TASKS="<task function>:<STACK_SIZE define>
#                                               ..."
#                               CI_STACK_CALLS="<caller> <callee>
#                                               !<function treated as leaf>
#                                               ..."
#                             see STACK_TASKS_MIOS32 and STACK_CALLS_MIOS32 below
#                               CI_EXPECTED_TESTS="<level>/<name>|<what it checks>|<TODO>
#                                                  ..."
#                                 tests the review checklist expects (make
#                                 gen_review), default: EXPECTED_TESTS_MIOS32
#                                 in bin/review_gen.sh
#
# Environment:
#   MEM_TOLERANCE        allowed growth in bytes before the check fails (default: 0)
#   GITHUB_STEP_SUMMARY  if set (GitHub Actions), a markdown summary is appended
#
# The builds are done in a separate directory, project.hex and project_build/
# of the working copy are not touched.
#
# Exit code is 1 if a build failed, if flash or RAM consumption grew by more
# than MEM_TOLERANCE bytes, or if there are more compiler warnings than in the
# baseline (make's own warnings, e.g. "-jN forced in submake" when the test
# runs under make -j, aren't counted). Stack estimates only print warnings; on the cores
# of STACK_ACCEPTED_CORES an estimate above the stack size is accepted: the
# worst case is tolerated there, because few users still use the STM32F103
# and the LPC1769 has no RAM left for bigger stacks (maintainer decision).
#
# Runs with bash 3.2 (macOS) and Linux, requires perl and the ARM toolchain
# (arm-none-eabi-*) in PATH.
###############################################################################

set -u

ROOT="$( cd "$( dirname "${BASH_SOURCE[0]}" )/.." && pwd )"
OUT="${TMPDIR:-/tmp}/mios32_memcheck"
UPDATE=0
TOL=${MEM_TOLERANCE:-0}
APP_DIRS=()
CORE_SEL=""   # "" = CI_CORES, "all" = CI_CORES + CI_OPTIONAL_CORES, else list of cores
SYNTAX="SYNTAX: $0 [--all-cores | --cores \"<cores>\"] [--update] [--out <dir>] <app-dir> [<app-dir> ...]"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --update) UPDATE=1 ;;
    --out) OUT="$2"; shift ;;
    --all-cores) CORE_SEL="all" ;;
    --cores) CORE_SEL="$2"; shift ;;
    -*) echo "$SYNTAX"; exit 1 ;;
    *) [[ -d "$1" ]] || { echo "ERROR: directory '$1' not found"; exit 1; }
       APP_DIRS+=( "$( cd "$1" && pwd )" ) ;;
  esac
  shift
done
if [[ ${#APP_DIRS[@]} -eq 0 ]]; then
  echo "$SYNTAX"
  exit 1
fi

# Core priority for all MIOS32 applications (unless ci/ci.cfg says otherwise):
# MBHP_CORE_STM32F4 first, then MBHP_CORE_LPC17; other cores are optional.
DEFAULT_CORES="MBHP_CORE_STM32F4 MBHP_CORE_LPC17"
DEFAULT_OPTIONAL_CORES="MBHP_CORE_STM32"
STACK_ACCEPTED_CORES="MBHP_CORE_STM32 MBHP_CORE_LPC17"
JOBS=$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4)
GCC_PREFIX=${MIOS32_GCC_PREFIX:-arm-none-eabi}
TOOLCHAIN="$($GCC_PREFIX-gcc --version | head -1)"

# Task entry function : stack size define
# Applications add their own tasks in CI_STACK_TASKS of ci/ci.cfg.
STACK_TASKS_MIOS32="TASK_Hooks:MIOS32_TASK_HOOKS_STACK_SIZE
TASK_MIDI_Hooks:MIOS32_TASK_MIDI_HOOKS_STACK_SIZE
UIP_TASK_Handler:UIP_TASK_STACK_SIZE"

# Call edges for avstack.pl --calls (see bin/avstack.pl):
# calls via function pointers are invisible in the object code, they are
# added as "caller callee" lines. A callee name matches the functions of this
# name in all files (e.g. static UI callbacks with the same name).
# "!func" ignores the callees of func, used for fatal error paths that never
# return, and for debug features that are disabled by default (e.g. the UDP
# monitor of uip_task_standard, enabled with the terminal command "udpmon").
# Applications add their own edges in CI_STACK_CALLS of ci/ci.cfg.
STACK_CALLS_MIOS32="MIOS32_DIN_Handler APP_DIN_NotifyToggle
MIOS32_ENC_Handler APP_ENC_NotifyChange
MIOS32_AIN_Handler APP_AIN_NotifyChange
MIOS32_MIDI_ReceivePackage APP_MIDI_NotifyPackage
!_abort
!vApplicationMallocFailedHook
!vApplicationStackOverflowHook
!UIP_TASK_UDP_MonitorPacket"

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
REPORT="$OUT/report.txt"
: > "$REPORT"
FAILED=0
BUILD_FAILED=0

get() { echo "$1" | tr ' ' '\n' | grep "^$2=" | cut -d= -f2; }
kb() { awk -v b="$1" 'BEGIN { printf "%.1fK", b/1024 }'; }
say() { echo "$@" | tee -a "$REPORT"; }
sayf() { printf "$@" | tee -a "$REPORT"; }

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  {
    echo "## MIOS32 memory check"
    echo
    echo "Toolchain: \`$TOOLCHAIN\`"
    echo
    echo "| Application | Core | Flash used | Flash free | RAM used | RAM free | RAM2 used | Δ Flash | Δ RAM | Warnings |"
    echo "|---|---|---|---|---|---|---|---|---|---|"
  } >> "$GITHUB_STEP_SUMMARY"
fi

###############################################################################
# build and measure all applications
###############################################################################
for APP_DIR in "${APP_DIRS[@]}"; do
  app=$(basename "$APP_DIR")
  CI_CORES="$DEFAULT_CORES"
  CI_OPTIONAL_CORES="$DEFAULT_OPTIONAL_CORES"
  CI_STACK_TASKS=""
  CI_STACK_CALLS=""
  [[ -f "$APP_DIR/ci/ci.cfg" ]] && source "$APP_DIR/ci/ci.cfg"

  # cores to build
  if [[ "$CORE_SEL" == "all" ]]; then
    BUILD_CORES="$CI_CORES $CI_OPTIONAL_CORES"
  elif [[ -n "$CORE_SEL" ]]; then
    BUILD_CORES="$CORE_SEL"
  else
    BUILD_CORES="$CI_CORES"
  fi

  # MIOS32 and application specific tasks (first entry of a task wins)
  TASKS=$(printf "%s\n%s\n" "$STACK_TASKS_MIOS32" "$CI_STACK_TASKS" | awk -F: 'NF >= 2 && !($1 in d) { d[$1] = 1; print $1 ":" $2 }')

  RESULTS="$OUT/$app/memusage.txt"
  mkdir -p "$OUT/$app"
  : > "$RESULTS"
  CALLS="$OUT/$app/stack_calls.txt"
  printf "%s\n%s\n" "$STACK_CALLS_MIOS32" "$CI_STACK_CALLS" > "$CALLS"
  PATH_ARGS=$(echo "$TASKS" | cut -d: -f1 | sed 's/^/--path /' | tr '\n' ' ')

  for core in $BUILD_CORES; do
    T="$OUT/$app/$core"
    O="$T/project_build/p"   # objects of ../<other app> sources end up in $T/project_build as well
    rm -rf "$T"
    mkdir -p "$O"
    : > "$OUT/$app/$core.stack"
    printf "Building %-24s for %-18s ... " "$app" "$core"

    (
      source "$ROOT/source_me_$core"
      cd "$APP_DIR" || exit 1
      make -s PROJECT_OUT="$O" dirs > /dev/null 2>&1
      make -s -j"$JOBS" KEEP_HEX=1 PROJECT_OUT="$O" "$O/project.bin" > "$T/build.log" 2>&1 || exit 1

      LD="$MIOS32_PATH/etc/ld/$MIOS32_FAMILY/$MIOS32_PROCESSOR.ld"
      echo "$core $(perl "$MIOS32_PATH/bin/memusage.pl" "$O/project.elf" "$O/project.bin" "$LD") warnings=$(grep 'warning:' "$T/build.log" | grep -vc '^make[^:]*: ')" >> "$RESULTS"

      # configured task stack sizes (mios32_config.h is in mios32/ or src/)
      config=mios32/mios32_config.h
      [[ -f $config ]] || config=src/mios32_config.h
      if [[ -f $config ]]; then
        "$MIOS32_GCC_PREFIX-gcc" -E -dM -x c /dev/null -include $config \
          -DMIOS32_FAMILY_$MIOS32_FAMILY -DMIOS32_PROCESSOR_$MIOS32_PROCESSOR -DMIOS32_BOARD_$MIOS32_BOARD \
          2>/dev/null | grep "STACK_SIZE" > "$T/stack_sizes.txt"
      fi

      # static stack analysis (-fstack-usage is enabled by common.mk)
      perl "$MIOS32_PATH/bin/avstack.pl" --calls "$CALLS" $PATH_ARGS "$T/project_build" > "$T/avstack.txt" 2> "$T/avstack.err"
      exit 0
    )
    if [[ $? -ne 0 ]]; then
      echo "FAILED (see $T/build.log)"
      tail -20 "$T/build.log"
      FAILED=1
      BUILD_FAILED=1
      continue
    fi
    echo "ok"

    # stack estimate per task: cost of the worst-case path from avstack.pl
    echo "$TASKS" | while IFS=: read -r func define; do
      [[ -z "$func" ]] && continue
      perl -e '
        my ($avs, $sizes, $func, $define) = @ARGV;
        my ($size, $est, @path);
        open(S, $sizes) or exit 0;
        # a define can refer to another one, e.g. "(APP_BIG_STACK_SIZE)"
        my %def;
        while(<S>) { $def{$1} = $2 if /^#define\s+(\w+)\s+\(?(\w+)\)?\s*$/; }
        # defaults of FreeRTOSConfig.h and main.c (programming_models/traditional) and uip_task.h
        $def{MIOS32_MINIMAL_STACK_SIZE} //= 1024;
        $def{UIP_TASK_STACK_SIZE} //= $def{MIOS32_MINIMAL_STACK_SIZE};
        $def{$_} //= $def{MIOS32_MINIMAL_STACK_SIZE} for qw(MIOS32_TASK_HOOKS_STACK_SIZE MIOS32_TASK_MIDI_HOOKS_STACK_SIZE);
        $size = $define;
        for( 1 .. 5 ) { $size = $def{$size} if defined $size && $size !~ /^\d+$/; }
        undef $size unless defined $size && $size =~ /^\d+$/;
        exit 0 unless defined $size;
        open(F, $avs) or exit 0;
        my $in = 0;
        while(<F>) {
          if( /^Worst-case path of (\S+) \(cost (\d+)\):/ ) {
            $in = ($1 eq $func && !defined $est);
            $est = $2 if $in;
          } elsif( $in && /^  (\S+)\s+\d+\s+\d+$/ ) {
            push @path, $1;
          } elsif( /^$/ ) {
            $in = 0;
          }
        }
        exit 0 unless defined $est;
        # path below the task function, max. 4 functions
        shift @path;
        my $via = join(">", @path[0 .. ($#path < 3 ? $#path : 3)]) . ($#path > 3 ? ">..." : "");
        printf "%s %s %d %d %s\n", $func, $define, $est, $size, $via;
      ' "$T/avstack.txt" "$T/stack_sizes.txt" "$func" "$define" >> "$OUT/$app/$core.stack"
    done
  done
done

###############################################################################
# report and compare with baselines
###############################################################################
say
say "Toolchain: $TOOLCHAIN"
for APP_DIR in "${APP_DIRS[@]}"; do
  app=$(basename "$APP_DIR")
  BASELINE="$APP_DIR/ci/memusage_baseline.txt"
  if [[ -f "$BASELINE" ]] && ! grep -qF "# toolchain: $TOOLCHAIN" "$BASELINE"; then
    say "WARNING: baseline of $app was created with another toolchain - sizes are not comparable!"
    say "         baseline: $(grep '^# toolchain:' "$BASELINE" | cut -d: -f2-)"
  fi
done

say
sayf "%-24s %-18s %15s %8s %15s %8s %13s %7s %7s %9s\n" "Application" "Core" "Flash used" "free" "RAM used" "free" "RAM2 used" "dFlash" "dRAM" "warnings"
say "$(printf '%0.s-' $(seq 1 134))"
WARN_FAILED=0
MEM_FAILED=0

for APP_DIR in "${APP_DIRS[@]}"; do
  app=$(basename "$APP_DIR")
  BASELINE="$APP_DIR/ci/memusage_baseline.txt"
  while read -r line; do
    core=$(echo "$line" | cut -d' ' -f1)
    fu=$(get "$line" flash_used); ft=$(get "$line" flash_total)
    ru=$(get "$line" ram_used);   rt=$(get "$line" ram_total)
    r2n=$(get "$line" ram2_name); r2u=$(get "$line" ram2_used); r2t=$(get "$line" ram2_total)

    r2="-"
    [[ -n "$r2n" ]] && r2="$(kb $r2u)/$(kb $r2t)"

    wn=$(get "$line" warnings)
    dflash="new"; dram="new"; warn="$wn"
    base=$( [[ -f "$BASELINE" ]] && grep "^$core " "$BASELINE" )
    if [[ -n "$base" ]]; then
      bw=$(get "$base" warnings)
      if [[ -n "$bw" ]]; then
        warn="$wn/$bw"
        (( wn > bw )) && { WARN_FAILED=1; FAILED=1; warn="$warn!"; }
      fi
      bf=$(get "$base" flash_used); br=$(get "$base" ram_used); br2=$(get "$base" ram2_used)
      dflash=$((fu - bf)); dram=$((ru - br))
      [[ -n "$r2u" && -n "$br2" ]] && dram=$((dram + r2u - br2))
      if (( dflash > TOL || dram > TOL )); then FAILED=1; MEM_FAILED=1; fi
      (( dflash > 0 )) && dflash="+$dflash"
      (( dram > 0 )) && dram="+$dram"
    fi

    sayf "%-24s %-18s %15s %8s %15s %8s %13s %7s %7s %9s\n" "$app" "$core" \
      "$(kb $fu)/$(kb $ft)" "$(kb $((ft - fu)))" "$(kb $ru)/$(kb $rt)" "$(kb $((rt - ru)))" "$r2" "$dflash" "$dram" "$warn"
    if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
      echo "| $app | $core | $(kb $fu) | $(kb $((ft - fu))) | $(kb $ru) | $(kb $((rt - ru))) | $r2 | $dflash | $dram | $warn |" >> "$GITHUB_STEP_SUMMARY"
    fi
  done < "$OUT/$app/memusage.txt"
done

say
say "(warnings: compiler warnings now/baseline, '!' = more than in the baseline)"
say
say "Task stacks (static worst-case estimate of avstack.pl, +64 bytes for the context switch):"
sayf "%-24s %-18s %-24s %6s %6s %5s  %s\n" "Application" "Core" "Task" "est." "size" "use" "worst-case path"
for APP_DIR in "${APP_DIRS[@]}"; do
  app=$(basename "$APP_DIR")
  for core in $( cut -d' ' -f1 "$OUT/$app/memusage.txt" ); do
    while read -r func define est size via; do
      est=$((est + 64))
      pct=$((est * 100 / size))
      flag=""
      if (( pct > 100 )) && [[ " $STACK_ACCEPTED_CORES " == *" $core "* ]]; then
        flag="  (accepted worst case)"
      elif (( pct >= 90 )); then
        flag="  <-- WARNING"
      fi
      sayf "%-24s %-18s %-24s %6d %6d %4d%%  %s%s\n" "$app" "$core" "$func" "$est" "$size" "$pct" "${via:--}" "$flag"
    done < "$OUT/$app/$core.stack"
  done
done

###############################################################################
# store baselines
###############################################################################
if [[ $UPDATE -eq 1 ]]; then
  for APP_DIR in "${APP_DIRS[@]}"; do
    app=$(basename "$APP_DIR")
    BASELINE="$APP_DIR/ci/memusage_baseline.txt"
    mkdir -p "$APP_DIR/ci"
    {
      echo "# flash/RAM/warnings baseline for bin/ci_memcheck.sh - update with: bin/ci_memcheck.sh --update <app-dir>"
      echo "# toolchain: $TOOLCHAIN"
      # measured cores, plus the lines of cores that weren't built this time
      cat "$OUT/$app/memusage.txt"
      if [[ -f "$BASELINE" ]]; then
        grep -v '^#' "$BASELINE" | while read -r line; do
          grep -q "^${line%% *} " "$OUT/$app/memusage.txt" || echo "$line"
        done
      fi
    } > "$BASELINE.new"
    mv "$BASELINE.new" "$BASELINE"
    say "Baseline updated: $BASELINE"
  done
  exit $BUILD_FAILED
fi

say
if [[ $BUILD_FAILED -ne 0 ]]; then
  say "FAILED: build error"
elif [[ $FAILED -ne 0 ]]; then
  [[ $WARN_FAILED -ne 0 ]] && say "FAILED: more compiler warnings than in the baseline (see build.log in $OUT)"
  [[ $MEM_FAILED -ne 0 ]] && say "FAILED: flash/RAM grew by more than $TOL bytes compared to the baseline"
  say "        if the change is intended and agreed, run with --update and commit the new baseline"
else
  say "OK: no flash/RAM growth and no new compiler warnings compared to the baseline (missing baselines are reported as 'new')"
fi
[[ -n "${GITHUB_STEP_SUMMARY:-}" ]] && { echo; echo '```'; sed -n '/^Task stacks/,$p' "$REPORT"; echo '```'; } >> "$GITHUB_STEP_SUMMARY"
exit $FAILED
