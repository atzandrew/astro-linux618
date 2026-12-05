import re, collections, sys, bisect
# FB log: RP lines open a pass; FB lines are fragment batches (tagged by draws).
passes = []          # per pass: dict(area, atts, fbs=[draw tags])
cur = None
fb_tags = []         # (draws, pass_index)
for l in open('fbt.log'):
    d = int(re.search(r'draws=(\d+)', l).group(1))
    if l.startswith('RP'):
        area = re.search(r'area=(\S+)', l).group(1)
        fmts = re.findall(r'c\d=0x[0-9a-f]+:([a-z0-9_]+)', l)
        z = ' z' if ' z=' in l else ''
        cur = len(passes)
        passes.append({'d': d, 'area': area, 'fmts': '+'.join(f[:12] for f in fmts) + z})
    else:
        fb_tags.append((d, cur))
# frames: a pass whose first colour format is b8g8r8a8 ends a frame
frame_of = []
f = 0
for p in passes:
    frame_of.append(f)
    if p['fmts'].startswith('b8g8r8a8'):
        f += 1
pass_d = [p['d'] for p in passes]  # non-decreasing draw tags
# T lines: batches with frag_us>0 join FB lines in order per tag
fbq = collections.defaultdict(list)
for d, pi in fb_tags:
    fbq[d].append(pi)
pass_time = collections.defaultdict(lambda: [0, 0])  # pass idx -> [vtc, frag]
compute_by_frame = collections.Counter()
unjoined = 0
for l in open('gt.log'):
    d, v, fr = map(int, re.findall(r'=(\d+)', l))
    if fr > 0 and fbq[d]:
        pi = fbq[d].pop(0)
        pass_time[pi][0] += v; pass_time[pi][1] += fr
    elif fr > 0:
        unjoined += 1
    else:
        # vtc/compute-only batch: attribute to the pass open at that tag
        pi = bisect.bisect_right(pass_d, d) - 1
        if pi >= 0:
            compute_by_frame[frame_of[pi]] += v
# per-frame totals and per-pass-slot averages over steady frames
nframes = max(frame_of) + 1
lo, hi = int(sys.argv[1]), int(sys.argv[2])
frames = range(lo, hi)
slot = collections.defaultdict(lambda: [0, 0, 0, ''])  # (slot idx in frame) -> sums
tot_v = tot_f = 0
for pi, p in enumerate(passes):
    fr = frame_of[pi]
    if fr not in frames: continue
    first = min(i for i, x in enumerate(frame_of) if x == fr)
    k = pi - first
    v, f_ = pass_time.get(pi, [0, 0])
    s = slot[k]; s[0] += v; s[1] += f_; s[2] += 1; s[3] = f"{p['area']} {p['fmts']}"
    tot_v += v; tot_f += f_
n = len(frames)
comp = sum(compute_by_frame[f] for f in frames)
print(f"frames {lo}-{hi} of {nframes}; unjoined {unjoined}")
print(f"per frame: fragment {tot_f/n/1000:.1f} ms, vertex/tiler {tot_v/n/1000:.1f} ms, other vtc/compute batches {comp/n/1000:.1f} ms")
rows = sorted(slot.items(), key=lambda kv: -(kv[1][1] + kv[1][0]))
print(f"{'pass':>4} {'frag ms':>8} {'vtc ms':>7}  {'n':>3}  area / attachments")
for k, (v, f_, c, desc) in rows[:25]:
    print(f"{k:4d} {f_/c/1000:8.2f} {v/c/1000:7.2f}  {c:3d}  {desc}")
