"""Snow over the rocks on the way to the footbridge (21 Dec 2026).

After a recording of the director (21 Dec): he got stuck on this narrow way.

The way from the square to the bridge's west end runs along a snow ledge between two bands of painted rock, and there the
square's painting and the street's (fading over it) disagree, so the rocks also show half see-through. This paints the
paintings' OWN snow over that corridor: a clone of clean snow from the square's painting just up-slope (its brush
strokes), carried on the local light of the snow around the corridor (a wide blur of the snow pixels only), so the
patch continues the shading instead of pasting a flat colour. The patch goes into the street's ground layer fully opaque
(that layer draws over the square), so the half see-through rocks are gone too.

 make_patch(B, a) -> (rgb, alpha) in street tile px, used by tools/art/cut_street.py
 python tools/art/snow_path.py -> build/street/_snow_path_check.png (before / after, with the new floor)
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

GAME = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
VILLAGE_GROUND = os.path.join(GAME, 'art', 'world', 'village_b', 'ground.png')
VW, VH = 3072, 2048
# world px. The snow: from the square's floor (right edge x 2702, bottom y 2000) to the bridge's west end (deck
# centre (3085, 1918)), wide at the square and narrowing to the deck between the rails.
COVER = [(2640, 1836), (2800, 1846), (2930, 1864), (3030, 1880), (3068, 1890),
         (3074, 1950), (3030, 1972), (2930, 2004), (2860, 2026), (2780, 2040), (2700, 2046), (2630, 2042),
         (2575, 2030), (2600, 1930)]           # the lower edge reaches the snow under the rocks (a straight edge across
                                                # the rocks read as a shadow line in the game)
FEATHER = 16.0                                  # px of soft edge, outside the cover, ragged like a drift's edge
RAGGED = 9.0
# the floor on it (world px): the cover pulled in so his feet stay on the new snow
WAY = [(2640, 1852), (2800, 1862), (2930, 1880), (3040, 1896), (3090, 1900),
       (3090, 1938), (3030, 1958), (2930, 1986), (2800, 1999), (2640, 1999)]
SOURCE_SHIFT = (-380, -62)                      # clean snow up-slope in the square's painting
LIGHT_SIGMA = 26.0                              # the local light: blur of the surrounding snow
GRAIN_SIGMA = 26.0                              # the clone keeps the source's detail finer than this


def _soft_blur(img, w, sigma):
    """Blur img using only pixels where w > 0 (normalised convolution)."""
    num = ndimage.gaussian_filter(img * w[..., None], (sigma, sigma, 0))
    den = ndimage.gaussian_filter(w, sigma)[..., None]
    return num / np.maximum(den, 1e-4)


def composite(B, a, offset, box):
    """What the game shows in world box (x0, y0, x1, y1): the street tile B (alpha a) over the square's painting."""
    x0, y0, x1, y1 = box
    V = np.asarray(Image.open(VILLAGE_GROUND).convert('RGB')).astype(float)
    C = np.zeros((y1 - y0, x1 - x0, 3))
    vx0, vy0, vx1, vy1 = max(x0, 0), max(y0, 0), min(x1, VW), min(y1, VH)
    C[vy0 - y0:vy1 - y0, vx0 - x0:vx1 - x0] = V[vy0:vy1, vx0:vx1]
    ox, oy = offset
    t = B[y0 - oy:y1 - oy, x0 - ox:x1 - ox].astype(float)
    ta = a[y0 - oy:y1 - oy, x0 - ox:x1 - ox].astype(float)[..., None]
    return t * ta + C * (1 - ta)


def _soft_edge(inside, feather, ragged, seed):
    """0..1: 1 inside, falling off over `feather` px outside, the edge pushed in and out by smooth noise."""
    dist = ndimage.distance_transform_edt(~inside)
    rng = np.random.default_rng(seed)
    n = ndimage.gaussian_filter(rng.standard_normal(inside.shape), 8.0)
    n = n / max(np.abs(n).max(), 1e-6)
    t = np.clip(1.0 - (dist + ragged * n) / feather, 0.0, 1.0)
    return t * t * (3 - 2 * t)


def make_patch(B, a, offset):
    """B: street tile RGB (uint8), a: its alpha 0..1 over the square. Returns, tile sized: the snow's rgb (uint8) and
    alpha (0..1)."""
    xs = [p[0] for p in COVER]; ys = [p[1] for p in COVER]
    pad = 90
    box = (min(xs) - pad + SOURCE_SHIFT[0], min(ys) - pad + SOURCE_SHIFT[1], max(xs) + pad, max(ys) + pad)
    C = composite(B, a, offset, box)
    h, w = C.shape[:2]
    bx, by = box[0], box[1]
    poly = Image.new('L', (w, h), 0)
    ImageDraw.Draw(poly).polygon([(x - bx, y - by) for x, y in COVER], fill=255)
    inside = np.asarray(poly) > 127
    lum = C @ np.array([0.299, 0.587, 0.114])
    snow = (lum > 150) & ~ndimage.binary_dilation(lum < 128, iterations=3)       # bright, and not right at a rock
    # the local light over the corridor: the snow around it and on it, rocks left out
    ring = ndimage.binary_dilation(inside, iterations=70)
    light = _soft_blur(C, (snow & ring).astype(float), LIGHT_SIGMA)
    # the clone: clean snow up-slope, its own light taken out
    sx, sy = SOURCE_SHIFT                                            # S at p = C at p + shift
    S = ndimage.shift(C, (-sy, -sx, 0), order=0, mode='nearest')
    s_snow = ndimage.shift(snow.astype(np.uint8), (-sy, -sx), order=0, mode='constant') > 0
    detail = S - _soft_blur(S, s_snow.astype(float), GRAIN_SIGMA)
    R = np.clip(light + detail, 0, 255)
    alpha = _soft_edge(inside, FEATHER, RAGGED, 7)
    # into the tile
    ox, oy = offset
    th, tw = B.shape[:2]
    rgb = np.array(B, copy=True)
    pa = np.zeros((th, tw))
    tx0, ty0 = bx - ox, by - oy
    cx0, cy0 = max(tx0, 0), max(ty0, 0)
    cx1, cy1 = min(tx0 + w, tw), min(ty0 + h, th)
    rgb[cy0:cy1, cx0:cx1] = R[cy0 - ty0:cy1 - ty0, cx0 - tx0:cx1 - tx0].astype(np.uint8)
    pa[cy0:cy1, cx0:cx1] = alpha[cy0 - ty0:cy1 - ty0, cx0 - tx0:cx1 - tx0]
    return rgb, pa


