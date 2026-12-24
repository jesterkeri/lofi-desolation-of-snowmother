"""The painting below the square (21 Dec 2026).

Below the square's painting only the street's was painted (world x 1920 and up), so the camera could not follow Lofi
down on the square's lower snow. ChatGPT painted the empty corner (world x 0..2000,
y 2048..2816) from `art_3d/street/below_square_canvas.png` (world x 0..2304, y 1280..2816 with the corner in flat grey;
prompt in VILLAGE_STREET_PLAN.md). a belt of pines below the snow field, so the floor stays where it is (y 2000).

 1. line the painting up with the canvas: one affine map fitted from patches of the painted parts (as the street,
 tools/art/register_street.py), after a 4x Real-ESRGAN upscale brought to the canvas's 2304 x 1536
 2. colours: shifted toward the real paintings where they meet, faded out over ~150 px into the new part
 3. the layer: opaque in the empty corner, fading over the square's bottom edge (y 2000..2048, below his floor) and
 over the street's smeared left edge (x 2000..2120)
 4. trees whose tops reach up near his floor are cut out as their own pieces, sorted at their trunks, so he walks
 behind them (TREES; none until the tree belt is painted)

 python tools/art/cut_below.py [painting] -> art/world/below/*, data/levels/below.json, build/below/_check.png
"""
import json, os, subprocess, sys
import numpy as np
from PIL import Image
from scipy import ndimage

GAME = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CLAY = r'../art_sources'
STREET = os.path.join(CLAY, 'art_3d', 'street')
CANVAS = os.path.join(STREET, 'below_square_canvas.png')            # 1536 x 1024, what ChatGPT got
CANVAS_FULL = os.path.join(STREET, 'below_square_canvas_full.png')  # 2304 x 1536 game px
ESRGAN = r'~\Tools\realesrgan\realesrgan-ncnn-vulkan.exe'
OUT = os.path.join(GAME, 'art', 'world', 'below')
RES = 'res://art/world/below/'
CHECK = os.path.join(GAME, 'build', 'below')
ORIGIN = (0, 1280)                       # the canvas's top-left in the world
CW, CH = 2304, 1536
EMPTY_X1, EMPTY_Y0 = 2000, 2048          # the painted-in corner: world x 0..2000, y 2048..
FADE_Y0 = 2000                           # fades in over the square's bottom edge from here (his floor ends at 2000)
# on the right it ends along a seam through this band, where the new painting and the street's look most alike (the
# forest version repainted the street's pines there, so a straight fade left half see-through branches over the snow)
SEAM_BAND = (1990, 2280)
SEAM_FEATHER = 10.0
LAYER = (0, FADE_Y0, CW, ORIGIN[1] + CH)        # the layer's box in the world
# His floor runs on down to the forest's edge (the forest version starts 60..150 px below where the square's floor
# ended): per column, the first tree or rock below the square's floor, less a margin, so no tree top rises over his
# feet and nothing has to be cut out to sort in front of him
EDGE_X = (300, 2620)                     # along the square's lower edge (its floor: x 280..2702 at y 2000)
EDGE_TOP = 1985                          # the strip's top, a little inside the square's floor so the two merge
EDGE_MARGIN = 16
DARK = 115                               # tree or rock: darker than any snow shading


def grad(a):
    g = a.mean(2) if a.ndim == 3 else a
    return np.hypot(ndimage.sobel(g, 1), ndimage.sobel(g, 0))


def fit_affine(src):
    """painting(x, y) = A @ (x, y, 1), canvas -> painting, in 1536 px, from patches of the painted (not grey) parts."""
    can = np.asarray(Image.open(CANVAS).convert('RGB')).astype(float)
    pnt = np.asarray(Image.open(src).convert('RGB').resize((1536, 1024), Image.LANCZOS)).astype(float)
    grey = (np.abs(can - 128).max(axis=2) < 6)
    grey = ndimage.binary_dilation(grey, iterations=6)
    GA, GB = grad(can), grad(pnt)
    pts, R, S = [], 20, 80
    for y0 in range(8, 1024 - S - 8, 32):
        for x0 in range(8, 1536 - S - 8, 32):
            if grey[y0:y0 + S, x0:x0 + S].any():
                continue
            a = GA[y0:y0 + S, x0:x0 + S]
            if a.std() < 6:
                continue
            best = None
            for dy in range(-R, R + 1, 2):
                for dx in range(-R, R + 1, 2):
                    if y0 + dy < 0 or x0 + dx < 0 or y0 + dy + S > 1024 or x0 + dx + S > 1536:
                        continue
                    b = GB[y0 + dy:y0 + dy + S, x0 + dx:x0 + dx + S]
                    c = np.corrcoef(a.ravel(), b.ravel())[0, 1]
                    if best is None or c > best[0]:
                        best = (c, dx, dy)
            if best and best[0] > 0.4:
                pts.append((x0 + S / 2, y0 + S / 2, x0 + S / 2 + best[1], y0 + S / 2 + best[2]))
    P = np.array(pts)
    src_p, dst = P[:, :2], P[:, 2:4]
    keep = np.ones(len(P), bool)
    for _ in range(4):
        X = np.hstack([src_p[keep], np.ones((keep.sum(), 1))])
        A, *_ = np.linalg.lstsq(X, dst[keep], rcond=None)
        res = np.linalg.norm(np.hstack([src_p, np.ones((len(src_p), 1))]) @ A - dst, axis=1)
        keep = res < max(2.5, np.percentile(res[keep], 80))
    return A.T, len(P), int(keep.sum()), float(np.median(res[keep])), float(res[keep].max())


