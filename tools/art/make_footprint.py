"""Stamps for the snow simulation (scripts/world/snow_trail.gd).
Red = how deep the snow is pressed, green = snow pushed up into a rim. Black = untouched.

  python tools/art/make_footprint.py

art/fx/footprint_mask.png  a RIGHT yeti foot pointing up (toes at the top; the left foot is this mirrored):
                           broad sole with the arch on the inside, deep round heel, four toe pads with ridges of
                           snow between them, short claw dents ahead of the toes, and a rim of snow pushed out
                           round it, heaviest in front of the toes (the push-off)
art/fx/crater_mask.png     the slam: a deep bowl and a wide ring of thrown snow
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art', 'fx')
os.makedirs(OUT, exist_ok=True)
W, H = 384, 576                     # drawn at 3x, then scaled to 128 x 192


def blur(im, r):
    return im.filter(ImageFilter.GaussianBlur(r))


# depth (red)
dep = Image.new('L', (W, H), 0)
d = ImageDraw.Draw(dep)
d.ellipse([86, 190, 300, 500], fill=200)                 # the sole
d.ellipse([110, 380, 276, 548], fill=255)                # the heel, pressed deepest
d.ellipse([96, 250, 150, 420], fill=140)                 # the arch (inside edge) presses less
toes = ((104, 160, 44), (166, 124, 46), (232, 126, 45), (288, 166, 40))
for cx, cy, r in toes:
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=235)
dep = blur(dep, 14)  # soft: the toes only just show
# a little packed texture inside the print (crumbs, the sole's creases)
rng = np.random.default_rng(7)
grain = np.asarray(blur(Image.fromarray((rng.random((H, W)) * 255).astype(np.uint8)), 3)).astype(np.float32)
D = np.asarray(dep).astype(np.float32)
D = np.clip(D * (0.9 + 0.2 * (grain / 255.0)), 0, 255)
dep = Image.fromarray(D.astype(np.uint8))

# rim (green): a ring just outside the print, heavier at the toes
inside = dep.point(lambda v: 255 if v > 40 else 0)
grown = inside.filter(ImageFilter.MaxFilter(31))
ring = ImageChops.subtract(grown, inside)
yy = np.linspace(1.0, 0.45, H)[:, None]                 # top (toes) heavier than the heel
R = np.asarray(blur(ring, 7)).astype(np.float32) * yy * 0.75
rim = Image.fromarray(np.clip(R, 0, 255).astype(np.uint8))

out = Image.merge('RGB', (dep, rim, Image.new('L', (W, H), 0))).resize((128, 192), Image.LANCZOS)
out.save(os.path.join(OUT, 'footprint_mask.png'))

# crater: deep bowl, wide thrown ring
S = 384
yy, xx = np.mgrid[0:S, 0:S]
r = np.hypot(xx - (S - 1) / 2, yy - (S - 1) / 2) / (S / 2)
bowl = np.clip(1 - (r / 0.62) ** 2, 0, 1) ** 0.7
ring = np.exp(-((r - 0.72) / 0.11) ** 2) * 0.7
noise = np.asarray(blur(Image.fromarray((np.random.default_rng(3).random((S, S)) * 255).astype(np.uint8)), 5)) / 255.0
ring *= 0.7 + 0.6 * noise
img = Image.merge('RGB', [Image.fromarray((np.clip(bowl, 0, 1) * 255).astype(np.uint8)),
                          Image.fromarray((np.clip(ring, 0, 1) * 255).astype(np.uint8)),
                          Image.new('L', (S, S), 0)]).resize((128, 128), Image.LANCZOS)
img.save(os.path.join(OUT, 'crater_mask.png'))
print('masks ->', os.path.abspath(OUT))
