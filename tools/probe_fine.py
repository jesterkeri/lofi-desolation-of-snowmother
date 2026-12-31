"""What tools/probe_fine.gd has drawn, compared: how near the way before and the way now come to a perfect picture (dB: more is nearer), and a board to look at.
  python tools/probe_fine.py build/clips board.png"""
import sys
import numpy as np
from PIL import Image, ImageDraw
D, OUT = sys.argv[1:3]
PEOPLE = ['Lofi', 'wolf', 'club yeti', 'spear coward', 'shield yeti', 'golem', 'mother', 'round one']
rows = []
print('%-15s %s' % ('window', '  '.join('%-13s' % p for p in PEOPLE)))
for w in ('his', '1080p', '1080p_browser', '1080p_boss', '1366x768', 'small'):
    was, now = (np.asarray(Image.open('%s/fine_%s_%s.png' % (D, w, h)).convert('RGB'), dtype=np.float32) for h in ('was', 'now'))
    p = np.asarray(Image.open('%s/fine_%s_perfect.png' % (D, w)).convert('RGB'), dtype=np.float32); p = p.reshape(p.shape[0] // 4, 4, p.shape[1] // 4, 4, 3).mean((1, 3))
    line = []
    for i in range(8):
        a, b = 185 * i, min(185 * i + 185, was.shape[1]); q = [10 * np.log10(255 ** 2 / max(np.mean((v[:, a:b] - p[:, a:b]) ** 2), 1e-9)) for v in (was, now)]; line.append('%4.1f -> %4.1f ' % tuple(q))
    print('%-15s %s' % (w, '  '.join(line))); rows.append((w, was, now, p))
Z = 3; pick = [(0, 60, 130, 100, 150), (1, 40, 150, 140, 120)]
tiles = []
for w, was, now, p in rows:
    row = []
    for i in (0, 1, 2, 6):
        ys, xs = np.nonzero(np.abs(p[:, 185 * i:185 * i + 185] - np.array([204, 217, 237])).sum(2) > 60); cx, cy = 185 * i + int(np.median(xs)), int(np.percentile(ys, 30)); x0, y0 = max(cx - 32, 0), max(cy - 32, 0)
        for v in (was, now, p): row.append(Image.fromarray(np.clip(v[y0:y0 + 64, x0:x0 + 64], 0, 255).astype(np.uint8)).resize((64 * Z, 64 * Z), Image.NEAREST))
    tiles.append((w, row))
W = sum(t.width + (4 if (k + 1) % 3 else 16) for k, t in enumerate(tiles[0][1])) + 130; H = len(tiles) * (64 * Z + 8) + 26; board = Image.new('RGB', (W, H), (24, 28, 40)); d = ImageDraw.Draw(board)
for r, (w, row) in enumerate(tiles):
    x = 130; y = 26 + r * (64 * Z + 8); d.text((6, y + 80), w, fill=(230, 235, 245))
    for k, t in enumerate(row):
        if r == 0: d.text((x + 4, 8), ('before', 'now', 'perfect')[k % 3], fill=(230, 235, 245))
        board.paste(t, (x, y)); x += t.width + (4 if (k + 1) % 3 else 16)
board.save(OUT); print('board', board.size)
