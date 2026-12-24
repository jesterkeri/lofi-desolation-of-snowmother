"""The training yard as part of the village.

Astra joined the village and the yard in one 3D world and painted the yard tile as a continuation of the village painting
(`art_3d/astra/continuous_world/out/`). The tile sits up and to the right of the village frame; its bottom-left corner
overlaps the village's top-right and holds the village's own pixels. This cuts the tile like the first yard
(tools/art/cut_training_yard.py: the painting is the ground, props are Y-sorted cut-outs, collision comes from the 3D),
with two differences:
 - in the overlap the walkable ground comes from the PAINTING, not the 3D (the village was painted over an older
 blockout there): a corridor along Astra's painted-route guide, from the bridge's far landing up the snow shelf
 - the breakable props and the training dummy are left out for now: Astra paints their states next

 python tools/art/cut_yard2.py -> art/world/yard2/*, data/levels/yard2.json, build/yard2/_check_world.png
"""
import json, os, sys, shutil
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cut_training_yard as cy                                       # trace, rdp, front_y, feather

GAME = cy.GAME
CW = r'../art_sources\art_3d\astra\continuous_world\out'
REF = cy.REF
D3 = os.path.join(GAME, 'build', 'yard2', '3d')
OUT = os.path.join(GAME, 'art', 'world', 'yard2')
RES = 'res://art/world/yard2/'
GW, GH = 3072, 2048
SWAY_FIRS = ('Fir 25', 'Fir 41', 'Fir 46')
LANDING_FROM = 11                                                   # the painted route from this point on: the bridge's far end
BREAK3D = r'../art_sources\art_3d\astra\break_assets\out'
# Astra's 3D break assets: hits to break, and what they're made of
HITS = {'rack': (8, 'wood'), 'sheaves': (6, 'straw'), 'effigy': (5, 'straw'), 'wadding': (4, 'straw')}


