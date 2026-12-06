#!/usr/bin/env python3
"""malioc-compare.py FS_TIME_MD SPV_DIR [MALIOC]: Mesa vs Arm's offline compiler for the
fragment shaders ranked by fs-time.py.

FS_TIME_MD: fs-time.py output (ms/frame and Mesa's static stats per fs_src). SPV_DIR:
MESA_SPIRV_DUMP_PATH dump of the same run's shaders (0x<blake3>.frag, matched on the
first 8 hex digits). Runs malioc (Mali-G57, Vulkan, SPIR-V) per shader and prints, per
pipe, Mesa's and Arm's static total cycles per fragment (all paths summed, as both tools
report "total"), registers, threads/occupancy and Arm's stack (spill) size. "bound" is the
largest pipe; "Mesa/Arm" compares bounds; "ms if Arm" scales the measured time by it
(rough: ignores occupancy and memory effects). Mesa's arithmetic "bound" is the max of
FMA, CVT and SFU, as Arm's arith_total.
"""
import glob
import json
import os
import subprocess
import sys

MD, SPV = sys.argv[1], sys.argv[2]
MALIOC = sys.argv[3] if len(sys.argv) > 3 else os.path.expanduser(
    "~/Build/aref/arm-perfstudio/Arm_Performance_Studio_2026.5/mali_offline_compiler/malioc")

rows = []
for l in open(MD):
    c = [x.strip() for x in l.strip().strip("|").split("|")]
    if len(c) == 18 and c[0].isdigit() and len(c[1]) == 8:
        rows.append(dict(src=c[1], ms=float(c[2]), instrs=c[7], fma=float(c[9]), cvt=float(c[10]),
                         sfu=float(c[11]), v=float(c[12]), t=float(c[13]), ls=float(c[14]),
                         thr=c[15], regs=c[16]))


def malioc(path):
    out = subprocess.run([MALIOC, "--vulkan", "-c", "Mali-G57", "--fragment", "--spirv",
                          "--format", "json", path], capture_output=True, text=True).stdout
    sh = json.loads(out)["shaders"][0]
    var = next(v for v in sh["variants"] if v["name"] == "Main")
    perf = var["performance"]
    cyc = dict(zip(perf["pipelines"], perf["total_cycles"]["cycle_count"]))
    props = {p["name"]: p["value"] for p in var["properties"]}
    return cyc, props


print("| fs_src | ms/frame | Mesa A (fma/cvt/sfu) | Arm A (fma/cvt/sfu) | Mesa LS / V / T | "
      "Arm LS / V / T | Mesa regs, threads | Arm regs, occupancy, stack | Mesa/Arm | ms if Arm |")
print("|---|---|---|---|---|---|---|---|---|---|")
tot = tot_arm = 0.0
for r in rows:
    f = glob.glob(f"{SPV}/0x{r['src']}*.frag")
    if not f:
        print(f"| {r['src']} | {r['ms']:.2f} | (no SPIR-V) |||||||| ")
        continue
    cyc, props = malioc(f[0])
    a = cyc.get("arith_total", 0)
    ma = max(r["fma"], r["cvt"], r["sfu"])
    mb = max(ma, r["ls"], r["v"], r["t"])
    ab = max(a, cyc.get("load_store", 0), cyc.get("varying", 0), cyc.get("texture", 0))
    ratio = mb / ab if ab else float("nan")
    tot += r["ms"]
    tot_arm += r["ms"] / ratio if ab else r["ms"]
    print(f"| {r['src']} | {r['ms']:.2f} | {ma:.1f} ({r['fma']:.1f}/{r['cvt']:.1f}/{r['sfu']:.1f}) | "
          f"{a:.1f} ({cyc.get('arith_fma', 0):.1f}/{cyc.get('arith_cvt', 0):.1f}/{cyc.get('arith_sfu', 0):.1f}) | "
          f"{r['ls']:.1f} / {r['v']:.1f} / {r['t']:.1f} | "
          f"{cyc.get('load_store', 0):.1f} / {cyc.get('varying', 0):.1f} / {cyc.get('texture', 0):.1f} | "
          f"{r['regs']}, {r['thr']} | {props.get('work_registers_used')}, {props.get('thread_occupancy')}%, "
          f"{props.get('stack_spill_bytes', props.get('stack_size', '-'))} | {ratio:.2f} | {r['ms'] / ratio:.2f} |")
print(f"\nShaders above: {tot:.1f} ms/frame measured; scaled by the static Mesa/Arm bound ratio: "
      f"{tot_arm:.1f} ms/frame ({100 * (1 - tot_arm / tot):.0f}% less).")
