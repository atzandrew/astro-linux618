#!/usr/bin/env python3
"""fs-time.py FBT GT [SKIP_S]: rank fragment shaders by GPU time in a live Heaven DX11 run.

Inputs from one run with PANVK_FB_LOG=FBT, PANVK_GPU_TIME=GT and PANVK_DRAW_STATS=1-<big>
(debug hooks): "D" lines (one per draw: FS pointer, fs_src = first 4 bytes of the SPIR-V
BLAKE3, i.e. the MESA_SPIRV_DUMP_PATH file name, and Mesa's static stats), "FB" lines
(one per fragment batch, logged after its draws, tag = draw counter) and "T" lines
(GPU_TIME: serialized frag_us per batch, same tags, in order). Batches whose first
submit ("S" line) is less than SKIP_S (default 30) after the first submit are skipped
(loading).

Each batch's fragment time is split over its draws in proportion to the FS's estimated
cycles per fragment (pixel counts are not logged, so equal coverage is assumed). Batches
whose draws all use one FS are attributed exactly; the "exact" column says how much of
a shader's time came from such batches. Frames = swapchain (b8g8r8a8) passes.
"""
import collections
import re
import sys

FBT, GT = sys.argv[1], sys.argv[2]
SKIP = float(sys.argv[3]) if len(sys.argv) > 3 else 30.0
kv_re = re.compile(r"(\w+)=(\S+)")

tq = collections.defaultdict(collections.deque)
for l in open(GT):
    m = dict(kv_re.findall(l))
    if int(m["frag_us"]) > 0:
        tq[int(m["draws"])].append(int(m["frag_us"]))

stat = {}  # fs_src -> static stats (from the first draw seen)
t_fs = collections.Counter()
t_exact = collections.Counter()
n_draws = collections.Counter()
pending = []
t0 = None
cur_t = 0.0
frames = 0
tot = 0.0
unmatched = 0
for l in open(FBT):
    c = l[:2]
    if c == "S ":
        t = int(l.split()[1][2:]) / 1e6
        if t0 is None:
            t0 = t
        cur_t = t - t0
    elif c == "D ":
        pending.append(l)
    elif c == "RP":
        if cur_t >= SKIP and ":b8g8r8a8" in l and " c0=" in l:
            frames += 1
    elif c == "FB":
        tag = int(re.search(r"draws=(\d+)", l).group(1))
        draws, pending = pending, []
        if not tq[tag]:
            unmatched += 1
            continue
        us = tq[tag].popleft()
        if cur_t < SKIP:
            continue
        tot += us
        if not draws:
            t_fs["(no draws: clear/resolve/preload only)"] += us
            t_exact["(no draws: clear/resolve/preload only)"] += us
            continue
        ws = []
        for d in draws:
            m = dict(kv_re.findall(d))
            k = m["fs_src"] if m["fs_src"] != "00000000" else "internal:" + m["fs"]
            stat.setdefault(k, m)
            n_draws[k] += 1
            ws.append((k, max(float(m["fs_cyc"]), 0.05)))
        wsum = sum(w for _, w in ws)
        single = len({k for k, _ in ws}) == 1
        for k, w in ws:
            t_fs[k] += us * w / wsum
            if single:
                t_exact[k] += us * w / wsum

print(f"window: submits from {SKIP:.0f} s, {frames} frames, fragment GPU time "
      f"{tot / 1e3 / max(frames, 1):.1f} ms/frame (serialized), {len(t_fs)} shaders, "
      f"{unmatched} FB lines without a GPU time\n")
print("| # | fs_src | ms/frame | share | cum | exact | draws/frame | instrs | cyc | fma | cvt | sfu | v | t | ls | thr | regs | spill |")
print("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
cum = 0.0
for i, (k, us) in enumerate(t_fs.most_common(30)):
    cum += us
    s = stat.get(k, {})
    g = lambda f: s.get(f, "-")
    print(f"| {i + 1} | {k} | {us / 1e3 / frames:.2f} | {100 * us / tot:.1f}% | {100 * cum / tot:.0f}% | "
          f"{100 * t_exact[k] / us:.0f}% | {n_draws[k] / frames:.1f} | {g('fs_instrs')} | {g('fs_cyc')} | "
          f"{g('fs_fma')} | {g('fs_cvt')} | {g('fs_sfu')} | {g('fs_v')} | {g('fs_t')} | {g('fs_ls')} | "
          f"{g('fs_threads')} | {g('fs_regs')} | {g('fs_spill')} |")
