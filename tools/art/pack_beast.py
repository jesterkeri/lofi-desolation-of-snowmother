"""Pack an animal's rendered frames and its flat shadows into atlases for the game.

  python tools/art/pack_beast.py <CLAY art_3d/cast/frames> <name> art/characters/<name> [--scale=0.7] [--aim=0.6 for the yetis]

Frames: <frames>/<name>/<view>/<move>_NN.png (720 px, 300 px a metre; art_3d/quad_moves.py render), shadows:
<frames>/<name>_shadow/<view>/<move>_NN_<sun>.png (150 px a metre; art_3d/quad_shadow.py). Each is trimmed and shelf-packed.
<name>.json: per view and move, every frame's [page, x, y, w, h, offset x, offset y] from the floor point under the animal,
the same for the shadows per sun side, and each move's frame times, length and ground speed.
"""
import sys, os, json, glob, math
from PIL import Image, ImageFilter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pages

args = [a for a in sys.argv[1:] if not a.startswith('--')]
scale = next((float(a.split('=')[1]) for a in sys.argv if a.startswith('--scale=')), 0.7)
ppm = next((float(a.split('=')[1]) for a in sys.argv if a.startswith('--ppm=')), 300)       # pixels a metre the frames were rendered at (the mammoth: 150)
aim = next((float(a.split('=')[1]) for a in sys.argv if a.startswith('--aim=')), 0.3)     # how high the camera looked: 0.3 m for animals, 0.6 for yetis
src, who, dst = args
os.makedirs(dst, exist_ok=True)
INK = (24, 32, 58)
FLOOR = aim * math.cos(math.radians(30))                  # metres from the frame's middle down to the floor point
SH = next((float(a.split('=')[1]) for a in sys.argv if a.startswith('--shadow=')), 0.4)      # shadows are flat shapes: 60 px a metre is plenty (the mammoth: 30, the shader makes the edge hard again)


ORDER = [g.split('+') for g in next((a.split('=')[1] for a in sys.argv if a.startswith('--order=')), '').split(',') if g]      # --order=rise+roar+idle,walk+run,blow+back : what has to be there first (BeastView.begun)
FIRST = {}                                                # how many pages the first of these groups fills


def outlined(im, k=0.6):
    a = im.split()[3]
    grow = a.filter(ImageFilter.MaxFilter(3)).point(lambda v: int(255 * k) if v > 40 else 0)
    base = Image.new('RGBA', im.size, (0, 0, 0, 0))
    base.paste(Image.new('RGBA', im.size, INK + (255,)), (0, 0), grow)
    base.alpha_composite(im)
    return base


def cut(im, ppm, k):
    b = im.getbbox() or (0, 0, 2, 2)
    b = (max(b[0] - 2, 0), max(b[1] - 2, 0), min(b[2] + 2, im.width), min(b[3] + 2, im.height))
    c = im.crop(b)
    c = c.convert('RGBa').resize((max(1, round(c.width * k)), max(1, round(c.height * k))), Image.LANCZOS).convert('RGBA')
    return c, ((b[0] - im.width / 2) * k, (b[1] - im.height / 2 - FLOOR * ppm) * k)


def group(it):
    """Which of --order's groups this drawing's move belongs to (the last one: all the others)."""
    m = it['k'][-2]
    return next((g for g, names in enumerate(ORDER) if any(m == n or m.startswith(n + '_') for n in names)), len(ORDER))


def pack(items, stem):
    """Small pages (pages.py): the browser unpacks a sheet in one go, and a big one stops the game. With --order every group of moves has pages of its own, in that order."""
    sizes, files, total = [], [], 0
    FIRST[stem] = 0
    for g in range(len(ORDER) + 1):
        mine = [it for it in items if group(it) == g]
        at, more = pages.place([it['img'].size for it in mine]) if mine else ([], [])
        for it, a in zip(mine, at):
            it['at'] = (a[0] + len(sizes), a[1], a[2])
        sizes += more
        if g == 0:
            FIRST[stem] = len(sizes)
    for n, size in enumerate(sizes):
        sheet = Image.new('RGBA', size, (0, 0, 0, 0))
        for it in items:
            if it['at'][0] == n:
                sheet.paste(it['img'], it['at'][1:])
        name = '%s_%d.png' % (stem, n)
        sheet.save(os.path.join(dst, name), optimize=True)
        files.append(name)
        total += os.path.getsize(os.path.join(dst, name))
    print(stem, len(sizes), 'pages', round(total / 1e6, 2), 'MB, in memory', round(sum(w * h for w, h in sizes) / 1e6 * 1.33, 1), 'MB')
    return files


