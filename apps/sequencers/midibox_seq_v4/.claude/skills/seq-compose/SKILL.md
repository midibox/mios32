---
name: seq-compose
description: "Compose, change or analyse tracks of a connected MIDIbox SEQ V4 with AI: read the selected track and pattern, write notes, velocities, gates, track settings, effects (echo, humanize, groove, LFO, ...) and the tempo from a musical description (\"a funky bassline in E minor on track 2\", \"make the hihats busier\"), undo changes. Uses the terminal commands \"ai ...\" via tools/mios32_terminal (server mode). Firmware V4.099 or newer."
argument-hint: "[track] <musical request>"
---

Compose on a physical MIDIbox SEQ V4 with the terminal commands `ai ...`
(protocol `ai v1`, implemented in `core/seq_terminal_ai.c`). The sequencer is
the user's instrument: change only what the request asks for, always keep a
way back, and never save to the SD card unless asked.

Paths below are relative to the application folder
`apps/sequencers/midibox_seq_v4` (the VS Code workspace).

## 1. Connect

The tool is `../../../tools/mios32_terminal/mios32_terminal`, called `T`
below. If it doesn't exist: `make -C ../../../tools/mios32_terminal` (needs
PortMidi, see its `README.md`).

1. Is a server running? `T --send --end "ai"` — exit code 3 means no.
2. Otherwise find the port: `T --list`. A MIDIbox SEQ V4 shows up as
   "MIDIbox SEQ V4+ ..." (V4+ on STM32F4) or "MIDIbox SEQ V4 ...", with
   several USB ports named e.g. "... Port 1" / "... Anschluss 1"; the
   terminal is on port 1. Ask the user if no or several cores are found.
3. Start the server in the background and keep its log:
   `T --server --in "<port 1 name>" --out "<port 1 name>" > <scratch>/mios32_terminal.log 2>&1`
   (as a background task). Stop it at the end only if you started it.
4. Check the protocol: `T --send --end "ai"` must answer `ai v1: ...` and
   `#end ok`. "Unknown command" means the firmware is older than V4.099: tell
   the user (updating is a separate task, skill `device-upload`).

Send commands with `T --send --end "<cmd>" ["<cmd>" ...]` or several lines
via stdin (`T --send --end <<'EOF' ... EOF`). Each reply ends with
`#end ok` or `#end error <reason>`; at the first error `--send` stops and
exits with 1 (2: timeout, 3: no server). A reply takes a few milliseconds.

**Each command line must be shorter than 100 characters** (the core rejects
longer ones with `#end error command too long`): split long `ai set` and
`ai cfg` commands.

## 2. Commands

| Command | Effect |
|---|---|
| `ai info [<track>]` | BPM, running, selected track, pattern of each group; for the track (default: the selected one): mode, event mode, port, channel, steps, length, loop, position, direction, step_ticks, transpose, note value (`div`), total semitones, the keys of the MODE and DIRECTION pages (bus, hold, ..., fwd, back, ...), layers and their types, drum instruments |
| `ai get <track> [par\|trg <A..P>] [<from>-<to>] [i<inst>]` | step values, 16 per line: `par A i1 note 1-16: 60 62 ...`; without a layer all layers, default steps 1..length |
| `ai begin <track>` | saves the track (steps and settings) for `ai undo`; answers `undo=1`, or `undo=0` where it isn't available (LPC17, V4 Lite) |
| `ai undo` | restores the saved track completely |
| `ai set <track> par\|trg <A..P> <step> [i<inst>] <v1> <v2> ...` | writes consecutive steps from `<step>` |
| `ai clear <track> [par\|trg <A..P>] [i<inst>]` | initial values for all steps, triggers off |
| `ai cfg <track> <key>=<value> ...` | track settings, see below |
| `ai fx <track> [<key>=<value> ...]` | without keys: all effect settings of the track as `key=value` lines; with keys: changes them, see below |
| `ai global [bpm=<2.5..300>] [ramp=<0..99>] [scale=<n>] [root=keyb\|C..B]` | without keys: tempo (`bpm` = effective, `preset_bpm`), BPM mode, scale; with keys: sets the tempo of the current BPM preset (ramp: seconds to reach it) and the global scale for `force_scale` |
| `ai list scales\|grooves\|delays\|waves\|chords1\|chords2\|chords3` | the numbers and names for `scale=`, `groove=`, `echo_delay=`, `lfo_wave=`, and the chords of the layer types chord1/2/3 with their intervals |

Don't use `ai button` and `ai enc` to compose: they are made for tests, and
buttons can overwrite patterns or delete sessions without a way back.

