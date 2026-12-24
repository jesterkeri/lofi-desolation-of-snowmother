"""The save fires, burning. The rings on Level 1's road are painted
cold; in the village the fire itself is painted: flames, embers, glowing wood, warm stones, and the moving flame plays on top of it.
So each ring gets a burning picture of its own: the chief's painted fire (art/world/village_b/ground.png) set into it, and the ring's own
stones lit from inside. scripts/story/save_fire.gd lays it over the cold ring when Lofi lights it.

 python tools/art/light_fires.py -> art/world/road/props/fire_lit_<id>.png + data/levels/road_fires.json, build/road/_fires.jpg
"""
import json, os
import numpy as np
from PIL import Image
from scipy import ndimage as nd
Image.MAX_IMAGE_PIXELS = None
G = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
RES = 'res://art/world/road/props/'
# the chief's fire: the middle of the bed of embers and the foot of the flame (world px = village px)
BED, FOOT = (1533, 1397), (1535, 1404)
TIP = 74                                                     # how far the painted flame reaches above the bed's middle
# the cold rings: which picture, where it lies in the world, the bed's middle and half size, the box of the whole ring round it
RINGS = {'snowfield': ('snowfield', (4224, 384), (6331, 1635), (80, 39), (-124, -78, 124, 92)),
         'camp': ('last_clearing', (8832, -992), (11391, 312), (80, 41), (-124, -78, 124, 94))}
SORT = {'snowfield': 1724.0, 'camp': 402.0}                  # the front edge of the ring


def smooth(a):
    a = np.clip(a, 0, 1); return a * a * (3 - 2 * a)


def main():
    vil = np.asarray(Image.open(os.path.join(G, 'art/world/village_b/ground.png')).convert('RGB')).astype(np.float32)
    out, views = {}, []
    for name, (pic, (ox, oy), (cx, cy), (rx, ry), (x0, y0, x1, y1)) in RINGS.items():
        ground = Image.open(os.path.join(G, 'art/world/road', pic + '.png')).convert('RGB')
        X, Y, W, H = cx + x0, cy + y0, x1 - x0, y1 - y0
        cold = np.asarray(ground.crop((X - ox, Y - oy, X - ox + W, Y - oy + H))).astype(np.float32)
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32); u, v = (xx + x0), (yy + y0)                       # px from the bed's middle
        r = np.hypot(u / rx, v / ry); ring = np.hypot(u / 119, (v - 20) / 68)                              # 1 = the bed's edge; 1 = the outer edge of the stones
        # what is stone and what is bed: inside the ring the wood and ash are dark or brown, the stones light and blue
        lum = cold.mean(2); blue = cold[..., 2] - cold[..., 0]
        bed = (r < 1.06) & ~((lum > 92) & (blue > 8))
        bed = nd.binary_fill_holes(nd.binary_closing(bed, iterations=4) & (r < 1.06)); bed = nd.binary_opening(bed, iterations=2)
        inside = nd.gaussian_filter(bed.astype(np.float32), 1.0)
        far = nd.distance_transform_edt(~bed)                                                              # px from the bed, for the light on the stones
        # its own wood, glowing: brightest in the middle, warm to the edge
        lit = cold * np.array([1.5, 1.02, .66]) + np.array([112, 46, 4]) * np.exp(-(r / .62) ** 2)[..., None] + np.array([30, 11, 0])
        # the chief's flames, embers and burning wood in the middle of it, melting into the ring's own wood
        k = 1.3; sx, sy = BED[0] + u / k, BED[1] + (v - 5) / k
        fire = np.stack([nd.map_coordinates(vil[..., c], [sy, sx], order=1, mode='nearest') for c in range(3)], -1)
        vu, vv = u / k, (v - 5) / k                                                                        # px in the village's picture
        core = smooth((1.0 - np.hypot(vu / 62, np.where(vv < 0, vv / 25, vv / 18))) / .34)
        hot = np.clip((fire[..., 0] - 150) / 70, 0, 1) * np.clip((fire[..., 0] - fire[..., 2] - 45) / 55, 0, 1)
        tongue = nd.gaussian_filter(hot * np.clip((30 - np.abs(u)) / 12, 0, 1) * (v < 8) * np.clip((v + TIP * k + 6) / 14, 0, 1), .7)
        # the stones: the far ones turn their lit side to us, the near ones only show a warm inner rim
        stone = (ring < 1.0) & ~bed & (lum > 34)
        w = np.where(v < 6, np.exp(-far / 19), np.exp(-far / 5.5) * .8) * np.exp(-(u / 150) ** 2)
        w = (nd.gaussian_filter(w * stone, .8) * stone)[..., None]
        warm = cold * (1 - .22 * w) * (np.array([1.16, .92, .62]) * w + (1 - w)) + np.array([104, 50, 10]) * w * np.clip(lum / 130, .35, 1.2)[..., None]
        img = np.where(stone[..., None], warm, cold)
        a = np.clip(inside, 0, 1)[..., None]; img = img * (1 - a) + (lit * (1 - core[..., None]) + fire * core[..., None]) * a
        t = np.clip(tongue, 0, 1)[..., None]; img = img * (1 - t) + np.maximum(fire, img) * t
        al = np.maximum(smooth((1.0 - ring) / .05), tongue)
        im = Image.fromarray(np.dstack([np.clip(img, 0, 255), al * 255]).astype(np.uint8))
        file = 'fire_lit_%s.png' % name; im.save(os.path.join(G, 'art/world/road/props', file))
        out[name] = dict(texture=RES + file, top_left=[X, Y], sort_y=SORT[name], flame=[round(cx + (FOOT[0] - BED[0]) * k, 1), round(cy + 5 + (FOOT[1] - BED[1]) * k, 1)], size=k)
        big = Image.new('RGBA', (460, 330)); big.paste(ground.crop((cx - 230 - ox, cy - 190 - oy, cx + 230 - ox, cy + 140 - oy)), (0, 0)); lit = big.copy(); lit.alpha_composite(im, (X - cx + 230, Y - cy + 190)); views += [big, lit]
    json.dump(out, open(os.path.join(G, 'data/levels/road_fires.json'), 'w'), indent=1)
    ref = Image.fromarray(vil[1397 - 190:1397 + 140, 1533 - 230:1533 + 230].astype(np.uint8)).convert('RGBA')
    sheet = Image.new('RGB', (460 * 3 + 20, 670)); sheet.paste(ref.convert('RGB'), (0, 0))
    for i, v in enumerate(views):
        sheet.paste(v.convert('RGB'), (470 * (1 + i // 2) , 340 * (i % 2)))
    sheet.save(os.path.join(G, 'build/road/_fires.jpg'), quality=93); print(json.dumps(out))


main()
