"""Terrain textures for the village, sampled from the approved village painting so the ground matches it.

the director 5 Dec: build the village from the ChatGPT v4 painting, "follow the hades design language", "start with terrain
then build assets one by one". Hades builds rooms from painted tiles and props: a quiet floor, detail at the edges.

 python tools/art/make_village_terrain.py <village_concept_chatgpt_v4.webp>

Writes into art/world/village/:
 snow_tile.png seamless snow (a clean patch of the painting's floor, cross-faded so it tiles)
 trail_strip.png a trodden trail strip for a Line2D: darker packed snow, soft edges, tiles along its length
 bank_tile.png lighter, smoother snow for the raised banks round the clearing
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art', 'world', 'village')
os.makedirs(OUT, exist_ok=True)
im = Image.open(SRC).convert('RGB')
A = np.asarray(im).astype(np.float32)


def seamless(a):
    """Cross-fade a patch with itself rolled by half, weighted to the centre, so its edges meet when tiled."""
    h, w = a.shape[:2]
    r = np.roll(np.roll(a, h // 2, 0), w // 2, 1)
    y = np.minimum(np.arange(h), h - 1 - np.arange(h)) / (h / 2)
    x = np.minimum(np.arange(w), w - 1 - np.arange(w)) / (w / 2)
    m = np.clip(np.minimum.outer(y, x) * 2.2, 0, 1)[..., None]
    m = m * m * (3 - 2 * m)
    return a * m + r * (1 - m)


def despeckle(a):
    """Paint out the few small stones and brown flecks (so they don't repeat across the tiled floor), keeping the
    painted strokes: only clearly dark or brown pixels are replaced, filled from the snow around them."""
    lum = a.mean(axis=2)
    m = ((lum < 112) | ((a[..., 0] > a[..., 2] - 2) & (lum < 185))).astype(np.uint8) * 255
    m = np.asarray(Image.fromarray(m).filter(ImageFilter.MaxFilter(5))).astype(np.float32) / 255
    keep = 1 - m
    def blur(x, r=6):
        return np.asarray(Image.fromarray(np.clip(x, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))).astype(np.float32)
    num = np.dstack([blur(a[..., c] * keep) for c in range(3)])
    den = blur(keep * 255)[..., None] / 255 + 1e-3
    fill = num / den
    soft = np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5))).astype(np.float32)[..., None] / 255
    return a * (1 - soft) + fill * soft


def synth(src, w, h, n, seed):
    """A big floor tile with no grid: soft-edged patches of the painting's snow dropped at random over each other
    (later ones on top), wrapping round the edges so the result tiles seamlessly. Patches keep their direction, so
    the painted strokes all still lean the same way."""
    rng = np.random.default_rng(seed)
    canvas = np.empty((h, w, 3), np.float32); canvas[:] = src.reshape(-1, 3).mean(axis=0)
    sh, sw = src.shape[:2]
    for _ in range(n):
        ph, pw = int(rng.integers(150, 215)), int(rng.integers(210, 300))
        y0, x0 = int(rng.integers(0, sh - ph)), int(rng.integers(0, sw - pw))
        patch = src[y0:y0 + ph, x0:x0 + pw]
        yy, xx = np.mgrid[0:ph, 0:pw]
        d = np.sqrt(((yy - (ph - 1) / 2) / (ph / 2)) ** 2 + ((xx - (pw - 1) / 2) / (pw / 2)) ** 2)
        m = np.clip((1 - d) / 0.45, 0, 1); m = (m * m * (3 - 2 * m))[..., None]
        ty, tx = int(rng.integers(0, h)), int(rng.integers(0, w))
        for oy in (0, -h, h):
            for ox in (0, -w, w):
                y1, x1 = ty + oy, tx + ox
                ya, yb = max(y1, 0), min(y1 + ph, h); xa, xb = max(x1, 0), min(x1 + pw, w)
                if ya >= yb or xa >= xb:
                    continue
                pm = m[ya - y1:yb - y1, xa - x1:xb - x1]; pp = patch[ya - y1:yb - y1, xa - x1:xb - x1]
                canvas[ya:yb, xa:xb] = canvas[ya:yb, xa:xb] * (1 - pm) + pp * pm
    return canvas


# 1. snow: patches of the open floor left of the fire (stones painted out), built into a big seamless tile
src = despeckle(A[650:900, 400:720])
snow = synth(src, 1536, 1024, 170, 5)
# calm it (Hades keeps the floor quiet): soften the strokes a little toward a blurred copy
soft = np.asarray(Image.fromarray(np.clip(snow, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5))).astype(np.float32)
snow = snow * 0.62 + soft * 0.38
Image.fromarray(np.clip(snow, 0, 255).astype(np.uint8)).save(os.path.join(OUT, 'snow_tile.png'))

# 2. banks: the same snow, lighter and calmer (blurred strokes), for the raised lip round the clearing
bank = Image.fromarray(np.clip(snow, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.6))
b = np.asarray(bank).astype(np.float32)
b = b * 0.75 + np.array([238, 242, 247], np.float32) * 0.25
Image.fromarray(np.clip(b, 0, 255).astype(np.uint8)).save(os.path.join(OUT, 'bank_tile.png'))

# 3. trail: packed, slightly dirty snow; alpha fades at both edges (across the strip), tiles along x
th, tw = 128, 256
patch = seamless(A[660:660 + th, 420:420 + tw])
lum = patch.mean(axis=2, keepdims=True)
dirt = np.array([132, 140, 156], np.float32)                       # trodden snow: greyer, a little darker
trail = patch * 0.55 + dirt * 0.25 + lum * 0.2
v = np.abs(np.arange(th) - (th - 1) / 2) / ((th - 1) / 2)          # 0 in the middle .. 1 at the edges
alpha = np.clip((1 - v) / 0.55, 0, 1)
alpha = alpha * alpha * (3 - 2 * alpha) * 0.85
rng = np.random.default_rng(3)
noise = np.asarray(Image.fromarray((rng.random((th // 8, tw // 8)) * 255).astype(np.uint8)).resize((tw, th), Image.BICUBIC)) / 255.0
noise = (noise + np.roll(noise, tw // 2, 1)) / 2                   # keep it tileable along x
alpha = np.clip(alpha[:, None] * (0.75 + 0.5 * noise), 0, 1)
rgba = np.dstack([np.clip(trail, 0, 255), alpha * 255]).astype(np.uint8)
Image.fromarray(rgba).save(os.path.join(OUT, 'trail_strip.png'))
print('terrain textures ->', os.path.abspath(OUT))
