"""The way out of the training yard, cut for the game: the village gate and the gully down to the pond (tiles gate and pass), 23 Dec 2026.

Painted over the 3D (art_sources/art_3d/astra/level1_pass/paint, lined up); where he can walk comes from art_3d/level1_pass/out/<tile>_walk.png,
which object is where from the same 3D (tools/art/open_from_3d.py -> build/pass), the shade from art_3d/level1_pass/shadow.py. The same way
as the open land (cut_open.py), in WORLD game px, with what is special here:
 - the two pictures lie over the ends of the yard's, the snowfield's and the forest's and fade into them; only where the painting is new
 - he walks behind the trees, the fence and the tall rocks: only their feet are solid, if the thing has a piece of its own
 - the gate is cut in upright slices, sorted along the line of its posts: he walks under the beam and the hides
 - Ullr's ice is separate: seven clusters along the way and the ice that shuts the gate. They can break, so the ground under the clusters is
 clean snow, and each has its own footprint and its own shade (the same fields as the yard's breakables)

 python tools/art/cut_pass.py big enlarges the paintings (Real-ESRGAN) -> build/pass/_big.png, _ice_big.png
 python tools/art/cut_pass.py everything else -> art/world/pass/*, art/world/shade/pass*.png, data/levels/pass.json, build/pass/_check.jpg
"""
import filecmp, importlib.util, json, os, shutil, subprocess, sys, time
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cut_open as co
cy, cr, GAME, A3, S = co.cy, co.cr, co.GAME, co.A3, co.S
W3, PAINT = os.path.join(A3, 'level1_pass'), os.path.join(A3, 'astra', 'level1_pass', 'paint'); D3 = os.path.join(GAME, 'build', 'pass')
OUT, RES, SHADE = os.path.join(GAME, 'art', 'world', 'pass'), 'res://art/world/pass/', os.path.join(GAME, 'art', 'world', 'shade')
TILES = {'gate': (3700, -2636), 'pass': (4300, -1048)}; GW, GH = 3072, 2048            # the pass lies on top
X0, Y0, X1, Y1 = 3700, -2636, 7372, 1000; FW, FH = X1 - X0, Y1 - Y0; W, H = FW // S, FH // S
OLD = {'yard': ((1920, -960), 'yard_kept_in_pass', 'art/world/yard2/ground.png'), 'snowfield': ((4224, 384), 'snowfield_kept', 'art/world/road/snowfield.png'), 'forest': ((6528, -256), 'forest_kept', 'art/world/road/forest.png')}      # pictures already in the game: where, which part of them stays
FADE = 160                                                              # px over which the new pictures fade into them
gate_line = lambda x: -1762 + .18 * (x - 4900)                          # the foot of the gate, from post to post
GATE = ('gate_tusk_left', 'gate_post_left', 'gate_hide_left', 'gate_beam', 'gate_hide_right', 'gate_post_right', 'gate_tusk_right')
ICE = ['ice_shards_%02d' % i for i in range(2, 8)]                      # (number 1 is hidden behind the gate and was not painted)
ICE_FOOT = [(4650, -1867), (5150, -1777), (5150, -1654), (4900, -1699), (4650, -1699)]      # what the ice in the gate blocks: from rock to rock; level in front, so nobody in front of it is ever drawn behind it
THIN = ('birch', 'dead_tree')
ROCK_SIDE = ('ice_shards_04', 5622, 'pass_boulder_20')                  # left of this x the painter made the ice the rock's own blue side: it stays with the rock
SNOWY = {'ice_shards_03': ['pass_boulder_19']}                          # a mound of snow behind the ice: the cleaned snow runs on into it
# by the pond the snow is open right up to the tuft and the stones (world px)
SNOW_TOO = [[(5735, 668), (5800, 630), (5900, 630), (5900, 965), (5700, 965), (5585, 905), (5562, 872), (5592, 834), (5626, 800), (5626, 735), (5660, 712), (5735, 706)]]
co.X0, co.Y0, co.W, co.H, co.FW, co.FH, co.D3 = X0, Y0, W, H, FW, FH, D3


