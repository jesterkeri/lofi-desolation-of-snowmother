"""Bake each 3D asset's ground into the village plate: the painting's own ground round its base (the band from
tools/art/cut_village_asset.py, so the ground matches the asset) and its cast shadow (art_3d/world/asset3d.py,
multiplied). Baked into the plate so the snow simulation's footprints still show right up to the asset.

  python tools/art/bake_village_ground.py

Reads art/world/village/ground_plate.png (the clean, calmed plate) and the assets listed below; writes
art/world/village/ground_plate_baked.png, which tools/build_village.gd uses.
"""
import os, json
import numpy as np
from PIL import Image

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art', 'world', 'village')
PLATE_OFFSET = (314, 166)
# name, band top-left in painting px (from the cut), 3D render crop (plate px) is in <name>_3d.json
ASSETS = [('boulder', (322, 0))]

plate = Image.open(os.path.join(D, 'ground_plate.png')).convert('RGBA')
for name, band_tl in ASSETS:
    band = Image.open(os.path.join(D, name + '_skirt.png')).convert('RGBA')
    plate.alpha_composite(band, (band_tl[0] + PLATE_OFFSET[0], band_tl[1] + PLATE_OFFSET[1]))
    info = json.load(open(os.path.join(D, name + '_3d.json')))
    x0, y0, x1, y1 = info['crop_plate_px']
    sh = np.asarray(Image.open(os.path.join(D, name + '_shadow.png')).convert('RGB')).astype(np.float32) / 255.0
    P = np.asarray(plate).astype(np.float32)
    P[y0:y0 + sh.shape[0], x0:x0 + sh.shape[1], :3] *= sh
    plate = Image.fromarray(np.clip(P, 0, 255).astype(np.uint8))
plate.convert('RGB').save(os.path.join(D, 'ground_plate_baked.png'))
print('baked', [a[0] for a in ASSETS])
