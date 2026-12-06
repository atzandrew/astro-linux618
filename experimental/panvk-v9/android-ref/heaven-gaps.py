#!/usr/bin/env python3
"""heaven-gaps.py TRACE.txt [CLIENT]: classify GPU idle time in a heaven-trace.sh capture.

Reads `trace-cmd report` text with gpu_scheduler events. Per job (fence context:seqno):
queue (submit ioctl), run (handed to the job slot), done (hardware IRQ signalled it),
and its dependencies (add_dep). The GPU is busy while any job is between run and done;
each idle gap (all slots empty) ends with the run of some job J and is split by what J
was doing when the GPU went idle at g0:
  starved     J not yet queued: the CPU (app/DXVK/PanVK) had not submitted it.
  dependency  J queued, but a dependency it waits on was still unsignalled at g0
              (e.g. a fence from another client, or not yet known to have signalled).
  sched       J queued and all its dependencies signalled by g0: the time from the
              last dependency signalling to J's run is drm_sched/kworker turnaround.
A starved gap is split further: g0 -> queue is "starved", queue -> run is "submit
latency" (deps + scheduler after the ioctl). Times relative to the window.
"""
import collections
import re
import sys

ev = re.compile(r"^\s*(\S.*?)-(\d+)\s+\[\d+\]\s+\S+\s+([0-9.]+): (drm_sched_job_\w+):\s+(.*)$")
fence = re.compile(r"fence=(\d+):(\d+)")


def parse(path):
    jobs = collections.defaultdict(dict)
    for line in open(path, errors="replace"):
        if "drm_sched_job" not in line:
            continue
        m = ev.match(line)
        if not m:
            continue
        comm, _, ts, kind, rest = m.groups()
        ts = float(ts)
        f = [(int(a), int(b)) for a, b in fence.findall(rest)]
        j = jobs[f[0]]
        if kind == "drm_sched_job_queue":
            j["queue"] = ts
            j["client"] = int(re.search(r"client_id:(\d+)", rest).group(1))
            j["comm"] = comm
        elif kind == "drm_sched_job_run":
            j["run"] = ts
        elif kind == "drm_sched_job_done":
            j["done"] = ts
        elif kind == "drm_sched_job_add_dep":
            j.setdefault("deps", []).append(f[1])
    return jobs


def main():
    jobs = parse(sys.argv[1])
    full = {k: j for k, j in jobs.items() if {"run", "done"} <= j.keys()}
    t_lo = min(j["run"] for j in full.values())
    t_hi = max(j["done"] for j in full.values())
    win = t_hi - t_lo
    # busy intervals, merged
    iv = sorted((j["run"], j["done"], k) for k, j in full.items())
    busy, gaps = 0.0, []
    cur_s, cur_e = iv[0][0], iv[0][1]
    for s, e, k in iv[1:]:
        if s > cur_e:
            busy += cur_e - cur_s
            gaps.append((cur_e, s, k))
            cur_s, cur_e = s, e
        else:
            cur_e = max(cur_e, e)
    busy += cur_e - cur_s
    # per-context busy and job duration
    per = collections.defaultdict(lambda: [0, 0.0])
    for k, j in full.items():
        per[(k[0], j.get("client"))][0] += 1
        per[(k[0], j.get("client"))][1] += j["done"] - j["run"]
    print(f"window {win:.3f} s, {len(full)} jobs, GPU busy {100 * busy / win:.1f}% "
          f"(any job between run and done), idle {win - busy:.3f} s in {len(gaps)} gaps\n")
    print("| fence ctx | client | jobs | run->done total | mean |\n|---|---|---|---|---|")
    for (c, cl), (n, t) in sorted(per.items(), key=lambda x: (x[0][0], x[0][1] or 0)):
        print(f"| {c} | {cl} | {n} | {t:.3f} s ({100 * t / win:.1f}%) | {1e3 * t / n:.2f} ms |")

    cat = collections.Counter()
    cnt = collections.Counter()
    hist = collections.Counter()
    bounds = [50e-6, 100e-6, 200e-6, 500e-6, 1e-3, 2e-3, 5e-3, 1e9]
    labels = ["<50us", "50-100us", "100-200us", "0.2-0.5ms", "0.5-1ms", "1-2ms", "2-5ms", ">5ms"]
    hist_t = collections.Counter()
    for g0, g1, k in gaps:
        j = full[k]
        d = g1 - g0
        b = next(i for i, x in enumerate(bounds) if d < x)
        hist[labels[b]] += 1
        hist_t[labels[b]] += d
        if j.get("queue", g0) > g0:
            cat["starved (not yet submitted)"] += j["queue"] - g0
            cat["submit latency (ioctl -> run)"] += g1 - j["queue"]
            cnt["starved"] += 1
            continue
        dep_done = [jobs[x].get("done") for x in j.get("deps", []) if x[0] != 0]
        if any(t is None or t > g0 for t in dep_done):
            cat["dependency pending at g0"] += d
            cnt["dependency"] += 1
        else:
            cat["sched turnaround (deps done, job queued)"] += d
            cnt["sched"] += 1
    print(f"\n| idle category | time | % of window | gaps |\n|---|---|---|---|")
    for c, t in cat.most_common():
        key = c.split()[0].replace("submit", "starved")
        print(f"| {c} | {t:.3f} s | {100 * t / win:.1f}% | {cnt.get(key, '')} |")
    print(f"\n| gap length | gaps | idle time |\n|---|---|---|")
    for l in labels:
        if hist[l]:
            print(f"| {l} | {hist[l]} | {1e3 * hist_t[l]:.0f} ms |")


if __name__ == "__main__":
    main()
