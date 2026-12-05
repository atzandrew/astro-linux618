#!/bin/bash
# sdb.sh TAG [env...]: "shader-db" for Heaven DX11. Replays the DX11
# GFXReconstruct capture only until its state is loaded (that creates all
# 218 DXVK pipelines through the real PanVK path, ~11 s; the frames
# themselves do not replay on panfrost, see README), with the shader cache
# off and BIFROST_MESA_DEBUG=shaderdb, then stops. Writes one stats line per
# shader to /var/tmp/dxprof/sdb-TAG.txt (same order every run) and prints a
# per-stage summary. Compare two runs with sdb-compare.py. Runs on the Astro.
TAG=$1; shift
CAP=/var/tmp/gfxr-cap/heaven-dx11_frames_2000_through_2239.gfxr
OUT=/var/tmp/dxprof/sdb-$TAG.txt LOG=/var/tmp/dxprof/sdb-$TAG.log
mkdir -p /var/tmp/dxprof; rm -f "$LOG"
env PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 PANVK_NO_HOST_IMAGE_COPY=1 \
    MESA_SHADER_CACHE_DISABLE=true BIFROST_MESA_DEBUG=shaderdb \
    VK_ICD_FILENAMES=/var/tmp/panvk-v9/share/vulkan/icd.d/panfrost_icd.aarch64.json "$@" \
    timeout 150 /var/tmp/gfxr/bin/gfxrecon-replay --opcd --remove-unsupported \
    --swapchain offscreen "$CAP" > "$LOG" 2>&1 &
P=$!
for i in $(seq 140); do grep -q "Finished loading state" "$LOG" && break; sleep 1; done
sleep 2; kill $P 2>/dev/null; wait $P 2>/dev/null
grep "^MESA_SHADER_[A-Z]* shader:" "$LOG" > "$OUT"
python3 - "$OUT" "$TAG" <<'EOF'
import re, sys, collections
rows = []
for l in open(sys.argv[1]):
    st = l.split()[0].replace('MESA_SHADER_', '')
    g = lambda pat: float(re.search(pat, l).group(1))
    rows.append(dict(st=st, instrs=g(r'(\d+) instrs'), cyc=g(r'([\d.]+) cycles'),
                     ls=g(r'([\d.]+) ls'), t=g(r'([\d.]+) t,'), thr=g(r'(\d+) threads'),
                     regs=g(r'(\d+) register'),
                     spill=sum(map(int, re.search(r'(\d+):(\d+) spills:fills', l).groups()))))
by = collections.defaultdict(list)
for r in rows: by[r['st']].append(r)
print(f"{sys.argv[2]}: {len(rows)} shaders")
for st, rs in sorted(by.items()):
    print(f"  {st:9s} n={len(rs):3d} cycles={sum(r['cyc'] for r in rs):8.1f} "
          f"ls={sum(r['ls'] for r in rs):7.1f} instrs={int(sum(r['instrs'] for r in rs)):6d} "
          f"1-thread={sum(r['thr'] == 1 for r in rs):3d} >32regs={sum(r['regs'] > 32 for r in rs):3d} "
          f"spilling={sum(r['spill'] > 0 for r in rs):3d}")
EOF
