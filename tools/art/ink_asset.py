"""Hades-style ink on a cut-out asset.

Studied on Hades' own screenshots at 1080p: the outline is THIN (about 2 to 3 px), dark, a little heavier on the
underside; forms are carried by flat, crisp-edged dark shadow shapes rather than many lines; edges facing the light
get a thin bright rim; cracks and folds are thin dark strokes. So here:
 1. a thin dark silhouette line, slightly heavier toward the bottom right (away from the sun at the top left)
 2. the darkest shadows flattened into crisp dark shapes (a dark version of their own colour, not black)
 3. thin dark strokes only on the strongest inner edges
 4. a thin light rim on the edges that face the sun

 python tools/art/ink_asset.py <in.png> <out.png> [outline_px] [shadow_pct] [core_pct]

outline_px is in the cut-out's own pixels (the painting's scale: 1672 px = one 1280 px game screen, so 2.6 px here
is about 2 px in the game and 3 px at 1080p).
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

src, dst = sys.argv[1], sys.argv[2]
OUT_PX = float(sys.argv[3]) if len(sys.argv) > 3 else 2.6
SHADOW_PCT = float(sys.argv[4]) if len(sys.argv) > 4 else 38.0   # share of the object in flat shadow (percent)
CORE_PCT = float(sys.argv[5]) if len(sys.argv) > 5 else 12.0     # share in the near-ink core
SKIRT_PATH = sys.argv[6] if len(sys.argv) > 6 and sys.argv[6] != '-' else None   # the ground round its base
PLATE_RAW = sys.argv[7] if len(sys.argv) > 7 else None                         # grade to match this plate
INK = np.array([24, 26, 38], np.float32)
RIM = np.array([236, 242, 250], np.float32)
TO_SUN = np.array([-0.6, -0.8])                  # (x, y) on screen

im = np.asarray(Image.open(src).convert('RGBA')).astype(np.float32)
pad = 8
rgb = np.pad(im[..., :3], ((pad, pad), (pad, pad), (0, 0)), mode='edge')
a = np.pad(im[..., 3] / 255.0, pad)
solid = a > 0.5
yy, xx = np.mgrid[-pad:pad + 1, -pad:pad + 1]


def disc(r, ox=0.0, oy=0.0):
    return ((xx - ox) ** 2 + (yy - oy) ** 2) <= r * r


# 1. thin silhouette, a touch heavier on the underside
grown = ndi.binary_dilation(solid, structure=disc(OUT_PX)) | ndi.binary_dilation(solid, structure=disc(OUT_PX * 0.9, OUT_PX * 0.35, OUT_PX * 0.55))
ring = ndi.gaussian_filter((grown & ~solid).astype(np.float32), 0.55)
# no outline where the object meets the ground: fade it out over the bottom 40 px of each column
cols = np.where(solid.any(axis=0), solid.shape[0] - 1 - np.argmax(solid[::-1], axis=0), -1)
yy_ = np.arange(solid.shape[0])[:, None]
ring = ring * np.clip((cols[None, :] - yy_) / 40.0, 0, 1) * 0.85

lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
inner = ndi.binary_erosion(solid, iterations=2)

# 2. the "ink" of Hades is its shading (the director: "the inking isnt neccesarily lines but how dark shades are applied
#    to assets"): the shadow side of every big form becomes a flat, crisp-edged dark shape, the deepest part of it
#    almost ink; the lit side stays painted. Shapes come from the brightness of the big forms (smoothed), cleaned of
#    specks so they read as bold shapes, with a hard edge between light and shadow.
big = ndi.gaussian_filter(lum, 3.0)


def shapes(pct, min_px):
    t = np.percentile(big[inner], pct) if inner.any() else 0
    m = (big < t) & inner
    m = ndi.binary_closing(ndi.binary_opening(m, iterations=2), iterations=2)
    lab, n = ndi.label(m)
    if n:
        sizes = ndi.sum(m, lab, range(1, n + 1))
        m = np.isin(lab, np.nonzero(sizes >= min_px)[0] + 1)
    return ndi.gaussian_filter(m.astype(np.float32), 0.6)


shadow = shapes(SHADOW_PCT, 220)
core = shapes(CORE_PCT, 120) * shadow
lines = np.zeros_like(lum)                       # no inner lines: Hades carries form with shade, not strokes

# 4. thin bright rim where the edge faces the sun
ab = ndi.gaussian_filter(a, 1.5)
gy, gx = np.gradient(ab)
out_n = -np.stack([gx, gy], -1)                  # outward normal (alpha falls off outward)
n = np.linalg.norm(out_n, axis=-1) + 1e-6
facing = (out_n[..., 0] * TO_SUN[0] + out_n[..., 1] * TO_SUN[1]) / n
band = solid & ~ndi.binary_erosion(solid, iterations=2)
rim = ndi.gaussian_filter((band & (facing > 0.35)).astype(np.float32), 0.5)

out = rgb.copy()
ENV_SHADOW = np.array([72, 84, 116], np.float32)                           # the snow's own cold shadow blue
shade_tone = rgb * 0.5 + ENV_SHADOW * 0.3                                   # shadows take the environment's light
out = out * (1 - shadow[..., None] * 0.6) + shade_tone * (shadow[..., None] * 0.6)
out = out * (1 - core[..., None] * 0.45) + (ENV_SHADOW * 0.45) * (core[..., None] * 0.45)
out = out * (1 - (rim * 0.45)[..., None]) + RIM * (rim * 0.45)[..., None]
cover = ring * (1 - a)
out = out * (1 - cover[..., None]) + INK * cover[..., None]
alpha = np.maximum(a, ring)
# the skirt (the painting's own ground round the base) goes underneath, feathered
if SKIRT_PATH:
    sk = np.asarray(Image.open(SKIRT_PATH).convert('RGBA')).astype(np.float32)
    sk_rgb = np.pad(sk[..., :3], ((pad, pad), (pad, pad), (0, 0)), mode='edge')
    sk_a = np.pad(sk[..., 3] / 255.0, pad)
    out = out * alpha[..., None] + sk_rgb * (sk_a * (1 - alpha))[..., None]
    alpha = alpha + sk_a * (1 - alpha)
    out = out / np.maximum(alpha, 1e-4)[..., None] * (alpha > 0)[..., None] + out * (alpha <= 0)[..., None]
# grade like the ground plate (tools/art/make_village_ground.py calms it): same softening and pull to the snow
if PLATE_RAW:
    pm = np.asarray(Image.open(PLATE_RAW).convert('RGB')).astype(np.float32)
    pb = ndi.gaussian_filter(pm, (7, 7, 0)); pmean = (pb + (pm - pb) * 0.7).reshape(-1, 3).mean(axis=0)
    ob = np.stack([ndi.gaussian_filter(out[..., c], 7) for c in range(3)], -1)
    out = ob + (out - ob) * 0.8
    out = pmean + (out - pmean) * 0.85
    out = out * 0.9 + np.array([214, 222, 233], np.float32) * 0.1
res = np.dstack([np.clip(out, 0, 255), np.clip(alpha * 255, 0, 255)]).astype(np.uint8)
Image.fromarray(res).save(dst)
print('inked', dst, 'pad', pad)
