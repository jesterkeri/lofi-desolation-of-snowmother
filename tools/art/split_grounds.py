"""Gets the land ready for the browser, where a big picture is a stop the player can see (measured 23 Dec with tools/web_probe.mjs land).

1. Cuts the big ground paintings (road, open land, village gate) into parts of about 512 px, so the game can put a new stretch of land
up a part per frame. As one picture it stood still for a third of a second every time.
2. What the game itself asks a picture (is there snow under his foot? is he in the shade? does this rock hide him?) it must not read back
from the graphics card, that waits for everything drawn so far. So it gets its own: small copies of the snow and shade masks (*_low.png,
imported as Image) and the outlines of everything he can walk behind (data/levels/outlines.json, one bit for every CELL px).

  python tools/art/split_grounds.py      (make_small.py runs it first: nobody has to think of it)
      -> art/world/<land>/parts/<picture>_<column>_<row>.png and <picture>_snow.png (the snow mask, half as fine)
Only what is new or changed is cut again (parts/made.json keeps the paintings' fingerprints; tests/run_tests.gd compares them).
Each part carries a rim of its neighbours (RIM px), or a fine line would show between them. scripts/world/outland.gd puts them
together with the same two numbers. The folder is made, not painted: it stays out of git, and without it the game takes the whole picture."""
import base64, glob, hashlib, json, os
from concurrent.futures import ProcessPoolExecutor
from PIL import Image

PART, RIM, CELL = 512, 4, 8
GAME = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
LANDS = tuple(l for l in ('road', 'open', 'pass', 'arena') if os.path.exists(os.path.join(GAME, 'data', 'levels', l + '.json')))


def edges(n):
    k = max(1, round(n / PART))
    return [i * PART for i in range(k)] + [n]


def like(dst, src, res):
    """The part is imported the way its painting is."""
    full = open(src + '.import', encoding='utf-8').read()
    params = full[full.index('[params]'):]
    imp = dst + '.import'
    if os.path.exists(imp):
        old = open(imp, encoding='utf-8').read()
        new = old[:old.index('[params]')] + params
        if new == old: return
    else:
        new = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="%s"\n\n%s' % (res, params)
    open(imp, 'w', encoding='utf-8', newline='\n').write(new)


def cut(job):
    land, name, src, mask = job
    folder = os.path.join(GAME, 'art', 'world', land, 'parts')
    im = Image.open(src); w, h = im.size
    wide = Image.new(im.mode, (w + 2 * RIM, h + 2 * RIM))                # the painting's own border goes on outward, for the rim there
    wide.paste(im.resize((w + 2 * RIM, h + 2 * RIM)), (0, 0)); wide.paste(im, (RIM, RIM))
    xs, ys = edges(w), edges(h); made = []
    for r in range(len(ys) - 1):
        for c in range(len(xs) - 1):
            f = '%s_%d_%d.png' % (name, c, r); dst = os.path.join(folder, f)
            wide.crop((xs[c], ys[r], xs[c + 1] + 2 * RIM, ys[r + 1] + 2 * RIM)).save(dst, compress_level=4)
            like(dst, src, 'res://art/world/%s/parts/%s' % (land, f)); made.append(f)
    if mask:
        f = name + '_snow.png'; low(mask, os.path.join(folder, f), 2, 'res://art/world/%s/parts/%s' % (land, f)); made.append(f)
    return land, name, made


