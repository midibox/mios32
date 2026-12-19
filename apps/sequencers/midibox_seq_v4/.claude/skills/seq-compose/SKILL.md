---
name: seq-compose
description: "Compose, change or analyse tracks of a connected MIDIbox SEQ V4 with AI: read the selected track and pattern, write notes, velocities, gates and track settings from a musical description (\"a funky bassline in E minor on track 2\", \"make the hihats busier\"), undo changes. Uses the terminal commands \"ai ...\" via tools/mios32_terminal (server mode). Firmware V4.099 or newer."
argument-hint: "[track] <musical request>"
---

Compose on a physical MIDIbox SEQ V4 with the terminal commands `ai ...`
(protocol `ai v1`, implemented in `core/seq_terminal.c`). The sequencer is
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
| `ai info [<track>]` | BPM, running, selected track, pattern of each group; for the track (default: the selected one): mode, event mode, port, channel, steps, length, loop, position, direction, step_ticks, transpose, layers and their types, drum instruments |
| `ai get <track> [par\|trg <A..P>] [<from>-<to>] [i<inst>]` | step values, 16 per line: `par A i1 note 1-16: 60 62 ...`; without a layer all layers, default steps 1..length |
| `ai begin <track>` | saves the track (steps and settings) for `ai undo`; answers `undo=1`, or `undo=0` where it isn't available (LPC17, V4 Lite) |
| `ai undo` | restores the saved track completely |
| `ai set <track> par\|trg <A..P> <step> [i<inst>] <v1> <v2> ...` | writes consecutive steps from `<step>` |
| `ai clear <track> [par\|trg <A..P>] [i<inst>]` | initial values for all steps, triggers off |
| `ai cfg <track> <key>=<value> ...` | track settings, see below |

Tracks 1..16 (G1T1..G4T4), layers A..P, steps from 1, instruments i1..
(drum tracks). `ai set` and `ai cfg` check all values first: on an error
nothing is changed.

`ai cfg` keys: `length=<1..steps>`, `loop=<step>`,
`dir=forward|backward|pingpong|pendulum|random_dir|random_step|random_dir_step`,
`mode=off|normal|transpose|arpeggiator`, `chn=<1..16>`,
`transpose=<-8..7>` (semitones), `octave=<-8..7>`, `step_ticks=<n>`,
`triplets=0|1`, `par_<A..P>=<type>` (layer type, fills the layer with the
type's initial values), `cc_<A..P>=<0..127|off>` (CC number of a CC layer);
drum tracks: `note_i<n>`, `vel_i<n>`, `accent_i<n>`.
Not available: event mode, number of layers/steps, MIDI port, mute, track
name (tell the user to set these on the sequencer).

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
4. **Plan** the content (section 4) and write it: `ai cfg` first (length,
   step_ticks, layer types), then `ai set` per layer, 16 values per line.
   Write the gate (trg A) together with the notes: a step without gate is
   silent. Clear what the new content replaces (`ai clear` or explicit
   values) so no old notes remain.
5. **Check**: `ai get` again and compare with the plan.
6. **Report** in musical terms (key, rhythm, which steps, range) plus the
   commands' effect in one line, and offer `ai undo`. The user listens on
   the sequencer; start/stop (`play`, `stop`) only when asked.
7. **Store** only when the user asks: `store` saves the whole session on
   the SD card. Never use `saveas`, `new`, `delete`, `restore`, `reset`,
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
- **Step length** `step_ticks` at 384 ticks per quarter note: 96 = 1/16
  (default, 16 steps per 4/4 bar), 48 = 1/32, 192 = 1/8, 384 = 1/4;
  triplets (`triplets=1`, multiples of 4): 64 = 1/16T, 128 = 1/8T.
  Track length in steps = bars × steps per bar (e.g. 2 bars of 1/16 = 32).
- **Probability** layers store the value reversed: v means (100−v) %, 0 =
  always. **CC** layers: value 0..127, CC number via `cc_<layer>`.
- **Drum mode** (`event=drum`): one instrument per drum (`ai info` lists
  `inst=<n> note=<midi> name=BD`); trg A = gate, trg B = accent (see
  `ai info`), par layers e.g. velocity, all with `i<n>`. General MIDI notes:
  36 kick, 38 snare, 42 closed hihat, 46 open hihat, 39 clap.
- **Play mode** `transpose`: the notes are transposed by the keys played on
  a keyboard (T&A bus), so the pitch heard can differ from the stored notes;
  `normal` plays them as stored. Change the mode only when asked. `transpose`
  and `octave` of `ai cfg` shift the whole track.
- **Musical sense**: stay in the requested key and scale, keep the groove of
  the existing tracks (read their gates with `ai get` when asked to fit them),
  vary repetitions slightly (velocity, ghost notes, one changed note per bar)
  rather than random notes, and leave rests.
