#!/usr/bin/env python3
"""Helper of ci/tests/virtual/session.sh and songswitch.sh: SD card image with a session which
contains patterns with notes, and the events at the MIDI OUT ports.

  session.py sdcard <image> <MBSEQ_HW.V4>   FAT16 image: session DEFAULT, hardware configuration
  session.py songswitch <image> <MBSEQ_HW.V4>
                                            the same, the song changes the patterns of group 1 and 2 with
                                            each measure: A1, A2, A1, ...
  session.py notes <file> <n>               notes of the <n>-th start of the sequencer (from 1) in the
                                            bytes of a MIDI OUT: "<step>:<channel>:<note>:<velocity>",
                                            the step is taken from the MIDI clocks in between
  session.py hanging <file>                 number of notes without note off
  session.py expected <group> <track 1..2> <first step> <last step> <pattern> [<additional step>]
                                            notes of the track in pattern A1..A4 of the group

The first 4 patterns of bank 1 (group 1) and bank 2 (group 2), 16 steps:
  track 1: OUT1, track 2: OUT2, channel and notes see below, other tracks: no notes
The session starts with pattern 1:A2 and 2:A3, 120 BPM, synchronized pattern changes.
"""
import struct
import sys

from songmode import JMP_POS, NONE, mixer_file, session_image, song_file, step

OUT1, OUT2 = 0x20, 0x21
GATES = [(1, 5, 9, 13), (1, 3, 4, 11, 16), (2, 7, 15), (6, 8)]   # steps of pattern A1..A4
VELOCITY = 90


def channel(group, track):
    return 1 + 4 * group + track


def note(group, pattern, step):
    """a different note for each step, pattern and group"""
    return 24 + 48 * group + 16 * (pattern % 2) + step


CONFIG = b"""BPMx10_P 0 1200 0
BPM_Preset 0
LastPattern 1 1:A2
LastPattern 2 2:A3
LastPattern 3 3:A1
LastPattern 4 4:A1
SynchedPatternChange 1
StepsPerMeasure 15
StepsPerPattern 15
"""


def bank_file(group):
    trk_size = 88 + 128 + 16 * 64 + 8 * 32
    out = struct.pack("<10s20sHH", b"MBSEQV4_B", b"Test".ljust(20), len(GATES), 24 + 4 * trk_size)
    for p, gates in enumerate(GATES):
        name = "Cat%d Pattern%d-%d" % (group + 1, group + 1, p + 1)
        out += struct.pack("<20sBBBB", name.ljust(20).encode(), 4, 0, 0, 0)
        for t in range(4):
            cc = bytearray(128)
            cc[0x00:0x03] = bytes([1, 3, 4])   # parameter layers: note, velocity, length
            cc[0x40] = 1                       # mode: normal
            cc[0x46] = channel(group, t) - 1
            cc[0x47] = OUT1 if t != 1 else OUT2
            cc[0x4c] = 15                      # clock divider: 16th
            cc[0x4d] = 16 - 1                  # length
            cc[0x60] = 1                       # gate: trigger layer A
            par = bytearray(16 * 64)
            trg = bytearray(8 * 32)
            for step in range(1, 65):
                par[step - 1] = note(group, p, (step - 1) % 16 + 1)
                par[64 + step - 1] = VELOCITY + t
                par[128 + step - 1] = 71       # 75%
                if (step - 1) % 16 + 1 in gates and t < 2:
                    trg[(step - 1) // 8] |= 1 << ((step - 1) % 8)
            out += struct.pack("<80sBBBBHH", b"Track".ljust(80), 1, 1, 16, 8, 64, 32) + cc + par + trg
    return out


def sdcard(path, hwcfg, song_1=None):
    files = [("MBSEQ_B%d" % (g + 1), bank_file(g)) for g in range(4)]
    files += [("MBSEQ_S", song_file(song_1)), ("MBSEQ_M", mixer_file()), ("MBSEQ_G", b"# no grooves\n"), ("MBSEQ_C", CONFIG)]
    session_image(path, files, [("MBSEQ_HW", open(hwcfg, "rb").read())])


def events(path):
    """(number of the start, clocks since the start, status, data 1, data 2) of each note event"""
    start = clocks = status = 0
    data = []
    sysex = False
    for b in open(path, "rb").read():
        if b == 0xFA:
            start += 1
            clocks = 0
        elif b == 0xF8:
            clocks += 1
        elif b >= 0xF8:
            pass
        elif b == 0xF0:
            sysex = True
        elif b >= 0x80:
            sysex, status, data = False, b, []
        elif not sysex:
            data.append(b)
            if status & 0xE0 == 0x80 and len(data) == 2:
                yield start, clocks, status, data[0], data[1]
                data = []


def main(args):
    cmd = args[0]
    if cmd == "sdcard":
        sdcard(args[1], args[2])
    elif cmd == "songswitch":
        # action 1: play the patterns once
        sdcard(args[1], args[2], [step(1, 0, (0, 0, NONE, NONE)), step(1, 0, (1, 1, NONE, NONE)), step(JMP_POS, 0)])
    elif cmd == "notes":
        # the first clock is sent at the start, a step has 6 clocks. A note can be sent shortly
        # before or after the clock of its step
        print(" ".join("%d:%d:%d:%d" % ((clocks + 2) // 6 + 1, (status & 15) + 1, n, v)
                       for start, clocks, status, n, v in events(args[1])
                       if start == int(args[2]) and status & 0xF0 == 0x90 and v))
    elif cmd == "hanging":
        on = {}
        for _, _, status, n, v in events(args[1]):
            key = (status & 15, n)
            on[key] = on.get(key, 0) + (1 if status & 0xF0 == 0x90 and v else -1)
        print(sum(1 for v in on.values() if v != 0))
    elif cmd == "expected":
        group, track, first, last, pattern = (int(a) for a in args[1:6])
        gates = GATES[pattern - 1] + tuple(int(a) for a in args[6:])
        print(" ".join("%d:%d:%d:%d" % (s, channel(group - 1, track - 1),
                                        note(group - 1, pattern - 1, (s - 1) % 16 + 1), VELOCITY + track - 1)
                       for s in range(first, last + 1) if (s - 1) % 16 + 1 in gates))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
