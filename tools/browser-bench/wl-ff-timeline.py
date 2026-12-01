#!/usr/bin/env python3
"""wl-ff-timeline.py DIR TAG [SURFACE] [LO_MS SPAN_MS]
KWin perf log (kwinperf-TAG.csv) + Firefox WAYLAND_DEBUG (wl-TAG.txt) on
the monotonic clock (marks-TAG). Prints a timeline and per-frame stats:
callback 'time' arg vs receipt, receipt -> buffer commit, commit -> the
KWin render that picked it up, and that frame's flip."""
import csv, re, sys, os, bisect, statistics as S
d, tag = sys.argv[1], sys.argv[2]; surf = sys.argv[3] if len(sys.argv) > 3 else None
m = {l.split()[0]: (int(l.split()[1]), int(l.split()[2])) for l in open(f"{d}/marks-{tag}")}
mono, real = m["menu_start"]; off = mono / 1e6 - real / 1e6
rus = real // 1000; base = (rus - (rus % 2**32)) / 1000
cbs = {}; ev = []
for l in open(f"{d}/wl-{tag}.txt"):
    g = re.match(r"\[ *(\d+)\.(\d+)\] (?:\{[^}]*\})?\s*(->)?\s*(.+)", l)
    if not g: continue
    t = base + int(g[1]) + int(g[2]) / 1000 + off; s = g[4]
    f = re.match(r"wl_surface#(\d+)\.frame\(new id wl_callback#(\d+)\)", s)
    if f and (surf is None or f[1] == surf): cbs[f[2]] = f[1]
    a = re.match(r"wl_surface#(\d+)\.(attach|commit)", s)
    if a and (surf is None or a[1] == surf): ev.append((t, "FF", a[2]))
    c = re.match(r"wl_callback#(\d+)\.done\((\d+)\)", s)
    if c and c[1] in cbs: ev.append((t, "FF", f"done time={c[2]}"))
rows = [[int(x) for x in r] for r in list(csv.reader(open(f"{d}/kwinperf-{tag}.csv")))[1:]]
for r in rows:
    if r[2]: ev.append((r[2] / 1e6, "KW", f"render start (end +{(r[3]-r[2])/1e6:.1f}) target {r[0]/1e6:.1f}"))
    ev.append((r[1] / 1e6, "KW", "FLIP"))
ev.sort()
a, b = m["menu_start"][0] / 1e6, m["menu_end"][0] / 1e6
lo = a + float(sys.argv[4]) if len(sys.argv) > 4 else a; hi = lo + float(sys.argv[5]) if len(sys.argv) > 5 else b
if len(sys.argv) > 4:
    for t, w, s in ev:
        if lo <= t <= hi: print(f"{t - lo:9.2f} {w} {s}")
# stats over the run
flips = sorted(r[1] / 1e6 for r in rows if a <= r[1] / 1e6 <= b)
rstart = sorted(r[2] / 1e6 for r in rows if r[2] and a <= r[2] / 1e6 <= b)
done = [(t, int(s.split("=")[1])) for t, w, s in ev if w == "FF" and s.startswith("done") and a <= t <= b]
att = [t for t, w, s in ev if w == "FF" and s == "attach" and a <= t <= b]
q = lambda x: f"n={len(x)} p10 {sorted(x)[len(x)//10]:.1f} p50 {S.median(x):.1f} p90 {sorted(x)[9*len(x)//10]:.1f} max {max(x):.1f}"
print("KWin flip intervals ", q([y - x for x, y in zip(flips, flips[1:])]))
print("FF callback: receipt - time arg (ms)", q([t - (tt if abs(t - tt) < 1e5 else t) for t, tt in done]))
print("FF callback: receipt - previous KWin render start", q([t - rstart[bisect.bisect_right(rstart, t) - 1] for t, _ in done]))
print("FF callback: receipt - previous flip", q([t - flips[bisect.bisect_right(flips, t) - 1] for t, _ in done]))
print("FF attach: - callback receipt", q([t - done[bisect.bisect_right([x for x, _ in done], t) - 1][0] for t in att if bisect.bisect_right([x for x, _ in done], t)]))
print("FF attach: next KWin render start - attach", q([rstart[i] - t for t in att if (i := bisect.bisect_right(rstart, t)) < len(rstart)]))
print("FF attach intervals", q([y - x for x, y in zip(att, att[1:])]))
