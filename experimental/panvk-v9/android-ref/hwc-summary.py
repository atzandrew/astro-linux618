#!/usr/bin/env python3
"""hwc-summary.py DIR TAG [PREFIX WINDOW_S]: per-frame Mali counter summary.

PREFIX hwc (default, android-hwc.sh: DIR/hwc-TAG-<sample>.csv + .res, 12 s window)
or khr (android-khr.sh: DIR/khr-TAG-<sample>.csv + .log, 10 s window). FPS comes
from the Sascha result (.res) or the Vulkan-Samples "averaged N fps" log line; frames
in the window are estimated as fps * window. Counts are per frame; percentages are
window means.
"""
import csv, os, re, sys
COUNTS = [  # (label, counter name, scale)
    ("GPU act Mcy", "GPU active cycles", 1e-6),
    ("frag act Mcy", "Fragment active cycles", 1e-6),
    ("nonfrag act Mcy", "Non-fragment active cycles", 1e-6),
    ("tiler act Mcy", "Tiler active cycles", 1e-6),
    ("ext rd MB", "Output external read bytes", 1e-6),
    ("ext wr MB", "Output external write bytes", 1e-6),
    ("Mpix", "Pixels", 1e-6),
    ("frag thr M", "Fragment threads", 1e-6),
    ("nonfrag thr M", "Non-fragment threads", 1e-6),
    ("tris k", "Triangle primitives", 1e-3),
    ("tex samples M", "Texture samples", 1e-6),
]
PCTS = [
    ("TE kill %", "Unchanged tile kill percentage"),
    ("early ZS kill %", "Early ZS killed quad percentage"),
    ("full warp %", "Full warp percentage"),
    ("exec util %", "Execution core utilization"),
]


def load(path):
    with open(path) as f:
        return {r["name"]: r for r in csv.DictReader(f)}


def main():
    d, tag = sys.argv[1], sys.argv[2]
    prefix = sys.argv[3] if len(sys.argv) > 3 else "hwc"
    window = float(sys.argv[4]) if len(sys.argv) > 4 else (12.0 if prefix == "hwc" else 10.0)
    samples = sorted(f[len(f"{prefix}-{tag}-"):-4] for f in os.listdir(d)
                     if f.startswith(f"{prefix}-{tag}-") and f.endswith(".csv"))
    cols = [c[0] for c in COUNTS] + [p[0] for p in PCTS]
    print("| sample | fps | " + " | ".join(cols) + " |")
    print("|---" * (len(cols) + 2) + "|")
    for s in samples:
        rows = load(os.path.join(d, f"{prefix}-{tag}-{s}.csv"))
        fps = 0.0
        try:
            if prefix == "hwc":
                fps = float(open(os.path.join(d, f"hwc-{tag}-{s}.res")).read().splitlines()[1].split(",")[4])
            else:
                m = re.search(r"averaged ([0-9.]+) fps", open(os.path.join(d, f"khr-{tag}-{s}.log")).read())
                fps = float(m.group(1)) if m else 0.0
        except Exception:
            pass
        frames = fps * window if fps else 0
        vals = []
        for _, name, scale in COUNTS:
            r = rows.get(name)
            vals.append(f"{float(r['sum']) * scale / frames:.2f}" if r and frames else "-")
        for _, name in PCTS:
            r = rows.get(name)
            vals.append(f"{float(r['mean']):.1f}" if r else "-")
        print(f"| {s} | {fps:.1f} | " + " | ".join(vals) + " |")


if __name__ == "__main__":
    main()
