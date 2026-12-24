"""Add a replacement limb (for example a forearm with a different hand) to one view of Lofi.
The new part is straightened like the original limbs, scaled so its length matches the part it
stands in for, faded at the top like that part, and written to art/characters/lofi/<view>/.

  python tools/art/add_limb_part.py <view se|ne> <cut part png> <new name> <part it replaces>

Example: python tools/art/add_limb_part.py se cut/part_01.png forearm_run_a forearm_a
"""
import json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from prep_lofi_parts import straighten_limb, fade_end, match_colours, FADES, OUT, SCALE

view, src, new_name, like = sys.argv[1:5]
out_dir = os.path.join(OUT, view)
parts_path = os.path.join(out_dir, "parts.json")
parts = json.load(open(parts_path))
old = parts[like]
old_len = (old["child"][0] ** 2 + old["child"][1] ** 2) ** 0.5  # pivot-to-child in texture px

im = Image.open(src).convert("RGBA")
im, pivot, child, _ = straighten_limb(im, like)


# ChatGPT drifts colours between images (new fur came out pinker): match the part it replaces.
im = match_colours(im, Image.open(os.path.join(out_dir, like + ".png")))
new_len = ((child[0] - pivot[0]) ** 2 + (child[1] - pivot[1]) ** 2) ** 0.5  # source px
k = old_len / new_len  # source px -> texture px, so the new limb is as long as the old one
if like in FADES:
    im = fade_end(im, *FADES[like])
w, h = max(1, round(im.width * k)), max(1, round(im.height * k))
im.resize((w, h), Image.LANCZOS).save(os.path.join(out_dir, new_name + ".png"))
parts[new_name] = {"size": [w, h], "pivot": [round(pivot[0] * k, 1), round(pivot[1] * k, 1)],
                   "child": [round((child[0] - pivot[0]) * k, 1), round((child[1] - pivot[1]) * k, 1)]}
json.dump(parts, open(parts_path, "w"), indent=1)
print(view, new_name, parts[new_name], "scale", round(k / SCALE, 2), "x the sheet scale")