def main():
    tf = json.load(open(os.path.join(CW, 'tile_frames.json')))
    native = tf['painting_1536x1024']
    offset = [native['yard_offset_px'][0] * 2, native['yard_offset_px'][1] * 2]        # tile top-left in village game px
    ox, oy, ow, oh = [v * 2 for v in native['yard_xywh']]                               # the overlap, tile game px
    for sub in ('', 'props', 'fx'):
        os.makedirs(os.path.join(OUT, sub), exist_ok=True)
    for f in os.listdir(os.path.join(OUT, 'props')):
        os.remove(os.path.join(OUT, 'props', f))
    big = Image.open(os.path.join(REF, 'upscale', 'training_yard_v2_x4anime.png')).convert('RGB').resize((GW, GH), Image.LANCZOS)
    B = np.array(big)
    d3 = json.load(open(os.path.join(D3, 'yard_3d.json')))
    ids = np.asarray(Image.open(os.path.join(D3, 'yard_ids.png')).convert('RGBA'))
    lv = np.round(ids[..., :3] / (218.0 / 7.0)).astype(int)
    pid = lv[..., 0] + lv[..., 1] * 8 + lv[..., 2] * 64
    pid[ids[..., 3] < 128] = 0
    g = np.asarray(Image.open(os.path.join(D3, 'yard_ground.png')).convert('RGBA'))
    step = d3['ray_step']

    # walkable floor from the 3D, outside the overlap (the painted route covers that)
    walk = g[..., 0] > 127
    walk = ndimage.binary_opening(walk, structure=np.ones((3, 3)), iterations=2)
    walk[oy // step:(oy + oh) // step, ox // step:(ox + ow) // step] = False
    lab, _ = ndimage.label(walk)
    ring = tf['landmarks']['ring']['yard_px']
    rx, ry = ring[0] * GW / 2304.0, ring[1] * GH / 1536.0
    walk = lab == lab[int(ry / step), int(rx / step)]
    walk = ndimage.binary_fill_holes(ndimage.binary_closing(walk, structure=np.ones((3, 3)), iterations=1))
    outline = cy.rdp([(x * step, y * step) for x, y in cy.trace(walk)], 5.0)
    outline = [[float(min(max(x, 0), GW)), float(min(max(y, 0), GH))] for x, y in outline]

    # the painted route through the overlap (Astra's guide, village native px) -> village game px (world)
    guide = json.load(open(os.path.join(CW, 'checks', 'painting_guide.json')))['path']
    corridor = [[p[0] * 2.0, p[1] * 2.0] for p in guide[LANDING_FROM:]]

    # props (no breakables yet: their painted states come from Astra)
    props, holes, sway = [], {}, []
    for p in d3['props']:
        if p['break']:
            continue
        m = pid == p['id']
        if not m.any():
            continue
        foot = p['footprint']
        a = np.asarray(cy.feather(m, 2, 1.0))
        ys, xs = np.nonzero(a > 8)
        y0, y1, x0, x1 = int(ys.min()), int(ys.max()) + 1, int(xs.min()), int(xs.max()) + 1
        short = p['name'].split('  /')[0]
        key = 'yard_' + short.lower().replace(' ', '_')
        if len(foot) > 2:
            holes[key] = foot
        if p['kind'] == 'banner':
            P = B[y0:y1, x0:x1].astype(int)
            v = P.max(axis=2); cyan = (P[..., 2] - P[..., 0] > 45) & (P[..., 1] - P[..., 0] > 30)
            cloth = ((v > 138) | cyan) & m[y0:y1, x0:x1]
            cloth = ndimage.binary_opening(ndimage.binary_fill_holes(ndimage.binary_closing(cloth, iterations=2)), iterations=2)
            ca = np.asarray(cy.feather(cloth, 1, 0.8))
            pole = np.clip(a[y0:y1, x0:x1].astype(int) - ca.astype(int), 0, 255).astype(np.uint8)
            for nm, alpha in (('yard_banner_pole', pole), ('yard_banner_cloth', ca)):
                spr = Image.fromarray(B[y0:y1, x0:x1]).convert('RGBA'); spr.putalpha(Image.fromarray(alpha))
                spr.save(os.path.join(OUT, 'props', nm + '.png'))
            sort_y = round(max(q[1] for q in foot), 1)
            props.append({'name': 'yard_banner_pole', 'texture': RES + 'props/yard_banner_pole.png', 'top_left': [x0, y0], 'sort_y': sort_y})
            cyx = np.nonzero(cloth)[0]
            sway.append({'name': 'yard_banner_cloth', 'texture': RES + 'props/yard_banner_cloth.png', 'top_left': [x0, y0],
                         'sort_y': sort_y + 0.5, 'x_range': [0.0, 1.0], 'hang_y': [float(cyx.min()) / (y1 - y0) + 0.03] * 2,
                         'drop': 0.85, 'amp': 0.02, 'grow_up': False, 'lag': 0.0, 'flutter': 0.7})
            continue
        if p['kind'] == 'fence' and (x1 - x0) > cy.SLICE * 2:
            k = 0
            for sx in range(x0, x1, cy.SLICE):
                exx = min(x1, sx + cy.SLICE)
                part = a[y0:y1, sx:exx]
                if part.max() < 9:
                    continue
                spr = Image.fromarray(B[y0:y1, sx:exx]).convert('RGBA'); spr.putalpha(Image.fromarray(part))
                nm = '%s_%02d' % (key, k); k += 1
                spr.save(os.path.join(OUT, 'props', nm + '.png'))
                props.append({'name': nm, 'texture': RES + 'props/%s.png' % nm, 'top_left': [sx, y0],
                              'sort_y': round(cy.front_y(foot, (sx + exx) / 2.0), 1)})
            continue
        spr = Image.fromarray(B[y0:y1, x0:x1]).convert('RGBA'); spr.putalpha(Image.fromarray(a[y0:y1, x0:x1]))
        spr.save(os.path.join(OUT, 'props', key + '.png'))
        sort_y = round(max(q[1] for q in foot), 1)
        entry = {'name': key, 'texture': RES + 'props/%s.png' % key, 'top_left': [x0, y0], 'sort_y': sort_y}
        if p['kind'] == 'fir' and short.startswith(SWAY_FIRS):
            hgt = float(y1 - y0)
            entry['sway'] = {'x_range': [0.0, 1.0], 'hang_y': [(sort_y - y0) / hgt] * 2, 'drop': (sort_y - y0) / hgt,
                             'amp': 4.0 / (x1 - x0), 'grow_up': True, 'lag': 0.45, 'flutter': 0.0}
        props.append(entry)

    Image.fromarray(B).save(os.path.join(OUT, 'ground.png'))
    snow = (g[..., 1] > 127).astype(np.uint8) * 255
    Image.fromarray(snow).resize((GW, GH), Image.BILINEAR).save(os.path.join(OUT, 'fx', 'snow_mask.png'))

    # the breakables and the training dummy: Astra's frames, copied into the game, in this tile's px
    ba = json.load(open(os.path.join(BREAK3D, 'break_assets.json')))['props']
    breaks, dummy = [], None
    bdir = os.path.join(OUT, 'break')
    if os.path.isdir(bdir):
        shutil.rmtree(bdir)
    for name, b in ba.items():
        dst = os.path.join(bdir, name)
        os.makedirs(dst, exist_ok=True)
        frames = []
        for k in range(b['frame_count']):
            shutil.copy(os.path.join(BREAK3D, b['file_pattern'] % k), os.path.join(dst, '%02d.png' % k))
            frames.append(RES + 'break/%s/%02d.png' % (name, k))
        foot = [[round(x, 1), round(y_, 1)] for x, y_ in b['footprint']]
        entry = {'name': name, 'frames': frames, 'crop': b['crop'], 'ranges': b['frames'], 'fps': b['fps'],
                 'footprint': foot, 'hurtbox': cy.grow(foot, 14), 'sort_y': round(max(q[1] for q in foot), 1)}
        if name == 'dummy':
            dummy = entry
        else:
            entry['hp'], entry['kind'] = HITS.get(name, (4, 'straw'))
            breaks.append(entry)

    gate = tf['landmarks']['gate_path']['yard_px']
    gx, gy = gate[0] * GW / 2304.0, gate[1] * GH / 1536.0
    data = {'offset': offset, 'size': [GW, GH], 'ground': RES + 'ground.png', 'overlap': [ox, oy, ow, oh],
            'walk': outline, 'holes': holes, 'props': props, 'corridor': corridor, 'corridor_half_width': 70.0,
            'marks': {'ring': [round(rx, 1), round(ry, 1)], 'gate': [round(gx, 1), round(gy, 1)]},
            'exits': {'to_gate': [[gx - 160, 0], [gx + 160, 0], [gx + 160, gy - 40], [gx - 160, gy - 40]]},
            'fx': {'snow_mask': RES + 'fx/snow_mask.png', 'sway': sway}, 'breakables': breaks, 'dummy': dummy,
            'source': 'art_3d/astra/continuous_world/out/repaint_native.png'}
    json.dump(data, open(os.path.join(GAME, 'data', 'levels', 'yard2.json'), 'w'), indent=1)

    # check picture: the two paintings in world place, village outline (blue), corridor (yellow), yard outline (green)
    v = Image.open(os.path.join(REF, 'village_paintover_v1b_stairs_right.webp')).convert('RGB')
    t = Image.open(os.path.join(REF, 'training_yard_v2_astra.png')).convert('RGB')
    W, H = 1536 + offset[0] // 2, 1024 - offset[1] // 2
    world = Image.new('RGB', (W, H), (20, 24, 32))
    world.paste(t, (offset[0] // 2, 0)); world.paste(v, (0, -offset[1] // 2))
    d = ImageDraw.Draw(world)
    sh = lambda pts, dx, dy: [(x / 2 + dx, y / 2 + dy) for x, y in pts]
    vb = json.load(open(os.path.join(GAME, 'data', 'levels', 'village_b.json')))
    d.line(sh(vb['walk'] + [vb['walk'][0]], 0, -offset[1] // 2), fill=(80, 170, 255), width=2)
    d.line(sh(outline + [outline[0]], offset[0] // 2, 0), fill=(60, 255, 90), width=2)
    d.line(sh(corridor, 0, -offset[1] // 2), fill=(255, 220, 60), width=70)
    for f in holes.values():
        d.polygon(sh(f, offset[0] // 2, 0), outline=(255, 60, 60))
    os.makedirs(os.path.join(GAME, 'build', 'yard2'), exist_ok=True)
    world.save(os.path.join(GAME, 'build', 'yard2', '_check_world.png'))
    print('YARD2 CUT', 'offset', offset, len(outline), 'outline pts,', len(props), 'props,', len(holes), 'solid,', len(corridor), 'corridor pts')


if __name__ == '__main__':
    main()
