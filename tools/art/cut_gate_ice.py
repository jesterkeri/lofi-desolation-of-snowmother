"""How Ullr's ice in the village gate goes to pieces (scripts/fx/ice_burst.gd): the painted ice (art/world/pass/ice/gate_ice.png), taken apart
into its fifteen crystals. What a crystal in front hides of the ones behind it is filled in along their own length, so the wall can lose one
after another; and every crystal is split into splinters whose edges are the cracks that show before it goes.
The small clusters along the gully (ice_shards_02 ... 07) are split as they are.

  python tools/art/cut_gate_ice.py      -> art/world/pass/ice/gate_ice_parts.png, data/fx/ice_burst.json, build/pass/_burst_check.png
"""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd
from scipy.spatial import Voronoi

G = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
ICE = os.path.join(G, 'art', 'world', 'pass', 'ice')
# Traced on the painting (its own px), from the back to the front. foot: where it stands on the ground; hit: with which of six blows it goes
C = {
    'a': dict(foot=(47, 345), hit=6, see=[(35, 144), (45, 138), (51, 148), (59, 180), (59, 190), (51, 225), (50, 250), (51, 262), (42, 240), (40, 200), (34, 170), (32, 152)], low=[(62, 300), (58, 340), (38, 338), (40, 250)]),
    'i': dict(foot=(318, 372), hit=6, see=[(325, 95), (330, 102), (335, 120), (335, 162), (334, 190), (325, 187), (319, 185), (302, 197), (300, 175), (298, 135), (300, 120), (312, 105)], low=[(338, 365), (298, 365)]),
    'o': dict(foot=(450, 385), hit=6, see=[(440, 180), (450, 185), (457, 205), (461, 250), (459, 287), (454, 325), (451, 335), (453, 275), (454, 232), (450, 219), (432, 220), (431, 205), (434, 185)], low=[(456, 375), (426, 378), (430, 230)]),
    'b': dict(foot=(80, 350), hit=6, see=[(110, 91), (117, 94), (122, 118), (125, 136), (116, 145), (100, 164), (92, 178), (84, 232), (76, 282), (64, 325), (59, 300), (50, 280), (51, 250), (60, 190), (75, 130), (85, 110)], low=[(142, 205), (142, 345), (56, 345), (50, 285)]),
    'e': dict(foot=(185, 372), hit=6, see=[(207, 10), (225, 15), (232, 37), (236, 65), (240, 97), (233, 105), (226, 130), (222, 172), (217, 200), (214, 240), (212, 247), (202, 237), (163, 262), (152, 278), (148, 300), (145, 290), (146, 225), (147, 190), (148, 160), (152, 110), (160, 62), (172, 38), (185, 20)], low=[(238, 170), (236, 368), (132, 366), (140, 280)]),
    'h': dict(foot=(258, 376), hit=6, see=[(284, 72), (290, 82), (296, 105), (299, 140), (300, 190), (288, 207), (276, 220), (269, 240), (262, 270), (252, 312), (244, 350), (240, 361), (230, 357), (224, 352), (221, 335), (217, 280), (212, 246), (214, 225), (220, 190), (224, 165), (226, 130), (234, 102), (260, 85)], low=[(302, 250), (302, 372), (222, 364), (212, 300)]),
    'k': dict(foot=(384, 398), hit=6, see=[(402, 124), (410, 140), (415, 165), (420, 200), (420, 230), (412, 280), (407, 325), (401, 369), (392, 364), (378, 375), (372, 392), (367, 385), (366, 350), (362, 300), (350, 288), (344, 278), (341, 250), (338, 225), (342, 200), (346, 162), (375, 142)], low=[(424, 260), (422, 396), (336, 396), (336, 260)]),
    'n': dict(foot=(428, 398), hit=6, see=[(450, 219), (454, 232), (453, 275), (450, 335), (437, 367), (425, 390), (411, 396), (405, 380), (401, 369), (407, 325), (412, 280), (420, 232), (430, 225)], low=[]),
    'c': dict(foot=(100, 360), hit=5, see=[(136, 132), (146, 139), (147, 160), (146, 190), (145, 225), (144, 275), (140, 316), (130, 315), (108, 335), (99, 349), (92, 357), (82, 364), (70, 357), (61, 350), (65, 322), (75, 282), (83, 237), (91, 180), (100, 165), (118, 145)], low=[(144, 300), (140, 364), (90, 364)]),
    'j': dict(foot=(285, 405), hit=4, see=[(319, 185), (331, 196), (336, 217), (340, 250), (342, 280), (332, 299), (320, 312), (316, 332), (312, 375), (309, 390), (297, 400), (280, 410), (260, 405), (241, 392), (236, 387), (244, 350), (252, 312), (262, 270), (269, 240), (276, 220)], low=[(344, 300), (342, 402), (300, 408)]),
    'd': dict(foot=(38, 357), hit=2, see=[(44, 282), (51, 290), (59, 310), (61, 335), (59, 350), (50, 355), (37, 360), (22, 354), (15, 350), (15, 340), (22, 310), (33, 291)], low=[]),
    'f': dict(foot=(124, 374), hit=1, see=[(132, 315), (140, 322), (145, 340), (146, 362), (140, 370), (130, 375), (108, 372), (100, 350), (105, 336), (118, 322)], low=[]),
    'g': dict(foot=(185, 388), hit=3, see=[(202, 237), (211, 246), (216, 275), (221, 337), (224, 374), (212, 385), (195, 390), (175, 386), (150, 370), (146, 365), (147, 325), (152, 280), (163, 264)], low=[]),
    'l': dict(foot=(338, 422), hit=2, see=[(350, 288), (359, 297), (362, 312), (366, 350), (369, 400), (367, 410), (357, 420), (337, 425), (317, 420), (309, 410), (310, 390), (316, 350), (317, 325), (330, 300)], low=[]),
    'm': dict(foot=(390, 426), hit=1, see=[(392, 365), (401, 370), (408, 390), (411, 400), (410, 412), (400, 422), (382, 429), (375, 425), (370, 417), (369, 400), (372, 390), (378, 375)], low=[]),
}
rng = np.random.default_rng(24)


