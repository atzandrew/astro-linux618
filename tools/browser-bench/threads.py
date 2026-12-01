#!/usr/bin/env python3
"""threads.py <proc-name-regex> [seconds] — sample every thread of matching
processes every 50 ms; attribute each sample's CPU-time delta to the core
cluster the thread last ran on (cpu_capacity: little < 1024 = big).
Prints top threads by CPU time with % on big cores, plus cluster totals."""
import os, re, sys, time, collections
pat = re.compile(sys.argv[1]); dur = float(sys.argv[2]) if len(sys.argv) > 2 else 30
cap = {int(c[3:]): int(open(f"/sys/devices/system/cpu/{c}/cpu_capacity").read())
       for c in os.listdir("/sys/devices/system/cpu") if re.fullmatch(r"cpu\d+", c)}
big = {c for c, v in cap.items() if v == max(cap.values())}
hz = os.sysconf("SC_CLK_TCK")
def snap():
    out = {}
    for p in os.listdir("/proc"):
        if not p.isdigit(): continue
        try:
            comm = open(f"/proc/{p}/comm").read().strip()
            cmd = open(f"/proc/{p}/cmdline").read().replace("\0", " ")
            if not pat.search(comm) and not pat.search(os.path.basename(cmd.split(" ")[0])): continue
            kind = "main"
            m = re.search(r"-(contentproc|type=\S+)", cmd)
            if m: kind = m.group(1)
            if "contentproc" in kind: kind = cmd.split()[-1]  # tab/gpu/rdd/socket...
            for t in os.listdir(f"/proc/{p}/task"):
                s = open(f"/proc/{p}/task/{t}/stat").read()
                name = s[s.index("(")+1:s.rindex(")")]
                f = s[s.rindex(")")+2:].split()
                out[(p, t)] = (f"{comm}[{kind}]:{name}", int(f[11]) + int(f[12]), int(f[36]))
        except (FileNotFoundError, ProcessLookupError, IndexError, ValueError): pass
    return out
acc = collections.defaultdict(lambda: [0, 0]); prev = snap(); t0 = time.time()
while time.time() - t0 < dur:
    time.sleep(0.05); cur = snap()
    for k, (n, ticks, cpu) in cur.items():
        if k in prev:
            d = ticks - prev[k][1]
            if d: acc[n][0 if cpu in big else 1] += d
    prev = cur
el = time.time() - t0
tb = sum(a[0] for a in acc.values()); tl = sum(a[1] for a in acc.values())
print(f"{el:.0f}s  total CPU {100*(tb+tl)/hz/el:.0f}% of one core; on big cores {100*tb/max(1,tb+tl):.0f}%")
for n, (b, l) in sorted(acc.items(), key=lambda x: -sum(x[1]))[:18]:
    print(f"{100*(b+l)/hz/el:6.1f}%  big {100*b/(b+l):3.0f}%  {n}")
