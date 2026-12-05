#!/usr/bin/env python3
# pass-vertex-stats.py: per-pass vertex counts and vertex shader stats for one
# frame of "D" lines (PANVK_DUMP_DRAWS range). Edit LO/HI and the log path.
import re, collections, sys
LO, HI = 700000, 700985
kv = lambda l: dict(x.split('=', 1) for x in l.split()[1:] if '=' in x)
cur = None; passes = []
for l in open('/var/tmp/dxprof/fbt.log'):
    if not l.startswith(('RP', 'D ')): continue
    k = kv(l); d = int(k['draws'])
    if d < LO: continue
    if d > HI: break
    if l.startswith('RP'):
        cur = {'area': k['area'], 'z': ' z=' in l, 'draws': []}; passes.append(cur)
    elif cur is not None:
        cur['draws'].append(k)
for i, p in enumerate(passes):
    if len(p['draws']) < 20: continue
    vs = collections.defaultdict(lambda: [0, 0, None])
    verts = 0
    for d in p['draws']:
        n = int(d['count']) * max(1, int(d['inst']))
        verts += n
        e = vs[d['vs']]; e[0] += 1; e[1] += n; e[2] = d
    print(f"pass {i} {p['area']} z={p['z']}: {len(p['draws'])} draws, {verts} vertices, {len(vs)} VS")
    for ptr, (nd, nv, d) in sorted(vs.items(), key=lambda x: -x[1][1])[:5]:
        print(f"   {nd:4d} draws {nv:8d} verts  vs_instrs={d['vs_instrs']} vs_cyc={d['vs_cyc']} regs={d['vs_regs']} spill={d['vs_spill']}")
