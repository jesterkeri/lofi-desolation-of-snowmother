"""Level 1's road (snowfield, forest, last clearing): everything the game takes from the 3D world they were painted from.

  blender -b <CLAY>/art_3d/level1_3d/out/world.blend --python tools/art/road_from_3d.py -- <out_dir> [tile ...]

For each tile (its own game camera, 3072 x 2048 game px), at a quarter of that:
  <tile>_ids.png    which object owns each pixel (Workbench, flat colours); 0 = ground
  <tile>.npz        floor: the ground under every screen point, with everything standing on it taken away (0 none, 1 snow, 2 ice);
                    block: the object whose body stands on that ground there (0 = free to walk); height of the ground
  <tile>.json       the objects: id, name, kind
and routes.json: the trodden path and the loop in each tile's game px (from the walk checks), for the camera.
"""
import bpy, sys, os, json, math, csv
import numpy as np
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree
argv = sys.argv[sys.argv.index('--') + 1:]; OUT = argv[0]; TILES = argv[1:] or ['snowfield', 'forest', 'last_clearing']; os.makedirs(OUT, exist_ok=True)
W3 = os.path.dirname(bpy.data.filepath)
frames = json.load(open(os.path.join(W3, 'tile_frames.json')))
GW, GH, STEP = 3072, 2048, 4
s = bpy.context.scene; dg = bpy.context.evaluated_depsgraph_get()
SNOW = ('snowfield_floor', 'forest_floor', 'forest_high_ground', 'last_clearing_floor', 'wind_lip', 'pond_rim', 'pond_shale'); ICE = ('ice_slab', 'pond_water')     # (the water under the slabs' gaps is the ice's too)
ONGROUND = ('tread_', 'scuff_and_grit', 'ground_tear', 'broken_limbs', 'scree_') + SNOW + ICE     # lies on the ground, nobody is stopped by it
ROCK = ('cliff', 'ledge_', 'boulder_', 'outcrop_')


def kind_of(o):
    n, proto = o.name, str(o.get('prototype', ''))
    if n.startswith(ONGROUND):
        return None
    if proto.startswith(('spruce', 'birch', 'twisted', 'dead')) or n.startswith(('Spruce', 'Mother pine', 'Fir ')):
        return 'tree'
    if n.startswith(('dry_bush', 'berry_bush', 'grass')):
        return 'bush'
    if n.startswith(ROCK):
        return 'rock'
    if n.startswith('fire_ring'):
        return 'fire'
    if n.startswith(('hide_tent', 'collapsed_tent', 'fallen_', 'snapped_', 'mammoth_')):
        return 'prop'
    return 'old'                                                   # the village's own things in the shared left quarter


def solid_part(o):
    return not o.name.endswith('_top') and '_top_' not in o.name


