#!/bin/bash
# Checks MIDI song positions (F2) in song mode on the virtual prototype
# (Renode, MBHP_CORE_STM32F4): each song is played from the beginning with an
# external MIDI clock, and the state is stored at some positions. Then these
# positions are selected with F2 + Continue + clock: the song step, loop
# counters, guide track, mutes, reference steps, patterns and the step of each
# track have to be the same as in playback. The songs (see ci/bin/songmode.py,
# which also creates the SD card image with patterns of different lengths):
#  - measures:    song steps with loops, mutes, repeated with a jump
#  - ratopc:      tracks are restarted on pattern changes, same pattern number
#                 from another bank
#  - guide:       guide tracks, the song steps have different durations
#  - guideswitch: guide track enabled and disabled within the song, End
#  - longmeasure: measure (32 steps) longer than a pattern (16 steps), End
#  - songjump:    jump to another song which is stored with a guide track
# Started by "make test-virtual", see $MIOS32_PATH/bin/ci_run_tests.sh
source "$MIOS32_PATH/bin/renode_lib.sh"

core=MBHP_CORE_STM32F4
[[ " $TEST_CORES " == *" $core "* ]] || { echo "$core isn't tested, skipped"; exit 77; }

elf=$(renode_build $core) || exit 1
helper="$CI_DIR/bin/songmode.py"
symbols="$TEST_OUT/symbols.txt"

# addresses of the variables
arm-none-eabi-nm "$elf" | awk '
  $3 ~ /^(song_num|song_pos|song_loop_ctr|song_loop_ctr_max|song_finished|song_active|seq_song_guide_track|seq_song_steps|seq_core_trk_muted|seq_core_trk|seq_core_state|seq_core_options|seq_core_steps_per_measure|seq_pattern)$/ {
    print $3, "0x" $1 }' > "$symbols"
# size of seq_core_trk_t and offset of its member "step", from the debug information
arm-none-eabi-objdump --dwarf=info "$(find "$TEST_OUT/$core" -name seq_song.o)" | perl -ne '
  if( /\(DW_TAG_(\w+)\)/ ) { $tag = $1; ($size, $step) = () if $tag eq "structure_type"; $name = ""; }
  $size = $1 if $tag eq "structure_type" && /DW_AT_byte_size\s*:\s*(\d+)/;
  $name = $1 if $tag eq "member" && /DW_AT_name\s*:.*?(\w+)\s*$/;
  if( $tag eq "member" && /DW_AT_data_member_location\s*:\s*(\d+)/ ) {
    $step = $1 if $name eq "step";
    if( $name eq "step_replay_ctr" ) { print "trk_size $size\ntrk_step $step\n"; exit; }
  }' >> "$symbols"
[[ $(grep -c ' .' "$symbols") -eq 16 ]] || { echo "variables not found in $elf, see $symbols"; exit 1; }

export RENODE_SDCARD="$TEST_OUT/sdcard.img"
python3 "$helper" sdcard "$RENODE_SDCARD" || exit 1

# The songs are independent of each other: run some of them in parallel. An emulator
# needs more than one CPU core, so only half as many as there are cores (GitHub CI: 2);
# RENODE_JOBS=<n> overrides it
cores=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)
jobs="${RENODE_JOBS:-$(( cores > 3 ? cores / 2 : 1 ))}"
scenarios=$(python3 "$helper" list)
for s in $scenarios; do
  python3 "$helper" commands $s "$symbols" > "$TEST_OUT/$s.txt" || exit 1
done
pids=""
for (( j=0; j<jobs; ++j )); do
  ( rc=0; i=0
    for s in $scenarios; do
      if [[ $(( i++ % jobs )) -eq $j ]]; then
        renode_run "$elf" "$TEST_OUT/$s.txt" "$TEST_OUT/$s.log" || rc=1
      fi
    done
    exit $rc ) &
  pids="$pids $!"
done
fail=0
for p in $pids; do wait $p || fail=1; done
for s in $scenarios; do
  python3 "$helper" check $s "$symbols" "$TEST_OUT/$s.log" || fail=1
done
exit $fail
