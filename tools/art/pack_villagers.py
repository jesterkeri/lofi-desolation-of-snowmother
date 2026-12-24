"""Pack the villagers' rendered frames (art_3d/cast/frames/<who>/<view>/<anim>_NN.png) into one atlas per character.

  python tools/art/pack_villagers.py <frames folder> art/characters/villagers [--scale=0.65] [who ...]

Each frame is scaled, trimmed to its own outline and shelf-packed; <who>.json keeps, per view and animation, every
frame's [page, x, y, w, h, offset x, offset y] (offset from the point between the feet) plus lengths and the walk's
ground speed. The renders are 480 px over 1.6 m; 0.65 keeps 195 px a metre, still above what a 1080p screen shows
of them in the village's wide view, for 28% less memory than full size.
"""
import sys, os, json, glob
from PIL import Image, ImageFilter
import pages as small_pages

args = [a for a in sys.argv[1:] if not a.startswith('--')]
scale = next((float(a.split('=')[1]) for a in sys.argv if a.startswith("--scale=")), 0.65)
src, dst, only = args[0], args[1], args[2:]
os.makedirs(dst, exist_ok=True)
PX, SPAN = 480, 1.6
AX, AY = 240.0, 240.0 + 0.5 * 0.8660254 * PX / SPAN      # the floor point under the hips in the raw frame
INK = (24, 32, 58)
OUTLINE = {'child': 0.3, 'toddler': 0.35, 'lanky': 0.45}  # Lofi's frames get a 1 px outline when packed; lighter on the small ones


def outlined(im, k):
    a = im.split()[3]
    grow = a.filter(ImageFilter.MaxFilter(3)).point(lambda v: int(255 * k) if v > 40 else 0)
    base = Image.new('RGBA', im.size, (0, 0, 0, 0)); base.paste(Image.new('RGBA', im.size, INK + (255,)), (0, 0), grow)
    base.alpha_composite(im)
    return base


for who in sorted(os.listdir(src)):
    folder = os.path.join(src, who)
    if not os.path.isdir(folder) or (only and who not in only):
        continue
    metas = {os.path.basename(p)[:-5]: json.load(open(p)) for p in glob.glob(os.path.join(folder, '*.json'))}
    if not metas:
        continue
    items = []
    for anim, m in metas.items():
        for view in m['views']:
            for i in range(m['frames']):
                im = Image.open(os.path.join(folder, view, '%s_%02d.png' % (anim, i))).convert('RGBA')
                im = outlined(im, OUTLINE.get(who, 0.6))
                b = im.getbbox(); b = (max(b[0] - 2, 0), max(b[1] - 2, 0), min(b[2] + 2, PX), min(b[3] + 2, PX))
                c = im.crop(b); w, h = max(1, round(c.width * scale)), max(1, round(c.height * scale))
                items.append(dict(k=(view, anim, i), img=c.resize((w, h), Image.LANCZOS), off=((b[0] - AX) * scale, (b[1] - AY) * scale)))
    at, sizes = small_pages.place([it['img'].size for it in items])          # (small ones: pages.py says why)
    for it, spot in zip(items, at): it['at'] = spot
    for old in glob.glob(os.path.join(dst, who + '_*.png')):
        os.remove(old)
    files = []
    for n, size in enumerate(sizes):
        sheet = Image.new('RGBA', size, (0, 0, 0, 0))
        for it in items:
            if it['at'][0] == n: sheet.paste(it['img'], it['at'][1:])
        name = '%s_%d.png' % (who, n); sheet.save(os.path.join(dst, name), optimize=True); files.append(name)
        print(who, 'page', n, sheet.size, round(os.path.getsize(os.path.join(dst, name)) / 1e6, 2), 'MB')
    regions = {}
    for it in items:
        view, anim, i = it['k']; pg, px, py = it['at']
        regions.setdefault(view, {}).setdefault(anim, [None] * metas[anim]['frames'])[i] = [pg, px, py, it['img'].width, it['img'].height, round(it['off'][0], 2), round(it['off'][1], 2)]
    out = dict(px_per_m=PX / SPAN * scale, pages=files, regions=regions,
               anims={a: dict(seconds=m['seconds'], stride_mps=m['stride_mps'], frames=m['frames']) for a, m in metas.items()})
    json.dump(out, open(os.path.join(dst, who + '.json'), 'w'))
