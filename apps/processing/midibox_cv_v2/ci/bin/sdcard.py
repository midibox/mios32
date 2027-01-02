#!/usr/bin/env python3
# Creates the SD card image for the virtual tests of MIDIbox CV V2 (ci/tests/virtual/*.sh)
#
# Usage: ci/bin/sdcard.py <image> <number of bank files, 0..4> [cut=<bank>:<patches>] [<file> ...]
#
# The image contains MBCV_B1.V2.. with 128 patches each, which have the default content of the
# firmware (see src/mbcv_file_b.cpp), and the given files (e.g. MBCV_HW.CV2). Without bank
# files the firmware creates them after the start, this takes a long time in the emulation.
# Patch 1 and 2 of each bank differ: CV1 receives MIDI channel <bank>*2 + <patch> (1..8), all other
# channels 16. So a test can see which patch has been loaded.
# cut=3:120: MBCV_B3.V2 only contains 120 patches, as if the creation of the file had been interrupted
import os
import struct
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../../../bin"))
import mkfatimg

PATCHES, CHANNELS, PARAMETERS = 128, 8, 0x400
MIDI_CHANNEL = 0x010

# default values of a channel: NRPN number, values. All others are 0
DEFAULTS = {
    0x000: [1], 0x004: [1], 0x00c: [1], 0x010: [1], 0x013: [0x7f, 0x10], 0x023: [1], 0x030: [2, 0x80, 8, 8, 0x80],
    0x083: [1], 0x087: [1], 0x090: [0x1f, 5], 0x0a2: [0xf, 0x1c, 0x4b], 0x0a8: [0x80] * 2,
    0x0c0: [0x24] * 32, 0x0e0: [1] * 32,
    0x100: [0xc0, 0x40], 0x120: [0x80] * 5, 0x180: [0xc0, 0x40], 0x1a0: [0x80] * 5,
    0x200: [0xc0], 0x205: [0x30, 0x40, 0x20], 0x211: [1, 1], 0x220: [0x80] * 5,
    0x280: [0xc0], 0x283: [0x80, 0x20], 0x289: [9], 0x28b: [0xf], 0x291: [1, 1], 0x2a0: [0x80] * 5,
    0x2c0: [0x80, 0x90, 0xa0, 0xb0, 0xc0, 0xd0, 0xe0, 0xf0, 0xff, 0xef, 0xdf, 0xcf, 0xbf, 0xaf, 0x9f, 0x8f],
    0x2d1: [0x20], 0x2d3: [9], 0x2d5: [0xf, 8, 8, 1],
    0x300: [0xc0, 0x80, 0, 7, 0, 7], 0x310: [0xc0, 0x80, 0, 7, 0, 7],
    0x320: [0xc0, 0x80, 0, 7, 0, 7], 0x330: [0xc0, 0x80, 0, 7, 0, 7],
}


def channel(midi_channel):
    par = [0] * PARAMETERS
    for number, values in DEFAULTS.items():
        par[number:number + len(values)] = values
    par[MIDI_CHANNEL] = midi_channel
    return struct.pack("<%dH" % PARAMETERS, *par)


def patch(midi_channel):
    return b"BasicDefault Patch  " + bytes([CHANNELS, 0, 0, 0]) + channel(midi_channel) + channel(16) * (CHANNELS - 1)


def bank(number):
    data = b"MBCV2_B\0\0\0" + b"Default Bank        "
    default = patch(1)
    data += struct.pack("<HH", PATCHES, len(default))
    return data + patch(number * 2 + 1) + patch(number * 2 + 2) + default * (PATCHES - 2)


def main(image, num_banks, *names):
    files = {"MBCV_B%d.V2" % (i + 1): bank(i) for i in range(int(num_banks))}
    for name in names:
        if name.startswith("cut="):
            number, patches = map(int, name[4:].split(":"))
            files["MBCV_B%d.V2" % number] = bank(number - 1)[:34 + patches * len(patch(1))]
            continue
        with open(name, "rb") as f:
            files[os.path.basename(name)] = f.read()
    mkfatimg.mkfat16(image, 64)
    if files:
        mkfatimg.add_files(image, files)


if __name__ == "__main__":
    main(*sys.argv[1:])
