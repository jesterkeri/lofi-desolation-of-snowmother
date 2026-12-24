"""Training yard: the breakable props break as the real 3D objects they are.

For each breakable in Astra's scene: its loose parts (poles, bars, weapons, straw bundles, the dummy's head...) become
pieces; the yard painting is projected onto every piece from the game camera, so each piece carries exactly the painted
pixels it shows in the game; Blender's rigid body physics knocks them about on the real ground, fence and stumps; the
game camera renders it. Two beats per prop:
 crack (half its hits gone): the loosest top parts come off and fall
 break (last hit): everything else goes, then lies still as rubble
Frames are rendered every 2nd physics frame (15 a second, like the game's other hand-timed effects).

 blender -b <training_yard/out/yard.blend> --python tools/art/yard_break_3d.py -- <painting_2x.png> <out_dir>
Writes <out_dir>/<name>/NN.png and <out_dir>/break_anims.json (crop rect in game px, frame counts).
"""
import bpy, bmesh, json, math, os, random, sys
from mathutils import kdtree
from mathutils import Vector, Euler
from bpy_extras.object_utils import world_to_camera_view

argv = sys.argv[sys.argv.index('--') + 1:]
PAINT, OUT, ONLY = argv[0], argv[1], argv[2]          # ONLY: which prop breaks in this run
os.makedirs(OUT, exist_ok=True)
GW, GH = 3072, 2048
BREAK = {'Equipment  /  practice rack': ('rack', 600.0), 'Spare sheaves  /  banked by the fence': ('sheaves', 160.0),
         'Discarded wadding': ('wadding', 160.0), 'Discarded effigy': ('effigy', 250.0)}   # name -> (id, kg per m3)
YARD_CENTRE = Vector((7.6, 7.4))       # the middle of the open floor (world XY): blows come from here
F_REST, F_CRACK, F_BREAK, F_END = 1, 3, 34, 100
CRACK_RENDER = list(range(1, 33, 2))  # 16 frames, about 1 s
BREAK_RENDER = list(range(33, F_END + 1, 2))

bpy.context.preferences.edit.keyframe_new_interpolation_type = 'LINEAR'   # the blow leaves at full speed
sc = bpy.context.scene
cam = sc.camera
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = GW, GH, 100
sc.render.fps = 30
dg = bpy.context.evaluated_depsgraph_get()


def to_px(p):
    v = world_to_camera_view(sc, cam, p)
    return (v.x * GW, (1.0 - v.y) * GH)


def visible(o):
    return o.type == 'MESH' and not o.hide_render and all(not c.hide_render for c in o.users_collection)


# ---- the painting as an unlit material ---------------------------------------------------------------------------
img = bpy.data.images.load(PAINT)
mat = bpy.data.materials.new('painted')
mat.use_nodes = True
nt = mat.node_tree
for n in list(nt.nodes):
    nt.nodes.remove(n)
tex = nt.nodes.new('ShaderNodeTexImage'); tex.image = img; tex.interpolation = 'Linear'
uvn = nt.nodes.new('ShaderNodeUVMap')
em = nt.nodes.new('ShaderNodeEmission')
outn = nt.nodes.new('ShaderNodeOutputMaterial')
nt.links.new(uvn.outputs[0], tex.inputs[0])
nt.links.new(tex.outputs[0], em.inputs[0])
nt.links.new(em.outputs[0], outn.inputs[0])


def islands(bm):
    """Face islands (loose parts)."""
    seen, out = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, isl = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop(); isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index); stack.append(h)
        out.append(isl)
    return out


