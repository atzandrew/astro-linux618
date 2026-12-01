#!/usr/bin/env python3
"""pmiss.py PROFILE.json [N] — Gecko marker timeline around missed frames:
content RefreshDriverTick intervals > 25 ms; for the first N misses print
vsync/tick/paint/scene/render/composite markers from 45 ms before the late
tick to the late tick."""
import json, sys
p = json.load(open(sys.argv[1])); N = int(sys.argv[2]) if len(sys.argv) > 2 else 5
KEEP = {"VsyncTimestamp", "CompositeToTarget", "RefreshDriverTick", "Composite #1", "SceneBuilding",
        "BuildFrame", "Render reason VSYNC", "ViewManagerFlush", "requestAnimationFrame callbacks",
        "Paint", "PaintThread", "Rasterize", "SetDisplayList", "EmptyTransaction", "Styles", "Reflow (interruptible)",
        "Reflow", "DisplayList", "ContentFullPaint", "WR Wait", "CanvasTranslator", "Image Paint", "DOMEvent", "GC Major", "GCMinor", "CC"}
ev = []; ticks = []
def walk(q):
    yield q
    for c in q.get("processes", []): yield from walk(c)
for proc in walk(p):
    off = proc["meta"]["startTime"] - p["meta"]["startTime"]; pt = proc["meta"].get("processType")
    for th in proc["threads"]:
        st = th["stringTable"]; m = th["markers"]; s = m["schema"]
        for r in m["data"]:
            n = st[r[s["name"]]]; ph = r[s["phase"]]
            a, b = r[s["startTime"]], r[s["endTime"]]
            if ph == 3: t, d, tag = b, None, "end"
            elif ph == 2: t, d, tag = a, None, "start"
            elif ph == 1: t, d, tag = a, b - a, ""
            else: t, d, tag = a, None, ""
            if t is None: continue
            t += off
            who = ("content " if pt == 2 else "") + th["name"][:16]
            if who == "GeckoMain" or n in ("DOMEvent", "Image Paint"): pass
            elif n in KEEP or n.startswith("Render reason") or "Paint" in n or n.startswith("GC") or n.startswith("CC"):
                ev.append((t, d, tag, who, n))
            if n == "RefreshDriverTick" and pt == 2 and ph in (0, 1, 2): ticks.append(t)
ev.sort(key=lambda e: e[0]); ticks.sort()
iv = [(b - a, a, b) for a, b in zip(ticks, ticks[1:])]
t_start = ticks[0] + 4000 if ticks else 0
miss = [x for x in iv if x[0] > 25 and x[1] > t_start]
print(f"content ticks {len(ticks)}, intervals > 25 ms: {len(miss)}")
for k, (dt, a, b) in enumerate(miss[:N]):
    print(f"\n=== miss {k}: tick gap {dt:.1f} ms (late tick at {b:.1f})")
    for t, d, tag, who, n in ev:
        if a - 30 <= t <= b + 1:
            print(f"{t - b:8.2f}  {('%.2f' % d) if d is not None else '':>6} {tag:5} {who:24} {n}")
