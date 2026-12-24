"""Level 1's open land, cut for the game: the thaw (thaw_1..6) and the rock spires valley (spires_1..6), 23 Dec 2026.

Painted over the 3D (art_sources/art_3d/astra/level1_open/paint; out/land_stacked.png is all twelve paintings on top of each other in the right
order). The floor, what blocks it and which object is where come from the same 3D (tools/art/open_from_3d.py -> build/open), the shade from
art_3d/level1_open/shadow.py. The land is handled as ONE picture (some spires reach over two tiles). Everything is in WORLD game px.
  - twelve ground pictures, one per tile, at the tile's own origin; they only overlap by a few px, so nothing is stored twice
  - one floor: all the ground that is free, also behind the spires (they turn a little see-through then: SeeThrough), as one outline with
    holes; never where he would stand on something that is no piece of its own. The lake's ice is floor
  - what stands free on that floor becomes its own pieces, sorted at its foot; wide rocks in slices, because their feet are curved
  - footprint masks: only painted snow (no prints on the dry grass, none on the ice)

  python tools/art/cut_open.py big [tile ...]     enlarges the paintings (Real-ESRGAN) -> build/open/<tile>_big.png
  python tools/art/cut_open.py                    everything else -> art/world/open/*, art/world/shade/open.png, data/levels/open.json,
                                                  build/open/_check.jpg
"""
import filecmp, hashlib, inspect, json, os, shutil, subprocess, sys, time
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cut_training_yard as cy                                         # rdp, feather
import cut_road as cr                                                  # outline_of, smooth, ESRGAN
Image.MAX_IMAGE_PIXELS = None
GAME, A3 = cy.GAME, cr.A3
LAND3 = os.path.join(A3, 'level1_open'); PAINT = os.path.join(A3, 'astra', 'level1_open', 'paint', 'out'); D3 = os.path.join(GAME, 'build', 'open')
OUT, RES = os.path.join(GAME, 'art', 'world', 'open'), 'res://art/world/open/'
GW, GH, S = 3072, 2048, 4
COL, ROW = [11136, 13440, 15744, 18816], [-4972, -3436, -1900, -364, 1684]
NAMES = [['spires_4', 'spires_5', 'spires_6'], ['spires_1', 'spires_2', 'spires_3'], ['thaw_1', 'thaw_2', 'thaw_3'], ['thaw_4', 'thaw_5', 'thaw_6']]
TILES = {n: (COL[c], ROW[r]) for r, row in enumerate(NAMES) for c, n in enumerate(row)}             # drawn in this order: right over left, lower over upper
X0, Y0, X1, Y1 = COL[0], ROW[0], COL[-1], ROW[-1]; FW, FH = X1 - X0, Y1 - Y0; W, H = FW // S, FH // S
OVER = 16                                                              # px a picture runs on under the next one
CAMP = (8832, -992, 11904, 1056); FADE = 180                          # the road's last picture; ours fades in over its end
FROM_X = 11500                                                         # the road's own floor ends at x 11904
BODY, HEAD, LANE = 56, 104, 400                                                   # px: half of the narrowest way that counts as floor; how much of him must show over a thing in front of him; the longest stretch of a path that may pass behind a spire's tip
# ways kept open by hand (world px): behind the thin top of a spruce, between the two spires on the west side; and south of the great spire,
# between its foot and the end of the bone, from the lake to the east
GAPS = [[(12960, -2840), (13128, -2866), (13300, -2880)], [(14930, -1490), (15067, -1498), (15200, -1520)]]
# the thin end of the bone south of the great spire gives way a little, so there is room to run between the two
GIVES = [[(15016, -1474), (15124, -1474), (15124, -1445), (15016, -1445)]]
# open ground beyond the edge the 3D had planned, up to the painted rocks: a bay in the south-east
MORE = [[(17440, 1400), (17500, 1412), (17704, 1452), (17706, 1500), (17775, 1504), (17858, 1460), (17872, 1410), (17800, 1340), (17600, 1330)]]
# the painter gave these two rocks a thicker front than the 3D has (world px): their foot goes down to this line
THICK = [[(16852, -1126), (16906, -1100), (16960, -1096), (17014, -1084), (17068, -1082), (17122, -1094), (17176, -1116), (17176, -1210), (16852, -1210)],
         [(14132, 210), (14164, 220), (14196, 230), (14228, 238), (14260, 238), (14292, 226), (14324, 204), (14324, 150), (14132, 150)]]


