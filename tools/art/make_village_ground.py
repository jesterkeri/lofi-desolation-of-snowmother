"""The village ground plate: ChatGPT's empty ground (the v4 painting with every object removed) set into its
extended version, then calmed so the floor stays quiet (Hades: the floor never competes with the fight).

  python tools/art/make_village_ground.py <village_ground_v1.webp> <village_ground_v1_extended.webp> [x y scale]

x y scale: where the first plate sits inside the extended one (found by cross-correlation: 228 120 0.725).
Writes art/world/village/ground_plate.png at the painting's scale (1672 px = one 1280 px game screen) and
ground_plate_raw.png (not calmed) for comparison.
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

a = Image.open(sys.argv[1]).convert('RGB')
b = Image.open(sys.argv[2]).convert('RGB')
x, y, s = (float(v) for v in sys.argv[3:6]) if len(sys.argv) > 5 else (228, 120, 0.725)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art', 'world', 'village')
os.makedirs(OUT, exist_ok=True)

k = 1.0 / s                                         # bring the extended plate up to the first plate's scale
big = b.resize((int(round(b.width * k)), int(round(b.height * k))), Image.LANCZOS)
ox, oy = int(round(x * k)), int(round(y * k))
# feathered paste: the sharp first plate in the middle, fading into the extended one over 90 px
m = Image.new('L', a.size, 0)
mm = np.zeros((a.height, a.width), np.float32)
f = 90.0
yy, xx = np.mgrid[0:a.height, 0:a.width]
d = np.minimum.reduce([xx, a.width - 1 - xx, yy, a.height - 1 - yy]).astype(np.float32)
mm = np.clip(d / f, 0, 1); mm = mm * mm * (3 - 2 * mm)
m = Image.fromarray((mm * 255).astype(np.uint8))
big.paste(a, (ox, oy), m)
big.save(os.path.join(OUT, 'ground_plate_raw.png'))

# calm: keep the big shapes, halve the busy small pattern, nudge toward the palette's snow
A = np.asarray(big).astype(np.float32)
blur = np.asarray(big.filter(ImageFilter.GaussianBlur(7))).astype(np.float32)
calm = blur + (A - blur) * 0.7
mean = calm.reshape(-1, 3).mean(axis=0)
calm = mean + (calm - mean) * 0.85
snow = np.array([214, 222, 233], np.float32)
calm = calm * 0.9 + snow * 0.1
Image.fromarray(np.clip(calm, 0, 255).astype(np.uint8)).save(os.path.join(OUT, 'ground_plate.png'))
print('ground plate', big.size, 'first plate at', (ox, oy), '->', os.path.abspath(OUT))
