"""Village B: ChatGPT's paint-over of the grey-box becomes the village.

Hades method: the painting IS the room. The whole painting is the ground layer; the few props Lofi can walk BEHIND
(the big hut, the drying rack, the log pile) are cut out of the same painting as Y-sorted sprites, so they draw over
him only when he is behind them. Everything else he can never get behind (tree, cave hut, pines, lean-to, boulders,
cliffs, glacier) stays painted in the ground and just gets collision.

Inputs (painting px, 1536 x 1024):
 painting art_reference/world/village_paintover_v1b_stairs_right.webp (or the Grok-inked version)
 ground art_reference/world/village_paintover_v1b_ground.webp (same scene, props removed: finds prop edges)
Outputs (game px = painting px x SCALE):
 art/world/village_b/ground.png, <prop>.png
 data/levels/village_b.json walkable outline, holes, props (sprite position, sort line, footprint), spawn

 python tools/art/cut_village_b.py [--painting <path>] [--upscaled <path to a 2x/4x upscale of the painting>]
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

GAME = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
REF = r'../art_sources\art_reference\world'
SCALE = 2.0

# ---- the level, in painting px (traced on grids of the painting, 8 Dec) -------------------------------------------
# One walkable outline, clockwise: the arena (lower snow floor), the stairs, the camp ledge in front of the hut, the
# strip behind the hut, the bridge and a small landing across the river. Ledge faces, the gorge, slopes are outside.
WALK = [
    (140, 1000), (120, 960), (150, 905), (190, 860),                    # arena, left edge (lower-left rocks)
    (205, 852), (260, 864), (300, 858), (330, 842), (410, 840), (450, 834),   # in front of the lean-to
    (600, 836), (760, 824), (830, 808),                                 # foot of the camp ledge face
    (925, 885),                                                          # down the stairs' left side wall
    (833, 712),                                                          # up the stairs' left edge to the top
    (783, 742), (600, 748), (450, 740), (425, 725), (400, 690),          # the camp ledge's front lip, leftwards
    # along the hut's front wall base
    (392, 648), (450, 662), (560, 670), (690, 668), (725, 658), (790, 656), (835, 652), (846, 640),
    (850, 605), (800, 560), (700, 546), (640, 540),                      # round the hut's right end and back
    (640, 515), (652, 470), (700, 456), (790, 462),                      # strip behind the hut, under the pines
    (795, 496), (852, 496), (872, 470), (910, 490), (980, 490),          # round the two boulders by the glacier
    (942, 505), (1108, 437),                                             # the bridge, far edge
    (1135, 422), (1180, 420), (1190, 445), (1170, 468), (1145, 468),     # the landing across the river
    (1140, 472), (940, 550),                                             # the bridge, near edge
    # the way to the bridge runs up between the hut and the rack; behind the
    # rack's right half and right of it is a slope down to the river, so the camp stops there
    (962, 562), (968, 648), (1000, 662), (1036, 664), (1040, 682), (1050, 696), (1018, 714),
    (960, 716), (1000, 772),                                             # down the stairs' right edge
    (1050, 772), (1110, 765), (1140, 775),                               # foot of the camp's corner rock
    'BANK',                                                              # the river's left bank: traced from the water
]
# Extra walls inside the outline: the rest of the stairs' right side, so the stairs are only entered at the top and
# the bottom
WALLS = [[(1000, 772), (1062, 868)]]
HOLES = {                                                                # obstacles inside the walkable area
    # the fire ring's stones only, so there is a lane round it on every side (playtest: "when i try passing the
    # fireplace, i cant")
    'fire_pit': [(722, 704), (735, 693), (766, 686), (797, 693), (810, 704), (797, 716), (766, 722), (735, 716)],
    'log_pile': [(845, 692), (848, 668), (868, 658), (950, 656), (980, 672), (975, 692)],   # its footprint on the ground
    # the drying rack is solid along its whole base, under the hides (playtest: "i pass through the cloth hanger")
    'rack': [(870, 652), (905, 652), (1000, 664), (1032, 666), (1032, 680), (985, 682), (905, 668), (870, 666)],
}
# Props Lofi can walk behind: sprite region (polygon), the sort line (feet higher than this = behind it)
PROPS = {
    # hut: traced tight on its roofline and tusk (8 Dec, 2x zoom grid); the region IS the mask (roof snow included)
    'hut': {'poly': [(378, 640), (380, 600), (405, 550), (435, 515), (460, 490), (490, 472), (525, 462), (560, 457),
                     (595, 455), (630, 455), (660, 459), (684, 463), (695, 462), (710, 446), (735, 436), (760, 433),
                     (757, 445), (731, 452), (716, 463), (720, 467), (750, 475), (780, 494), (810, 524), (835, 554),
                     (850, 580), (858, 606), (852, 625), (846, 640), (835, 652), (790, 656), (725, 658), (690, 668),
                     (560, 670), (450, 662), (392, 648)], 'sort_y': 668, 'mode': 'region',
            # cut into 24 px strips, each sorted by where that part of the hut meets the ground, so Lofi beside its
            # curved right end is in front of it while behind its middle he is hidden (8 Dec)
            'slices': 24, 'base': [(378, 640), (392, 648), (450, 662), (560, 670), (690, 668), (725, 658), (790, 656),
                                   (835, 652), (846, 640), (852, 625), (858, 606)]},
    # rack and log pile: inside a snug region, only wood / hide / dark pixels (the snow between posts stays ground)
    'rack': {'poly': [(862, 536), (1026, 556), (1030, 580), (1038, 668), (982, 678), (990, 640), (905, 645),
                      (902, 615), (860, 620)], 'sort_y': 664, 'mode': 'colour'},
    'log_pile': {'poly': [(814, 606), (890, 598), (962, 616), (984, 666), (980, 698), (816, 700)], 'sort_y': 688,
                 'mode': 'colour'},
    # the fire ring: drawn over Lofi's feet when he stands behind it
    'fire_ring': {'poly': [(710, 703), (722, 688), (745, 680), (766, 678), (790, 680), (812, 688), (824, 703), (812, 718),
                           (790, 727), (766, 729), (745, 727), (722, 718)], 'sort_y': 703, 'mode': 'region'},
}
SPAWN = (600, 925)
EXIT = (1165, 440)                                                       # the far landing: the way to Level 1 later

# ---- life on top of the still painting --------
FALL_BOX = (1185, 690, 1290, 765)                                        # the waterfall step (painting px)
FLOW = (0.6, 0.8)                                                        # the river runs down-right on screen
FALL_DIR = (0.45, 0.89)
FIRE = (768, 704)                                                        # the painted flame's foot (sorts just after the ring)
DOOR = (726, 655)                                                        # the lit doorway
BANNER_BOX = (568, 586, 639, 696)                                        # the banner's cloth
RACK_HIDES = (902, 992, 552, 566)                                        # hides hang below the bar: x0, x1, bar y at x0, x1


# Things that sway in the village wind (scripts/fx/sway.gdshader + wind.gdshaderinc). Trees cut by difference from the empty ground (it has no trees),
# cloth by colour. line_y = the hanging line (cloth) or the trunk anchor (trees), painting px at the region's left and right ends. amp is in game px at
# wind 1. The small pines on the left stay still.
SWAY = {
    'tree_big': {'poly': [(0, 15), (565, 15), (565, 335), (300, 335), (215, 420), (110, 420), (0, 340)], 'mode': 'diff',
                 'line_y': (385, 385), 'top_y': 40, 'x_range': (0, 1), 'amp_px': 5.0, 'grow_up': True, 'lag': 0.5,
                 'flutter': 0.0, 'layer': 'ground'},
    'pines_back': {'poly': [(600, 220), (790, 220), (790, 428), (700, 428), (700, 456), (600, 456)], 'mode': 'diff', 'line_y': (446, 446),
                   'top_y': 228, 'x_range': (0, 1), 'amp_px': 4.0, 'grow_up': True, 'lag': 0.35, 'flutter': 0.0,
                   'layer': 'ground'},
    'pines_far': {'poly': [(1200, 405), (1462, 405), (1462, 632), (1200, 632)], 'mode': 'diff', 'line_y': (612, 612),
                  'top_y': 415, 'x_range': (0, 1), 'amp_px': 4.0, 'grow_up': True, 'lag': 0.3, 'flutter': 0.0,
                  'layer': 'world', 'sort_y': 600},
    'leanto_eave': {'poly': [(180, 648), (452, 648), (452, 705), (350, 745), (250, 778), (180, 778)], 'mode': 'colour', 'line_y': (676, 660),
                    'top_y': 772, 'x_range': (0.0, 0.8), 'amp_px': 3.0, 'grow_up': False, 'lag': 0.0, 'flutter': 0.8,
                    'layer': 'ground'},
}


def sway_mask(P, G, poly, mode):
    region = Image.new('L', (P.shape[1], P.shape[0]), 0)
    ImageDraw.Draw(region).polygon(poly, fill=255)
    reg = np.asarray(region) > 0
    Pf = P.astype(np.int32)
    if mode == 'diff':
        diff = np.abs(Pf - G.astype(np.int32)).max(axis=2)
        m = (diff > 42) & reg
        im = Image.fromarray((m * 255).astype(np.uint8))
        im = im.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(3))
    else:
        warm = (Pf[..., 0] - Pf[..., 2]) > 6
        im = Image.fromarray(((warm & reg) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    filled = _fill_holes(np.asarray(im) > 127)
    return Image.fromarray((filled * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))


def water_mask(P):
    """The river's own pixels: deep teal-blue (sampled 8 Dec: b-r 43..88, value 69..125), plus the white foam of the
    waterfall step. Snow is too bright, slate too grey, pines too green to pass."""
    r, g, b = P[..., 0].astype(int), P[..., 1].astype(int), P[..., 2].astype(int)
    v = P.max(axis=2).astype(int)
    reg = np.zeros(v.shape, bool); reg[420:1000, 1000:P.shape[1]] = True
    reg[380:600, 1440:] = False                                          # blue snow in the far-right slopes' shade
    water = (b - r >= 40) & (v <= 145) & (g - r >= 18)
    fb = np.zeros_like(reg); x0, y0, x1, y1 = FALL_BOX; fb[y0:y1, x0:x1] = True
    m = (water | ((v > 150) & fb)) & reg
    im = Image.fromarray((m * 255).astype(np.uint8))
    im = im.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3))
    return im.filter(ImageFilter.GaussianBlur(1.2))


def noise_tile(n=256, seed=3):
    """A tileable smooth noise (sum of a few random sine waves per axis pair), 0..255."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:n, 0:n] / n
    acc = np.zeros((n, n))
    for _ in range(14):
        kx, ky = rng.integers(1, 7, 2) * rng.choice([-1, 1], 2)
        acc += np.sin(2 * np.pi * (kx * x + ky * y) + rng.uniform(0, 2 * np.pi)) / (abs(kx) + abs(ky))
    acc = (acc - acc.min()) / (acc.max() - acc.min())
    return Image.fromarray((acc * 255).astype(np.uint8))


