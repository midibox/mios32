#!/usr/bin/env python3
"""Helper of ci/tests/virtual/songmode.sh: songs, SD card image, Renode
commands and the comparison of the results.

  songmode.py list                                scenario names
  songmode.py sdcard <image> [all]                FAT16 image with pattern banks and songs;
                                                  all: also mixer maps and grooves, so that the
                                                  session is complete (can be loaded and copied)
  songmode.py commands <scenario> <symbols>       monitor commands (stdout)
  songmode.py check <scenario> <symbols> <log>    compares the states, exit code 1 on differences

<symbols>: file with the lines "<name> <address or offset>".
"""
import os
import struct
import sys

sys.path.insert(0, os.path.join(os.environ["MIOS32_PATH"], "bin"))
from mkfatimg import mkfat16  # noqa: E402

# song actions, see seq_song_action_t in core/seq_song.h (Loop1..Loop16 = 1..16)
END, JMP_POS, JMP_SONG, MUTES, GUIDE, UNMUTE = 0, 17, 18, 21, 22, 23
NONE = 0x80  # pattern isn't changed

# steps of the 4 tracks per pattern, the same for all groups except for the
# rotation: track t of group g uses LENGTHS[pattern][(t+g) % 4]
LENGTHS = [[16, 8, 4, 16], [12, 16, 5, 8], [32, 24, 16, 7], [8, 20, 16, 12],
           # A5..A8: the track lengths don't change. Used by the songs without guide track
           # and RATOPC: there the tracks run freely, and if a pattern change also changes
           # the length of a track, its step depends on everything that was played before
           [16, 8, 12, 16], [16, 8, 12, 16], [16, 8, 12, 16], [32, 8, 12, 16]]


def step(action, value=0, patterns=(NONE,) * 4, banks=(0, 1, 2, 3)):
    b = banks
    return struct.pack("<BBBBBBBB", action, value, *patterns, b[0] | b[1] << 4, b[2] | b[3] << 4)


SONG_MEASURES = [step(MUTES, 0, (1, 2, 4, 8)), step(2, 0, (4, 4, 5, 6)), step(3, 0, (5, 5, 6, NONE)),
                 step(UNMUTE), step(1, 0, (6, NONE, NONE, 4)), step(JMP_POS, 2)]
SONG_RATOPC = [step(2, 0, (1, 2, 3, 1)), step(1, 0, (2, NONE, 1, NONE)), step(2, 0, (2, 3, NONE, 0), (1, 1, 2, 3)),
               step(JMP_POS, 1)]  # G1: same pattern number from another bank
SONG_GUIDE = [step(GUIDE, 1), step(2, 0, (1, 2, 3, 0)), step(1, 0, (2, 0, NONE, NONE)),
              step(GUIDE, 6), step(2, 0, (0, 3, NONE, 1)), step(1, 0, (NONE, 1, 0, 0)),
              step(JMP_POS, 2)]
SONG_GUIDE_SWITCH = [step(1, 0, (4, 4, 4, 4)), step(GUIDE, 1), step(2, 0, (7, 5, 5, 5)), step(GUIDE, 0),
                     step(2, 0, (4, 4, 4, 4)), step(END)]
SONG_LONG_MEASURE = [step(2, 0, (4, 4, 5, 6)), step(1, 0, (5, 4, 4, 4)), step(END)]
SONG_JUMP = [step(2, 0, (4, 4, 5, 6)), step(1, 0, (5, 4, 4, 4)), step(JMP_SONG, 7)]
# this song is stored with guide track 6 (12 steps)
SONG_JUMP_TARGET = [step(1, 0, (6, 5, 5, 5)), step(2, 0, (4, 4, NONE, NONE)), step(JMP_POS, 0)]

# name: song number, RATOPC, steps per measure, positions which are compared with playback,
#       repeated positions: (position, same state as position)
SCENARIOS = {
    "measures": (0, 0, 16, [15, 16, 31, 32, 79, 80, 95, 101],
                 [(192 * 60 + 101, 101), (192 + 95, 95)]),
    "ratopc": (1, 1, 16, [5, 27, 32, 39, 47, 48, 70, 80, 90], [(48 * 300 + 90, 90)]),
    "guide": (2, 0, 16, [1, 11, 12, 23, 24, 55, 56, 75, 79, 95, 96, 107], []),
    "guideswitch": (3, 0, 16, [15, 16, 31, 32, 50, 64, 80, 96, 101], []),
    "longmeasure": (4, 0, 32, [15, 16, 47, 48, 60, 79, 80, 100], []),
    "songjump": (5, 0, 16, [32, 47, 48, 60, 64, 81, 95, 96, 100], [(60 + 36 * 100, 60)]),
}
SONGS = [SONG_MEASURES, SONG_RATOPC, SONG_GUIDE, SONG_GUIDE_SWITCH, SONG_LONG_MEASURE, SONG_JUMP, [], SONG_JUMP_TARGET]
GUIDE_TRACKS = {7: 6}  # stored in the song file

