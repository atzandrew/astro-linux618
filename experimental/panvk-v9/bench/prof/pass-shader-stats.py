import re, collections, sys
# usage: pass-shader-stats.py LO HI [fbt.log gt.log]: one frame's draw-tag
# range (from the swapchain passes in fbt.log), joined with per-batch GPU time
LO, HI = int(sys.argv[1]), int(sys.argv[2])
FBT = sys.argv[3] if len(sys.argv) > 3 else 'fbt2.log'
GT = sys.argv[4] if len(sys.argv) > 4 else 'gt2.log'
lines = open(FBT).read().splitlines()
kv = lambda l: dict(x.split('=', 1) for x in l.split()[1:] if '=' in x)
# GPU time per FB batch tag (frag>0), in order
gt = collections.defaultdict(list)
for l in open(GT):
    d, v, f = map(int, re.findall(r'=(\d+)', l))
    gt[d].append((v, f))
passes = []; cur = None
for l in lines:
    k = kv(l); d = int(k['draws'])
    if not (LO <= d <= HI + 20): 
        if l.startswith('RP') and d > HI: break
        continue
    if l.startswith('RP'):
        fm = re.findall(r'c\d=0x[0-9a-f]+:([a-z0-9_]+)', l)
        cur = {'area': k['area'], 'fmt': '+'.join(x[:10] for x in fm) + (' z' if ' z=' in l else ''),
               'draws': [], 'vtc': 0, 'frag': 0}
        passes.append(cur)
    elif l.startswith('D') and cur is not None:
        cur['draws'].append(k)
    elif l.startswith('FB') and cur is not None:
        lst = [x for x in gt[d] if x[1] > 0]
        if lst:
            v, f = lst[0]; gt[d].remove(lst[0])
            cur['vtc'] += v; cur['frag'] += f
passes = passes[:50]
tot = sum(p['frag'] for p in passes)
print(f"{len(passes)} passes, frag total {tot/1000:.1f} ms, vtc total {sum(p['vtc'] for p in passes)/1000:.1f} ms")
for i, p in sorted(enumerate(passes), key=lambda x: -x[1]['frag'])[:14]:
    fs = collections.Counter(d['fs'] for d in p['draws'])
    print(f"\n#{i} {p['area']} {p['fmt']}: frag {p['frag']/1000:.2f} ms vtc {p['vtc']/1000:.2f} ms, {len(p['draws'])} draws, {len(fs)} FS")
    for ptr, n in fs.most_common(3):
        d = next(x for x in p['draws'] if x['fs'] == ptr)
        print(f"   {n:3d}x fs instrs={d['fs_instrs']} cyc={d['fs_cyc']} fma={d['fs_fma']} cvt={d['fs_cvt']} sfu={d['fs_sfu']} "
              f"v={d['fs_v']} t={d['fs_t']} ls={d['fs_ls']} thr={d['fs_threads']} regs={d['fs_regs']} spill={d['fs_spill']} tls={d['fs_tls']}")

print("\n--- calibration: smallest passes")
for i, p in enumerate(passes):
    if p['area'].endswith(('1x1', '4x4', '16x16', '40x22', '64x64')):
        print(f"#{i} {p['area']}: frag {p['frag']/1000:.2f} ms vtc {p['vtc']/1000:.2f} ms")

