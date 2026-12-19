#!/usr/bin/env python3
###############################################################################
# mkfatimg.py: creates an empty, FAT16 formatted SD card image, e.g. for the
# virtual prototype tests (bin/renode_lib.sh)
#
# Usage:
#    bin/mkfatimg.py <image> [<size in MB, 32..1024, default 64>]
#
# The image has no partition table (like a "super floppy"), which FatFs
# accepts. The file is sparse: it only needs disk space for written sectors.
#
# Runs with Python 3 (macOS, Linux, Windows), no extra modules.
###############################################################################

import struct
import sys


def mkfat16(path, size_mb=64):
    if not 32 <= size_mb <= 1024:
        raise ValueError("size must be 32..1024 MB")
    sector = 512
    total = size_mb * 1024 * 1024 // sector
    spc = 4 if size_mb <= 128 else 16 if size_mb <= 512 else 32   # sectors per cluster
    reserved = 1
    fats = 2
    root_entries = 512
    root_sectors = root_entries * 32 // sector
    # FAT size: iterate, since it depends on the number of clusters
    fat_sectors = 1
    while True:
        clusters = (total - reserved - fats * fat_sectors - root_sectors) // spc
        need = ((clusters + 2) * 2 + sector - 1) // sector
        if need <= fat_sectors:
            break
        fat_sectors = need
    if not 4085 <= clusters < 65525:
        raise ValueError("no FAT16 geometry for this size")

    boot = bytearray(sector)
    boot[0:3] = b"\xEB\x3C\x90"
    boot[3:11] = b"MIOS32  "
    struct.pack_into("<HBHBHHBHHHII", boot, 11,
                     sector, spc, reserved, fats, root_entries,
                     0,            # total sectors (16 bit): 0, see the 32 bit field
                     0xF8,         # media: fixed disk
                     fat_sectors,
                     63, 255,      # sectors per track, heads
                     0,            # hidden sectors (no partition table)
                     total)
    struct.pack_into("<BBBI", boot, 36, 0x80, 0, 0x29, 0x4D696F73)
    boot[43:54] = b"MIOS32     "
    boot[54:62] = b"FAT16   "
    boot[510:512] = b"\x55\xAA"

    fat = bytearray(sector)
    fat[0:4] = b"\xF8\xFF\xFF\xFF"   # media byte and end of chain of the reserved clusters

    with open(path, "wb") as f:
        f.truncate(total * sector)
        f.write(boot)
        for i in range(fats):
            f.seek((reserved + i * fat_sectors) * sector)
            f.write(fat)


def main():
    if len(sys.argv) not in (2, 3):
        print("Usage: bin/mkfatimg.py <image> [<size in MB, 32..1024, default 64>]")
        return 1
    mkfat16(sys.argv[1], int(sys.argv[2]) if len(sys.argv) == 3 else 64)
    return 0


if __name__ == "__main__":
    sys.exit(main())
