"""Pack the 3D Lofi's rendered frames into sprite sheets per view, plus lofi3d.json.

Usage: python tools/art/pack_lofi3d.py <sprites_raw16 folder> art/characters/lofi3d

The raw frames come from the Blender routine `sprite16.py` (text block in lofi_tripo.blend): 9 views,
320 px, transparent, plus meta.json (views, anchors, foot heights per frame).

Per view:
  lofi3d_<view>.png        idle / run / sprint: a grid sheet, every frame cropped to the union of all of
                           them (he stays upright, so little is wasted), 8 across
  lofi3d_atk_<view>_N.png  (and _ends_ = recoveries, guard, sheathe; _side_; _roll_) the combo moves atk_1..atk_5, rendered 520 px wide (the great katana reaches
                           far): an ATLAS, each frame trimmed to its own outline and shelf-packed, with
                           its position relative to his feet stored as an offset (saves most of the space)
Every frame gets a 1 px navy outline. Foot contacts are found from the foot heights, so footstep dust lines
up with the art.
"""
import sys, os, json, glob
from PIL import Image, ImageFilter, ImageChops
import pages as small_pages
args = [a for a in sys.argv[1:] if not a.startswith('--')]
src, dst = args
# How big the frames are stored: 0.75 = 225 px a metre. The camera sits back (zoom 0.62), so on a 1080p screen he covers
# 173 px a metre and on a 2560 x 1600 one about 230; the renders have 300 (23 Dec: the download was 276 MB).
SC = next((float(a.split('=')[1]) for a in sys.argv if a.startswith('--scale=')), 0.75)
os.makedirs(dst, exist_ok=True)
meta = json.load(open(os.path.join(src, 'meta.json')))
RAW = int(meta.get('base_px', 320))    # body frame size the raw renders use (480 for the 1.5x renders)
BASE = int(round(RAW * SC))
for vm_ in meta['views'].values():
    vm_['anchor'] = [vm_['anchor'][0] * SC, vm_['anchor'][1] * SC]
for an_ in meta['anims'].values():
    if an_.get('frame_px'):
        an_['frame_px'] = int(round(an_['frame_px'] * SC))
GROUPS = {'body': ['idle', 'run', 'sprint', 'run_start', 'run_stop', 'run_turn'], 'side': ['strafe_l', 'strafe_r', 'run_back'], 'atk': ['atk_1', 'atk_2', 'atk_3', 'atk_4', 'atk_5'],
          'ends': ['atk_rec1', 'atk_rec2', 'atk_rec3', 'atk_rec4', 'atk_rec5', 'atk_guard', 'atk_sheathe'], 'roll': ['roll'], 'vine': ['atk_vine']}   # each group is its own file on the web (LateArt): the strikes come first
SHEET = {'body': 'lofi3d_%s.png', 'atk': 'lofi3d_atk_%s.png'}
INK = (24, 32, 58, 255); PAD = 3; COLS = 8


SLASH_INK = 0.0  # no outline on the swing arcs; Lofi keeps his


def outlined(im, trail=None):
    """1 px navy outline around the frame. With trail (the swing arc rendered alone), the outline that only
    touches the arc is drawn at SLASH_INK opacity, and Lofi's own outline stays full."""
    a = im.split()[3]; grow = a.filter(ImageFilter.MaxFilter(3)).point(lambda v: 255 if v > 40 else 0)
    if trail is not None:
        t = trail.split()[3].point(lambda v: 255 if v > 40 else 0)
        body = ImageChops.subtract(a.point(lambda v: 255 if v > 40 else 0), t)
        near_body = body.filter(ImageFilter.MaxFilter(3))
        soft = grow.point(lambda v: int(v * SLASH_INK))
        grow = ImageChops.lighter(ImageChops.multiply(grow, near_body), soft)
    base = Image.new('RGBA', im.size, (0, 0, 0, 0)); base.paste(Image.new('RGBA', im.size, INK), (0, 0), grow); base.alpha_composite(im); return base


def frame(view, nm, i):
    """One rendered frame with its outline drawn at full size (so the line stays as thin as approved), then stored smaller."""
    tp = os.path.join(src, view, '%s_%02d_trail.png' % (nm, i))
    trail = Image.open(tp).convert('RGBA') if os.path.exists(tp) else None
    im = outlined(Image.open(os.path.join(src, view, '%s_%02d.png' % (nm, i))).convert('RGBA'), trail)
    if SC == 1.0:
        return im
    return im.convert('RGBa').resize((round(im.width * SC), round(im.height * SC)), Image.LANCZOS).convert('RGBA')