def apply(B, a, offset):
    """The street's ground with the snow laid over it: returns (rgb uint8, alpha 0..1, the snow's own alpha), tile
    sized."""
    rgb, pa = make_patch(B, a, offset)
    a2 = pa + a * (1 - pa)
    out = (rgb * pa[..., None] + B * (a * (1 - pa))[..., None]) / np.maximum(a2, 1e-6)[..., None]
    return np.clip(out, 0, 255).astype(np.uint8), a2, pa


def way_tile(offset):
    """The floor on the new snow, in street tile px."""
    return [(x - offset[0], y - offset[1]) for x, y in WAY]


def check(B, a, offset, out_path, walk_world=None):
    B2, a2, _ = apply(B, a, offset)
    box = (2500, 1760, 3200, 2080)
    before = composite(B, a, offset, box)
    after = composite(B2, a2, offset, box)
    s = 1.4
    ims = []
    for img, lines in ((before, False), (after, True)):
        im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
        im = im.resize((int(im.width * s), int(im.height * s)), Image.LANCZOS)
        if lines:
            d = ImageDraw.Draw(im)
            d.line([((x - box[0]) * s, (y - box[1]) * s) for x, y in WAY + [WAY[0]]], fill=(255, 170, 40), width=2)
            if walk_world:
                d.line([((x - box[0]) * s, (y - box[1]) * s) for x, y in walk_world + [walk_world[0]]],
                       fill=(80, 170, 255), width=2)
        ims.append(im)
    sheet = Image.new('RGB', (ims[0].width, ims[0].height * 2 + 8), (220, 40, 40))
    sheet.paste(ims[0], (0, 0)); sheet.paste(ims[1], (0, ims[0].height + 8))
    sheet.save(out_path)


def calm(png, box=(560, 1100, 1120, 1420), usual=182.0, keep=0.12):
    """24 Dec: beside the way to the footbridge the patch had taken up too much light (a pale yellow spot in the snow, 235 where the snow around has 175). Takes it back
    to the light of the snow around it; box in tile px of the street's ground. (cut_street.py does it at the end.)"""
    im = Image.open(png); a = np.asarray(im).astype(float); x0, y0, x1, y1 = box; part = a[y0:y1, x0:x1]; rgb = part[..., :3]; K = [.299, .587, .114]
    lum = rgb @ K; snow = ((lum > 135) & (part[..., 3] > 230)).astype(float); L = _soft_blur(rgb, snow, 20.0); l = L @ K
    usually = np.median(rgb[(snow > 0) & (l < np.percentile(l[snow > 0], 60))], axis=0)
    t = np.clip((l - usual) / 24.0, 0, 1); w = t * t * (3 - 2 * t) * ndimage.gaussian_filter(snow, 2.0)
    yy, xx = np.mgrid[0:y1 - y0, 0:x1 - x0]; edge = np.minimum.reduce([xx, yy, x1 - x0 - 1 - xx, y1 - y0 - 1 - yy]); w *= np.clip(edge / 40.0, 0, 1)
    want = usually * ((usual + np.maximum(l - usual, 0) * keep) / (usually @ K))[..., None]
    part[..., :3] = np.clip(rgb * (1 + w[..., None] * (want / np.maximum(L, 1.0) - 1)), 0, 255); a[y0:y1, x0:x1] = part
    print('changed', int((w > .02).sum()), 'px, brightest light', round(float(l.max())), '->', round(float((_soft_blur(part[..., :3], snow, 20.0) @ K).max())))
    return Image.fromarray(a.round().astype('uint8'), im.mode)


if __name__ == '__main__':
    import json
    import cut_street as cs
    B = np.asarray(Image.open(cs.GROUND).convert('RGB'))
    locked = np.zeros((cs.GH, cs.GW), bool)
    for x0, y0, x1, y1 in (cs.LOCK_VILLAGE, cs.LOCK_YARD):
        locked[y0:y1, x0:x1] = True
    inside = ndimage.distance_transform_edt(locked)
    a = np.where(locked, np.clip(1.0 - inside / cs.BAND, 0.0, 1.0), 1.0)
    a = a * a * (3 - 2 * a)
    vb = json.load(open(os.path.join(GAME, 'data', 'levels', 'village_b.json')))
    os.makedirs(os.path.join(GAME, 'build', 'street'), exist_ok=True)
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(GAME, 'build', 'street', '_snow_path_check.png')
    check(B, a, cs.OFFSET, out, vb['walk'])
    print('wrote', out)
