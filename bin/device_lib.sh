#!/bin/bash
###############################################################################
# device_lib.sh: helper functions for tests with a physical device (a MIDIbox
# connected via USB MIDI), sourced by the tests in <app>/ci/tests/device/*.sh
#
#   source "$MIOS32_PATH/bin/device_lib.sh"
#
# The device is reached with MIOS Studio in batch mode (--batch, no GUI, see
# tools/mios_studio/README.md); the installed binary is used:
#   MacOS:   /Applications/MIOS_Studio.app/Contents/MacOS/MIOS_Studio
#   Linux:   MIOS_Studio in PATH (with xvfb-run if there is no X display)
#   Windows: MIOS_Studio.exe in PATH (Git Bash; untested, see below)
#   MIOS_STUDIO=<binary> selects another one, e.g. a Debug build.
#
#   device_check
#       exits the test with 77 (skipped) in GitHub CI (GITHUB_ACTIONS=true:
#       no physical device there, also if MIOS32_TEST_DEVICE is set), if
#       MIOS32_TEST_DEVICE isn't set or MIOS Studio isn't found; call it first
#   device_studio <log> <options...>
#       runs MIOS Studio --batch with the MIDI IN/OUT port $MIOS32_TEST_DEVICE
#       and <options> (jobs like --query, --upload_hex=<file>,
#       --terminal=<command>, --wait=<seconds>); stdout and stderr go to
#       <log>. Returns the exit code of MIOS Studio (0 = all jobs done), or 1
#       if it took longer than $DEVICE_TIMEOUT seconds (default 300)
#   device_board <log>
#       prints the board of a --query in <log>, e.g. MBHP_CORE_STM32F4
#   device_hex_board <hex>
#       prints the board a .hex file was built for (its MIOS32_BOARD_STR)
#   device_upload <hex> <log> [<options...>]
#       the only way to upload: queries the board of the device right before
#       the upload and uploads <hex> only if it was built for exactly this
#       board, else nothing is uploaded (returns 1). <options> are further
#       MIOS Studio jobs after the upload, e.g. --wait=10: MIOS Studio logs
#       the terminal messages of the new firmware after its start. A firmware for another
#       MBHP_CORE_* board must never be uploaded. Another application for the
#       same board is fine (e.g. MIDIbox SEQ V4 Lite instead of SEQ V4).
#   device_build <core>
#       builds the application ($APP_DIR) for <core> into $TEST_OUT/<core>
#       (project.hex and project_build/ of the application aren't touched);
#       prints the path of the project.hex for the upload
#   device_define <core> <define>
#       prints the value of a define of mios32/mios32_config.h for <core>,
#       e.g. MIOS32_LCD_BOOT_MSG_LINE1 (the first line of the query answer)
#   device_ai_cmd <name> <command>, device_ai_wait <seconds>
#       collects terminal commands "ai ..." (remote control of buttons and
#       encoders, content of the display), they are executed by device_ai_run
#   device_ai_run <min. free stack>
#       waits until the application is ready, then executes the commands and the
#       common checks: each command is answered without timeout, free stack of all
#       tasks and free heap, same files on the SD card before and after. Needs
#       check() of the test. Names of files aren't printed: the review is public
#   device_ai_has <name> <regular expression>, device_ai_lcd <name>
#       the reply of a command matches (1/0); lines of the display
#   device_terminal <log>
#       prints the lines the core sent to the MIOS terminal, without the time
#       stamp ("[12345.678] ")
#
# Board check: the "Board:" line of a query comes from the application on the
# device (MIOS32_MIDI_SYSEX_Cmd_Query() in mios32/common/mios32_midi.c sends
# MIOS32_BOARD_STR, the $(BOARD) of the build, see mios32/mios32.mk). Each
# build contains this string, so device_upload compares both before it
# uploads.
#
# MIOS32_TEST_DEVICE is a part of the MIDI port name of the device, e.g.
# "MIDIbox SEQ V4+" (the first matching port is used, usually "... 1" or
# "... Port 1"). Like the GUI, MIOS Studio stores the selected ports in its
# settings.
#
# Windows: MIOS Studio is a GUI program. It writes to the console of the
# calling shell or to redirected streams; started without a console (e.g.
# in the mintty window of Git Bash) it opens an own console window and waits
# for <enter> at the end, which the timeout ends. Run the tests in a shell
# with a Windows console (e.g. Git Bash in Windows Terminal or cmd).
###############################################################################

