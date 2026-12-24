"""The little crosses that rise while Lofi gets health back (scripts/fx/heal_aura.gd): three of them, cut by hand as it were, in two flat
tones of his blade's green with a thin dark edge, so that they read on snow as well as on dark ground.

  python tools/art/make_heal.py        writes art/fx/heal/plus.png (three pictures of 128 px side by side)
"""
import math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, '..', '..', 'art', 'fx', 'heal'))
S, K = 128, 8                                                    # the picture, and how much finer it is drawn
LIGHT, BODY, SHADE, INK = (196, 253, 211), (128, 240, 166), (58, 196, 120), (10, 54, 42)


def cross(seed, arm, thick, turn):
    rnd = random.Random(seed)
    n = S * K
    j = lambda: rnd.uniform(-0.018, 0.018)                       # no two corners quite alike
    a, t = arm, thick
    pts = [(-t, -a), (t, -a), (t, -t), (a, -t), (a, t), (t, t), (t, a), (-t, a), (-t, t), (-a, t), (-a, -t), (-t, -t)]
    pts = [(x + j(), y + j()) for x, y in pts]
    c, s = math.cos(turn), math.sin(turn)

    def mask(grow, dx=0.0, dy=0.0):
        im = Image.new('L', (n, n), 0)
        ImageDraw.Draw(im).polygon([((x * c - y * s + 0.5 + dx) * n, (x * s + y * c + 0.5 + dy) * n) for x, y in pts], fill=255)
        r = int(0.022 * n)                                       # soft corners
        im = im.filter(ImageFilter.GaussianBlur(r))
        v = np.asarray(im, np.float32) / 255
        return np.clip((v - (0.5 - grow)) * 30, 0, 1)            # grow > 0: a little bigger all round

    ink, body, lit, dark = mask(0.36), mask(0.0), mask(-0.42, -0.046, -0.050), mask(0.0, -0.030, -0.034)      # the light comes from the upper left
    rgb = np.ones((n, n, 3), np.float32) * np.array(INK, np.float32)
    for m, col in ((body, SHADE), (body * dark, BODY), (body * lit * dark, LIGHT)):
        rgb = rgb * (1 - m[..., None]) + np.array(col, np.float32) * m[..., None]
    alpha = np.maximum(ink * 0.80, body)
    im = Image.fromarray(np.dstack([rgb, alpha * 255]).clip(0, 255).astype(np.uint8), 'RGBA')
    return im.convert('RGBa').resize((S, S), Image.LANCZOS).convert('RGBA')


def main():
    os.makedirs(OUT, exist_ok=True)
    sheet = Image.new('RGBA', (S * 3, S))
    for i, how in enumerate([(3, 0.375, 0.130, 0.05), (11, 0.385, 0.118, -0.07), (24, 0.365, 0.138, 0.11)]):
        sheet.paste(cross(*how), (S * i, 0))
    sheet.save(os.path.join(OUT, 'plus.png'))
    print('plus.png', sheet.size)


if __name__ == '__main__':
    main()
