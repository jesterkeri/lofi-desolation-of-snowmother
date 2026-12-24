"""Add expression heads (cut from a ChatGPT expressions sheet) to one view of Lofi.
Each head is scaled to the width of the rig's own head, colour-matched to it, given the same neck
pivot, and written to art/characters/lofi/<view>/head_<name>.png with a parts.json entry.

  python tools/art/add_head_parts.py <view se|ne> <cut dir> <name for part_00> <name for part_01> ...
"""
import json, os, sys
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from prep_lofi_parts import match_colours, OUT

view, cut_dir, names = sys.argv[1], sys.argv[2], sys.argv[3:]
out_dir = os.path.join(OUT, view)
parts_path = os.path.join(out_dir, "parts.json")
parts = json.load(open(parts_path))
base = Image.open(os.path.join(out_dir, "head.png")).convert("RGBA")
bw, bh = base.size
fx = parts["head"]["pivot"][0] / bw
fy = parts["head"]["pivot"][1] / bh
for i, name in enumerate(names):
    im = Image.open(os.path.join(cut_dir, f"part_{i:02d}.png")).convert("RGBA")
    k = bw / im.width
    im = im.resize((bw, max(1, round(im.height * k))), Image.LANCZOS)
    im = match_colours(im, base)
    im.save(os.path.join(out_dir, f"head_{name}.png"))
    parts[f"head_{name}"] = {"size": [im.width, im.height], "pivot": [round(fx * im.width, 1), round(fy * im.height, 1)]}
    print(view, f"head_{name}", parts[f"head_{name}"])
json.dump(parts, open(parts_path, "w"), indent=1)