shown = [o for o in s.objects if o.type == 'MESH' and not o.hide_render and o.visible_get() and o.data.polygons]
all_rays = {}
for t in TILES:
    cam = s.objects[frames[t]['name']]; R = cam.matrix_world.to_3x3(); right, up, fwd = R @ V((1, 0, 0)), R @ V((0, 1, 0)), R @ V((0, 0, -1))
    ow = cam.data.ortho_scale; oh = ow * GH / GW; c0 = cam.matrix_world.translation

    def px(p):
        d = p - c0; return ((d.dot(right) / ow + .5) * GW, (.5 - d.dot(up) / oh) * GH)
    near = []
    for o in shown:
        b = [px(o.matrix_world @ V(c)) for c in o.bound_box]
        if max(q[0] for q in b) > -60 and min(q[0] for q in b) < GW + 60 and max(q[1] for q in b) > -60 and min(q[1] for q in b) < GH + 200:
            near.append(o)
    ids, objs = {}, []
    for o in near:
        k = kind_of(o)
        if k is None:
            continue
        key = o.get('pair') or o.name
        if key not in ids:
            ids[key] = len(objs) + 1; objs.append(dict(id=ids[key], name=key, kind=k))
    assert len(objs) < 512, len(objs)
    # one tree of triangles for the ground, one for everything that stands on it
    def soup(which):
        vs, fs, own = [], [], []
        for o in near:
            if not which(o):
                continue
            n = len(vs); M = o.matrix_world; vs += [M @ v.co for v in o.data.vertices]
            for f in o.data.polygons:
                fs.append([n + i for i in f.vertices]); own.append(o)
        return (BVHTree.FromPolygons(vs, fs), own) if fs else (None, [])
    gt, gown = soup(lambda o: o.name.startswith(SNOW + ICE))
    st, sown = soup(lambda o: kind_of(o) in ('rock', 'prop', 'fire', 'tree', 'old') and solid_part(o))
    cw, ch = GW // STEP, GH // STEP
    floor = np.zeros((ch, cw), np.uint8); block = np.zeros((ch, cw), np.uint16); high = np.zeros((ch, cw), np.float32)
    down = V((0, 0, -1)); start = c0 - fwd * 40
    for j in range(ch):
        yv = (.5 - (j + .5) / ch) * oh
        for i in range(cw):
            loc, nor, fi, dist = gt.ray_cast(start + right * (((i + .5) / cw - .5) * ow) + up * yv, fwd)
            if loc is None:
                continue
            floor[j, i] = 2 if gown[fi].name.startswith(ICE) else 1; high[j, i] = loc.z
            hit, _, si, _ = st.ray_cast(loc + V((0, 0, 30)), down)
            if hit is not None and hit.z > loc.z + .2:
                o = sown[si]; k = kind_of(o)
                if k == 'tree':                                    # a leaning trunk is only in the way where it is low
                    h2, _, s2, _ = st.ray_cast(loc + V((0, 0, 1.5)), down)
                    if h2 is None or h2.z < loc.z + .25:
                        continue
                    o = sown[s2]
                block[j, i] = ids[o.get('pair') or o.name]
    np.savez_compressed(os.path.join(OUT, t + '.npz'), floor=floor, block=block, high=high)
    json.dump(dict(size=[GW, GH], step=STEP, origin=[round(a * 4 / 3) for a in frames[t]['origin_in_village_px']], objects=objs), open(os.path.join(OUT, t + '.json'), 'w'))
    # the ID picture
    s.render.engine = 'BLENDER_WORKBENCH'; sh = s.display.shading; sh.light, sh.color_type = 'FLAT', 'OBJECT'; sh.show_shadows = sh.show_cavity = sh.show_object_outline = sh.show_specular_highlight = False
    s.display.render_aa = 'OFF'; s.view_settings.view_transform = 'Standard'; s.view_settings.look = 'None'; s.view_settings.exposure = 0; s.render.film_transparent = True; s.render.use_compositing = False
    s.view_layers[0].material_override = None; s.render.image_settings.file_format, s.render.image_settings.color_mode = 'PNG', 'RGBA'
    lin = lambda c: ((c / 7 + .055) / 1.055) ** 2.4 if c / 7 > .04045 else (c / 7) / 12.92
    for o in shown:
        k = kind_of(o); i = ids.get(o.get('pair') or o.name, 0) if k else 0; o.color = (lin(i % 8), lin((i // 8) % 8), lin((i // 64) % 8), 1)
    s.camera = cam; s.render.resolution_x, s.render.resolution_y, s.render.resolution_percentage = GW, GH, 100
    s.render.filepath = os.path.join(OUT, t + '_ids.png'); bpy.ops.render.render(write_still=True)
    print('ROAD', t, len(objs), 'objects, floor %.0f%%, blocked %.0f%% of it' % (100 * (floor > 0).mean(), 100 * (block[floor > 0] > 0).mean()), flush=True)
routes = {}
for t, f in (('snowfield', 'ray_check.csv'), ('forest', 'forest_ray_check.csv'), ('last_clearing', 'last_clearing_ray_check.csv')):
    r = {}
    for row in csv.DictReader(open(os.path.join(W3, f))):
        if float(row['lateral_m']) == 0:
            r.setdefault(row['route'], []).append([float(row['px']) * 4 / 3, float(row['py']) * 4 / 3])
    routes[t] = {k: [[round(a, 1), round(b, 1)] for a, b in v[::12] + v[-1:]] for k, v in r.items()}
json.dump(routes, open(os.path.join(OUT, 'routes.json'), 'w'))
print('ROUTES', {t: {k: len(v) for k, v in r.items()} for t, r in routes.items()})
