#!/usr/bin/env python3
"""fault-owner.py LOG VA FAULT_TIME_S: which logged GPU allocation covers VA
(M = vkAllocateMemory, P = driver-internal BO), whether it was freed before
the fault, and the last batches submitted before the fault. LOG is a
PANVK_FB_LOG file with the memory hooks (patches/debug-hooks-*.diff); times
in it are CLOCK_MONOTONIC microseconds, FAULT_TIME_S is the dmesg stamp."""
import re, sys
log, va, ft = sys.argv[1], int(sys.argv[2], 16), float(sys.argv[3]) * 1e6
events = []
for l in open(log, errors='replace'):
    m = re.match(r'([MP]) t=(\d+) (alloc|free) va=0x([0-9a-f]+) size=0x([0-9a-f]+)', l)
    if m:
        events.append((int(m[2]), m[1], m[3], int(m[4], 16), int(m[5], 16)))
hits = [e for e in events if e[3] <= va < e[3] + e[4]]
print(f"VA 0x{va:x}, fault at t={ft/1e6:.3f}s; {len(hits)} alloc/free events cover it:")
for t, kind, op, base, size in hits[-8:]:
    rel = (t - ft) / 1e6
    print(f"  {rel:+9.3f}s  {kind} {op:5} 0x{base:x}+0x{size:x}")
live = None
for t, kind, op, base, size in hits:
    if t > ft: break
    live = (op == 'alloc')
print("state at fault:", {None: "never allocated", True: "allocated", False: "FREED (use after free)"}[live])
subs = [l for l in open(log, errors='replace') if l.startswith('S ')]
before = [l for l in subs if int(re.search(r't=(\d+)', l)[1]) <= ft]
print("last submits before the fault:")
for l in before[-3:]:
    print("  " + l.strip()[:200])