def _seam_alpha(O, P, wx, wy):
    """1 left of a seam down through SEAM_BAND, 0 right of it, a soft edge across it. The seam (one x per row, moving at
    most 2 px a row) follows where the two pictures differ least, found by dynamic programming."""
    bx0, bx1 = SEAM_BAND[0] - ORIGIN[0], SEAM_BAND[1] - ORIGIN[0]
    y0 = FADE_Y0 - ORIGIN[1]
    diff = ndimage.gaussian_filter(np.abs(O - P).mean(axis=2), 3)[y0:, bx0:bx1]
    h, w = diff.shape
    cost = diff.copy()
    back = np.zeros((h, w), np.int32)
    for y in range(1, h):
        prev = cost[y - 1]
        best = np.full(w, np.inf); arg = np.zeros(w, np.int32)
        for dx in (-2, -1, 0, 1, 2):
            sh = np.roll(prev, dx)
            if dx > 0: sh[:dx] = np.inf
            if dx < 0: sh[dx:] = np.inf
            better = sh < best
            best[better] = sh[better]; arg[better] = (np.arange(w) - dx)[better]
        cost[y] += best; back[y] = arg
    seam = np.zeros(h, np.int32)
    seam[-1] = int(np.argmin(cost[-1]))
    for y in range(h - 1, 0, -1):
        seam[y - 1] = back[y, seam[y]]
    sx = np.full(O.shape[0], float(SEAM_BAND[0]))
    sx[y0:] = seam + SEAM_BAND[0]
    sx[:y0] = sx[y0]
    sx = ndimage.gaussian_filter1d(sx, 4)
    return smooth((sx[wy - ORIGIN[1]] - wx) / (2 * SEAM_FEATHER) + 0.5)


def _world():
    W = Image.new('RGBA', (3072 + 1920, 2816), (20, 24, 32, 255))
    W.alpha_composite(Image.open(os.path.join(GAME, 'art', 'world', 'village_b', 'ground.png')).convert('RGBA'), (0, 0))
    W.alpha_composite(Image.open(os.path.join(GAME, 'art', 'world', 'street', 'ground.png')).convert('RGBA'), (1920, 768))
    W.alpha_composite(Image.open(os.path.join(OUT, 'ground.png')).convert('RGBA'), (LAYER[0], LAYER[1]))
    return W


def _forest_edge():
    """The floor strip from the square's lower edge down to the forest: a polygon in world px."""
    y0, y1 = EDGE_TOP, 2500
    W = np.asarray(_world().crop((0, y0, EDGE_X[1] + 40, y1)).convert('RGB')).astype(float)
    lum = W @ np.array([0.299, 0.587, 0.114])
    dark = ndimage.binary_opening(lum < DARK, structure=np.ones((3, 3)))
    dark[:2000 - y0] = False                   # (the square's own floor is as it was)
    first = np.where(dark.any(axis=0), dark.argmax(axis=0), y1 - y0) + y0
    xs = list(range(EDGE_X[0], EDGE_X[1] + 1, 16))
    col = np.array([first[max(0, x - 24):x + 24].min() for x in xs], float)   # gaps between trees don't make inlets
    edge = np.maximum(ndimage.minimum_filter1d(col, 3) - EDGE_MARGIN, 2000.0)
    pts = [[float(EDGE_X[0]), float(EDGE_TOP)]] + [[float(x), float(e)] for x, e in zip(xs, edge)] + \
          [[float(EDGE_X[1]), float(EDGE_TOP)]]
    out = [pts[0]]                              # drop points on straight runs
    for k in range(1, len(pts) - 1):
        if abs(pts[k][1] - out[-1][1]) > 2 or abs(pts[k + 1][1] - pts[k][1]) > 2:
            out.append(pts[k])
    out.append(pts[-1])
    print('forest edge: floor down to y %.0f .. %.0f' % (edge.min(), edge.max()))
    return out