def table(items):
    out = {}
    for it in items:
        node = out
        for k in it['k'][:-1]:
            node = node.setdefault(k, {})
        pg, px, py = it['at']
        node[it['k'][-1]] = [pg, px, py, it['img'].width, it['img'].height, round(it['off'][0], 2), round(it['off'][1], 2)]

    def lists(n):
        return [n[i] for i in range(len(n))] if all(isinstance(k, int) for k in n) else {k: lists(v) for k, v in n.items()}
    return lists(out)


metas = {os.path.basename(p)[:-5]: json.load(open(p)) for p in glob.glob(os.path.join(src, who, '*.json'))}


def job(t):
    """One drawing of the body, or one of its shadows, trimmed and scaled."""
    kind, move, view, i, sun, n = t                                          # i: the picture, n: which drawing it is in the game (thin.py leaves some out)
    if kind == 'body':
        im, off = cut(outlined(Image.open(os.path.join(src, who, view, '%s_%02d.png' % (move, i))).convert('RGBA')), ppm, scale)
        if metas[move].get('lift'):                                             # drawn near the ground, but he is up in the air there (astra_moves.py)
            off = (off[0], off[1] - round(metas[move]['lift'][i] * ppm * scale * 0.866))
        return kind, dict(k=(view, move, n), img=im, off=off)
    im, off = cut(Image.open(os.path.join(src, who + '_shadow', view, '%s_%02d_%s.png' % (move, i, sun))).convert('RGBA'), 150, SH)
    return kind, dict(k=(sun, view, move, n), img=im, off=off)


if __name__ == '__main__':
    from multiprocessing import Pool
    jobs = []
    for move, m in metas.items():
        for view in m['views']:
            for n, i in enumerate(m.get('keep', range(m['frames']))):
                jobs += [('body', move, view, i, '', n)] + [('shade', move, view, i, s, n) for s in ('r', 'l')]
    body, shade = [], []
    with Pool(12) as pool:
        for kind, it in pool.imap(job, jobs, chunksize=24):
            (body if kind == 'body' else shade).append(it)
    for old in glob.glob(os.path.join(dst, who + '_*.png')):
        os.remove(old)
    sheets, ssheets = pack(body, who), pack(shade, who + '_shadow')
    for left in glob.glob(os.path.join(dst, who + '_*.png.import')):      # pages there are no more
        if not os.path.exists(left[:-7]):
            os.remove(left)
    for m in metas.values():                                                 # what stays keeps its own moment
        for k in ('at', 'path', 'lift', 'source'):
            if m.get('keep') and m.get(k):
                m[k] = [m[k][i] for i in m['keep']]
        m['frames'] = len(m.get('keep', range(m['frames'])))
    json.dump(dict(px_per_m=ppm * scale, shadow_px_per_m=150 * SH, pages=sheets, shadow_pages=ssheets, **(dict(first=[FIRST[who], FIRST[who + '_shadow']]) if ORDER else {}), regions=table(body), shadows=table(shade),
                   anims={a: dict(seconds=m['seconds'], loop=m['loop'], stride_mps=m['stride_mps'], frames=m['frames'], at=m['at'],
                                  **{k: m[k] for k in ('path', 'strike', 'travel', 'lift', 'stamps', 'roars', 'source', 'stands') if m.get(k)}) for a, m in metas.items()}),
              open(os.path.join(dst, who + '.json'), 'w'))
    print('packed', len(body), 'frames,', len(shade), 'shadows')
