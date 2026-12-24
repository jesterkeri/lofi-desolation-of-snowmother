"""The main file once more for phones: index_s.pck, the same as index.pck with smaller pictures of the village (24 Dec 2026, evening: on iPhones the
page was closed for taking too much memory; the paintings lay in the graphics card in full size, 25 MB each).
  python tools/pack_phone.py build/web            after the export and pack_late.gd; the small pictures come from tools/art/make_small.py (art/world_small/, art/ui_small/)
A small picture takes the place of the full one inside the file and says it is as big as the full one (Godot's texture file carries the size it reports
apart from the pixels it holds), so scenes, scripts and shaders need to know nothing about it."""
import glob, hashlib, os, re, struct, sys
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))


def made(imp):
    """The texture file Godot made of a picture (its .import file says where it is)."""
    m = re.search(r'^path="(res://[^"]+)"', open(imp, encoding='utf-8').read(), re.M); return m.group(1) if m else ''


def table(b):
    """Every file in a .pck: path -> (offset, size, md5, flags)."""
    assert b[:4] == b'GDPC'; version, major, minor, patch, flags = struct.unpack_from('<IIIII', b, 4); assert version == 4 and flags == 2, ('an unknown kind of .pck', version, flags)
    base, start = struct.unpack_from('<QQ', b, 24); n, = struct.unpack_from('<I', b, start); at = start + 4; out = []
    for _ in range(n):
        k, = struct.unpack_from('<I', b, at); path = b[at + 4:at + 4 + k].rstrip(b'\0').decode(); at += 4 + k; ofs, size = struct.unpack_from('<QQ', b, at); md5 = b[at + 16:at + 32]; fl, = struct.unpack_from('<I', b, at + 32); at += 36; out.append((path, k, base + ofs, size, md5, fl))
    assert at == len(b) or not b[at:].strip(b'\0'), 'something follows the table'; return base, out


def main(folder):
    b = open(os.path.join(folder, 'index.pck'), 'rb').read(); base, files = table(b)
    for path, _, ofs, size, md5, _ in files: assert hashlib.md5(b[ofs:ofs + size]).digest() == md5, 'I read this file wrongly: ' + path
    swap, saved = {}, 0
    for imp in [i for top in ('world', 'ui') for i in glob.glob(os.path.join(ROOT, 'art', top + '_small', '**', '*.import'), recursive=True)]:
        full = re.sub(r'([\\/]art[\\/]\w+?)_small([\\/])', r'\1\2', imp)
        if os.path.exists(full) and made(imp) and made(full): swap[made(full).replace('res://', '')] = os.path.join(ROOT, made(imp).replace('res://', ''))
    out, rows = bytearray(b[:base]), []; n = 0
    for path, k, ofs, size, md5, fl in files:
        data = b[ofs:ofs + size]; small = swap.get(path.replace('res://', ''))
        if small and os.path.exists(small):
            s = bytearray(open(small, 'rb').read()); assert s[:4] == b'GST2' and data[:4] == b'GST2', path
            s[8:16] = data[8:16]; saved += len(data) - len(s); data = bytes(s); n += 1
        while len(out) % 16: out.append(0)
        rows.append((path, k, len(out) - base, len(data), hashlib.md5(data).digest(), fl)); out += data
    while len(out) % 16: out.append(0)
    start = len(out); out += struct.pack('<I', len(rows))
    for path, k, ofs, size, md5, fl in rows: p = path.encode(); out += struct.pack('<I', k) + p + b'\0' * (k - len(p)) + struct.pack('<QQ', ofs, size) + md5 + struct.pack('<I', fl)
    struct.pack_into('<Q', out, 32, start); f = os.path.join(folder, 'index_s.pck'); open(f, 'wb').write(out); _, again = table(bytes(out)); assert [r[0] for r in again] == [r[0] for r in files]
    print('index_s.pck: %d of %d files are smaller, %.1f MB instead of %.1f' % (n, len(files), len(out) / 1e6, len(b) / 1e6)); assert n, 'no small pictures found: run tools/art/make_small.py and a Godot import first'


if __name__ == '__main__': main(sys.argv[1])
