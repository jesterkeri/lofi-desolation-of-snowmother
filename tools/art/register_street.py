"""The village street's painting, lined up with Astra's 3D (20 Dec 2026).

ChatGPT's paint-over of Astra's street blockout (`CLAY_Hackathon_III/art_3d/street/street_paintover_v1.webp`, 1536 x 1024)
keeps every object, but the whole picture comes back about 1% off: shifted left and stretched about 2% taller. Collision
comes from the 3D, so the painting is put back onto the 3D first:
  1. upscale it 4x with Real-ESRGAN (anime model, as the yard) and bring it to the game's 3072 x 2048
  2. fit one affine map from many small patches (gradient correlation, blockout vs painting) and warp the painting
  3. colours: over the square's and yard's strips (which ChatGPT repainted) the painting is shifted toward their real
     colours by a smooth correction, which fades out over ~150 px into the street. The repainted strips are KEPT: in the
     game the street ground fades out over them (tools/art/cut_street.py, "band"), so the street cross-fades into the
     square and the yard instead of meeting them at a line

  python tools/art/register_street.py
     -> CLAY_Hackathon_III/art_3d/street/street_ground_3072.png, build/street/_register_check.png, build/street/register.json
"""
import json, os, subprocess, sys
import numpy as np
from PIL import Image
from scipy import ndimage

GAME = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CLAY = r'../art_sources'
SRC = os.path.join(CLAY, 'art_3d', 'street', 'street_paintover_v1.webp')
BLOCK = os.path.join(CLAY, 'art_3d', 'astra', 'village_street', 'out', 'locked_canvas_preview.png')
CANVAS = os.path.join(CLAY, 'art_3d', 'street', 'street_canvas_clean.png')
OUT = os.path.join(CLAY, 'art_3d', 'street', 'street_ground_3072.png')
UP = os.path.join(CLAY, 'art_3d', 'street', 'street_paintover_v1_x4anime.png')
ESRGAN = r'~\Tools\realesrgan\realesrgan-ncnn-vulkan.exe'
CHECK = os.path.join(GAME, 'build', 'street')
GW, GH = 3072, 2048
# the parts of the tile the square and the yard already paint (tile game px): the village frame's bottom-right corner
# and the yard frame's bottom strip
LOCK_VILLAGE = (0, 0, 1152, 1280)
LOCK_YARD = (0, 0, GW, 320)


def grad(a):
    g = a.mean(2) if a.ndim == 3 else a
    gx = ndimage.sobel(g, 1); gy = ndimage.sobel(g, 0)
    return np.hypot(gx, gy)


def locked_mask():
    m = np.zeros((GH, GW), bool)
    for x0, y0, x1, y1 in (LOCK_VILLAGE, LOCK_YARD):
        m[y0:y1, x0:x1] = True
    return m


def fit_affine():
    """Fit painting(x, y) = A @ (x, y, 1) from patch shifts, at 1536 x 1024 (blockout -> painting)."""
    blk = np.asarray(Image.open(BLOCK).convert('RGB').resize((1536, 1024), Image.LANCZOS)).astype(float)
    pnt = np.asarray(Image.open(SRC).convert('RGB')).astype(float)
    GA, GB = grad(blk), grad(pnt)
    lock = locked_mask()[::2, ::2]
    pts, R = [], 28
    for y0 in range(200, 1024 - 96, 40):
        for x0 in range(40, 1536 - 96, 40):
            if lock[y0:y0 + 96, x0:x0 + 96].mean() > 0.2:
                continue
            a = GA[y0:y0 + 96, x0:x0 + 96]
            if a.std() < 6:                                   # plain snow: nothing to match
                continue
            best = None
            for dy in range(-R, R + 1, 2):
                for dx in range(-R, R + 1, 2):
                    if y0 + dy < 0 or x0 + dx < 0 or y0 + dy + 96 > 1024 or x0 + dx + 96 > 1536:
                        continue
                    b = GB[y0 + dy:y0 + dy + 96, x0 + dx:x0 + dx + 96]
                    c = np.corrcoef(a.ravel(), b.ravel())[0, 1]
                    if best is None or c > best[0]:
                        best = (c, dx, dy)
            if best and best[0] > 0.35:
                pts.append((x0 + 48, y0 + 48, x0 + 48 + best[1], y0 + 48 + best[2], best[0]))
    P = np.array(pts)
    src, dst = P[:, :2], P[:, 2:4]
    keep = np.ones(len(P), bool)
    for _ in range(4):                                       # least squares, dropping the worst matches each round
        X = np.hstack([src[keep], np.ones((keep.sum(), 1))])
        A, *_ = np.linalg.lstsq(X, dst[keep], rcond=None)
        res = np.linalg.norm(np.hstack([src, np.ones((len(src), 1))]) @ A - dst, axis=1)
        keep = res < max(3.0, np.percentile(res[keep], 80))
    return A.T, len(P), int(keep.sum()), float(np.median(res[keep])), float(res[keep].max())