def glow_tex(n=256):
    y, x = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
    d = np.sqrt(x * x + y * y)
    a = np.clip(1 - d, 0, 1) ** 2.2
    img = np.zeros((n, n, 4), np.uint8); img[..., :3] = 255; img[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(img, 'RGBA')


def prop_mask(paint, ground, poly, mode='colour'):
    """The prop's own pixels. mode 'region': the traced region itself (hut: its roof snow belongs to it). mode
    'colour': inside the region, only pixels that aren't snow-coloured (wood, hide, bone, deep shade); cleaned, holes
    filled. Edges softened by a pixel either way."""
    region = Image.new('L', (paint.shape[1], paint.shape[0]), 0)
    ImageDraw.Draw(region).polygon(poly, fill=255)
    if mode == 'region':
        return region.filter(ImageFilter.GaussianBlur(0.7))
    P = paint.astype(np.float32)
    r, g, b = P[..., 0], P[..., 1], P[..., 2]
    warm = (r - b) > 6                                                   # hide, wood, bone, firelight
    dark = P.max(axis=2) < 70
    m = (warm | dark) & (np.asarray(region) > 0)
    im = Image.fromarray((m * 255).astype(np.uint8))
    im = im.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))   # close hairline gaps
    filled = _fill_holes(np.asarray(im) > 127)
    return Image.fromarray((filled * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))


