"""The village street as part of the village (20 Dec 2026), cut like the yard (tools/art/cut_yard2.py).

The street tile joins the village square on its right, under the training yard (one continuous world). Its painting is
ChatGPT's paint-over of Astra's street blockout, lined up with the 3D by tools/art/register_street.py. From Astra's 3D
(tools/art/street_from_3d.py): the props' exact cut-outs, footprints (collision) and base lines (Y-sort), and the floor.
  - the ground draws OVER the square and the yard in a band along their edges and fades into them there (the street
    painting's shapes don't continue the old paintings exactly, so a fade instead of a hard line)
  - the floor is the 3D's, in the street, plus a corridor across the square's lower-right corner (Astra's snow that
    returns to the square) so it merges with the square's floor; the rest of the square keeps its own floor
  - the footbridge's rails come as a near half and a far half; the courtyard walls as short runs

  python tools/art/cut_street.py   -> art/world/street/*, data/levels/street.json, build/street/_check_world.png
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cut_training_yard as cy                                       # trace, rdp, front_y, feather, grow, SLICE
import snow_path                                                     # the snow over the rocks on the way to the bridge

GAME = cy.GAME
CLAY = r'../art_sources'
GROUND = os.path.join(CLAY, 'art_3d', 'street', 'street_ground_3072.png')
D3 = os.path.join(GAME, 'build', 'street', '3d')
OUT = os.path.join(GAME, 'art', 'world', 'street')
RES = 'res://art/world/street/'
GW, GH = 3072, 2048
OFFSET = [1920, 768]                       # the tile's top-left in the world (village game px)
LOCK_VILLAGE = (0, 0, 1152, 1280)          # tile px the square paints (its frame's bottom-right corner)
LOCK_YARD = (0, 0, GW, 320)                # tile px the yard paints (its frame's bottom strip)
BAND = 160                                 # px over which the street fades into the square and the yard
# The way over the river, from the PAINTING. Tile px, centre lines and half widths: the deck between the rails and the landing on the east bank. The way
# TO the bridge from the square is the wide snow ledge laid over the rocks by tools/art/snow_path.py. The 3D's floor is cleared from WEST_ZONE and these
# go in.
DECK = [(1165, 1150), (1420, 1105)]
LANDING = [(1420, 1105), (1490, 1095)]
HALF = {'deck': 20, 'landing': 30}
WEST_ZONE = (560, 960, 1180, 1360)          # the 3D's floor is cleared here (the west bank and the approach) ...
DECK_CLEAR = 55                             # ... and this far either side of the deck's line, up to its east end
# the river below the bridge runs down the gorge: its flow direction
RIVER_FLOW = (0.23, 0.97)
CLEARING = (2000, 1100)                    # a point on the street's open common (tile px)
SAY = {'lofi_hut': 'Lofi\'s hut', 'aframe_hut': 'A-frame hut', 'sod_hut': 'Sod hut'}


def main():
    for sub in ('', 'props', 'fx'):
        os.makedirs(os.path.join(OUT, sub), exist_ok=True)
    for f in os.listdir(os.path.join(OUT, 'props')):
        os.remove(os.path.join(OUT, 'props', f))
    B = np.array(Image.open(GROUND).convert('RGB'))
    d3 = json.load(open(os.path.join(D3, 'street_3d.json')))
    ids = np.asarray(Image.open(os.path.join(D3, 'street_ids.png')).convert('RGBA'))
    lv = np.round(ids[..., :3] / (218.0 / 7.0)).astype(int)
    pid = lv[..., 0] + lv[..., 1] * 8 + lv[..., 2] * 64
    pid[ids[..., 3] < 128] = 0
    g = np.asarray(Image.open(os.path.join(D3, 'street_ground.png')).convert('RGBA'))
    step = d3['ray_step']

    # ---- the ground: opaque in the street, fading out over the square's and yard's edges ----
    locked = np.zeros((GH, GW), bool)
    for x0, y0, x1, y1 in (LOCK_VILLAGE, LOCK_YARD):
        locked[y0:y1, x0:x1] = True
    inside = ndimage.distance_transform_edt(locked)
    alpha = np.where(locked, np.clip(1.0 - inside / BAND, 0.0, 1.0), 1.0)
    alpha = alpha * alpha * (3 - 2 * alpha)                              # smoothstep
    BG, alpha, snow_laid = snow_path.apply(B, alpha, OFFSET)             # the way to the bridge, snowed over
    alpha = (alpha * 255).astype(np.uint8)
    ground = Image.fromarray(BG).convert('RGBA'); ground.putalpha(Image.fromarray(alpha))
    ground.save(os.path.join(OUT, 'ground.png'))
    snow_path.calm(os.path.join(OUT, 'ground.png')).save(os.path.join(OUT, 'ground.png'))

    # ---- the floor: the 3D's walkable, in the street and the square's corner corridor ----
    walk = g[..., 0] > 127
    walk = ndimage.binary_opening(walk, structure=np.ones((3, 3)), iterations=1)
    keep = np.ones_like(walk)
    lx0, ly0, lx1, ly1 = [v // step for v in LOCK_VILLAGE]
    keep[ly0:ly1, lx0:lx1] = False
    yx0, yy0, yx1, yy1 = [v // step for v in LOCK_YARD]
    keep[yy0:yy1, yx0:yx1] = False
    keep[ly1:, :lx1] = False                                         # below the square: painted as falling rocky slopes
    wx0, wy0, wx1, wy1 = [v // step for v in WEST_ZONE]
    keep[wy0:wy1, wx0:wx1] = False
    clear = Image.new('L', (walk.shape[1], walk.shape[0]), 0)
    ImageDraw.Draw(clear).line([(x / step, y / step) for x, y in DECK], fill=255, width=int(DECK_CLEAR * 2 / step))
    keep &= ~(np.asarray(clear) > 127)
    walk &= keep
    way = Image.new('L', (walk.shape[1], walk.shape[0]), 0)          # the painted way over the river
    wd = ImageDraw.Draw(way)
    wd.polygon([(x / step, y / step) for x, y in snow_path.way_tile(OFFSET)], fill=255)
    for name, line in (('deck', DECK), ('landing', LANDING)):
        r = HALF[name] / step
        pts = [(x / step, y / step) for x, y in line]
        wd.line(pts, fill=255, width=int(round(r * 2)))
        for x, y in pts:
            wd.ellipse([x - r, y - r, x + r, y + r], fill=255)
    walk |= np.asarray(way) > 127
    lab, _ = ndimage.label(walk)
    walk = lab == lab[CLEARING[1] // step, CLEARING[0] // step]
    walk = ndimage.binary_fill_holes(ndimage.binary_closing(walk, structure=np.ones((3, 3)), iterations=1))
    outline = cy.rdp([(x * step, y * step) for x, y in cy.trace(walk)], 5.0)
    outline = [[float(min(max(x, 0), GW)), float(min(max(y, 0), GH))] for x, y in outline]

    # ---- props: cut-outs from the painting, footprints, base lines ----
    props, holes, marks = [], {}, {}
    for p in d3['props']:
        foot = p['footprint']
        key = 'street_' + p['name']
        if len(foot) > 2 and p['kind'] != 'rail':
            holes[key] = foot
        if len(foot) > 2:
            fx = [q[0] for q in foot]; fy = [q[1] for q in foot]
            marks[p['name']] = [round(sum(fx) / len(fx), 1), round(max(fy), 1)]   # front-centre of its base
        m = pid == p['id']
        if not m.any():
            continue
        a = np.asarray(cy.feather(m, 2, 1.0))
        ys, xs = np.nonzero(a > 8)
        y0, y1, x0, x1 = int(ys.min()), int(ys.max()) + 1, int(xs.min()), int(xs.max()) + 1
        if p['kind'] == 'rail':                              # the bridge: far rail behind Lofi on the deck, near rail in front,
            # sorted at the painted deck's edges (its 3D footprint lies down at the water, under the deck)
            if p['name'].endswith('far'):
                sort_y = float(min(y for _x, y in DECK) - HALF['deck'] - 6)
            else:
                sort_y = float(max(y for _x, y in DECK) + HALF['deck'] + 6)
        else:
            sort_y = round(max(q[1] for q in foot), 1)
        spr = Image.fromarray(B[y0:y1, x0:x1]).convert('RGBA'); spr.putalpha(Image.fromarray(a[y0:y1, x0:x1]))
        spr.save(os.path.join(OUT, 'props', key + '.png'))
        props.append({'name': key, 'texture': RES + 'props/%s.png' % key, 'top_left': [x0, y0], 'sort_y': sort_y,
                      'kind': p['kind']})

    # the rune stone's runes: the painted ice-blue rune strokes as a mask
    # (the game dulls them while the stone sleeps and lights them when Lofi wakes it) and a soft bloom of them
    rune = None
    for e in props:
        if e['name'] != 'street_rune_stone':
            continue
        spr = np.asarray(Image.open(os.path.join(OUT, 'props', e['name'] + '.png')).convert('RGBA')).astype(int)
        r_, g_, b_, a_ = spr[..., 0], spr[..., 1], spr[..., 2], spr[..., 3]
        strokes = (a_ > 128) & (b_ - r_ > 40) & (g_ - r_ > 25) & (b_ > 120)
        strokes = ndimage.binary_opening(strokes, iterations=1)
        lab_, n_ = ndimage.label(strokes)
        sizes = ndimage.sum(strokes, lab_, range(1, n_ + 1))
        strokes = np.isin(lab_, [i + 1 for i, sz in enumerate(sizes) if sz >= 40])   # rune strokes, not stray blue
        mask = ndimage.gaussian_filter(ndimage.binary_dilation(strokes, iterations=1).astype(float), 0.8)
        Image.fromarray((np.clip(mask / max(mask.max(), 1e-6), 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, 'fx', 'rune_mask.png'))
        PAD = 28
        big = np.pad(strokes.astype(float), PAD)
        bloom = ndimage.gaussian_filter(big, 7) * 2.2 + ndimage.gaussian_filter(big, 2.5) * 0.8
        bloom = np.clip(bloom / max(bloom.max(), 1e-6), 0, 1)
        rgba = np.zeros(bloom.shape + (4,), np.uint8); rgba[..., :3] = 255; rgba[..., 3] = (bloom * 255).astype(np.uint8)
        Image.fromarray(rgba).save(os.path.join(OUT, 'fx', 'rune_bloom.png'))
        rune = {'prop': e['name'], 'mask': RES + 'fx/rune_mask.png', 'bloom': RES + 'fx/rune_bloom.png', 'bloom_pad': PAD,
                'strokes_px': int(strokes.sum())}

    # the river: the painting's own water, near the 3D's water, faded where the street fades into the square
    P = BG.astype(int)                                                # (no water where the snow was laid)
    pv = P.max(axis=2)
    painted = (P[..., 2] - P[..., 0] >= 40) & (pv <= 150) & (P[..., 1] - P[..., 0] >= 18)
    near3d = ndimage.binary_dilation(np.kron(g[..., 2] > 127, np.ones((step, step), bool)), iterations=40)
    wmask = ndimage.binary_closing(ndimage.binary_opening(painted & near3d, iterations=2), iterations=2)
    wsoft = ndimage.gaussian_filter(wmask.astype(float), 1.2) * (alpha.astype(float) / 255.0)
    river = None
    if wmask.any():
        ys_, xs_ = np.nonzero(wsoft > 0.08)
        rx0, ry0, rx1, ry1 = int(xs_.min()), int(ys_.min()), int(xs_.max()) + 1, int(ys_.max()) + 1
        Image.fromarray(BG[ry0:ry1, rx0:rx1]).save(os.path.join(OUT, 'fx', 'water_base.png'))
        Image.fromarray((np.clip(wsoft[ry0:ry1, rx0:rx1], 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, 'fx', 'water_mask.png'))
        river = {'base': RES + 'fx/water_base.png', 'mask': RES + 'fx/water_mask.png', 'top_left': [rx0, ry0],
                 'flow': list(RIVER_FLOW)}

    snow = (g[..., 1] > 127).astype(np.uint8) * 255
    snow = np.asarray(Image.fromarray(snow).resize((GW, GH), Image.BILINEAR)).astype(float)
    snow = np.maximum(snow, snow_laid * 255)                         # footprints in the new snow too
    Image.fromarray(snow.astype(np.uint8)).save(os.path.join(OUT, 'fx', 'snow_mask.png'))

    # the way out: where the floor meets the right edge
    col = walk[:, -2]
    rows = np.nonzero(col)[0]
    exits = {}
    if rows.size:
        ey0, ey1 = int(rows.min()) * step, (int(rows.max()) + 1) * step
        exits['to_grass'] = [[GW - 40, ey0 - 30], [GW, ey0 - 30], [GW, ey1 + 30], [GW - 40, ey1 + 30]]

    data = {'offset': OFFSET, 'size': [GW, GH], 'ground': RES + 'ground.png',
            'locked': [list(LOCK_VILLAGE), list(LOCK_YARD)], 'band': BAND,
            'walk': outline, 'holes': holes, 'props': props, 'marks': marks, 'exits': exits,
            'fx': {'snow_mask': RES + 'fx/snow_mask.png', 'water': river}, 'rune_stone': rune,
            'source': 'art_3d/street/street_paintover_v1.webp (registered: art_3d/street/street_ground_3072.png)'}
    json.dump(data, open(os.path.join(GAME, 'data', 'levels', 'street.json'), 'w'), indent=1)

    # ---- check picture: the three paintings in world place, the floors and the solid props ----
    vb = json.load(open(os.path.join(GAME, 'data', 'levels', 'village_b.json')))
    yd = json.load(open(os.path.join(GAME, 'data', 'levels', 'yard2.json')))
    W0, H0 = 0, yd['offset'][1]                                  # world top-left of the picture
    W1, H1 = max(GW + OFFSET[0], yd['offset'][0] + yd['size'][0]), OFFSET[1] + GH
    s = 0.25
    world = Image.new('RGBA', (int((W1 - W0) * s), int((H1 - H0) * s)), (20, 24, 32, 255))
    def put(path, at):
        im = Image.open(path).convert('RGBA')
        im = im.resize((int(im.width * s), int(im.height * s)), Image.LANCZOS)
        world.alpha_composite(im, (int((at[0] - W0) * s), int((at[1] - H0) * s)))
    put(os.path.join(GAME, 'art', 'world', 'yard2', 'ground.png'), yd['offset'])
    put(os.path.join(GAME, 'art', 'world', 'village_b', 'ground.png'), [0, 0])
    put(os.path.join(OUT, 'ground.png'), OFFSET)
    dr = ImageDraw.Draw(world)
    to = lambda pts, off: [((x + off[0] - W0) * s, (y + off[1] - H0) * s) for x, y in pts]
    dr.line(to(vb['walk'] + [vb['walk'][0]], [0, 0]), fill=(80, 170, 255), width=2)
    dr.line(to(yd['walk'] + [yd['walk'][0]], yd['offset']), fill=(60, 255, 90), width=2)
    dr.line(to(outline + [outline[0]], OFFSET), fill=(255, 170, 40), width=2)
    for f in holes.values():
        dr.polygon(to(f, OFFSET), outline=(255, 60, 60))
    for e in exits.values():
        dr.polygon(to(e, OFFSET), outline=(255, 255, 255))
    os.makedirs(os.path.join(GAME, 'build', 'street'), exist_ok=True)
    world.convert('RGB').save(os.path.join(GAME, 'build', 'street', '_check_world.png'))
    print('STREET CUT', len(outline), 'outline pts,', len(props), 'props,', len(holes), 'solid,', 'exits', list(exits))


if __name__ == '__main__':
    main()
