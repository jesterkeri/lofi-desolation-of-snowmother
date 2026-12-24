"""The hunters' spear and club on their own (thrown, dropped), from art_3d/spear_picture.py: cut close round their middle, outlined and sized
like the hunters themselves.   python tools/art/loose_weapons.py <folder with spear.png and club.png>"""
import os, sys
from PIL import Image, ImageFilter
src, K, INK = sys.argv[1], 0.8, (24, 32, 58)                        # K: 240 px a metre there, 192 in the game's drawings (astra_to_game.sh)
for n in ('spear', 'club'):
    p = os.path.join(src, n + '.png')
    if not os.path.exists(p):
        continue
    im = Image.open(p).convert('RGBA')
    ring = im.split()[3].filter(ImageFilter.MaxFilter(3)).point(lambda v: 153 if v > 40 else 0)
    whole = Image.new('RGBA', im.size, (0, 0, 0, 0))
    whole.paste(Image.new('RGBA', im.size, INK + (255,)), (0, 0), ring)
    whole.alpha_composite(im)
    b, cx, cy = whole.getbbox(), im.width / 2, im.height / 2
    w, h = max(cx - b[0], b[2] - cx) + 4, max(cy - b[1], b[3] - cy) + 4
    c = whole.crop((int(cx - w), int(cy - h), int(cx + w), int(cy + h))).convert('RGBa')
    c = c.resize((round(c.width * K), round(c.height * K)), Image.LANCZOS).convert('RGBA')
    out = os.path.join('art', 'fx', 'hunter_%s.png' % n)
    c.save(out, optimize=True)
    print(out, c.size, os.path.getsize(out))
