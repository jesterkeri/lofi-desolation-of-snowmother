"""The level's floor as a coarse net, so that whoever hunts Lofi finds the way round a rock spire (scripts/world/ways.gd).
Reads the finished walls out of scenes/levels/VillageSquare.tscn; run it again after tools/build_village_b.gd.
  python tools/art/make_ways.py      -> data/levels/ways.json: {step, x, y, w, h, free, links}  (free = one bit per spot, rows from the top, base64)
  python tools/art/make_ways.py <file>      the same, into another file, to look at it first
links: [[spot, spot]]: two spots with a straight way between them through a pass so narrow that the net has no spot in it (the forest's mouth,
24 Dec: without it the snowfield and the forest were two nets, and nobody who hunted Lofi found the way from one into the other). A nook behind a rock is
joined the same way; one that nobody can get into is left out of the net, so that they go to the nearest place outside it.
big: the spots where a mammoth can walk on between two rocks (25 Dec: they come in the hunt); so narrow that the whole open land hangs together. wide: those
of them where it can also turn round: as far from everything solid as in survival's yard.
"""
import base64, json, os, re, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
G = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
STEP, FINE, WIDTH = 80, 8, 44                       # px between two spots, px of the fine picture, how wide a body needs it
NARROW, PIECE = 32, 40                              # ... and in a pass at the least; pieces of the net with fewer spots than this are nooks
BIG, WIDE, FIELD = 220, 320, 60                     # floor px round a mammoth's middle (up and down the screen counts double); fields with fewer spots than this are left out

t = open(os.path.join(G, 'scenes', 'levels', 'VillageSquare.tscn'), encoding='utf-8').read()
polys = {}
for m in re.finditer(r'\[node name="([^"]+)" type="CollisionPolygon2D" parent="World/Walls"[^\]]*\]\n(.*?)(?=\n\[)', t, re.S):
    p = re.search(r'polygon = PackedVector2Array\(([^)]*)\)', m.group(2)); at = re.search(r'position = Vector2\(([^)]*)\)', m.group(2)); assert at is None, m.group(1)
    n = np.array([float(v) for v in p.group(1).split(',')]).reshape(-1, 2); polys[m.group(1)] = n
out = polys.pop('WalkOutline'); x0, y0 = np.floor(out.min(0) / STEP) * STEP; x1, y1 = np.ceil(out.max(0) / STEP) * STEP
im = Image.new('L', (int((x1 - x0) / FINE) + 1, int((y1 - y0) / FINE) + 1), 0); d = ImageDraw.Draw(im); f = lambda p: [((a - x0) / FINE, (b - y0) / FINE) for a, b in p]
d.polygon(f(out), fill=255)
for h in polys.values(): d.polygon(f(h), fill=0)
room = nd.distance_transform_edt(np.asarray(im) > 0) * FINE; w, h = int((x1 - x0) / STEP) + 1, int((y1 - y0) / STEP) + 1
free = np.array([[room[min(j * STEP // FINE, room.shape[0] - 1), min(i * STEP // FINE, room.shape[1] - 1)] >= WIDTH for i in range(w)] for j in range(h)])
lab, n = nd.label(free); size = nd.sum(free, lab, range(1, n + 1)); links = []; joined = set()
for a in range(1, n + 1):
    for b in range(a + 1, n + 1):
        if max(size[a - 1], size[b - 1]) < PIECE: continue
        best = None
        for j, i in zip(*np.nonzero(lab == a)):
            for q in range(max(j - 3, 0), min(j + 4, h)):
                for p in range(max(i - 3, 0), min(i + 4, w)):
                    if lab[q, p] != b: continue
                    m = int(np.hypot(q - j, p - i) * STEP / 4) + 1; r = np.linspace(0, 1, m)      # how wide it is all along the straight line
                    way = room[np.round((j + (q - j) * r) * STEP / FINE).astype(int), np.round((i + (p - i) * r) * STEP / FINE).astype(int)].min()
                    if way >= NARROW and (best is None or np.hypot(q - j, p - i) - way / 20 < best[0]): best = (np.hypot(q - j, p - i) - way / 20, (int(j), int(i)), (q, p), way)
        if best:
            links.append([best[1][0] * w + best[1][1], best[2][0] * w + best[2][1]])
            joined |= {a, b}
            print('a pass between two pieces (%d and %d spots): (%d, %d) to (%d, %d), %d px wide' % (size[a - 1], size[b - 1], x0 + best[1][1] * STEP, y0 + best[1][0] * STEP, x0 + best[2][1] * STEP, y0 + best[2][0] * STEP, 2 * best[3]))
for a in range(1, n + 1):
    if size[a - 1] < PIECE and a not in joined: free[lab == a] = False
round_ = nd.distance_transform_edt(np.asarray(im) > 0, sampling=(FINE * 2, FINE))
round_ = np.array([[round_[min(j * STEP // FINE, round_.shape[0] - 1), min(i * STEP // FINE, round_.shape[1] - 1)] if free[j, i] else 0 for i in range(w)] for j in range(h)]); big = round_ >= BIG
lab, n = nd.label(big); size = nd.sum(big, lab, range(1, n + 1))
for a in range(1, n + 1):
    if size[a - 1] < FIELD: big[lab == a] = False
    else:
        q, p_ = np.nonzero(lab == a); print('room for a mammoth: %d spots, x %d to %d, y %d to %d' % (size[a - 1], x0 + p_.min() * STEP, x0 + p_.max() * STEP, y0 + q.min() * STEP, y0 + q.max() * STEP))
pack = lambda m: base64.b64encode(np.packbits(m.ravel()).tobytes()).decode()
json.dump(dict(step=STEP, x=x0, y=y0, w=w, h=h, links=links, free=pack(free), big=pack(big), wide=pack(big & (round_ >= WIDE))), open(sys.argv[1] if len(sys.argv) > 1 else os.path.join(G, 'data', 'levels', 'ways.json'), 'w'), separators=(',', ':'))
print('%d things on the floor, a net of %d x %d, %d spots free' % (len(polys), w, h, free.sum()))
