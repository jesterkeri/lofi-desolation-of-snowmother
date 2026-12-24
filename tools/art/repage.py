"""Puts drawings that are already packed onto small pages (tools/art/pages.py says why), without rendering or packing anything anew:
the same pixels, moved.   python tools/art/repage.py lofi3d ends side      a group of Lofi's sheets
                          python tools/art/repage.py villagers hunter      somebody of the village
                          python tools/art/repage.py dire_wolf             an animal's or a yeti's
Then make_small.py, set_lofi3d_import.py basis <who>, and a Godot import."""
import glob, json, os, sys
from concurrent.futures import ProcessPoolExecutor
from PIL import Image
import pages

Image.MAX_IMAGE_PIXELS = None
ART = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art', 'characters'))


def leaves(node):
    """Every drawing's [page, x, y, w, h, ...] in a tree of dicts and lists."""
    if isinstance(node, dict): return [r for v in node.values() for r in leaves(v)]
    if node and isinstance(node[0], (int, float)): return [node]
    return [r for v in node for r in leaves(v)]


def move(job):
    folder, files, regions, stem = job
    old = [Image.open(os.path.join(folder, f)).convert('RGBA') for f in files]
    at, sizes = pages.place([(r[3], r[4]) for r in regions])
    new = [Image.new('RGBA', s, (0, 0, 0, 0)) for s in sizes]
    for r, (p, x, y) in zip(regions, at): new[p].paste(old[int(r[0])].crop((r[1], r[2], r[1] + r[3], r[2] + r[4])), (x, y))
    names = ['%s_%d.png' % (stem, i) for i in range(len(new))]
    for n, im in zip(names, new): im.save(os.path.join(folder, n + '.new'), 'PNG', compress_level=6)
    area = lambda l: sum(i.size[0] * i.size[1] for i in l) / 1e6
    return names, at, '%-28s %2d pages of %.1f -> %2d pages, %.1f million pixels' % (stem, len(old), area(old), len(new), area(new))


def main():
    who, groups = sys.argv[1], sys.argv[2:]
    if who == 'villagers':
        for name in groups: one(os.path.join(ART, who), who, name, [])
    else: one(os.path.join(ART, who), who, who, groups)


def one(folder, home, who, groups):
    book = os.path.join(folder, who + '.json'); d = json.load(open(book)); jobs, back = [], []
    if groups:
        for view, v in d['views'].items():
            for g in groups:
                if g in v.get('groups', {}):
                    e = v['groups'][g]; r = leaves(e['regions']); jobs.append((folder, e['pages'], r, 'lofi3d_%s_%s' % (g, view))); back.append((e, 'pages', r))
    else:
        for key, table, stem in (('pages', 'regions', who), ('shadow_pages', 'shadows', who + '_shadow')):
            if key not in d: continue
            r = leaves(d[table]); jobs.append((folder, d[key], r, stem)); back.append((d, key, r))
    gone = {f for j in jobs for f in j[1]}
    with ProcessPoolExecutor(min(6, len(jobs))) as ex: done = list(ex.map(move, jobs))
    for (names, at, says), (entry, key, regions) in zip(done, back):
        entry[key] = names; print(says)
        for r, (p, x, y) in zip(regions, at): r[:3] = [p, x, y]
    sample = next(open(os.path.join(folder, f + '.import'), encoding='utf-8').read() for f in sorted(gone) if os.path.exists(os.path.join(folder, f + '.import')))
    params = sample[sample.index('[params]'):]
    for f in gone:
        for e in ('', '.import'):
            if os.path.exists(os.path.join(folder, f + e)): os.remove(os.path.join(folder, f + e))
    for names, _, _ in done:
        for n in names:
            os.replace(os.path.join(folder, n + '.new'), os.path.join(folder, n))
            open(os.path.join(folder, n + '.import'), 'w', encoding='utf-8', newline='\n').write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://art/characters/%s/%s"\n\n%s' % (home, n, params))
    json.dump(d, open(book, 'w'), **(dict(indent=1) if groups else {}))


if __name__ == '__main__':
    main()
