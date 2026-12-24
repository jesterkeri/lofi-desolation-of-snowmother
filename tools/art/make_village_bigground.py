"""A bigger village ground.
Lays copies of the calmed ground plate (straight and mirrored, so neighbouring edges match) over a canvas with wide
overlaps, each joined along a wandering, feathered seam, then adds slow light and shade drifts so the repeat
doesn't read. Writes art/world/village/ground_big.png (painting px; 1672 px = one 1280 px game screen).

 python tools/art/make_village_bigground.py [cols rows]
"""
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art', 'world', 'village')
cols, rows = (int(sys.argv[1]), int(sys.argv[2])) if len(sys.argv) > 2 else (2, 2)
P = np.asarray(Image.open(os.path.join(D, 'ground_plate.png')).convert('RGB')).astype(np.float32)
ph, pw = P.shape[:2]
OV = 420                                            # overlap between neighbouring copies
W, H = pw * cols - OV * (cols - 1), ph * rows - OV * (rows - 1)
canvas = np.zeros((H, W, 3), np.float32)
weight = np.zeros((H, W), np.float32)
rng = np.random.default_rng(4)
for r in range(rows):
    for c in range(cols):
        # each copy starts at a different place in the plate (rolled), so no two neighbours repeat side by side
        tile = np.roll(np.roll(P, int(rng.integers(0, ph)), 0), int(rng.integers(0, pw)), 1)
        y0, x0 = r * (ph - OV), c * (pw - OV)
        # weight: 1 in the middle, falling to 0 across the overlap along a wandering edge (no straight seams)
        yy, xx = np.mgrid[0:ph, 0:pw].astype(np.float32)
        n = ndi.gaussian_filter(rng.random((ph, pw)).astype(np.float32), 40) * 1600 - 800
        d = np.minimum.reduce([xx + (n if c else 1e9), pw - 1 - xx + (n if c < cols - 1 else 1e9),
                               yy + (n if r else 1e9), ph - 1 - yy + (n if r < rows - 1 else 1e9)])
        w = np.clip(d / OV, 0.001, 1) ** 1.5
        canvas[y0:y0 + ph, x0:x0 + pw] += tile * w[..., None]
        weight[y0:y0 + ph, x0:x0 + pw] += w
canvas /= weight[..., None]
# slow drifts of light and cold shade across the whole field
drift = ndi.gaussian_filter(rng.random((H // 8, W // 8)).astype(np.float32), 18)
drift = (drift - drift.mean()) / (drift.std() + 1e-6)
drift = np.asarray(Image.fromarray(((drift * 0.5 + 0.5).clip(0, 1) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)).astype(np.float32) / 255.0
shade = np.array([0.84, 0.88, 0.97], np.float32)
canvas = canvas * (1 - (1 - drift)[..., None] * (1 - shade) * 0.8) + (drift[..., None] - 0.5).clip(0, None) * 18
Image.fromarray(np.clip(canvas, 0, 255).astype(np.uint8)).save(os.path.join(D, 'ground_big.png'))
print('ground_big', (W, H), 'from', cols, 'x', rows, 'plates')