def contacts_of(a, n):
    feet = [a['feet'][str(i)] for i in range(n)]; out = []
    for fi, foot in enumerate(('left', 'right')):
        zs = [f[fi] for f in feet]; lo = min(zs)
        for i in range(n):
            if zs[i] <= lo + 0.008 and zs[i - 1] > lo + 0.008: out.append([i, foot])
    # a foot that dips twice in one round of a run touched the ground only once: keep the touch that is furthest from the other foot's
    # (23 Dec: the sprint had left, right, right and sounded like a gallop)
    for foot, other in (('left', 'right'), ('right', 'left')):
        mine, theirs = [c for c in out if c[1] == foot], [c for c in out if c[1] == other]
        if len(mine) > 1 and len(theirs) == 1:
            best = max(mine, key=lambda c: min(abs(c[0] - theirs[0][0]), n - abs(c[0] - theirs[0][0]))); out = [c for c in out if c[1] == other or c is best]
    return sorted(out)



def pack_atlas(view, vm, names, stem='atk'):
    """Trim every frame to its outline and put them on small pages (pages.py); returns pages and per-frame regions."""
    items = []
    for nm in names:
        a = meta['anims'][nm]; px = BASE if stem in ('side', 'roll') else a.get('frame_px') or int(round(BASE * 520 / 320)); grow = (px - BASE) / 2.0   # attack frames are 520/320 of the body size
        ax, ay = vm['anchor'][0] + grow, vm['anchor'][1] + grow
        for i in range(a['frames']):
            im = frame(view, nm, i)
            b = im.getbbox() or (0, 0, 1, 1)
            b = (max(b[0] - 1, 0), max(b[1] - 1, 0), min(b[2] + 1, px), min(b[3] + 1, px))
            items.append(dict(anim=nm, i=i, img=im.crop(b), off=(round(b[0] - ax, 2), round(b[1] - ay, 2))))
    at, sizes = small_pages.place([it['img'].size for it in items])
    for it, spot in zip(items, at): it['at'] = spot
    files = []
    for pi, size in enumerate(sizes):
        sheet = Image.new('RGBA', size, (0, 0, 0, 0))
        for it in items:
            if it['at'][0] == pi: sheet.alpha_composite(it['img'], it['at'][1:])
        name = 'lofi3d_%s_%s_%d.png' % (stem, view, pi)
        sheet.save(os.path.join(dst, name), optimize=True); files.append(name)
        print(view, stem, 'atlas page', pi, sheet.size, round(os.path.getsize(os.path.join(dst, name)) / 1e6, 2), 'MB')
    regions = {}
    for it in items:
        pg, x, y = it['at']; w, h = it['img'].size
        regions.setdefault(it['anim'], [None] * meta['anims'][it['anim']]['frames'])[it['i']] = [pg, x, y, w, h, it['off'][0], it['off'][1]]
    return dict(mode='atlas', pages=files, regions=regions)


