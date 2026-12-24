"""The dodge roll's icon for the phone button, the HUD and the menu: the kit's own little man (art/ui/hud/kit/icon_sprint.png) tumbling head over
heels, and the kit's own arrow bent round him.
 python tools/art/make_roll_icon.py [try] -> art/ui/hud/kit/icon_roll.png"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd
G = './'
kit = Image.open(G + 'art/ui/hud/kit/icon_sprint.png').convert('RGBA'); W, H = kit.size
a = np.asarray(kit)[..., 3].astype(float) / 255
lab, n = nd.label(nd.binary_dilation(a > .3, iterations=4)); size = nd.sum(a > .3, lab, range(1, n + 1)); box = nd.find_objects(lab)
parts = sorted(((size[i], i + 1, box[i]) for i in range(n)), reverse=True)[:6]
arrow_id = next(i for s, i, b in parts if b[1].start > W * .62); strokes = [i for s, i, b in parts if b[0].start > H * .78]
man = a * (lab > 0) * ~np.isin(lab, [arrow_id, *strokes]); man[int(H * .8):] *= (lab[int(H * .8):] == parts[0][1])
ab = box[arrow_id - 1]; arrow = (a * (lab == arrow_id))[ab]                                   # shaft on the left, head on the right
S = 420


def make(angle, start=-168, end=52, R=158, thick=.66, fig=236):
    ys, xs = np.nonzero(man > .3); m = Image.fromarray((man * 255).astype(np.uint8)).crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
    m = m.rotate(-angle, expand=True, resample=Image.BICUBIC); m = m.crop(m.point(lambda v: 255 if v > 60 else 0).getbbox())
    k = fig / max(m.width, m.height); m = m.resize((round(m.width * k), round(m.height * k)), Image.LANCZOS)
    out = np.zeros((S, S)); x, y = (S - m.width) // 2, (S - m.height) // 2 + 6; out[y:y + m.height, x:x + m.width] = np.asarray(m) / 255
    # the arrow along a circle: its head keeps its length, the shaft is repeated as long as the way round is
    yy, xx = np.mgrid[0:S, 0:S].astype(float); dx, dy = xx - S / 2, yy - S / 2; r = np.hypot(dx, dy); th = np.degrees(np.arctan2(dy, dx))
    th = (th - start) % 360 + start
    along = np.radians(end - th) * R / thick                                                  # px back from the tip, in the arrow's own size
    across = (r - R) / thick
    h, w = arrow.shape; head = 78; shaft = w - head - 6
    u = np.where(along < head, w - 1 - along, w - 1 - head - ((along - head) % (2 * shaft)))
    over = (along - head) % (2 * shaft); u = np.where(along < head, u, np.where(over < shaft, w - 1 - head - over, w - 1 - head - (2 * shaft - over)))
    arc = nd.map_coordinates(arrow, [across + h / 2, u], order=1, cval=0) * (th <= end + .5) * (along >= -2)
    fade = np.clip((th - start) / 26, 0, 1); keep = np.abs(across) < 4 + fade * 200                      # the tail runs out to a point
    out = np.maximum(out * (nd.gaussian_filter((arc > .4).astype(float), 5) < .06), arc * keep)
    lb, k_ = nd.label(out > .25); big = nd.sum(out > .25, lb, range(1, k_ + 1)); out *= nd.binary_dilation(np.isin(lb, 1 + np.nonzero(big > 260)[0]), iterations=2)       # stray specks
    return Image.fromarray(np.dstack([np.full((S, S, 3), 255, np.uint8), (np.clip(nd.gaussian_filter(out, .6), 0, 1) * 255).astype(np.uint8)]))


if 'try' in sys.argv:
    v = Image.new('RGBA', (4 * 330, 390), (30, 33, 40, 255))
    for i, kw in enumerate((dict(angle=110), dict(angle=135), dict(angle=150, fig=226), dict(angle=95, fig=230))):
        im = make(**kw); v.alpha_composite(im.resize((290, 290), Image.LANCZOS), (i * 330 + 15, 8)); v.alpha_composite(im.resize((54, 54), Image.LANCZOS), (i * 330 + 130, 318))
    v.convert('RGB').save(G + 'build/road/_roll_icon.jpg', quality=93)
else:
    make(128).save(G + 'art/ui/hud/kit/icon_roll.png'); print('icon', S)
