# Composing with AI on the MIDIbox SEQ V4

Since firmware V4.099 the MIDIbox SEQ V4 can be played by an AI assistant
(Claude Code or GitHub Copilot in VS Code): you describe in words what a track
should play ("a simple bassline in A minor, 2 bars", "make the hihats
busier"), and the assistant reads the track from your sequencer, writes notes,
velocities, gates, track settings and effects, sets the tempo, and checks the
result. You listen to it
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
8. [Values: notes, velocity, gate length, timing, layer types](#8-values-notes-velocity-gate-length-timing-layer-types)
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
  The effect settings of `ai fx` are restored as well, except robotize; the
  tempo and the scale (`ai global`) are not part of a track: the assistant
  tells you the old values so you can ask for them again.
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

The first 46 examples are requests in the chat, each with what the assistant
does on the sequencer. Examples 47-66 show the commands themselves, as you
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

`store`: saves the four selected patterns, the current mixer map and the
configuration of the session on the SD card. Changes in other patterns have to be
stored before the pattern is switched.

**24. Explain the settings**

> Why does track 1 sound different from the notes you wrote?

Reads `ai info 1` and explains e.g. that the track is in play mode
`transpose` (the notes are shifted by the keys of a connected keyboard) or
has `transpose=-2`, and offers to change it.

**25. Faster**

> Make it a bit faster, 128 BPM.

`ai global` to read the tempo (and to check that no external MIDI clock
sets it), then `ai global bpm=128`. With "speed up slowly over 8 seconds":
`ai global bpm=128 ramp=8`. `ai undo` doesn't restore the tempo: the
assistant tells you the old value.

**26. Swing**

> Give the drums on track 10 some swing.

`ai begin 10`, then `ai fx 10 groove=1 groove_value=40` (groove "Shuffle",
`ai list grooves` shows the others). More or less swing: `groove_value`.

**27. Dub echo**

> Add a dub-style echo to the chords on track 3.

`ai begin 3`, then `ai fx 3 echo=1 echo_repeats=4 echo_delay=8d echo_vel=75
echo_fb_vel=70`: four repeats on the dotted eighth, each quieter than the
one before. An echo that rises an octave: `echo_fb_note=12`.

**28. Make it sound played by a human**

> The bassline sounds too mechanical.

`ai begin 2`, then `ai fx 2 humanize=20 humanize_vel=1 humanize_len=1`:
velocities and gate lengths vary a little on every step.

**29. A filter sweep**

> Let the filter of the synth on track 2 open and close over 2 bars.

`ai begin 2`, then an LFO on CC 74 (cutoff): `ai fx 2 lfo_wave=sine
lfo_amp=64 lfo_steps=32 lfo_cc_num=74 lfo_cc_offset=64`.

**30. Keep random notes in the scale**

> Let track 1 play random steps, but only notes of D dorian.

`ai list scales` to find dorian, `ai global scale=<n> root=D`,
`ai fx 1 force_scale=1`, `ai cfg 1 dir=random_step`. The scale is global:
it applies to all tracks with `force_scale=1`.

**31. Chord stabs**

> Track 3 should play short minor chord stabs in A minor, house style.

`ai info 3`, `ai begin 3`, then `ai cfg 3 par_A=chord1 transpose=-3`
(chords are on C, transposed to A), chord `a/3` (Min.I) on the off-beats,
`j/3` (Min.7) for a variation, short gates (`par C` length 23) and the
gate triggers on the same steps.

**32. Extended chords**

> Make the chords jazzier: minor 9 and dominant 9 chords.

Switches the layer to `chord2` (`ai cfg 3 par_A=chord2`), which has
extended chords: `b/3` = Min9, `g/3` = Dom9, `A/3` = Pwr5 (`ai list chords2`).

**33. Voicings and inversions**

> Use inversions so the chords move less.

`chord3` has voicings: e.g. `13` Min, `14` m1inv, `15` m2inv, `29` m7r, `30`
m71 (`ai list chords3`). The assistant sets `par_A=chord3` and picks
voicings whose top notes are close to each other.

**34. A chord progression**

> Play Am - F - C - G, one bar each, as pads.

A chord layer can't change its root from step to step, so the assistant
uses note layers: `par_A`, `par_E`, `par_F` (and `par_G` for a fourth
tone) of type `note` with the chord tones of each bar, long gates (length
95 or glide), and tells you this. Alternatively, with a keyboard: chord
layer `a/2` and play mode `transpose`, you play the roots.

**35. Snare rolls**

> Add a snare roll at the end of the bar on track 10.

`ai info 10` (instrument 2 = SD, layer B of type `roll`), then
`ai set 10 par B 13 i2 3D10 4D12 5U08 5U15` and gates on steps 13..16: the
roll gets denser and rises at the end. A drum track has a fixed number of
parameter layers (often 2: velocity and roll), and a layer type applies to
all instruments: if no layer of the needed type exists, the assistant asks
which layer type to replace.

**36. Hihat ratchets**

> Give the closed hihat some trap-style ratchets.

A `roll2` layer with evenly spaced hits: `4x24` (four 1/64 notes), `3x48`
(three 1/32 notes), `2x64` (two 1/16 triplets) on a few steps. On a drum track
whose layer B is `roll`, the assistant asks first, then `ai cfg 10
par_B=roll2` and `ai set 10 par B 1 i3 - - 2x48 - - - 4x24 - - - 2x48 - - - 3x48 -`.

**37. Variation with probability**

> Let the hihats vary a little every time.

A `probability` layer: main beats `100%`, off-beats `60%` or `30%`, e.g.
`ai set 1 par H 1 100% 60% 100% 30% ...` after `ai cfg 1 par_H=probability`
(on a drum track: on the hihat instrument `i3`, if a layer can become
`probability`). Each pass of the track sounds slightly different.

**38. A fill every 4 bars**

> Play the crash only on the first bar of every 4, and the tom fill only in
> the fourth bar.

An `nth1` layer with `Pl4` on the crash step (plays in the first of 4
passes) and an `nth2` layer with `Pl4` on the fill steps (plays in the
last of 4 passes). `Mu4` would do the opposite: mute in those passes.

**39. Half-time**

> Play the bassline on track 2 at half speed.

`ai cfg 2 div=8`: each step lasts an 1/8; the 32 steps now take 4 bars.

**40. Triplets**

> Track 1 should play a triplet melody, one bar.

`ai cfg 1 div=16t length=24`, then 24 notes per bar (groups of 3 per beat).

**41. Polymeter**

> Let the melody on track 1 run 7 steps against the drums.

`ai cfg 1 length=7`: the melody shifts against the 16-step drums each bar
and lines up again after 7 bars. With "but restart it every bar":
`sync_measure=1`.

**42. An intro that plays once**

> Steps 1-4 of track 1 are a pickup, then loop the rest.

`ai cfg 1 length=20 loop=5`.

**43. A wandering sequence**

> Make the arpeggio on track 3 wander instead of looping straight.

`ai cfg 3 fwd=4 back=2` (two steps forward per four), or `dir=random_step`
for random steps, `repeat=1 interval=8` for a stutter every 8 steps.

**44. Another key**

> Transpose track 2 to E.

`ai info 2` shows `semitones=0`; the bassline is in C, so
`ai cfg 2 semitones=4` (or `-8` for lower). The assistant reads the notes
first to find the current key.

**45. Swing in percent**

> 58 % swing on the hihats, straight kick.

The groove is per track: on the drum track it applies to all instruments.
`ai fx 10 groove=shuffle groove_value=15`; if the kick should stay
straight, the assistant suggests putting the hihats on their own track.

**46. Playing the track from a keyboard**

> I want to transpose the bassline live with my keyboard.

`ai cfg 2 mode=transpose bus=1 hold=1`: the keyboard (assigned to bus 1 on
the sequencer) shifts the bassline, `hold=1` keeps the last key. The
assistant mentions that the notes are relative to C-3.

### Commands

**47. Overview of the selected track**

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

**48. Read the notes of a track**

```
ai get 2 par A 1-32
```

```
par A i1 note 1-16: 45 45 45 45 45 45 48 48 45 45 40 40 43 43 45 45
par A i1 note 17-32: 41 41 41 41 41 41 45 45 43 43 43 43 40 40 43 43
#end ok
```

**49. Four on the floor (drum track 10, instrument 1 = BD)**

```
ai begin 10
ai set 10 trg A 1 i1 1 0 0 0 1 0 0 0 1 0 0 0 1 0 0 0
```

**50. A C major scale with gates**

```
ai begin 1
ai set 1 par A 1 60 62 64 65 67 69 71 72
ai set 1 trg A 1 1 1 1 1 1 1 1 1
ai cfg 1 length=8
```

**51. Accents and gate lengths**

```
ai set 1 trg B 1 1 0 0 0 1 0 0 0
ai set 1 par C 1 95 23 23 23 95 23 23 23
```

**52. Two bars at half speed, ping-pong**

```
ai cfg 1 length=32 step_ticks=192 dir=pingpong
```

**53. A CC layer for the filter cutoff**

```
ai cfg 1 par_D=cc cc_D=74
ai set 1 par D 1 20 30 40 50 60 70 80 90 100 110 110 100 90 80 70 60
```

**54. Errors leave the track unchanged**

```
ai set 1 par A 1 60 200
#end error value 2: '200', expected 0..127
ai cfg 1 length=20 dir=sideways
#end error dir: invalid value 'sideways'
ai undo
track=1
#end ok
```

**55. Tempo and global scale**

```
ai global
bpm=140.0 preset_bpm=140.0 ramp=0 bpm_mode=auto master=1 preset=1
scale=0 root=keyb name=Major
#end ok
ai global bpm=124.5 ramp=4
#end ok
```

**56. Echo and swing on track 1**

```
ai begin 1
ai fx 1 echo=1 echo_repeats=3 echo_delay=8d echo_vel=80 echo_fb_vel=70
ai fx 1 groove=1 groove_value=40
ai fx 1
echo=1 echo_repeats=3 echo_delay=8d echo_vel=80 echo_fb_vel=70 echo_fb_note=0
echo_fb_gate=100 echo_fb_ticks=100
humanize=0 humanize_note=0 humanize_vel=0 humanize_len=0
...
groove=1 groove_value=40
...
#end ok
```

**57. A filter sweep with the LFO**

```
ai fx 2 lfo_wave=sine lfo_amp=64 lfo_steps=32 lfo_cc_num=74 lfo_cc_offset=64
```

**58. Minor chord stabs with chord1, in A minor**

```
ai begin 3
ai cfg 3 par_A=chord1 transpose=-3
ai set 3 par A 1 a/3 - - a/3 - - a/3 - - - j/3 - - - - -
ai set 3 trg A 1 1 0 0 1 0 0 1 0 0 0 1 0 0 0 0 0
ai get 3 par A 1-16
par A i1 chord1 1-8: a/3 - - a/3 - - a/3 -
par A i1 chord1 9-16: - - j/3 - - - - -
#end ok
```

(`a` = Min.I, `j` = Min.7; transposed by -3 semitones from C to A.)

**59. A snare roll on a drum track (layer B is of type roll)**

```
ai begin 10
ai set 10 par B 13 i2 3D10 4D12 5U08 5U15
ai set 10 trg A 13 i2 1 1 1 1
```

**60. Ratchets instead: the roll layer becomes roll2**

```
ai cfg 10 par_B=roll2
ai set 10 par B 1 i3 - - 2x48 - - - 4x24 - - - 2x48 - - - 3x48 -
ai get 10 par B 1-16 i3
par B i3 roll2 1-8: - - 2x48 - - - 4x24 -
par B i3 roll2 9-16: - - 2x48 - - - 3x48 -
#end ok
```

(The layer type applies to all instruments of the drum track; the
instruments' roll values are replaced by the initial value of roll2.)

**61. Probability and Nth on a note track with 8 layers**

```
ai begin 1
ai cfg 1 par_G=nth2 par_H=probability
ai set 1 par H 1 100% 60% 100% 30% 100% 60% 100% 30%
ai set 1 par G 16 Pl4
```

(Steps 2, 4, 6, 8 play with 60 % or 30 %; step 16 plays only in the last
of every 4 passes.)

**62. Wrong notation**

```
ai set 3 par A 1 Q/2
#end error value 1: 'Q/2', expected - or <A..P|a..p>/<0..3> (ai list chords1|chords2)
ai set 3 par A 1 A/0
#end error value 1: 'A/0', expected - or <A..P|a..p>/<0..3> (ai list chords1|chords2)
ai set 10 par B 1 i3 3x25
#end error value 1: '3x25', expected - or <2..5>x<ticks>, e.g. 4x24
```

**63. Divider, length and the total transposition**

```
ai cfg 1 div=16t length=24 semitones=9
ai info 1
...
step_ticks=64 triplets=1 transpose=-3 octave=1
div=16t semitones=9
bus=1 hold=1 sort=0 restart=0 first_note=0 step_trg=0 sustain=0 fwd=1 back=0
replay=1 repeat=0 skip=0 interval=4 sync_measure=0 manual=0
...
#end ok
```

**64. Progression and stutter**

```
ai cfg 1 fwd=4 back=2 repeat=1 interval=8
```

**65. Groove details and swing**

```
ai list groove shuffle2
groove=3 name=shuffle2 steps=16
delay: 0 32 0 + 0 32 0 + 0 32 0 + 0 32 0 +
length: 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
velocity: 0 20 0 -20 0 20 0 -20 0 20 0 -20 0 20 0 -20
#end ok
ai fx 10 groove=shuffle groove_value=32 groove_track=0
#end ok
```

**66. Play mode for a keyboard**

```
ai cfg 2 mode=transpose bus=1 hold=1 first_note=0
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
| `ai fx <track>` | shows the effect settings of the track as `key=value` lines |
| `ai fx <track> <key>=<value> ...` | changes effect settings (table below) |
| `ai global` | shows tempo, BPM mode and the global scale |
| `ai global [bpm=<2.5..300>] [ramp=<0..99>] [scale=<n>] [root=<r>]` | sets the tempo (ramp: seconds to reach it) and the global scale |
| `ai list scales\|grooves\|delays\|waves` | numbers and names of scales, grooves, echo delays, LFO waveforms |
| `ai list chords1\|chords2\|chords3` | the chords of the layer types chord1, chord2, chord3 with their intervals |
| `ai list groove <name\|n>` | number of steps and the delay, length and velocity offset per step of a groove style (`+`/`-` = plus/minus `groove_value`) |

Commands for tests: they operate the MIDIbox like its own buttons and
encoders. An assistant that composes doesn't need them.

| Command | Effect |
|---|---|
| `ai button` | lists the button names |
| `ai button <name> [press\|depress]` | presses a button; without `press` or `depress` it is pressed and released. The names are those of `BUTTON_<name>` in the `MBSEQ_HW.V4` file (upper or lower case), e.g. `edit`, `gp1`, `track2`, `par_layer_a`, `menu`. The button doesn't have to be assigned in the file |
| `ai enc` | lists the encoder names |
| `ai enc datawheel\|gp1..16\|bpm <-64..64>` | turns an encoder by this number of steps (V4 Lite: only `bpm`) |
| `ai lcd` | the two lines of the display, `lcd1=\|...\|` and `lcd2=\|...\|`, drum triggers as `.` (off), `*` (on), `#` (on with accent) or `o` (accent only), other special characters as `~` (not on V4 Lite) |
| `ai stack` | size, highest use and free bytes of each task stack since the start, and the free heap |

Buttons can overwrite patterns or delete sessions, e.g. SAVE, CLEAR or the
Disk page. `ai undo` can't restore this.

`ai button` and `ai enc` answer `done=1` and the command when the function is
finished, e.g. `done=1 ai button exit press`. If it takes longer than 0.5 seconds
(e.g. a MIDI file export), they answer `done=0` and the command, and the next
`ai button` or `ai enc` is rejected with `#end error busy` until the function is
finished. During a backup or while files are created, buttons are rejected with
`#end error busy`, too.
During a MIDI file export the MIDI output is reserved for the export: all
answers are sent when it is finished. Use a longer timeout, e.g.
`mios32_terminal --send --end --timeout 60000 "ai button gp15"`.

Example: hold MENU, press GP2, and check the page:

```
ai button menu press
ai button gp2
ai button menu depress
ai lcd
```

Keys of `ai cfg`:

| Key | Values | Meaning |
|---|---|---|
| `length` | 1..steps | track length in steps |
| `loop` | 1..steps | loop point: after `length` the track continues here (steps before it are an intro) |
| `dir` | `forward`, `backward`, `pingpong`, `pendulum`, `random_dir`, `random_step`, `random_dir_step` | direction (`pendulum` plays the first and last step twice, `pingpong` not) |
| `fwd`, `back`, `replay` | 1..8, 0..7, 1..8 | progression: play `fwd` steps, jump `back` steps, repeat this `replay` times |
| `repeat`, `skip`, `interval` | 0..16, 0..16, 1..64 | every `interval` steps: repeat the step `repeat` times, or skip `skip` steps |
| `mode` | `off`, `normal`, `transpose`, `arpeggiator` | play mode |
| `bus` | 1..4 | transpose/arpeggiator bus the track listens to |
| `hold`, `sort`, `restart`, `first_note`, `step_trg`, `sustain` | 0, 1 | MODE page: keep the last key, sort arpeggiator keys by pitch, restart the track on a new key, transposer takes the first key, one step per key, sustain notes |
| `chn` | 1..16 | MIDI channel |
| `transpose` | -8..7 | semitones |
| `octave` | -8..7 | octaves |
| `semitones` | -104..87 | transposition in semitones, split into `octave` and `transpose` like the TRANSPOSE page (9 = octave 1, transpose -3) |
| `div` | `1`, `2`, `4`, `8`, `16`, `32`, `64`, with `t` (triplet) or `d` (dotted) | step length as note value: `16` = 1/16, `8t` = 1/8 triplet, `8d` = dotted 1/8 |
| `step_ticks` | multiple of 6 (triplets: of 4) | step length in ticks, 384 per quarter note (any divider) |
| `triplets` | 0, 1 | triplet timing |
| `sync_measure` | 0, 1 | the track restarts at each measure (global steps per measure) |
| `manual` | 0, 1 | the track advances only on manual step triggers |
| `par_<A..P>` | layer type: `none`, `note`, `chord1`, `velocity`, `length`, `cc`, `pitchbend`, `probability`, `delay`, `roll`, `roll2`, `progchange`, `nth1`, `nth2`, `chord2`, `aftertouch`, `root`, `scale`, `chord3`, `ctrl` | type of a parameter layer; the layer gets the initial values of the type |
| `cc_<A..P>` | 0..127, `off` | CC number of a CC layer (not for drum tracks) |
| `note_i<n>`, `vel_i<n>`, `accent_i<n>` | 0..127 | drum tracks: note, velocity, accent velocity of instrument n |

Several keys can be combined in one command, e.g. `ai cfg 2 length=32
dir=pingpong`.

Keys of `ai fx` (the pages of the Fx menu and the groove of the track;
percentages in steps of 5):

| Key | Values | Meaning |
|---|---|---|
| `echo` | 0, 1 | echo on/off (on by default, audible only with `echo_repeats` > 0) |
| `echo_repeats` | 0..15 | number of repeats |
| `echo_delay` | `64t` `64` `32t` `64d` `32` `16t` `32d` `16` `8t` `16d` `8` `4t` `8d` `4` `2t` `4d` `2` `1t` `2d` `1` `rnd1` `rnd2` `0` | delay between the repeats (t = triplet, d = dotted) |
| `echo_vel` | 0..200 % | velocity of the first repeat |
| `echo_fb_vel` | 0..200 % | velocity feedback of each further repeat |
| `echo_fb_note` | -24..24, `rnd` | transposition of each repeat in semitones |
| `echo_fb_gate` | 0..200 % | gate length feedback |
| `echo_fb_ticks` | 0..200 % | delay feedback (repeats get faster or slower) |
| `humanize` | 0..127 | humanize intensity |
| `humanize_note`, `humanize_vel`, `humanize_len` | 0, 1 | what is humanized: note, velocity/CC, gate length |
| `robotize` | 0, 1 | robotize on/off |
| `robotize_prob` | 0..31 | probability that a step is robotized |
| `robotize_skip`, `robotize_sustain`, `robotize_nofx`, `robotize_echo`, `robotize_dupl` | 0..31 | probability of skipping, sustain, no Fx, echo, duplicate |
| `robotize_oct` | 0..7 | octave range |
| `robotize_note` | 0..15 | note range |
| `robotize_vel`, `robotize_len` | 0..127 | velocity and length range |
| `limit_lower`, `limit_upper` | 0..127 | note range of the track (both 0: no limit) |
| `force_scale` | 0, 1 | notes are forced to the global scale (`ai global scale=`) |
| `groove` | `off`, `shuffle`, `inv.shuffle`, `shuffle2`..`shuffle5`, `custom#1`..`custom#16`, or 0..22 | groove style (`ai list grooves`; offsets per step: `ai list groove <name>`) |
| `groove_value` | 0..127 | groove intensity in ticks (384 per quarter note) |
| `groove_track` | 0, 1 | 1: the groove follows the track's own step; 0: the global reference step |
| `lfo_wave` | `off` `sine` `tri` `saw` `r5`..`r95` `isine` `itri` `isaw` | LFO waveform (r = rectangle with pulse width in %, i = inverted) |
| `lfo_amp` | -128..127 | amplitude |
| `lfo_phase` | 0..99 | phase in % |
| `lfo_steps` | 1..256 | period in steps |
| `lfo_rst` | 1..256 | reset after steps |
| `lfo_note`, `lfo_vel`, `lfo_len`, `lfo_cc` | 0, 1 | what the LFO modulates in the steps: note, velocity, gate length, values of CC layers |
| `lfo_oneshot` | 0, 1 | the LFO runs only once |
| `lfo_clkdiv` | 0, 1 | the period follows the step length of the track |
| `lfo_cc_num` | 0..127 | extra CC: the LFO sends this CC continuously (0 = none), e.g. 74 for the filter cutoff |
| `lfo_cc_offset` | 0..127 | value of the extra CC without modulation |
| `lfo_cc_ppqn` | 1, 3, 6, 12, 24, 48, 96, 192, 384 | rate of the extra CC per quarter note |
| `lfo_cc_extra` | 0, 1 | the extra CC is sent (1) or not (0) |
| `dupl` | 0, 1 | duplicate the events to further MIDI channels (on by default, active only with `dupl_chns` > 0) |
| `dupl_chns` | 0..16 | number of further channels |
| `dupl_first` | 1..16 | first further channel |

Keys of `ai global` (apply to all tracks; `ai undo` doesn't restore them):

| Key | Values | Meaning |
|---|---|---|
| `bpm` | 2.5..300.0 (one decimal) | tempo of the current BPM preset; rejected while an external MIDI clock sets the tempo (`master=0`); saved with the session by `store` |
| `ramp` | 0..99 | seconds to reach the new tempo |
| `scale` | 0.. (`ai list scales`) | global scale for `force_scale` |
| `root` | `keyb`, `C`, `C#`, `D`, ... `B` | root note of the scale (`keyb`: the last note played on the keyboard) |

**Output format**

- Settings are `key=value` pairs, one group per line.
- Step values: `<par|trg> <layer> i<inst> <type> <from>-<to>: <values>`,
  16 steps per line, e.g. `trg A i1 gate 1-16: 1 0 0 1 ...`; 8 steps per
  line for the layer types with a notation (section 8), e.g.
  `par D i1 roll2 1-8: - - - 4x24 - - 3x32 -`.
- Each reply ends with `#end ok` or `#end error <reason>`.
- Each output line is shorter than 100 characters.

**Limits**

- A command line can have at most **99 characters**; longer lines are
  rejected (`#end error command too long (max. 99 characters)`). Split long
  `ai set` and `ai cfg` commands, e.g. into 16 values per line.
- `ai set` and `ai cfg` check every value before they change anything.
- `ai info` reports `muted`, but mute is changed on the sequencer only.

## 8. Values: notes, velocity, gate length, timing, layer types

| Value | Range | Notes |
|---|---|---|
| Note | 0..127 | MIDI note number; 60 = middle C, shown as **C-3** on the sequencer (one octave lower than the usual C4 naming). Additional note layers: 0 = no note |
| Velocity | 1..127 | 100 normal, 120..127 accent, 40..80 ghost notes; the `accent` trigger sets 127 (drum tracks: the instrument's accent velocity) |
| Gate length | 0..95, 96..101 | (value+1)/96 of a step: 23 ≈ 25 %, 47 ≈ 50 %, 71 ≈ 75 % (default), 95 = 100 %; 96..101 = glide (held into the next step) |
| Probability | `0%`..`100%` | chance that the step plays; see below |
| CC | 0..127 | value of the controller set with `cc_<layer>` |
| Step length | `div`, `step_ticks` | `div=16` = 1/16 = 96 ticks (384 per quarter note), `8` = 192, `32` = 48, `16t` = 64, `8t` = 128, `8d` = 288 |

Track length in steps = bars × steps per bar, e.g. 2 bars of 1/16 = 32 steps.

Note names (MIDI number → name on the sequencer):

| MIDI | 36 | 40 | 43 | 45 | 48 | 52 | 55 | 57 | 60 | 64 | 67 | 69 | 72 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Name | C-1 | E-1 | G-1 | A-1 | C-2 | E-2 | G-2 | A-2 | C-3 | E-3 | G-3 | A-3 | C-4 |

(In the usual naming with middle C = C4, add one octave: MIDI 45 = A2.)

General MIDI drum notes: 36 kick, 38 snare, 39 clap, 42 closed hihat,
44 pedal hihat, 46 open hihat, 49 crash, 51 ride.

### Track settings: divider, length, direction, transpose, mode, groove

**Divider (step length).** `div=16` plays 16 steps per 4/4 bar, `div=8`
half as fast (half-time), `div=32` twice as fast. Triplets: `div=16t` =
24 steps per bar, `div=8t` = 12. Dotted values (`div=8d`) run across the
bar line and give a polyrhythmic feel. `ai info` shows `div` and
`step_ticks`.

**Length and loop.** Steps per bar × bars: 2 bars of `div=16` = 32 steps,
1 bar of `div=16t` = 24. With `loop=5` the steps 1..4 are played once as an
intro, then 5..length repeat. Tracks of different lengths drift against
each other (polymeter): a 16-step beat with a 7-step melody repeats only
every 7 bars. `sync_measure=1` restarts the track at every measure
(the global "steps per measure", by default 16), so odd lengths line up
again each bar.

**Direction.** `forward`, `backward`, `pingpong` (1..16..1, without
repeating the ends), `pendulum` (with the ends twice), `random_dir`
(random direction changes), `random_step` (random steps),
`random_dir_step` (both). The progression keys make patterns evolve:
`fwd=4 back=2` plays 1 2 3 4 3 4 5 6 5 6 7 8 ...; `replay=2` plays each
such move twice; `repeat=1 interval=4` repeats every 4th step once
(stutter), `skip=1 interval=4` skips one step every 4 steps.

**Transpose.** `semitones=` shifts the whole track: C to A minor
`semitones=-3` (or `9` for an octave higher), C to E `semitones=4`, an
octave down `semitones=-12`. It is stored as `octave` and `transpose`
(-8..7) as on the TRANSPOSE page; `ai info` shows the total as
`semitones=`. Chord layers are transposed the same way.

**Play modes.**

| `mode` | What the track does |
|---|---|
| `normal` | plays the stored notes |
| `transpose` | the notes are shifted by the key played on a keyboard (`bus` 1..4, the MIDI input is assigned to the bus on the sequencer); without a held key the track is silent unless `hold=1`; `first_note=1` uses the first of several held keys |
| `arpeggiator` | arpeggiates the held keys; the note layer values are coded key numbers and octaves, not pitches (`sort=1`: keys by pitch, 0: in played order) |
| `off` | silent |

`restart=1` restarts the track at each new key, `step_trg=1` advances one
step per key (the keyboard plays the sequence), `sustain=1` holds each note
until the next one.

**Groove.** The groove shifts steps in time (delay in ticks) and can change
their length and velocity, repeating over its number of steps:
`ai list groove shuffle` shows `delay: 0 + 0 + ...`, i.e. every second step
is delayed by `groove_value` ticks. For a 1/16 track: 16 = light swing,
32 = triplet swing (2:1), 48 = hard. As swing percentage (MPC style):
`groove_value` ≈ 192 × p − 96, e.g. 54 % → 8, 58 % → 15, 62 % → 23,
66 % → 31. `inv.shuffle` delays the on-beats instead, `shuffle2`..`shuffle5`
add velocity and length accents, `custom#1`..`custom#16` are the templates
of the session (editable on the sequencer). `groove_track=1` applies the
groove to the track's own steps (useful with other dividers or lengths);
with 0 all tracks follow the same reference step.

### Layer types with a notation

The type of each parameter layer can be changed with `ai cfg <track>
par_<A..P>=<type>`. For the following types `ai get` shows the values the
way the sequencer displays them, and `ai set` accepts the same notation.
A plain number is always the raw value (0..127), `-` means off.

| Type | Notation | Meaning |
|---|---|---|
| `chord1`, `chord2` | `A/2`: chord `A`..`P` or `a`..`p`, `/` octave 0..3 | chord from the tables below; the root is C of the octave: `/2` = C-2 (48), `/3` = C-3 (60), `/1` = C-1, `/0` = C-0 (`A/0` isn't possible: its raw value 0 means off) |
| `chord3` | 1..101 | chord or voicing from the table below, root C-2 (48); octave via `ai cfg octave=` |
| `roll` | `3D10`: hits 2..5, `D` fading or `U` rising, 0..15 | 2 or 3 hits within the step, 4 or 5 hits within 1.5 steps; the last number sets how much the velocity changes from hit to hit: 0 strongly, 15 hardly |
| `roll2` | `4x24`: hits 2..5, `x`, distance in ticks | evenly spaced hits with the same velocity (384 ticks per quarter note: 24 = 1/64, 48 = 1/32, 64 = 1/16 triplet, 96 = 1/16). Possible distances: 2 hits 4..128 in steps of 4, 3 hits 3..96 in steps of 3, 4 hits 2..64 (even), 5 hits 1..32 |
| `probability` | `0%`..`100%` | chance that the step plays each time it is reached; the raw value is reversed (25 = 75 %, 0 = 100 %) |
| `nth1`, `nth2` | `Pl4`: mode and 1..16 | `Pl` play the step, `Mu` mute it, `Ac` accent, `Ro` roll, `Fx` effects (echo, ...) only, `Nx` no effects: every n-th pass of the track; `nth1` in the first pass of n, `nth2` in the last |
| `root` | `glb`, `C`..`B` | root note of the scale for `force_scale`, per step (`glb`: the global root of `ai global`) |
| `scale` | `glb`, `s<n>` | scale for `force_scale`, per step (`ai list scales`) |

Other types keep numbers: `delay` 0..95 (the step is delayed by n ticks of
384 per quarter note), `note`, `velocity`, `length`, `cc`, `pitchbend`,
`aftertouch`, `progchange`, `ctrl`.

How these layers play:

- **Chord layers** play the chord on C. Another key comes from the track's
  `transpose`/`octave` (`ai cfg`) or, in play mode `transpose`, from the
  key played on a keyboard. A chord layer can't change its root from step
  to step: for a progression like Am-F-C-G use several `note` layers (one
  per chord tone), or play the roots on a keyboard in play mode
  `transpose`. Velocity, length and the gate (trg A) of the step apply to
  all notes of the chord. Several chord and note layers play together.
- **Probability, delay, roll, roll2, nth1, nth2, root, scale**: only the
  first layer of each type in the track is effective.
- **Roll and roll2** apply to every step with a value, unless the track
  has a trigger layer of type `roll_gate`: then only to steps with this
  trigger set. If a track has both, `roll` wins where it has a value. The
  trigger type `roll` plays `2D10` on steps where the roll layer is off.
- **Nth** counts the passes through the track: with 16 steps of 1/16 one
  pass is one bar, with 32 steps two bars.

**chord1** (`ai list chords1`):

| Value | Chord | Intervals | Value | Chord | Intervals |
|---|---|---|---|---|---|
| `A` | Maj.I | 0 4 7 | `a` | Min.I | 0 3 7 |
| `B` | Maj.II | 4 7 12 | `b` | Min.II | 3 7 12 |
| `C` | MajIII | 7 12 16 | `c` | MinIII | 7 12 15 |
| `D` | Root | 0 | `d` | Root | 0 |
| `E` | 3rd | 4 | `e` | 3rdMin | 3 |
| `F` | 5th | 7 | `f` | 5th | 7 |
| `G` | R.+3rd | 0 4 | `g` | R.+3rd | 0 3 |
| `H` | R.+5th | 0 7 | `h` | R.+5th | 0 7 |
| `I` | Maj.6 | 0 4 7 9 | `i` | Min.6 | 0 3 7 9 |
| `J` | Maj.7 | 0 4 7 11 | `j` | Min.7 | 0 3 7 11 |
| `K` | Maj.8 | 0 4 7 12 | `k` | Min.8 | 0 3 7 12 |
| `L` | Maj.9 | 0 4 7 14 | `l` | Min.9 | 0 3 7 14 |
| `M` | Maj.10 | 0 7 12 16 | `m` | Min.10 | 0 7 12 16 |
| `N` | Maj.12 | 0 7 12 19 | `n` | Min.12 | 0 7 12 18 |
| `O` | Sus.4 | 0 5 7 | `o` | Co7 | 0 3 6 9 |
| `P` | Maj.+ | 0 4 8 | `p` | Min.+ | 0 3 8 |

**chord2** (`ai list chords2`):

| Value | Chord | Intervals | Value | Chord | Intervals |
|---|---|---|---|---|---|
| `A` | Pwr5 | 0 7 | `a` | Minad9 | 0 3 7 14 |
| `B` | Pwr8 | 0 7 12 | `b` | Min9 | 0 3 7 10 14 |
| `C` | R+mj3 | 0 4 | `c` | Min11 | 0 3 7 10 14 17 |
| `D` | R+min3 | 0 3 | `d` | Min13 | 0 3 7 10 14 21 |
| `E` | Maj | 0 4 7 | `e` | Dom7 | 0 4 7 10 |
| `F` | Sus4 | 0 5 7 | `f` | 7Sus4 | 0 5 7 10 |
| `G` | Maj+ | 0 4 8 | `g` | Dom9 | 0 4 7 10 14 |
| `H` | Maj6 | 0 4 7 9 | `h` | Dom11 | 0 4 7 10 14 17 |
| `I` | Maj7 | 0 4 7 11 | `i` | Dom13 | 0 4 7 10 14 21 |
| `J` | add9 | 0 4 7 14 | `j` | 7b5 | 0 4 6 10 |
| `K` | Maj9 | 0 4 7 11 14 | `k` | 7#5 | 0 4 8 10 |
| `L` | Maj11 | 0 4 7 11 14 17 | `l` | 7b9 | 0 4 7 10 13 |
| `M` | Maj13 | 0 4 7 11 14 21 | `m` | 7#9 | 0 4 7 10 15 |
| `N` | Min | 0 3 7 | `n` | DimTri | 0 3 6 |
| `O` | Min6 | 0 3 7 9 | `o` | Dim | 0 3 6 9 |
| `P` | Min7 | 0 3 7 10 | `p` | m7b5 | 0 3 6 10 |

**chord3** (`ai list chords3`, 101 chords and voicings):

| Value | Chord | Intervals | Value | Chord | Intervals | Value | Chord | Intervals |
|---|---|---|---|---|---|---|---|---|
| `1` | pwr5 | 0 7 | `35` | m7g5 | 0 10 15 | `69` | 7gG | 0 4 7 12 16 22 |
| `2` | pwr8 | 0 7 12 | `36` | m6r | 0 3 7 9 | `70` | 7gA | 0 7 10 17 19 |
| `3` | Maj | 0 4 7 | `37` | m61 | 3 7 9 12 | `71` | 7g6 | 0 10 14 |
| `4` | M1inv | 4 7 12 | `38` | m62 | 7 9 12 15 | `72` | 7g5 | 0 4 10 |
| `5` | M2inv | 7 12 16 | `39` | m63 | 9 12 15 19 | `73` | m9n4 | 0 3 7 14 |
| `6` | drp3 | 4 12 19 | `40` | m6g2 | 9 15 19 24 | `74` | m9n5 | 0 3 7 10 14 |
| `7` | drp5 | 7 12 16 | `41` | m5g5 | 0 9 15 19 | `75` | Mj9 | 0 4 7 14 |
| `8` | top3 | 0 7 16 | `42` | m6g6 | 0 9 15 19 24 | `76` | Mj9 | 0 4 7 11 14 |
| `9` | MgC | 0 4 7 12 16 | `43` | m6g2 | 9 19 24 27 | `77` | 9 | 0 4 7 10 14 |
| `10` | MgD | 0 7 12 16 | `44` | m7b5r | 0 3 6 10 | `78` | m11 | 0 3 7 10 14 17 |
| `11` | MgE | 0 7 12 16 19 24 | `45` | m7b51 | 3 6 10 12 | `79` | 11 | 0 4 7 10 14 17 |
| `12` | MgG | 0 4 7 12 19 24 | `46` | m7b52 | 6 10 12 15 | `80` | Mj13 | 0 4 7 11 14 21 |
| `13` | Min | 0 3 7 | `47` | m7b53 | 10 12 15 18 | `81` | m13 | 0 3 7 10 14 21 |
| `14` | m1inv | 3 7 12 | `48` | m7b5g5 | 0 7 10 12 | `82` | 13 | 0 4 7 10 14 21 |
| `15` | m2inv | 7 12 15 | `49` | m7b6g3 | 10 15 18 24 | `83` | ply4 | 0 5 10 |
| `16` | mdr3 | 3 12 19 | `50` | m7b5g6 | 0 10 15 18 | `84` | ply5 | 0 7 14 |
| `17` | mdr5 | 7 12 15 | `51` | m7b5g4 | 3 12 18 22 | `85` | dim | 0 3 6 9 |
| `18` | mtp3 | 0 7 15 | `52` | Mj7r | 0 4 7 11 | `86` | dm3 | 0 3 6 |
| `19` | mgEm | 0 7 12 15 19 24 | `53` | Mj71 | 4 7 11 12 | `87` | sus4 | 0 5 7 |
| `20` | mgAm | 0 7 17 15 19 | `54` | Mj72 | 7 11 12 16 | `88` | 7sus | 0 5 7 10 |
| `21` | mgDm | 0 7 12 14 | `55` | Mj73 | 11 12 16 19 | `89` | + | 0 4 8 |
| `22` | M6r | 0 4 7 9 | `56` | Mj7d3 | 4 12 19 23 | `90` | 7+ | 0 4 8 10 |
| `23` | M61 | 4 7 9 12 | `57` | Mj7d5 | 7 12 16 23 | `91` | m(Mj7) | 0 3 7 11 |
| `24` | M62 | 7 9 12 16 | `58` | Mj7g5 | 0 7 11 16 19 | `92` | 7b5 | 0 4 6 10 |
| `25` | M63 | 9 12 16 19 | `59` | Mj7g6 | 7 12 19 23 28 31 | `93` | 7#5 | 0 4 8 10 |
| `26` | M6g2 | 7 16 21 24 | `60` | Mj6g6b | 0 11 16 19 24 | `94` | 7b9 | 0 4 7 10 13 |
| `27` | M6g3 | 7 12 16 21 | `61` | Mj7g3 | 7 12 16 23 | `95` | 7b9 | 0 4 10 13 |
| `28` | M6g6 | 0 9 28 31 | `62` | 7r | 0 4 7 10 | `96` | 7#9 | 0 4 7 10 15 |
| `29` | m7r | 0 3 7 10 | `63` | 71 | 4 7 10 12 | `97` | 7#9 | 0 4 10 15 |
| `30` | m71 | 3 7 10 12 | `64` | 72 | 7 10 12 16 | `98` | 7b5b9 | 0 4 6 13 |
| `31` | m72 | 7 10 12 15 | `65` | 73 | 10 12 16 19 | `99` | 7#5b9 | 0 4 8 13 |
| `32` | m73 | 10 12 15 19 | `66` | 7gC | 0 4 10 12 16 | `100` | 7b5#9 | 0 4 6 15 |
| `33` | m7gE | 0 7 10 15 22 24 | `67` | 7gD | 0 7 10 16 | `101` | 7b5b9 | 0 4 8 15 |
| `34` | m2gA | 0 7 10 15 19 24 | `68` | 7gE | 0 7 10 16 19 24 |  |  |  |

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

- Implementation: `core/seq_terminal_ai.c` (`SEQ_TERMINAL_AI_Parse()` and the
  `ai_*` functions), undo in `core/seq_ui_util.c`
  (`SEQ_UI_UTIL_UndoUpdate()`, `SEQ_UI_UTIL_UndoTrack()`).
- Protocol version: `AI_PROTOCOL_VERSION` (first line of `ai info`:
  `ai v1`). Raise it on incompatible changes and update the skill
  `.claude/skills/seq-compose/SKILL.md` together with the commands.
- The terminal tool: `tools/mios32_terminal` (`README.md` there).
- Knowledge for AI assistants about the implementation:
  `.github/instructions/midibox_seq_v4.instructions.md`, section "Terminal
  commands for AI assistants".
