#!/usr/bin/env python3
"""fielddiff.py ARM_DUMP[,ARM_DUMP...] PANVK_DUMP[,PANVK_DUMP...]: every descriptor field
whose values differ between ARM's driver (kbdecode output) and PanVK (PANVK_DEBUG=trace
pandecode dumps) for the same sample.

Both are pandecode text: "Key: value" lines, indented by nesting. Each field is keyed by
its section path (the enclosing unindented/less-indented headers with addresses and
numbers stripped, e.g. "Draw > Blend RT 0 > Equation > RGB > B"). Per side, the share of
each value is counted; fields whose value sets differ are printed with both
distributions. Addresses, pointers, sizes and counters are skipped (SKIP below).
"""
import collections
import re
import sys

SKIP = re.compile(r"(address|pointer|base|bottom|top|next|index$|dependency|^pc$|binary|"
                  r"size|stride|count|offset|exception|fault|first incomplete|polygon list|"
                  r"heap$|^word|weight|surfaces|resources|thread storage|fau|^state$|"
                  r"scissor|width|height|viewport|minimum [xy]|maximum [xy]|^job|depth units|"
                  r"factor$|clamp$|blend constant|reference|border color|tiler$|sample locations|"
                  r"position|varying|attribute|levels|lod)", re.I)
ADDR = re.compile(r"(@\s*)?0x[0-9a-f]+|@[0-9a-f]+|\b[0-9a-f]{8,}\b", re.I)


def parse(paths):
    d = collections.defaultdict(collections.Counter)
    for path in paths.split(","):
        stack = []  # (indent, name)
        for line in open(path, errors="replace"):
            if not line.strip() or line.startswith(("Shader 0x", "      ")) and re.match(r"\s*[0-9a-f]{2} [0-9a-f]{2} ", line):
                continue
            if re.match(r"^[0-9a-f]{2} [0-9a-f]{2} ", line):
                continue  # disassembly
            ind = len(line) - len(line.lstrip())
            body = line.strip()
            while stack and stack[-1][0] >= ind:
                stack.pop()
            m = re.match(r"^([^:]+):\s*(.*)$", body)
            if not m:
                continue
            key, val = m.group(1).strip(), m.group(2).strip()
            key = ADDR.sub("", key).strip()
            if not val or ADDR.fullmatch(val) or val.startswith("@"):
                stack.append((ind, key))
                continue
            path_ = " > ".join([n for _, n in stack] + [key])
            if SKIP.search(key):
                continue
            d[path_][ADDR.sub("ADDR", val)] += 1
    return d


def fmt(c):
    n = sum(c.values())
    return ", ".join(f"{v} {100 * k / n:.0f}%" for v, k in c.most_common(4)) + \
        (" ..." if len(c) > 4 else "")


a, p = parse(sys.argv[1]), parse(sys.argv[2])
print("| field | ARM | PanVK |\n|---|---|---|")
for k in sorted(set(a) & set(p)):
    if set(a[k]) != set(p[k]):
        print(f"| {k} | {fmt(a[k])} | {fmt(p[k])} |")
only_a = sorted(set(a) - set(p))
only_p = sorted(set(p) - set(a))
if only_a:
    print("\nOnly in ARM's dump: " + "; ".join(only_a[:40]))
if only_p:
    print("\nOnly in PanVK's dump: " + "; ".join(only_p[:40]))
