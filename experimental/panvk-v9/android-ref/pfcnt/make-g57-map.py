#!/usr/bin/env python3
"""make-g57-map.py HWCPIPE_DIR > g57-counters.csv

Builds the Mali-G57 hardware counter map (block, counter index -> HWCPipe counter name,
unit) from HWCPipe's sources (Vulkan-Samples third_party/hwcpipe): the g57 table in
all_gpu_counters.cpp gives enum -> (index, block); hwcpipe_counter.h gives the enum order;
counter_metadata.cpp gives names and units in that order. The names are the ones the
Android runs (hwcsample) print, so Linux (pfcnt) and Android CSVs line up.
"""
import re
import sys

d = sys.argv[1]
src = open(f"{d}/hwcpipe/src/hwcpipe/all_gpu_counters.cpp").read()
start = src.index("{device::product_id::g57,")
end = src.index("{device::product_id::", start + 10)
table = re.findall(r"hwcpipe_counter::(\w+),\s*hwcpipe::detail::counter_definition\(\{(\d+), (\d+), "
                   r"hwcpipe::device::hwcnt::block_type::(\w+)\}\)", src[start:end])

hdr = open(f"{d}/hwcpipe/include/hwcpipe/hwcpipe_counter.h").read()
body = hdr[hdr.index("typedef enum hwcpipe_counter {"):]
body = body[:body.index("}")]
enum = re.findall(r"^\s*(Mali\w+)", body, re.M)

meta = re.findall(r'counter_metadata\{"([^"]*)", "([^"]*)"\}',
                  open(f"{d}/hwcpipe/src/hwcpipe/counter_metadata.cpp").read())
assert len(meta) >= len(enum) or len(meta) > 300, (len(meta), len(enum))
names = dict(zip(enum, meta))
# Spot checks: enum order and metadata order must agree.
for e, n in [("MaliGPUActiveCy", "GPU active cycles"),
             ("MaliFragQueueActiveCy", "Fragment queue active cycles"),
             ("MaliNonFragQueueActiveCy", "Non-fragment queue active cycles"),
             ("MaliFragActiveCy", "Fragment active cycles")]:
    assert names[e][0] == n, (e, names[e])

print("block,counter,enum,name,unit,shift")
for e, idx, shift, blk in table:
    n, u = names.get(e, (e, ""))
    print(f"{blk},{idx},{e},\"{n}\",{u},{shift}")
