"""Data for building a village asset in 3D from its one painted view (art_3d/world/asset3d.py does the Blender part).
From the cut-out (tools/art/cut_village_asset.py: its alpha is the object's outline in the painting) this writes a
grid of samples over the outline in PLATE pixels (the painting sits at PLATE_OFFSET inside the ground plate), each
with its distance to the outline's edge, and for every column the lowest outline pixel (where it meets the ground).

 python tools/art/asset3d_prep.py <cutout.png> <top_left_x> <top_left_y> <out.npz> [step]
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

PLATE_OFFSET = np.array([314, 166])
src, tlx, tly, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
step = int(sys.argv[5]) if len(sys.argv) > 5 else 3
a = np.asarray(Image.open(src).convert('RGBA'))[..., 3] > 127
a = ndi.binary_fill_holes(a)
dist = ndi.distance_transform_edt(a)
h, w = a.shape
ys = np.arange(0, h, step); xs = np.arange(0, w, step)
inside = a[np.ix_(ys, xs)]
d = dist[np.ix_(ys, xs)]
bottom = np.where(a.any(axis=0), h - 1 - np.argmax(a[::-1], axis=0), -1)[xs]   # lowest outline pixel per column
ox, oy = tlx + PLATE_OFFSET[0], tly + PLATE_OFFSET[1]
np.savez(out, gx=(xs + ox).astype(np.float32), gy=(ys + oy).astype(np.float32), inside=inside,
         dist=d.astype(np.float32), dmax=np.float32(dist.max()), bottom=(bottom + oy).astype(np.float32),
         paint_tl=np.array([tlx, tly], np.float32), size=np.array([w, h], np.float32))
print('prep', out, 'grid', inside.shape, 'inside', int(inside.sum()), 'dmax', round(float(dist.max()), 1))