def stacked(names=('gate', 'pass')):
    """both paintings on one canvas (2 game px per px); round them the old pictures, or the nearest px where nothing is painted"""
    q, ok = np.zeros((FH // 2, FW // 2, 3), np.uint8), np.zeros((FH // 2, FW // 2), bool)
    for (x, y), _, f in OLD.values():
        a = np.asarray(Image.open(os.path.join(GAME, f)).convert('RGB').resize((GW // 2, GH // 2), Image.LANCZOS)); put(q, a, (x - X0) // 2, (y - Y0) // 2); put(ok, np.ones(a.shape[:2], bool), (x - X0) // 2, (y - Y0) // 2)
    for t, n in zip(TILES, names):
        a = np.asarray(Image.open(os.path.join(PAINT, 'out', n + '.png')).convert('RGB')); put(q, a, (TILES[t][0] - X0) // 2, (TILES[t][1] - Y0) // 2); put(ok, np.ones(a.shape[:2], bool), (TILES[t][0] - X0) // 2, (TILES[t][1] - Y0) // 2)
    i = nd.distance_transform_edt(~ok, return_distances=False, return_indices=True); return q[i[0], i[1]]


def put(q, a, x, y):
    h, w = a.shape[:2]; b = (max(x, 0), max(y, 0), min(x + w, q.shape[1]), min(y + h, q.shape[0]))
    if b[2] > b[0] and b[3] > b[1]: q[b[1]:b[3], b[0]:b[2]] = a[b[1] - y:b[3] - y, b[0] - x:b[2] - x]


def enlarge():
    def twice(a, name):
        p, e = os.path.join(D3, '_paint.png'), os.path.join(D3, '_x4.png'); Image.fromarray(a).save(p); subprocess.run([cr.ESRGAN, '-i', p, '-o', e, '-n', 'realesrgan-x4plus-anime', '-s', '4'], check=True, capture_output=True); im = Image.open(e).convert('RGB'); im.resize((im.width // 2, im.height // 2), Image.LANCZOS).save(os.path.join(D3, name), compress_level=3); os.remove(p); os.remove(e); print('BIG', name, im.size, flush=True)
    twice(stacked(), '_big.png'); ys, xs = np.nonzero(np.asarray(Image.open(os.path.join(PAINT, 'out', 'gate_ice_only.png')))[..., 3]); b = (int(xs.min()) - 40, int(ys.min()) - 40, int(xs.max()) + 41, int(ys.max()) + 41)
    twice(np.asarray(Image.open(os.path.join(PAINT, 'out', 'gate_frozen.png')).convert('RGB').crop(b)), '_ice_big.png'); json.dump(b, open(os.path.join(D3, '_ice_box.json'), 'w'))


def clean(pic, gid, n, also=()):
    """the snow under a cluster of ice: a clear stretch of snow from nearby, brought to the light round the cluster"""
    m = gid == n; ys, xs = np.nonzero(m); P = 60; y0, y1, x0, x1 = ys.min() - P, ys.max() + P, xs.min() - P, xs.max() + P; box = (slice(y0, y1), slice(x0, x1)); g = np.where(np.isin(gid[box], also), 0, gid[box]); hole = co.grow(g == n, 14) & ((g == 0) | (g == n)); ring = co.grow(hole, 26) & ~hole & (g == 0) & ~co.grow(g > 0, 6)
    a = pic[box].astype(np.float32); near = nd.maximum_filter((gid > 0)[::4, ::4], 5); best = None
    for dy in range(-560, 561, 28):
        for dx in range(-560, 561, 28):
            u, v = y0 + dy, x0 + dx
            if abs(dx) < x1 - x0 and abs(dy) < y1 - y0 or u < 0 or v < 0 or u + y1 - y0 > FH or v + x1 - x0 > FW or near[u // 4:(u + y1 - y0) // 4 + 1, v // 4:(v + x1 - x0) // 4 + 1].any(): continue
            b = pic[u:u + y1 - y0, v:v + x1 - x0].astype(np.float32); d = (a - b)[ring]; c = float(d.std(0).sum() + .35 * np.abs(d.mean(0)).sum() + .3 * abs(b[hole].std(0).sum() - a[ring].std(0).sum()))
            if best is None or c < best[0]: best = (c, u, v)
    assert best, 'no clean snow near ' + str(n); _, u, v = best; b = pic[u:u + y1 - y0, v:v + x1 - x0].astype(np.float32); w = nd.gaussian_filter(ring.astype(np.float32), 22) + 1e-6; diff = np.stack([nd.gaussian_filter(np.where(ring, (a - b)[..., k], 0).astype(np.float32), 22) / w for k in range(3)], -1)
    al = nd.gaussian_filter(co.grow(hole, 3).astype(np.float32), 3.)[..., None] * nd.gaussian_filter(((g == 0) | (g == n)).astype(np.float32), .8)[..., None]; r = np.clip(a * (1 - al) + (b + diff) * al, 0, 255); icy = (a[..., 1] - a[..., 0] > 32) & (a[..., 2] - a[..., 0] > 60) & (g > 0) & (g != n) & co.grow(g == n, 12); icy = co.grow(icy, 1) & (g > 0) & (g != n)
    if icy.any():                                                      # a blue edge on the rock beside it: the rock's own px from right next to it
        for k_ in np.unique(g[icy]): i = nd.distance_transform_edt(~((g == k_) & ~icy), return_distances=False, return_indices=True); w = icy & (g == k_); r[w] = r[i[0][w], i[1][w]]
    pic[box] = r.astype(np.uint8); return int(v - x0), int(u - y0)


NEW = os.path.join(D3, '_new')


def publish(text):
    """swaps in what has changed since the last cut, takes away what is gone, the data file last"""
    news = gone = 0
    for sub, to in (('', OUT), ('props', os.path.join(OUT, 'props')), ('fx', os.path.join(OUT, 'fx')), ('ice', os.path.join(OUT, 'ice')), ('shade', SHADE)):
        os.makedirs(to, exist_ok=True); have = {f for f in os.listdir(to) if f.endswith('.png') and (sub != 'shade' or f.startswith('pass'))}; want = {f for f in os.listdir(os.path.join(NEW, sub)) if f.endswith('.png')}
        for f in want:
            if f not in have or not filecmp.cmp(os.path.join(NEW, sub, f), os.path.join(to, f), False): shutil.copyfile(os.path.join(NEW, sub, f), os.path.join(to, f)); news += 1
        for f in have - want:
            for e in ('', '.import'):
                if os.path.exists(os.path.join(to, f + e)): os.remove(os.path.join(to, f + e))
            gone += 1
    open(os.path.join(GAME, 'data', 'levels', 'pass.json'), 'w').write(text); shutil.rmtree(NEW, ignore_errors=True); return news, gone


def hull(pts):
    pts = sorted(map(tuple, pts)); f = lambda s: [p for p in _chain(s)][:-1]
    return f(pts) + f(pts[::-1])


def _chain(s):
    o = []
    for p in s:
        while len(o) > 1 and (o[-1][0] - o[-2][0]) * (p[1] - o[-2][1]) - (o[-1][1] - o[-2][1]) * (p[0] - o[-2][0]) <= 0: o.pop()
        o.append(p)
    return o


def main():
    began = time.time(); say = lambda *a: print('%4.0f s' % (time.time() - began), *a, flush=True)
    shutil.rmtree(NEW, ignore_errors=True)
    for sub in ('props', 'fx', 'ice', 'shade'): os.makedirs(os.path.join(NEW, sub))
    pic = np.asarray(Image.open(os.path.join(D3, '_big.png')).convert('RGB')).copy()
    # how far every spot of the ground lies outside the way as it was planned in 3D (metres; below 0 = on it)
    q = importlib.util.spec_from_file_location('pass_plan', os.path.join(W3, 'plan.py')); plan = importlib.util.module_from_spec(q); q.loader.exec_module(plan); line = np.array(plan.smooth(plan.WAY, 16)); outside = np.full((H, W), 9.)
    # who owns every px, and what stands on the ground (from the tile that shows a spot further from its border)
    gid, block, best, objs, num = np.zeros((FH, FW), np.uint16), np.zeros((H, W), np.uint16), np.full((H, W), -1.), [None], {}; walk = np.zeros((H, W), bool)
    for t, (ox, oy) in TILES.items():
        meta = json.load(open(os.path.join(D3, t + '.json'))); z = np.load(os.path.join(D3, t + '.npz')); to = np.zeros(513, np.uint16)
        for o in meta['objects']:
            if o['name'] not in num: num[o['name']] = len(objs); objs.append(dict(name=o['name'], kind='thin' if o['name'].startswith(THIN) else o['kind']))
            to[o['id']] = num[o['name']]
        yy, xx = np.mgrid[0:GH // S, 0:GW // S]; d = np.minimum(np.minimum(xx, GW // S - 1 - xx), np.minimum(yy, GH // S - 1 - yy)).astype(float); i, j = (ox - X0) // S, (oy - Y0) // S; sl = (slice(j, j + GH // S), slice(i, i + GW // S)); take = d > best[sl]
        gx, gy = (xx * S + ox) / 112.1, (yy * S + oy + 97.08 * z['high']) / 56.05; far_ = np.full(xx.shape, 9.)
        for k in range(0, len(line), 2): far_ = np.minimum(far_, np.hypot(gx - line[k, 0] / 112.1, gy - line[k, 1] / 56.05) - line[k, 3])
        outside[sl] = np.where(take, np.where(z['floor'] > 0, far_, 9.), outside[sl]); block[sl] = np.where(take, to[z['block']], block[sl]); best[sl] = np.where(take, d, best[sl]); full = np.repeat(np.repeat(take, S, 0), S, 1); q = (slice(oy - Y0, oy - Y0 + GH), slice(ox - X0, ox - X0 + GW)); gid[q] = np.where(full, to[co.ids_of(t)], gid[q])
        walk[sl] |= np.asarray(Image.open(os.path.join(W3, 'out', t + '_walk.png')).convert('L'))[::2, ::2] > 127
    side = gid == num[ROCK_SIDE[0]]; side[:, ROCK_SIDE[1] - X0:] = False; gid[side] = num[ROCK_SIDE[2]]
    kind = np.array([''] + [o['kind'] for o in objs[1:]]); low = co.half(gid); say('put together,', len(objs) - 1, 'objects')
    # the floor: the walk maps, and under the tufts and the clusters of ice (those stop him themselves until they break); also behind the gate's
    # tusks, beam and hides, which are thin: the way turns there, from the gate up to the glacier
    ice_n, gate_n = [num[n] for n in ICE], [num[n] for n in GATE if n in num]
    # all the open snow beside the way counts too, up to the painted rocks, trees and ice (no invisible walls on free snow)
    v = np.stack([nd.gaussian_filter(pic[2::4, 2::4, k].astype(np.float32), .8) for k in range(3)], -1); hard = (v.mean(-1) < 108) | ((v[..., 1] - v[..., 0] > 40) & (v[..., 2] > 110) & (v[..., 0] < 105)); hard = nd.binary_opening(hard, iterations=2); snow_ = (low == 0) & (block == 0) & (outside < 3.4) & ~co.grow(hard, 3); snow_ = nd.binary_opening(snow_, iterations=5); lab, _ = nd.label(snow_ | walk); walk |= snow_ & np.isin(lab, np.unique(lab[walk]))
    for v in SNOW_TOO: walk |= co.drawn(v)
    walk |= nd.binary_opening(nd.binary_closing(np.isin(low, gate_n) & (outside < 0) & (block == 0), iterations=2), iterations=1); walk = nd.binary_closing(np.pad(walk, 6), iterations=4)[6:-6, 6:-6] & (walk | np.isin(low, gate_n) & (outside < .1) | (low == 0) & (outside < 0) & co.grow(np.isin(low, gate_n), 4)); walk |= (np.isin(kind, ['bush'])[low] | np.isin(low, ice_n)) & co.grow(walk, 10); way = json.load(open(os.path.join(W3, 'out', 'tile_frames.json')))['way_out']['middle_game_px']; core = co.shrink(walk, co.BODY / S); lab, _ = nd.label(core); keep = {int(lab[(y - Y0) // S, (x - X0) // S]) for x, y in way if X0 <= x < X1 and Y0 <= y < Y1} - {0}
    walk = co.grow(np.isin(lab, list(keep)), co.BODY / S) & walk; walk = nd.binary_closing(np.pad(walk, 4), iterations=2)[4:-4, 4:-4]
    NEED = {'spire': .30, 'rock': .36, 'prop': .30, 'fire': .3, 'bush': .35, 'tree': .24, 'thin': .3}; boxes, bb = nd.find_objects(gid), nd.find_objects(block)

    def stands_free(n, wide):
        """does a thing get a piece of its own: enough floor along its rim"""
        o, bx = objs[n], boxes[n - 1] if n <= len(boxes) else None
        if bx is None or o['name'] in GATE or n in ice_n or o['kind'] == 'old' or o['name'] == 'ice_shards_01': return False
        c = (slice(max(bx[0].start // S - 5, 0), min(bx[0].stop // S + 6, H)), slice(max(bx[1].start // S - 5, 0), min(bx[1].stop // S + 6, W))); m = low[c] == n
        if m.sum() < 12: return False
        rim = nd.binary_dilation(m, iterations=3) & ~nd.binary_dilation(m, iterations=1); return float((wide[c] & rim).sum() / max(rim.sum(), 1)) >= NEED[o['kind']]
    solid = (block > 0) & ~np.isin(block, ice_n)                       # the ice stops him by its own footprint, and is gone once he has smashed it
    base = walk; behind = (low > 0) & ~solid & (outside < .3) & ~np.isin(low, gate_n); lost = np.zeros((H, W), bool); mine = np.isin(low, ice_n + gate_n)
    for go in range(6):
        w = base | behind & ~lost; w = nd.binary_closing(np.pad(w, 4), iterations=2)[4:-4, 4:-4] & (base | ~solid & ~lost); core = co.shrink(w, co.BODY / S); lab, _ = nd.label(core); hit = np.unique(lab[base & core]); walk = base | co.grow(np.isin(lab, hit[hit > 0]), co.BODY / S) & w; wide = co.grow(walk, 1); own = np.array([n > 0 and stands_free(n, wide) for n in range(len(objs))]); bad = walk & ~base & (low > 0) & ~own[low] & ~mine; say('round', go + 1, 'floor behind things without a piece:', int(bad.sum()) * S * S, 'px2; hidden floor', int((walk & ~base).sum()) * S * S)
        if not bad.any(): break
        lost |= (low > 0) & ~own[low] & ~mine
    inner, k = nd.label(nd.binary_fill_holes(walk) & ~walk); size = nd.sum(inner > 0, inner, np.arange(k + 1)); tufts = nd.maximum(co.grow(np.isin(kind, ['bush'])[low], 2), inner, np.arange(k + 1)) if k else [0]; walk |= (inner > 0) & ((size < 60) | (size < 500) & (np.asarray(tufts) > 0))[inner]; lab, k = nd.label(walk); say('pieces of floor', k, [int(v) for v in nd.sum(walk, lab, range(1, k + 1))]); walk = lab == 1 + int(np.argmax(nd.sum(walk, lab, range(1, k + 1))))
    outline = co.polygons(nd.binary_fill_holes(walk), 6.0); inner, k = nd.label(nd.binary_fill_holes(walk) & ~walk); holes = [co.polygons(inner == n, 5.0) for n in range(1, k + 1)]; say('outline', len(outline), 'points,', len(holes), 'holes')
    # the ground without the clusters of ice
    ground = pic.copy(); froms = {name: clean(ground, gid, n, [num[v] for v in SNOWY.get(name, ())]) for n, name in zip(ice_n, ICE)}; say('clean snow from (px away)', froms)
    # the pieces he can walk behind
    props, cut, wide = [], [], co.grow(walk, 1)

    def piece(name, of, k_, mask, foot, x_, y_, sliced):
        al = np.asarray(cy.feather(mask, 2, 1.0)); src = ground[y_:y_ + mask.shape[0], x_:x_ + mask.shape[1]]
        for n, (a, b, fy) in enumerate(sliced):
            a_, e_ = max(a - (1 if a else 0), 0), min(b + 1, al.shape[1]); w = al[:, a_:e_]; rows = np.nonzero(w.max(1) > 4)[0]
            if not len(rows): continue
            r0, r1 = int(rows[0]), int(rows[-1]) + 1; f = '%s_%s' % (name, chr(97 + n)); Image.fromarray(np.dstack([src[r0:r1, a_:e_], w[r0:r1]])).save(os.path.join(NEW, 'props', f + '.png')); bottom = Y0 + y_ + r1 - 8
            props.append(dict(name=f, texture=RES + 'props/%s.png' % f, top_left=[int(X0 + x_ + a_), int(Y0 + y_ + r0)], sort_y=float(fy if foot == 'line' else min(Y0 + fy if fy else bottom, bottom, Y1 - 1)), kind=k_, of=of))
    for n in range(1, len(objs)):
        if not stands_free(n, wide): continue
        o, bx = objs[n], boxes[n - 1]; y0, y1, x0, x1 = bx[0].start, bx[0].stop, bx[1].start, bx[1].stop
        p = 8; Y, X_ = max(y0 - p, 0), max(x0 - p, 0); f = (slice(Y, min(y1 + p, FH)), slice(X_, min(x1 + p, FW))); mask = gid[f] == n; foot = {}
        if n <= len(bb) and bb[n - 1] is not None:
            w_ = bb[n - 1]; b = block[w_] == n; low_ = b.shape[0] - 1 - np.argmax(b[::-1], 0)
            for i in np.nonzero(b.any(0))[0]:
                for e in range(S): foot[(w_[1].start + int(i)) * S + e - X_] = (w_[0].start + int(low_[i]) + 1) * S
        piece('pass_' + o['name'].lower().replace('-', '_').replace('pass_', ''), o['name'], o['kind'], mask, foot, X_, Y, co.slices(mask, foot, Y) if o['kind'] in ('spire', 'rock', 'prop') else [(0, mask.shape[1], max(foot.values()) if foot else None)]); cut.append(n)
    # the gate: everything in it as one thing, in upright slices along the line of its posts
    g_n = [num[n] for n in GATE if n in num]; m = np.isin(gid, g_n); ys, xs = np.nonzero(m); y0, x0 = ys.min() - 8, xs.min() - 8; m = m[y0:ys.max() + 9, x0:xs.max() + 9]; step = m.shape[1] / 8
    piece('gate', 'gate', 'prop', m, 'line', x0, y0, [(round(i * step), round((i + 1) * step), round(gate_line(X0 + x0 + (i + .5) * step), 1)) for i in range(8)]); cut += g_n; say('pieces', len(props), 'of', len(set(cut) - set(g_n)) + 1, 'things')
    # Ullr's ice along the way
    breaks = []
    for n, name in zip(ice_n, ICE):
        m = gid == n; ys, xs = np.nonzero(m); y0, y1, x0, x1 = ys.min() - 8, ys.max() + 9, xs.min() - 8, xs.max() + 9; al = np.asarray(cy.feather(m[y0:y1, x0:x1], 2, 1.0)); f = '%s.png' % name; Image.fromarray(np.dstack([pic[y0:y1, x0:x1], al])).save(os.path.join(NEW, 'ice', f))
        h_ = y1 - y0 - 17; b = block == n; by, bx_ = np.nonzero(b); base = hull([(int(x) * S + X0, int(y) * S + Y0) for y, x in zip(by, bx_)] + [(int(x + 1) * S + X0, int(y + 1) * S + Y0) for y, x in zip(by, bx_)]) if len(by) > 5 else hull([(int(x) + X0, int(y) + Y0) for y, x in zip(ys, xs) if y > ys.max() - .4 * h_])
        mid = np.mean(base, 0); base = [tuple(q) for q in co.rdp(base, 5.)] if len(base) > 6 else base; breaks.append(dict(name=name, frames=[RES + 'ice/' + f], crop=[int(x0 + X0), int(y0 + Y0), int(x1 - x0), int(y1 - y0)], footprint=[[round(float(a), 1), round(float(c), 1)] for a, c in base], hurtbox=[[round(float(mid[0] + (a - mid[0]) * 1.25), 1), round(float(mid[1] + (c - mid[1]) * 1.4), 1)] for a, c in base], sort_y=float(max(q[1] for q in base)), hp=2, kind='ice'))
    b = json.load(open(os.path.join(D3, '_ice_box.json'))); big = np.asarray(Image.open(os.path.join(D3, '_ice_big.png')).convert('RGB')); al = Image.open(os.path.join(PAINT, 'out', 'gate_ice_only.png')).crop(b).split()[3].resize((big.shape[1], big.shape[0]), Image.LANCZOS); al = np.asarray(al); ys, xs = np.nonzero(al > 4); y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    Image.fromarray(np.dstack([big[y0:y1, x0:x1], al[y0:y1, x0:x1]])).save(os.path.join(NEW, 'ice', 'gate_ice.png')); at = [TILES['gate'][0] + 2 * b[0] + int(x0), TILES['gate'][1] + 2 * b[1] + int(y0)]
    breaks.append(dict(name='gate_ice', frames=[RES + 'ice/gate_ice.png'], crop=at + [int(x1 - x0), int(y1 - y0)], footprint=[list(map(float, q)) for q in ICE_FOOT], hurtbox=[[4650., -1870.], [5150., -1780.], [5160., -1630.], [4900., -1675.], [4640., -1675.]], sort_y=-1699., hp=6, kind='ice'))
    # the ground pictures: only where the painting is new, fading into the old ones; footprints only in painted snow
    new = np.zeros((FH // 2, FW // 2), bool); has = np.zeros_like(new)
    for t, (x, y) in TILES.items(): put(has, np.ones((GH // 2, GW // 2), bool), (x - X0) // 2, (y - Y0) // 2)
    old = np.zeros_like(new)
    for (x, y), k_, _ in OLD.values(): put(old, np.asarray(Image.open(os.path.join(PAINT, 'refs', k_ + '.png')).convert('L')) > 127, (x - X0) // 2, (y - Y0) // 2)
    new = has & ~old; far = nd.distance_transform_edt(~new) * 2; a2 = np.where(has, 1 - cr.smooth(far / FADE), 0); alpha = np.asarray(Image.fromarray((a2 * 255).astype(np.uint8)).resize((FW, FH), Image.BILINEAR))
    ph = ground[::2, ::2].astype(np.float32); gh = gid[::2, ::2].copy(); gh[np.isin(gh, ice_n)] = 0; soft = np.isin(kind, ['bush', 'thin', '']); snow = (ph[..., 2] - ph[..., 0] > 26) & (ph.mean(-1) > 112) & (soft[gh] | np.isin(gh, cut)); snow = nd.gaussian_filter(nd.binary_opening(snow, iterations=2).astype(np.float32), 1.6); grounds = []
    for t, (x, y) in TILES.items():
        x1, y1 = x + GW, y + GH
        if t == 'gate': y1 = TILES['pass'][1] + FADE + 128                 # below that the pass lies on it, or the yard's own picture
        a = alpha[y - Y0:y1 - Y0, x - X0:x1 - X0].copy(); ys, xs = np.nonzero(a > 0); u, v = int(xs.min()) // 4 * 4, int(ys.min()) // 4 * 4; r, b_ = min((int(xs.max()) // 4 + 1) * 4, x1 - x), min((int(ys.max()) // 4 + 1) * 4, y1 - y); a = a[v:b_, u:r]; x, y = x + u, y + v; c = ground[y - Y0:y - Y0 + a.shape[0], x - X0:x - X0 + a.shape[1]]; c = np.where((a > 0)[..., None], c, 0)
        Image.fromarray(np.dstack([c, a])).save(os.path.join(NEW, t + '.png'), compress_level=6); i, j = (x - X0) // 2, (y - Y0) // 2; Image.fromarray((np.clip(snow[j:j + a.shape[0] // 2, i:i + a.shape[1] // 2], 0, 1) * 255).astype(np.uint8)).save(os.path.join(NEW, 'fx', t + '_snow.png'), optimize=True); grounds.append(dict(name=t, texture=RES + t + '.png', at=[int(x), int(y)], size=[int(a.shape[1]), int(a.shape[0])], snow_mask=RES + 'fx/%s_snow.png' % t))
    say('grounds', [(g['name'], g['at'], g['size']) for g in grounds])
    # the shade. In the yard only what its own mask lacks; by the pond the ground was built anew, so there this mask holds all of it and the road's
    # has to go: build/pass/road_shade.png is art/world/shade/road.png without that part (put it in its place, or things there are dark twice)
    import pack_cast_shadows as ps
    ps.A3 = W3; shade, near_ = np.zeros((FH // 2, FW // 2), np.float32), np.full((FH // 2, FW // 2), -1., np.float32)
    for t, (ox, oy) in TILES.items():
        m = ps.tile_mask(t); yy, xx = np.mgrid[0:GH // 2, 0:GW // 2]; d = np.minimum(np.minimum(xx, GW // 2 - 1 - xx), np.minimum(yy, GH // 2 - 1 - yy)).astype(np.float32); sl = (slice((oy - Y0) // 2, (oy - Y0) // 2 + GH // 2), slice((ox - X0) // 2, (ox - X0) // 2 + GW // 2)); take = d > near_[sl]; shade[sl] = np.where(take, m, shade[sl]); near_[sl] = np.where(take, d, near_[sl])
    yard, road = np.zeros_like(shade), np.zeros_like(shade); rp = np.asarray(Image.open(os.path.join(SHADE, 'road.png')).convert('L')).astype(np.float32) / 255
    put(yard, np.asarray(Image.open(os.path.join(SHADE, 'village.png')).convert('L')).astype(np.float32) / 255, (0 - X0) // 2, (-960 - Y0) // 2); put(road, rp, (4992 - X0) // 2, (-992 - Y0) // 2); mine = (a2 > .5) & (np.arange(FW // 2)[None] * 2 + X0 >= 4992); fixed = rp.copy(); q = np.zeros(rp.shape, bool); put(q, mine, (X0 - 4992) // 2, (Y0 + 992) // 2); fixed[q] = 0; out_ = 4 * int((rp[q] > .5).sum()); Image.fromarray((fixed * 255).round().astype(np.uint8)).save(os.path.join(D3, 'road_shade.png'), optimize=True)
    theirs = np.maximum(yard, np.where(mine, 0, road)); shade *= (gh == 0) | np.isin(gh, cut); shade = nd.gaussian_filter(np.where(a2 > .02, shade, 0), .6); shade = np.where(mine, shade, np.clip(shade - theirs, 0, 1)); thick_ = nd.binary_opening(shade > .5, iterations=3); shade = np.where(mine | co.grow(thick_, 5) | ~co.grow(theirs > .3, 8), shade, 0); lab, k = nd.label(shade > .5); size = nd.sum(np.ones_like(shade), lab, np.arange(k + 1)); shade[(size < 60)[lab] & (lab > 0)] = 0
    Image.fromarray((np.clip(shade, 0, 1) * 255).astype(np.uint8)).save(os.path.join(NEW, 'shade', 'pass.png'), optimize=True)
    for b_ in breaks:                                                      # each breakable's own shade, gone when it breaks
        t = next(t for t in ('gate', 'pass') if os.path.exists(os.path.join(W3, 'world_shadows', 'solo_%s_%s_raw.png' % (b_['name'], t)))); m = nd.gaussian_filter(ps.tile_mask('solo_%s_%s' % (b_['name'], t), t), .6); ox, oy = TILES[t]; tk = (slice((oy - Y0) // 2, (oy - Y0) // 2 + GH // 2), slice((ox - X0) // 2, (ox - X0) // 2 + GW // 2)); m = m * ((gh[tk] == 0) | np.isin(gh[tk], cut)) * (np.maximum(shade, theirs)[tk] < .3)
        im = Image.fromarray((np.clip(m, 0, 1) * 255).astype(np.uint8)); q = im.point(lambda v: 255 if v > 100 else 0).getbbox()
        if q is None: continue
        q = (max(q[0] - 4, 0), max(q[1] - 4, 0), min(q[2] + 4, im.width), min(q[3] + 4, im.height)); f = 'pass_%s.png' % b_['name']; im.crop(q).save(os.path.join(NEW, 'shade', f), optimize=True); b_['shade'] = dict(texture='res://art/world/shade/' + f, at=[int(ox + q[0] * 2), int(oy + q[1] * 2)], scale=2)
    say('shade written, %.1f%% of the two pictures; %d px2 taken out of the road\'s' % (100 * (shade > .5).sum() / has.sum(), out_))
    text = json.dumps(dict(box=[X0, Y0, X1, Y1], grounds=grounds, zones={t: [x, y, GW, GH] for t, (x, y) in TILES.items()}, walk=outline, holes=holes, props=props, breakables=breaks, fires={}, shade=dict(texture='res://art/world/shade/pass.png', rect=[X0, Y0, FW, FH]), routes={'way_out': {'middle': [[round(x), round(y)] for x, y in way]}}))
    np.savez_compressed(os.path.join(D3, '_floor.npz'), walk=walk)
    # the check picture
    K = 2; a = alpha[::K, ::K, None] / 255.; o_ = np.zeros((FH // K, FW // K, 3), np.uint8)
    for (x, y), _, f in OLD.values(): q = np.asarray(Image.open(os.path.join(GAME, f)).convert('RGB').resize((GW // K, GH // K), Image.LANCZOS)); put(o_, q, (x - X0) // K, (y - Y0) // K)
    v = o_ * (1 - a) + ground[::K, ::K] * a; k_ = np.maximum(np.clip(shade, 0, 1), theirs * 1.)[..., None]; v = v * (1 - .45 * k_) + np.array([18, 27, 62]) * .45 * k_; view = Image.fromarray(v.astype(np.uint8)); to = lambda p: [((x - X0) / K, (y - Y0) / K) for x, y in p]
    for p in sorted(props + [dict(texture=b_['frames'][0], top_left=b_['crop'][:2], sort_y=b_['sort_y']) for b_ in breaks if b_['name'] != 'gate_ice'], key=lambda p: p['sort_y']): im = Image.open(os.path.join(NEW, p['texture'][len(RES):])).convert('RGBA'); im = im.resize((max(im.width // K, 1), max(im.height // K, 1)), Image.LANCZOS); view.paste(im, (round((p['top_left'][0] - X0) / K), round((p['top_left'][1] - Y0) / K)), im)
    view.save(os.path.join(D3, '_plain.jpg'), quality=92); d = ImageDraw.Draw(view); d.line(to(way), fill=(120, 200, 255), width=1)
    for p in props: x, y = (p['top_left'][0] - X0) / K, (p['top_left'][1] - Y0) / K; im = Image.open(os.path.join(NEW, p['texture'][len(RES):])); d.rectangle((x, y, x + im.width / K, y + im.height / K), outline=(120, 255, 160)); d.line((x, (p['sort_y'] - Y0) / K, x + im.width / K, (p['sort_y'] - Y0) / K), fill=(80, 220, 255), width=2)
    d.line(to(outline + outline[:1]), fill=(255, 176, 40), width=3)
    for h_ in holes: d.line(to(h_ + h_[:1]), fill=(255, 70, 70), width=3)
    for b_ in breaks: d.line(to(b_['footprint'] + b_['footprint'][:1]), fill=(255, 90, 255), width=2)
    view.save(os.path.join(D3, '_check.jpg'), quality=92); say('swapped in %d changed or new pictures, %d gone' % publish(text)); a = walk.sum() * S * S; say('THE WAY OUT CUT: walkable %.2f million px2 = %.0f m2' % (a / 1e6, a / (112.1 * 56.05)))


if __name__ == '__main__':
    enlarge() if sys.argv[1:2] == ['big'] else main()
