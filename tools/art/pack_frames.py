"""Turn a ChatGPT frame strip (one move, N frames in a row) into a game sprite sheet.

  python tools/art/pack_frames.py <strip image | folder of frame pictures> <view se|ne> <name> [scale]

A folder holds several pictures (sorted by file name), each with up to 5 frames. Separate pictures
drift more than frames drawn together, so each picture is scaled as a whole to match his body size
in the others, colour-matched to the first, and stood on one ground line before packing.

- Cuts the figures out of the strip (background flood-filled from the border, like cut_parts.py).
- Lines the frames up on the body, not on the bounding box: the horizontal anchor is the centre of
  the light fur in the middle band of the figure (torso and hips), so the cape flying out behind
  doesn't shift him around. Vertically the strip's own ground line is kept, so the bob drawn
  into the frames survives.
- Writes art/characters/lofi/<view>/<name>.png (frames side by side, equal size) and adds
  <name> to that view's parts.json: frame count, frame size and the feet anchor in the frame.
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "art", "characters", "lofi")
strip_path, view, name = sys.argv[1], sys.argv[2], sys.argv[3]
scale = float(sys.argv[4]) if len(sys.argv) > 4 else 1.0

def _figures(img, min_area=3000):
    """Cut every figure out of one picture, in reading order (rows top to bottom, then left to right).
    Returns [(rgba image, bottom y in the picture)]."""
    c = Image.new("RGB", (img.width + 8, img.height + 8), img.getpixel((3, 3)))
    c.paste(img, (4, 4))
    fl = c.copy()
    ImageDraw.floodfill(fl, (0, 0), (255, 0, 255), thresh=34)
    a = np.asarray(fl)
    m = ~((a[..., 0] == 255) & (a[..., 1] == 0) & (a[..., 2] == 255))
    m = ndimage.binary_opening(m, iterations=1)
    lab, k = ndimage.label(m)
    sizes = ndimage.sum(m, lab, range(1, k + 1))
    boxes = ndimage.find_objects(lab)
    found = [(boxes[i], i + 1) for i, sz in enumerate(sizes) if sz > min_area]
    found.sort(key=lambda b: (b[0][0].start + b[0][0].stop) / 2)
    rows, last = [], None
    for b in found:
        cy, hh = (b[0][0].start + b[0][0].stop) / 2, b[0][0].stop - b[0][0].start
        if last is None or cy - last > hh * 0.5:
            rows.append([])
        rows[-1].append(b)
        last = cy
    out = []
    for row in rows:
        for sl, l in sorted(row, key=lambda b: b[0][1].start):
            rgba = np.dstack([np.asarray(c)[sl], np.where(lab[sl] == l, 255, 0).astype(np.uint8)])
            out.append((Image.fromarray(rgba), sl[0].stop))
    return out


def _body_size(img):
    """Size of his body, from the fur and skin area (the cape and sword change shape a lot)."""
    a = np.asarray(img).astype(int)
    rgb, al = a[..., :3], a[..., 3] > 128
    light = rgb.mean(-1) > 120
    skin = rgb[..., 2] > rgb[..., 0] + 25
    return float(np.sqrt((al & (light | skin)).sum()))


def strip_from_folder(folder):
    """Pictures in file-name order, each holding one or more frames.
 Frames in one picture keep their shared scale and ground line; each picture is scaled as a whole
 so his body is the same size as in the others, and colour-matched to the first picture."""
    sys.path.insert(0, os.path.dirname(__file__))
    from prep_lofi_parts import match_colours
    files = sorted(f for f in os.listdir(folder) if f.lower().endswith((".png", ".webp", ".jpg", ".jpeg")))
    pics = [_figures(Image.open(os.path.join(folder, fn)).convert("RGB")) for fn in files]
    pics = [p for p in pics if p]
    pic_size = [float(np.median([_body_size(f) for f, _ in p])) for p in pics]
    target = float(np.median(pic_size))
    out, ref = [], None
    for p, size in zip(pics, pic_size):
        k = target / size
        ground = max(bottom for _, bottom in p)
        for img, bottom in p:
            img = img.resize((max(1, round(img.width * k)), max(1, round(img.height * k))), Image.LANCZOS)
            if ref is None:
                ref = img
            else:
                img = match_colours(img, ref)
            out.append((img, (ground - bottom) * k))  # lift above this picture's ground line
    bg = (215, 216, 220)
    hmax = max(i.height + lift for i, lift in out)
    strip = Image.new("RGB", (int(sum(i.width + 40 for i, _ in out) + 40), int(hmax + 80)), bg)
    x = 40
    for i, lift in out:
        flat = Image.new("RGBA", i.size, bg + (255,))
        flat.alpha_composite(i)
        strip.paste(flat.convert("RGB"), (x, int(round(40 + hmax - lift - i.height))))
        x += i.width + 40
    return strip


if os.path.isdir(strip_path):
    im = strip_from_folder(strip_path)
else:
    im = Image.open(strip_path).convert("RGB")
pad = 4
canvas = Image.new("RGB", (im.width + 2 * pad, im.height + 2 * pad), im.getpixel((3, 3)))
canvas.paste(im, (pad, pad))
filled = canvas.copy()
ImageDraw.floodfill(filled, (0, 0), (255, 0, 255), thresh=34)
f = np.asarray(filled)
fg = ~((f[..., 0] == 255) & (f[..., 1] == 0) & (f[..., 2] == 255))
fg = ndimage.binary_opening(fg, iterations=1)
labels, n = ndimage.label(fg)
sizes = ndimage.sum(fg, labels, range(1, n + 1))
keep = [i + 1 for i, s in enumerate(sizes) if s > 3000]
boxes = ndimage.find_objects(labels)
# Group the figures into rows (a strip may wrap onto several rows), then read each row left to right.
figs = sorted(((boxes[l - 1], l) for l in keep), key=lambda b: (b[0][0].start + b[0][0].stop) / 2)
rows, last_cy = [], None
for fb in figs:
    cy = (fb[0][0].start + fb[0][0].stop) / 2
    h = fb[0][0].stop - fb[0][0].start
    if last_cy is None or cy - last_cy > h * 0.5:
        rows.append([])
    rows[-1].append(fb)
    last_cy = cy
figs = []
for r, row in enumerate(rows):
    for fb in sorted(row, key=lambda b: b[0][1].start):
        figs.append((fb[0], fb[1], r))
rgb = np.asarray(canvas)

frames = []
for (sy, sx), lab, row in figs:
    mask = labels[sy, sx] == lab
    # Defringe: the soft pixels along the ink outline still hold some of the light-grey background,
    # which shows as a white halo once the frame is scaled. Drop light, background-coloured pixels
    # from a 3 px band on the outside edge (the dark ink line sits just inside it).
    bgc = np.array(canvas.getpixel((3, 3)), int)
    edge = mask & ~ndimage.binary_erosion(mask, iterations=3)
    pix = rgb[sy, sx].astype(int)
    mask = mask & ~(edge & (np.abs(pix - bgc).sum(-1) < 90))
    mask = ndimage.binary_opening(mask, iterations=1)
    rgba = np.dstack([rgb[sy, sx], np.where(mask, 255, 0).astype(np.uint8)])
    # body anchor: light fur pixels in the middle band of the figure
    h = mask.shape[0]
    band = np.zeros_like(mask)
    band[int(h * 0.35):int(h * 0.75)] = True
    px = rgba[..., :3].astype(int)
    fur = mask & band & (px.mean(-1) > 150) & (np.abs(px[..., 0] - px[..., 2]) < 60)
    ys, xs = np.nonzero(fur)
    cx = sx.start + (xs.mean() if len(xs) else mask.shape[1] / 2)
    # the face (blue skin in the top of the figure), used to steady the frames against each other
    blue = mask & (px[..., 2] > px[..., 0] + 25)
    blue[int(h * 0.45):] = False
    bys, bxs = np.nonzero(blue)
    head = (sx.start + bxs.mean(), sy.start + bys.mean()) if len(bxs) else (cx, sy.start)
    frames.append({"img": rgba, "x0": sx.start, "y0": sy.start, "cx": cx, "row": row, "head": head})

# Each row has its own ground line; heights are measured up from it, so the drawn bob survives.
for r in range(len(rows)):
    row_frames = [fr for fr in frames if fr["row"] == r]
    g = max(fr["y0"] + fr["img"].shape[0] for fr in row_frames)
    for fr in row_frames:
        fr["up"] = g - fr["y0"]  # how far the figure's top is above its row's ground
# Steady the frames: ChatGPT's frames jitter sideways and bob in big jumps from one frame to the
# next. Pull each frame's head part of the way towards the average head position: most of the
# sideways jitter goes, the height bob is softened (some is kept so the feet stay near the ground).
STEADY_X, STEADY_Y = 0.75, 0.35
hx = np.mean([fr["head"][0] - fr["cx"] for fr in frames])
hy = np.mean([fr["head"][1] - (fr["y0"] - fr["up"]) for fr in frames])
for fr in frames:
    rel_x = fr["head"][0] - fr["cx"]
    rel_y = fr["head"][1] - (fr["y0"] - fr["up"])  # head height above the ground line
    fr["cx"] += (rel_x - hx) * STEADY_X
    fr["up"] -= (rel_y - hy) * STEADY_Y
ground = int(np.ceil(max(fr["up"] for fr in frames)))
top = 0
left = max(fr["cx"] - fr["x0"] for fr in frames)
right = max(fr["x0"] + fr["img"].shape[1] - fr["cx"] for fr in frames)
fw, fh = int(np.ceil(left + right)) + 4, ground - top + 4
sheet = Image.new("RGBA", (fw * len(frames), fh), (0, 0, 0, 0))
for i, fr in enumerate(frames):
    x = int(round(i * fw + 2 + left - (fr["cx"] - fr["x0"])))
    sheet.alpha_composite(Image.fromarray(fr["img"]), (x, int(round(ground - fr["up"]))))
anchor = [left + 2, ground - top]
if scale != 1.0:
    sheet = sheet.resize((round(sheet.width * scale), round(sheet.height * scale)), Image.LANCZOS)
    fw, fh = sheet.width // len(frames), sheet.height
    anchor = [anchor[0] * scale, anchor[1] * scale]
out_dir = os.path.join(ROOT, view)
sheet.save(os.path.join(out_dir, name + ".png"))
parts_path = os.path.join(out_dir, "parts.json")
parts = json.load(open(parts_path))
parts[name] = {"frames": len(frames), "frame_size": [fw, fh], "anchor": [round(anchor[0], 1), round(anchor[1], 1)]}
json.dump(parts, open(parts_path, "w"), indent=1)
print(name, parts[name])
