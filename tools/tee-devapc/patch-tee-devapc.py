#!/usr/bin/env python3
"""Open the SCP's DEVAPC domain on the video slaves, as MT8192 Chromebook
TF-A does (docs/video-chromebook.md, option A).

    patch-tee-devapc.py STOCK_TEE_A OUT            # Astro set (default, 5 entries)
    patch-tee-devapc.py STOCK_TEE_A OUT --chromebook # Chromebook set (4 entries)
    patch-tee-devapc.py STOCK_TEE_A OUT --all-video  # diagnostic: all VDEC/VENC
    patch-tee-devapc.py STOCK_TEE_A OUT --idx 84,85,87,88,94  # explicit set (84-96)

--all-video opens d3 on every VDECSYS (idx 84-91) and VENCSYS (92-96)
entry, to test whether the MT6873 needs more than the Chromebook set; it is
a diagnostic image, not the target configuration.

Input must be the stock Astro tee_a dump (sha256 pinned below). The vendor
BL31 ("atf" image in tee_a) carries the INFRA MM slave permission table as
a constant: 256 entries x [d0 d1 d2 d3] at atf+0x2b550. Chromebook TF-A
(plat/mediatek/mt8192/drivers/devapc/devapc.c, INFRA_AO_SYS1_Devices) sets
d3 = NO_PROTECTION on MM_S_S-200, -201, -203 (VDEC) and -302 (VENC); the
vendor table has FORBIDDEN (3) there. The MT6873 also needs MM_S_S-205
(idx 89; bisect 2026-11-26, docs/video-chromebook.md), so the default
("Astro set") opens those five. This sets those bytes to 0 and
rewrites the image's SHA-256 in cert2 to match (preloader image auth is off
on this unit: "img_auth_required = 0", "cert vfy(0 ms)"). Nothing else
changes; the script checks every assumption and the final diff.
Distribute this script, never the patched image.
"""
import hashlib
import sys

STOCK_SHA256 = "8989b4902e880f540f0536ef48fa63d79da86c23c88d4a84b7fe1cea8d18fa2d"
SIZE = 5242880                # tee_a partition size
ATF_HDR = 0x0                 # MTK image header "atf"
ATF = 0x200                   # atf image body
ATF_SIZE = 0x34000
CERT2 = 0x34ab0               # MTK image header "cert2" (body at +0x200)
CERT2_HASH = CERT2 + 0x3f3          # SHA-256 of the atf body (inside cert2)
TABLE = ATF + 0x2b550         # MM slave table, 256 x 4 bytes
CHROMEBOOK = {84: "MM_S_S-200", 85: "MM_S_S-201", 87: "MM_S_S-203", 94: "MM_S_S-302"}
ENTRIES = {**CHROMEBOOK, 89: "MM_S_S-205"}
ALL_VIDEO = {i: "MM_S_S-%d" % (200 + i - 84 if i <= 91 else 300 + i - 92) for i in range(84, 97)}


def fail(msg):
    sys.exit("refusing: " + msg)


def main():
    global ENTRIES
    src, out = sys.argv[1], sys.argv[2]
    if sys.argv[3:] == ["--chromebook"]:
        ENTRIES = CHROMEBOOK
    elif sys.argv[3:] == ["--all-video"]:
        ENTRIES = ALL_VIDEO
    elif len(sys.argv) == 5 and sys.argv[3] == "--idx":
        idx = sorted({int(x) for x in sys.argv[4].split(",")})
        if not idx or any(i not in ALL_VIDEO for i in idx):
            fail("--idx entries must be within 84-96")
        ENTRIES = {i: ALL_VIDEO[i] for i in idx}
    elif sys.argv[3:]:
        fail("unknown option %s" % sys.argv[3:])
    d = bytearray(open(src, "rb").read())
    if len(d) != SIZE:
        fail("size %d, want %d" % (len(d), SIZE))
    if hashlib.sha256(d).hexdigest() != STOCK_SHA256:
        fail("input is not the stock Astro tee_a")
    if d[ATF_HDR:ATF_HDR + 4] != bytes.fromhex("88168858") or d[ATF_HDR + 8:ATF_HDR + 11] != b"atf":
        fail("no 'atf' MTK image header at 0")
    if d[CERT2:CERT2 + 4] != bytes.fromhex("88168858") or d[CERT2 + 8:CERT2 + 13] != b"cert2":
        fail("no 'cert2' MTK image header at %#x" % CERT2)
    if d[CERT2_HASH:CERT2_HASH + 32] != hashlib.sha256(d[ATF:ATF + ATF_SIZE]).digest():
        fail("cert2 does not hold the atf SHA-256 where expected")
    if not d[TABLE - 16:TABLE].rstrip(b"\0").endswith(b"vio_handler"):
        fail("table not preceded by 'vio_handler'")
    if not d[TABLE + 256 * 4:].startswith(b"set_module_apc"):
        fail("table not followed by 'set_module_apc'")
    if any(b > 3 for b in d[TABLE:TABLE + 256 * 4]):
        fail("table contains a value other than 0-3")
    ENTRIES = dict(sorted(ENTRIES.items()))
    for i, name in ENTRIES.items():
        e = d[TABLE + 4 * i:TABLE + 4 * i + 4]
        if e[0] != 0 or e[3] != 3:
            fail("%s (idx %d) is %s, want d0=0 d3=3" % (name, i, e.hex(" ")))
    orig = bytes(d)
    for i in ENTRIES:
        d[TABLE + 4 * i + 3] = 0
    d[CERT2_HASH:CERT2_HASH + 32] = hashlib.sha256(d[ATF:ATF + ATF_SIZE]).digest()
    changed = [o for o in range(SIZE) if d[o] != orig[o]]
    allowed = {TABLE + 4 * i + 3 for i in ENTRIES} | set(range(CERT2_HASH, CERT2_HASH + 32))
    if not changed or not set(changed) <= allowed:
        fail("unexpected diff %s" % [hex(o) for o in changed if o not in allowed])
    open(out, "wb").write(d)
    for i, name in ENTRIES.items():
        o = TABLE + 4 * i
        print("%-11s idx %3d @%#07x: %s -> %s" % (name, i, o, orig[o:o + 4].hex(" "), d[o:o + 4].hex(" ")))
    print("cert2 atf sha256 @%#x: %s -> %s" % (CERT2_HASH, orig[CERT2_HASH:CERT2_HASH + 32].hex(),
                                              d[CERT2_HASH:CERT2_HASH + 32].hex()))
    print("bytes changed: %d (%d table + %d hash)" % (len(changed), len(ENTRIES), len(changed) - len(ENTRIES)))
    print("out sha256:", hashlib.sha256(d).hexdigest())


if __name__ == "__main__":
    main()
