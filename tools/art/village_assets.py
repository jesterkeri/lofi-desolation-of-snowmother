"""Every village asset, start to finish.

For each asset below:
 1. cut it out of the painting (tools/art/cut_village_asset.py): its outline, plus a band of the painting's own
 ground round it (so the ground matches the asset)
 2. lift the outline into 3D and project the painting on it (tools/art/asset3d_prep.py + art_3d/world/asset3d.py),
 rendered from the game camera with the scene's sun: the object pass and its cast shadow
 3. finish: the object gets the cut's smooth outline; the shadow fades to nothing at its edges
then bake every asset's ground band and shadow into the plate (tools/art/bake_village_ground.py) and write
data/levels/village_assets.json, which tools/build_village.gd reads.

 python tools/art/village_assets.py [name ...] (no names = all; the bake and the json always cover all)
"""
import os, sys, json, subprocess
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.abspath(os.path.join(HERE, '..', '..'))
CLAY = r'../art_sources'
PAINT = os.path.join(CLAY, 'art_reference', 'world', 'village_concept_chatgpt_v4.webp')
EMPTY = os.path.join(CLAY, 'art_reference', 'world', 'village_ground_v1.webp')
A3D = os.path.join(CLAY, 'art_3d', 'world')
BLENDER = r'~\Tools\blender-5.3.0-windows-x64\blender.exe'
OUT = os.path.join(GAME, 'art', 'world', 'village')
PLATE_OFFSET = (314, 166)

# name: seed (inside), box (keeps neighbours out), traced outline, base (Y-sort point) and footprint radii, all in
# painting px; edge_fade: fade the alpha at the painting's edge where the asset is cut off by the frame
ASSETS = {
    'boulder': dict(seed=(700, 330), box=(300, 0, 1140, 650), base=(705, 478), foot=(292, 72), bulge=0.35,
                    poly="495,170,520,150,560,124,600,100,640,74,680,50,705,36,740,18,820,14,890,35,930,80,975,130,1030,180,1047,232,1030,262,1000,280,988,300,978,340,962,380,948,420,932,462,905,492,885,505,880,525,850,540,780,548,700,552,640,555,590,548,560,530,500,520,450,505,395,480,385,440,405,390,440,330,480,290,495,250,490,200"),
    'hut_left': dict(seed=(250, 250), box=(0, 40, 490, 430), base=(236, 335), foot=(212, 58), bulge=0.3,
                     poly="20,220,65,175,115,140,150,115,200,90,240,70,280,60,320,58,360,68,390,88,412,102,420,125,428,155,442,190,456,240,466,280,460,320,430,338,390,340,350,370,320,392,280,412,210,402,160,388,100,368,50,352,10,342,4,310,8,250"),
    'hut_back': dict(seed=(1200, 110), box=(1010, 0, 1400, 215), base=(1206, 152), foot=(150, 28), bulge=0.3,
                     poly="1080,55,1090,40,1115,25,1150,15,1190,9,1230,7,1270,11,1300,24,1325,44,1346,70,1360,100,1372,130,1366,162,1340,177,1280,182,1220,177,1150,174,1100,172,1060,162,1044,140,1048,110,1063,80"),
    'hut_big': dict(seed=(1300, 450), box=(960, 110, 1672, 745), base=(1345, 612), foot=(325, 70), bulge=0.3, edge_fade='right',
                    poly="1088,385,1096,369,1135,331,1181,300,1242,277,1296,262,1335,262,1380,248,1430,232,1480,220,1530,212,1580,210,1630,212,1672,215,1672,654,1604,688,1504,702,1411,688,1330,688,1300,672,1200,660,1120,668,1065,676,1000,648,990,600,1012,540,1040,470,1063,423"),
}


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stdout[-2000:], r.stderr[-2000:])
        raise SystemExit('failed: ' + ' '.join(cmd[:3]))
    return r.stdout


