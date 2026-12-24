"""Village street: everything the game takes from Astra's 3D scene (20 Dec 2026), like tools/art/yard_from_3d.py.

  - an ID picture from the street camera: which prop owns each pixel (exact cut-outs, occlusion included)
  - each prop's footprint where it meets the ground (collision) and its front base line (Y-sort)
  - ground rays per screen point: walkable floor, snow (footprints), water

Some props are split so Y-sort and collision work: the footbridge's rails along the bridge into a near half and a far
half (Lofi on the deck draws in front of the far rail and behind the near one), the courtyard walls into short runs of
about 0.8 m (a curved wall as one shape would wall in the bench), and the three log stools where they don't touch.

  blender -b <village_street/out/world.blend> --python tools/art/street_from_3d.py -- <out_dir>
Writes <out_dir>/street_ids.png, street_ground.png and street_3d.json, in game px (3072 x 2048, the tile's frame).
"""
import bpy, bmesh, json, math, os, sys
import numpy as np
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

ARGS = sys.argv[sys.argv.index('--') + 1:]
OUT = ARGS[0]
CAMERA = 'Game camera (street tile)'
os.makedirs(OUT, exist_ok=True)
GW, GH = 3072, 2048
RAY_STEP = 4

sc = bpy.context.scene
cam = bpy.data.objects[CAMERA]
sc.camera = cam
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = GW, GH, 100

# Astra's object names (prefixes) -> (prop key, kind). Several objects can make one prop.
GROUPS = [
    (('Molodova', 'Lofi • door', 'Tusk ribs'), 'lofi_hut', 'building'),
    (('Longhouse •',), 'longhouse', 'building'),
    (('A-frame',), 'aframe_hut', 'building'),
    (('Sod house',), 'sod_hut', 'building'),
    (('Tusk lean-to',), 'workshop', 'building'),
    (('Work slab',), 'anvil', 'prop'),
    (('Mortar',), 'basin', 'prop'),
    (('Rack •', 'Three flint spears', 'Hide shield'), 'weapon_rack', 'prop'),
    (('Stone entrance', 'Chiselled signs'), 'rune_stone', 'prop'),
    (('Carved larch shaft', 'Bison •'), 'totem', 'prop'),
    (('Mother pine',), 'big_pine', 'tree'),
    (('Bench •',), 'bench', 'prop'),
    (('Water cask',), 'cask', 'prop'),
    (('Curing skins',), 'drying_rack', 'prop'),
]
SPLIT = {'Log stools': ('stool', 'prop')}
SPLIT_RUNS = {'Yard walls': ('wall', 'wall')}            # cut into runs of about RUN metres along the ground
SPLIT_SIDES = {'Lower span': 'bridge'}                    # cut along its length: <key>_near, <key>_far
RUN = 0.8
FLOOR = ('East snow', 'West snow', 'Trodden paths', 'Nine boards', 'Cut steps', 'Scuffed circle')
HARD = ('Nine boards', 'Cut steps')
WATER = ('River ice', 'Tailwater')
SKIP = ('Brush • winter willow',)


def street_objects():
    col = bpy.data.collections.get('Village street')
    seen = []
    def walk(c):
        for o in c.objects:
            if o.type == 'MESH':
                seen.append(o)
        for ch in c.children:
            walk(ch)
    walk(col)
    return seen


def visible(o):
    return o.type == 'MESH' and not o.hide_render and all(not c.hide_render for c in o.users_collection)


def to_px(p):
    v = world_to_camera_view(sc, cam, p)
    return [round(v.x * GW, 1), round((1.0 - v.y) * GH, 1)]


def hull(pts):
    pts = sorted(set((round(x, 3), round(y, 3)) for x, y in pts))
    if len(pts) < 3:
        return pts
    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo, up = [], []
    for p in pts:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0:
            lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(up) >= 2 and cross(up[-2], up[-1], p) <= 0:
            up.pop()
        up.append(p)
    return lo[:-1] + up[:-1]