def fill(size, *polys):
    im = Image.new('L', size, 0); d = ImageDraw.Draw(im)
    for p in polys:
        if len(p) > 2: d.polygon([tuple(q) for q in p], fill=255)
    return np.asarray(im) > 0


def whole(c):
    """The crystal as it stands, down to its foot: what is seen of it and what the ones in front hide."""
    see, low = c['see'], c['low']
    if not low: return see
    # the lower corners go into the outline where it is lowest
    pts = np.array(see + low, float); m = pts.mean(0)
    hull = nd.binary_fill_holes(fill((468, 477), see, [*hull_of(pts)]))
    return hull


def hull_of(p):
    p = sorted(map(tuple, p))
    def half(q):
        h = []
        for a in q:
            while len(h) > 1 and (h[-1][0] - h[-2][0]) * (a[1] - h[-2][1]) - (h[-1][1] - h[-2][1]) * (a[0] - h[-2][0]) <= 0: h.pop()
            h.append(a)
        return h[:-1]
    return half(p) + half(p[::-1])


def outline(mask, step=6.0):
    """The mask's outer edge as a polygon, a point every few px."""
    import matplotlib; matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    m = np.pad(nd.gaussian_filter(mask.astype(float), 1.1), 2)
    cs = plt.contour(m, [0.5]); segs = [s for l in cs.allsegs for s in l]; plt.close('all')
    s = max(segs, key=len) - 2
    d = np.r_[0, np.cumsum(np.hypot(*np.diff(s, axis=0).T))]; n = max(8, int(d[-1] / step)); t = np.linspace(0, d[-1], n, endpoint=False)
    return np.c_[np.interp(t, d, s[:, 0]), np.interp(t, d, s[:, 1])]


NOISE = nd.gaussian_filter(rng.normal(size=(2, 520, 520)), (0, 5, 5)); NOISE /= NOISE.std()
def jag(p, amp=2.6):
    x, y = np.clip(p[:, 0], 0, 519).astype(int), np.clip(p[:, 1], 0, 519).astype(int)
    return p + np.c_[NOISE[0][y, x], NOISE[1][y, x]] * amp


def clip(poly, a, b, c):
    """The part of the polygon where a x + b y <= c."""
    out = []; n = len(poly); v = poly @ np.array([a, b]) - c
    for i in range(n):
        p, q, vp, vq = poly[i], poly[(i + 1) % n], v[i], v[(i + 1) % n]
        if vp <= 0: out.append(p)
        if (vp < 0) != (vq < 0) and vp != vq: out.append(p + (q - p) * vp / (vp - vq))
    return np.array(out)


