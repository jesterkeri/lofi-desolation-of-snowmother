"""Store the world's paintings and the interface as high-quality lossy pictures instead of lossless (23 Dec: the download was 276 MB).

  python tools/art/set_world_import.py [quality, default 0.92]      then import again

Masks, noise and colour tables stay exact: shaders read numbers from them, not pictures.
"""
import glob, os, re, sys
q = float(sys.argv[1]) if len(sys.argv) > 1 else 0.92
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')
EXACT = ('mask', '_snow', 'noise', 'height', 'flow', 'coats', 'icon', 'plate', 'track', 'fill')
n = 0
for d in ('art/world/village_b', 'art/world/yard2', 'art/world/street', 'art/world/below', 'art/world/road', 'art/world/open', 'art/world/pass', 'art/world/arena', 'art/story', 'art/ui/hud', 'art/ui/portraits', 'art/ui/title'):
    for imp in glob.glob(os.path.join(ROOT, d, '**', '*.import'), recursive=True):
        b = os.path.basename(imp).lower()
        if any(k in b for k in EXACT) or not os.path.exists(imp[:-7]):
            continue
        s = open(imp, encoding='utf-8').read()
        if 'importer="texture"' not in s:
            continue
        s2 = re.sub(r'compress/mode=\d+', 'compress/mode=1', s)
        s2 = re.sub(r'compress/lossy_quality=[\d.]+', 'compress/lossy_quality=%.2f' % q, s2)
        if s2 != s:
            open(imp, 'w', encoding='utf-8', newline='\n').write(s2)
            n += 1
print('lossy', q, 'on', n, 'pictures')