def split_touching(o, gap=0.05):
    """New objects, one per run of touching pieces of o (pieces closer than `gap` metres count as touching)."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = o.evaluated_get(dg).to_mesh()
    bm = bmesh.new(); bm.from_mesh(me); bm.transform(o.matrix_world)
    o.evaluated_get(dg).to_mesh_clear()
    bm.verts.ensure_lookup_table()
    parent = list(range(len(bm.verts)))
    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]; i = parent[i]
        return i
    for e in bm.edges:
        a, b = find(e.verts[0].index), find(e.verts[1].index)
        if a != b:
            parent[a] = b
    comps = {}
    for v in bm.verts:
        comps.setdefault(find(v.index), []).append(v.index)
    # merge pieces whose bounding boxes touch
    boxes = []
    for k, vs in comps.items():
        cs = [bm.verts[i].co for i in vs]
        boxes.append([k, Vector((min(c.x for c in cs), min(c.y for c in cs), min(c.z for c in cs))),
                      Vector((max(c.x for c in cs), max(c.y for c in cs), max(c.z for c in cs)))])
    grp = list(range(len(boxes)))
    def gfind(i):
        while grp[i] != i:
            grp[i] = grp[grp[i]]; i = grp[i]
        return i
    for i in range(len(boxes)):
        for j in range(i + 1, len(boxes)):
            a0, a1 = boxes[i][1], boxes[i][2]; b0, b1 = boxes[j][1], boxes[j][2]
            if all(a0[k] - gap <= b1[k] and b0[k] - gap <= a1[k] for k in range(3)):
                ri, rj = gfind(i), gfind(j)
                if ri != rj:
                    grp[ri] = rj
    clusters = {}
    for i, (k, _a, _b) in enumerate(boxes):
        clusters.setdefault(gfind(i), []).extend(comps[k])
    out = []
    for n, vs in enumerate(sorted(clusters.values(), key=len, reverse=True)):
        keep = set(vs)
        b2 = bm.copy()
        b2.verts.ensure_lookup_table()
        bmesh.ops.delete(b2, geom=[v for v in b2.verts if v.index not in keep], context='VERTS')
        m2 = bpy.data.meshes.new('%s_part%d' % (o.name, n))
        b2.to_mesh(m2); b2.free()
        ob = bpy.data.objects.new(m2.name, m2)
        for c in o.users_collection:
            c.objects.link(ob)
        out.append(ob)
    bm.free()
    o.hide_render = True
    return out


def _faces_to_objects(o, label_of, prefix):
    """New objects from o's faces, grouped by label_of(face centre in world) -> label (None = dropped)."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = o.evaluated_get(dg).to_mesh()
    bm = bmesh.new(); bm.from_mesh(me); bm.transform(o.matrix_world)
    o.evaluated_get(dg).to_mesh_clear()
    labels = {}
    for f in bm.faces:
        labels.setdefault(label_of(f.calc_center_median()), []).append(f.index)
    out = {}
    for lab, fis in labels.items():
        if lab is None:
            continue
        keep = set(fis)
        b2 = bm.copy()
        b2.faces.ensure_lookup_table()
        bmesh.ops.delete(b2, geom=[f for f in b2.faces if f.index not in keep], context='FACES')
        loose = [v for v in b2.verts if not v.link_faces]
        bmesh.ops.delete(b2, geom=loose, context='VERTS')
        m2 = bpy.data.meshes.new('%s_%s' % (prefix, lab))
        b2.to_mesh(m2); b2.free()
        ob = bpy.data.objects.new(m2.name, m2)
        for c in o.users_collection:
            c.objects.link(ob)
        out[lab] = ob
    bm.free()
    o.hide_render = True
    return out


