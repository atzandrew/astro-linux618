#!/usr/bin/env python3
"""shotcmp.py DIR NAME...: for each NAME, DIR/NAME-old.png vs DIR/NAME-new.png:
side-by-side (old | new | |diff| x4) at half size -> DIR/cmp-NAME.png, plus stats."""
import sys
import numpy as np
from PIL import Image
d = sys.argv[1]
for n in sys.argv[2:]:
    try:
        a = Image.open(f"{d}/{n}-old.png").convert("RGB")
        b = Image.open(f"{d}/{n}-new.png").convert("RGB")
    except Exception as e:
        print(n, "missing", e); continue
    if a.size != b.size:
        b = b.resize(a.size)
    A, B = np.asarray(a, np.int16), np.asarray(b, np.int16)
    D = np.abs(A - B).max(axis=2)
    print(f"{n}: {a.size[0]}x{a.size[1]}, mean |diff| {D.mean():.2f}, pixels >32: {100 * (D > 32).mean():.1f}%")
    dimg = Image.fromarray(np.clip(D * 4, 0, 255).astype(np.uint8)).convert("RGB")
    w, h = a.size[0] // 2, a.size[1] // 2
    out = Image.new("RGB", (w * 3, h))
    for i, im in enumerate((a, b, dimg)):
        out.paste(im.resize((w, h)), (i * w, 0))
    out.save(f"{d}/cmp-{n}.png")