# RATOPC: positions where the song steps restart the tracks of G1..G4. The track steps are
# calculated from this table and the pattern lengths instead of taking them from playback:
# there the tracks are restarted one step late if the ticks of the next step are generated
# before the pattern has been loaded (depends on the task timing)
RESTARTS = {"ratopc": [(0, (1, 1, 1, 1)), (32, (1, 0, 1, 0)), (48, (1, 1, 0, 1)), (80, (1, 0, 1, 0))]}

# expected values in playback: (first position, state, value)
EXPECTED = {"songjump": (48, "seq_song_guide_track", "06")}

STATE = [("song_num", 1), ("song_pos", 1), ("song_loop_ctr", 1), ("song_loop_ctr_max", 1), ("song_finished", 1),
         ("seq_song_guide_track", 1), ("seq_core_trk_muted", 2), ("ref_step", 2), ("ref_step_song", 2),
         ("seq_pattern", 8)] + [("trk%d" % (t + 1), 1) for t in range(16)]


def song_bytes(song, steps=None):
    steps = list(steps or SONGS[song])
    return b"".join(steps + [step(END)] * (128 - len(steps)))


def bank_file(group):
    trk_size = 88 + 128 + 16 * 64 + 8 * 32
    out = struct.pack("<10s20sHH", b"MBSEQV4_B", b"Test".ljust(20), len(LENGTHS), 24 + 4 * trk_size)
    for lengths in LENGTHS:
        out += struct.pack("<20sBBBB", b"Test".ljust(20), 4, 0, 0, 0)
        for t in range(4):
            cc = bytearray(128)
            cc[0x4c] = 15  # clock divider: 16th
            cc[0x4d] = lengths[(t + group) % 4] - 1
            out += struct.pack("<80sBBBBHH", b"Track".ljust(80), 1, 1, 16, 8, 64, 32) + cc
            out += bytes(16 * 64 + 8 * 32)
    return out


def song_file(song_1=None):
    """song_1: steps of the first song, if it should be replaced"""
    out = struct.pack("<10s20sHH", b"MBSEQV4_S", b"Test".ljust(20), len(SONGS), 20 + 128 * 8)
    for n in range(len(SONGS)):
        out += b"Song".ljust(19) + bytes([GUIDE_TRACKS.get(n, 0)]) + song_bytes(n, song_1 if n == 0 else None)
    return out


def mixer_file():
    maps = 8
    out = struct.pack("<10s20sHH", b"MBSEQV4_M", b"Test".ljust(20), maps, 22 + 16 * 16)
    return out + (b"Mixer".ljust(20) + bytes([16, 16]) + bytes(16 * 16)) * maps


def sdcard(path, complete=False):
    files = [("MBSEQ_B%d" % (g + 1), bank_file(g)) for g in range(4)] + [("MBSEQ_S", song_file())]
    if complete:
        files += [("MBSEQ_M", mixer_file()), ("MBSEQ_G", b"# no grooves\n")]
    session_image(path, files)


