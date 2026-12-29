"""The pictures of public/proof.html, cut out of the game's own: the enemies as small figures, the players' faces, the canyon's rocks, and the game's font with only the letters a page needs.
    python make_proof_art.py            (from anywhere; needs Pillow and fontTools)
"""
import json
import os
import subprocess
import sys

from PIL import Image, ImageEnhance

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(HERE, "..", "public")
CELL = (176, 128)                       # twice the size they are shown at
# In the order in which Sui counts them (lib/run_types.js, KINDS): folder, from which side, how many pixels a metre
FOES = [("dire_wolf", "ese", 84), ("yeti_club", "se", 100), ("yeti_dagger", "ese", 120), ("yeti_shield", "se", 120), ("hunter_club", "sse", 72), ("hunter_spear", "sse", 76), ("mammoth", "ese", 27)]


def figure(folder, view, scale):
    base = os.path.join(GAME, "art", "characters", folder)
    with open(os.path.join(base, folder + ".json")) as f:
        sheet = json.load(f)
    page, x, y, w, h = sheet["regions"][view]["idle"][0][:5]
    cut = Image.open(os.path.join(base, sheet["pages"][page])).convert("RGBA").crop((x, y, x + w, y + h))
    k = scale / sheet["px_per_m"]
    small = cut.resize((round(w * k), round(h * k)), Image.LANCZOS)
    alpha = small.getchannel("A")
    small = ImageEnhance.Brightness(small.convert("RGB")).enhance(1.32)      # (they stand in the dark there)
    small.putalpha(alpha)
    return small


strip = Image.new("RGBA", (CELL[0] * len(FOES), CELL[1]))
for i, foe in enumerate(FOES):
    one = figure(*foe)
    if one.width > CELL[0] or one.height > CELL[1]:
        sys.exit(f"{foe[0]} doesn't fit: {one.size}")
    strip.alpha_composite(one, (i * CELL[0] + (CELL[0] - one.width) // 2, CELL[1] - one.height))
strip.save(os.path.join(OUT, "foes.webp"), quality=82, method=6)

faces = Image.open(os.path.join(GAME, "art", "ui", "faces", "faces.png")).convert("RGBA")
faces.resize((320, 320), Image.LANCZOS).save(os.path.join(OUT, "faces.webp"), quality=80, method=6)

canyon = Image.open(os.path.join(GAME, "art", "world", "arena", "arena.png")).convert("RGB")
canyon.crop((0, 0, 3840, 1000)).resize((1920, 500), Image.LANCZOS).save(os.path.join(OUT, "canyon.webp"), quality=62, method=6)

for weight in ("Medium", "SemiBold"):
    subprocess.run([sys.executable, "-m", "fontTools.subset", os.path.join(GAME, "art", "fonts", f"CrimsonPro-{weight}.ttf"), "--unicodes=U+0020-007E,U+00A0-024F,U+1E00-1EFF,U+2013,U+2014,U+2018-201D,U+2026",
                    "--layout-features=kern,liga,lnum,tnum,mark,mkmk,ccmp", "--flavor=woff", f"--output-file={os.path.join(OUT, f'crimson-{weight.lower()}.woff')}"], check=True)
for name in ("foes.webp", "faces.webp", "canyon.webp", "crimson-medium.woff", "crimson-semibold.woff"):
    print(name, os.path.getsize(os.path.join(OUT, name)) // 1024, "KB")