def split(poly, size, along):
    """Into splinters: cells round scattered points, longer along the crystal than across. Returns their polygons and the cracks between them."""
    sq = np.array([[1.0, 0.0], [0.0, 1.0 / along]]); P = poly @ sq.T
    lo, hi = P.min(0), P.max(0); area = 0.5 * abs(np.dot(P[:, 0], np.roll(P[:, 1], 1)) - np.dot(P[:, 1], np.roll(P[:, 0], 1)))
    n = int(np.clip(round(area / (size * size)), 2, 16)); mask = fill((468, 520), [tuple(q) for q in poly]); pts = []
    for _ in range(4000):
        q = lo + rng.random(2) * (hi - lo); w = q @ np.linalg.inv(sq).T; xi, yi = int(np.clip(w[0], 0, 467)), int(np.clip(w[1], 0, 519))
        if mask[yi, xi] and all(np.hypot(*(q - r)) > size * 0.62 for r in pts): pts.append(q)
        if len(pts) >= n: break
    pts = np.array(pts); parts = []; cracks = []
    for i, p in enumerate(pts):
        cell = P.copy()
        for j, r in enumerate(pts):
            if i != j and len(cell) > 2:
                d = r - p; cell = clip(cell, d[0], d[1], d @ (p + r) / 2)
        if len(cell) > 2: parts.append((cell @ np.linalg.inv(sq).T))
    edge = poly
    def on_edge(q):                                                       # does it lie on the crystal's own outline? Those edges stay as they are
        a, b = edge, np.roll(edge, -1, 0); ab = b - a; t = np.clip(((q - a) * ab).sum(1) / np.maximum((ab ** 2).sum(1), 1e-9), 0, 1)
        return np.hypot(*(a + ab * t[:, None] - q).T).min() < 0.6
    done = []
    for c in parts:
        out = []
        for k in range(len(c)):
            a, b = c[k], c[(k + 1) % len(c)]; l = np.hypot(*(b - a)); inner = not (on_edge(a) and on_edge(b) and on_edge((a + b) / 2)); m = max(1, int(round(l / 7.0))) if inner else 1
            pts_ = np.array([a + (b - a) * t / m for t in range(m)])
            if inner:
                keep = np.array([on_edge(q) for q in pts_]); pts_ = np.where(keep[:, None], pts_, jag(pts_)); e = jag(np.array([a + (b - a) * t / m for t in range(m + 1)]))
                key = tuple(sorted([tuple(np.round(a, 1)), tuple(np.round(b, 1))]))
                if key not in done and l > 5: done.append(key); cracks.append(e)
            out.extend(pts_)
        done_ = np.array(out); parts_ok = np.r_[True, np.hypot(*np.diff(done_, axis=0).T) > 1.2]; yield_ = done_[parts_ok]
        if len(yield_) > 2: cracks.append(('part', yield_))
    return [c[1] for c in cracks if isinstance(c, tuple)], [c for c in cracks if not isinstance(c, tuple)]


r1 = lambda a: [[round(float(x), 1), round(float(y), 1)] for x, y in a]
out = {}
# --- the gate -------------------------------------------------------------------------------------------------------------
im = np.asarray(Image.open(os.path.join(ICE, 'gate_ice.png')).convert('RGBA')).astype(np.float32); H, W = im.shape[:2]; a = im[..., 3]
names = list(C); see = {n: fill((W, H), C[n]['see']) for n in names}
label = np.zeros((H, W), int)                                            # which crystal is seen where: 1.. = names, front ones last
for i, n in enumerate(names): label[nd.binary_dilation(see[n], iterations=4)] = i + 1                       # (its painted outline goes with it: front ones last)
far, near = nd.distance_transform_edt(label == 0, return_indices=True)
label = np.where((label == 0) & (far < 5.5), label[near[0], near[1]], label)                 # the ink between two of them
label[a < 20] = 0
ground = lambda x: 352 + 0.155 * x                                       # the wall's foot line in the picture
yy, xx = np.mgrid[:H, :W]
blue = im[..., 2] - im[..., 0] > 14                                      # ice is blue: the brown hides, the black posts and the bone are not part of it
white = im[..., :3].min(-1) > 168
for i, n in enumerate(names): label[(label == i + 1) & ~see[n] & (yy > C[n]['foot'][1] - 10) & white] = 0                 # the snow at its foot
label[(label > 0) & ~blue & ~white & (yy < 330)] = 0
rest = (label == 0) & (a > 0); snow = rest & (yy > ground(xx) - 26); top = rest & ~snow
sheet, x0, y0, row = Image.new('RGBA', (1024, 1024)), 2, 2, 0
def put(rgba):
    global x0, y0, row
    ys, xs = np.nonzero(rgba[..., 3] > 4); b = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1); w, h = b[2] - b[0], b[3] - b[1]
    if x0 + w + 2 > 1024: x0, y0, row = 2, y0 + row + 4, 0
    assert y0 + h < 1024, 'the sheet is too small'
    sheet.paste(Image.fromarray(rgba.clip(0, 255).astype(np.uint8)[b[1]:b[3], b[0]:b[2]], 'RGBA'), (x0, y0)); at = [int(x0), int(y0), int(w), int(h)]; x0 += w + 4; row = max(row, h)
    return dict(region=at, at=[int(b[0]), int(b[1])])