def split_sides(o, prefix):
    """The bridge's two sides: faces whose centre lies on the camera's side of its long axis are 'near'."""
    dg = bpy.context.evaluated_depsgraph_get()
    ev = o.evaluated_get(dg); me = ev.to_mesh()
    xy = np.array([(ev.matrix_world @ v.co)[:2] for v in me.vertices]); ev.to_mesh_clear()
    c = xy.mean(0); u, s, vt = np.linalg.svd(xy - c, full_matrices=False)
    axis = vt[0]; nrm = np.array([-axis[1], axis[0]])
    toward_cam = -np.array((cam.matrix_world.to_3x3() @ Vector((0, 0, -1)))[:2])
    if np.dot(nrm, toward_cam) < 0:
        nrm = -nrm
    return _faces_to_objects(o, lambda p: 'near' if np.dot(np.array(p[:2]) - c, nrm) > 0 else 'far', prefix)


def split_runs(o, prefix):
    """A wall in runs of about RUN metres: faces grouped by their place along the wall (cells of RUN x RUN m)."""
    return _faces_to_objects(o, lambda p: '%d_%d' % (math.floor(p.x / RUN), math.floor(p.y / RUN)), prefix)


# ---- which object belongs to which prop -------------------------------------------------------------------------
owner = {}                      # object -> (key, kind)
for o in street_objects():
    if not visible(o):
        continue
    for prefixes, key, kind in GROUPS:
        if o.name.startswith(prefixes):
            owner[o] = (key, kind)
    if o.name.startswith('Spruce at'):
        owner[o] = ('spruce_' + o.name.split()[-1], 'tree')
for o in list(street_objects()):
    for pre, key in SPLIT_SIDES.items():
        if o.name.startswith(pre) and visible(o):
            for side, ob in split_sides(o, key).items():
                owner[ob] = ('%s_%s' % (key, side), 'rail')
            print('SIDES', o.name)
    for pre, (key, kind) in SPLIT_RUNS.items():
        if o.name.startswith(pre) and visible(o):
            runs = split_runs(o, key)
            for i, lab in enumerate(sorted(runs)):
                owner[runs[lab]] = ('%s_%02d' % (key, i), kind)
            print('RUNS', o.name, len(runs))
    for pre, (key, kind) in SPLIT.items():
        if o.name.startswith(pre) and visible(o):
            parts = split_touching(o)
            small = 0
            for i, p in enumerate(parts):
                dims = p.dimensions
                if kind == 'wall' and max(dims.x, dims.y) < 0.12:
                    p.hide_render = True              # crumbs: stay in the painting
                    small += 1
                    continue
                owner[p] = ('%s_%02d' % (key, i), kind)
            print('SPLIT', o.name, len(parts), 'pieces', small, 'crumbs dropped')

