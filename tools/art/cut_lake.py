"""The open land's lake and the small pond in the snowfield: their ice in the pieces it breaks into, and the open water under it (23 Dec 2026).

The painted cracks lie on the slabs of the 3D (tools/art/lake_from_3d.py -> build/open/lake_slabs.json); each slab is cut off at the edge of
the painted ice. The water is the director's painting of the lake without ice (art_sources/art_3d/astra/level1_open/paint/out/thaw_5_ice_broken.png, made
from the download by lake.py in that folder). Only the lake itself is cut out of it, with a soft edge, to lie over the ground pictures.

 python tools/art/cut_lake.py -> data/levels/lake.json (and art/world/open/lake/water.png once it is painted)
 python tools/art/cut_lake.py try <picture> <folder> the same with any picture, into a folder outside the game
 python tools/art/cut_lake.py pond -> data/levels/pond.json, art/world/road/pond/front.png (and water.png once it is painted)
 python tools/art/cut_lake.py pond try <picture> <folder>

lake.json, all in world px: ice (its edge), slabs {name, outline, middle, touches (its neighbours), shore (true = it lies at the bank)},
picture {texture, at, size}: the painted ice by itself, a slab is drawn with it (uv = point - picture.at); see-through below the near edge
of the ice, so that nothing that sinks shows over the bank. water {texture, at, size}. ground: the painting the ice was cut from.
Without the painted water there are no pictures either, and the ice stays firm in the game (scripts/world/ice_patch.gd).
pond.json is the same, and has a front {texture, at, size}: the ring of stones and the grass, to lie over water and slabs. Its painting is a
close-up (art_sources/art_3d/astra/level1_pass/paint/pond.py -> out/pond_open.png), 4 px for 3 game px."""
import importlib.util, json, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cut_open as co
GAME, PAINT = co.GAME, os.path.join(co.A3, 'astra', 'level1_open', 'paint'); K = 2


