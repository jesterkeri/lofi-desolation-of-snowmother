"""Set the import options of Lofi's sprite sheets.

The 1.5x sheets would need about 590 MB of video memory as plain RGBA, too much
for a browser game. Basis Universal (UASTC) keeps them at 8 bits per pixel on the GPU (about 200 MB with mipmaps,
transcoded at load to whatever the GPU supports) at a download size close to the PNGs. Measured on one atlas page:
lossless 5.2 MB file / 32 bpp in memory, lossy WebP 3.0 MB / 32 bpp, Basis UASTC 4.8 MB / 8 bpp (with mipmaps).
Mipmaps keep the sheets smooth when drawn smaller than rendered.

 python tools/art/set_lofi3d_import.py [basis|lossy] [folder under art/characters, default lofi3d]

Run after pack_lofi3d.py and a Godot import pass (so every PNG has its .import file), then import again.
"""
import glob, os, re, sys

mode = sys.argv[1] if len(sys.argv) > 1 else 'basis'
sub = sys.argv[2] if len(sys.argv) > 2 else 'lofi3d'
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'art', 'characters', sub)
n = 0
for imp in glob.glob(os.path.join(root, ('lofi3d_' if sub == 'lofi3d' else '') + '*.png.import')):
    if not os.path.exists(imp[:-len('.import')]) or os.path.basename(imp).startswith('coats'):       # a colour table must stay exact
        continue
    s = open(imp, encoding='utf-8').read()
    if mode == 'basis':
        s2 = re.sub(r'compress/mode=\d+', 'compress/mode=4', s)
        s2 = re.sub(r'compress/uastc_level=\d+', 'compress/uastc_level=2', s2)
        s2 = re.sub(r'compress/rdo_quality_loss=[\d.]+', 'compress/rdo_quality_loss=1.0', s2)
    else:
        s2 = re.sub(r'compress/mode=\d+', 'compress/mode=1', s)
        s2 = re.sub(r'compress/lossy_quality=[\d.]+', 'compress/lossy_quality=0.85', s2)
    s2 = re.sub(r'mipmaps/generate=(true|false)', 'mipmaps/generate=true', s2)
    if s2 != s:
        open(imp, 'w', encoding='utf-8', newline='\n').write(s2); n += 1
print('updated', n, 'import files to', mode)
