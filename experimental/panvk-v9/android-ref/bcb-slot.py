#!/usr/bin/env python3
"""bcb-slot.py MISC [--set a|b -o OUT]: show or change the active A/B slot in an
image of the Astro's `misc` partition.

The AOSP `bootloader_control` record (32 bytes, magic "BCAB", CRC32 over the first
28) sits at misc+0x800 (docs/p0-findings.md, "A/B slot metadata"). Each slot byte:
bits 0-3 priority, 4-6 tries_remaining, 7 successful_boot. `--set X` gives slot X
priority 15 and the other slot 14, both successful with 1 try left (the values
found on the device on 2026-11-25 and 2026-12-05) and recomputes the CRC.
slot_suffix is left as found (LK keeps it empty).
Only the 32-byte record changes; the rest of the image is copied unchanged.
Never writes the input file; OUT must not exist.
"""
import argparse, os, struct, sys, zlib

OFF = 0x800
MAGIC = 0x42414342  # "BCAB" little-endian


def show(rec):
    suffix, magic, version, b9 = rec[0:4], *struct.unpack_from("<IBB", rec, 4)
    crc = struct.unpack_from("<I", rec, 28)[0]
    ok = crc == zlib.crc32(rec[:28]) & 0xFFFFFFFF
    print(f"magic {magic:#x} ({'ok' if magic == MAGIC else 'BAD'}) version {version} "
          f"nb_slot {b9 & 7} suffix {suffix.rstrip(bytes(1))!r} crc {'ok' if ok else 'BAD'}")
    for i, name in enumerate("ab"):
        s = rec[12 + 2 * i]
        print(f"  slot {name}: {s:#04x} priority {s & 15} tries {(s >> 4) & 7} "
              f"successful {s >> 7}")
    return magic == MAGIC and ok


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("misc")
    ap.add_argument("--set", choices="ab")
    ap.add_argument("-o", "--out")
    a = ap.parse_args()
    data = bytearray(open(a.misc, "rb").read())
    if len(data) < OFF + 32:
        sys.exit("image too small")
    print(f"{a.misc}: {len(data)} bytes")
    if not show(bytes(data[OFF:OFF + 32])):
        sys.exit("record not valid: refusing to change it")
    if not a.set:
        return
    if not a.out or os.path.exists(a.out):
        sys.exit("--set needs -o OUT (a new file)")
    rec = bytearray(data[OFF:OFF + 32])
    win = "ab".index(a.set)
    rec[12 + 2 * win] = 0x9F       # priority 15, 1 try, successful
    rec[12 + 2 * (1 - win)] = 0x9E  # priority 14, 1 try, successful
    struct.pack_into("<I", rec, 28, zlib.crc32(bytes(rec[:28])) & 0xFFFFFFFF)
    data[OFF:OFF + 32] = rec
    with open(a.out, "xb") as f:
        f.write(data)
    print(f"-> {a.out}")
    show(bytes(rec))


if __name__ == "__main__":
    main()