def _fill_holes(a):
    h, w = a.shape
    outside = np.zeros_like(a)
    stack = [(0, x) for x in range(w)] + [(h - 1, x) for x in range(w)] + [(y, 0) for y in range(h)] + [(y, w - 1) for y in range(h)]
    while stack:
        y, x = stack.pop()
        if outside[y, x] or a[y, x]:
            continue
        outside[y, x] = True
        if y > 0: stack.append((y - 1, x))
        if y < h - 1: stack.append((y + 1, x))
        if x > 0: stack.append((y, x - 1))
        if x < w - 1: stack.append((y, x + 1))
    return ~outside


def main():
    args = sys.argv[1:]
    painting = os.path.join(REF, 'village_paintover_v1b_stairs_right.webp')
    upscaled = None
    if '--painting' in args: painting = args[args.index('--painting') + 1]
    if '--upscaled' in args: upscaled = args[args.index('--upscaled') + 1]
    paint = Image.open(painting).convert('RGB')
    ground = Image.open(os.path.join(REF, 'village_paintover_v1b_ground.webp')).convert('RGB')
    W, H = paint.size
    GW, GH = int(W * SCALE), int(H * SCALE)
    big = Image.open(upscaled).convert('RGB').resize((GW, GH), Image.LANCZOS) if upscaled else paint.resize((GW, GH), Image.LANCZOS)
    out_dir = os.path.join(GAME, 'art', 'world', 'village_b'); os.makedirs(out_dir, exist_ok=True)
    big.save(os.path.join(out_dir, 'ground.png'))
    P = np.asarray(paint); G = np.asarray(ground)
    # the river's left bank, traced from the water itself: stop a few px short of the water's edge (playtest: "when i
    # go close to the water, i am supposed to reach the edge")
    wraw = np.asarray(water_mask(P)) > 100
    bank = []
    for y in range(780, 1001, 12):
        xs_ = np.nonzero(wraw[y, 1100:])[0]
        if len(xs_):
            bank.append((int(1100 + xs_[0] - 7), y))
    walk = []
    for q in WALK:
        walk += bank if q == 'BANK' else [q]
    if bank and bank[-1][1] < 1000:
        walk.append((bank[-1][0], 1000))
    props = []
    for f in os.listdir(out_dir):                                         # old slices
        if f.startswith('hut_') and f.endswith('.png'):
            os.remove(os.path.join(out_dir, f))
    for name, p in PROPS.items():
        m = prop_mask(P, G, p['poly'], p.get('mode', 'colour'))
        xs = [q[0] for q in p['poly']]; ys = [q[1] for q in p['poly']]
        x0, y0, x1, y1 = min(xs) - 4, min(ys) - 4, max(xs) + 4, max(ys) + 4
        mfull = m.resize((GW, GH), Image.LANCZOS)
        if 'slices' in p:
            base = p['base']
            def base_y(x):
                if x <= base[0][0]: return base[0][1]
                for (ax, ay), (bx, by) in zip(base, base[1:]):
                    if ax <= x <= bx: return ay + (by - ay) * (x - ax) / max(1, bx - ax)
                return base[-1][1]
            k = 0
            for sx in range(int(x0), int(x1), p['slices']):
                ex = min(int(x1), sx + p['slices'])
                box = (int(sx * SCALE), int(y0 * SCALE), int(ex * SCALE), int(y1 * SCALE))
                a_ = mfull.crop(box)
                if a_.getbbox() is None:
                    continue
                spr = big.crop(box).convert('RGBA'); spr.putalpha(a_)
                nm = '%s_%02d' % (name, k); k += 1
                spr.save(os.path.join(out_dir, nm + '.png'))
                props.append({'name': nm, 'texture': 'res://art/world/village_b/%s.png' % nm, 'top_left': [box[0], box[1]],
                              'sort_y': round(base_y((sx + ex) / 2.0) * SCALE, 1)})
            continue
        mbig = mfull.crop((int(x0 * SCALE), int(y0 * SCALE), int(x1 * SCALE), int(y1 * SCALE)))
        spr = big.crop((int(x0 * SCALE), int(y0 * SCALE), int(x1 * SCALE), int(y1 * SCALE))).convert('RGBA')
        spr.putalpha(mbig)
        spr.save(os.path.join(out_dir, name + '.png'))
        props.append({'name': name, 'texture': 'res://art/world/village_b/%s.png' % name,
                      'top_left': [int(x0 * SCALE), int(y0 * SCALE)], 'sort_y': p['sort_y'] * SCALE})
    sc = lambda pts: [[round(x * SCALE, 1), round(y * SCALE, 1)] for x, y in pts]
    fx_dir = os.path.join(out_dir, 'fx'); os.makedirs(fx_dir, exist_ok=True)
    wm = water_mask(P)
    bx = wm.point(lambda v: 255 if v > 20 else 0).getbbox()
    bx = (max(0, bx[0] - 6), max(0, bx[1] - 6), min(W, bx[2] + 6), min(H, bx[3] + 6))
    gbx = tuple(int(c * SCALE) for c in bx)
    big.crop(gbx).save(os.path.join(fx_dir, 'water_base.png'))
    wm.resize((GW, GH), Image.LANCZOS).crop(gbx).save(os.path.join(fx_dir, 'water_mask.png'))
    fall_uv = [(FALL_BOX[0] - bx[0]) / (bx[2] - bx[0]), (FALL_BOX[1] - bx[1]) / (bx[3] - bx[1]),
               (FALL_BOX[2] - bx[0]) / (bx[2] - bx[0]), (FALL_BOX[3] - bx[1]) / (bx[3] - bx[1])]
    noise_tile().save(os.path.join(GAME, 'art', 'fx', 'noise_tile.png'))
    glow_tex().save(os.path.join(GAME, 'art', 'fx', 'glow_soft.png'))
    # the banner's cloth, cut so it can sway (cream cloth and its cyan strokes; padded so the sway has room)
    bb = BANNER_BOX; pad = 6
    Pc = P[bb[1]:bb[3], bb[0]:bb[2]].astype(int)
    r_, g_, b_ = Pc[..., 0], Pc[..., 1], Pc[..., 2]
    cloth = ((r_ - b_) > 6) | (((b_ - r_) > 45) & ((g_ - r_) > 35))
    cm = Image.fromarray((cloth * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    cm = Image.fromarray((_fill_holes(np.asarray(cm) > 127) * 255).astype(np.uint8))
    full = Image.new('L', (W, H), 0); full.paste(cm, (bb[0], bb[1]))
    gb = (int((bb[0] - pad) * SCALE), int((bb[1] - pad) * SCALE), int((bb[2] + pad) * SCALE), int((bb[3] + pad) * SCALE))
    ban = big.crop(gb).convert('RGBA'); ban.putalpha(full.resize((GW, GH), Image.LANCZOS).crop(gb).filter(ImageFilter.GaussianBlur(0.8)))
    ban.save(os.path.join(fx_dir, 'banner.png'))
    sway = []
    for name, sp in SWAY.items():
        m = sway_mask(P, G, sp['poly'], sp['mode'])
        xs = [q[0] for q in sp['poly']]; ys = [q[1] for q in sp['poly']]
        x0, y0, x1, y1 = max(0, min(xs) - 4), max(0, min(ys) - 4), min(W, max(xs) + 4), min(H, max(ys) + 4)
        gb_ = (int(x0 * SCALE), int(y0 * SCALE), int(x1 * SCALE), int(y1 * SCALE))
        spr = big.crop(gb_).convert('RGBA'); spr.putalpha(m.resize((GW, GH), Image.LANCZOS).crop(gb_))
        spr.save(os.path.join(fx_dir, name + '.png'))
        hgt = float(y1 - y0); wid = float(x1 - x0)
        sway.append({'name': name, 'texture': 'res://art/world/village_b/fx/%s.png' % name, 'top_left': [gb_[0], gb_[1]],
                     'x_range': list(sp['x_range']), 'hang_y': [(sp['line_y'][0] - y0) / hgt, (sp['line_y'][1] - y0) / hgt],
                     'drop': abs(sp['line_y'][0] - sp['top_y']) / hgt, 'amp': sp['amp_px'] / (wid * SCALE),
                     'grow_up': sp['grow_up'], 'lag': sp['lag'], 'flutter': sp['flutter'], 'layer': sp['layer'],
                     'sort_y': sp.get('sort_y', 0) * SCALE})
    # where the snow is, so footprints only press into snow (playtest: prints showed on the stone stairs and bridge)
    Pi = P.astype(np.int32); vv = Pi.max(axis=2); br = Pi[..., 2] - Pi[..., 0]
    snow = (vv > 150) & (br > 8) & (br < 80)
    smask = Image.fromarray((snow * 255).astype(np.uint8))
    dm = ImageDraw.Draw(smask)
    dm.polygon([(833, 712), (952, 703), (1062, 868), (925, 885)], fill=0)            # the stone stairs
    dm.polygon([(915, 540), (938, 507), (1108, 437), (1145, 460), (1140, 472), (940, 550)], fill=0)   # the bridge
    smask = smask.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(2.0))
    smask.save(os.path.join(fx_dir, 'snow_mask.png'))
    fx = {'snow_mask': 'res://art/world/village_b/fx/snow_mask.png', 'sway': sway, 'water': {'base': 'res://art/world/village_b/fx/water_base.png', 'mask': 'res://art/world/village_b/fx/water_mask.png',
                    'top_left': [gbx[0], gbx[1]], 'flow': list(FLOW), 'fall_dir': list(FALL_DIR), 'fall_uv': fall_uv},
          'fall_center': [(FALL_BOX[0] + FALL_BOX[2]) / 2 * SCALE, (FALL_BOX[1] + FALL_BOX[3]) / 2 * SCALE],
          'fire': [FIRE[0] * SCALE, FIRE[1] * SCALE], 'door': [DOOR[0] * SCALE, DOOR[1] * SCALE],
          'banner': {'texture': 'res://art/world/village_b/fx/banner.png', 'top_left': [gb[0], gb[1]], 'sort_y': 692 * SCALE},
          'rack_hides': [RACK_HIDES[0] * SCALE, RACK_HIDES[1] * SCALE, RACK_HIDES[2] * SCALE, RACK_HIDES[3] * SCALE]}
    data = {'fx': fx, 'scale': SCALE, 'size': [GW, GH], 'ground': 'res://art/world/village_b/ground.png',
            'walk': sc(walk), 'walls': [sc(w) for w in WALLS], 'holes': {k: sc(v) for k, v in HOLES.items()}, 'props': props,
            'spawn': [SPAWN[0] * SCALE, SPAWN[1] * SCALE], 'exit': [EXIT[0] * SCALE, EXIT[1] * SCALE],
            'source': os.path.basename(painting), 'upscaled': bool(upscaled)}
    json.dump(data, open(os.path.join(GAME, 'data', 'levels', 'village_b.json'), 'w'), indent=1)
    # a check picture: the walkable outline (green), holes (red), prop regions (yellow) on the painting
    os.makedirs(os.path.join(GAME, 'build', 'village_b'), exist_ok=True)
    chk = paint.copy(); d = ImageDraw.Draw(chk)
    d.line(walk + [walk[0]], fill=(60, 255, 90), width=2)
    for w_ in WALLS: d.line(w_, fill=(60, 255, 90), width=3)
    for v in HOLES.values(): d.line(v + [v[0]], fill=(255, 60, 60), width=2)
    for p in PROPS.values(): d.line(p['poly'] + [p['poly'][0]], fill=(255, 230, 40), width=1)
    d.ellipse((SPAWN[0] - 6, SPAWN[1] - 6, SPAWN[0] + 6, SPAWN[1] + 6), fill=(60, 160, 255))
    chk.save(os.path.join(GAME, 'build', 'village_b', '_check_layout.png'))
    print('VILLAGE B CUT', GW, GH, [p['name'] for p in props])


if __name__ == '__main__':
    main()