def clipped(poly, ice, box):
    """a slab's outline, cut off where the painted ice ends"""
    x0, y0, x1, y1 = box; size = ((x1 - x0) // K, (y1 - y0) // K)
    def m(p): im = Image.new('L', size); ImageDraw.Draw(im).polygon([((x - x0) / K, (y - y0) / K) for x, y in p], fill=1); return np.asarray(im) > 0
    a, b = m(poly), m(ice); c = a & b; lab, n = nd.label(c)
    if n > 1: c = lab == 1 + int(np.argmax(nd.sum(c, lab, range(1, n + 1))))
    return [[round(float(x) * K + x0, 1), round(float(y) * K + y0, 1)] for x, y in co.rdp([(float(x), float(y)) for x, y in co.cr.outline_of(c)], 1.6)], bool((a & ~b).any())


def res(folder):
    """where the game finds this folder"""
    r = os.path.relpath(os.path.abspath(folder), GAME); return os.path.abspath(folder).replace(os.sep, '/') + '/' if r.startswith('..') or os.path.isabs(r) else 'res://' + r.replace(os.sep, '/') + '/'


def ice_picture(g, ice, folder, over=130):
    """the painted ice out of the ground picture it belongs to; alpha = where its pieces may show: from the near edge upward"""
    with Image.open(os.path.join(GAME, g['texture'].replace('res://', ''))) as v: im = v.convert('RGB')
    k = im.width / g['size'][0]; gx, gy = g['at']; xs, ys = [p[0] for p in ice], [p[1] for p in ice]; b = [max(0, int((min(xs) - 24 - gx) * k)), max(0, int((min(ys) - over - gy) * k)), min(im.width, int((max(xs) + 24 - gx) * k)), min(im.height, int((max(ys) + 10 - gy) * k))]
    m = Image.new('L', (b[2] - b[0], b[3] - b[1])); ImageDraw.Draw(m).polygon([((x - gx) * k - b[0], (y - gy) * k - b[1]) for x, y in ice], fill=1); m = np.asarray(m) > 0
    show = np.maximum.accumulate(m[::-1], axis=0)[::-1]; al = np.clip(nd.gaussian_filter(show.astype(np.float32), .9), 0, 1); os.makedirs(folder, exist_ok=True)
    Image.fromarray(np.dstack([np.asarray(im.crop(b)), (al * 255).astype(np.uint8)])).save(os.path.join(folder, 'ice.png')); return dict(texture=res(folder) + 'ice.png', at=[gx + b[0] / k, gy + b[1] / k], size=[(b[2] - b[0]) / k, (b[3] - b[1]) / k])


def water(picture, folder):
    """the lake out of the painting, twice the size (Real-ESRGAN like the ground), with a soft edge at the bank"""
    here = os.getcwd(); os.chdir(PAINT); sys.path.insert(0, PAINT)
    try: q = importlib.util.spec_from_file_location('lake_painting', os.path.join(PAINT, 'lake.py')); L = importlib.util.module_from_spec(q); q.loader.exec_module(L); m = L.lake()
    finally: os.chdir(here)
    ys, xs = np.nonzero(m); M = 40; b = (int(xs.min()) - M, int(ys.min()) - M, int(xs.max()) + M, int(ys.max()) + M); im = Image.open(picture).convert('RGB').crop(b); os.makedirs(folder, exist_ok=True); p, e = os.path.join(folder, '_p.png'), os.path.join(folder, '_x4.png'); im.save(p)
    subprocess.run([co.cr.ESRGAN, '-i', p, '-o', e, '-n', 'realesrgan-x4plus-anime', '-s', '4'], check=True, capture_output=True)
    with Image.open(e) as v: big = np.asarray(v.convert('RGB').resize((im.width * 2, im.height * 2), Image.LANCZOS))
    os.remove(p); os.remove(e); al = np.clip((nd.gaussian_filter(nd.binary_dilation(m[b[1]:b[3], b[0]:b[2]], iterations=4).astype(np.float32), 2.4) - .1) / .8, 0, 1); al = np.asarray(Image.fromarray((al * 255).astype(np.uint8)).resize((im.width * 2, im.height * 2), Image.BICUBIC)); ys, xs = np.nonzero(al > 2); u, v, r, d = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
    Image.fromarray(np.dstack([big[v:d, u:r], al[v:d, u:r]])).save(os.path.join(folder, 'water.png')); ox, oy = co.TILES['thaw_5']; return dict(at=[ox + 2 * b[0] + u, oy + 2 * b[1] + v], size=[r - u, d - v])


def main(picture, folder, out):
    o = json.load(open(os.path.join(GAME, 'data', 'levels', 'open.json'))); slabs = json.load(open(os.path.join(co.D3, 'lake_slabs.json'))); ice = o['ice']; xs, ys = [p[0] for p in ice], [p[1] for p in ice]; box = [int(min(xs)) - 60, int(min(ys)) - 60, int(max(xs)) + 60, int(max(ys)) + 60]
    for q in slabs: q['outline'], q['shore'] = clipped(q['outline'], ice, box); q['middle'] = [round(float(np.mean([p[k] for p in q['outline']])), 1) for k in (0, 1)]
    g = next(q for q in o['grounds'] if q['name'] == 'thaw_5'); w = pic = None
    if os.path.exists(picture): w = water(picture, folder); w = dict(texture=res(folder) + 'water.png', **w); pic = ice_picture(g, ice, folder)
    json.dump(dict(box=box, ice=ice, ground=dict(name=g['name'], texture=g['texture'], at=g['at'], size=g['size']), picture=pic, water=w, slabs=slabs), open(out, 'w')); print('LAKE', len(slabs), 'slabs,', sum(q['shore'] for q in slabs), 'at the bank; water', w or 'NOT PAINTED YET')


def pond(picture, folder, out):
    kit = os.path.join(co.A3, 'astra', 'level1_pass', 'paint'); x, y, w, h = 5127, 729, 1152, 768; small = lambda im: im.resize((w, h), Image.LANCZOS)
    inside = np.asarray(Image.open(os.path.join(kit, 'refs', '04_pond_inside.png')).convert('L')).astype(np.float32) / 255; old = Image.open(os.path.join(kit, 'refs', '04_pond_before.png')).convert('RGB'); os.makedirs(folder, exist_ok=True)
    # the edge of the ice as if nothing stood in front of it: what is inside, closed over the grass and the stones that reach into it
    m = nd.binary_fill_holes(nd.binary_closing(np.pad(inside > .5, 60), iterations=34))[60:-60, 60:-60]; ring = co.cr.outline_of(m); ice = [[round(x + float(a) * .75, 1), round(y + float(b) * .75, 1)] for a, b in co.rdp([(float(a), float(b)) for a, b in ring], 2.2)]
    xs, ys = [p[0] for p in ice], [p[1] for p in ice]; box = [int(min(xs)) - 60, int(min(ys)) - 60, int(max(xs)) + 60, int(max(ys)) + 60]; slabs = json.load(open(os.path.join(GAME, 'build', 'pass', 'pond_slabs.json')))
    for q in slabs: q['outline'], q['shore'] = clipped(q['outline'], ice, box); q['middle'] = [round(float(np.mean([p[k] for p in q['outline']])), 1) for k in (0, 1)]
    def save(name, rgb, al):
        al = small(Image.fromarray((np.clip(al, 0, 1) * 255).astype(np.uint8))); a = np.asarray(al); yy, xx = np.nonzero(a > 2); u, v, r, d = int(xx.min()), int(yy.min()), int(xx.max()) + 1, int(yy.max()) + 1; Image.fromarray(np.dstack([np.asarray(small(rgb))[v:d, u:r], a[v:d, u:r]])).save(os.path.join(folder, name + '.png')); return dict(texture=res(folder) + '%s.png' % name, at=[x + u, y + v], size=[r - u, d - v])
    zone = nd.gaussian_filter(nd.binary_dilation(m, iterations=26).astype(np.float32), 3.); front = save('front', old, zone * (1 - nd.gaussian_filter((inside > .5).astype(np.float32), .9)))
    water_ = save('water', Image.open(picture).convert('RGB'), np.clip((nd.gaussian_filter(nd.binary_dilation(m, iterations=6).astype(np.float32), 2.) - .1) / .8, 0, 1)) if os.path.exists(picture) else None
    r = json.load(open(os.path.join(GAME, 'data', 'levels', 'road.json'))); g = next(q for q in r['grounds'] if q['name'] == 'snowfield'); json.dump(dict(box=box, ice=ice, ground=dict(name=g['name'], texture=g['texture'], at=g['at'], size=g['size']), picture=ice_picture(g, ice, folder, 60) if water_ else None, water=water_, front=front, slabs=slabs), open(out, 'w')); print('POND', len(slabs), 'slabs,', sum(q['shore'] for q in slabs), 'at the stones; ice', len(ice), 'points', box, '; front', front['at'], front['size'], '; water', water_ or 'NOT PAINTED YET')


if __name__ == '__main__':
    a = sys.argv[1:]
    if a[:1] == ['pond']:
        if a[1:2] == ['try']: pond(a[2], a[3], os.path.join(a[3], 'pond.json'))
        else: pond(os.path.join(co.A3, 'astra', 'level1_pass', 'paint', 'out', 'pond_open.png'), os.path.join(GAME, 'art', 'world', 'road', 'pond'), os.path.join(GAME, 'data', 'levels', 'pond.json'))
        sys.exit()
    if a[:1] == ['try']: main(a[1], a[2], os.path.join(a[2], 'lake.json'))
    else: main(os.path.join(PAINT, 'out', 'thaw_5_ice_broken.png'), os.path.join(GAME, 'art', 'world', 'open', 'lake'), os.path.join(GAME, 'data', 'levels', 'lake.json'))
