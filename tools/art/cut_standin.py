"""Cuts a character view from a ChatGPT model sheet crop (flat light-grey background) into a transparent sprite,
trimmed and scaled to a height in game px. A stand-in until the real 3D-rendered frames exist.

python -I tools/art/cut_standin.py <view.png> <out.png> <height_px>
"""
import sys
from collections import deque

import numpy as np
from PIL import Image, ImageFilter

src, out, height = sys.argv[1], sys.argv[2], int(sys.argv[3])
im = np.asarray(Image.open(src).convert("RGB")).astype(np.int32)
h, w, _ = im.shape
corners = np.concatenate([im[:8, :8].reshape(-1, 3), im[:8, -8:].reshape(-1, 3), im[-8:, :8].reshape(-1, 3), im[-8:, -8:].reshape(-1, 3)])
bg = np.median(corners, axis=0)
near = (np.abs(im - bg).max(axis=2) < 22) & (im.std(axis=2) < 9)   # grey like the background, not a brownish fur tone
# flood the background in from the edges (the ink outline stops it)
seen = np.zeros((h, w), bool)
q = deque()
for x in range(w):
    for y in (0, h - 1):
        if near[y, x] and not seen[y, x]:
            seen[y, x] = True
            q.append((y, x))
for y in range(h):
    for x in (0, w - 1):
        if near[y, x] and not seen[y, x]:
            seen[y, x] = True
            q.append((y, x))
while q:
    y, x = q.popleft()
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        ny, nx = y + dy, x + dx
        if 0 <= ny < h and 0 <= nx < w and near[ny, nx] and not seen[ny, nx]:
            seen[ny, nx] = True
            q.append((ny, nx))
alpha = Image.fromarray(np.where(seen, 0, 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
rgba = Image.fromarray(im.astype(np.uint8)).convert("RGBA")
rgba.putalpha(alpha)
box = rgba.getbbox()
rgba = rgba.crop(box)
scale = height / rgba.height
rgba = rgba.resize((max(1, round(rgba.width * scale)), height), Image.LANCZOS)
rgba.save(out)
print(out, rgba.size)
