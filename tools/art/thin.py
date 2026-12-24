"""Leaves out drawings of a big animal where little changes from one to the next: the mammoth's 182 drawings from nine sides would be a download
of 100 MB (24 Dec). What stays keeps its own moment, so nothing gets slower or faster.   python tools/art/thin.py <frames folder>/<name>
Writes "keep" into every <move>.json there (which drawings pack_beast.py takes); the pictures stay as they are."""
import json, os, sys
KEEP = {                                         # by how much of the body changes from drawing to drawing (measured from the side and from the front)
    'mammoth': {
        'brace': [0, 1, 3, 4, 5, 7, 8, 10], 'charge_wild': [0, 1, 3, 4, 6, 7, 9, 10, 12, 13, 15, 16, 18, 19], 'charge_toss': [0, 2, 4, 5, 6, 7, 8, 10, 11, 12, 13, 15, 17],
        'skid': [0, 1, 2, 4, 5, 7, 9], 'tusk': [0, 1, 3, 4, 6, 8, 9, 10, 11, 12, 13, 15, 16, 17, 18, 20, 22], 'stomp': [0, 1, 3, 5, 6, 7, 8, 9, 11, 13, 14, 15, 16, 17, 18, 19, 21, 25],
        'roar': [0, 1, 3, 4, 5, 7, 9, 11, 12, 13, 15], 'flinch': [0, 1, 2, 3, 5], 'fall': [0, 2, 4, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]}}
folder = sys.argv[1]
who = os.path.basename(folder.rstrip('/\\'))
was = now = 0
for m in sorted(f[:-5] for f in os.listdir(folder) if f.endswith('.json')):
    p = os.path.join(folder, m + '.json')
    d = json.load(open(p))
    k = [i for i in KEEP.get(who, {}).get(m, range(d['frames'])) if i < d['frames']]
    d.pop('keep', None)
    if len(k) < d['frames']:
        d['keep'] = k
    was += d['frames'] * len(d['views']); now += len(k) * len(d['views'])
    json.dump(d, open(p, 'w'))
print(who, was, 'drawings,', now, 'stay')