# ---- props: footprints, base lines -------------------------------------------------------------------------------
dg = bpy.context.evaluated_depsgraph_get()
by_key = {}
for o, (key, kind) in owner.items():
    ev = o.evaluated_get(dg)
    me = ev.to_mesh()
    vs = [ev.matrix_world @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    e = by_key.setdefault(key, {'kind': kind, 'verts': [], 'objects': []})
    e['verts'].extend(vs); e['objects'].append(o)
props = []
for key, e in sorted(by_key.items()):
    vs, kind = e['verts'], e['kind']
    zmin = min(v.z for v in vs)
    reach = {'building': 0.35, 'tree': 0.4, 'wall': 0.25, 'rail': 0.25}.get(kind, 0.22)
    low = [v for v in vs if v.z <= zmin + reach]
    if kind == 'tree':                                   # a tree blocks at its trunk, not its boughs or roots
        cx = sum(v.x for v in low) / len(low); cy = sum(v.y for v in low) / len(low)
        r = 0.6 if key == 'big_pine' else 0.4
        low = [v for v in low if (v.x - cx) ** 2 + (v.y - cy) ** 2 < r ** 2] or low
    h = hull([(v.x, v.y) for v in low])
    zfoot = sum(v.z for v in low) / len(low)
    foot = [to_px(Vector((x, y, zfoot))) for x, y in h]
    props.append({'name': key, 'kind': kind, 'id': len(props) + 1, 'footprint': foot,
                  'top_px': min(to_px(v)[1] for v in vs), 'objects': [o.name for o in e['objects']]})
    e['id'] = props[-1]['id']


def id_colour(i):                                          # sRGB levels 0..7 per channel, AA off: exact in the render
    r, g, b = i % 8, (i // 8) % 8, (i // 64) % 8
    lin = lambda s: ((s / 7.0 + 0.055) / 1.055) ** 2.4 if s / 7.0 > 0.04045 else (s / 7.0) / 12.92
    return (lin(r), lin(g), lin(b), 1.0)


# ---- the ID picture: Workbench, flat object colours, no antialiasing ---------------------------------------------
objs = [o for o in bpy.data.objects if visible(o)]
for o in objs:
    o.color = (0, 0, 0, 1)
    if o.name.startswith(SKIP):
        o.hide_render = True
for key, e in by_key.items():
    for o in e['objects']:
        o.color = id_colour(e['id'])
sc.render.engine = 'BLENDER_WORKBENCH'
sh = sc.display.shading
sh.light = 'FLAT'
sh.color_type = 'OBJECT'
sh.show_shadows = False
sh.show_cavity = False
sh.show_object_outline = False
sh.show_specular_highlight = False
sc.display.render_aa = 'OFF'
sc.view_settings.view_transform = 'Standard'
sc.view_settings.look = 'None'
sc.render.film_transparent = True
sc.render.image_settings.file_format = 'PNG'
sc.render.image_settings.color_mode = 'RGBA'
sc.render.filepath = os.path.join(OUT, 'street_ids.png')
bpy.ops.render.render(write_still=True)

# ---- ground rays: the first floor or terrain surface under each screen point (props removed) ----------------------
for o in list(bpy.data.objects):
    if o.type == 'MESH' and (o in owner or o.name.startswith(SKIP) or not visible(o)):
        bpy.data.objects.remove(o, do_unlink=True)
dg = bpy.context.evaluated_depsgraph_get()
R = cam.matrix_world.to_3x3()
right, up, fwd = R @ Vector((1, 0, 0)), R @ Vector((0, 1, 0)), R @ Vector((0, 0, -1))
ow = cam.data.ortho_scale
oh = ow * GH / GW
cw, ch = GW // RAY_STEP, GH // RAY_STEP
walk = np.zeros((ch, cw), np.uint8)
snow = np.zeros((ch, cw), np.uint8)
water = np.zeros((ch, cw), np.uint8)
base = cam.matrix_world.translation - fwd * 40.0
for j in range(ch):
    yv = 0.5 - (j + 0.5) / ch
    for i in range(cw):
        xv = (i + 0.5) / cw - 0.5
        org = base + right * (xv * ow) + up * (yv * oh)
        hit, loc, nor, _f, ob, _m = sc.ray_cast(dg, org, fwd, distance=200.0)
        if not hit:
            continue
        n = ob.name
        if n.startswith(WATER):
            water[j, i] = 255
        elif n.startswith(FLOOR) and abs(nor.z) > 0.5:        # Astra's common snow has its normals facing down
            walk[j, i] = 255
            if not n.startswith(HARD):
                snow[j, i] = 255
ground = np.dstack([walk, snow, water, np.full_like(walk, 255)])
img = bpy.data.images.new('street_ground', cw, ch, alpha=True)
img.pixels = (np.flipud(ground).astype(np.float32) / 255.0).ravel()
img.filepath_raw = os.path.join(OUT, 'street_ground.png')
img.file_format = 'PNG'
img.save()

json.dump({'size': [GW, GH], 'ray_step': RAY_STEP, 'props': props,
           'camera': {'name': CAMERA, 'rotation_deg': [math.degrees(a) for a in cam.rotation_euler], 'ortho_scale_m': ow},
           'note': 'street_ground.png at 1/%d game px: R = walkable floor, G = snow (prints), B = water' % RAY_STEP},
          open(os.path.join(OUT, 'street_3d.json'), 'w'), indent=1)
print('STREET 3D DONE', len(props), 'props')
