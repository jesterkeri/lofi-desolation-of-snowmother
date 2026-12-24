"""Render Lofi's cut-out rig the same way Godot will (joint tree + sprites in draw order),
next to the reference view, so the layout in art/characters/lofi/rig.json can be tuned.
  python tools/art/preview_rig.py <view: se|ne> <reference image> <crop box x0,y0,x1,y1> <out.png> [pose.json]
"""
import json, math, os, sys
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "art", "characters", "lofi")


def mat(x, y, r):
    c, s = math.cos(r), math.sin(r)
    return np.array([[c, -s, x], [s, c, y], [0, 0, 1.0]])


def render(view, pose=None, size=(420, 420), skip=(), rig=None):
    rig = rig or json.load(open(os.path.join(ROOT, "rig.json")))[view]
    parts = json.load(open(os.path.join(ROOT, view, "parts.json")))
    pose = pose or {}
    world = {}

    def joint_m(name):
        if name in world:
            return world[name]
        j = rig["joints"][name]
        parent, x, y, rot = j[0], j[1], j[2], j[3]
        if x is None:
            x, y = parts[j[4]]["child"]
        rot = pose.get(name, rot)
        off = pose.get(name + "@offset", (0.0, 0.0))
        scl = pose.get(name + "@scale", (1.0, 1.0))
        m = mat(x + off[0], y + off[1], rot) @ np.diag([scl[0], scl[1], 1.0])
        if parent:
            m = joint_m(parent) @ m
        world[name] = m
        return m

    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    origin = mat(size[0] / 2, size[1] - 20, 0)
    for entry in rig["sprites"]:
        part, joint = entry[0], entry[1]
        if part.startswith("head_") or part in skip:
            continue
        sx, sy = entry[2] if len(entry) > 2 else (1.0, 1.0)
        im = Image.open(os.path.join(ROOT, view, part + ".png")).convert("RGBA")
        px, py = parts[part]["pivot"]
        sc = np.diag([sx, sy, 1.0])
        m = origin @ joint_m(joint) @ sc @ mat(-px, -py, 0)
        inv = np.linalg.inv(m)
        layer = im.transform(size, Image.AFFINE, tuple(inv[:2].flatten()), resample=Image.BICUBIC)
        canvas.alpha_composite(layer)
    return canvas


if __name__ == "__main__":
    view, ref_path, box, out = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
    pose = json.load(open(sys.argv[5])) if len(sys.argv) > 5 else None
    img = render(view, pose)
    bb = img.getbbox()
    fig = img.crop(bb)
    ref = Image.open(ref_path).convert("RGBA").crop(tuple(int(v) for v in box.split(",")))
    H = 700
    fig = fig.resize((int(fig.width * H / fig.height), H), Image.LANCZOS)
    ref = ref.resize((int(ref.width * H / ref.height), H), Image.LANCZOS)
    sheet = Image.new("RGBA", (ref.width + fig.width + 30, H), (200, 202, 207, 255))
    sheet.alpha_composite(ref, (0, 0))
    sheet.alpha_composite(fig, (ref.width + 30, 0))
    sheet.convert("RGB").save(out)
    print("figure px", bb[2] - bb[0], "x", bb[3] - bb[1])
