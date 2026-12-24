"""Turn the cut ChatGPT parts of Lofi into game-ready textures plus joint data.

  python tools/art/prep_lofi_parts.py <parts_front3q dir> <parts_back3q dir>

For every limb (upper arm, forearm, thigh, shin) the main axis of the part is measured, the image
is rotated so the limb hangs straight down, and the top joint (pivot) and bottom joint (child) are
recorded. Other parts get hand-set anchors (fractions of their size). Everything is scaled by SCALE
(texture px = SCALE x sheet px) and written to art/characters/lofi/<view>/ with parts.json.
"""
import json, math, os, sys
import numpy as np
from PIL import Image

SCALE = 0.32
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "art", "characters", "lofi")

# part index in the cut folder -> name, per view
NAMES = {
    "se": ["head", "head_blink", "torso", "hips", "flap_a", "upper_arm_a", "forearm_a", "upper_arm_b",
           "forearm_b", "cape", "flap_b", "thigh_a", "shin_a", "thigh_b", "shin_b", "collar"],
    "ne": ["head", "torso", "hips", "flap_a", "upper_arm_a", "forearm_a", "upper_arm_b", "forearm_b",
           "cape", "flap_b", "thigh_a", "shin_a", "thigh_b", "shin_b", "collar"],
}
LIMBS = {"upper_arm_a", "upper_arm_b", "forearm_a", "forearm_b", "thigh_a", "thigh_b", "shin_a", "shin_b"}
# anchor = pivot as a fraction of (width, height) for the non-limb parts
ANCHORS = {
    "head": (0.50, 0.90), "head_blink": (0.50, 0.90), "torso": (0.50, 0.93), "hips": (0.50, 0.12),
    "cape": (0.52, 0.03), "flap_a": (0.60, 0.06), "flap_b": (0.55, 0.06), "collar": (0.55, 0.35),
}


# Joins: the part drawn ON TOP at a joint fades out over its last few percent, so its ink outline
# disappears and its fur runs into the part underneath. The part underneath stays opaque, and its own
# end sits deeper than the fade band, so its outline stays hidden. (end, fraction of part height)
FADES = {
    "torso": ("bottom", 0.15),      # over the hips
    "hips": ("bottom", 0.25),       # over the thigh tops
    "upper_arm_a": ("top", 0.12), "upper_arm_b": ("top", 0.12),   # over the torso
    "forearm_a": ("top", 0.10), "forearm_b": ("top", 0.10),       # over the upper arm (elbow)
    "shin_a": ("top", 0.10), "shin_b": ("top", 0.10),             # over the thigh (knee)
}


def fade_end(im, end, frac):
    a = np.asarray(im).copy()
    alpha = a[..., 3].astype(float)
    ys = np.nonzero(alpha.max(1) > 0)[0]
    top, bottom = ys.min(), ys.max()
    band = max(2.0, frac * (bottom - top))
    rows = np.arange(a.shape[0], dtype=float)
    t = (rows - top) / band if end == "top" else (bottom - rows) / band
    t = np.clip(t, 0.0, 1.0)
    w = t * t * (3 - 2 * t)  # smoothstep
    a[..., 3] = (alpha * w[:, None]).astype(np.uint8)
    return Image.fromarray(a)


def limb_axis(alpha, name):
    ys, xs = np.nonzero(alpha > 128)
    if name.startswith("shin"):  # ignore the foot: use the top 65% of the part for the axis
        keep = ys < ys.min() + 0.65 * (ys.max() - ys.min())
        xs_a, ys_a = xs[keep], ys[keep]
    else:
        xs_a, ys_a = xs, ys
    pts = np.stack([xs_a, ys_a], 1).astype(float)
    c = pts.mean(0)
    _, _, vt = np.linalg.svd(pts - c, full_matrices=False)
    d = vt[0]
    if d[1] < 0:
        d = -d  # point downwards
    allp = np.stack([xs, ys], 1).astype(float)
    proj = (allp - c) @ d
    top = c + d * proj.min()
    bottom = c + d * proj.max()
    return top, bottom, d


def rotate_point(p, center_old, center_new, ang):
    # PIL rotates counter-clockwise by ang degrees; in image coords (y down) that is
    # x' = cos*x + sin*y, y' = -sin*x + cos*y around the centre
    a = math.radians(ang)
    x, y = p[0] - center_old[0], p[1] - center_old[1]
    return (center_new[0] + math.cos(a) * x + math.sin(a) * y,
            center_new[1] - math.sin(a) * x + math.cos(a) * y)


