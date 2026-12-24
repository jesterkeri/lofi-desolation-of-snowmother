"""Make the dialogue box's brush textures (white on transparent, tinted in Godot per speaker).

  python tools/art/make_ui_brush.py [seed]

art/ui/brush_stroke.png   a torn dry-brush stroke: blunt where the brush lands, bristle streaks and gaps that
                          thin out and split toward the tail (the highlight behind the name tab)
art/ui/ink_splatter.png   an ink blot with flung droplets and streaks (the accent at the box's end)
Drawn at 2x and scaled down, so the edges stay soft.
"""
import os, sys, math
import numpy as np
from PIL import Image

seed = int(sys.argv[1]) if len(sys.argv) > 1 else 7
rng = np.random.default_rng(seed)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art', 'ui')
os.makedirs(OUT, exist_ok=True)


def smooth_noise(n, knots, rng):
    """1-D value noise in 0..1 over n samples, `knots` control points, cosine-eased."""
    k = rng.random(knots + 1)
    x = np.linspace(0, knots, n)
    i = np.floor(x).astype(int).clip(0, knots - 1)
    t = x - i
    t = (1 - np.cos(t * math.pi)) / 2
    return k[i] * (1 - t) + k[i + 1] * t


def save(a, name, size):
    a = np.clip(a, 0, 1)
    img = Image.new('RGBA', (a.shape[1], a.shape[0]), (255, 255, 255, 0))
    img.putalpha(Image.fromarray((a * 255).astype(np.uint8)))
    img = img.resize(size, Image.LANCZOS)
    img.save(os.path.join(OUT, name))
    print('wrote', name, img.size)


def brush_stroke(W=2048, H=384):
    a = np.zeros((H, W))
    L0, L1 = int(W * 0.03), int(W * 0.97)
    xs = np.arange(L0, L1)
    u = (xs - L0) / (L1 - L0)                                   # 0 where the brush lands, 1 at the tail
    centre = H * 0.5 + H * 0.06 * np.sin(u * math.pi * 0.9 + 0.3) + (smooth_noise(len(xs), 5, rng) - 0.5) * H * 0.05
    half = H * 0.30 * np.clip(u / 0.05, 0, 1) ** 0.5 * (1 - 0.55 * u ** 1.6)   # quick landing, slow taper
    n = 110
    for b in range(n):
        o = (b + rng.random()) / n * 2 - 1                       # place across the width
        start = rng.random() * 0.05
        edge = abs(o)
        end = 1 - rng.random() * (0.08 + 0.45 * edge ** 2)       # outer bristles run out first: split tail
        thick = rng.uniform(2.0, 5.5)
        alpha = rng.uniform(0.55, 1.0)
        dry = smooth_noise(len(xs), int(rng.integers(10, 40)), rng)
        wob = (smooth_noise(len(xs), int(rng.integers(4, 12)), rng) - 0.5) * 6
        thresh = 0.12 + 0.55 * u ** 2.2 + 0.25 * edge ** 3       # more gaps toward the tail and the edges
        on = (u >= start) & (u <= end) & (dry > thresh)
        ys = centre + o * half + wob
        for j in np.nonzero(on)[0]:
            y0, y1 = int(ys[j] - thick / 2), int(math.ceil(ys[j] + thick / 2))
            if 0 <= y0 and y1 < H:
                a[y0:y1, xs[j]] = np.maximum(a[y0:y1, xs[j]], alpha)
    # flecks thrown off the edges and past the tail
    for _ in range(70):
        uu = rng.random() ** 0.6
        x = int(L0 + uu * (L1 - L0) + rng.normal(0, 20))
        side = rng.choice([-1, 1])
        y = int(H * 0.5 + side * H * rng.uniform(0.28, 0.42))
        r = rng.uniform(1.5, 5)
        yy, xx = np.ogrid[:H, :W]
        a = np.maximum(a, ((xx - x) ** 2 + (yy - y) ** 2 <= r * r) * rng.uniform(0.6, 1))
    save(a, 'brush_stroke.png', (W // 2, H // 2))


def ink_splatter(S=1024):
    a = np.zeros((S, S))
    yy, xx = np.ogrid[:S, :S]
    c = S / 2
    ang = np.arctan2(yy - c, xx - c)
    dist = np.hypot(yy - c, xx - c)
    # central blot with a lumpy edge
    lump = np.zeros_like(ang)
    for k, amp in ((3, 0.18), (5, 0.12), (9, 0.08), (17, 0.05)):
        lump += amp * np.sin(k * ang + rng.random() * 6.28)
    a = np.maximum(a, (dist < S * 0.17 * (1 + lump)).astype(float))
    # flung droplets: bigger near the blot, smaller and sparser further out
    for _ in range(140):
        th = rng.random() * 6.28
        d = S * (0.2 + rng.random() ** 1.7 * 0.28)
        r = max(2.0, S * 0.035 * (1 - (d / S - 0.2) / 0.3) * rng.uniform(0.3, 1))
        x, y = c + math.cos(th) * d, c + math.sin(th) * d
        a = np.maximum(a, ((xx - x) ** 2 + (yy - y) ** 2 <= r * r).astype(float))
    # a few streaks shot straight out
    for _ in range(9):
        th = rng.random() * 6.28
        d0, d1 = S * 0.15, S * rng.uniform(0.3, 0.46)
        w0 = S * rng.uniform(0.012, 0.025)
        for t in np.linspace(0, 1, 160):
            d = d0 + (d1 - d0) * t
            r = w0 * (1 - t) + 1.5
            x, y = c + math.cos(th) * d, c + math.sin(th) * d
            a = np.maximum(a, ((xx - x) ** 2 + (yy - y) ** 2 <= r * r).astype(float))
    save(a, 'ink_splatter.png', (S // 2, S // 2))


brush_stroke()
ink_splatter()