def session_image(path, files, root_files=()):
    """image with the session DEFAULT (files) and root_files: (name without .V4, content)"""
    mkfat16(path, 64)
    with open(path, "r+b") as f:
        spc, reserved, fats, root_entries = struct.unpack_from("<BHBH", f.read(512), 13)
        f.seek(22)
        fat_sectors = struct.unpack("<H", f.read(2))[0]
        root = (reserved + fats * fat_sectors) * 512
        data = root + root_entries * 32
        size = spc * 512
        fat = [0xFFF8, 0xFFFF]

        def store(content):
            first = len(fat)
            num = max(1, -(-len(content) // size))
            fat.extend(range(first + 1, first + num))
            fat.append(0xFFFF)
            f.seek(data + (first - 2) * size)
            f.write(content.ljust(num * size, b"\0"))
            return first

        def entry(name, ext, attr, cluster, length):
            return struct.pack("<8s3sB8xHHHHI", name.ljust(8).encode(), ext.ljust(3).encode(), attr, 0, 0, 0x21, cluster, length)

        v4_files = lambda l: b"".join(entry(name, "V4", 0x20, store(content), len(content)) for name, content in l)
        root_entries_v4 = v4_files(root_files)
        entries = v4_files(files)
        # the clusters of both directories are known in advance
        session = len(fat)
        dots = lambda own, parent: entry(".", "", 0x10, own, 0) + entry("..", "", 0x10, parent, 0)
        store(dots(session, session + 1) + entries)
        store(dots(session + 1, 0) + entry("DEFAULT", "", 0x10, session, 0))
        f.seek(root)
        f.write(entry("SESSIONS", "", 0x10, session + 1, 0) + root_entries_v4)
        for i in range(fats):
            f.seek((reserved + i * fat_sectors) * 512)
            f.write(struct.pack("<%dH" % len(fat), *fat))


def symbols(path):
    with open(path) as f:
        sym = {name: int(value, 0) for name, value in (line.split() for line in f)}
    sym["ref_step"] = sym["seq_core_state"]
    sym["ref_step_song"] = sym["seq_core_state"] + 4
    for t in range(16):
        sym["trk%d" % (t + 1)] = sym["seq_core_trk"] + t * sym["trk_size"] + sym["trk_step"]
    return sym


def commands(name, sym):
    song, ratopc, measure, positions, repeated = SCENARIOS[name]
    out = []

    def write(addr, value):
        out.append("sysbus WriteByte 0x%08x %d" % (addr, value))

    def send(*values):
        out.extend("sysbus.usart2 WriteChar 0x%02x" % v for v in values)

    def wait_ms(ms):
        out.append('emulation RunFor "00:00:%06.3f"' % (ms / 1000))

    def init():  # the state before the start isn't changed by the song played before
        content = song_bytes(song)
        for i in range(0, 8 * 8, 4):
            out.append("sysbus WriteDoubleWord 0x%08x 0x%08x" % (sym["seq_song_steps"] + i, struct.unpack_from("<I", content, i)[0]))
        write(sym["song_num"], song)
        write(sym["seq_song_guide_track"], 0)
        write(sym["seq_core_trk_muted"], 0)
        write(sym["seq_core_trk_muted"] + 1, 0)

    def dump(mode, pos):
        wait_ms(60)  # finish pattern changes; without clocks not more than 16 ticks are played
        for state, size in STATE:
            out.append('echo "%s_%d_%s"' % (mode, pos, state))
            out.append("sysbus ReadBytes 0x%08x %d" % (sym[state], size))

    wait_ms(4000)  # boot, SD card mounted
    write(sym["song_active"], 1)
    write(sym["seq_core_steps_per_measure"], measure - 1)
    write(sym["seq_core_options"] + 1, ratopc << 3)  # seq_core_options_t: bit 11
    send(0xFC)
    wait_ms(50)

    # reference: play the song from the beginning
    init()
    send(0xFA)
    clock = 0
    for pos in positions:
        while clock <= pos * 6:
            wait_ms(20)  # 125 BPM
            send(0xF8)
            clock += 1
        dump("PLAY", pos)
    send(0xFC)
    wait_ms(50)

    # song position + Continue + clock, not in ascending order
    for pos in positions[1::2] + positions[0::2] + [p for p, _ in repeated]:
        init()
        send(0xF2, pos & 0x7F, pos >> 7, 0xFB, 0xF8)
        wait_ms(50)
        dump("SONGPOS", pos)
        send(0xFC)
        wait_ms(20)
    return "\n".join(out)


def expected_track_step(name, pos, track, patterns):
    """patterns: seq_pattern[] in playback, 2 bytes per group (pattern number, bank in bit 2..4)"""
    group = track // 4
    raw = [int(b, 16) for b in patterns.split()]
    length = LENGTHS[raw[2 * group]][(track + ((raw[2 * group + 1] >> 2) & 7)) % 4]
    start = max(p for p, groups in RESTARTS[name] if p <= pos and groups[group])
    return "%02X" % ((pos - start) % length)


def check(name, sym, log):
    _, _, _, positions, repeated = SCENARIOS[name]
    results = {}
    marker = None
    with open(log) as f:
        for line in f:
            line = line.strip()
            if line.startswith(("PLAY_", "SONGPOS_")):
                marker = line
                results[marker] = ""
            elif marker:
                results[marker] += " ".join(line.strip("[],").replace(",", " ").split()).replace("0x", "") + " "
                if line.endswith("]"):
                    marker = None
    failed = 0
    compared = [(pos, pos) for pos in positions] + repeated
    for pos, ref in compared:
        diff = []
        for state, _ in STATE:
            play = results.get("PLAY_%d_%s" % (ref, state), "").strip()
            if name in RESTARTS and state.startswith("trk") and play:
                patterns = results["PLAY_%d_seq_pattern" % ref]
                play = expected_track_step(name, ref, int(state[3:]) - 1, patterns)
            songpos = results.get("SONGPOS_%d_%s" % (pos, state), "").strip()
            if not play or play != songpos:
                diff.append("%s %s instead of %s" % (state, songpos or "none", play or "none"))
        if diff:
            failed += 1
            print("  FAILED  %s: song position %d differs from playback: %s" % (name, pos, "; ".join(diff)))
    if name in EXPECTED:
        first, state, value = EXPECTED[name]
        for pos in [p for p in positions if p >= first]:
            play = results.get("PLAY_%d_%s" % (pos, state), "").strip()
            if play != value:
                failed += 1
                print("  FAILED  %s: %s is %s in playback at position %d, expected %s" % (name, state, play or "none", pos, value))
    if not failed:
        # the scenario is only useful if the song step changes
        steps = {results["PLAY_%d_song_pos" % p] + results["PLAY_%d_song_num" % p] for p in positions}
        if len(steps) < 2:
            failed = 1
            print("  FAILED  %s: only one song step was played" % name)
        else:
            print("  ok      %s: same state as in playback at %d song positions (%d song steps)" % (name, len(compared), len(steps)))
    return 1 if failed else 0


if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "list":
        print(" ".join(SCENARIOS))
    elif mode == "sdcard":
        sdcard(sys.argv[2], sys.argv[3:] == ["all"])
    elif mode == "commands":
        print(commands(sys.argv[2], symbols(sys.argv[3])))
    elif mode == "check":
        sys.exit(check(sys.argv[2], symbols(sys.argv[3]), sys.argv[4]))
