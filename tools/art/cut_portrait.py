"""Cut a dialogue portrait out of a flat-background drawing (ChatGPT sheets have a flat grey or white backdrop).

  python tools/art/cut_portrait.py <drawing> <out.png> <left> <top> <right> <bottom> [tolerance]

Flood-fills the backdrop from every border pixel (so colours inside the outline that match the backdrop stay),
softens the edge where the drawing's ink meets the backdrop, then crops to the box. The bottom of the box is
left solid: portraits stand on the bottom edge of the screen and run off it.
"""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

src, out = sys.argv[1], sys.argv[2]
box = tuple(int(v) for v in sys.argv[3:7])
tol = int(sys.argv[7]) if len(sys.argv) > 7 else 28

im = Image.open(src).convert('RGB')
w, h = im.size
marker = (255, 0, 255)
work = im.copy()
seeds = [(x, 0) for x in range(0, w, 16)] + [(x, h - 1) for x in range(0, w, 16)] + \
        [(0, y) for y in range(0, h, 16)] + [(w - 1, y) for y in range(0, h, 16)]
back = im.getpixel((4, 4))
for s in seeds:
    if max(abs(a - b) for a, b in zip(im.getpixel(s), back)) > tol:
        continue                                              # the drawing itself reaches this border (a chest running off the bottom)
    if work.getpixel(s) != marker:
        ImageDraw.floodfill(work, s, marker, thresh=tol)
mask = Image.eval(ImageChops.difference(work, Image.new('RGB', work.size, marker)).convert('L'), lambda v: 255 if v > 8 else 0)
# soften the fringe: pixels still close to the backdrop colour fade out over a 2 px band
bg = im.getpixel((4, 4))
near = Image.eval(ImageChops.difference(im, Image.new('RGB', im.size, bg)).convert('L'), lambda v: min(255, v * 6))
edge = mask.filter(ImageFilter.MinFilter(5))
alpha = ImageChops.lighter(edge, ImageChops.multiply(mask, near))
alpha = alpha.filter(ImageFilter.GaussianBlur(0.6))
rgba = im.copy(); rgba.putalpha(alpha)
rgba = rgba.crop(box)
rgba.save(out)
print('portrait', out, rgba.size)
