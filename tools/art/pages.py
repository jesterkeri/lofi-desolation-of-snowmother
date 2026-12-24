"""Where each drawing goes on small pages (tools/art/pack_beast.py, pack_lofi3d.py, repage.py).

A page is at most SIDE x SIDE. The browser unpacks a sheet in one go, about 21 ms for a million pixels, and the game stands still
meanwhile: a 4096 x 4096 sheet was a third of a second, five of them two seconds as the first club yeti came (measured 23 Dec with
tools/web_probe.mjs land). A page of 1024 x 1024 is about a frame, and the game takes them one by one (scripts/boot/gently.gd)."""
SIDE = 1024


def place(sizes, side=SIDE, gap=2):
    """sizes: [(w, h), ...] -> ([(page, x, y), ...] in the same order, [(page width, page height), ...])"""
    side = max([side] + [v for s in sizes for v in s])
    shelves, tops, out = [], [], [None] * len(sizes)               # a shelf: [page, y, height, how far it is filled]
    for k in sorted(range(len(sizes)), key=lambda k: (-sizes[k][1], -sizes[k][0])):
        w, h = sizes[k]
        s = next((s for s in shelves if s[3] + w <= side and h <= s[2]), None)
        if s is None:
            p = next((p for p, t in enumerate(tops) if t + h <= side), None)
            if p is None:
                p = len(tops); tops.append(0)
            s = [p, tops[p], h, 0]; shelves.append(s); tops[p] += h + gap
        out[k] = (s[0], s[3], s[1]); s[3] += w + gap
    pages = []
    for p in range(len(tops)):
        on = [k for k in range(len(sizes)) if out[k][0] == p]
        pages.append(tuple((max(out[k][1 + a] + sizes[k][a] for k in on) + 3) // 4 * 4 for a in (0, 1)))
    return out, pages
