"""The players' profile pictures: heads cut from the game's character sheets, each in the HUD kit's thin ring.
    python web/tools/make_faces.py <folder with the character sheets> <out.png>   (the sheets are not in this repository)
A 4 x 4 atlas of CELL px. The order is saved in players' profiles (web/lib/profiles.js FACES, score_screens.gd), so only
ever add at the end.
"""
import sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

CAST, OUT = sys.argv[1], sys.argv[2]
CELL, COLS, BIG = 192, 4, 768
KIT = 'art/ui/hud/kit/'
FACES = [  # name, sheet, left, top, size of the square
    ('lofi', None, 0, 0, 0),
    ('mother', 'yeti_mother_sheet', 210, 108, 250),
    ('elder', 'elder_sheet', 268, 128, 240),
    ('child', 'yeti_child_sheet', 190, 150, 245),
    ('lanky', 'villager_lanky_sheet', 280, 2, 275),
    ('toddler', 'villager_toddler_sheet', 70, 95, 575),
    ('round', 'villager_round_sheet', 245, 68, 255),
    ('scraper', 'villager_scraper_sheet', 188, 102, 250),
    ('carrier', 'villager_carrier_sheet', 208, 28, 250),
    ('club', 'follower_sheet_b_dark', 160, 52, 230),
    ('scout', 'follower_scout_sheet', 303, 30, 230),
    ('frost', 'follower_frost_sheet', 400, 12, 235),
    ('shaman', 'follower_shaman_sheet', 143, 0, 340),
    ('ullr', 'ullr_sheet', 165, 5, 285),
    ('wolf', 'dire_wolf_mouth_sheet', 588, 522, 425),
]
BACK = (52, 66, 88)                                    # the snow's own shade, dark enough for the pale furs


def cut(path):
    """The sheet without its flat backdrop (as tools/art/cut_portrait.py does it)."""
    im = Image.open(path).convert('RGB')
    w, h = im.size
    marker, tol = (255, 0, 255), 26
    work = im.copy()
    for s in [(x, y) for x in range(0, w, 16) for y in (0, h - 1)] + [(x, y) for y in range(0, h, 16) for x in (0, w - 1)]:
        if work.getpixel(s) != marker and max(im.getpixel(s)) - min(im.getpixel(s)) < 24 and min(im.getpixel(s)) > 150:
            ImageDraw.floodfill(work, s, marker, thresh=tol)
    mask = ImageChops.difference(work, Image.new('RGB', im.size, marker)).convert('L').point(lambda v: 255 if v > 8 else 0)
    im.putalpha(mask.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.7)))
    return im


ring = Image.open(KIT + 'ring_thin.png').convert('RGBA').resize((BIG, BIG), Image.LANCZOS)
hole = Image.new('L', (BIG, BIG), 0)
ImageDraw.Draw(hole).ellipse([BIG * 0.055] * 2 + [BIG * 0.945] * 2, fill=255)
rows = (len(FACES) + COLS - 1) // COLS
atlas = Image.new('RGBA', (CELL * COLS, CELL * rows))
for i, (name, sheet, left, top, size) in enumerate(FACES):
    if sheet:
        head = cut(f'{CAST}/{sheet}.png').crop((left, top, left + size, top + size))
    else:
        head = Image.open('art/ui/portraits/lofi_hud.png').convert('RGBA')
    head = head.resize((round(BIG * 0.86),) * 2, Image.LANCZOS)
    face = Image.new('RGBA', (BIG, BIG), BACK + (255,))
    face.alpha_composite(head, (round(BIG * 0.07), round(BIG * 0.08)))
    disc = Image.new('RGBA', (BIG, BIG))
    disc.paste(face, (0, 0), hole)
    disc.alpha_composite(ring)
    atlas.paste(disc.resize((CELL, CELL), Image.LANCZOS), ((i % COLS) * CELL, (i // COLS) * CELL))
atlas.save(OUT, optimize=True)
print(OUT, atlas.size, len(FACES), 'faces')
