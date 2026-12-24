"""The healing flask's button picture, in the chalk of his HUD kit: the hide
pouch from his own prop sheet (CLAY art_reference/cast/props_sheet.png) with the cross of the healing light cut into it.
 python tools/art/flask_icon.py <CLAY folder> -> art/ui/hud/kit/icon_flask.png"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

clay = sys.argv[1]
S = 460
sheet = Image.open(os.path.join(clay, 'art_reference', 'cast', 'props_sheet.png')).convert('RGB')
k = sheet.size[0] / 1500
c = sheet.crop([int(v * k) for v in (212, 812, 422, 980)]).resize((840, 672), Image.LANCZOS)
a = np.asarray(c).astype(int)
lum = a.mean(2)
grey = np.abs(a - a[4, 700]).max(2) < 30                                # the sheet's flat grey
def spread(seeds, inside):                                              # flood fill, whole steps at a time
    on = np.zeros(inside.shape, bool)
    for y, x in seeds:
        on[y, x] = inside[y, x]
    while True:
        n = on.copy()
        n[1:] |= on[:-1]; n[:-1] |= on[1:]; n[:, 1:] |= on[:, :-1]; n[:, :-1] |= on[:, 1:]
        n &= inside
        if (n == on).all():
            return on
        on = n
body = spread([(430, 480)], ~grey)                                      # the pouch with its strap, without the spear beside it
ink = np.asarray(Image.fromarray(((lum < 78) & body).astype('uint8') * 255).filter(ImageFilter.MaxFilter(3))) > 0
rim = body & ~(np.asarray(Image.fromarray(body.astype('uint8') * 255).filter(ImageFilter.MinFilter(13))) > 0)      # its outline goes, the inner lines stay as cuts
al = (body & ~ink & ~(rim & (lum < 110))).astype(float) * 255
ys, xs = np.where(body)
box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
al = Image.fromarray(al.astype('uint8')).crop(box)
f = min(S * 0.98 / al.size[0], S * 0.98 / al.size[1])
al = al.resize((int(al.size[0] * f), int(al.size[1] * f)), Image.LANCZOS)
can = Image.new('L', (S, S), 0)
can.paste(al, ((S - al.size[0]) // 2, (S - al.size[1]) // 2))
# the cross
plus = Image.open('art/fx/heal/plus.png').convert('RGBA').crop((0, 0, 128, 128)).split()[3]
plus = plus.point(lambda v: 255 if v > 150 else 0)
b = plus.getbbox()
plus = plus.crop(b).resize((168, 168), Image.LANCZOS)
hole = Image.new('L', (S, S), 0)
hole.paste(plus, (int(S * 0.605) - 84, int(S * 0.615) - 84))
# the kit's chalk: the cracks of its health bar
chalk = np.asarray(Image.open('art/ui/hud/kit/fill_health.png').convert('L').resize((900, 330)).crop((120, 0, 120 + S, 330)).resize((S, S))).astype(float)
worn = np.clip((chalk - np.percentile(chalk, 5)) / 18.0, 0, 1)
out = np.asarray(can).astype(float) * (1 - np.asarray(hole) / 255.0) * worn
img = Image.merge('RGBA', [Image.new('L', (S, S), 255)] * 3 + [Image.fromarray(out.astype('uint8'))])
img = img.crop(img.getbbox())
img.save('art/ui/hud/kit/icon_flask.png')
print('icon_flask', img.size)