def make_pieces(obj, name, density, clumps=0):
    """Splits the prop into its loose parts (tiny bits such as rope bands stay with the part they wrap), each a mesh
    with the painting projected on it from the game camera, its origin at its centre."""
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh()
    bm = bmesh.new(); bm.from_mesh(me); ev.to_mesh_clear()
    bmesh.ops.transform(bm, matrix=obj.matrix_world, verts=bm.verts)
    bm.faces.ensure_lookup_table(); bm.verts.ensure_lookup_table()
    isl = islands(bm)
    def box(fs):
        vs = {v for f in fs for v in f.verts}
        lo = Vector((min(v.co.x for v in vs), min(v.co.y for v in vs), min(v.co.z for v in vs)))
        hi = Vector((max(v.co.x for v in vs), max(v.co.y for v in vs), max(v.co.z for v in vs)))
        return lo, hi
    parts = [[fs, *box(fs)] for fs in isl]
    parts.sort(key=lambda p: -(p[2] - p[1]).length)
    big = [p for p in parts if (p[2] - p[1]).length >= 0.45]  # lashings, tips and bands stay with their part
    trees = []
    for b in big:
        vs = list({v for f in b[0] for v in f.verts})
        kd = kdtree.KDTree(len(vs))
        for i, v in enumerate(vs):
            kd.insert(v.co, i)
        kd.balance()
        trees.append(kd)
    for p in parts:
        if (p[2] - p[1]).length >= 0.45 or not big:
            continue
        vs = list({v for f in p[0] for v in f.verts})[:60]
        score = lambda k: sum(trees[k].find(v.co)[2] for v in vs) / len(vs)
        host = big[min(range(len(big)), key=score)]
        host[0] = host[0] + p[0]
    if clumps and len(big) > clumps:
        # straw comes apart in clumps, not stalk by stalk: group the stalks round a few centres (k-means)
        cs = [(b[1] + b[2]) * 0.5 for b in big]
        cent = [cs[i] for i in range(0, len(cs), max(1, len(cs) // clumps))][:clumps]
        for _ in range(12):
            groups = [[] for _ in cent]
            for i, c in enumerate(cs):
                groups[min(range(len(cent)), key=lambda g: (cent[g] - c).length)].append(i)
            cent = [sum((cs[i] for i in g), Vector()) / len(g) if g else cent[k] for k, g in enumerate(groups)]
        merged = []
        for g in groups:
            if not g:
                continue
            fs = [f for i in g for f in big[i][0]]
            lo = Vector((min(big[i][1].x for i in g), min(big[i][1].y for i in g), min(big[i][1].z for i in g)))
            hi = Vector((max(big[i][2].x for i in g), max(big[i][2].y for i in g), max(big[i][2].z for i in g)))
            merged.append([fs, lo, hi])
        big = merged
    pieces = []
    for k, (fs, lo, hi) in enumerate(big):
        vmap, verts, faces, uvs = {}, [], [], []
        for f in fs:
            idx = []
            for v in f.verts:
                if v.index not in vmap:
                    vmap[v.index] = len(verts); verts.append(v.co.copy())
                idx.append(vmap[v.index])
            faces.append(idx)
            uvs.append([to_px(v.co) for v in f.verts])
        centre = sum(verts, Vector()) / len(verts)
        m = bpy.data.meshes.new('%s_%02d' % (name, k))
        m.from_pydata([v - centre for v in verts], [], faces)
        uvl = m.uv_layers.new(name='UVMap')
        li = 0
        for fi, poly in enumerate(m.polygons):
            for j, loop in enumerate(poly.loop_indices):
                x, y = uvs[fi][j]
                uvl.data[loop].uv = (x / GW, 1.0 - y / GH)
        m.materials.append(mat)
        o = bpy.data.objects.new(m.name, m)
        o.location = centre
        sc.collection.objects.link(o)
        size = hi - lo
        pieces.append({'obj': o, 'centre': centre.copy(), 'size': size, 'mass': max(size.x * size.y * size.z * density * 0.35, 0.05)})
    bm.free()
    return pieces


def add_rb(o, kind, **kw):
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.rigidbody.object_add(type=kind)
    o.select_set(False)
    for k, v in kw.items():
        setattr(o.rigid_body, k, v)


FLOOR_OBJ = next(o for o in bpy.data.objects if o.name.startswith('Connected floor'))


def lift_clear(o):
    """A part that starts buried in the snow (the rack's feet) would be shot out by the physics: raise it just clear."""
    me = o.data
    low = min((o.matrix_world @ v.co).z for v in me.vertices)
    c = o.matrix_world.translation
    inv = FLOOR_OBJ.matrix_world.inverted()
    hit, loc, _n, _i = FLOOR_OBJ.ray_cast(inv @ Vector((c.x, c.y, 20.0)), (inv.to_3x3() @ Vector((0, 0, -1))).normalized())
    gz = (FLOOR_OBJ.matrix_world @ loc).z if hit else 0.0
    if low < gz + 0.02:
        o.location.z += gz + 0.02 - low


def kick(o, frame, v, w, fps=30.0):
    """A blow at `frame`: animated (kinematic) at rest until then, moved over two frames at velocity v (m/s) and spin w
    (rad/s), then handed to the physics, which carries that motion on."""
    rb = o.rigid_body
    rb.kinematic = True
    o.keyframe_insert('rigid_body.kinematic', frame=F_REST)
    o.keyframe_insert('location', frame=F_REST)
    o.keyframe_insert('rotation_euler', frame=F_REST)
    o.keyframe_insert('location', frame=frame)
    o.keyframe_insert('rotation_euler', frame=frame)
    o.keyframe_insert('rigid_body.kinematic', frame=frame + 1)
    base_loc, base_rot = o.location.copy(), o.rotation_euler.copy()
    o.location = base_loc + v * (2.0 / fps)
    o.rotation_euler = Euler((base_rot.x + w.x * 2 / fps, base_rot.y + w.y * 2 / fps, base_rot.z + w.z * 2 / fps))
    o.keyframe_insert('location', frame=frame + 2)
    o.keyframe_insert('rotation_euler', frame=frame + 2)
    rb.kinematic = False
    o.keyframe_insert('rigid_body.kinematic', frame=frame + 2)
    o.location, o.rotation_euler = base_loc, base_rot


# ---- the scene's solid surroundings ------------------------------------------------------------------------------
objs = [o for o in bpy.data.objects if visible(o)]
props = {o.name: o for o in objs}
if sc.rigidbody_world is None:
    with bpy.context.temp_override(scene=sc):
        bpy.ops.rigidbody.world_add()
rw = sc.rigidbody_world
rw.substeps_per_frame = 12
rw.solver_iterations = 24
rw.point_cache.frame_start = F_REST
rw.point_cache.frame_end = F_END
sc.frame_start, sc.frame_end = F_REST, F_END
for o in objs:
    n = o.name
    # the ground, the fence, stumps, the banner, and the other breakables (still standing when this one goes)
    if n.startswith(('Connected floor', 'Packed lane', 'Ivory rail', 'Chopping block', 'Standard', 'Gorge')) or (n in BREAK and BREAK[n][0] != ONLY):
        add_rb(o, 'PASSIVE', collision_shape='MESH', friction=0.9, restitution=0.1)
        o.rigid_body.collision_collections = [True] * 20

random.seed(12)
meta = {}
for src, (name, density) in BREAK.items():
    if name != ONLY:
        continue
    o = props[src]
    pieces = make_pieces(o, name, density, clumps=12 if name in ('sheaves', 'wadding') else 0)
    o.hide_render = True
    o.hide_viewport = True
    c0 = sum((p['centre'] for p in pieces), Vector()) / len(pieces)
    push = Vector(((c0 - Vector((YARD_CENTRE.x, YARD_CENTRE.y, c0.z))).x, (c0 - Vector((YARD_CENTRE.x, YARD_CENTRE.y, c0.z))).y, 0)).normalized()
    # crack: up to 3 of the highest, smaller parts (a weapon off the rack, the top bundle, the dummy's head)
    order = sorted(range(len(pieces)), key=lambda i: -pieces[i]['centre'].z)
    biggest = max(range(len(pieces)), key=lambda i: pieces[i]['size'].length)
    crack = [i for i in order if i != biggest][:max(1, min(3, len(pieces) // 4))]
    for i, p in enumerate(pieces):
        add_rb(p['obj'], 'ACTIVE', collision_shape='CONVEX_HULL', mass=p['mass'], friction=0.85, restitution=0.12,
               linear_damping=0.12, angular_damping=0.25, collision_margin=0.004)
        # parts lashed together overlap: spread them over separate collision groups so they don't fight each other
        # apart; the ground, fence and stumps are in every group
        p['obj'].rigid_body.collision_collections = [k == 1 + (i % 19) for k in range(20)]
        out = Vector(((p['centre'] - c0).x, (p['centre'] - c0).y, 0))
        out = out.normalized() if out.length > 1e-4 else push
        r = lambda a: random.uniform(-a, a)
        lift_clear(p['obj'])
        side = Vector((-push.y, push.x, 0))
        if i in crack:
            v = push * random.uniform(0.2, 0.7) + out * random.uniform(0.5, 1.0) + Vector((r(0.3), r(0.3), random.uniform(0.5, 1.1)))
            kick(p['obj'], F_CRACK, v, Vector((r(4), r(4), r(2))))
        elif i == biggest:
            # the main frame tips over: a slow push and a turn about the axis across the blow
            v = push * 0.6 + Vector((0, 0, 0.4))
            kick(p['obj'], F_BREAK, v, side * random.choice((-1, 1)) * random.uniform(2.5, 3.5))
        else:
            v = out * random.uniform(0.9, 1.9) + push * random.uniform(-0.6, 0.8) + side * r(0.8) + Vector((0, 0, random.uniform(0.7, 1.8)))
            kick(p['obj'], F_BREAK, v, Vector((r(6), r(6), r(3))))
    meta[name] = {'pieces': [p['obj'].name for p in pieces], 'crack_parts': len(crack)}

all_pieces = {pn for m in meta.values() for pn in m['pieces']}
OCCLUDERS = ('Ivory rail', 'Chopping block', 'Standard', 'Fir ', 'Connected floor', 'Packed lane', 'Gorge') + tuple(k for k in BREAK)
for o in bpy.data.objects:
    if o.type == 'MESH':
        occ = o.name.startswith(OCCLUDERS) and o.name not in all_pieces and not (o.name in BREAK and BREAK[o.name][0] == ONLY)
        o.hide_render = not (o.name in all_pieces or occ)
        o.is_holdout = occ
# ---- run the physics in order (fills the cache), and find each prop's crop -----------------------------------------
frames = CRACK_RENDER + BREAK_RENDER
LIMIT = 420.0                                              # game px: pieces landing further than this from the prop are dropped
pbox = {}                                                  # piece -> its box over all rendered frames
start = {}
for f in range(F_REST, F_END + 1):
    sc.frame_set(f)
    if f not in frames:
        continue
    for n, m in meta.items():
        for pn in m['pieces']:
            ev = bpy.data.objects[pn].evaluated_get(bpy.context.evaluated_depsgraph_get())
            b = pbox.setdefault(pn, [1e9, 1e9, -1e9, -1e9])
            for corner in ev.bound_box:
                x, y = to_px(ev.matrix_world @ Vector(corner))
                b[0] = min(b[0], x); b[1] = min(b[1], y); b[2] = max(b[2], x); b[3] = max(b[3], y)
            if f == F_REST:
                start[pn] = Vector(to_px(ev.matrix_world.translation))
boxes = {}
for n, m in meta.items():
    c0 = sum((start[pn] for pn in m['pieces']), Vector((0, 0))) / len(m['pieces'])
    keep = []
    for pn in m['pieces']:
        b = pbox[pn]
        far = max((Vector((x, y)) - c0).length for x in (b[0], b[2]) for y in (b[1], b[3]))
        if far > LIMIT * 1.6:
            bpy.data.objects[pn].hide_render = True
        else:
            keep.append(pn)
    m['dropped'] = len(m['pieces']) - len(keep)
    boxes[n] = [min(pbox[k][0] for k in keep), min(pbox[k][1] for k in keep), max(pbox[k][2] for k in keep), max(pbox[k][3] for k in keep)]

# ---- render: only the pieces, unlit, from the game camera, cropped to each prop ---------------------------------------
engines = [i.identifier for i in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items]
sc.render.engine = 'BLENDER_EEVEE' if 'BLENDER_EEVEE' in engines else 'BLENDER_EEVEE_NEXT'
sc.view_settings.view_transform = 'Standard'
sc.view_settings.look = 'None'
sc.render.film_transparent = True
sc.render.image_settings.file_format = 'PNG'
sc.render.image_settings.color_mode = 'RGBA'
try:
    sc.eevee.taa_render_samples = 8
except AttributeError:
    pass
for n, m in meta.items():
    b = boxes[n]
    x0, y0 = max(0, int(b[0]) - 8), max(0, int(b[1]) - 8)
    x1, y1 = min(GW, int(b[2]) + 9), min(GH, int(b[3]) + 9)
    sc.render.use_border = True
    sc.render.use_crop_to_border = True
    sc.render.border_min_x, sc.render.border_max_x = x0 / GW, x1 / GW
    sc.render.border_min_y, sc.render.border_max_y = 1.0 - y1 / GH, 1.0 - y0 / GH
    d = os.path.join(OUT, n)
    os.makedirs(d, exist_ok=True)
    k = 0
    for f in range(F_REST, F_END + 1):                       # in order again, so the physics runs the same way
        sc.frame_set(f)
        if f in frames:
            sc.render.filepath = os.path.join(d, '%02d.png' % k)
            bpy.ops.render.render(write_still=True)
            k += 1
    m.update({'crop': [x0, y0, x1 - x0, y1 - y0], 'frames': len(frames), 'crack_frames': len(CRACK_RENDER), 'fps': 15})
json.dump(meta, open(os.path.join(OUT, ONLY + '.json'), 'w'), indent=1)
print('BREAK 3D DONE', {n: (m['crop'], len(m['pieces']), m['dropped']) for n, m in meta.items()})
