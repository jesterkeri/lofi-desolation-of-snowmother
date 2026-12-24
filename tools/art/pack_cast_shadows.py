"""Packs the cast shadows for the game: Lofi's, the villagers', the world's.  python tools/art/pack_cast_shadows.py [lofi] [villagers] [world]

lofi       art_3d/tripo/sprites_shadow/<view>/<anim>_<nn>_<r|l>.png       (art_3d/lofi_shadow.py)     -> art/characters/lofi3d/lofi3d_shadow.png,
                                                                          lofi3d_atk_shadow.png (comes with the attacks, LateArt) + lofi3d_shadow.json
villagers  art_3d/cast/frames/<who>_shadow/<view>/<anim>_<nn>_<r|l>.png  (art_3d/villager_shadow.py) -> art/characters/villagers/shadow.png + shadow.json
world      art_3d/world_shadows/<tile>_raw.png, <tile>_seen.png         (art_3d/world_shadow.py)    -> art/world/shade/*.png + data/levels/shade.json

All of them are one-channel pictures (white = shadow, 8 bits a pixel in memory). They are stored small: scripts/fx/cast_shadow.gdshader
turns their soft edge back into a hard one at any size.
"""
import glob, json, math, os, re, sys
import numpy as np
from PIL import Image, ImageFilter
GAME = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
A3 = r'../art_sources\art_3d'
SRC, OUT = 150.0, 40.0                                       # px a metre as rendered, and as stored
FLOOR = 0.5 * math.cos(math.radians(30))                     # metres from the picture's middle down to the floor point under him


def cut(job):
    path, key = job
    a = Image.open(path).convert('RGBA').split()[3].filter(ImageFilter.MaxFilter(3))      # a hair thicker, or a sword's thin tip breaks into dashes
    b = a.point(lambda v: 255 if v > 8 else 0).getbbox()
    if b is None:
        return key, None, (0, 0)
    pad = 6; b = (b[0] - pad, b[1] - pad, b[2] + pad, b[3] + pad)
    c = a.crop(b); k = OUT / SRC
    c = c.resize((max(2, round(c.width * k)), max(2, round(c.height * k))), Image.LANCZOS)
    return key, c, ((b[0] - a.width / 2) * k, (b[1] - a.height / 2 - FLOOR * SRC) * k)