parts = []
def layer(mask, name):
    q = im.copy(); q[..., 3] = np.where(mask, a, 0); parts.append(dict(name=name, **put(q)))
def drift():
    """Snow along the feet of the crystals behind: pieces of the painted snow, laid one beside the other."""
    d_ = np.zeros((H, W, 4), np.float32); src = im.copy(); src[..., 3] = np.where(snow, a, 0); src[..., 3][(im[..., :3].min(-1) < 150)] *= 0.25
    bits = [(14, 348, 150, 392), (150, 372, 236, 416), (296, 392, 372, 430)]
    x, k, up = 20, 0, 314
    while up < 332:
        if x >= 425: x, up = 34, up + 13
        line = lambda x, up=up: up + 0.155 * x
        q = src[bits[k % 3][1]:bits[k % 3][3], bits[k % 3][0]:bits[k % 3][2]]; q = q[:, ::-1] if k % 2 else q; h_, w_ = q.shape[:2]; y = int(line(x + w_ / 2)); w1 = min(w_, W - x)
        al = q[:, :w1, 3:4] / 255 * np.clip(np.minimum(np.arange(w1), np.arange(w1)[::-1]) / 12.0, 0, 1)[None, :, None]; z = d_[y:y + h_, x:x + w1]
        z[..., :3] = np.where(z[..., 3:4] > 0, z[..., :3] * (1 - al) + q[:, :w1, :3] * al, q[:, :w1, :3]); z[..., 3:4] = np.maximum(z[..., 3:4], al * 255); x += int(w_ * 0.55); k += 1
    parts.append(dict(name='drift', **put(d_)))
layer(top, 'top')
for i, n in enumerate(names):
    if n == 'c': drift()
    c = C[n]; mine = label == i + 1; full = whole(c); full = full if isinstance(full, np.ndarray) else see[n]; full = full | mine
    f = np.array(c['foot'], float); t = np.array(c['see'], float); peak = t[t[:, 1].argmin()]; ax = (peak - f) / np.hypot(*(peak - f))                # along the crystal, upward
    hid = full & ~mine; q = im.copy(); q[..., 3] = np.where(mine, a, 0); ys, xs = np.nonzero(hid)
    ok = nd.binary_erosion(mine, iterations=4) & blue; p = np.c_[xs, ys].astype(float); got = np.zeros(len(p), bool); col = np.zeros((len(p), 3)); d_in = np.full(len(p), -1.0)
    for s in range(1, 420):                                              # up along its length until it is seen, then as far again: mirrored
        z = p + ax * s; xi, yi = np.clip(z[:, 0].round().astype(int), 0, W - 1), np.clip(z[:, 1].round().astype(int), 0, H - 1); in_ = ok[yi, xi]
        d_in = np.where((d_in < 0) & in_, s, d_in)
        hit = (~got) & (d_in > 0) & in_ & (s >= np.minimum(2 * d_in, d_in + 60)); col[hit] = im[yi[hit], xi[hit], :3]; got |= hit
        late = (~got) & (d_in > 0) & ~in_ & (s > d_in + 2); zb = p + ax * np.maximum(s - 2, 1); xb, yb = np.clip(zb[:, 0].round().astype(int), 0, W - 1), np.clip(zb[:, 1].round().astype(int), 0, H - 1); take = late & ok[yb, xb]; col[take] = im[yb[take], xb[take], :3]; got |= take
        if got.all(): break
    if (~got).any():                                                     # nothing of it above: its nearest seen px
        _, idx = nd.distance_transform_edt(~ok, return_indices=True); k = np.nonzero(~got)[0]; col[k] = im[idx[0][ys[k], xs[k]], idx[1][ys[k], xs[k]], :3]
    pic = q[..., :3].copy(); pic[ys, xs] = col; soft = np.dstack([nd.gaussian_filter(pic[..., k] * full, 1.0) / np.maximum(nd.gaussian_filter(full.astype(float), 1.0), 1e-3) for k in range(3)])
    dark = 1.0 - 0.22 * np.clip((yy - (f[1] - 110)) / 110.0, 0, 1)       # the hidden feet stand in shade
    pic = np.where(hid[..., None], soft * dark[..., None], pic); edge = full & ~nd.binary_erosion(full, iterations=2) & hid; pic[edge] = pic[edge] * 0.35 + np.array([12, 32, 60]) * 0.65       # an ink edge where none was painted
    al = np.where(hid, nd.gaussian_filter(full.astype(float), 0.8) * 255, np.where(mine, a, 0)); poly = outline(full & (np.where(mine, a, 255) > 60))
    s, cr = split(poly, 27.0 if c['hit'] < 5 else 33.0, 1.9)
    parts.append(dict(name=n, hit=c['hit'], foot=list(c['foot']), splinters=[r1(p_) for p_ in s], cracks=[r1(e) for e in cr], **put(np.dstack([pic, al]))))
