#!/usr/bin/env python3
"""compare.py SAMPLE [names...]: per-frame Mali counters, ARM (Android hwcsample) vs PanVK
(Linux pfcnt), same counter names (g57-counters.csv), both at 748 MHz.

ARM: ~/Build/aref/android/hwc-{arm1|dwl}-SAMPLE.{csv,res} (dwl for the five samples
whose Android build was corrected), 12 s window. PanVK: data/linux-pfcnt/pf-lin1-SAMPLE.csv
(+ vks-pf-lin1-SAMPLE.txt for the fps), window from the file header. Values per frame;
the last column is PanVK / ARM.
"""
import csv, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data", "linux-pfcnt")
TAG = os.environ.get("PFTAG", "lin1")  # PFTAG=wk: the 2026-12-05 night run (weak kill)
ANDROID = os.path.expanduser("~/Build/aref/android")
DWL = {"ssao", "shadowmappingcascade", "instancing", "computeparticles", "indirectdraw"}
DEFAULT = ["GPU active cycles", "Fragment queue active cycles", "Non-fragment queue active cycles",
           "Fragment active cycles", "Execution core active cycles", "Fragment threads",
           "Fragment primitives loaded", "Arithmetic FMA pipe instructions",
           "Arithmetic CVT pipe instructions", "Arithmetic SFU pipe instructions",
           "Texture filtering cycles", "Load/store unit read beats from L2 cache",
           "Load/store unit write beats to L2 memory system", "Varying unit issue cycles",
           "Output external read beats", "Output external write beats",
           "Tiler active cycles", "Early ZS tested quads", "Early ZS killed quads",
           "Late ZS tested quads", "Late ZS killed quads", "Fragment warps",
           "Non-fragment warps", "Tile buffer write beats", "Pixels"]


def g57_map():
    m = {}
    with open(os.path.join(HERE, "g57-counters.csv")) as f:
        for r in csv.DictReader(f):
            m[(r["block"], int(r["counter"]))] = r["name"]
    return m


def panvk(sample):
    m = g57_map()
    path = os.path.join(DATA, f"pf-{TAG}-{sample}.csv")
    secs = float(re.search(r"seconds=([0-9.]+)", open(path).readline()).group(1))
    vals = {}
    with open(path) as f:
        next(f)
        for r in csv.DictReader(f):
            name = m.get((r["block"], int(r["counter"])))
            if name:
                vals[name] = vals.get(name, 0) + int(r["sum"])
    fps = float(open(os.path.join(DATA, f"vks-pf-{TAG}-{sample}.txt")).read().splitlines()[1].split(",")[4])
    return {k: v / (fps * secs) for k, v in vals.items()}, fps


def arm(sample):
    tag = "dwl" if sample in DWL else "arm1"
    rows = {r["name"]: r for r in csv.DictReader(open(f"{ANDROID}/hwc-{tag}-{sample}.csv"))}
    fps = float(open(f"{ANDROID}/hwc-{tag}-{sample}.res").read().splitlines()[1].split(",")[4])
    return {k: float(r["sum"]) / (fps * 12) for k, r in rows.items()}, fps


def main():
    s = sys.argv[1]
    names = sys.argv[2:] or DEFAULT
    p, pf = panvk(s)
    a, af = arm(s)
    print(f"### {s}: ARM {af:.1f} fps, PanVK {pf:.1f} fps (per frame)\n")
    print("| counter | ARM | PanVK | PanVK/ARM |\n|---|---|---|---|")
    for n in names:
        av, pv = a.get(n), p.get(n)
        r = f"{pv / av:.2f}" if av and pv is not None else "-"
        fmt = lambda v: "-" if v is None else (f"{v / 1e6:.2f} M" if v >= 1e5 else f"{v:.0f}")
        print(f"| {n} | {fmt(av)} | {fmt(pv)} | {r} |")


if __name__ == "__main__":
    main()
