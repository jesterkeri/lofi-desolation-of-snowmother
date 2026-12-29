"""The mammoth's canyon, cut for the game (24 Dec 2026): an island of its own, 3840 x 2560 world px at (21000, -6000).

Painted over the 3D (art_sources/art_3d/astra/level1_arena/paint, lined up); what is where comes from the same 3D (art_sources/art_3d/level1_arena/from_3d.py
-> build/arena), the shade from art_sources/art_3d/level1_arena/shadow.py. The same way as the open land (cut_open.py) and the gully (cut_pass.py):
  - one floor polygon with holes: all the free ground up to the painted rocks. Behind the low rim he goes in up to his hips, behind the tall
    pillars at the sides only so far that he can still be seen (nobody hides in a boss fight)
  - what may stand in front of somebody (rim, pillars at the sides, bones, the hide, tufts) is a piece of its own, sorted at its foot
  - "way_in": the picture that turns the end of the trail into a dark cleft, laid over the open land's ground, with its own small shade
  - "places": where he comes in (and which way he looks), where the mammoth waits, the rectangle that is free of everything (free) and
    the one its middle may use so that all of it fits (middle), the line down the cleft from outside to the floor

  python tools/art/cut_arena.py big    enlarges the painting (Real-ESRGAN) -> build/arena/_big.png
  python tools/art/cut_arena.py        everything else -> <to>/art/world/arena/*, <to>/art/world/shade/arena.png, <to>/data/levels/arena.json
                                       and build/arena/_check.jpg; <to> is build/arena/join unless a folder is named (to=...)"""
import importlib.util, json, os, shutil, subprocess, sys, time
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cut_open as co
from arena_by_hand import by_hand
cy, cr, GAME, A3, S = co.cy, co.cr, co.GAME, co.A3, co.S
W3, PAINT, D3 = os.path.join(A3, 'level1_arena'), os.path.join(A3, 'astra', 'level1_arena', 'paint', 'out', 'arena.png'), os.path.join(GAME, 'build', 'arena')
TO = next((a[3:] for a in sys.argv[1:] if a.startswith('to=')), os.path.join(D3, 'join')); OUT, SHADE, RES = os.path.join(TO, 'art', 'world', 'arena'), os.path.join(TO, 'art', 'world', 'shade'), 'res://art/world/arena/'
X0, Y0, FW, FH = 21000, -6000, 3840, 2560; W, H = FW // S, FH // S; X1, Y1 = X0 + FW, Y0 + FH
co.X0, co.Y0, co.W, co.H, co.FW, co.FH, co.D3 = X0, Y0, W, H, FW, FH, D3
MIDDLE = (1950, 1445)
SOLID = ('rock', 'spire', 'prop', 'fire', 'stone')                      # everything else he runs over: tufts, spears, single bones
RIM_HIDES = 64                                                         # px of the floor that the low rim may cover (he is 98 px tall)
SIDE_HIDES = 12                                                        # ... and the tall pillars at the sides
BACK = 1250                                                            # rocks whose foot is above this line only ever stand behind him
CLEFT_FROM = 170                                                       # the floor of the cleft begins here (px from the picture's left edge)
STANDING = ['arena_spear_%02d' % i for i in (2, 3, 5, 6, 9, 10, 11, 14)]       # these stick in the ground, the others lie on it


def enlarge():
    p, e = os.path.join(D3, '_paint.png'), os.path.join(D3, '_x4.png'); Image.open(PAINT).convert('RGB').save(p); subprocess.run([cr.ESRGAN, '-i', p, '-o', e, '-n', 'realesrgan-x4plus-anime', '-s', '4'], check=True, capture_output=True)
    im = Image.open(e).convert('RGB'); im.resize((FW, FH), Image.LANCZOS).save(os.path.join(D3, '_big.png'), compress_level=1); os.remove(p); os.remove(e); print('BIG', (FW, FH))


def ids():
    a = np.asarray(Image.open(os.path.join(D3, 'arena_ids.png')).convert('RGBA')); lv = np.round(a[..., :3].astype(np.float32) * (7 / 255.)).astype(np.int32); return np.where(a[..., 3] > 127, lv[..., 0] + lv[..., 1] * 8 + lv[..., 2] * 64, 0).astype(np.uint16)


