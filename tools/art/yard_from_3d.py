"""Training yard: everything the game takes from Astra's 3D scene (12 Dec 2026).

The yard painting (ChatGPT's paint-over of Astra's blockout) lines up with the 3D scene almost exactly, so the 3D gives
what used to be traced by hand in the village:
 - an ID picture from the game camera: which prop owns each pixel (exact cut-outs, occlusion included)
 - each prop's footprint where it meets the ground (collision) and its front base line (Y-sort)
 - ground rays per screen point: where the floor is walkable, where it is snow (footprints) and where the water is

Run on Astra's scene (it is not saved):
 blender -b <training_yard/out/yard.blend> --python tools/art/yard_from_3d.py -- <out_dir>
Writes <out_dir>/yard_ids.png, yard_ground.png and yard_3d.json, all in game px (3072 x 2048 = the painting x 2).
"""
import bpy, json, math, os, sys
import numpy as np
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

ARGS = sys.argv[sys.argv.index('--') + 1:]
OUT = ARGS[0]
CAMERA = ARGS[1] if len(ARGS) > 1 else None        # the yard tile in Astra's joined world: 'Game camera (yard tile)'
os.makedirs(OUT, exist_ok=True)
GW, GH = 3072, 2048            # game px: the 1536 x 1024 painting at x2, the same frame as Astra's 2304 x 1536 renders
RAY_STEP = 4                   # one ground ray per 4 x 4 game px

sc = bpy.context.scene
cam = bpy.data.objects[CAMERA] if CAMERA else sc.camera
sc.camera = cam
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = GW, GH, 100

# What each object is. Props become Y-sorted cut-outs; four of them break.
BREAK = {'Equipment  /  practice rack': ('rack', 'wood', 3), 'Spare sheaves  /  banked by the fence': ('sheaves', 'straw', 2),
         'Discarded wadding': ('wadding', 'straw', 1), 'Discarded effigy': ('effigy', 'straw', 2)}
FLOOR = ('Connected floor', 'Packed lane', 'Snow crumbs', 'Practice ring', 'Thaw', 'Scalloped drifts', 'Last span',
         'Snow saddle', 'Melt line')       # the last two: Astra's shelf up from the village bridge (joined world)
HARD = ('Last span',)          # the bridge's planks: no snow to press prints into
WATER = ('Channel',)
SKIP = ('Willow',)             # thin shoots: neither floor nor obstacle


def kind_of(o):
    n = o.name
    if n in BREAK:
        return 'break'
    if n.startswith('Ivory rail'):
        return 'fence'
    if n.startswith('Fir '):
        return 'fir'
    if n.startswith('Chopping block'):
        return 'stump'
    if n.startswith('Standard'):
        return 'banner'
    return None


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


# ---- props: ids, footprints, base lines --------------------------------------------------------------------------
props = []
objs = [o for o in bpy.data.objects if visible(o)]
dg = bpy.context.evaluated_depsgraph_get()
for o in objs:
    k = kind_of(o)
    if k is None:
        continue
    ev = o.evaluated_get(dg)
    me = ev.to_mesh()
    vs = [ev.matrix_world @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    zmin = min(v.z for v in vs)
    low = [v for v in vs if v.z <= zmin + (0.35 if k == 'fir' else 0.22)]
    if k == 'fir':                                          # a tree blocks at its trunk, not its boughs
        cx = sum(v.x for v in low) / len(low); cy = sum(v.y for v in low) / len(low)
        low = [v for v in low if (v.x - cx) ** 2 + (v.y - cy) ** 2 < 0.45 ** 2] or low
    h = hull([(v.x, v.y) for v in low])
    zfoot = sum(v.z for v in low) / len(low)
    foot = [to_px(Vector((x, y, zfoot))) for x, y in h]
    i = len(props) + 1
    props.append({'name': o.name, 'kind': k, 'id': i, 'footprint': foot,
                  'break': BREAK.get(o.name), 'top_px': min(to_px(v)[1] for v in vs)})


def id_colour(i):                                          # sRGB levels 0..7 per channel, AA off: exact in the render
    r, g, b = i % 8, (i // 8) % 8, (i // 64) % 8
    lin = lambda s: ((s / 7.0 + 0.055) / 1.055) ** 2.4 if s / 7.0 > 0.04045 else (s / 7.0) / 12.92
    return (lin(r), lin(g), lin(b), 1.0)


# ---- the ID picture: Workbench, flat object colours, no antialiasing ------------------------------------------------
for o in objs:
    o.color = (0, 0, 0, 1)
idx = {p['name']: p['id'] for p in props}
for o in objs:
    if o.name in idx:
        o.color = id_colour(idx[o.name])
    if o.name.startswith(SKIP):
        o.hide_render = True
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
sc.render.filepath = os.path.join(OUT, 'yard_ids.png')
bpy.ops.render.render(write_still=True)

# ---- ground rays: the first floor or terrain surface under each screen point (props and shoots removed) -------------
for o in list(bpy.data.objects):
    if o.type == 'MESH' and (kind_of(o) is not None or o.name.startswith(SKIP) or not visible(o)):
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
height = np.zeros((ch, cw), np.float32)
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
        height[j, i] = loc.z
        if n.startswith(WATER):
            water[j, i] = 255
        elif n.startswith(FLOOR) and nor.z > 0.8 and loc.z < 3.0:      # the gate path climbs: slope decides, not height
            walk[j, i] = 255
            if not n.startswith(HARD):
                snow[j, i] = 255
ground = np.dstack([walk, snow, water, np.full_like(walk, 255)])
img = bpy.data.images.new('yard_ground', cw, ch, alpha=True)
img.pixels = (np.flipud(ground).astype(np.float32) / 255.0).ravel()
img.filepath_raw = os.path.join(OUT, 'yard_ground.png')
img.file_format = 'PNG'
img.save()

json.dump({'size': [GW, GH], 'ray_step': RAY_STEP, 'props': props,
           'camera': {'rotation_deg': [math.degrees(a) for a in cam.rotation_euler], 'ortho_scale_m': ow},
           'note': 'yard_ground.png at 1/%d game px: R = walkable floor, G = snow (prints), B = water' % RAY_STEP},
          open(os.path.join(OUT, 'yard_3d.json'), 'w'), indent=1)
print('YARD 3D DONE', len(props), 'props')