def smooth(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3 - 2 * t)


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else None
    if src is None:
        for v in (3, 2, 1):
            p = os.path.join(STREET, 'below_square_paint_v%d.webp' % v)
            if os.path.exists(p):
                src = p
                break
    os.makedirs(OUT, exist_ok=True); os.makedirs(CHECK, exist_ok=True)
    A, n, kept, med, worst = fit_affine(src)
    print('affine (canvas -> painting, 1536 px):', np.round(A, 4).tolist(), 'patches', n, 'kept', kept,
          'median residual %.1f px, worst %.1f px' % (med, worst))
    up = os.path.splitext(src)[0] + '_x4anime.png'
    if not os.path.exists(up):
        subprocess.run([ESRGAN, '-i', src, '-o', up, '-n', 'realesrgan-x4plus-anime', '-s', '4'], check=True)
    big = Image.open(up).convert('RGB').resize((CW, CH), Image.LANCZOS)
    PAD = 96
    padded = Image.fromarray(np.pad(np.asarray(big), ((PAD, PAD), (PAD, PAD), (0, 0)), mode='edge'))
    k = CW / 1536.0
    a, b, c = A[0]; d, e, f = A[1]
    warped = padded.transform((CW, CH), Image.AFFINE, (a, b, c * k + PAD, d, e, f * k + PAD), resample=Image.BICUBIC)
    P = np.asarray(warped).astype(np.float32)
    O = np.asarray(Image.open(CANVAS_FULL).convert('RGB')).astype(np.float32)
    # the known (painted) parts and the colour correction toward them, carried into the new part
    ys, xs = np.mgrid[0:CH, 0:CW]
    wx, wy = xs + ORIGIN[0], ys + ORIGIN[1]
    empty = (wx < EMPTY_X1) & (wy >= EMPTY_Y0)
    known = ~ndimage.binary_dilation(empty, iterations=4)
    # only where the painting still shows what was there (the forest version repainted the street's pines on the right)
    same = ndimage.gaussian_filter(np.abs(O - P).mean(axis=2), 6) < 24
    known &= same
    D = np.zeros_like(P)
    w = ndimage.gaussian_filter(known.astype(np.float32), 24) + 1e-6
    for ch in range(3):
        D[..., ch] = ndimage.gaussian_filter(np.where(known, O[..., ch] - P[..., ch], 0), 24) / w
    dist, (iy, ix) = ndimage.distance_transform_edt(~known, return_indices=True)
    Dn = D[iy, ix]
    fade = np.exp(-dist / 150.0)[..., None]
    col = np.clip(np.where(known[..., None], P + D, P + fade * Dn), 0, 255)
    print('colour correction where it meets the paintings: mean %.1f levels' % np.abs(Dn[(dist > 0) & (dist < 40)]).mean())
    # the layer's alpha: opaque in the corner, fading in over the square's bottom edge and out over the street's edge
    alpha = np.minimum(smooth((wy - FADE_Y0) / float(EMPTY_Y0 - FADE_Y0)), _seam_alpha(O, col, wx, wy))
    lx0, ly0, lx1, ly1 = LAYER
    cy0, cy1, cx0, cx1 = ly0 - ORIGIN[1], ly1 - ORIGIN[1], lx0 - ORIGIN[0], lx1 - ORIGIN[0]
    rgba = np.dstack([col[cy0:cy1, cx0:cx1], alpha[cy0:cy1, cx0:cx1] * 255]).astype(np.uint8)
    Image.fromarray(rgba).save(os.path.join(OUT, 'ground.png'))
    props = []
    walk = _forest_edge()
    data = {'ground': RES + 'ground.png', 'top_left': [lx0, ly0], 'size': [lx1 - lx0, ly1 - ly0], 'props': props, 'fx': {},
            'walk': walk,
            'covers': [0, 0, 3072, ORIGIN[1] + CH],          # with it, the square's painting reaches down to here
            'source': os.path.relpath(src, CLAY).replace('\\', '/')}
    json.dump(data, open(os.path.join(GAME, 'data', 'levels', 'below.json'), 'w'), indent=1)
    # check: the world from x 0..3072, y 1280..2816 with the square, the street and the new layer
    W = Image.new('RGBA', (3072 + 1920, 2816), (20, 24, 32, 255))
    W.alpha_composite(Image.open(os.path.join(GAME, 'art', 'world', 'village_b', 'ground.png')).convert('RGBA'), (0, 0))
    W.alpha_composite(Image.open(os.path.join(GAME, 'art', 'world', 'street', 'ground.png')).convert('RGBA'), (1920, 768))
    W.alpha_composite(Image.open(os.path.join(OUT, 'ground.png')).convert('RGBA'), (lx0, ly0))
    from PIL import ImageDraw
    ImageDraw.Draw(W).line([tuple(p) for p in walk + [walk[0]]], fill=(255, 170, 40, 255), width=4)
    W.crop((0, 1280, 3072, 2816)).convert('RGB').resize((1536, 768), Image.LANCZOS).save(os.path.join(CHECK, '_check.png'))
    json.dump({'source': src, 'affine_canvas_to_painting_1536px': np.round(A, 6).tolist(), 'patches': n, 'kept': kept,
               'median_residual_px_1536': round(med, 2), 'worst_residual_px_1536': round(worst, 2)},
              open(os.path.join(CHECK, 'register.json'), 'w'), indent=1)
    print('BELOW CUT ->', os.path.join(OUT, 'ground.png'), rgba.shape)


if __name__ == '__main__':
    main()
