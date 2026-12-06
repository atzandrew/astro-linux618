#!/usr/bin/env python3
# drawrule.py DUMP...: per Malloc vertex job, collect a few fields and tabulate vs "Allow primitive reorder".
import sys, re, collections
KEYS = ["Allow primitive reorder","Pixel kill operation","ZS update operation","Clean Fragment Write",
        "Allow forward pixel to kill","Allow forward pixel to be killed","Depth write enable","Depth function","Load Destination","Stencil test enable","Depth cull enable",
        "Enable","Mode","Shader contains discard","Shader writes coverage","Evaluate per-sample","Shader reads tilebuffer",
        "Opaque","Shader modifies coverage","Cull back face","Cull front face","Primitive type"]
tab = collections.Counter()
for p in sys.argv[1:]:
    job = None
    for line in open(p, errors="replace"):
        if line.startswith("Job Header"):
            if job and job.get("_t") == "Malloc vertex":
                tab[tuple(sorted((k, v) for k, v in job.items() if k != "_t"))] += 1
            job = {}
            continue
        if job is None: continue
        m = re.match(r"^\s*(.+?):\s*(.+)$", line.rstrip())
        if not m: continue
        k, v = m.group(1).split("  ")[-1].strip(), m.group(2).strip()
        if k == "Type" and "_t" not in job: job["_t"] = v
        for K in KEYS:
            if k == K and K not in job: job[K] = v
    if job and job.get("_t") == "Malloc vertex":
        tab[tuple(sorted((k, v) for k, v in job.items() if k != "_t"))] += 1
for row, n in tab.most_common(30):
    d = dict(row); print(n, "REORDER=%s" % d.pop("Allow primitive reorder", None), " ".join("%s=%s" % (k.replace(" ", "_"), v) for k, v in sorted(d.items())))
