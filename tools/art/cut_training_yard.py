"""Training yard: ChatGPT's paint-over of Astra's 3D blockout becomes the level.

Same method as the village (the painting IS the room; props Lofi can be behind are Y-sorted cut-outs of the same
painting), but nothing is traced by hand: the painting lines up with Astra's 3D scene, so tools/art/yard_from_3d.py
gives each prop's exact pixels, its footprint on the ground and the walkable floor.

Inputs
 art_reference/world/training_yard_paintover_v1.webp the painting (1536 x 1024)
 art_reference/world/upscale/training_yard_v1_x4anime.png Real-ESRGAN 4x anime upscale of it (used at 2x)
 build/training_yard/3d/ yard_ids.png, yard_ground.png, yard_3d.json (from Blender)
 [--empty <path>] the same painting with the breakable props painted out (ChatGPT); without it the ground under
 them is patched from nearby snow as a stand-in
Outputs (game px = painting px x 2)
 art/world/training_yard/ground.png, props/*.png, break/*.png, fx/*
 data/levels/training_yard.json
 build/training_yard/_check_layout.png

 python tools/art/cut_training_yard.py [--empty <path>]
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

GAME = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
REF = r'../art_sources\art_reference\world'
D3 = os.path.join(GAME, 'build', 'training_yard', '3d')
OUT = os.path.join(GAME, 'art', 'world', 'training_yard')
RES = 'res://art/world/training_yard/'
SCALE = 2.0
GW, GH = 3072, 2048
SLICE = 32                       # game px: wide props are cut into strips, each sorted by its own stretch of base line

# Astra's marks (its 2304 x 1536 renders) -> game px
A2G = GW / 2304.0
MARKS = {'entry': (548, 1133), 'dummy': (1156, 813), 'exit': (1977, 170)}
# the river: it comes in wide at the left, runs under the bridge and drops at the bottom edge (painting px)
FALL_BOX = (215, 915, 380, 1024)
BRIDGE_PT = (150, 880)                            # painting px: a point on the bridge's planks
FLOW = (0.5, 0.86)
FALL_DIR = (0.3, 0.95)
# breakables: name -> how it breaks (wood splits along the grain into splinters, straw comes apart in clumps)
BREAK_LOOK = {'rack': {'shards': 12, 'grain': [0.0, 1.0], 'stretch': 2.6, 'bits': 'splinters'},
              'sheaves': {'shards': 10, 'grain': [1.0, 0.0], 'stretch': 1.4, 'bits': 'straw'},
              'wadding': {'shards': 7, 'grain': [1.0, 0.0], 'stretch': 1.3, 'bits': 'straw'},
              'effigy': {'shards': 9, 'grain': [0.0, 1.0], 'stretch': 1.6, 'bits': 'straw'}}
SWAY_FIRS = ('Fir 16', 'Fir 25', 'Fir 41')
# hits to break: the rack takes a full combo
# ending in the slam; it cracks (the loosest parts fall) at half
HITS = {'rack': 8, 'sheaves': 6, 'effigy': 5, 'wadding': 4}
BREAK3D = os.path.join(GAME, 'build', 'training_yard', 'break')    # the 3D breaks rendered by yard_break_3d.py


# ---- geometry helpers ------------------------------------------------------------------------------------------------
def trace(mask):
    """Boundary of one blob (Moore neighbour tracing, Jacob's stop), as (x, y) cell corners in order."""
    m = np.pad(mask, 1)
    ys, xs = np.nonzero(m)
    k = np.lexsort((xs, ys))[0]
    start = (int(xs[k]), int(ys[k]))
    dirs = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
    c, b = start, (start[0] - 1, start[1])
    b0 = b
    out = [start]
    for _ in range(4 * m.size):
        ib = dirs.index((b[0] - c[0], b[1] - c[1]))
        prev = b
        for i in range(1, 9):
            dx, dy = dirs[(ib + i) % 8]
            n = (c[0] + dx, c[1] + dy)
            if m[n[1], n[0]]:
                b, c = prev, n
                break
            prev = n
        if c == start and b == b0:
            break
        out.append(c)
    return [(x - 1, y - 1) for x, y in out]


def rdp(pts, eps):
    """Douglas-Peucker on a closed outline."""
    def dist(p, a, b):
        a, b, p = np.array(a, float), np.array(b, float), np.array(p, float)
        if np.allclose(a, b):
            return np.linalg.norm(p - a)
        return abs((b - a)[0] * (a - p)[1] - (b - a)[1] * (a - p)[0]) / np.linalg.norm(b - a)
    def run(seq):
        if len(seq) < 3:
            return seq
        dmax, idx = 0.0, 0
        for i in range(1, len(seq) - 1):
            d = dist(seq[i], seq[0], seq[-1])
            if d > dmax:
                dmax, idx = d, i
        if dmax > eps:
            return run(seq[:idx + 1])[:-1] + run(seq[idx:])
        return [seq[0], seq[-1]]
    far = max(range(len(pts)), key=lambda i: (pts[i][0] - pts[0][0]) ** 2 + (pts[i][1] - pts[0][1]) ** 2)
    a = run(pts[:far + 1])
    b = run(pts[far:] + [pts[0]])
    return a[:-1] + b[:-1]


def front_y(poly, x):
    """The front (lowest on screen) edge of a footprint at column x: where that stretch of the prop meets the ground."""
    ys = []
    n = len(poly)
    for i in range(n):
        (ax, ay), (bx, by) = poly[i], poly[(i + 1) % n]
        if min(ax, bx) <= x <= max(ax, bx) and ax != bx:
            ys.append(ay + (by - ay) * (x - ax) / (bx - ax))
    if ys:
        return max(ys)
    xs = [p[0] for p in poly]
    end = poly[int(np.argmin(xs))] if x < min(xs) else poly[int(np.argmax(xs))]
    near = [p[1] for p in poly if abs(p[0] - end[0]) < 6]
    return max(near) if near else end[1]


def grow(poly, px):
    """A footprint pushed out by px from its centre (for hurt boxes)."""
    cx = sum(p[0] for p in poly) / len(poly); cy = sum(p[1] for p in poly) / len(poly)
    out = []
    for x, y in poly:
        v = np.array([x - cx, y - cy]); l = np.linalg.norm(v) or 1.0
        out.append([round(x + v[0] / l * px, 1), round(y + v[1] / l * px, 1)])
    return out


def feather(mask, grow_px=2, blur=1.0):
    im = Image.fromarray((mask * 255).astype(np.uint8))
    if grow_px:
        im = im.filter(ImageFilter.MaxFilter(grow_px * 2 + 1))
    return im.filter(ImageFilter.GaussianBlur(blur))


def patch_fill(img, hole, avoid):
    """Stand-in for the painted empty ground: fill `hole` with a nearby stretch of clear floor (copied with a soft edge)."""
    ys, xs = np.nonzero(hole)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    h, w = y1 - y0, x1 - x0
    best = None
    for dy in (h + 16, (h + 16) * 2, (h // 2) + 16, 0):          # in front of a prop is open floor; behind it, the fence
        for dx in (0, w + 16, -(w + 16), (w // 2) + 16, -((w // 2) + 16)):
            if dx == 0 and dy == 0:
                continue
            sy, sx = y0 + dy, x0 + dx
            if sy < 0 or sx < 0 or sy + h > img.shape[0] or sx + w > img.shape[1]:
                continue
            bad = avoid[sy:sy + h, sx:sx + w][hole[y0:y1, x0:x1]].mean()
            if best is None or bad < best[0]:
                best = (bad, sy, sx)
    _, sy, sx = best
    # colour: a smooth fill grown in from the hole's own edge (so mud stays mud, snow stays snow); texture: the fine
    # grain of the nearby clear patch laid on top
    pad = 24
    Y0, X0, Y1, X1 = max(0, y0 - pad), max(0, x0 - pad), min(img.shape[0], y1 + pad), min(img.shape[1], x1 + pad)
    crop = img[Y0:Y1, X0:X1].astype(np.float32)
    hm = hole[Y0:Y1, X0:X1]
    low = crop.copy()
    for c in range(3):                                               # coarse first (fast), then fine
        ch = low[..., c]
        ch[hm] = ch[~hm].mean()
        for size, its in ((31, 60), (15, 80), (7, 80)):
            for it in range(its):
                sm = ndimage.uniform_filter(ch, size)
                ch[hm] = sm[hm]
    patch = img[sy:sy + h, sx:sx + w].astype(np.float32)            # the clear stretch (always inside the picture)
    detail = np.zeros_like(crop)
    detail[y0 - Y0:y1 - Y0, x0 - X0:x1 - X0] = patch - ndimage.gaussian_filter(patch, (2.5, 2.5, 0))
    fill = np.clip(low + detail * 0.8, 0, 255)
    alpha = np.asarray(feather(hm, 4, 3.0)).astype(np.float32)[..., None] / 255.0
    img[Y0:Y1, X0:X1] = (fill * alpha + crop * (1 - alpha)).astype(np.uint8)


# ---- main ------------------------------------------------------------------------------------------------------------
def main():
    args = sys.argv[1:]
    empty = args[args.index('--empty') + 1] if '--empty' in args else None
    for sub in ('', 'props', 'break', 'fx'):
        os.makedirs(os.path.join(OUT, sub), exist_ok=True)
    import shutil
    for sub in ('props', 'break'):
        for f in os.listdir(os.path.join(OUT, sub)):
            fp = os.path.join(OUT, sub, f)
            shutil.rmtree(fp) if os.path.isdir(fp) else os.remove(fp)
    paint = Image.open(os.path.join(REF, 'training_yard_paintover_v1.webp')).convert('RGB')
    big = Image.open(os.path.join(REF, 'upscale', 'training_yard_v1_x4anime.png')).convert('RGB').resize((GW, GH), Image.LANCZOS)
    B = np.array(big)
    d3 = json.load(open(os.path.join(D3, 'yard_3d.json')))
    ids = np.asarray(Image.open(os.path.join(D3, 'yard_ids.png')).convert('RGBA'))
    lv = np.round(ids[..., :3] / (218.0 / 7.0)).astype(int)   # Workbench's flat colours come out at 0.855: level 7 = 218
    pid = lv[..., 0] + lv[..., 1] * 8 + lv[..., 2] * 64
    pid[ids[..., 3] < 128] = 0
    g = np.asarray(Image.open(os.path.join(D3, 'yard_ground.png')).convert('RGBA'))
    step = d3['ray_step']

    # the walkable floor: drop thin bits (snow on rock tops), keep the piece Lofi arrives on, trace it
    walk = g[..., 0] > 127
    walk = ndimage.binary_opening(walk, structure=np.ones((3, 3)), iterations=2)
    lab, n = ndimage.label(walk)
    ex, ey = MARKS['dummy'][0] * A2G / step, MARKS['dummy'][1] * A2G / step   # the open middle is always floor
    floor = lab == lab[int(ey), int(ex)]
    # the bridge's planks and the snow don't quite touch in the 3D (a sliver of bank lip between them): join the two
    # where they come closest, so Lofi can walk off the bridge into the yard and back
    # the deck is the only hard floor here (no snow); its planks have gaps, so close them rather than thin it away
    deck = ndimage.binary_closing((g[..., 0] > 127) & (g[..., 1] <= 127), structure=np.ones((3, 3)), iterations=3)
    dl, _ = ndimage.label(deck)
    deck = dl == dl[int(BRIDGE_PT[1] * SCALE / step), int(BRIDGE_PT[0] * SCALE / step)]
    joint = np.zeros_like(floor)
    for k in range(1, 10):
        joint = ndimage.binary_dilation(deck, iterations=k) & ndimage.binary_dilation(floor, iterations=k)
        if joint.any():
            break
    walk = ndimage.binary_closing(floor | deck | ndimage.binary_dilation(joint, iterations=2), structure=np.ones((3, 3)), iterations=1)
    walk = ndimage.binary_fill_holes(walk)
    outline = [(x * step, y * step) for x, y in trace(walk)]
    outline = rdp(outline, 5.0)
    outline = [[float(min(max(x, 0), GW)), float(min(max(y, 0), GH))] for x, y in outline]

    # props
    props, holes, breaks, sway = [], {}, [], []
    avoid = np.zeros((GH, GW), bool)
    walk_big = np.asarray(Image.fromarray((walk * 255).astype(np.uint8)).resize((GW, GH), Image.NEAREST)) > 127
    for p in d3['props']:
        m = pid == p['id']
        foot = p['footprint']
        if not m.any():
            continue
        avoid |= ndimage.binary_dilation(m, iterations=4)
        a = np.asarray(feather(m, 2, 1.0))
        ys, xs = np.nonzero(a > 8)
        y0, y1, x0, x1 = int(ys.min()), int(ys.max()) + 1, int(xs.min()), int(xs.max()) + 1
        short = p['name'].split('  /')[0]
        key = short.lower().replace(' ', '_')
        if p['break']:
            bname, kind, hp = p['break']
            a = np.asarray(feather(m, 6, 1.2))                            # take all of the painted prop with it
            ys, xs = np.nonzero(a > 8)
            y0, y1, x0, x1 = int(ys.min()), int(ys.max()) + 1, int(xs.min()), int(xs.max()) + 1
            spr = Image.fromarray(B[y0:y1, x0:x1]).convert('RGBA'); spr.putalpha(Image.fromarray(a[y0:y1, x0:x1]))
            spr.save(os.path.join(OUT, 'break', bname + '.png'))
            entry = {'name': bname, 'kind': kind, 'hp': HITS.get(bname, hp), 'texture': RES + 'break/%s.png' % bname,
                     'top_left': [x0, y0], 'sort_y': round(max(q[1] for q in foot), 1), 'footprint': foot,
                     'hurtbox': grow(foot, 14), **BREAK_LOOK[bname]}
            meta = os.path.join(BREAK3D, bname + '.json')
            if os.path.exists(meta):                                # the 3D break: crack frames, then break frames
                bm = json.load(open(meta))[bname]
                dst = os.path.join(OUT, 'break', bname)
                os.makedirs(dst, exist_ok=True)
                frames = []
                for k in range(bm['frames']):
                    Image.open(os.path.join(BREAK3D, bname, '%02d.png' % k)).save(os.path.join(dst, '%02d.png' % k))
                    frames.append(RES + 'break/%s/%02d.png' % (bname, k))
                entry['anim'] = {'frames': frames, 'top_left': bm['crop'][:2], 'crack_frames': bm['crack_frames'], 'fps': bm['fps']}
            breaks.append(entry)
            continue
        if len(foot) > 2 and p['kind'] in ('stump', 'fence', 'fir', 'banner'):
            holes[key] = foot
        wide = p['kind'] == 'fence' and (x1 - x0) > SLICE * 2
        if p['kind'] == 'banner':
            # the cloth sways in the wind, the pole doesn't: split the cut by colour (pale hide and cyan marks)
            P = B[y0:y1, x0:x1].astype(int)
            v = P.max(axis=2); cyan = (P[..., 2] - P[..., 0] > 45) & (P[..., 1] - P[..., 0] > 30)
            cloth = ((v > 138) | cyan) & (m[y0:y1, x0:x1])
            cloth = ndimage.binary_fill_holes(ndimage.binary_closing(cloth, iterations=2))
            cloth = ndimage.binary_opening(cloth, iterations=2)
            ca = np.asarray(feather(cloth, 1, 0.8))
            pole_a = np.clip(a[y0:y1, x0:x1].astype(int) - ca.astype(int), 0, 255).astype(np.uint8)
            for nm, alpha in (('banner_pole', pole_a), ('banner_cloth', ca)):
                spr = Image.fromarray(B[y0:y1, x0:x1]).convert('RGBA'); spr.putalpha(Image.fromarray(alpha))
                spr.save(os.path.join(OUT, 'props', nm + '.png'))
            sort_y = round(max(q[1] for q in foot), 1)
            props.append({'name': 'banner_pole', 'texture': RES + 'props/banner_pole.png', 'top_left': [x0, y0], 'sort_y': sort_y})
            cy, cx = np.nonzero(cloth)
            sway.append({'name': 'banner_cloth', 'texture': RES + 'props/banner_cloth.png', 'top_left': [x0, y0],
                         'sort_y': sort_y + 0.5, 'x_range': [0.0, 1.0], 'hang_y': [float(cy.min()) / (y1 - y0) + 0.03] * 2,
                         'drop': 0.85, 'amp': 0.02, 'grow_up': False, 'lag': 0.0, 'flutter': 0.7})
            continue
        if wide:
            k = 0
            for sx in range(x0, x1, SLICE):
                exx = min(x1, sx + SLICE)
                part = a[y0:y1, sx:exx]
                if part.max() < 9:
                    continue
                spr = Image.fromarray(B[y0:y1, sx:exx]).convert('RGBA'); spr.putalpha(Image.fromarray(part))
                nm = '%s_%02d' % (key, k); k += 1
                spr.save(os.path.join(OUT, 'props', nm + '.png'))
                props.append({'name': nm, 'texture': RES + 'props/%s.png' % nm, 'top_left': [sx, y0],
                              'sort_y': round(front_y(foot, (sx + exx) / 2.0), 1)})
            continue
        spr = Image.fromarray(B[y0:y1, x0:x1]).convert('RGBA'); spr.putalpha(Image.fromarray(a[y0:y1, x0:x1]))
        spr.save(os.path.join(OUT, 'props', key + '.png'))
        sort_y = round(max(q[1] for q in foot), 1)
        entry = {'name': key, 'texture': RES + 'props/%s.png' % key, 'top_left': [x0, y0], 'sort_y': sort_y}
        if p['kind'] == 'fir' and short.startswith(SWAY_FIRS):
            hgt = float(y1 - y0)
            entry['sway'] = {'x_range': [0.0, 1.0], 'hang_y': [(sort_y - y0) / hgt] * 2, 'drop': (sort_y - y0) / hgt,
                             'amp': 4.0 / (x1 - x0), 'grow_up': True, 'lag': 0.45, 'flutter': 0.0}
        props.append(entry)

    # the ground: the painting, with the breakables' own pixels painted out (they break off it)
    G = np.array(Image.open(empty).convert('RGB').resize((GW, GH), Image.LANCZOS)) if empty else B.copy()
    if not empty:
        avoid2 = avoid | ~walk_big
        for br in breaks:
            p = next(q for q in d3['props'] if q['break'] and q['break'][0] == br['name'])
            own = pid == p['id']
            hole = ndimage.binary_dilation(own, iterations=9)                # the painted prop is a little wider than the 3D one
            oy = np.nonzero(own.any(axis=1))[0]
            low_rows = np.zeros_like(own); low_rows[(oy.min() + oy.max()) // 2:, :] = True
            hole |= ndimage.binary_dilation(own, iterations=24) & low_rows    # its painted feet and shadow sit a little lower
            fp = Image.new('L', (GW, GH), 0)                                 # and its painted shadow lies on the ground round its base
            ImageDraw.Draw(fp).polygon([tuple(q) for q in grow(br['footprint'], 26)], fill=255)
            hole |= np.asarray(fp) > 0
            patch_fill(G, hole, avoid2)
    Image.fromarray(G).save(os.path.join(OUT, 'ground.png'))

    # snow (footprints) and the river
    up = lambda arr, blur: Image.fromarray(arr).resize((GW, GH), Image.BILINEAR).filter(ImageFilter.GaussianBlur(blur))
    snow = (g[..., 1] > 127).astype(np.uint8) * 255
    up(snow, 3.0).save(os.path.join(OUT, 'fx', 'snow_mask.png'))
    wat3d = ndimage.binary_dilation(g[..., 2] > 127, iterations=2)
    region = np.asarray(Image.fromarray((wat3d * 255).astype(np.uint8)).resize((GW, GH), Image.NEAREST)) > 127
    P = B.astype(int); r_, g_, b_ = P[..., 0], P[..., 1], P[..., 2]; v = P.max(axis=2)
    water = (b_ - r_ >= 30) & (v <= 170) & (g_ - r_ >= 12)
    fb = np.zeros_like(region)
    fx0, fy0, fx1, fy1 = [int(c * SCALE) for c in FALL_BOX]; fb[fy0:fy1, fx0:fx1] = True
    wm = (water | ((v > 150) & fb)) & region & (pid == 0)
    wm = ndimage.binary_opening(ndimage.binary_closing(wm, iterations=2), iterations=2)
    wmi = Image.fromarray((wm * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2.0))
    bx = wmi.point(lambda q: 255 if q > 20 else 0).getbbox()
    bx = (max(0, bx[0] - 8), max(0, bx[1] - 8), min(GW, bx[2] + 8), min(GH, bx[3] + 8))
    big.crop(bx).save(os.path.join(OUT, 'fx', 'water_base.png'))
    wmi.crop(bx).save(os.path.join(OUT, 'fx', 'water_mask.png'))
    fall_uv = [(fx0 - bx[0]) / (bx[2] - bx[0]), (fy0 - bx[1]) / (bx[3] - bx[1]), (fx1 - bx[0]) / (bx[2] - bx[0]), (fy1 - bx[1]) / (bx[3] - bx[1])]

    marks = {k: [round(x * A2G, 1), round(y * A2G, 1)] for k, (x, y) in MARKS.items()}
    data = {'scale': SCALE, 'size': [GW, GH], 'ground': RES + 'ground.png', 'walk': outline, 'holes': holes,
            'props': props, 'breakables': breaks, 'marks': marks,
            # where Lofi steps off the level: the bridge's end at the left edge (back to the village), the gate path at
            # the top edge (on to the gate, not built yet)
            'exits': {'to_village': [[0, 1640], [150, 1560], [260, 1900], [0, 2048]],
                      'to_gate': [[2560, 0], [2900, 0], [2860, 90], [2580, 90]]},
            'fx': {'snow_mask': RES + 'fx/snow_mask.png', 'sway': sway,
                   'water': {'base': RES + 'fx/water_base.png', 'mask': RES + 'fx/water_mask.png', 'top_left': [bx[0], bx[1]],
                             'flow': list(FLOW), 'fall_dir': list(FALL_DIR), 'fall_uv': fall_uv},
                   'fall_center': [(FALL_BOX[0] + FALL_BOX[2]) / 2 * SCALE, (FALL_BOX[1] + FALL_BOX[3]) / 2 * SCALE]},
            'source': 'training_yard_paintover_v1.webp', 'empty_ground': bool(empty)}
    json.dump(data, open(os.path.join(GAME, 'data', 'levels', 'training_yard.json'), 'w'), indent=1)

    # check picture (painting px): walkable outline green, solid footprints red, breakables orange, exits blue
    os.makedirs(os.path.join(GAME, 'build', 'training_yard'), exist_ok=True)
    chk = Image.fromarray(G).resize(paint.size, Image.LANCZOS); dr = ImageDraw.Draw(chk)
    h2 = lambda pts: [(x / SCALE, y / SCALE) for x, y in pts]
    dr.line(h2(outline) + [h2(outline)[0]], fill=(60, 255, 90), width=2)
    for v_ in holes.values():
        dr.polygon(h2(v_), outline=(255, 60, 60))
    for b in breaks:
        dr.polygon(h2(b['footprint']), outline=(255, 160, 30))
    for v_ in data['exits'].values():
        dr.polygon(h2(v_), outline=(60, 160, 255))
    for k, (x, y) in marks.items():
        dr.ellipse((x / SCALE - 6, y / SCALE - 6, x / SCALE + 6, y / SCALE + 6), fill=(60, 160, 255))
    chk.save(os.path.join(GAME, 'build', 'training_yard', '_check_layout.png'))
    print('TRAINING YARD CUT', len(outline), 'outline points,', len(props), 'props,', len(breaks), 'breakables,', len(holes), 'solid')


if __name__ == '__main__':
    main()