def low(src, dst, k, res):
    """A small copy that Godot loads as an Image: the game reads it, and makes the picture for the graphics card from it where it needs one."""
    m = Image.open(src).convert('L'); m = m.resize((max(1, m.size[0] // k), max(1, m.size[1] // k)), Image.BOX)
    if not os.path.exists(dst) or Image.open(dst).size != m.size or Image.open(dst).tobytes() != m.tobytes(): m.save(dst)
    imp = dst + '.import'
    if not os.path.exists(imp) or 'importer="image"' not in open(imp, encoding='utf-8').read():
        open(imp, 'w', encoding='utf-8', newline='\n').write('[remap]\n\nimporter="image"\ntype="Image"\n\n[deps]\n\nsource_file="%s"\n\n[params]\n' % res)


def outline(path):
    a = Image.open(path)
    if a.mode != 'RGBA': return None
    a = a.getchannel('A'); w, h = a.size; cw, ch = -(-w // CELL), -(-h // CELL)
    full = Image.new('L', (cw * CELL, ch * CELL), 0); full.paste(a, (0, 0)); c = full.resize((cw, ch), Image.BOX).tobytes()
    bits = bytearray((cw * ch + 7) // 8)
    for i, v in enumerate(c):
        if v > 127: bits[i >> 3] |= 1 << (i & 7)
    return 'res://' + os.path.relpath(path, GAME).replace(os.sep, '/'), [w, h, base64.b64encode(bytes(bits)).decode()]


def small_things():
    for f in ('village', 'road', 'open', 'pass') + (('arena',) if 'arena' in LANDS else ()): low(os.path.join(GAME, 'art/world/shade', f + '.png'), os.path.join(GAME, 'art/world/shade', f + '_low.png'), 4, 'res://art/world/shade/%s_low.png' % f)
    for f in ('village_b', 'yard2', 'street'): low(os.path.join(GAME, 'art/world', f, 'fx/snow_mask.png'), os.path.join(GAME, 'art/world', f, 'fx/snow_mask_low.png'), 4, 'res://art/world/%s/fx/snow_mask_low.png' % f)
    todo = [p for land in ('village_b', 'yard2', 'street') + LANDS for p in glob.glob(os.path.join(GAME, 'art/world', land, '**', '*.png'), recursive=True)
            if not any(k in p.replace(os.sep, '/') for k in ('/parts/', '/fx/', 'ground', '_low')) and max(Image.open(p).size) < 2000]
    with ProcessPoolExecutor(6) as ex: found = dict(x for x in ex.map(outline, sorted(todo), chunksize=24) if x)
    text = json.dumps(dict(cell=CELL, of=found), separators=(',', ':')); book = os.path.join(GAME, 'data/levels/outlines.json')
    if not os.path.exists(book) or open(book).read() != text: open(book, 'w').write(text)
    print('outlines of %d things he can walk behind, %.0f KB' % (len(found), len(text) / 1e3))


def main():
    jobs, notes = [], {}
    for land in LANDS:
        folder = os.path.join(GAME, 'art', 'world', land, 'parts'); os.makedirs(folder, exist_ok=True)
        note = os.path.join(folder, 'made.json')
        notes[land] = json.load(open(note)) if os.path.exists(note) else {}
        for g in json.load(open(os.path.join(GAME, 'data', 'levels', land + '.json'), encoding='utf-8'))['grounds']:
            src = os.path.join(GAME, g['texture'].replace('res://', '')); mask = os.path.join(GAME, g['snow_mask'].replace('res://', '')) if 'snow_mask' in g else None
            mark = [hashlib.md5(open(p, 'rb').read()).hexdigest() if p else '' for p in (src, mask)] + ['%d %d image' % (PART, RIM)]
            had = notes[land].get(g['name'])
            if had and had['mark'] == mark and all(os.path.exists(os.path.join(folder, f)) for f in had['files']): continue
            notes[land][g['name']] = dict(mark=mark, files=[]); jobs.append((land, g['name'], src, mask))
    if jobs:
        with ProcessPoolExecutor(min(6, len(jobs))) as ex:
            for land, name, made in ex.map(cut, jobs):
                notes[land][name]['files'] = made; print('%s %s: %d parts' % (land, name, len(made)), flush=True)
        for land in LANDS: json.dump(notes[land], open(os.path.join(GAME, 'art', 'world', land, 'parts', 'made.json'), 'w'), indent=1)
    print('grounds cut into parts:', len(jobs), 'new,', sum(len(n) for n in notes.values()) - len(jobs), 'as they were')
    small_things()


if __name__ == '__main__':
    main()
