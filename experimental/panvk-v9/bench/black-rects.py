#!/usr/bin/env python3
"""Find large pure-black axis-aligned rectangles in screenshots.

Usage: black-rects.py [--crop X0,Y0,X1,Y1] IMAGE...

For each image: crop (default: whole image), downsample 4x, mark pixels with
max(R,G,B) <= 3, find connected regions, and report any region covering at
least 1% of the frame whose bounding box it fills to >= 90% (a rectangle,
not a dark scene feature). Prints one line per image: OK or RECT with the
box in full-resolution crop coordinates. Needs Pillow.
"""
import sys
from collections import deque

from PIL import Image


def find_rects(path, crop):
    im = Image.open(path).convert("RGB")
    if crop:
        im = im.crop(crop)
    w, h = im.size
    small = im.resize((w // 4, h // 4), Image.NEAREST)
    sw, sh = small.size
    px = small.load()
    black = [[max(px[x, y]) <= 3 for x in range(sw)] for y in range(sh)]
    seen = [[False] * sw for _ in range(sh)]
    rects = []
    for y0 in range(sh):
        for x0 in range(sw):
            if not black[y0][x0] or seen[y0][x0]:
                continue
            q = deque([(x0, y0)])
            seen[y0][x0] = True
            n, minx, miny, maxx, maxy = 0, x0, y0, x0, y0
            while q:
                x, y = q.popleft()
                n += 1
                minx, maxx = min(minx, x), max(maxx, x)
                miny, maxy = min(miny, y), max(maxy, y)
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < sw and 0 <= ny < sh and black[ny][nx] and not seen[ny][nx]:
                        seen[ny][nx] = True
                        q.append((nx, ny))
            box = (maxx - minx + 1) * (maxy - miny + 1)
            if n >= 0.01 * sw * sh and n >= 0.9 * box:
                rects.append((minx * 4, miny * 4, (maxx + 1) * 4, (maxy + 1) * 4,
                               round(100.0 * n / (sw * sh), 1)))
    return rects


def main():
    args = sys.argv[1:]
    crop = None
    if args and args[0] == "--crop":
        crop = tuple(int(v) for v in args[1].split(","))
        args = args[2:]
    for path in args:
        rects = find_rects(path, crop)
        if rects:
            print(path, "RECT", " ".join(f"{r[:4]}={r[4]}%" for r in rects))
        else:
            print(path, "OK")


if __name__ == "__main__":
    main()
