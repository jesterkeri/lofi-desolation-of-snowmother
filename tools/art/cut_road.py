"""Level 1's road, cut for the game: snowfield, forest and last clearing (23 Dec 2026).

ChatGPT painted them over the 3D (art_sources/art_3d/astra/level1_road/paint, already lined up by line_up.py); the floor, what blocks
it and which object is where come from the same 3D (tools/art/road_from_3d.py -> build/road). Everything here is in WORLD game px.
  - three ground pictures, each fading in over the end of the one before it, so there is no line between them
  - one floor for the whole road: where he can stand AND be seen (never behind a tree or a cliff), as one outline with holes
  - things that stand free on that floor (rocks, bones, the log, the tents) become their own pieces, so he can walk behind them
  - the shade mask, without the parts that would fall on painted trees and rocks

  python tools/art/cut_road.py [--fast]     (--fast keeps the enlarged paintings from the last run)
     -> art/world/road/*, art/world/shade/road.png, data/levels/road.json, build/road/_check.jpg
"""
import json, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cut_training_yard as cy                                       # trace, rdp, feather
GAME = cy.GAME
A3 = r'../art_sources\art_3d'
PAINT, D3 = os.path.join(A3, 'astra', 'level1_road', 'paint', 'out'), os.path.join(GAME, 'build', 'road')
OUT, RES = os.path.join(GAME, 'art', 'world', 'road'), 'res://art/world/road/'
ESRGAN = r'~\Tools\realesrgan\realesrgan-ncnn-vulkan.exe'
GW, GH, S = 3072, 2048, 4
TILES = {'snowfield': (4224, 384), 'forest': (6528, -256), 'last_clearing': (8832, -992)}
# what the picture before it already shows in this tile (tile px): it fades in along the inner edges of that box
KNOWN = {'snowfield': (0, 0, 768, 2048), 'forest': (0, 640, 768, 2048), 'last_clearing': (0, 736, 768, 2048)}
FADE = 200
X0, Y0, X1, Y1 = 4224, -992, 11904, 2432                              # the road's box in the world
FROM_X = 4960                                                          # the street's own floor ends at x 4992
# -> the forest's goes, the camp keeps its own
GONE = {'fire_ring_03': (2786, 832, 215, 130)}                         # in forest px: middle and half size of ring and ash
# where the street's path comes in between its two low walls (world px): floor drawn by hand over the gap between the two
# paintings' floors, and the lower wall's foot, which stays solid
JOIN = [(4870, 1592), (4984, 1555), (5050, 1532), (5112, 1513), (5150, 1520), (5150, 1702), (5060, 1712), (5000, 1706), (4900, 1712), (4870, 1700)]
JOIN_WALL = [(4904, 1670), (5010, 1639), (5126, 1606), (5136, 1610), (5132, 1624), (5010, 1658), (4904, 1686)]
POCKET = [(10215, 735), (10510, 735), (10510, 1040), (10215, 1040)]                    # a narrow dead end between two trees: not part of the floor
FAST = '--fast' in sys.argv


