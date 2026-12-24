"""Cut one asset out of the village painting, using ChatGPT's empty-ground version of the same picture: where the
two differ is the object.

 python tools/art/cut_village_asset.py <painting.webp> <empty_ground.webp> <name> <seed_x> <seed_y> <x0> <y0> <x1> <y1> [poly]

seed: a pixel inside the object; x0 y0 x1 y1: a box the object stays inside (keeps neighbours out).
Writes art/world/village/<name>.png (RGBA, cropped) and prints its top-left in painting pixels, for placement.
"""
import os, sys, json
import numpy as np
from PIL import Image, ImageFilter

paint, ground, name = sys.argv[1], sys.argv[2], sys.argv[3]
sx, sy, x0, y0, x1, y1 = (int(v) for v in sys.argv[4:10])
POLY = None                       # optional rough outline (painting px, "x,y,x,y,..."): the cut never goes past it
if len(sys.argv) > 10:
    v = [float(t) for t in sys.argv[10].split(',')]
    POLY = list(zip(v[0::2], v[1::2]))
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art', 'world', 'village')
P = Image.open(paint).convert('RGB')
A = np.asarray(P).astype(np.float32)
G = np.asarray(Image.open(ground).convert('RGB')).astype(np.float32)

from scipy import ndimage as ndi
diff = np.abs(A - G).mean(axis=2)
diff = ndi.gaussian_filter(diff, 2.0)
box = np.zeros(diff.shape, bool); box[y0:y1, x0:x1] = True
m = (diff > 30) & box
# close the gaps (snow and grey rock on the object that look like the ground behind it), fill holes,
# keep the piece the seed is in (or the biggest piece in the box), then open to drop thin bits of changed ground
m = ndi.binary_closing(m, structure=np.ones((3, 3)), iterations=8)
m = ndi.binary_fill_holes(m)
lab, n = ndi.label(m)
k = lab[sy, sx]
if k == 0:
    sizes = ndi.sum(m, lab, range(1, n + 1)); k = int(np.argmax(sizes)) + 1
m = lab == k
m = ndi.binary_opening(m, structure=np.ones((3, 3)), iterations=3)
m = ndi.binary_fill_holes(m)
lab, n = ndi.label(m); k = lab[sy, sx] or (int(np.argmax(ndi.sum(m, lab, range(1, n + 1)))) + 1)
m = lab == k
if POLY:
    from PIL import ImageDraw
    pm = Image.new('L', (A.shape[1], A.shape[0]), 0)
    ImageDraw.Draw(pm).polygon(POLY, fill=255)
    poly_m = np.asarray(pm) > 0
    m = m & poly_m
    m = m | ndi.binary_erosion(poly_m, iterations=8)     # trust the traced outline inside (roof snow looks like ground)
    m = ndi.binary_fill_holes(m)
m = ndi.binary_erosion(m, iterations=1)
mask = ndi.gaussian_filter(m.astype(np.float32) * 255, 1.2)
# the skirt: a feathered band of the painting's own ground round the bottom of the object (snow piled against it, its shadow, melt water), so it sits IN
# the snow instead of on top of it. Only round the lower part, fading out over SKIRT px.
SKIRT = 70.0
dist = ndi.distance_transform_edt(~m)
others = ndi.binary_closing((diff > 40), iterations=4) & ~ndi.binary_dilation(m, iterations=4)
others = ndi.binary_opening(others, iterations=3)
others = ndi.binary_dilation(others, iterations=8)                 # neighbours (huts, rocks) stay out of the band
skirt = np.clip(1 - dist / SKIRT, 0, 1) ** 1.3 * (~m) * (~others)
skirt = ndi.gaussian_filter(skirt, 3.0) * (~m)
bd = ndi.distance_transform_edt(box > 0)            # never a straight edge where the box stops
skirt = skirt * np.clip(bd / 30.0, 0, 1)
skirt_a = np.clip(skirt * 255, 0, 255)
ys, xs = np.nonzero((mask > 10) | (skirt_a > 10))
bx0, by0, bx1, by1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
rgba = np.dstack([A, mask.astype(np.float32)])[by0:by1, bx0:bx1]
Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8)).save(os.path.join(OUT, name + '.png'))
sk = np.dstack([A, skirt_a])[by0:by1, bx0:bx1]
Image.fromarray(np.clip(sk, 0, 255).astype(np.uint8)).save(os.path.join(OUT, name + '_skirt.png'))
info = {'name': name, 'top_left': [int(bx0), int(by0)], 'size': [int(bx1 - bx0), int(by1 - by0)]}
print(json.dumps(info))
