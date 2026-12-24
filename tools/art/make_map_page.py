"""The big map in the menu: the whole of Level 1 out of its own paintings, as a hand-coloured map on old paper.

Takes the minimap's picture (tools/art/make_map_standin.py), which covers world (0, -4972) .. (18816, 2816), lays it onto paper like ink with a thin wash of
colour, and lets it end raggedly where nothing is painted. MapPage (scripts/ui/map_page.gd) shows it; what Lofi has not seen yet stays bare paper there.
 python tools/art/make_map_page.py <CLAY folder> -> art/ui/hud/map_land.webp (1 px = 7.84 world px, PAD px of paper all round), map_paper.webp (the paper
 alone, small) and map_marks.png (fire ring, rune stone, skull, banner: from his own prop sheet and paintings, 96 px each)
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

GAME = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
W, PAD = 2400, 80
src = Image.open(os.path.join(GAME, 'art', 'ui', 'hud', 'map_village.webp')).convert('RGB')
H = round(W * src.height / src.width)
a = np.asarray(src).astype(float)
bare = (np.abs(a - (232, 220, 192)).max(2) < 10)                                     # nothing is painted there
bare = np.asarray(Image.fromarray((bare * 255).astype('uint8')).filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(5)).resize((W, H))) > 127
im = np.asarray(src.resize((W, H), Image.LANCZOS)).astype(float) / 255
im = np.pad(im, ((PAD, PAD), (PAD, PAD), (0, 0)), mode='edge')
bare = np.pad(bare, PAD, constant_values=True)
W, H = W + 2 * PAD, H + 2 * PAD
rng = np.random.default_rng(24)


def noise(cell):                                                                     # soft blotches of about this many px
    n = rng.random((H // cell + 3, W // cell + 3))
    return np.asarray(Image.fromarray((n * 255).astype('uint8')).resize((W + cell, H + cell), Image.BICUBIC)).astype(float)[:H, :W] / 255


rough = 0.42 * noise(120) + 0.28 * noise(46) + 0.18 * noise(17) + 0.12 * noise(6)
# how far a spot is from the edge of what is painted (px, up to 60): a blur of the mask is close enough
far = np.asarray(Image.fromarray(((~bare) * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(30))).astype(float) / 255
strong = np.clip((far - 0.57 - (rough - 0.5) * 0.95) / 0.17, 0, 1)                    # a ragged edge, like a brush that runs dry
strong = strong * strong * (3 - 2 * strong)
# paper: warm, a little stained
paper = np.array([0.855, 0.785, 0.655])[None, None] * (0.93 + 0.12 * noise(210) + 0.04 * (noise(5) - 0.5))[..., None]
# the painting as ink and a wash: its lights are the paper, its darks a brown ink, and a third of its own colour stays
lum = im @ np.array([0.30, 0.55, 0.15])
blur = np.asarray(Image.fromarray((np.clip(lum, 0, 1) * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(14))).astype(float) / 255
line = np.clip(0.60 + (lum - blur) * 2.1 + (blur - 0.42) * 0.95, 0, 1)                # drawing first, large lights and shades second
ink = np.array([0.17, 0.135, 0.12])[None, None]
drawn = ink + (paper * 1.06 - ink) * line[..., None]
tint = im / np.maximum(im.mean(2, keepdims=True), 0.08)
drawn = drawn * (1 + (tint - 1) * 0.42)
out = paper * (1 - strong[..., None]) + drawn * strong[..., None]
# the sheet: torn at its rim, and darker there from many hands
y, x = np.mgrid[0:H, 0:W]
rim = np.minimum(np.minimum(x, W - 1 - x), np.minimum(y, H - 1 - y)).astype(float)
torn = rim - 7 - 15 * noise(34) - 9 * noise(11)
alpha = np.clip(torn / 2.2, 0, 1)
hands = 1 - 0.30 * np.exp(-np.clip(torn, 0, None) / 26.0) - 0.42 * np.exp(-np.clip(torn, 0, None) / 4.0)
hud = os.path.join(GAME, 'art', 'ui', 'hud')


def keep(rgb, name, size=None):
    p = np.dstack([np.clip(rgb * hands[..., None], 0, 1), alpha])
    p = Image.fromarray((p * 255).astype('uint8'), 'RGBA')
    if size:
        p = p.resize(size, Image.LANCZOS)
    p.save(os.path.join(hud, name), quality=90)
    print(name, p.size, os.path.getsize(os.path.join(hud, name)) // 1024, 'KB')


keep(out, 'map_land.webp')
keep(np.broadcast_to(paper, out.shape), 'map_paper.webp', (W // 4, H // 4))

# the marks: his own drawings, small, with a pale rim so that they stand out on the ink
S = 96
sheet = Image.open(os.path.join(sys.argv[1], 'art_reference', 'cast', 'props_sheet.png')).convert('RGB')
k = sheet.width / 1500
row = Image.new('RGBA', (S * 4, S), (0, 0, 0, 0))


def cut(box):                                                                        # off the flat grey of the sheet
    c = sheet.crop([int(v * k) for v in box])
    d = np.abs(np.asarray(c).astype(int) - np.asarray(c)[3, 3].astype(int)).max(2) > 22
    from collections import deque
    seen, todo = np.zeros(d.shape, bool), deque([(0, 0), (0, d.shape[1] - 1), (d.shape[0] - 1, 0), (d.shape[0] - 1, d.shape[1] - 1)])
    while todo:
        q, r = todo.popleft()
        if 0 <= q < d.shape[0] and 0 <= r < d.shape[1] and not seen[q, r] and not d[q, r]:
            seen[q, r] = True
            todo += [(q + 1, r), (q - 1, r), (q, r + 1), (q, r - 1)]
    c.putalpha(Image.fromarray(((~seen) * 255).astype('uint8')))
    return c


stones = [f for f in os.listdir(os.path.join(GAME, 'art', 'world', 'street', 'props')) if 'rune' in f and f.endswith('.png')]
marks = [cut((1010, 290, 1390, 495)), Image.open(os.path.join(GAME, 'art', 'world', 'street', 'props', stones[0])).convert('RGBA'), cut((1030, 560, 1460, 985)), cut((620, 5, 935, 470))]
for i, m in enumerate(marks):
    m = m.crop(m.getbbox())
    f = min((S - 12) / m.width, (S - 12) / m.height)
    m = m.resize((max(1, round(m.width * f)), max(1, round(m.height * f))), Image.LANCZOS)
    cell = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    cell.alpha_composite(m, ((S - m.width) // 2, (S - m.height) // 2))
    rim_ = cell.split()[3].point(lambda v: 255 if v > 90 else 0).filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(1.1))
    pale = Image.new('RGBA', (S, S), (244, 233, 208, 0))
    pale.putalpha(rim_)
    pale.alpha_composite(cell)
    row.paste(pale, (i * S, 0))
row.save(os.path.join(hud, 'map_marks.png'))
print('map_marks', stones)