def poisson(img, mask, src):
    """The masked part of img gets src's texture, joined to its surroundings without an edge."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.linalg import spsolve
    ys, xs = np.nonzero(mask); n = len(ys); idx = -np.ones(mask.shape, int); idx[ys, xs] = np.arange(n)
    rows, cols, vals = [np.arange(n)], [np.arange(n)], [np.full(n, 4.0)]; out = img.astype(float).copy(); B = np.zeros((n, 3))
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        q = idx[ys + dy, xs + dx]; inside = q >= 0
        B += src[ys, xs].astype(float) - src[ys + dy, xs + dx]
        B[~inside] += img[ys + dy, xs + dx][~inside]
        rows.append(np.nonzero(inside)[0]); cols.append(q[inside]); vals.append(np.full(inside.sum(), -1.0))
    A = coo_matrix((np.concatenate(vals), (np.concatenate(rows), np.concatenate(cols))), shape=(n, n)).tocsc()
    for c in range(3):
        out[ys, xs, c] = spsolve(A, B[:, c])
    return np.clip(out, 0, 255).astype(np.uint8)


def paintings():
    """The three paintings at 3072 x 2048, the forest's fire place painted over with the snow beside it."""
    P = {t: np.asarray(Image.open(os.path.join(PAINT, t + '.png')).convert('RGB')).copy() for t in TILES}
    f = P['forest']; cx, cy_, rx, ry = [v / 2 for v in GONE['fire_ring_03']]
    yy, xx = np.mgrid[0:1024, 0:1536]; m = ((xx - cx) / rx) ** 2 + ((yy - cy_) / ry) ** 2 < 1
    # the calmest clean snow in the two open paintings, of the same brightness as round the ring: nothing standing or lying on it
    ring = nd.binary_dilation(m, iterations=5) & ~m; want = f[ring].mean(0); size = (int(2 * ry) + 14, int(2 * rx) + 14); best = None
    for t in ('last_clearing', 'snowfield'):
        g = P[t].astype(float); bad = nd.binary_dilation(ids_of(t)[::2, ::2] > 0, iterations=5) | (g.min(2) < 112); full = nd.uniform_filter(bad.astype(float), size)
        mean = np.stack([nd.uniform_filter(g[..., c], size) for c in range(3)], -1); var = np.stack([nd.uniform_filter(g[..., c] ** 2, size) for c in range(3)], -1) - mean ** 2
        cost = np.sqrt(np.maximum(var, 0)).sum(2) * 2 + np.abs(mean - want).sum(2) + full * 4000
        cost[:size[0] // 2 + 2] = cost[-size[0] // 2 - 2:] = 1e9; cost[:, :size[1] // 2 + 2] = cost[:, -size[1] // 2 - 2:] = 1e9
        sy, sx = np.unravel_index(np.argmin(cost), cost.shape)
        if best is None or cost[sy, sx] < best[0]:
            best = (cost[sy, sx], t, sx, sy, full[sy, sx])
    _, t, sx, sy, dirt = best; src = np.roll(np.roll(P[t], int(round(cy_)) - sy, 0), int(round(cx)) - sx, 1); f = poisson(f, m, src); P['forest'] = f
    P['last_clearing'][368:1024, 0:384] = np.where(m[0:656, 1152:1536, None], f[0:656, 1152:1536], P['last_clearing'][368:1024, 0:384])
    print('fire place painted out with snow from', t, (sx * 2, sy * 2), 'cost %.0f, specks in it %.4f' % (best[0], dirt))
    big = {}
    for t, im in P.items():
        a, b = os.path.join(D3, t + '_paint.png'), os.path.join(D3, t + '_x4.png')
        if not (FAST and os.path.exists(b)):
            Image.fromarray(im).save(a); subprocess.run([ESRGAN, '-i', a, '-o', b, '-n', 'realesrgan-x4plus-anime', '-s', '4'], check=True, capture_output=True)
        big[t] = np.asarray(Image.open(b).convert('RGB').resize((GW, GH), Image.LANCZOS))
    return big


def ids_of(t):
    a = np.asarray(Image.open(os.path.join(D3, t + '_ids.png')).convert('RGBA')); lv = np.round(a[..., :3] / (255.0 / 7)).astype(int)
    return np.where(a[..., 3] > 127, lv[..., 0] + lv[..., 1] * 8 + lv[..., 2] * 64, 0)


def smooth(a):
    a = np.clip(a, 0, 1); return a * a * (3 - 2 * a)


def outline_of(mask):
    """The longest closed edge line of a mask, following the cell borders (fast: one step per border piece)."""
    m = np.pad(mask, 1); nxt = {}
    up, left = m & ~np.roll(m, 1, 0), m & ~np.roll(m, 1, 1); down, right = m & ~np.roll(m, -1, 0), m & ~np.roll(m, -1, 1)
    for ys, xs, a, b in ((*np.nonzero(up), (0, 0), (1, 0)), (*np.nonzero(right), (1, 0), (1, 1)), (*np.nonzero(down), (1, 1), (0, 1)), (*np.nonzero(left), (0, 1), (0, 0))):
        for y, x in zip(ys.tolist(), xs.tolist()):
            nxt.setdefault((x + a[0], y + a[1]), []).append((x + b[0], y + b[1]))
    best = []
    while nxt:
        start = next(iter(nxt)); line, p, d = [start], start, None
        while True:
            out = nxt[p]
            q = out[0] if len(out) == 1 or d is None else min(out, key=lambda t: -((t[0] - p[0]) * d[1] - (t[1] - p[1]) * d[0]))     # where two corners touch: stay on this blob
            out.remove(q)
            if not out:
                del nxt[p]
            d = (q[0] - p[0], q[1] - p[1]); p = q
            if p == start:
                break
            line.append(p)
        best = max(best, line, key=len)
    return [(x - 1, y - 1) for x, y in best]


def polygons(mask, tol):
    """Outer outline of a mask, in world game px, corners thinned out."""
    pts = cy.rdp([(x * S, y * S) for x, y in outline_of(mask)], tol); return [[round(float(x) + X0, 1), round(float(y) + Y0, 1)] for x, y in pts]


def main():
    for sub in ('', 'props', 'fx'):
        os.makedirs(os.path.join(OUT, sub), exist_ok=True)
    for f in os.listdir(os.path.join(OUT, 'props')):
        os.remove(os.path.join(OUT, 'props', f))
    big = paintings(); W, H = (X1 - X0) // S, (Y1 - Y0) // S
    free, seen, near_edge = np.zeros((H, W), bool), np.zeros((H, W), bool), np.full((H, W), -1.0)
    ice, owner_t = np.zeros((H, W), bool), np.zeros((H, W), np.int8)
    data = {}
    for n, (t, (ox, oy)) in enumerate(TILES.items()):
        z = np.load(os.path.join(D3, t + '.npz')); meta = json.load(open(os.path.join(D3, t + '.json'))); ids = ids_of(t)
        block, gone = z['block'].copy(), [o['id'] for o in meta['objects'] if t != 'snowfield' and o['name'] in GONE]
        for g in gone:
            block[block == g] = 0; ids[ids == g] = 0
        q = ids[S // 2::S, S // 2::S]; i, j = (ox - X0) // S, (oy - Y0) // S; h, w = block.shape
        yy, xx = np.mgrid[0:h, 0:w]; d = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)).astype(float)
        sl = (slice(j, j + h), slice(i, i + w)); take = d > near_edge[sl]                 # where two tiles overlap: the one further inside
        free[sl] = np.where(take, (z['floor'] > 0) & (block == 0), free[sl]); seen[sl] = np.where(take, q == 0, seen[sl])
        ice[sl] = np.where(take, z['floor'] == 2, ice[sl]); owner_t[sl] = np.where(take, n + 1, owner_t[sl]); near_edge[sl] = np.where(take, d, near_edge[sl])
        data[t] = dict(ids=ids, q=q, meta=meta, block=block, floor=z['floor'])
    # the floor: free ground he can be seen on, joined to the road, no gaps narrower than he is
    routes = json.load(open(os.path.join(D3, 'routes.json')))
    world_route = {t: {k: [(x + TILES[t][0], y + TILES[t][1]) for x, y in v] for k, v in r.items()} for t, r in routes.items()}
    base = free & seen; base[:, :(FROM_X - X0) // S] = False
    disc = lambda r: np.hypot(*np.mgrid[-r:r + 1, -r:r + 1]) <= r + .3
    def reach(m, r=6):
        core = nd.binary_erosion(m, disc(r)); lab, _ = nd.label(core); keep = set()
        for t, r_ in world_route.items():
            for k in (('road', 'camp', 'field') if t == 'snowfield' else ('road', 'loop', 'second_bowl') if t == 'forest' else ('arrival', 'arena', 'exit')):
                for x, y in r_[k]:
                    a, b = int((y - Y0) // S), int((x - X0) // S)
                    if 0 <= a < H and 0 <= b < W and lab[a, b]:
                        keep.add(int(lab[a, b]))
        return nd.binary_dilation(np.isin(lab, list(keep)), disc(r)) & m
    walk = reach(base); print('floor found', flush=True)
    # things that stand free on it: cut out, and the ground they hide counts as floor too
    props, extra = [], np.zeros((H, W), bool)
    lab, k = nd.label(nd.binary_fill_holes(walk) & ~walk); size = nd.sum(np.ones_like(lab), lab, np.arange(k + 1)); island = (lab > 0) & (size < 24000)[lab]      # rock heaps, bones, bushes with floor all round them
    for t, (ox, oy) in TILES.items():
        ids, q = data[t]['ids'], data[t]['q']; i, j = (ox - X0) // S, (oy - Y0) // S; h, w = q.shape; ww = walk[j:j + h, i:i + w]; isl = island[j:j + h, i:i + w]; mine = owner_t[j:j + h, i:i + w] == list(TILES).index(t) + 1
        boxes = nd.find_objects(ids)                                         # each object's own box, so only that little part is looked at
        for o in data[t]['meta']['objects']:
            bx = boxes[o['id'] - 1] if o['id'] <= len(boxes) else None
            if o['kind'] == 'old' or bx is None:
                continue
            y0, y1, x0, x1 = bx[0].start, bx[0].stop, bx[1].start, bx[1].stop
            c = (slice(max(y0 // S - 5, 0), min(y1 // S + 6, h)), slice(max(x0 // S - 5, 0), min(x1 // S + 6, w))); m = q[c] == o['id']
            if m.sum() < 14 or not (m & mine[c]).any():
                continue
            rim = nd.binary_dilation(m, iterations=3) & ~nd.binary_dilation(m, iterations=1); share = ww[c][rim].mean() if rim.any() else 0
            alone = isl[c][m].mean() > .75
            if not alone and share < (.62 if o['kind'] in ('tree', 'rock') else .5) or (m & mine[c]).sum() < .7 * m.sum():
                continue
            e = extra[j:j + h, i:i + w]; e[c] |= m & (data[t]['floor'][c] > 0) & (data[t]['block'][c] == 0)
            if o['kind'] == 'bush' and y1 - y0 < 46:
                continue                                                 # a tuft of grass: he can step over it
            foot = np.nonzero((data[t]['block'] == o['id']).any(1))[0]; y_base = (foot.max() + 1) * S if len(foot) else y1
            p = 8; Y, X_ = max(y0 - p, 0), max(x0 - p, 0); f = (slice(Y, min(y1 + p, GH)), slice(X_, min(x1 + p, GW)))
            al = cy.feather(ids[f] == o['id'], 2, 1.0); spr = Image.fromarray(big[t][f]).convert('RGBA'); spr.putalpha(al.convert('L') if hasattr(al, 'convert') else Image.fromarray(np.asarray(al)))
            name = 'road_' + o['name'].lower(); spr.save(os.path.join(OUT, 'props', name + '.png'))
            props.append(dict(name=name, texture=RES + 'props/%s.png' % name, top_left=[X_ + ox, Y + oy], sort_y=float(min(y_base, y1) + oy), kind=o['kind'], share=round(float(share), 2)))
            o['cut'] = True
    print('pieces', len(props), flush=True)
    walk = reach((base | extra), 5); walk = nd.binary_closing(np.pad(walk, 8), disc(3))[8:-8, 8:-8] & (free | ~nd.binary_dilation(~free, iterations=1))
    def drawn(poly):
        im = Image.new('L', (W, H), 0); ImageDraw.Draw(im).polygon([((x - X0) / S, (y - Y0) / S) for x, y in poly], fill=1); return np.asarray(im) > 0
    walk = (walk | drawn(JOIN)) & ~drawn(JOIN_WALL) & ~drawn(POCKET)
    lab, k = nd.label(walk); walk = lab == 1 + int(np.argmax(nd.sum(walk, lab, range(1, k + 1))))
    outline = polygons(nd.binary_fill_holes(walk), 5.0)
    inner, k = nd.label(nd.binary_fill_holes(walk) & ~walk); holes = [polygons(inner == n, 4.0) for n in range(1, k + 1) if (inner == n).sum() >= 170]         # (smaller: a stone he steps over)
    # the ground pictures, each fading in over the end of the one before
    grounds = []
    for t, (ox, oy) in TILES.items():
        kx0, ky0, kx1, ky1 = KNOWN[t]; yy, xx = np.mgrid[0:GH, 0:GW].astype(np.float32); inside = (xx < kx1) & (yy >= ky0)
        a = np.ones((GH, GW), np.float32); ax = smooth((xx - (kx1 - FADE)) / FADE); ay = smooth(1 - (yy - ky0) / FADE) if ky0 else np.zeros_like(ax)
        a = np.where(inside, np.maximum(ax, ay), a)
        im = Image.fromarray(big[t]).convert('RGBA'); im.putalpha(Image.fromarray((a * 255).astype(np.uint8))); im.save(os.path.join(OUT, t + '.png'))
        z = data[t]; snow = Image.fromarray(((z['floor'] == 1) * 255).astype(np.uint8)).resize((GW // 2, GH // 2), Image.BILINEAR); snow.save(os.path.join(OUT, 'fx', t + '_snow.png'))
        grounds.append(dict(name=t, texture=RES + t + '.png', at=[ox, oy], size=[GW, GH], snow_mask=RES + 'fx/%s_snow.png' % t))
    # shade: only on ground that shows, or under a piece that is drawn over it
    import pack_cast_shadows as ps
    sw, sh = (X1 - 4992) // 2, (Y1 - Y0) // 2; shade, best = np.zeros((sh, sw), np.float32), np.full((sh, sw), -1.0)
    for t, (ox, oy) in TILES.items():
        m = ps.tile_mask(t); ids = data[t]['ids'][1::2, 1::2]; cut = [o['id'] for o in data[t]['meta']['objects'] if o.get('cut')]
        m = m * ((ids == 0) | np.isin(ids, cut))
        if t != 'snowfield':
            cx, cy_, rx, ry = GONE['fire_ring_03']
            if t == 'last_clearing':
                cx, cy_ = cx - 2304, cy_ + 736
            m[max(int(cy_ - ry) // 2, 0):int(cy_ + ry) // 2, max(int(cx - rx) // 2, 0):int(cx + rx) // 2] = 0
        yy, xx = np.mgrid[0:m.shape[0], 0:m.shape[1]]; d = np.minimum(np.minimum(xx, m.shape[1] - 1 - xx), np.minimum(yy, m.shape[0] - 1 - yy)).astype(float)
        i, j = (ox - 4992) // 2, (oy - Y0) // 2; c = max(-i, 0); m, d = m[:, c:], d[:, c:]; i = max(i, 0); sl = (slice(j, j + m.shape[0]), slice(i, i + m.shape[1]))
        take = d > best[sl]; shade[sl] = np.where(take, m, shade[sl]); best[sl] = np.where(take, d, best[sl])
    shade = nd.gaussian_filter(shade, .6); lab, k = nd.label(shade > .5); size = nd.sum(np.ones_like(shade), lab, np.arange(k + 1)); shade[(size < 40)[lab] & (lab > 0)] = 0
    Image.fromarray((np.clip(shade, 0, 1) * 255).astype(np.uint8)).save(os.path.join(GAME, 'art', 'world', 'shade', 'road.png'), optimize=True)
    fires = {}
    for t, nm in (('snowfield', 'fire_ring_02'), ('last_clearing', 'fire_ring_04')):
        o = next(o for o in data[t]['meta']['objects'] if o['name'] == nm); ys, xs = np.nonzero(data[t]['ids'] == o['id']); fires['road' if t == 'snowfield' else 'camp'] = [int(xs.mean()) + TILES[t][0], int(ys.mean()) + TILES[t][1]]
    json.dump(dict(box=[X0, Y0, X1, Y1], grounds=grounds, zones={t: [ox, oy, GW, GH] for t, (ox, oy) in TILES.items()}, walk=outline, holes=holes, props=props, fires=fires,
                   shade=dict(texture='res://art/world/shade/road.png', rect=[4992, Y0, X1 - 4992, Y1 - Y0]),
                   routes={t: {k: [[round(x), round(y)] for x, y in v] for k, v in r.items()} for t, r in world_route.items()}), open(os.path.join(GAME, 'data', 'levels', 'road.json'), 'w'))
    # the check picture
    view = Image.new('RGB', ((X1 - X0) // 4, (Y1 - Y0) // 4), (20, 24, 32))
    for g in grounds:
        im = Image.open(os.path.join(OUT, g['name'] + '.png')).resize((GW // 4, GH // 4), Image.LANCZOS); view.paste(im, ((g['at'][0] - X0) // 4, (g['at'][1] - Y0) // 4), im)
    a = np.asarray(view).astype(float); k = np.zeros(a.shape[:2]); s4 = np.asarray(Image.fromarray((shade * 255).astype(np.uint8)).resize((sw // 2, sh // 2))) / 255; k[:s4.shape[0], (4992 - X0) // 4:(4992 - X0) // 4 + s4.shape[1]] = s4
    a = a * (1 - .45 * k[..., None]) + np.array([18, 27, 62]) * .45 * k[..., None]; view = Image.fromarray(a.astype(np.uint8)); d = ImageDraw.Draw(view); to = lambda p: [((x - X0) / 4, (y - Y0) / 4) for x, y in p]
    d.line(to(outline + outline[:1]), fill=(255, 176, 40), width=2)
    for h_ in holes:
        d.line(to(h_ + h_[:1]), fill=(255, 70, 70), width=2)
    for p in props:
        x, y = (p['top_left'][0] - X0) / 4, (p['top_left'][1] - Y0) / 4; im = Image.open(os.path.join(OUT, 'props', p['name'] + '.png')); d.rectangle((x, y, x + im.width / 4, y + im.height / 4), outline=(120, 255, 160)); d.line((x, (p['sort_y'] - Y0) / 4, x + im.width / 4, (p['sort_y'] - Y0) / 4), fill=(80, 220, 255))
    for r in world_route.values():
        for v in list(r.values())[:2]:
            d.line(to(v), fill=(120, 200, 255), width=1)
    view.save(os.path.join(D3, '_check.jpg'), quality=92); print('ROAD CUT: outline', len(outline), 'points,', len(holes), 'holes,', len(props), 'pieces', [(p['name'][5:], p['share']) for p in props], 'fires', fires)


if __name__ == '__main__':
    main()
