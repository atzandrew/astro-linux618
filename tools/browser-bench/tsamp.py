#!/usr/bin/env python3
"""tsamp.py TID SECONDS OUT — sample /proc/self/task/TID/{stat,syscall} every
~0.5 ms (as root, no ptrace): realtime ms, state, syscall nr (or 'running')."""
import sys, time
tid, dur, out = sys.argv[1], float(sys.argv[2]), open(sys.argv[3], "w")
base = None
for d in ("/proc/%s/task/%s" % (p, tid) for p in [tid]):
    base = d
t_end = time.time() + dur
while time.time() < t_end:
    try:
        st = open(base + "/stat").read(); state = st[st.rindex(")") + 2]
        sc = open(base + "/syscall").read().split()[0]
    except OSError: break
    out.write(f"{time.time()*1000:.3f} {state} {sc}\n")
    time.sleep(0.0004)
