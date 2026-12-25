"""The village's portraits for the talk box, out of their drawn sheets (24 Dec 2026): the chief (elder), the mother, the sick child, the merchant.
  python tools/art/cut_villager_portraits.py <folder with the sheets> [realesrgan-ncnn-vulkan.exe]
Their fur is almost the backdrop's grey, so cut_portrait.py's fill runs into it: here the ink lines are the border, with their small gaps closed."""
import os, subprocess, sys, tempfile
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd
OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art', 'ui', 'portraits')); H = 740
LINES = {'elder': [((336, 150), (346, 142), (360, 135), (376, 130)), ((450, 131), (468, 130))]}      # his hair has no outline beside the broken horn: the ink goes on there
WHO = {'elder': ('elder_sheet', (232, 112, 552, 388)), 'mother': ('yeti_mother_sheet', (186, 118, 546, 428)), 'child': ('yeti_child_sheet', (167, 160, 467, 418)), 'merchant': ('villager_round_sheet', (188, 70, 588, 414))}


def cut(im, gap=4):
    """The backdrop is a neutral grey, their light fur a warm one: that and the ink tell them apart."""
    a = np.asarray(im.convert('RGB')).astype(float); soft = np.stack([nd.uniform_filter(a[..., c], 9) for c in range(3)], 2); bg = np.median(np.concatenate([a[:6].reshape(-1, 3), a[: a.shape[0] // 4, :6].reshape(-1, 3)]), 0); off = np.abs(soft - bg).max(2); lum = a.mean(2); warm = (soft[..., 0] - soft[..., 2]) - (bg[0] - bg[2])
    ink = nd.binary_dilation(lum < 125, iterations=gap); free = (off < 11) & (warm < 5) & ~ink; lab, _ = nd.label(free); h = int(a.shape[0] * .93); edge = np.unique(np.concatenate([lab[0], lab[:h, 0], lab[:h, -1]])); out = np.isin(lab, edge[edge > 0])
    size = nd.sum(free, lab, range(1, lab.max() + 1)); low = np.unique(lab[-1]); out |= np.isin(lab, [k for k in low if k and size[k - 1] > 400 and warm[lab == k].mean() < 2.5])        # (what shows between an arm and the belly, down at the edge)
    out = nd.binary_dilation(out, iterations=gap + 2) & (lum > 140) & ((np.abs(a - bg).max(2) < 34)); solid = nd.binary_closing(~out, iterations=2); lab, n = nd.label(solid); size = nd.sum(solid, lab, range(1, n + 1)); solid = lab == 1 + int(np.argmax(size)); holes = nd.binary_fill_holes(solid) & ~solid; lab, n = nd.label(holes)
    for k in range(1, n + 1):
        if (lab == k).sum() < 900: solid[lab == k] = True
    alpha = Image.fromarray((solid * 255).astype('uint8')).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(.8)); im = im.convert('RGBA'); im.putalpha(alpha); return im


if __name__ == '__main__':
    sheets, esr = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else r'~\Tools\realesrgan\realesrgan-ncnn-vulkan.exe'; t = tempfile.mkdtemp()
    for n, (sheet, box) in WHO.items():
        i, u = os.path.join(t, n + '.png'), os.path.join(t, n + '_x4.png'); Image.open(os.path.join(sheets, sheet + '.png')).convert('RGB').crop(box).save(i); subprocess.run([esr, '-i', i, '-o', u, '-n', 'realesrgan-x4plus-anime', '-s', '4'], check=True, capture_output=True, cwd=os.path.dirname(esr))
        im = Image.open(u).convert('RGB'); k = im.height / H; d = ImageDraw.Draw(im); [d.line([(x * k, y * k) for x, y in l], fill=(16, 16, 18), width=round(3.2 * k), joint='curve') for l in LINES.get(n, [])]; im = cut(im); im = im.resize((round(im.width * H / im.height), H), Image.LANCZOS); im.save(os.path.join(OUT, n + '.png')); print(n, im.size)
