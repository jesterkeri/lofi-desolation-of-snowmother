"""Render a strip of frames from art/characters/lofi/run_cycle.json to check the motion.
  python tools/art/preview_cycle.py <view se|ne> <frames> <out.png>"""
import json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from preview_rig import render, ROOT


def sample(keys, length, t):
    ts, vs = list(keys[0]), list(keys[1])
    ts.append(length); vs.append(vs[0])  # loop back to the first key
    if isinstance(vs[0], list):  # vector keys (offsets, scales)
        return tuple(float(np.interp(t, ts, [v[i] for v in vs])) for i in range(len(vs[0])))
    return float(np.interp(t, ts, vs))


view, n, out = sys.argv[1], int(sys.argv[2]), sys.argv[3]
cyc = json.load(open(os.path.join(ROOT, "run_cycle.json")))
rig = json.load(open(os.path.join(ROOT, "rig.json")))[view]
L = cyc["length"]
tiles = []
for k in range(n):
    t = L * k / n
    pose = {}
    sword = "A" if view == "se" else "B"
    for j, keys in sorted(cyc.items(), key=lambda kv: kv[0].endswith("Sword")):
        if j in ("_doc", "length", "Pelvis"):
            continue
        if "@" in j:  # offset or scale keys pass straight through
            if j.split("@")[0] in rig["joints"]:
                pose[j] = sample(keys, L, t)
            continue
        target = j.replace("Sword", sword) if j.endswith("Sword") else j
        if target not in rig["joints"]:
            continue
        pose[target] = rig["joints"][target][3] + sample(keys, L, t)
    img = render(view, pose, size=(420, 440), skip=("greatsword_hand",))
    dy = sample(cyc["Pelvis"], L, t)
    tiles.append(img.transform(img.size, Image.AFFINE, (1, 0, 0, 0, 1, -dy)))
W = 300
strip = Image.new("RGB", (W * n, 440), (200, 202, 207))
for k, im in enumerate(tiles):
    strip.paste(im.crop((60, 0, 360, 440)), (k * W, 0), im.crop((60, 0, 360, 440)))
strip.save(out)
print(strip.size)
