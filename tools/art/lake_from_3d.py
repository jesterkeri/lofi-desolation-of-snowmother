"""The ice of the open land's lake, or of the small pond in the snowfield, slab by slab, from the 3D it was painted from (the painted
cracks lie on these slabs).

  blender -b <CLAY>/art_3d/level1_open/out/world.blend --python tools/art/lake_from_3d.py -- <out.json>
  blender -b <CLAY>/art_3d/level1_pass/out/world.blend --python tools/art/lake_from_3d.py -- <out.json> pond

For every slab: its outline as it shows on the map (world game px), its middle, and which slabs it touches."""
import bpy, json, os, sys
import numpy as np
from mathutils import Vector as V
argv = sys.argv[sys.argv.index('--') + 1:]; out = os.path.abspath(argv[0]); s = bpy.context.scene; GW, GH = 3072, 2048
if argv[1:] == ['pond']: NAME, cam, (ox, oy) = 'ice_slab_', s.objects['Game camera (snowfield tile)'], (4224, 384)
else: f = json.load(open(os.path.join(os.path.dirname(bpy.data.filepath), 'tile_frames.json')))['thaw_5']; NAME, cam, (ox, oy) = 'ice_slab_lake', s.objects[f['name']], f['origin_in_game_px']
R = cam.matrix_world.to_3x3(); right, up = R @ V((1, 0, 0)), R @ V((0, 1, 0)); c0 = cam.matrix_world.translation; ow = cam.data.ortho_scale; oh = ow * GH / GW
px = lambda p: (ox + ((p - c0).dot(right) / ow + .5) * GW, oy + (.5 - (p - c0).dot(up) / oh) * GH)
slabs = []
for o in sorted((o for o in s.objects if o.type == 'MESH' and o.name.startswith(NAME)), key=lambda o: o.name):
    # the top: every edge that belongs to only one face among those that look up
    M = o.matrix_world; N = M.to_3x3(); tops = [q for q in o.data.polygons if (N @ q.normal).normalized().z > .5]; zt = max((M @ q.center).z for q in tops); tops = [q for q in tops if (M @ q.center).z > zt - .12]; count = {}
    for q in tops:
        v = list(q.vertices)
        for a, b in zip(v, v[1:] + v[:1]): count.setdefault((min(a, b), max(a, b)), []).append((a, b))
    nxt = dict(e[0] for e in count.values() if len(e) == 1); start = next(iter(nxt)); ring = [start]
    while nxt.get(ring[-1], start) != start and len(ring) < 400: ring.append(nxt[ring[-1]])
    pts = [px(M @ o.data.vertices[i].co) for i in ring]; slabs.append(dict(name=o.name, outline=[[round(x, 1), round(y, 1)] for x, y in pts], middle=[round(float(np.mean([p[0] for p in pts])), 1), round(float(np.mean([p[1] for p in pts])), 1)]))
near = lambda a, b: min(((x - u) ** 2 + (y - v) ** 2) for x, y in a for u, v in b) ** .5
def dense(p): return [(p[i][0] + (p[(i + 1) % len(p)][0] - p[i][0]) * k / 6, p[i][1] + (p[(i + 1) % len(p)][1] - p[i][1]) * k / 6) for i in range(len(p)) for k in range(6)]
d = [dense(q['outline']) for q in slabs]
for i, q in enumerate(slabs): q['touches'] = [slabs[j]['name'] for j in range(len(slabs)) if j != i and near(d[i], d[j]) < 16]
json.dump(slabs, open(out, 'w'))
area = lambda p: abs(sum(p[i][0] * p[(i + 1) % len(p)][1] - p[(i + 1) % len(p)][0] * p[i][1] for i in range(len(p)))) / 2
print('LAKE', len(slabs), 'slabs, points', [len(q['outline']) for q in slabs], 'area px2 %.0f..%.0f' % (min(area(q['outline']) for q in slabs), max(area(q['outline']) for q in slabs)), 'neighbours', [len(q['touches']) for q in slabs])
