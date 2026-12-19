# Composing with AI on the MIDIbox SEQ V4

Since firmware V4.099 the MIDIbox SEQ V4 can be played by an AI assistant
(Claude Code or GitHub Copilot in VS Code): you describe in words what a track
should play ("a simple bassline in A minor, 2 bars", "make the hihats
busier"), and the assistant reads the track from your sequencer, writes notes,
velocities, gates and track settings, and checks the result. You listen to it
right away on the sequencer, keep it, change it further, or undo it.

The same interface can be used by your own scripts: it consists of terminal
commands starting with `ai` that give machine-readable answers.

Contents:

1. [How it works](#1-how-it-works)
2. [Requirements](#2-requirements)
3. [Setup](#3-setup)
4. [Working with the assistant](#4-working-with-the-assistant)
5. [Safety: undo and saving](#5-safety-undo-and-saving)
6. [Examples](#6-examples)
7. [Command reference](#7-command-reference)
8. [Values: notes, velocity, gate length, timing](#8-values-notes-velocity-gate-length-timing)
9. [Using the commands in scripts](#9-using-the-commands-in-scripts)
10. [Troubleshooting](#10-troubleshooting)
11. [For developers](#11-for-developers)

## 1. How it works

```
 you (words) ──> AI assistant ──> mios32_terminal --send ──> mios32_terminal --server
                 (VS Code, skill                              (keeps the USB MIDI port open)
                  seq-compose)                                         │
                       ▲                                               ▼  SysEx (MIOS terminal)
                       └────────── replies "... #end ok" ─────── MIDIbox SEQ V4: "ai ..." commands
```

- The firmware offers the terminal commands `ai info`, `ai get`, `ai begin`,
  `ai set`, `ai clear`, `ai cfg` and `ai undo` (section 7). They are sent like
  any other command of the MIOS Studio terminal.
- `tools/mios32_terminal` is a small command line program. In server mode it
  keeps the MIDI port to the core open; `--send` passes commands through it
  and prints the replies. A command takes a few milliseconds, so the
  assistant can read and write a whole track in well under a second.
- The skill `seq-compose` (in `.claude/skills/seq-compose/` of the
  application folder) tells the assistant how to use the commands and how to
  translate music into the values of the sequencer, and which safety rules
  apply (section 5).

The changes go directly into the running pattern in the RAM of the
sequencer, exactly as if you had edited the steps with the buttons and
encoders. Nothing is written to the SD card unless you ask for it.

## 2. Requirements

| What | Details |
|---|---|
| Firmware | MIDIbox SEQ V4 / V4+ **V4.099 or newer** (`help` in the MIOS terminal lists `ai [help]`) |
| Connection | USB MIDI between the core and the computer |
| Computer | macOS or Linux (Windows: only the interactive terminal of `mios32_terminal`, no server mode yet) |
| PortMidi | macOS: `brew install portmidi`; Debian/Ubuntu: `sudo apt install libportmidi-dev` |
| Assistant | VS Code with Claude Code or GitHub Copilot, with `apps/sequencers/midibox_seq_v4` opened as the workspace folder (that is where the skill is found) |

Variants:

| Core / variant | `ai` commands | `ai begin` / `ai undo` |
|---|---|---|
| V4+ (STM32F4) | yes | yes |
| V4 (STM32F103) | yes | yes |
| V4 (LPC1769) | yes | no (`undo=0`; no RAM for the undo buffer) |
| V4 Lite | yes | no (`undo=0`; V4 Lite's undo works with SD card files) |

Without `ai undo`, the assistant keeps a copy of the track it read before the
change and restores the values from it if you ask.

## 3. Setup

1. **Build the terminal tool** (once):

   ```
   cd $MIOS32_PATH/tools/mios32_terminal
   make
   ```

2. **Find the MIDI port of the core**:

   ```
   ./mios32_terminal --list
   ```

   A core shows up with several USB ports, e.g. `MIDIbox SEQ V4+ Port 1` to
   `Port 4` (the names depend on the language of the operating system, e.g.
   `Anschluss 1` in German). The terminal is on **port 1**.

3. **Start the server** (in its own terminal window, or in the background):

   ```
   ./mios32_terminal --server --in "MIDIbox SEQ V4+ Port 1" --out "MIDIbox SEQ V4+ Port 1"
   ```

   A port can also be given by a unique part of its name or by its number
   from `--list`. The server prints everything the sequencer sends and every
   command it forwards, so you can watch what the assistant does. It ends
   with Ctrl-C.

   You can skip this step: the assistant starts the server itself if none is
   running (and stops it again when it is done).

4. **Test the connection**:

   ```
   ./mios32_terminal --send --end "ai info"
   ```

   The answer starts with `ai v1` and ends with `#end ok`.

MIOS Studio can stay open at the same time on macOS (the MIDI ports are
shared); on Linux this depends on the MIDI driver.

## 4. Working with the assistant

Open `apps/sequencers/midibox_seq_v4` as the workspace folder in VS Code and
start a new Claude Code (or Copilot) chat. Then either call the skill
directly:

```
/seq-compose 2 a simple bassline in A minor, 2 bars
```

or just describe what you want; the assistant loads the skill by itself when
the request is about the sequencer. Name the track (1..16 or G1T1..G4T4); if
you don't, the assistant uses the track selected on the sequencer.

What the assistant does for every request:

1. reads the track settings and steps (`ai info`, `ai get`)
2. saves the track for undo (`ai begin`)
3. plans the music: key, scale, rhythm, range, dynamics
4. writes settings first (`ai cfg`), then the layers (`ai set`), always the
   gates together with the notes
5. reads the track back and compares it with the plan
6. describes the result in musical terms and offers to undo it

Then you listen and answer: "keep it", "make it more sparse", "undo", "store
the session", and so on. Good requests say

- **which track** (and which part, e.g. "steps 17-32" or "the second bar"),
- **what kind of material** (bassline, chords, arpeggio, drum pattern, fill),
- **musical frame**: key/scale, number of bars, tempo feel, style,
- **what to keep**: "keep the rhythm", "only change the velocities".

What the assistant can't change (do it on the sequencer): event mode (Note,
Chord, Drum, CC), number of layers and steps, MIDI port, mute, track name,
song and mixer settings, BPM.

## 5. Safety: undo and saving

- **Undo**: before the first change the assistant runs `ai begin <track>`,
  which saves the complete track (steps and settings). "undo" in the chat
  restores it with `ai undo`. On the sequencer, the Undo function of the
  UTIL page uses the same buffer: it restores the steps, and the track
  settings too if the option "Paste and Clear button will modify" is set to
  "Complete Track". Note that the buffer holds one track: the next
  `ai begin`, or a Copy/Paste/Clear/Move on the sequencer, replaces it.
- **Saving**: changes stay in RAM. The assistant stores the session on the
  SD card (`store`) only when you ask. Switching patterns on the sequencer
  without storing discards the changes, as with manual edits.
- **No other commands**: the skill doesn't allow the assistant to use
  commands that create, delete or restore sessions, change the global
  configuration, format the SD card or reset the core.
- **Validation**: `ai set` and `ai cfg` check all values before they change
  anything: a wrong value leaves the track untouched. Command lines longer
  than 99 characters are rejected instead of being executed in a cut form.

## 6. Examples

The first 24 examples are requests in the chat, each with what the assistant
does on the sequencer. Examples 25-32 show the commands themselves, as you
would type them in the MIOS Studio terminal or send them with
`mios32_terminal --send --end`.

### Requests to the assistant

**1. A bassline**

> /seq-compose 2 a simple bassline in A minor, 2 bars

Sets track 2 to 32 steps (2 bars of 1/16), writes A2-C3-E2-G2 (MIDI 45, 48,
40, 43) in bar 1 and F2-A2-G2-E2 (41, 45, 43, 40) in bar 2 on a syncopated rhythm (steps 1, 4, 7, 9, 11, 13, 15 of
each bar), louder downbeats, short off-beats, and a held last note leading
back to the start.

**2. Describe a track**

> What's on track 5? Describe it musically.

Only reads (`ai info 5`, `ai get 5`) and answers e.g. "16 steps of 1/16,
notes C-E-G-B, a Cmaj7 arpeggio up and down, all at velocity 100".

**3. Chords**

> Track 3: a chord progression Am - F - C - G, one chord per bar, 4 bars,
> half notes.

Uses note layer A for the root and the additional note layers (E, F, G on a
default track) for third and fifth, sets length=64 steps, gates on steps 1
and 9 of each bar, gate length 95 (legato).

**4. An arpeggio**

> Track 4: a 16th-note arpeggio over Am7, two octaves up and down, 1 bar.

16 steps, A-C-E-G over two octaves up (MIDI 57, 60, 64, 67, 69, 72, 76, 79)
and back down, gate on every step, gate length 47 (staccato), slightly louder
first note of each beat.

**5. A drum pattern**

> Track 10 is my drum track: a basic rock beat, kick on 1 and 3, snare on 2
> and 4, closed hihat on every 8th, 1 bar.

Reads the drum instruments (`inst=1 note=36 name=BD`, ...) and sets the gate
layer per instrument: BD steps 1 and 9, SD steps 5 and 13, CH steps 1, 3, 5,
... 15.

**6. Make the hihats busier**

> Make the hihats on track 10 busier, add some 16th ghost notes.

Keeps the existing 8ths of the closed hihat, adds 16ths in between with
velocity 50-70, leaves the other instruments untouched.

**7. Variation of the second bar**

> Track 2: keep bar 1, but vary bar 2 so it answers bar 1.

Reads steps 1-32, writes only steps 17-32: same rhythm, melody moved to the
fourth/fifth, last note leading back to bar 1.

**8. Humanize the dynamics**

> Track 1: make the velocities more lively, like a real bass player, don't
> change the notes.

Only the velocity layer: accents on downbeats, slightly softer repeated
notes, small differences between equal positions (e.g. 96..112).

**9. Staccato / legato**

> Track 4 sounds too legato, make it staccato.

Only the length layer: values around 23-35 (25-35 % of a step) on all gated
steps.

**10. Ties and slides**

> Track 2: let the note on step 7 slide into step 8.

Sets the gate length of step 7 to a glide value (96 or more), so the note is
held into the next one.

**11. Transpose**

> Transpose track 3 up a fourth.

`ai cfg 3 transpose=5`, or, if you want the notes themselves changed ("write
the transposed notes"), adds 5 to every note value.

**12. Change the key**

> Track 2 is in A minor, change it to A dorian.

Replaces F (the minor sixth) by F# wherever it occurs; rhythm and dynamics
stay.

**13. Half-time feel**

> Play track 6 at half speed.

`ai cfg 6 step_ticks=192` (1/8 per step instead of 1/16); the notes stay.

**14. Triplets**

> Track 7: a shuffle with 8th triplets, 2 bars.

`ai cfg 7 triplets=1 step_ticks=128 length=24` (12 triplet 8ths per 4/4 bar),
then the notes and gates in a long-short pattern.

**15. Polyrhythm**

> Track 8: a 5-step pattern against the 16 steps of the other tracks.

`ai cfg 8 length=5`: the track loops after 5 steps and shifts against the
4/4 tracks; then 5 notes and gates.

**16. Odd meter**

> Track 2: a bassline in 7/8, 1 bar.

`ai cfg 2 length=14` (7 eighths = 14 sixteenths), notes grouped 2+2+3.

**17. Fit to another track**

> Write a bassline on track 2 that locks with the kick drum on track 10.

Reads the kick gates of track 10 (`ai get 10 trg A i1`) and places the bass
notes on the same steps, plus a few passing notes.

**18. A fill**

> Track 10: put a snare fill into the last 4 steps of bar 2.

Steps 29-32 of the snare instrument: gates on, rising velocities (70, 85,
100, 120); the rest of the pattern stays.

**19. Random but controlled**

> Track 5: make the melody a bit unpredictable: some notes should only play
> sometimes.

Uses a probability layer if the track has one (`par_D=probability` after
your confirmation, values stored reversed, e.g. 30 = 70 %), on the less
important notes only.

**20. A CC modulation**

> Track 1: add a filter sweep on CC 74 over the 2 bars.

`ai cfg 1 par_D=cc cc_D=74` (with your OK, since layer D is changed), then a
ramp 20 → 110 over steps 1-32.

**21. Clear a track**

> Clear track 4.

`ai begin 4`, then `ai clear 4` (all triggers off, all layers to their
initial values); settings like length stay.

**22. Undo**

> Undo that.

`ai undo`: the track is back as it was before the last request.

**23. Store**

> Sounds good, store the session.

`store`: saves the whole session (all patterns, mixer, songs) on the SD card.

**24. Explain the settings**

> Why does track 1 sound different from the notes you wrote?

Reads `ai info 1` and explains e.g. that the track is in play mode
`transpose` (the notes are shifted by the keys of a connected keyboard) or
has `transpose=-2`, and offers to change it.

### Commands

**25. Overview of the selected track**

```
ai info
```

```
ai v1
bpm=140.0 running=0 selected=1
group=1 pattern=1:A1 name=Unnamed
...
track=1 group=1 mode=normal event=note port=Def. chn=1 muted=0
steps=128 length=16 loop=1 pos=1 dir=forward
step_ticks=96 triplets=0 transpose=0 octave=0
par_layers=8 trg_layers=8 instruments=1
name=
par A=note
par B=velocity
...
trg A=gate
trg B=accent
...
#end ok
```

**26. Read the notes of a track**

```
ai get 2 par A 1-32
```

```
par A i1 note 1-16: 45 45 45 45 45 45 48 48 45 45 40 40 43 43 45 45
par A i1 note 17-32: 41 41 41 41 41 41 45 45 43 43 43 43 40 40 43 43
#end ok
```

**27. Four on the floor (drum track 10, instrument 1 = BD)**

```
ai begin 10
ai set 10 trg A 1 i1 1 0 0 0 1 0 0 0 1 0 0 0 1 0 0 0
```

**28. A C major scale with gates**

```
ai begin 1
ai set 1 par A 1 60 62 64 65 67 69 71 72
ai set 1 trg A 1 1 1 1 1 1 1 1 1
ai cfg 1 length=8
```

**29. Accents and gate lengths**

```
ai set 1 trg B 1 1 0 0 0 1 0 0 0
ai set 1 par C 1 95 23 23 23 95 23 23 23
```

**30. Two bars at half speed, ping-pong**

```
ai cfg 1 length=32 step_ticks=192 dir=pingpong
```

**31. A CC layer for the filter cutoff**

```
ai cfg 1 par_D=cc cc_D=74
ai set 1 par D 1 20 30 40 50 60 70 80 90 100 110 110 100 90 80 70 60
```

**32. Errors leave the track unchanged**

```
ai set 1 par A 1 60 200
#end error value 2: '200', expected 0..127
ai cfg 1 length=20 dir=sideways
#end error dir: invalid value 'sideways'
ai undo
track=1
#end ok
```

## 7. Command reference

All commands begin with `ai`. Tracks are 1..16 (G1T1 = 1, G1T2 = 2, ...,
G4T4 = 16), layers are letters A..P (parameter layers `par`, trigger layers
`trg`), steps count from 1, instruments of drum tracks are `i1`, `i2`, ...

| Command | Effect |
|---|---|
| `ai` or `ai help` | lists the `ai` commands |
| `ai info [<track>]` | transport, patterns of the 4 groups, settings and layers of the track (default: the selected track) |
| `ai get <track> [par\|trg <A..P>] [<from>-<to>] [i<inst>]` | step values; without a layer all layers; default steps 1..length; default all instruments |
| `ai begin <track>` | saves the track for `ai undo`; answers `undo=1`, or `undo=0` if undo isn't available |
| `ai undo` | restores the track saved by `ai begin` (steps and all settings), answers `track=<n>` |
| `ai set <track> par\|trg <A..P> <step> [i<inst>] <value> ...` | writes the values to consecutive steps from `<step>` |
| `ai clear <track> [par\|trg <A..P>] [i<inst>]` | all steps of the layers to their initial values, triggers to 0 |
| `ai cfg <track> <key>=<value> ...` | changes track settings (table below) |

Keys of `ai cfg`:

| Key | Values | Meaning |
|---|---|---|
| `length` | 1..steps | track length in steps |
| `loop` | 1..steps | loop point |
| `dir` | `forward`, `backward`, `pingpong`, `pendulum`, `random_dir`, `random_step`, `random_dir_step` | direction |
| `mode` | `off`, `normal`, `transpose`, `arpeggiator` | play mode |
| `chn` | 1..16 | MIDI channel |
| `transpose` | -8..7 | semitones |
| `octave` | -8..7 | octaves |
| `step_ticks` | multiple of 6 (triplets: of 4) | step length in ticks, 384 per quarter note |
| `triplets` | 0, 1 | triplet timing |
| `par_<A..P>` | layer type: `none`, `note`, `chord1`, `velocity`, `length`, `cc`, `pitchbend`, `probability`, `delay`, `roll`, `roll2`, `progchange`, `nth1`, `nth2`, `chord2`, `aftertouch`, `root`, `scale`, `chord3`, `ctrl` | type of a parameter layer; the layer gets the initial values of the type |
| `cc_<A..P>` | 0..127, `off` | CC number of a CC layer (not for drum tracks) |
| `note_i<n>`, `vel_i<n>`, `accent_i<n>` | 0..127 | drum tracks: note, velocity, accent velocity of instrument n |

Several keys can be combined in one command, e.g. `ai cfg 2 length=32
dir=pingpong`.

**Output format**

- Settings are `key=value` pairs, one group per line.
- Step values: `<par|trg> <layer> i<inst> <type> <from>-<to>: <values>`,
  16 steps per line, e.g. `trg A i1 gate 1-16: 1 0 0 1 ...`.
- Each reply ends with `#end ok` or `#end error <reason>`.
- Each output line is shorter than 100 characters.

**Limits**

- A command line can have at most **99 characters**; longer lines are
  rejected (`#end error command too long (max. 99 characters)`). Split long
  `ai set` and `ai cfg` commands, e.g. into 16 values per line.
- `ai set` and `ai cfg` check every value before they change anything.
- `ai info` reports `muted`, but mute is changed on the sequencer only.

## 8. Values: notes, velocity, gate length, timing

| Value | Range | Notes |
|---|---|---|
| Note | 0..127 | MIDI note number; 60 = middle C, shown as **C-3** on the sequencer (one octave lower than the usual C4 naming). Additional note layers: 0 = no note |
| Velocity | 1..127 | 100 normal, 120..127 accent, 40..80 ghost notes; the `accent` trigger sets 127 (drum tracks: the instrument's accent velocity) |
| Gate length | 0..95, 96..101 | (value+1)/96 of a step: 23 ≈ 25 %, 47 ≈ 50 %, 71 ≈ 75 % (default), 95 = 100 %; 96..101 = glide (held into the next step) |
| Probability | 0..100 | stored reversed: value v plays with (100−v) %; 0 = always |
| CC | 0..127 | value of the controller set with `cc_<layer>` |
| Step length | `step_ticks` | 384 ticks per quarter note: 96 = 1/16, 48 = 1/32, 192 = 1/8, 384 = 1/4; triplets: 64 = 1/16T, 128 = 1/8T |

Track length in steps = bars × steps per bar, e.g. 2 bars of 1/16 = 32 steps.

Note names (MIDI number → name on the sequencer):

| MIDI | 36 | 40 | 43 | 45 | 48 | 52 | 55 | 57 | 60 | 64 | 67 | 69 | 72 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Name | C-1 | E-1 | G-1 | A-1 | C-2 | E-2 | G-2 | A-2 | C-3 | E-3 | G-3 | A-3 | C-4 |

(In the usual naming with middle C = C4, add one octave: MIDI 45 = A2.)

General MIDI drum notes: 36 kick, 38 snare, 39 clap, 42 closed hihat,
44 pedal hihat, 46 open hihat, 49 crash, 51 ride.

## 9. Using the commands in scripts

`mios32_terminal --send --end` returns when the sequencer has sent its
`#end` line, so scripts can send many commands quickly and check the exit
code:

| Exit code | Meaning |
|---|---|
| 0 | all commands answered `#end ok` |
| 1 | a command answered `#end error ...`; the remaining commands weren't sent |
| 2 | no answer within `--timeout` ms (default 2000) |
| 3 | no server running |

Commands from a file, one per line (`#` starts a comment):

```
# techno_bass.txt
ai begin 2
ai cfg 2 length=16 step_ticks=96
ai set 2 par A 1 33 33 45 33 33 45 33 36 33 33 45 33 33 45 31 33
ai set 2 trg A 1 1 0 1 1 0 1 1 0 1 0 1 1 0 1 1 0
```

```
mios32_terminal --send --end < techno_bass.txt || echo "failed"
```

A random melody in C minor pentatonic with bash:

```
scale=(60 63 65 67 70 72)
notes=""
for i in $(seq 16); do notes="$notes ${scale[RANDOM % 6]}"; done
mios32_terminal --send --end "ai begin 3" "ai set 3 par A 1$notes" \
  "ai set 3 trg A 1 1 0 1 1 0 1 0 1 1 0 1 1 0 1 0 1"
```

Read the gates of a track into a shell variable:

```
gates=$(mios32_terminal --send --end "ai get 10 trg A 1-16 i1" | sed -n 's/^trg A i1 gate 1-16: //p')
```

## 10. Troubleshooting

| Problem | Cause and solution |
|---|---|
| `ERROR: no MIOS Terminal server running` (exit code 3) | start the server (section 3), or let the assistant start it |
| `ERROR: a server is already running` | another server uses the port; use it, or end it first |
| `Unknown command - type 'help'` for `ai` | the firmware is older than V4.099: update it |
| `ERROR: no MIDI IN port matches ...` / `more than one` | check `--list`; give the full port name or its number |
| No answer, exit code 2 | wrong port (use port 1 of the core), another SysEx device ID (`--device_id`), or the core is busy (e.g. loading a session) |
| The notes sound transposed | the track is in play mode `transpose` and follows a keyboard, or has `transpose`/`octave` set: see `ai info` |
| A note doesn't play | its gate (trg A) is 0, the step is beyond `length`, or the track is muted |
| `undo=0` | no undo buffer on LPC17 and V4 Lite: the assistant keeps a copy of the track instead |
| Changes are gone after a pattern change or power off | they weren't stored: ask for `store` |

## 11. For developers

- Implementation: `core/seq_terminal.c` (`TERMINAL_ParseAI()` and the
  `ai_*` functions), undo in `core/seq_ui_util.c`
  (`SEQ_UI_UTIL_UndoUpdate()`, `SEQ_UI_UTIL_UndoTrack()`).
- Protocol version: `AI_PROTOCOL_VERSION` (first line of `ai info`:
  `ai v1`). Raise it on incompatible changes and update the skill
  `.claude/skills/seq-compose/SKILL.md` together with the commands.
- The terminal tool: `tools/mios32_terminal` (`README.md` there).
- Knowledge for AI assistants about the implementation:
  `.github/instructions/midibox_seq_v4.instructions.md`, section "Terminal
  commands for AI assistants".