def biggest_box(ok, at, rim=(0, 0)):
    """the upright rectangle round a spot that is free all through (quarter px) and leaves the most room inside a rim of this width"""
    x, y = at; best = (0, None)
    for y0 in range(y, 0, -2):
        if not ok[y0, x]: break
        line = ok[y0:y + 1].all(0)
        for y1 in range(y + 1, ok.shape[0], 2):
            line = line & ok[y1 - 1] & ok[min(y1, ok.shape[0] - 1)]
            if not line[x]: break
            off = np.nonzero(~line)[0]; l, r = off[off < x], off[off > x]; x0, x1 = (l[-1] + 1 if len(l) else 0), (r[0] if len(r) else len(line)); area = max(x1 - x0 - 2 * rim[0], 0) * max(y1 - y0 - 2 * rim[1], 0)
            if area > best[0]: best = (area, [int(x0), int(y0), int(x1), int(y1)])
    return best[1]


def feet_line(feet, tall, half):
    """for every spot of the picture (quarter px): the highest place on the screen where somebody can stand and still cover it (tall, half as wide: px)"""
    m = nd.maximum_filter1d(feet, 2 * (half // S) + 1, axis=1); nxt = np.full((H + 1, W), 9999)
    for r in range(H - 1, -1, -1): nxt[r] = np.where(m[r], r, nxt[r + 1])
    f = np.vstack([nxt[:1], nxt[:H - 1]]); return np.where(f - np.arange(H)[:, None] <= tall // S, f, 9999)


def main():
    began = time.time(); say = lambda *a: print('%4.0f s' % (time.time() - began), *a, flush=True)
    for d in (OUT, os.path.join(OUT, 'props'), os.path.join(OUT, 'fx'), SHADE, os.path.join(TO, 'data', 'levels')): os.makedirs(d, exist_ok=True)
    for f in os.listdir(os.path.join(OUT, 'props')): os.remove(os.path.join(OUT, 'props', f))
    pic = np.asarray(Image.open(os.path.join(D3, '_big.png')).convert('RGB')); gid = ids(); meta = json.load(open(os.path.join(D3, 'arena.json'))); z = np.load(os.path.join(D3, 'arena.npz')); block = z['block'].astype(np.uint16)
    objs = [None] + [dict(o) for o in meta['objects']]
    for o in objs[1:]:
        if o['name'] in STANDING: o['kind'] = 'thin'
    kind = np.array([''] + [o['kind'] for o in objs[1:]]); q = importlib.util.spec_from_file_location('arena_plan', os.path.join(W3, 'plan.py')); plan = importlib.util.module_from_spec(q); q.loader.exec_module(plan)
    # rock that is painted a little further than its 3D belongs to the rock
    lum = nd.uniform_filter(pic.mean(-1).astype(np.float32), 5); blue = nd.uniform_filter(pic[..., 2].astype(np.float32) - pic[..., 0], 5); rock = np.isin(kind, ['rock', 'spire', 'stone'])[gid[::2, ::2]]; near, idx = nd.distance_transform_edt(~rock, return_indices=True)
    near = np.repeat(np.repeat(near * 2, 2, 0), 2, 1); add = nd.binary_opening((gid == 0) & (lum < 96) & (blue > 8) & (near < 24), iterations=2); src = np.repeat(np.repeat(gid[::2, ::2][idx[0], idx[1]], 2, 0), 2, 1); gid[add] = src[add]; say('painted edges added to the rocks', int(add.sum()), 'px')
    low = co.half(gid); F = np.load(os.path.join(W3, 'out', 'fields.npz')); yy, xx = np.mgrid[0:H, 0:W]; fx, fy = (xx + .5) * S, (yy + .5) * S + 97.08 * z['high']; field = lambda n: nd.map_coordinates(F[n], [(fy + 720) / 12, (fx + 480) / 12], order=1, mode='nearest'); outside, cleft = field('OUT'), field('CLEFT')
    # the floor
    solid = np.isin(kind, SOLID)[block]; seen = np.isin(kind, ['', 'bush', 'bone', 'spear', 'thin'])[low] & ~co.half(add); free = seen & ~solid & (outside < 3.4) & (xx * S > CLEFT_FROM); free = nd.binary_opening(free, iterations=2)
    behind_rim = np.isin(kind, ['rock'])[low] & ~solid & (outside < .25) & (xx * S > CLEFT_FROM); reach = np.zeros_like(free); up = free.copy()
    for _ in range(RIM_HIDES // S): up = np.vstack([np.zeros((1, W), bool), up[:-1]]) & (behind_rim | free); reach |= up
    small = np.isin(kind, ['prop', 'fire', 'stone'])[low] & ~solid & (outside < 3.4); side = np.isin(kind, ['spire', 'rock'])[low] & ~solid & (outside < .3) & co.grow(free, SIDE_HIDES / S) & (xx * S > CLEFT_FROM)
    walk = free | reach | small | side; walk = nd.binary_closing(np.pad(walk, 6), iterations=3)[6:-6, 6:-6] & ~solid & (xx * S > CLEFT_FROM)
    wall = np.isin(kind, ['rock', 'spire'])[block]; wall[BACK // S:] = False; last = np.where(wall.any(0), H - 1 - np.argmax(wall[::-1], 0), -1); walk &= yy > nd.maximum_filter1d(last, 25)[None] + 1
    inner, k = nd.label(nd.binary_fill_holes(walk) & ~walk); size = nd.sum(inner > 0, inner, np.arange(k + 1)); walk |= (inner > 0) & (size < 60)[inner]
    core = co.shrink(walk, 64 / S); lab, _ = nd.label(core); walk = co.grow(lab == lab[MIDDLE[1] // S, MIDDLE[0] // S], 64 / S) & walk
    core = co.shrink(walk, 40 / S); lab, _ = nd.label(core); walk = co.grow(lab == lab[MIDDLE[1] // S, MIDDLE[0] // S], 40 / S) & walk
    inner, k = nd.label(nd.binary_fill_holes(walk) & ~walk); size = nd.sum(inner > 0, inner, np.arange(k + 1)); walk |= (inner > 0) & (size < 60)[inner]
    outline = co.polygons(nd.binary_fill_holes(walk), 6.0); inner, k = nd.label(nd.binary_fill_holes(walk) & ~walk); holes = [co.polygons(inner == n, 5.0) for n in range(1, k + 1)]
    ys, xs = np.nonzero(walk); say('floor: outline %d points, %d holes; x %d to %d, y %d to %d; %.0f m2' % (len(outline), len(holes), xs.min() * S, xs.max() * S + S, ys.min() * S, ys.max() * S + S, walk.sum() * S * S / 112.1 / 56.05))
    b = biggest_box(walk & ~np.isin(kind, ['rock', 'spire'])[low], (MIDDLE[0] // S, MIDDLE[1] // S), (LONG[0] // S, LONG[1] // S)); room = [int(v * S) for v in b]; world = lambda x, y: [int(X0 + x), int(Y0 + y)]; mid = [room[0] + LONG[0], room[1] + LONG[1], room[2] - LONG[0], room[3] - LONG[1]]
    places = dict(come_in=world(*COME_IN), look=LOOK, mammoth=world(*MAMMOTH), free=[X0 + room[0], Y0 + room[1], room[2] - room[0], room[3] - room[1]], middle=[X0 + mid[0], Y0 + mid[1], mid[2] - mid[0], mid[3] - mid[1]], cleft=[world(x, y) for x, y in LANE]); say('free of everything', room, '; its middle may use', mid, '=', mid[2] - mid[0], 'x', mid[3] - mid[1]); say('places', places)
    # the pieces: whatever may stand in front of somebody (hunters are up to 320 px tall, the mammoth 640, its tusks reach 770 px from its middle)
    beast = np.zeros_like(walk); beast[(mid[1] - 182) // S:(mid[3] + 182) // S + 1, (mid[0] - 365) // S:(mid[2] + 365) // S + 1] = True; feet = np.minimum(np.minimum(feet_line(walk, 320, 44), feet_line(beast, 620, 400)), feet_line(beast, 260, 770)); props, boxes, bb = [], nd.find_objects(gid), nd.find_objects(block); by_col = np.where(walk.any(0), H - 1 - np.argmax(walk[::-1], 0), -1)
    for n in range(1, len(objs)):
        o, bx = objs[n], boxes[n - 1] if n <= len(boxes) else None
        if bx is None or o['kind'] in ('bone', 'spear'): continue
        y0, y1, x0, x1 = bx[0].start, bx[0].stop, bx[1].start, bx[1].stop; p = 8; Y, X = max(y0 - p, 0), max(x0 - p, 0); f = (slice(Y, min(y1 + p, FH)), slice(X, min(x1 + p, FW))); mask = gid[f] == n
        if mask.sum() < 160: continue
        foot = {}
        if n <= len(bb) and bb[n - 1] is not None:
            w_ = bb[n - 1]; b = block[w_] == n; low_ = b.shape[0] - 1 - np.argmax(b[::-1], 0)
            for i in np.nonzero(b.any(0))[0]:
                for e in range(S): foot[(w_[1].start + int(i)) * S + e - X] = (w_[0].start + int(low_[i]) + 1) * S
        deep = max(foot.values()) if foot else y1 - 8; cols = sorted(foot); line = np.interp(np.arange(x0 // S, (x1 - 1) // S + 1) * S + 2 - X, cols, [foot[i] for i in cols]) if foot else np.full((x1 - 1) // S - x0 // S + 1, deep); c = (slice(y0 // S, (y1 - 1) // S + 1), slice(x0 // S, (x1 - 1) // S + 1)); low_rim = o['kind'] == 'rock' and Y0 + deep > Y0 + 1500
        if o['kind'] in ('rock', 'spire') and ((low[c] == n) & (feet[c] * S < (np.full(len(line), 9000) if low_rim else line - 16)[None])).sum() < 12: continue           # nobody can ever stand behind it
        if low_rim:                                                    # further down than this nobody's feet or shadow ever are
            end = nd.maximum_filter1d(by_col, 41); end = np.repeat(np.where(end >= 0, end, 0), S)[f[1]] * S + 72; mask &= (np.arange(f[0].start, f[0].stop)[:, None] < end[None])
            if mask.sum() < 160: continue
        o['foot'] = deep; al = np.asarray(cy.feather(mask, 2, 1.0)); src = pic[f]
        for i, (a, b, fy_) in enumerate(co.slices(mask, foot, Y) if o['kind'] in SOLID else [(0, mask.shape[1], deep if foot else None)]):
            a_, e_ = max(a - (1 if a else 0), 0), min(b + 1, al.shape[1]); w = al[:, a_:e_]; rows = np.nonzero(w.max(1) > 4)[0]
            if not len(rows): continue
            r0, r1 = int(rows[0]), int(rows[-1]) + 1; bottom = Y + r1 - 8; sort = fy_ if fy_ else bottom
            if o['kind'] == 'rock':                                    # the rim: nobody on the floor near it stands in front of it
                fl = by_col[max((X + a_) // S - 5, 0):(X + e_) // S + 6]; here_ = fl[fl >= 0]
                if len(here_) and Y + r0 > 1500: sort = max(sort, min(int(here_.max()) * S + S + 4, sort + 90))
            name = '%s_%s' % (o['name'].lower(), chr(97 + i)); Image.fromarray(np.dstack([src[r0:r1, a_:e_], w[r0:r1]])).save(os.path.join(OUT, 'props', name + '.png'))
            props.append(dict(name=name, texture=RES + 'props/%s.png' % name, top_left=[int(X0 + X + a_), int(Y0 + Y + r0)], sort_y=float(Y0 + sort), kind={'spire': 'rock', 'stone': 'rock'}.get(o['kind'], o['kind']), of=o['name']))
    say('pieces', len(props), 'of', len({p['of'] for p in props}), 'things:', {k_: sum(p['kind'] == k_ for p in props) for k_ in {p['kind'] for p in props}}, sum(os.path.getsize(os.path.join(OUT, 'props', f)) for f in os.listdir(os.path.join(OUT, 'props'))) // 1024, 'KB')
    # the ground, and where he leaves footprints: only in painted snow
    Image.fromarray(pic).save(os.path.join(OUT, 'arena.png'), compress_level=6); ph, gh = pic[::2, ::2].astype(np.float32), gid[::2, ::2]; cut = [n for n in range(1, len(objs)) if any(p['of'] == objs[n]['name'] for p in props)]
    snow = (ph[..., 2] - ph[..., 0] > 26) & (ph.mean(-1) > 112) & (np.isin(kind, ['', 'bush', 'thin', 'spear', 'bone'])[gh] | np.isin(gh, cut)); snow = nd.gaussian_filter(nd.binary_opening(snow, iterations=2).astype(np.float32), 1.6); Image.fromarray((np.clip(snow, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, 'fx', 'arena_snow.png'), optimize=True)
    # the shade
    d = os.path.join(W3, 'world_shadows'); rd = lambda n: np.asarray(Image.open(os.path.join(d, n + '.png')).convert('RGBA')).astype(np.float32)
    def dark(n): a = rd(n); v, al = a[..., :3].mean(2), a[..., 3] / 255; return np.clip(1 - v / np.percentile(v[al > .99], 95), 0, 1) * al
    m = np.clip(dark(SHADOW) - dark('arena_base'), 0, 1) * (rd('arena_seen')[..., 3] / 255); m *= (gh == 0) | np.isin(gh, cut) | np.isin(kind, ['bone', 'spear'])[gh]; m = nd.gaussian_filter(m, .6); lab, k = nd.label(m > .5); size = nd.sum(np.ones_like(m), lab, np.arange(k + 1)); m[(size < 40)[lab] & (lab > 0)] = 0
    Image.fromarray((np.clip(m, 0, 1) * 255).astype(np.uint8)).save(os.path.join(SHADE, 'arena.png'), optimize=True); big_walk = np.repeat(np.repeat(walk, 2, 0), 2, 1); say('shade on %.0f%% of the floor' % (100 * (m[big_walk] > .5).mean()))
    # the places
    e = os.path.join(W3, 'out', 'entrance'); way_in = json.load(open(os.path.join(e, 'cleft.json'))); way_in['texture'] = RES + 'props/cleft.png'; shutil.copyfile(os.path.join(e, 'cleft.png'), os.path.join(OUT, 'props', 'cleft.png')); shutil.copyfile(os.path.join(e, 'cleft_shade.png'), os.path.join(SHADE, 'arena_cleft.png'))
    outline, holes, props = by_hand(outline, holes, props)             # the shapes set by hand (they let him slide off)
    text = json.dumps(dict(box=[X0, Y0, X1, Y1], grounds=[dict(name='arena', texture=RES + 'arena.png', at=[X0, Y0], size=[FW, FH], snow_mask=RES + 'fx/arena_snow.png')], zones={'arena': [X0, Y0, FW, FH]}, walk=outline, holes=holes, props=props, fires={}, shade=dict(texture='res://art/world/shade/arena.png', rect=[X0, Y0, FW, FH]), places=places, way_in=way_in)); open(os.path.join(TO, 'data', 'levels', 'arena.json'), 'w').write(text); np.savez_compressed(os.path.join(D3, '_floor.npz'), walk=walk)
    hud = os.path.join(TO, 'art', 'ui', 'hud'); os.makedirs(hud, exist_ok=True); Image.fromarray(pic).resize((round(FW * .16), round(FH * .16)), Image.LANCZOS).save(os.path.join(hud, 'map_arena.webp'), quality=88)            # the round map's picture, made like make_map_standin.py's
    # the check picture
    K = 2; k_ = np.clip(m, 0, 1)[..., None]; v = pic[::K, ::K] * (1 - .45 * k_) + np.array([18, 27, 62]) * .45 * k_; view = Image.fromarray(v.astype(np.uint8)); view.save(os.path.join(D3, '_plain.jpg'), quality=92); to = lambda p: [((x - X0) / K, (y - Y0) / K) for x, y in p]; d = ImageDraw.Draw(view)
    for p in props: x, y = (p['top_left'][0] - X0) / K, (p['top_left'][1] - Y0) / K; w_, h_ = Image.open(os.path.join(OUT, p['texture'][len(RES):])).size; d.rectangle((x, y, x + w_ / K, y + h_ / K), outline=(120, 255, 160)); d.line((x, (p['sort_y'] - Y0) / K, x + w_ / K, (p['sort_y'] - Y0) / K), fill=(80, 220, 255), width=2)
    d.line(to(outline + outline[:1]), fill=(255, 176, 40), width=4)
    for h_ in holes: d.line(to(h_ + h_[:1]), fill=(255, 70, 70), width=3)
    [d.rectangle(to([(r[0], r[1])]) + to([(r[0] + r[2], r[1] + r[3])]), outline=c, width=3) for r, c in ((places['free'], (190, 120, 255)), (places['middle'], (255, 90, 255)))]; d.line(to(places['cleft']), fill=(255, 90, 255), width=3)
    for q, c in ((places['come_in'], (90, 255, 90)), (places['mammoth'], (255, 60, 60))): x, y = to([q])[0]; d.ellipse((x - 14, y - 8, x + 14, y + 8), outline=c, width=5)
    view.save(os.path.join(D3, '_check.jpg'), quality=90); say('THE CANYON IS CUT')


SHADOW = 'arena_raw'
LONG = (800, 200)                                                      # px from the edge of its middle's rectangle to the first rock, left and right, above and below: a charge slides on for 365 px, its chest is 353 px ahead of its middle (Astra's drawings, 186 px a metre)
COME_IN, LOOK, MAMMOTH = (430, 2010), [1.0, -0.35], (2200, 1400)
LANE = [(-60, 2230), (120, 2130), (300, 2060), (480, 2000), (680, 1930)]
if __name__ == '__main__':
    enlarge() if 'big' in sys.argv[1:2] else main()