DEVICE_TIMEOUT=${DEVICE_TIMEOUT:-300}

device_find_studio() {
  if [[ -n "${MIOS_STUDIO:-}" ]]; then
    [[ -x "$MIOS_STUDIO" ]] && echo "$MIOS_STUDIO"
    return
  fi
  case "$(uname -s)" in
    Darwin)
      local b=/Applications/MIOS_Studio.app/Contents/MacOS/MIOS_Studio
      [[ -x "$b" ]] && echo "$b" ;;
    MINGW*|MSYS*|CYGWIN*)
      command -v MIOS_Studio.exe 2>/dev/null || command -v MIOS_Studio 2>/dev/null ;;
    *)
      command -v MIOS_Studio 2>/dev/null ;;
  esac
}

device_check() {
  if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
    echo "GitHub CI has no physical device, skipped"
    exit 77
  fi
  if [[ -z "${MIOS32_TEST_DEVICE:-}" ]]; then
    echo "MIOS32_TEST_DEVICE isn't set (part of the MIDI port name of the device), skipped"
    exit 77
  fi
  if [[ -z "$(device_find_studio)" ]]; then
    echo "MIOS Studio not found (install it, or set MIOS_STUDIO=<binary>), skipped"
    exit 77
  fi
}

device_studio() {
  local log="$1"; shift
  local bin prefix=()
  bin=$(device_find_studio) || return 1
  if [[ "$(uname -s)" == Linux && -z "${DISPLAY:-}" ]]; then
    command -v xvfb-run > /dev/null || { echo "ERROR: no X display and no xvfb-run, MIOS Studio needs an X server" > "$log"; return 1; }
    prefix=(xvfb-run -a)
  fi
  # the alarm ends MIOS Studio if it hangs (exit code 142)
  ${prefix[@]+"${prefix[@]}"} perl -e 'alarm shift; exec @ARGV or exit 127' "$DEVICE_TIMEOUT" \
    "$bin" --batch --in="$MIOS32_TEST_DEVICE" --out="$MIOS32_TEST_DEVICE" "$@" > "$log" 2>&1
  local rc=$?
  if [[ $rc -eq 142 ]]; then
    echo "ERROR: MIOS Studio didn't finish within $DEVICE_TIMEOUT s" >> "$log"
    return 1
  fi
  return $rc
}

device_board() {
  awk '/^Board: / { b = $2 } END { print b }' "$1"
}

device_build() {
  local core="$1"
  local T="$TEST_OUT/$core"
  local O="$T/project_build/p"
  mkdir -p "$O"
  (
    source "$MIOS32_PATH/source_me_$core"
    cd "$APP_DIR" || exit 1
    make -s PROJECT_OUT="$O" dirs > /dev/null 2>&1
    make -s -j"${JOBS:-10}" KEEP_HEX=1 PROJECT_OUT="$O" "$O/project.elf" > "$T/build.log" 2>&1 &&
      "$MIOS32_GCC_PREFIX-objcopy" "$O/project.elf" -O ihex "$T/project.hex"
  ) || { echo "ERROR: build for $core failed, see $T/build.log" >&2; return 1; }
  echo "$T/project.hex"
}

device_define() {
  (
    source "$MIOS32_PATH/source_me_$1"
    cd "$APP_DIR" || exit 1
    "$MIOS32_GCC_PREFIX-gcc" -E -dM -x c /dev/null -I mios32 -I src -I . -include mios32_config.h \
      -DMIOS32_FAMILY_$MIOS32_FAMILY -DMIOS32_PROCESSOR_$MIOS32_PROCESSOR -DMIOS32_BOARD_$MIOS32_BOARD 2>/dev/null |
      awk -v d="$2" '$1 == "#define" && $2 == d { $1 = ""; $2 = ""; sub(/^ +/, ""); gsub(/^"|"$/, ""); print }'
  )
}

device_terminal() {
  sed -n 's/^\[[0-9]*\.[0-9]*\] //p' "$1"
}

device_hex_board() {
  local bin="$TEST_OUT/.hex_board.bin"
  "${MIOS32_GCC_PREFIX:-arm-none-eabi}-objcopy" -I ihex -O binary "$1" "$bin" 2>/dev/null || return 1
  # the board names of source_me_*, as zero-terminated string; the longest
  # match wins (MBHP_CORE_STM32F4 isn't MBHP_CORE_STM32)
  LC_ALL=C perl -0777 -ne 'my %b; $b{$1} = 1 while /(MBHP_CORE_[A-Z0-9_]+)\0/g;
    my @b = keys %b; print "$b[0]\n" if @b == 1;' "$bin"
  rm -f "$bin"
}