def main():
    os.makedirs(CHECK, exist_ok=True)
    A, n, kept, med, worst = fit_affine()
    print('affine (blockout -> painting, 1536 px):', np.round(A, 4).tolist(), 'patches', n, 'kept', kept,
          'median residual %.1f px, worst %.1f px' % (med, worst))
    if not os.path.exists(UP):
        subprocess.run([ESRGAN, '-i', SRC, '-o', UP, '-n', 'realesrgan-x4plus-anime', '-s', '4'], check=True)
    big = Image.open(UP).convert('RGB').resize((GW, GH), Image.LANCZOS)
    # the painting's edges are carried outward first, so the warp never pulls in black past its border
    PAD = 96
    padded = Image.fromarray(np.pad(np.asarray(big), ((PAD, PAD), (PAD, PAD), (0, 0)), mode='edge'))
    # PIL's affine transform maps OUTPUT (blockout, game px) to INPUT (painting, game px); the fit is in 1536 px
    a, b, c = A[0]; d, e, f = A[1]
    warped = padded.transform((GW, GH), Image.AFFINE, (a, b, c * 2 + PAD, d, e, f * 2 + PAD), resample=Image.BICUBIC)
    P = np.asarray(warped).astype(np.float32)
    O = np.asarray(Image.open(CANVAS).convert('RGB')).astype(np.float32)
    M = locked_mask()
    # smooth colour correction from the locked strips, carried outward and faded over ~150 px
    D = np.zeros_like(P)
    w = ndimage.gaussian_filter(M.astype(np.float32), 24) + 1e-6
    for ch in range(3):
        D[..., ch] = ndimage.gaussian_filter(np.where(M, O[..., ch] - P[..., ch], 0), 24) / w
    dist, (iy, ix) = ndimage.distance_transform_edt(~M, return_indices=True)
    Dn = D[iy, ix]
    fade = np.exp(-dist / 150.0)[..., None]
    out = np.clip(np.where(M[..., None], P + D, P + fade * Dn), 0, 255)
    Image.fromarray(out.astype(np.uint8)).save(OUT)
    # checks: the seam band before/after, and the warp against the blockout
    blk = np.asarray(Image.open(BLOCK).convert('RGB')).astype(np.float32)
    band = (dist > 0) & (dist < 40)
    print('colour correction next to the square and yard: mean %.1f levels (fades out over ~150 px)' % np.abs(Dn[band]).mean())
    chk = Image.blend(Image.fromarray(blk.astype(np.uint8)), Image.fromarray(out.astype(np.uint8)), 0.5).resize((1536, 1024), Image.LANCZOS)
    chk.save(os.path.join(CHECK, '_register_check.png'))
    json.dump({'affine_blockout_to_painting_1536px': np.round(A, 6).tolist(), 'patches': n, 'kept': kept,
               'median_residual_px_1536': round(med, 2), 'worst_residual_px_1536': round(worst, 2)},
              open(os.path.join(CHECK, 'register.json'), 'w'), indent=1)
    print('STREET REGISTERED ->', OUT)


if __name__ == '__main__':
    main()