layer(snow, 'snow')
sheet = sheet.crop((0, 0, 1024, (y0 + row + 4 + 3) // 4 * 4)); sheet.save(os.path.join(ICE, 'gate_ice_parts.png'))
out['gate_ice'] = dict(size=[W, H], sheet='res://art/world/pass/ice/gate_ice_parts.png', parts=parts)
print('gate: %d crystals, %d splinters, sheet %s' % (len(names), sum(len(p.get('splinters', [])) for p in parts), sheet.size))
# --- the clusters along the gully -------------------------------------------------------------------------------------------
for k in range(2, 8):
    n = 'ice_shards_%02d' % k; p = np.asarray(Image.open(os.path.join(ICE, n + '.png')).convert('RGBA')); m = p[..., 3] > 90; h, w = m.shape
    lab, cnt = nd.label(nd.binary_closing(np.pad(m, 4), iterations=2)[4:-4, 4:-4]); sizes = nd.sum(m, lab, range(1, cnt + 1)); s, cr = [], []
    for i in np.nonzero(np.asarray(sizes) > 260)[0]:
        a_, b_ = split(outline(lab == i + 1, 5.0), 24.0, 1.7); s += a_; cr += b_
    ys, xs = np.nonzero(m); out[n] = dict(size=[w, h], parts=[dict(name='all', hit=2, foot=[round(float(xs.mean()), 1), float(ys.max() - 14)], splinters=[r1(q) for q in s], cracks=[r1(e) for e in cr], region=[0, 0, w, h], at=[0, 0])])
    print(n, '%d splinters' % len(s))
os.makedirs(os.path.join(G, 'data', 'fx'), exist_ok=True)
json.dump(out, open(os.path.join(G, 'data', 'fx', 'ice_burst.json'), 'w'), separators=(',', ':'))
print('ice_burst.json %d KB' % (os.path.getsize(os.path.join(G, 'data', 'fx', 'ice_burst.json')) // 1024))
# a look: put together again, then without the first ones, and the splinters
def comp(gone):
    b = Image.new('RGBA', (W, H), (178, 192, 232, 255))
    for p_ in parts:
        if p_.get('hit', 99) in gone: continue
        r = p_['region']; b.alpha_composite(sheet.crop((r[0], r[1], r[0] + r[2], r[1] + r[3])), tuple(p_['at']))
    return b.convert('RGB')
look = [comp(()), comp((1,)), comp((1, 2)), comp((1, 2, 3)), comp((1, 2, 3, 4)), comp((1, 2, 3, 4, 5))]; s_ = look[0].copy(); d = ImageDraw.Draw(s_)
for p_ in parts:
    for q in p_.get('splinters', []): d.line([tuple(v) for v in q + q[:1]], fill=(255, 230, 0), width=1)
w = Image.new('RGB', (W * 4, H * 2)); orig = Image.new('RGBA', (W, H), (178, 192, 232, 255)); orig.alpha_composite(Image.fromarray(im.astype(np.uint8), 'RGBA'))
for i, q in enumerate([orig.convert('RGB'), *look, s_]): w.paste(q, (W * (i % 4), H * (i // 4)))
w.save(os.path.join(G, 'build', 'pass', '_burst_check.png'))