device_upload() {
  local hex="$1" log="$2" board hex_board
  shift 2
  : > "$log"
  hex_board=$(device_hex_board "$hex")
  if [[ -z "$hex_board" ]]; then
    echo "ERROR: no unique MIOS32_BOARD_STR found in $hex, nothing uploaded" | tee -a "$log"
    return 1
  fi
  device_studio "$log.query" --query
  board=$(device_board "$log.query")
  cat "$log.query" >> "$log"
  if [[ -z "$board" ]]; then
    echo "ERROR: the device at '$MIOS32_TEST_DEVICE' didn't report its board, nothing uploaded" | tee -a "$log"
    return 1
  fi
  if [[ "$board" != "$hex_board" ]]; then
    echo "ERROR: the device is a $board, but $hex was built for $hex_board: nothing uploaded" | tee -a "$log"
    return 1
  fi
  echo "Board check: device $board, build $hex_board" >> "$log"
  device_studio "$log.upload" --upload_hex="$hex" "$@"
  local rc=$?
  cat "$log.upload" >> "$log"
  return $rc
}

device_ai_args=(); device_ai_count=0
device_ai_cmd() { # <name> <command>
  eval "device_ai_n_$1=$(( ++device_ai_count ))"
  device_ai_args+=("--terminal=$2")
}
device_ai_wait() { device_ai_args+=("--wait=$1"); }

device_ai_reply() { # <name>: the lines of the reply, up to "#end"
  local n="device_ai_n_$1"
  awk -v n="${!n}" 'BEGIN { r = 1 } r == n; /^#end/ { ++r }' "$TEST_OUT/ai.txt"
}
device_ai_has() { [[ "$(device_ai_reply "$1")" =~ $2 ]] && echo 1 || echo 0; }
device_ai_lcd() { device_ai_reply "$1" | sed -n 's/^lcd[0-9]*=//p'; }

# root directory of the first (1) or second (2) "sdcard" command
device_ai_dir() { awk -v n="$1" '/^Reading Root Directory/ { ++d } d == n && /^\[[^]]*\] [0-9][0-9]\//' "$TEST_OUT/ai_all.txt"; }

device_ai_run() { # <min. free stack>
  local i n ok
  for i in 1 2 3 4 5 6 7 8; do     # e.g. busy while the SD card is checked after the start
    device_studio "$TEST_OUT/ai_ready.log" "--terminal=ai lcd" --wait=1
    device_terminal "$TEST_OUT/ai_ready.log" | grep -qx '#end ok' && break
  done
  device_ai_cmd stack "ai stack"
  device_studio "$TEST_OUT/ai.log" --terminal=sdcard --wait=3 "${device_ai_args[@]}" --terminal=sdcard --wait=4
  device_terminal "$TEST_OUT/ai.log" > "$TEST_OUT/ai_all.txt"
  # without the output of sdcard and messages of the core which aren't a reply
  grep -E '^(lcd|done=|task=|heap |#end|[a-z_0-9]+=)' "$TEST_OUT/ai_all.txt" > "$TEST_OUT/ai.txt"

  n=$(grep -c '^#end ok' "$TEST_OUT/ai.txt")
  check "each of the $device_ai_count commands is answered with ok: $n" $(( n == device_ai_count ))
  n=$(grep -c '^done=0' "$TEST_OUT/ai.txt")
  check "$(grep -c '^done=1' "$TEST_OUT/ai.txt") buttons and encoders are executed without timeout" \
    $(( n == 0 && $(grep -c '^done=1' "$TEST_OUT/ai.txt") > 0 ))
  device_ai_reply stack | grep -v '^#end' | sed 's/^/  | /'
  ok=$(device_ai_reply stack | awk -F'[ =]' -v min="$1" '/^task=/ { ++n; if( $8 < min ) ++e } /^heap .*min_free=[1-9]/ { ++h } END { print (n >= 4 && !e && h == 1) }')
  check "free stack of each task at least $1 bytes, free heap" "$ok"
  n=$(device_ai_dir 1 | wc -l | xargs)
  check "SD card: same files before and after the test ($n entries)" \
    $([[ "$n" -gt 0 && "$(device_ai_dir 1)" == "$(device_ai_dir 2)" ]] && echo 1 || echo 0)
}
