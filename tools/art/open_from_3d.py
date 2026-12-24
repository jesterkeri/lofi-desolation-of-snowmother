"""Level 1's open land (thaw_1..6, spires_1..6) and the way out of the training yard (gate, pass): everything the game takes from the
3D worlds they were painted from. The same as road_from_3d.py (the road), for the worlds of art_3d/level1_open and art_3d/level1_pass.

  blender -b <CLAY>/art_3d/level1_open/out/world.blend --python tools/art/open_from_3d.py -- <out_dir> [tile ...]
  blender -b <CLAY>/art_3d/level1_pass/out/world.blend --python tools/art/open_from_3d.py -- <out_dir> gate pass

For each tile (its own game camera, 3072 x 2048 game px), at a quarter of that:
  <tile>_ids.png    which object owns each pixel (Workbench, flat colours); 0 = ground
  <tile>.npz        floor: the ground under every screen point, with everything standing on it taken away (0 none, 1 ground, 2 ice);
                    block: the object whose body stands on that ground there (0 = free to walk); height of the ground
  <tile>.json       the objects: id, name, kind
  gate_ice_ids.png  the gate once more with Ullr's ice in it (1 = the ice, block by block: 1 to 12)
"""
import bpy, sys, os, json, math, time
import numpy as np
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree
argv = sys.argv[sys.argv.index('--') + 1:]; OUT = os.path.abspath(argv[0]); TILES = argv[1:] or ['thaw_%d' % i for i in range(1, 7)] + ['spires_%d' % i for i in range(1, 7)]; os.makedirs(OUT, exist_ok=True)
W3 = os.path.dirname(bpy.data.filepath)
frames = json.load(open(os.path.join(W3, 'tile_frames.json')))
GW, GH, STEP = 3072, 2048, 4
s = bpy.context.scene; dg = bpy.context.evaluated_depsgraph_get()
SNOW = ('thaw_floor', 'spires_floor', 'last_clearing_floor', 'pond_rim', 'pass_floor', 'Connected floor', 'Snow saddle', 'Scalloped drifts', 'snowfield_floor', 'forest_floor', 'forest_high_ground'); ICE = ('ice_slab', 'pond_water')     # (the water under the slabs' gaps is the ice's too)
ONGROUND = ('pass_snow_chips', 'Snow crumbs', 'Packed lane', 'tread_', 'scuff_and_grit', 'ground_tear', 'broken_limbs', 'scree_') + SNOW + ICE     # lies on the ground, nobody is stopped by it
ROCK = ('cliff', 'ledge_', 'boulder_', 'outcrop_', 'pass_cliff', 'pass_ledge', 'pass_boulder', 'pass_outcrop', 'pass_spur_back')
SPIRE = ('spire_', 'pass_glacier')                                              # the tall towers: nobody ever walks behind them


def kind_of(o):
    n, proto = o.name, str(o.get('prototype', ''))
    if n.startswith(ONGROUND):
        return None
    if proto.startswith(('spruce', 'birch', 'twisted', 'dead')) or n.startswith(('Spruce', 'Mother pine', 'Fir ', 'pass_spruce')):
        return 'tree'
    if n.startswith(('dry_bush', 'berry_bush', 'grass', 'pass_dry_bush')):
        return 'bush'
    if n.startswith(SPIRE):
        return 'spire'
    if n.startswith(ROCK):
        return 'rock'
    if n.startswith('fire_ring'):
        return 'fire'
    if n.startswith(('hide_tent', 'collapsed_tent', 'fallen_', 'snapped_', 'mammoth_', 'gate_', 'ice_shards')):
        return 'prop'
    return 'old'                                                   # the village's own things in the shared left quarter


def solid_part(o):
    return not o.name.endswith('_top') and '_top_' not in o.name


ULLR = [o for o in s.objects if o.name.startswith('gate_ice_')]               # his ice is only there while the gate is shut
shown = [o for o in s.objects if o.type == 'MESH' and not o.hide_render and o.visible_get() and o.data.polygons and o not in ULLR]
for o in ULLR: o.hide_render = True
all_rays = {}
for t in TILES:
    began = time.time(); cam = s.objects[frames[t].get('name', 'Game camera (%s tile)' % t)]; R = cam.matrix_world.to_3x3(); right, up, fwd = R @ V((1, 0, 0)), R @ V((0, 1, 0)), R @ V((0, 0, -1))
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
            n = len(vs); M = np.array(o.matrix_world); c = np.empty(len(o.data.vertices) * 3, np.float32); o.data.vertices.foreach_get('co', c); vs += (c.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]).tolist()
            for f in o.data.polygons:
                fs.append([n + i for i in f.vertices]); own.append(o)
        return (BVHTree.FromPolygons(vs, fs), own) if fs else (None, [])
    gt, gown = soup(lambda o: o.name.startswith(SNOW + ICE))
    st, sown = soup(lambda o: kind_of(o) in ('rock', 'spire', 'prop', 'fire', 'tree', 'old') and solid_part(o))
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
    json.dump(dict(size=[GW, GH], step=STEP, origin=frames[t]['origin_in_game_px'], objects=objs), open(os.path.join(OUT, t + '.json'), 'w'))
    # the ID picture
    s.render.engine = 'BLENDER_WORKBENCH'; sh = s.display.shading; sh.light, sh.color_type = 'FLAT', 'OBJECT'; sh.show_shadows = sh.show_cavity = sh.show_object_outline = sh.show_specular_highlight = False
    s.display.render_aa = 'OFF'; s.view_settings.view_transform = 'Standard'; s.view_settings.look = 'None'; s.view_settings.exposure = 0; s.render.film_transparent = True; s.render.use_compositing = False
    s.view_layers[0].material_override = None; s.render.image_settings.file_format, s.render.image_settings.color_mode = 'PNG', 'RGBA'
    lin = lambda c: ((c / 7 + .055) / 1.055) ** 2.4 if c / 7 > .04045 else (c / 7) / 12.92
    for o in shown:
        k = kind_of(o); i = ids.get(o.get('pair') or o.name, 0) if k else 0; o.color = (lin(i % 8), lin((i // 8) % 8), lin((i // 64) % 8), 1)
    s.camera = cam; s.render.resolution_x, s.render.resolution_y, s.render.resolution_percentage = GW, GH, 100
    s.render.filepath = os.path.join(OUT, t + '_ids.png'); bpy.ops.render.render(write_still=True)
    print('OPEN', t, round(time.time() - began), 's', len(objs), 'objects, floor %.0f%%, blocked %.0f%% of it' % (100 * (floor > 0).mean(), 100 * (block[floor > 0] > 0).mean()), flush=True)
    if t == 'gate' and ULLR:
        for o in shown: o.color = (0, 0, 0, 1)
        for i, o in enumerate(sorted(ULLR, key=lambda o: o.name)):
            o.hide_render = False; o.color = (lin((i + 1) % 8), lin((i + 1) // 8), 0, 1)
            for c in o.users_collection: c.hide_render = False
        s.render.filepath = os.path.join(OUT, 'gate_ice_ids.png'); bpy.ops.render.render(write_still=True); print('OPEN the ice in the gate', len(ULLR), 'blocks', flush=True)
        for o in ULLR: o.hide_render = True