Tracks 1..16 (G1T1..G4T4), layers A..P, steps from 1, instruments i1..
(drum tracks). `ai set` and `ai cfg` check all values first: on an error
nothing is changed.

`ai cfg` keys: `length=<1..steps>`, `loop=<step>`,
`dir=forward|backward|pingpong|pendulum|random_dir|random_step|random_dir_step`,
`mode=off|normal|transpose|arpeggiator`, `chn=<1..16>`,
`transpose=<-8..7>` (semitones), `octave=<-8..7>`, `semitones=<-104..87>`
(total, split into octave and semitones like the TRANSPOSE page),
`div=<1|2|4|8|16|32|64>[t|d]` (step length as note value, t = triplet,
d = dotted) or `step_ticks=<n>` + `triplets=0|1`, `sync_measure=0|1`,
`manual=0|1`, `par_<A..P>=<type>` (layer type, fills the layer with the
type's initial values), `cc_<A..P>=<0..127|off>` (CC number of a CC layer);
drum tracks: `note_i<n>`, `vel_i<n>`, `accent_i<n>`.
MODE page: `bus=1..4`, `hold`, `sort`, `restart`, `first_note`,
`step_trg`, `sustain` (0|1). DIRECTION page (progression): `fwd=1..8`,
`back=0..7`, `replay=1..8`, `repeat=0..16`, `skip=0..16`,
`interval=1..64`.
Not available: event mode, number of layers/steps, MIDI port, mute, track
name (tell the user to set these on the sequencer).

`ai fx` keys (the output of `ai fx <track>` shows them all with their
values; percentages in steps of 5):
- echo: `echo=0|1` (1 by default: the echo is audible only with
  `echo_repeats` > 0), `echo_repeats=0..15`, `echo_delay=<name>` (`16`, `8t`,
  `8d`, `rnd1`, ...; `ai list delays`), `echo_vel`, `echo_fb_vel`,
  `echo_fb_gate`, `echo_fb_ticks` (0..200 %), `echo_fb_note=-24..24|rnd`
- humanize: `humanize=0..127` (intensity), `humanize_note|vel|len=0|1`
- robotize: `robotize=0|1`, `robotize_prob|skip|sustain|nofx|echo|dupl=0..31`,
  `robotize_oct=0..7`, `robotize_note=0..15`, `robotize_vel|len=0..127`
- `limit_lower`, `limit_upper` (notes 0..127, both 0 = off),
  `force_scale=0|1` (notes forced to the global scale of `ai global`)
- groove: `groove=<name|n>` (`off`, `shuffle`, `inv.shuffle`, `shuffle2`..
  `shuffle5`, `custom#1`..`custom#16`; `ai list grooves`, details with
  `ai list groove <name>`), `groove_value=0..127` (intensity in ticks),
  `groove_track=0|1` (1: the groove follows the track's own steps, 0: the
  global reference step)
- LFO: `lfo_wave=off|sine|tri|saw|r5..r95|isine|itri|isaw`,
  `lfo_amp=-128..127`, `lfo_phase=0..99`, `lfo_steps=1..256`,
  `lfo_rst=1..256`, modulated in the steps `lfo_note|vel|len|cc=0|1` (cc:
  values of CC layers), `lfo_oneshot`, `lfo_clkdiv`; extra CC sent
  continuously: `lfo_cc_num=0..127` (0 = none), `lfo_cc_offset=0..127`,
  `lfo_cc_ppqn=1|3|6|12|24|48|96|192|384`, `lfo_cc_extra=0|1` (0 = not sent)
- duplicate: `dupl=0|1` (1 by default, active only with `dupl_chns` > 0),
  `dupl_chns=0..16`, `dupl_first=1..16`

## 3. Workflow

1. **Understand** the request: which track (named, else the selected one
   from `ai info`), which part of it, what should change. Ask if the track is
   unclear or the request would replace existing material the user didn't
   mention.
2. **Read**: `ai info <track>` and `ai get <track>` (plus `<from>-<to>` up
   to the number of steps if more than the length matters). Describe the
   current content briefly in musical terms if it helps.
3. **Save**: `ai begin <track>`. With `undo=0`, keep the output of
   `ai get <track> 1-<steps>` and `ai info <track>` in a scratch file as the
   way back (restore with `ai set`/`ai cfg`).
   `ai undo` restores the steps and settings incl. echo, humanize, LFO,
   limit, groove and duplicate, but not robotize and not `ai global`
   (tempo, scale): before changing these, keep the output of `ai fx <track>`
   or `ai global` and restore with the old values.
4. **Plan** the content (section 4) and write it: `ai cfg` first (length,
   step_ticks, layer types), then `ai set` per layer, 16 values per line.
   Write the gate (trg A) together with the notes: a step without gate is
   silent. Clear what the new content replaces (`ai clear` or explicit
   values) so no old notes remain.
   Effects (`ai fx`) and tempo (`ai global bpm=`) only when the request is
   about them ("add an echo", "faster", "swing"); the tempo and the scale
   apply to all tracks.
   The undo buffer holds one track: finish (or `ai undo`) one track before
   `ai begin` of the next. `--send` stops at the first `#end error`, so a
   batch can leave the track half changed: fix the command and continue,
   or `ai undo` at once.
5. **Check**: `ai get` again and compare with the plan.
6. **Report** in musical terms (key, rhythm, which steps, range) plus the
   commands' effect in one line, and offer `ai undo`. The user listens on
   the sequencer; start/stop (`play`, `stop`) only when asked.
7. **Store** only when the user asks: `store` saves the four selected
   patterns, the current mixer map and the configuration of the session on
   the SD card. Changes in other patterns have to be stored before the
   pattern is switched. Never use `saveas`, `new`, `delete`, `restore`, `reset`,
   `sdcard_format`, `set ...` or the file browser.

## 4. Music on the MIDIbox SEQ V4

- **Notes**: MIDI note numbers, 60 = middle C (shown as "C-3" on the
  sequencer, one octave lower than the usual C4 naming). Typical ranges:
  bass 28..52, chords 48..72, lead 60..84.
- **Note mode** (`event=note`): layer A is the first note; further layers of
  type `note` (e.g. E..H) add notes to the same step (chords), value 0 = no
  note. Each step plays if its gate (trigger layer with `gate`, usually trg
  A) is 1.
- **Velocity** 1..127 (100 normal, 120..127 accented, 40..80 ghost notes).
  The trigger `accent` sets the velocity of a step to 127 (drum tracks: to
  the instrument's `vel_accent`).
- **Length** (gate length): value v = (v+1)/96 of a step, 0..95 (23 ≈ 25 %,
  47 ≈ 50 %, 71 ≈ 75 % default, 95 = 100 %); 96..101 = glide (legato into
  the next step; for ties over several steps).
- **Step length** (track divider): `div=16` (default, 16 steps per 4/4
  bar), `div=8` (half speed), `div=32` (double speed), `div=8t`/`16t`
  (triplets: 12 or 24 steps per bar), `div=8d` (dotted). `ai info` shows
  `div` and `step_ticks` (384 ticks per quarter note).
  Track length in steps = bars × steps per bar (e.g. 2 bars of 1/16 = 32,
  1 bar of 1/16 triplets = 24).
- **Length and loop**: the track plays steps 1..`length`, then continues at
  `loop` (steps before `loop` are an intro played once). Different lengths
  on different tracks give polymeter (e.g. a 16-step drum track against a
  12- or 7-step melody); `sync_measure=1` restarts a track at each measure
  (global "steps per measure", default 16) so odd lengths line up again.
- **Direction**: `dir` (`pendulum` plays the first and last step twice,
  `pingpong` not),
  random modes for variation. Progression for evolving patterns: play
  `fwd` steps, jump `back` steps, the whole move `replay` times; every
  `interval` steps repeat the step `repeat` times or skip `skip` steps.
  Example: `fwd=4 back=2` plays 1 2 3 4 3 4 5 6 5 6 ... (moving forward
  2 steps per 4).
- **Transpose**: `semitones=` shifts the whole track (e.g. a C pattern to A
  minor: `semitones=-3`, to E: `semitones=4`); `ai info` shows it. In play
  mode `transpose` a keyboard (bus `bus`) shifts it in addition.
- **CC** layers: value 0..127, CC number via `cc_<layer>`.
- **Layer types with a notation**: `ai get` shows these values as on the
  sequencer's display, and `ai set` accepts the same notation (a plain
  number is always the raw value 0..127; `-` = off):

  | Type | Notation | Meaning |
  |---|---|---|
  | `chord1`, `chord2` | `A/2`: chord `A..P` (0..15) or `a..p` (16..31), `/` octave 0..3 | a chord from `ai list chords1\|chords2`; the root is C of the octave: `/2` = 48 (C-2 on the display), `/3` = 60; `A/0` isn't possible (raw 0 = off) |
  | `chord3` | number 1..101 | a chord or voicing from `ai list chords3`, root 48 |
  | `roll` | `3D10`: hits 2..5, `D` fading / `U` rising, 0..15 | hits in one step (4, 5: 1.5 steps); 15 = hardly any fade, 0 = strong fade |
  | `roll2` | `4x24`: hits 2..5 `x` distance in ticks | hits evenly spaced (384 ticks per quarter: 24 = 1/64, 48 = 1/32, 64 = 1/16 triplet); possible distances: 2 hits 4..128 in steps of 4, 3 hits 3..96 in steps of 3, 4 hits 2..64 even, 5 hits 1..32 |
  | `probability` | `75%` | chance that the step plays (raw values are reversed: 25 = 75 %) |
  | `nth1`, `nth2` | `Pl4`: `Pl` play, `Mu` mute, `Ac` accent, `Ro` roll, `Fx` effects only, `Nx` no effects; every 1..16 passes of the track | nth1: in the first of n passes, nth2: in the last (e.g. a fill every 4th bar: `Pl4` in an nth2 layer) |
  | `root` | `glb`, `C`..`B` | root of the scale for `force_scale`, per step |
  | `scale` | `glb`, `s<n>` | scale for `force_scale` per step (`ai list scales`) |
  | `delay` | 0..95 | the step is delayed by n ticks (384 per quarter note) |

- **Chord layers** play the chord on C of the selected octave. A key other
  than C comes from `ai cfg transpose=`/`octave=` (whole track) or from a
  keyboard in play mode `transpose`. A chord layer can't change its root
  from step to step: for progressions (e.g. Am F C G) use several `note`
  layers (one per chord tone), or ask the user whether they play the roots
  on a keyboard (play mode `transpose`). Several chord or note layers sound
  together; velocity, length and gate (trg A) apply to all their notes.
- **Changing a layer type** (`ai cfg par_<X>=<type>`) replaces the layer's
  values with the type's initial values, on drum tracks for all
  instruments. The number of layers is fixed (drum tracks often have only
  2: velocity and roll): if no layer of the needed type exists, propose
  which layer to replace and ask before doing it.
- **Probability, delay, roll, roll2, nth1, nth2, root, scale**: only the
  first layer of each type is effective. `roll` and `roll2` play on every
  step with a value (unless the track has a trigger layer `roll_gate`); if
  both layers exist, `roll` wins where it has a value. A `roll` trigger
  (trg layer) plays `2D10` where the roll layer is 0.
- **Drum mode** (`event=drum`): one instrument per drum (`ai info` lists
  `inst=<n> note=<midi> name=BD`); trg A = gate, trg B = accent (see
  `ai info`), par layers e.g. velocity, all with `i<n>`. General MIDI notes:
  36 kick, 38 snare, 42 closed hihat, 46 open hihat, 39 clap.
- **Play mode** (`mode`): `normal` plays the notes as stored; `transpose`
  shifts them by the key played on a keyboard (bus `bus` 1..4; `first_note`
  takes the first instead of the last held key; without a key the track is
  silent unless `hold=1` keeps the last key); `arpeggiator`: the held keys
  are arpeggiated, the note layer values are coded key numbers (1..4) and
  octaves, not pitches: create arpeggiator patterns only together with the
  user (`sort=1` keys sorted by pitch, 0 in played order); `off` = silent. `restart=1` restarts the track on each
  new key, `step_trg=1` advances one step per key, `sustain=1` holds notes
  until the next one. The pitch heard can differ from the stored notes:
  change the mode only when asked.
- **Musical sense**: stay in the requested key and scale, keep the groove of
  the existing tracks (read their gates with `ai get` when asked to fit them),
  vary repetitions slightly (velocity, ghost notes, one changed note per bar)
  rather than random notes, and leave rests.
- **Groove**: `groove=shuffle` delays every second 16th by `groove_value`
  ticks: 16 = light, 32 = triplet swing (2:1), 48 = hard; `shuffle2`..`5`
  add velocity and length accents, `inv.shuffle` delays the on-beats. With
  a divider other than 16 or another track length, `groove_track=1` keeps
  the swing on the track's own steps.
- **Effects**: swing = groove (above);
  dub/delay = `echo=1 echo_repeats=2..4 echo_delay=8d` (dotted eighth) or
  `8`, `echo_fb_vel=60..80` so the repeats fade; live feel = `humanize=10..30`
  with `humanize_vel=1` (timing stays, velocities vary); filter movement =
  LFO on a CC (`lfo_wave=sine lfo_cc_num=74 lfo_steps=32`);
  `force_scale=1` keeps random or transposed notes in the global scale.
- **Tempo**: typical BPM ranges: house 120..128, techno 125..140, hip-hop
  85..95, drum and bass 170..175, Kraftwerk-style electro 110..130. With
  `master=0` (`ai global`) an external MIDI clock sets the tempo and
  `bpm=` is rejected: tell the user.