out = {'columns': COLS, 'anims': {}, 'views': {}, 'groups': {}, 'base_px': BASE}
for group, names in GROUPS.items():
    names = [nm for nm in names if nm in meta['anims']]
    GROUPS[group] = names
    start = 0
    for name in names:
        a = meta['anims'][name]; n = a['frames']
        cont = contacts_of(a, n) if group in ('body', 'side') else []
        out['anims'][name] = dict(group=group, start=start, frames=n, seconds=a['seconds'], contacts=cont, stride_mps=a.get('stride_mps', 0.0))
        if a.get('loop'):
            out['anims'][name]['loop'] = True          # the guard loops
        for k in ('strike', 'free'):
            if k in a:
                out['anims'][name][k] = a[k]           # the vine attack: when his sword goes into the ground, when he can move again (seconds)
        if a.get('travel'):
            out['anims'][name]['travel'] = a['travel']   # metres forward per frame (transitions are rendered in place)
            out['anims'][name]['handover'] = a.get('handover', 0.0)   # where the run loop picks up after it (0..1)
        start += n
    out['groups'][group] = dict(frames=start, rows=(start + COLS - 1) // COLS)
out['rows'] = out['groups']['body']['rows']   # the body sheet, read by older code
# 32 round him while he stands, runs and sprints: eight views between the
# nine, rendered with render_all.py --views=fine. The three moves come first in the body group, so their frame numbers match.
FINE = ('d11', 'd34', 'd56', 'd79', 'u11', 'u34', 'u56', 'u79')
TURNS_IN = [nm for nm in ('idle', 'run', 'sprint') if nm in meta['anims']]
if all(os.path.exists(os.path.join(src, v, '%s_%02d.png' % (nm, meta['anims'][nm]['frames'] - 1))) for v in FINE for nm in TURNS_IN):
    for v in FINE:
        meta['views'][v] = dict(anchor=meta['views']['e']['anchor'], only=TURNS_IN)

def do_view(view):
    """All of one view's sheets (each view is its own job, so they run side by side)."""
    vm = meta['views'][view]
    out['views'][view] = {}
    for group, names in GROUPS.items():
        if 'only' in vm:
            names = [nm for nm in names if nm in vm['only']]
        if not names:
            continue
        if group != 'body':
            out['views'][view].setdefault('groups', {})[group] = pack_atlas(view, vm, names, group)
            continue
        frames = [frame(view, nm, i) for nm in names for i in range(meta['anims'][nm]['frames'])]
        box = None
        for im in frames:
            b = im.getbbox()
            if b: box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
        x0, y0 = max(box[0] - PAD, 0), max(box[1] - PAD, 0); x1, y1 = min(box[2] + PAD, BASE), min(box[3] + PAD, BASE)
        fw, fh = x1 - x0, y1 - y0
        rows = (len(frames) + COLS - 1) // COLS
        sheet = Image.new('RGBA', (COLS * fw, rows * fh), (0, 0, 0, 0))
        for k, im in enumerate(frames):
            sheet.alpha_composite(im.crop((x0, y0, x1, y1)), ((k % COLS) * fw, (k // COLS) * fh))
        name = SHEET[group] % view
        p = os.path.join(dst, name); sheet.save(p, optimize=True)
        ax, ay = vm['anchor']
        entry = dict(sheet=name, frame=[fw, fh], anchor=[round(ax - x0, 2), round(ay - y0, 2)], rows=rows)
        if group == 'body':
            out['views'][view].update(entry)        # top level: the body sheet, as before
            if 'only' in vm:
                out['views'][view]['only'] = vm['only']
        out['views'][view].setdefault('groups', {})[group] = entry
        print(view, group, 'frame', fw, 'x', fh, 'sheet', sheet.size, round(os.path.getsize(p) / 1e6, 2), 'MB')
    return view, out['views'][view]


def add_group(group):
    """python pack_lofi3d.py <drawings> <sheets> --add=vine : one more group beside what is there; nothing else is packed again."""
    from multiprocessing import Pool
    p = os.path.join(dst, 'lofi3d.json'); have = json.load(open(p))
    for nm in GROUPS[group]:
        have['anims'][nm] = out['anims'][nm]
    have['groups'][group] = out['groups'][group]
    for old in glob.glob(os.path.join(dst, 'lofi3d_%s_*.png' % group)):
        os.remove(old)
    views = [v for v in meta['views'] if 'only' not in meta['views'][v]]
    with Pool(min(9, len(views))) as pool:
        for v, entry in zip(views, pool.starmap(pack_atlas, [(v, meta['views'][v], GROUPS[group], group) for v in views])):
            have['views'][v]['groups'][group] = entry
    json.dump(have, open(p, 'w'), indent=1); print(group, 'added:', {nm: out['anims'][nm] for nm in GROUPS[group]})


if __name__ == '__main__':
    from multiprocessing import Pool
    if any(x.startswith('--add=') for x in sys.argv):
        add_group([x for x in sys.argv if x.startswith('--add=')][0][6:]); sys.exit()
    for old in glob.glob(os.path.join(dst, 'lofi3d_*.png')):
        os.remove(old)
    with Pool(min(12, len(meta['views']))) as pool:
        for view, entry in pool.imap(do_view, list(meta['views'])):
            out['views'][view] = entry
    json.dump(out, open(os.path.join(dst, 'lofi3d.json'), 'w'), indent=1)
    print(json.dumps(out['anims']))
