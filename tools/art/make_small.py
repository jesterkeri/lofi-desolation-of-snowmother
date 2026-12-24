"""Phone-size copies of the characters' sheets. Same frames, same atlas layout, fewer pixels: about a third of the download and of
the memory. tools/pack_late.gd puts them into their own packs (late_<name>_s.pck) under the same names as the full sheets, and
tells the game they are as big as the full ones, so nothing else in the game has to know.

 python tools/art/make_small.py makes what is missing or older than its full sheet, in art/characters_small/ and art/world_small/
Then a Godot import pass (the copies use the same import settings as the full sheets). The folder is made, not drawn: it stays
out of git and out of the main export."""
import glob, os, re, sys
from concurrent.futures import ProcessPoolExecutor
from PIL import Image
import split_grounds

Image.MAX_IMAGE_PIXELS = None
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art'))
SCALE = {'lofi3d': 0.6}                       # he is on screen all the time; everything else is half size
OTHERS = 0.5
FOLDERS = ['characters/lofi3d', 'characters/villagers', 'characters/dire_wolf', 'characters/yeti_club', 'characters/yeti_shield', 'characters/yeti_dagger', 'characters/hunter_club', 'characters/hunter_spear', 'characters/yeti_spar', 'characters/yeti_spar_shield', 'characters/mammoth', 'characters/human_spearman', 'characters/human_clubber', 'characters/giant_elk', 'characters/arctic_fox', 'characters/raven', 'world/road/parts', 'world/open/parts', 'world/open/props', 'world/arena/parts', 'world/arena/props', 'world/pass/parts', 'world/pass/props', 'world/pass/ice', 'world/open/lake', 'world/road/pond']      # under art/ (files right in them)


def small(job):
    src, dst, k = job
    im = Image.open(src)
    step = 1 if os.sep + 'parts' + os.sep in src else 4          # (a part of the ground has to stay exactly half as big, or its seams show)
    size = tuple(max(4, round(v * k / step) * step) for v in im.size)
    if im.mode == 'RGBA':                     # colours weighted by how solid they are, or the see-through edge turns dark
        im = im.convert('RGBa').resize(size, Image.LANCZOS).convert('RGBA')
    else:
        im = im.resize(size, Image.LANCZOS)
    im.save(dst, compress_level=3)
    return os.path.basename(dst), im.size


def main():
    split_grounds.main()
    jobs = []
    for f in FOLDERS:
        top, sub = f.split('/', 1)
        if not os.path.isdir(os.path.join(ROOT, top, sub)):
            continue
        out = os.path.join(ROOT, top + '_small', sub)
        os.makedirs(out, exist_ok=True)
        for src in sorted(glob.glob(os.path.join(ROOT, top, sub, '*.png'))):
            name = os.path.basename(src)
            if name.startswith(('coats', 'standin')) or name.endswith('_snow.png'):
                continue                      # a colour table, old stand-ins, the ground's snow masks: small already
            dst = os.path.join(out, name)
            if not os.path.exists(dst) or os.path.getmtime(dst) < os.path.getmtime(src):
                jobs.append((src, dst, SCALE.get(sub, OTHERS)))
            # the same import settings as the full sheet (only the part below [params] is copied; Godot fills in the rest)
            full = open(src + '.import', encoding='utf-8').read()
            params = full[full.index('[params]'):]
            imp = dst + '.import'
            if os.path.exists(imp):
                old = open(imp, encoding='utf-8').read()
                new = old[:old.index('[params]')] + params
                if new != old:
                    open(imp, 'w', encoding='utf-8', newline='\n').write(new)
            else:
                open(imp, 'w', encoding='utf-8', newline='\n').write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://art/%s_small/%s/%s"\n\n%s' % (top, sub, name, params))
    with ProcessPoolExecutor(8) as ex:
        for name, size in ex.map(small, jobs):
            print(name, size, flush=True)
    print('made', len(jobs))


if __name__ == '__main__':
    main()