def share(t):
    """a tile's own part of the land: x, y, width, height in world px"""
    x, y = TILES[t]; c, r = COL.index(x), ROW.index(y); return x, y, COL[c + 1] - x + (OVER if c < 2 else 0), ROW[r + 1] - y + (OVER if r < 3 else 0)


def enlarge(tiles):
    """2 x the painting, the same way as the road (Real-ESRGAN x4 anime, then halved)"""
    land = Image.open(os.path.join(PAINT, 'land_stacked.png')).convert('RGBA'); lx, ly = json.load(open(os.path.join(PAINT, 'land_stacked.json')))['top_left_game_px']; M = 40
    for t in tiles:
        x, y, w, h = share(t); a = [(x - lx) // 2, (y - ly) // 2, (x - lx + w) // 2, (y - ly + h) // 2]; b = [max(a[0] - M, 0), max(a[1] - M, 0), min(a[2] + M, land.width), min(a[3] + M, land.height)]
        q = np.asarray(land.crop(b)).copy(); solid = q[..., 3] > 127
        if not solid.all():                                              # beside the camp's picture nothing is painted: carry the edge on
            i = nd.distance_transform_edt(~solid, return_distances=False, return_indices=True); q = q[i[0], i[1]]
        p, e = os.path.join(D3, t + '_paint.png'), os.path.join(D3, t + '_x4.png'); Image.fromarray(q[..., :3]).save(p); subprocess.run([cr.ESRGAN, '-i', p, '-o', e, '-n', 'realesrgan-x4plus-anime', '-s', '4'], check=True, capture_output=True)
        im = Image.open(e).convert('RGB'); im = im.resize((im.width // 2, im.height // 2), Image.LANCZOS); u, v = (a[0] - b[0]) * 2, (a[1] - b[1]) * 2; im.crop((u, v, u + w, v + h)).save(os.path.join(D3, t + '_big.png'), compress_level=3); os.remove(e); os.remove(p); print('BIG', t, (w, h), flush=True)


def ids_of(t):
    a = np.asarray(Image.open(os.path.join(D3, t + '_ids.png')).convert('RGBA')); lv = np.round(a[..., :3] / (255.0 / 7)).astype(np.int32); return np.where(a[..., 3] > 127, lv[..., 0] + lv[..., 1] * 8 + lv[..., 2] * 64, 0)


def drawn(poly, k=S, size=None):
    im = Image.new('L', size or (W, H), 0); ImageDraw.Draw(im).polygon([((x - X0) / k, (y - Y0) / k) for x, y in poly], fill=1); return np.asarray(im) > 0


def grow(m, r): return nd.distance_transform_edt(~m) <= r + .3
def shrink(m, r): return nd.distance_transform_edt(np.pad(m, 1))[1:-1, 1:-1] > r + .3
def half(a): return a[S // 2::S, S // 2::S]


def rdp(pts, eps):
    """cut_training_yard.rdp, a whole stretch at a time"""
    p = np.array(pts, float); far = int(np.argmax(((p - p[0]) ** 2).sum(1))); keep = []
    for part in (np.arange(far + 1), np.append(np.arange(far, len(p)), 0)):
        stay = np.zeros(len(part), bool); stay[[0, -1]] = True; todo = [(0, len(part) - 1)]
        while todo:
            i, j = todo.pop()
            if j - i < 2: continue
            a, b, q = p[part[i]], p[part[j]], p[part[i + 1:j]]; n = np.linalg.norm(b - a); d = np.linalg.norm(q - a, axis=1) if n < 1e-6 else np.abs((b - a)[0] * (a - q)[:, 1] - (b - a)[1] * (a - q)[:, 0]) / n; k = int(np.argmax(d))
            if d[k] > eps: stay[i + 1 + k] = True; todo += [(i, i + 1 + k), (i + 1 + k, j)]
        keep += [tuple(p[v]) for v in part[stay][:-1]]
    return keep


def polygons(mask, tol):
    ys, xs = np.nonzero(mask.any(1))[0], np.nonzero(mask.any(0))[0]; y, x = int(ys[0]), int(xs[0]); m = mask[y:ys[-1] + 1, x:xs[-1] + 1]
    return [[round(float(u) + X0, 1), round(float(v) + Y0, 1)] for u, v in rdp([((a + x) * S, (b + y) * S) for a, b in cr.outline_of(m)], tol)]


def level(gx):
    t = lambda v: (lambda c: c * c * (3 - 2 * c))(np.clip(v, 0, 1)); fx = gx * .75 - 4896; return .68 + 1.65 * t((fx - 810) / 1572) + .20 * t((fx - 2470) / 1240) + 1.52 * t((fx - 3640) / 596)


def paths():
    """the trodden paths as they show on the map (from the 3D's walk check)"""
    import csv
    r = {}
    for q in csv.DictReader(open(os.path.join(LAND3, 'checks', 'ways.csv'))):
        if float(q['lateral_m']) == 0: x, y = float(q['gx']), float(q['gy']); r.setdefault(q['way'], []).append([round(x), round(y - 97.08 * (float(q['z']) - level(x)))])
    return {k: v[::24] + v[-1:] for k, v in r.items()}


def slices(m, foot, y0):
    """[(first column, last column, foot)] of a piece: a new slice wherever its foot has moved by more than 34 px, at most 420 px wide, never narrower than 90"""
    n = m.shape[1]; cols = np.nonzero(m.any(0))[0]; f = np.full(n, np.nan)
    for i, v in foot.items():
        if 0 <= i < n: f[i] = v
    ok = np.nonzero(~np.isnan(f))[0]
    if not len(ok): return [(int(cols[0]), int(cols[-1]) + 1, None)]
    f = np.interp(np.arange(n), ok, f[ok]); f = nd.maximum_filter1d(f, 25); out, a = [], int(cols[0]); end = int(cols[-1]) + 1
    while a < end:
        b = a + 1; lo = hi = f[a]
        while b < end and b - a < 420:
            lo, hi = min(lo, f[b]), max(hi, f[b])
            if hi - lo > 34 and b - a >= 90: break
            b += 1
        if end - b < 90: b = end
        out.append((a, b, float(f[a:b].max()))); a = b
    return out


def land(say):
    """the whole land as one: picture, owner of every px (number of the object), floor, what blocks the floor, the objects"""
    # the whole land: picture, owner of every px, floor
    pic = np.zeros((FH, FW, 3), np.uint8)
    for t in TILES: x, y, w, h = share(t); pic[y - Y0:y - Y0 + h, x - X0:x - X0 + w] = np.asarray(Image.open(os.path.join(D3, t + '_big.png')).convert('RGB'))
    gid, objs, num = np.zeros((FH, FW), np.uint16), [None], {}; best = np.full((H, W), -1.); floor, block = np.zeros((H, W), np.uint8), np.zeros((H, W), np.uint16)
    for t, (ox, oy) in TILES.items():
        meta = json.load(open(os.path.join(D3, t + '.json'))); z = np.load(os.path.join(D3, t + '.npz')); to = np.zeros(513, np.uint16)
        for o in meta['objects']:
            if o['name'] not in num: num[o['name']] = len(objs); objs.append(dict(name=o['name'], kind='thin' if o['name'].startswith(('birch', 'dead_tree')) else o['kind']))      # thin: bare branches, he shows through them
            to[o['id']] = num[o['name']]
        yy, xx = np.mgrid[0:GH // S, 0:GW // S]; d = np.minimum(np.minimum(xx, GW // S - 1 - xx), np.minimum(yy, GH // S - 1 - yy)).astype(float); i, j = (ox - X0) // S, (oy - Y0) // S; sl = (slice(j, j + GH // S), slice(i, i + GW // S)); take = d > best[sl]
        floor[sl] = np.where(take, z['floor'], floor[sl]); block[sl] = np.where(take, to[z['block']], block[sl]); best[sl] = np.where(take, d, best[sl]); full = np.repeat(np.repeat(take, S, 0), S, 1); q = (slice(oy - Y0, oy - Y0 + GH), slice(ox - X0, ox - X0 + GW)); gid[q] = np.where(full, to[ids_of(t)], gid[q])
    kind = np.array([''] + [o['kind'] for o in objs[1:]]); say('land put together,', len(objs) - 1, 'objects')
    # rock that is painted a little further than its 3D belongs to the rock
    lum = nd.uniform_filter(pic.mean(-1).astype(np.float32), 5); blue = nd.uniform_filter(pic[..., 2].astype(np.float32) - pic[..., 0], 5); slate = (lum < 96) & (blue > 5); thick = np.zeros((FH, FW), bool)
    for q in THICK: thick |= drawn(q, 1, (FW, FH))
    rock = np.isin(kind, ['rock', 'spire'])[gid]; near, idx = nd.distance_transform_edt(~rock[::2, ::2], return_indices=True); near = np.repeat(np.repeat(near * 2, 2, 0), 2, 1); add = (gid == 0) & slate & ((near < 26) | thick); add = nd.binary_opening(add, iterations=2)
    src = gid[::2, ::2][idx[0], idx[1]]; src = np.repeat(np.repeat(src, 2, 0), 2, 1); gid[add] = src[add]; ah = half(add) & half(thick); block[ah] = half(src)[ah]; say('painted edges added to the rocks', int(add.sum()))
    return pic, gid, floor, block, objs


def kept_land(say):
    """land(), kept in build/open/_land until a painting, an ID picture or the function itself changes"""
    d = os.path.join(D3, '_land'); src = [os.path.join(D3, t + e) for t in TILES for e in ('_big.png', '_ids.png', '.npz', '.json')]; key = hashlib.md5((inspect.getsource(land) + str(THICK) + str([os.path.getmtime(f) for f in src])).encode()).hexdigest(); names = ('pic', 'gid', 'floor', 'block'); kf = os.path.join(d, 'key.json')
    if os.path.exists(kf) and json.load(open(kf))['key'] == key: r = [np.load(os.path.join(d, n + '.npy')) for n in names]; say('land taken from the last run'); return (*r, json.load(open(kf))['objs'])
    r = land(say); os.makedirs(d, exist_ok=True); [np.save(os.path.join(d, n + '.npy'), v) for n, v in zip(names, r)]; json.dump(dict(key=key, objs=r[4]), open(kf, 'w')); return r


NEW = os.path.join(D3, '_new')


def publish(shade_file, text):
    """swaps in what has changed since the last cut, takes away what is gone, the data file last"""
    news, gone = 0, 0
    for sub in ('', 'props', 'fx'):
        to = os.path.join(OUT, sub); os.makedirs(to, exist_ok=True); have = {f for f in os.listdir(to) if f.endswith('.png')}; want = {f for f in os.listdir(os.path.join(NEW, sub)) if f.endswith('.png')}
        for f in want:
            a, b = os.path.join(NEW, sub, f), os.path.join(to, f)
            if f not in have or not filecmp.cmp(a, b, False): shutil.copyfile(a, b); news += 1
        for f in have - want:
            for e in ('', '.import'):
                if os.path.exists(os.path.join(to, f + e)): os.remove(os.path.join(to, f + e))
            gone += 1
    b = os.path.join(GAME, 'art', 'world', 'shade', 'open.png')
    if not os.path.exists(b) or not filecmp.cmp(shade_file, b, False): shutil.copyfile(shade_file, b); news += 1
    open(os.path.join(GAME, 'data', 'levels', 'open.json'), 'w').write(text); shutil.rmtree(NEW); return news, gone


def size_of(f):
    with Image.open(f) as im: return im.size


def save_png(job): a, f, k = job; Image.fromarray(a).save(f, **k)


def main():
    began = time.time(); say = lambda *a: print('%4.0f s' % (time.time() - began), *a, flush=True)
    shutil.rmtree(NEW, ignore_errors=True)
    for sub in ('props', 'fx'): os.makedirs(os.path.join(NEW, sub))
    pic, gid, floor, block, objs = kept_land(say); kind = np.array([''] + [o['kind'] for o in objs[1:]])
    # the floor: free ground he can be seen on, joined to the paths, nothing narrower than he needs
    tf = json.load(open(os.path.join(LAND3, 'out', 'tile_frames.json')))['open_land']; field = grow(drawn(tf['walk_edge_game_px']) | drawn(tf['gate_game_px']), 14); routes = paths(); q = half(gid); gives, more = np.zeros((H, W), bool), np.zeros((H, W), bool)
    for v in GIVES: gives |= drawn(v)
    for v in MORE: more |= drawn(v) & (q == 0)
    free = (floor > 0) & ((block == 0) | gives) & (field | more); free[:, :(FROM_X - X0) // S] = False; seen = q == 0
    up = HEAD // S; above = np.zeros_like(q); above[up:] = q[:-up]; soft = np.isin(kind, ['bush', 'thin', '']); lowkind = np.isin(kind, ['rock', 'prop', 'fire'])
    behind = free & ~seen  # hidden by something: he goes behind it, however tall it is; only its foot stops him

    def reach(m, r):
        core = shrink(m, r); lab, _ = nd.label(core); keep = {int(lab[(y - Y0) // S, (x - X0) // S]) for v in routes.values() for x, y in v if X0 <= x < X1 and Y0 <= y < Y1} - {0}; return grow(np.isin(lab, list(keep)), r) & m
    # a trodden path that passes behind the tip of a spire stays open there (at most LANE px); behind a whole spire it stays shut
    lane = np.zeros_like(free); open_ = shrink((free & seen) | behind, 6); at = lambda x, y: (min(max(int((y - Y0) // S), 0), H - 1), min(max(int((x - X0) // S), 0), W - 1)); lanes = []
    for k_, v in routes.items():
        line = [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for a, b in zip(v, v[1:]) for n in [max(int(np.hypot(b[0] - a[0], b[1] - a[1]) // 8), 1)] for i in range(n)]; run = []
        for x, y in line:
            if x < FROM_X or open_[at(x, y)]:
                if run and len(run) * 8 <= LANE and run[0] != line[0]:
                    lanes.append((k_, len(run) * 8, [round(c_) for c_ in run[0]])); im = Image.new('L', (W, H)); ImageDraw.Draw(im).line([((a - X0) / S, (b - Y0) / S) for a, b in [(2 * run[0][0] - run[min(9, len(run) - 1)][0], 2 * run[0][1] - run[min(9, len(run) - 1)][1])] + run + [(2 * run[-1][0] - run[max(-10, -len(run))][0], 2 * run[-1][1] - run[max(-10, -len(run))][1])]], fill=1, width=3); lane |= grow(np.asarray(im) > 0, 78 / S) & free
                run = []
            else: run.append((x, y))
    for v in GAPS: im = Image.new('L', (W, H)); ImageDraw.Draw(im).line([((a - X0) / S, (b - Y0) / S) for a, b in v], fill=1, width=3); lane |= grow(np.asarray(im) > 0, 78 / S) & free
    say('lanes behind the tips of spires', lanes)
    def standing(ok):
        walk = reach((free & seen) | ok | lane, BODY / S); walk = nd.binary_closing(np.pad(walk, 4), iterations=2)[4:-4, 4:-4] & free & ~lost; walk = reach(walk, BODY / S - 1); lab, k = nd.label(walk); walk = lab == 1 + int(np.argmax(nd.sum(walk, lab, range(1, k + 1))))
        inner, k = nd.label(nd.binary_fill_holes(walk) & ~walk); size = nd.sum(inner > 0, inner, np.arange(k + 1)); walk |= (inner > 0) & (size < 60)[inner]
        caps = [n for n in range(1, k + 1) if 60 <= size[n] < 1200 and (lane & grow(inner == n, 2)).any() and (free & soft[above])[inner == n].mean() > .8]; return walk | np.isin(inner, caps), len(caps)      # a tip's cap beside a lane would be an island he bumps into, though his head shows over it
    boxes, bb = nd.find_objects(gid), nd.find_objects(block)

    def stands_free(n, wide):
        """how much of a thing's rim is floor, if that is enough for a piece of its own; else 0"""
        o, bx = objs[n], boxes[n - 1] if n <= len(boxes) else None
        if bx is None or o['kind'] == 'old': return 0
        y0, y1, x0, x1 = bx[0].start, bx[0].stop, bx[1].start, bx[1].stop; c = (slice(max(y0 // S - 5, 0), min(y1 // S + 6, H)), slice(max(x0 // S - 5, 0), min(x1 // S + 6, W))); m = q[c] == n
        if m.sum() < 12 or (x0 + x1) / 2 + X0 < CAMP[2] - 60 and CAMP[1] < Y0 + y1 < CAMP[3] and o['kind'] != 'bush': return 0      # still the camp's: cut with the road
        rim = nd.binary_dilation(m, iterations=3) & ~nd.binary_dilation(m, iterations=1); part = float((wide[c] & rim).sum() / max(rim.sum(), 1)); return part if part >= {'spire': .30, 'rock': .50, 'prop': .30, 'fire': .3, 'bush': .35, 'tree': .34, 'thin': .3}[o['kind']] else 0
    # he may stand behind something low only if it is a piece that is drawn over him; rocks of the rim are not, so their tops are no floor
    lost = np.zeros((H, W), bool); hard = np.isin(kind, ['rock', 'prop', 'fire', 'spire', 'tree', 'thin'])
    for go in range(6):
        walk, caps = standing(behind & ~lost); wide = grow(walk, 1); own = np.zeros(len(objs), bool)
        for n in range(1, len(objs)): own[n] = stands_free(n, wide) > 0
        bad = walk & hard[q] & ~own[q]; say('round', go + 1, 'floor on things without a piece:', int(bad.sum()) * S * S, 'px2')
        if not bad.any(): break
        lost |= hard[q] & ~own[q]
    say('floor found; caps of tips opened:', caps)
    outline = polygons(nd.binary_fill_holes(walk), 6.0); inner, k = nd.label(nd.binary_fill_holes(walk) & ~walk); holes = [polygons(inner == n, 5.0) for n in range(1, k + 1) if (inner == n).sum() >= 60]; say('outline', len(outline), 'points,', len(holes), 'holes with', sum(map(len, holes)))
    ice = floor == 2; lab, k = nd.label(nd.binary_closing(ice, iterations=2)); ice = nd.binary_fill_holes(lab == 1 + int(np.argmax(nd.sum(ice, lab, range(1, k + 1))))); lake = polygons(ice, 4.0)
    # what stands free on it: pieces
    props, cut = [], []; wide = grow(walk, 1)
    twigs = []
    for n in range(1, len(objs)):
        if objs[n]['kind'] == 'bush' and n <= len(boxes) and boxes[n - 1] is not None and boxes[n - 1][0].stop - boxes[n - 1][0].start >= 58: twigs.append([n, boxes[n - 1][1].start, boxes[n - 1][1].stop, boxes[n - 1][0].start, boxes[n - 1][0].stop])
    twigs.sort(key=lambda v: v[4]); heads = []
    for n, x0, x1, y0, y1 in twigs:
        h_ = next((v for v in heads if y1 - v[5] <= 26 and x0 < v[2] + 8 and x1 > v[1] - 8 and max(x1, v[2]) - min(x0, v[1]) <= 420), None)
        if h_: h_[0].append(n); h_[1], h_[2], h_[3], h_[4] = min(h_[1], x0), max(h_[2], x1), min(h_[3], y0), max(h_[4], y1)
        else: heads.append([[n], x0, x1, y0, y1, y1])
    team = {v[0][0]: v[0] for v in heads}
    for n in range(1, len(objs)):
        o, bx = objs[n], boxes[n - 1] if n <= len(boxes) else None
        if bx is None or o['kind'] == 'old': continue
        y0, y1, x0, x1 = bx[0].start, bx[0].stop, bx[1].start, bx[1].stop; foot_y = Y0 + y1; part = stands_free(n, wide)
        if not part: continue
        mates = [n]
        if o['kind'] == 'bush':                                              # a tuft he steps over; or a neighbour has it already
            if n not in team: continue
            mates = team[n]; b_ = [boxes[i - 1] for i in mates]; y0, y1, x0, x1 = min(v[0].start for v in b_), max(v[0].stop for v in b_), min(v[1].start for v in b_), max(v[1].stop for v in b_); foot_y = Y0 + y1
        if (x0 + x1) / 2 + X0 < CAMP[2] - 60 and CAMP[1] < foot_y < CAMP[3]: continue     # still the camp's: cut with the road
        p = 8; Y, X_ = max(y0 - p, 0), max(x0 - p, 0); f = (slice(Y, min(y1 + p, FH)), slice(X_, min(x1 + p, FW))); full = np.isin(gid[f], mates); al = np.asarray(cy.feather(full, 2, 1.0)); foot = {}
        if n <= len(bb) and bb[n - 1] is not None:
            w_ = bb[n - 1]; b = block[w_] == n; low_ = b.shape[0] - 1 - np.argmax(b[::-1], 0)
            for i in np.nonzero(b.any(0))[0]:
                for e in range(S): foot[(w_[1].start + int(i)) * S + e - X_] = (w_[0].start + int(low_[i]) + 1) * S
        for a, b_, fy in (slices(al > 20, foot, Y) if o['kind'] in ('spire', 'rock', 'prop') else [(0, al.shape[1], max(foot.values()) if foot else None)]):
            a_, e_ = max(a - (1 if a else 0), 0), min(b_ + 1, al.shape[1]); w = al[:, a_:e_]; rows = np.nonzero(w.max(1) > 4)[0]
            if not len(rows): continue
            r0, r1 = int(rows[0]), int(rows[-1]) + 1; name = 'open_%s_%s' % (o['name'].lower().replace('-', '_'), chr(97 + len([1 for v in props if v['of'] == o['name']]))); g = pic[f][r0:r1, a_:e_]; Image.fromarray(np.dstack([g, w[r0:r1]])).save(os.path.join(NEW, 'props', name + '.png')); bottom = Y0 + Y + r1 - p
            props.append(dict(name=name, texture=RES + 'props/%s.png' % name, top_left=[X0 + X_ + a_, Y0 + Y + r0], sort_y=float(min(Y0 + fy if fy else bottom, bottom, Y1 - 1)), kind=o['kind'], share=round(part, 2), of=o['name']))
        cut += mates
    assert all(any(x <= p['top_left'][0] + 40 < x + w and y <= p['sort_y'] < y + h for x, y, w, h in map(share, TILES)) for p in props), 'a piece without a tile'
    say('pieces', len(props), 'of', len(cut), 'things')
    # the ground pictures and the footprint masks
    grounds, jobs = [], []; ph = pic[::2, ::2].astype(np.float32); gh = gid[::2, ::2]; icy = np.repeat(np.repeat(grow(ice, 2), 2, 0), 2, 1); snow = (ph[..., 2] - ph[..., 0] > 26) & (ph.mean(-1) > 112) & ~icy & (soft[gh] | np.isin(gh, cut)); snow = nd.gaussian_filter(nd.binary_opening(snow, iterations=2).astype(np.float32), 1.6)
    for t in TILES:
        x, y, w, h = share(t); a = np.full((h, w), 255, np.uint8); yy, xx = np.mgrid[0:h, 0:w].astype(np.float32); wy = yy + y
        if x == COL[0] and y < CAMP[3] and y + h > CAMP[1]:                 # over the end of the camp's picture: fades in, no line
            ins = (wy >= CAMP[1]) & (wy < CAMP[3]); v = np.maximum(cr.smooth(xx / FADE), np.maximum(cr.smooth(1 - (wy - CAMP[1]) / FADE), cr.smooth(1 - (CAMP[3] - wy) / FADE))); a = np.where(ins, v * 255, 255).astype(np.uint8)
        c = pic[y - Y0:y - Y0 + h, x - X0:x - X0 + w]; jobs.append((np.dstack([c, a]) if a.min() < 255 else c, os.path.join(NEW, t + '.png'), dict(compress_level=6))); i, j = (x - X0) // 2, (y - Y0) // 2; jobs.append(((np.clip(snow[j:j + h // 2, i:i + w // 2], 0, 1) * 255).astype(np.uint8), os.path.join(NEW, 'fx', t + '_snow.png'), dict(optimize=True)))
        grounds.append(dict(name=t, texture=RES + t + '.png', at=[x, y], size=[w, h], snow_mask=RES + 'fx/%s_snow.png' % t))
    with ProcessPoolExecutor(4) as ex: list(ex.map(save_png, jobs))
    say('grounds written')
    # shade: on ground that shows, or under a piece that is drawn over it; not where the road's own shade lies already
    import pack_cast_shadows as ps
    ps.A3 = LAND3; shade, near_ = np.zeros((FH // 2, FW // 2), np.float32), np.full((FH // 2, FW // 2), -1., np.float32); have = os.path.exists(os.path.join(LAND3, 'world_shadows', 'spires_6_base.png'))
    for t, (ox, oy) in TILES.items() if have else ():
        m = ps.tile_mask(t); yy, xx = np.mgrid[0:GH // 2, 0:GW // 2]; d = np.minimum(np.minimum(xx, GW // 2 - 1 - xx), np.minimum(yy, GH // 2 - 1 - yy)).astype(np.float32); sl = (slice((oy - Y0) // 2, (oy - Y0) // 2 + GH // 2), slice((ox - X0) // 2, (ox - X0) // 2 + GW // 2)); take = d > near_[sl]; shade[sl] = np.where(take, m, shade[sl]); near_[sl] = np.where(take, d, near_[sl])
    shade *= (gh == 0) | np.isin(gh, cut); shade = nd.gaussian_filter(shade, .6); lab, k = nd.label(shade > .5); size = nd.sum(np.ones_like(shade), lab, np.arange(k + 1)); shade[(size < 40)[lab] & (lab > 0)] = 0
    shade[(CAMP[1] - Y0) // 2:(CAMP[3] - Y0) // 2, :(CAMP[2] - X0) // 2] = 0
    shade_file = os.path.join(NEW, '_shade.dat'); Image.fromarray((np.clip(shade, 0, 1) * 255).astype(np.uint8)).save(shade_file, format='PNG', optimize=True)
    say('shade', 'written, %.1f%% of the land' % (100 * (shade > .5).mean()) if have else 'NOT there yet (art_3d/level1_open/shadow.py)')
    text = json.dumps(dict(box=[X0, Y0, X1, Y1], grounds=grounds, zones={'open_land': [X0, Y0, FW, FH]}, walk=outline, holes=holes, ice=lake, props=props, fires={}, shade=dict(texture='res://art/world/shade/open.png', rect=[X0, Y0, FW, FH]), routes={'open_land': routes}))
    np.savez_compressed(os.path.join(D3, '_floor.npz'), walk=walk, ice=ice, field=field)
    # the check picture
    view = np.asarray(Image.fromarray(pic).resize((W, H), Image.LANCZOS)).astype(np.float32); k = np.asarray(Image.fromarray((np.clip(shade, 0, 1) * 255).astype(np.uint8)).resize((W, H))) / 255.; view = view * (1 - .45 * k[..., None]) + np.array([18, 27, 62]) * .45 * k[..., None]; view = Image.fromarray(view.astype(np.uint8)); d = ImageDraw.Draw(view); to = lambda p: [((x - X0) / 4, (y - Y0) / 4) for x, y in p]
    for v in routes.values(): d.line(to(v), fill=(120, 200, 255), width=1)
    for p in props:
        x, y = (p['top_left'][0] - X0) / 4, (p['top_left'][1] - Y0) / 4; w, h = size_of(os.path.join(NEW, 'props', p['name'] + '.png')); d.rectangle((x, y, x + w / 4, y + h / 4), outline=(120, 255, 160) if p['kind'] != 'bush' else (90, 150, 110)); d.line((x, (p['sort_y'] - Y0) / 4, x + w / 4, (p['sort_y'] - Y0) / 4), fill=(80, 220, 255))
    d.line(to(outline + outline[:1]), fill=(255, 176, 40), width=2); d.line(to(lake + lake[:1]), fill=(150, 240, 255), width=2)
    for h_ in holes: d.line(to(h_ + h_[:1]), fill=(255, 70, 70), width=2)
    view.save(os.path.join(D3, '_check.jpg'), quality=92); say('swapped in %d changed or new pictures, %d gone' % publish(shade_file, text)); a = walk.sum() * S * S; say('OPEN LAND CUT: walkable %.1f million px2 = %.0f m2, %.0f%% of the land; the lake %.0f m2 of it' % (a / 1e6, a / (112.1 * 56.05), 100 * walk.mean(), (ice & walk).sum() * S * S / (112.1 * 56.05)))


if __name__ == '__main__':
    enlarge(sys.argv[2:] or list(TILES)) if sys.argv[1:2] == ['big'] else main()