def _colour_classes(a):
    """Masks for skin (blue) and fur (light, not blue) pixels; dark ink outlines are left alone."""
    rgb, al = a[..., :3].astype(float), a[..., 3]
    blue = (rgb[..., 2] > rgb[..., 0] + 25) & (al > 200)
    light = rgb.mean(-1) > 95
    fur = light & ~blue & (al > 200)
    return blue, fur


def match_colours(im, ref_im):
    """Match the fur and skin colours of a new ChatGPT part to an existing part (mean and spread per
    channel), because ChatGPT drifts colours between images."""
    ref = np.asarray(ref_im.convert("RGBA"))
    new = np.asarray(im.convert("RGBA")).copy()
    rb, rf = _colour_classes(ref)
    nb, nf = _colour_classes(new)
    out = new[..., :3].astype(float)
    for nm, rm in ((nf, rf), (nb, rb)):
        if nm.sum() < 20 or rm.sum() < 20:
            continue
        for ch in range(3):
            src_v = out[..., ch][nm]
            ref_v = ref[..., ch][rm].astype(float)
            out[..., ch][nm] = (src_v - src_v.mean()) * (ref_v.std() / max(src_v.std(), 1e-3)) + ref_v.mean()
    new[..., :3] = np.clip(out, 0, 255).astype(np.uint8)
    return Image.fromarray(new)


def straighten_limb(im, name):
    """Rotate a limb part so it hangs straight down. Returns (image, pivot, child, length):
    pivot = top joint, child = bottom joint, length = end-to-end length along the limb, in source px."""
    alpha = np.asarray(im)[..., 3]
    top, bottom, d = limb_axis(alpha, name)
    # angle that turns d into straight down (0, 1); PIL angle is counter-clockwise on screen
    ang = -math.degrees(math.atan2(d[0], d[1]))
    co = (im.width / 2, im.height / 2)
    rim = im.rotate(ang, resample=Image.BICUBIC, expand=True)
    cn = (rim.width / 2, rim.height / 2)
    top_r = rotate_point(top, co, cn, ang)
    bot_r = rotate_point(bottom, co, cn, ang)
    length = bot_r[1] - top_r[1]
    pivot = (top_r[0], top_r[1] + 0.12 * length)
    child = (bot_r[0], bot_r[1] - 0.14 * length)
    bbox = rim.getbbox()
    rim = rim.crop(bbox)
    pivot = (pivot[0] - bbox[0], pivot[1] - bbox[1])
    child = (child[0] - bbox[0], child[1] - bbox[1])
    return rim, pivot, child, length


def process(view, src_dir):
    out_dir = os.path.join(OUT, view)
    os.makedirs(out_dir, exist_ok=True)
    data = {}
    for i, name in enumerate(NAMES[view]):
        im = Image.open(os.path.join(src_dir, f"part_{i:02d}.png")).convert("RGBA")
        if name in LIMBS:
            im, pivot, child, _length = straighten_limb(im, name)
        else:
            fx, fy = ANCHORS[name]
            pivot = (fx * im.width, fy * im.height)
            child = None
        if name in FADES:
            im = fade_end(im, *FADES[name])
        w, h = max(1, round(im.width * SCALE)), max(1, round(im.height * SCALE))
        im.resize((w, h), Image.LANCZOS).save(os.path.join(out_dir, name + ".png"))
        entry = {"size": [w, h], "pivot": [round(float(pivot[0]) * SCALE, 1), round(float(pivot[1]) * SCALE, 1)]}
        if child:
            entry["child"] = [round(float(child[0] - pivot[0]) * SCALE, 1), round(float(child[1] - pivot[1]) * SCALE, 1)]
        data[name] = entry
    old = os.path.join(out_dir, "parts.json")
    if os.path.exists(old):  # keep parts added by hand (the sword, cut from the model sheet)
        for k, v in json.load(open(old)).items():
            data.setdefault(k, v)
    with open(os.path.join(out_dir, "parts.json"), "w") as f:
        json.dump(data, f, indent=1)
    print(view, "->", out_dir)
    for k, v in data.items():
        print(" ", k, v)


if __name__ == "__main__":
    process("se", sys.argv[1])
    process("ne", sys.argv[2])
