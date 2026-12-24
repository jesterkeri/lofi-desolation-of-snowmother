"""The minimap's stand-in (until the ink map painting is in): the village's paintings at quarter size, on paper.

Covers the HUD's map rect, world (0, -4972) .. (18816, 2816) (tools/build_village_b.gd hud_map_rect): the training yard,
the square, the street, the painting below the square (21 Dec), Level 1's road and the open land behind it (23 Dec).

  python tools/art/make_map_standin.py   -> art/ui/hud/map_village.webp
"""
import json, os
from PIL import Image

GAME = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RECT = (0, -4972, 18816, 7788)             # x, y, w, h (world)
SCALE = 0.16
PAPER = (232, 220, 192)


def main():
    lv = os.path.join(GAME, 'data', 'levels')
    out = Image.new('RGBA', (int(RECT[2] * SCALE), int(RECT[3] * SCALE)), PAPER + (255,))
    layers = []
    y = json.load(open(os.path.join(lv, 'yard2.json')))
    layers.append((y['ground'], y['offset']))
    v = json.load(open(os.path.join(lv, 'village_b.json')))
    layers.append((v['ground'], [0, 0]))
    s = json.load(open(os.path.join(lv, 'street.json')))
    layers.append((s['ground'], s['offset']))
    bp = os.path.join(lv, 'below.json')
    if os.path.exists(bp):
        b = json.load(open(bp))
        layers.append((b['ground'], b['top_left']))
        for p in b.get('props', []):
            layers.append((p['texture'], p['top_left']))
    rp = os.path.join(lv, 'road.json')
    if os.path.exists(rp):
        r = json.load(open(rp))
        for g in r['grounds']:
            layers.append((g['texture'], g['at']))
    pp = os.path.join(lv, 'pass.json')
    if os.path.exists(pp):                  # the village gate and the gully
        layers += [(g['texture'], g['at']) for g in json.load(open(pp, encoding='utf-8'))['grounds']]
    op = os.path.join(lv, 'open.json')
    if os.path.exists(op):
        layers += [(g['texture'], g['at']) for g in json.load(open(op, encoding='utf-8'))['grounds']]
    for res, at in layers:
        im = Image.open(os.path.join(GAME, res.replace('res://', ''))).convert('RGBA')
        im = im.resize((max(1, round(im.width * SCALE)), max(1, round(im.height * SCALE))), Image.LANCZOS)
        out.alpha_composite(im, (round((at[0] - RECT[0]) * SCALE), round((at[1] - RECT[1]) * SCALE)))
    dst = os.path.join(GAME, 'art', 'ui', 'hud', 'map_village.webp')
    out.convert('RGB').save(dst, quality=88)
    print('MAP STAND-IN ->', dst, out.size)


if __name__ == '__main__':
    main()
