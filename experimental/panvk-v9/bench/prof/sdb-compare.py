#!/usr/bin/env python3
"""sdb-compare.py A.txt B.txt: compare two sdb.sh runs shader by shader
(same capture, same order). Prints totals per stage and the shaders whose
cycles, threads or spills changed the most."""
import re, sys, collections

def load(p):
    out = []
    for l in open(p):
        g = lambda pat: float(re.search(pat, l).group(1))
        out.append(dict(st=l.split()[0].replace('MESA_SHADER_', ''),
                        instrs=g(r'(\d+) instrs'), cyc=g(r'([\d.]+) cycles'),
                        thr=g(r'(\d+) threads'), regs=g(r'(\d+) register'),
                        spill=sum(map(int, re.search(r'(\d+):(\d+) spills:fills', l).groups()))))
    return out

a, b = load(sys.argv[1]), load(sys.argv[2])
if len(a) != len(b) or any(x['st'] != y['st'] for x, y in zip(a, b)):
    sys.exit(f"shader lists differ ({len(a)} vs {len(b)}); not comparable")
tot = collections.defaultdict(lambda: [0.0, 0.0])
for x, y in zip(a, b):
    tot[x['st']][0] += x['cyc']; tot[x['st']][1] += y['cyc']
for st, (ca, cb) in sorted(tot.items()):
    print(f"{st:9s} cycles {ca:8.1f} -> {cb:8.1f} ({100 * (cb - ca) / ca if ca else 0:+.1f}%)")
ch = [(i, x, y) for i, (x, y) in enumerate(zip(a, b))
      if x['cyc'] != y['cyc'] or x['thr'] != y['thr'] or x['spill'] != y['spill']]
print(f"{len(ch)} shaders changed; biggest:")
for i, x, y in sorted(ch, key=lambda t: -abs(t[2]['cyc'] - t[1]['cyc']))[:15]:
    print(f"  #{i:3d} {x['st']:9s} cyc {x['cyc']:6.2f}->{y['cyc']:6.2f} regs {int(x['regs'])}->{int(y['regs'])} "
          f"thr {int(x['thr'])}->{int(y['thr'])} spill {x['spill']}->{y['spill']}")
