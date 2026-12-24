"""The pictures of the loading screen (tools/web/shell.html, index.loader.js), all from art the game already has:
 index.loading.webp the title painting: the main menu shows the same one at the same place
 index.lofi.webp Lofi running (row 1, 16 frames) and standing (row 2, 12 frames), from his own sheet
 index.track.webp / index.fill.webp the stone bar of the interface kit
 index.font.woff Crimson Pro, only the letters a page needs
 python tools/art/make_loading.py writes them into tools/web/; the export copies everything there called index.*"""
import json, os
from PIL import Image
Image.MAX_IMAGE_PIXELS = None
G = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
OUT = os.path.join(G, 'tools', 'web')
at = lambda *p: os.path.join(G, *p)

Image.open(at('art/ui/title/title.png')).convert('RGB').resize((1920, 1280), Image.LANCZOS).save(os.path.join(OUT, 'index.loading.webp'), quality=82, method=6)

info = json.load(open(at('art/characters/lofi3d/lofi3d.json')))
v = info['views']['e']; fw, fh = v['frame']; cols = info['columns']
sheet = Image.open(at('art/characters/lofi3d', v['sheet'])).convert('RGBA')
cell = lambda k: sheet.crop(((k % cols) * fw, (k // cols) * fh, (k % cols + 1) * fw, (k // cols + 1) * fh))
rows = [[cell(info['anims'][a]['start'] + i) for i in range(info['anims'][a]['frames'])] for a in ('run', 'idle')]
box = None
for f in rows[0] + rows[1]:
    b = f.getbbox(); box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
w, h = box[2] - box[0] + 2, box[3] - box[1] + 2
strip = Image.new('RGBA', (w * 16, h * 2), (0, 0, 0, 0))
for r, fr in enumerate(rows):
    for i, f in enumerate(fr):
        strip.alpha_composite(f.crop((box[0] - 1, box[1] - 1, box[2] + 1, box[3] + 1)), (i * w, r * h))
strip.save(os.path.join(OUT, 'index.lofi.webp'), quality=86, method=6)
feet = v['anchor'][1] - (box[1] - 1)
print('Lofi: one frame %d x %d, feet at %.0f of %d from the top, middle at %.0f of %d' % (w, h, feet, h, v['anchor'][0] - (box[0] - 1), w))

for src, dst in (('track_flash', 'track'), ('fill_flash', 'fill')):
    Image.open(at('art/ui/hud/kit', src + '.png')).convert('RGBA').save(os.path.join(OUT, 'index.%s.webp' % dst), quality=88, method=6)

from fontTools import subset
o = subset.Options(); o.flavor = 'woff'; o.layout_features = ['kern', 'liga', 'lnum', 'tnum']
f = subset.load_font(at('art/fonts/CrimsonPro-SemiBold.ttf'), o)
s = subset.Subsetter(o); s.populate(unicodes=list(range(0x20, 0x7f)) + [0xb7, 0x2019, 0x2026]); s.subset(f)
subset.save_font(f, os.path.join(OUT, 'index.font.woff'), o)
for n in sorted(os.listdir(OUT)):
    if n.startswith('index.'):
        print('%-22s %4.0f KB' % (n, os.path.getsize(os.path.join(OUT, n)) / 1e3))