def build(name, a):
    out = run([sys.executable, os.path.join(HERE, 'cut_village_asset.py'), PAINT, EMPTY, name, *map(str, a['seed']), *map(str, a['box']), a['poly']])
    cut = json.loads(out.strip().splitlines()[-1])
    tl = cut['top_left']
    if a.get('edge_fade') == 'right':                 # cut off by the painting's right edge: fade the last 40 px
        p = os.path.join(OUT, name + '.png')
        im = np.asarray(Image.open(p).convert('RGBA')).astype(np.float32)
        w = im.shape[1]; ramp = np.clip((w - 1 - np.arange(w)) / 40.0, 0, 1)
        im[..., 3] *= ramp[None, :]
        Image.fromarray(im.astype(np.uint8)).save(p)
    geo = os.path.join(A3D, 'assets', name + '_geo.npz')
    run([sys.executable, os.path.join(HERE, 'asset3d_prep.py'), os.path.join(OUT, name + '.png'), str(tl[0]), str(tl[1]), geo, '3'])
    run([BLENDER, '-b', '--factory-startup', '--python', os.path.join(A3D, 'asset3d.py'), '--', geo, PAINT, os.path.join(A3D, 'assets'), name, str(a['bulge'])])
    info = json.load(open(os.path.join(A3D, 'assets', name + '_3d.json')))
    x0, y0, x1, y1 = info['crop_plate_px']
    # finish the object: the 3D render where it covers, the painting where its grid steps fall short, the cut's alpha
    P = np.asarray(Image.open(PAINT).convert('RGB')).astype(np.float32)
    r = np.asarray(Image.open(os.path.join(A3D, 'assets', name + '_obj.png')).convert('RGBA')).astype(np.float32)
    h, w = r.shape[:2]
    pc = np.zeros((h, w, 3), np.float32)
    px0, py0 = x0 - PLATE_OFFSET[0], y0 - PLATE_OFFSET[1]
    sy0, sx0 = max(py0, 0), max(px0, 0); sy1, sx1 = min(py0 + h, P.shape[0]), min(px0 + w, P.shape[1])
    if sy1 > sy0 and sx1 > sx0:
        pc[sy0 - py0:sy1 - py0, sx0 - px0:sx1 - px0] = P[sy0:sy1, sx0:sx1]
    cutim = np.asarray(Image.open(os.path.join(OUT, name + '.png')).convert('RGBA')).astype(np.float32)[..., 3]
    m = np.zeros((h, w), np.float32)
    cx, cy = tl[0] - px0, tl[1] - py0
    ch, cw = cutim.shape
    ya, xa = max(cy, 0), max(cx, 0); yb, xb = min(cy + ch, h), min(cx + cw, w)
    m[ya:yb, xa:xb] = cutim[ya - cy:yb - cy, xa - cx:xb - cx]
    ra = r[..., 3:] / 255.0
    rgb = r[..., :3] * ra + pc * (1 - ra)
    Image.fromarray(np.clip(np.dstack([rgb, m]), 0, 255).astype(np.uint8)).save(os.path.join(OUT, name + '_obj.png'))
    s = np.asarray(Image.open(os.path.join(A3D, 'assets', name + '_shadow.png')).convert('RGB')).astype(np.float32)
    yy, xx = np.mgrid[0:s.shape[0], 0:s.shape[1]]
    d = np.minimum.reduce([xx, s.shape[1] - 1 - xx, yy, s.shape[0] - 1 - yy]).astype(np.float32)
    f = np.clip(d / 60.0, 0, 1)[..., None]
    Image.fromarray((s * f + 255 * (1 - f)).astype(np.uint8)).save(os.path.join(OUT, name + '_shadow.png'))
    rec = dict(name=name, band_tl=tl, crop=[x0, y0], base=list(a['base']), foot=list(a['foot']))
    json.dump(rec, open(os.path.join(OUT, name + '_asset.json'), 'w'))
    print('built', name, rec)


def recut(name, a):
    """Only the cut (and its ground band), no 3D: for band changes."""
    out = run([sys.executable, os.path.join(HERE, 'cut_village_asset.py'), PAINT, EMPTY, name, *map(str, a['seed']), *map(str, a['box']), a['poly']])
    jp = os.path.join(OUT, name + '_asset.json')
    if os.path.exists(jp):                            # the band's corner can move a pixel or two: keep it in step
        rec = json.load(open(jp)); rec['band_tl'] = json.loads(out.strip().splitlines()[-1])['top_left']
        json.dump(rec, open(jp, 'w'))


args = sys.argv[1:]
skirts_only = '--skirts' in args
names = [n for n in args if not n.startswith('--')] or list(ASSETS)
for n in names:
    recut(n, ASSETS[n]) if skirts_only else build(n, ASSETS[n])
# bake every built asset's ground band and shadow into the plate, and list them for the scene builder
recs = [json.load(open(os.path.join(OUT, n + '_asset.json'))) for n in ASSETS if os.path.exists(os.path.join(OUT, n + '_asset.json'))]
plate = Image.open(os.path.join(OUT, 'ground_plate.png')).convert('RGBA')
# the bands come from the painting, which is busier and brighter than the calmed plate: as a band fades out it also
# takes on the plate's grade (same calming as tools/art/make_village_ground.py), so no patch shows
from scipy import ndimage as ndi
raw = np.asarray(Image.open(os.path.join(OUT, 'ground_plate_raw.png')).convert('RGB')).astype(np.float32)
rb = ndi.gaussian_filter(raw, (7, 7, 0)); pmean = (rb + (raw - rb) * 0.7).reshape(-1, 3).mean(axis=0)


def calm(rgb):
    b = ndi.gaussian_filter(rgb, (7, 7, 0)); c = b + (rgb - b) * 0.7
    c = pmean + (c - pmean) * 0.85
    return c * 0.9 + np.array([214, 222, 233], np.float32) * 0.1


for r in recs:
    band = np.asarray(Image.open(os.path.join(OUT, r['name'] + '_skirt.png')).convert('RGBA')).astype(np.float32)
    a_ = band[..., 3:] / 255.0
    rgb = calm(band[..., :3]) * (1 - a_) + band[..., :3] * a_
    band = Image.fromarray(np.clip(np.dstack([rgb, band[..., 3]]), 0, 255).astype(np.uint8))
    plate.alpha_composite(band, (r['band_tl'][0] + PLATE_OFFSET[0], r['band_tl'][1] + PLATE_OFFSET[1]))
P = np.asarray(plate).astype(np.float32)
for r in recs:
    sh = np.asarray(Image.open(os.path.join(OUT, r['name'] + '_shadow.png')).convert('RGB')).astype(np.float32) / 255.0
    x0, y0 = r['crop']
    hh, ww = min(sh.shape[0], P.shape[0] - y0), min(sh.shape[1], P.shape[1] - x0)
    P[y0:y0 + hh, x0:x0 + ww, :3] *= sh[:hh, :ww]
Image.fromarray(np.clip(P, 0, 255).astype(np.uint8)).convert('RGB').save(os.path.join(OUT, 'ground_plate_baked.png'))
os.makedirs(os.path.join(GAME, 'data', 'levels'), exist_ok=True)
json.dump(recs, open(os.path.join(GAME, 'data', 'levels', 'village_assets.json'), 'w'), indent=1)
print('baked + listed', [r['name'] for r in recs])
