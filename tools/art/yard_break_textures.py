"""Projection textures for the 3D breaks (tools/art/yard_break_3d.py): the yard painting, with the snow round each
breakable filled from its nearest painted wood or straw. The painted props don't match the 3D ones post for post, so
a 3D post that sits over painted snow would otherwise fly off striped with snow.

  python tools/art/yard_break_textures.py      -> build/training_yard/proj_<name>.png
"""
import json, os
import numpy as np
from PIL import Image
from scipy import ndimage

GAME = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
B = os.path.join(GAME, 'build', 'training_yard')
paint = np.asarray(Image.open(os.path.join(B, 'painting_2x.png')).convert('RGB'))
d3 = json.load(open(os.path.join(B, '3d', 'yard_3d.json')))
ids = np.asarray(Image.open(os.path.join(B, '3d', 'yard_ids.png')).convert('RGBA'))
lv = np.round(ids[..., :3] / (218.0 / 7.0)).astype(int)
pid = lv[..., 0] + lv[..., 1] * 8 + lv[..., 2] * 64
P = paint.astype(int)
v = P.max(axis=2)
snow = (v > 140) & (P[..., 2] - P[..., 0] > 6)                 # pale and blue-ish: snow, not wood, straw or mud
for p in d3['props']:
    if not p['break']:
        continue
    name = p['break'][0]
    region = ndimage.binary_dilation(pid == p['id'], iterations=40)
    # the prop's own painted pixels: dark wood (the rack), or straw-coloured and dark (sheaves, wadding, the old dummy);
    # everything paler round it (snow, its highlights) takes the colour of the nearest of those
    if p['break'][1] == 'wood':
        own = region & (v < 135)
    else:
        own = region & (((P[..., 0] - P[..., 2]) > 20) | (v < 110))
    fill = region & ~own
    idx = ndimage.distance_transform_edt(~own, return_distances=False, return_indices=True)
    out = paint.copy()
    out[fill] = paint[idx[0][fill], idx[1][fill]]
    Image.fromarray(out).save(os.path.join(B, 'proj_%s.png' % name))
    print('proj', name, int(fill.sum()), 'snow px filled')