def sheet(jobs, png):
    from multiprocessing import Pool
    with Pool(12) as pool:
        items = [dict(k=k, img=i, off=o) for k, i, o in pool.imap(cut, jobs, chunksize=48) if i is not None]
    area = sum(i['img'].width * i['img'].height for i in items)
    width = next(w for w in (512, 1024, 2048, 4096) if area < w * w * .8 or w == 4096)
    x = y = shelf = 0
    for it in sorted(items, key=lambda t: -t['img'].height):
        w, h = it['img'].size
        if x + w > width:
            x, y, shelf = 0, y + shelf, 0
        it['at'] = (x, y); x += w + 1; shelf = max(shelf, h + 1)
    page = Image.new('L', (width, (y + shelf + 3) // 4 * 4), 0)
    assert page.height <= 4096, page.size
    out = {}
    for it in items:
        page.paste(it['img'], it['at']); node = out
        for k in it['k'][:-1]:
            node = node.setdefault(k, {})
        node[it['k'][-1]] = [*it['at'], *it['img'].size, round(it['off'][0], 1), round(it['off'][1], 1)]

    def lists(n):
        if all(isinstance(k, int) for k in n):
            return [n.get(i, [0, 0, 1, 1, 0, 0]) for i in range(max(n) + 1)]
        return {k: lists(v) for k, v in n.items()}
    os.makedirs(os.path.dirname(png), exist_ok=True); page.save(png, optimize=True)
    print(os.path.relpath(png, GAME), page.size, '%.1f MB on disk, %.0f MB in memory,' % (os.path.getsize(png) / 1e6, page.width * page.height / 1e6), len(items), 'shadows')
    return lists(out)


def jobs_in(folder, head=()):
    for p in glob.glob(os.path.join(folder, '*', '*.png')):
        m = re.fullmatch(r'(.+)_(\d+)_([rl])\.png', os.path.basename(p))
        yield p, (*head, m[3], os.path.basename(os.path.dirname(p)), m[1], int(m[2]))


def tile_mask(t, tile=None):
    d = os.path.join(A3, 'world_shadows'); tile = tile or t

    def dark(name):
        a = np.asarray(Image.open(os.path.join(d, name)).convert('RGBA')).astype(np.float32); v, al = a[..., :3].mean(2), a[..., 3] / 255
        return np.clip(1 - v / np.percentile(v[al > .99], 95), 0, 1) * al
    seen = np.asarray(Image.open(os.path.join(d, tile + '_seen.png')).convert('RGBA')).astype(np.float32)[..., 3] / 255
    return np.clip(dark(t + '_raw.png') - dark(tile + '_base.png'), 0, 1) * seen          # less the slopes that are dark by themselves


def world():
    """One mask for the village's whole world (x 0..4992, y -960..2816, half size), so nothing is ever shaded twice."""
    from scipy import ndimage as nd
    W, H, X0, Y0 = 2496, 1888, 0, -960
    big = np.zeros((H, W), np.float32)
    street = Image.open(os.path.join(GAME, 'art', 'world', 'street', 'ground.png')).convert('RGBA').split()[3]
    sj = json.load(open(os.path.join(GAME, 'data', 'levels', 'street.json')))
    for t, (x, y) in (('yard', (1920, -960)), ('village', (0, 0)), ('street', (1920, 768))):      # as the paintings lie on each other
        m = tile_mask(t); i, j = (x - X0) // 2, (y - Y0) // 2
        if t == 'village':
            for x0, y0, x1, y1 in ((640, 846, 912, 924),):                                       # the big hut's shade, broken off by the terrace's edge
                m[y0:y1, x0:x1] = 0
        use = np.ones_like(m)
        if t == 'street':                                                                        # only where the street's own picture shows
            use = np.asarray(street.resize((m.shape[1], m.shape[0]), Image.LANCZOS)).astype(np.float32) / 255 > .5
        s = big[j:j + m.shape[0], i:i + m.shape[1]]; s[:] = np.where(use, m, s)
    big = nd.gaussian_filter(big, .6)
    lab, n = nd.label(big > .5); size = nd.sum(np.ones_like(big), lab, np.arange(n + 1)); big[(size < 40)[lab] & (lab > 0)] = 0      # specks
    d = os.path.join(GAME, 'art', 'world', 'shade'); os.makedirs(d, exist_ok=True)
    Image.fromarray((np.clip(big, 0, 1) * 255).astype(np.uint8)).save(os.path.join(d, 'village.png'), optimize=True)
    out = {'village': {'texture': 'res://art/world/shade/village.png', 'rect': [X0, Y0, W * 2, H * 2]}, 'breakables': {}}
    for f in glob.glob(os.path.join(A3, 'world_shadows', 'solo_*_raw.png')):                       # what Lofi can break takes its shade along
        name = os.path.basename(f)[5:-8]; m = nd.gaussian_filter(tile_mask('solo_' + name, 'yard'), .6)
        im = Image.fromarray((np.clip(m, 0, 1) * 255).astype(np.uint8)); b = im.point(lambda v: 255 if v > 100 else 0).getbbox()
        b = (max(b[0] - 4, 0), max(b[1] - 4, 0), min(b[2] + 4, im.width), min(b[3] + 4, im.height))
        im.crop(b).save(os.path.join(d, 'break_%s.png' % name.lower()), optimize=True)
        out['breakables'][name.lower()] = {'texture': 'res://art/world/shade/break_%s.png' % name.lower(), 'at': [1920 + b[0] * 2, -960 + b[1] * 2], 'scale': 2}
    json.dump(out, open(os.path.join(GAME, 'data', 'levels', 'shade.json'), 'w'), indent=1)
    print('world shade', (W, H), '%.0f KB' % (os.path.getsize(os.path.join(d, 'village.png')) / 1e3), 'in shade %.1f%%' % (100 * (big > .5).mean()), {k: v['at'] for k, v in out['breakables'].items()})


if __name__ == '__main__':
    what = sys.argv[1:] or ['lofi', 'villagers', 'world']
    if 'lofi' in what:
        d = os.path.join(GAME, 'art', 'characters', 'lofi3d')
        late = lambda k: k[2].startswith(('atk_', 'strafe_')) or k[2] in ('run_back', 'roll')
        # straight toward us and straight away are never mirrored, so they only need the one sun
        todo = [(p, k) for p, k in jobs_in(os.path.join(A3, 'tripo', 'sprites_shadow')) if not (k[0] == 'l' and k[1] in ('s', 'n'))]
        r = sheet([j for j in todo if not late(j[1])], os.path.join(d, 'lofi3d_shadow.png'))
        q = sheet([j for j in todo if late(j[1])], os.path.join(d, 'lofi3d_atk_shadow.png'))
        json.dump({'px_per_m': OUT, 'shadows': r, 'late': q}, open(os.path.join(d, 'lofi3d_shadow.json'), 'w'), separators=(',', ':'))
    if 'villagers' in what:
        d = os.path.join(GAME, 'art', 'characters', 'villagers'); jobs = []
        for f in glob.glob(os.path.join(A3, 'cast', 'frames', '*_shadow')):
            who = os.path.basename(f)[:-7]
            if who in ('mother', 'hunter', 'round', 'child', 'toddler', 'lanky', 'elder'):
                jobs += list(jobs_in(f, (who,)))
        r = sheet(jobs, os.path.join(d, 'shadow.png'))
        json.dump({'px_per_m': OUT, 'shadows': r}, open(os.path.join(d, 'shadow.json'), 'w'), separators=(',', ':'))
    if 'world' in what:
        world()
