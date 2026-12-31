"""Writes index.files.json for the page's loader (index.loader.js): which files the game needs before it starts, which come
after, how big each one is and a fingerprint of its contents. A file that did not change keeps its fingerprint, so a player who
has it never downloads it again.   python tools/web/files_json.py build/web"""
import hashlib, json, os, sys, zlib
D = sys.argv[1]
MUST = ['index.wasm', 'index.pck', 'late_title.pck', 'late_body.pck', 'late_attacks.pck', 'late_villagers.pck']  # all on the loading screen's slider
GAME = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
if 'ROLL_LIVE := true' in open(os.path.join(GAME, 'scripts', 'player', 'sprite_view.gd'), encoding='utf-8').read():
    MUST.append('late_roll.pck')
if os.path.exists(os.path.join(D, 'late_story.pck')): MUST.append('late_story.pck')          # the opening, for New Game
LATER = ['late_wolves.pck', 'late_pass.pck', 'late_spar.pck', 'late_road.pck', 'late_ends.pck', 'late_yeti.pck', 'late_shield.pck', 'late_open.pck', 'late_mammoth.pck', 'late_band.pck', 'late_turns.pck']      # in the order he needs them (the wolves first: Survival can be chosen as soon as the menu is there)
# only fetched when he comes near them (LateArt.want): whoever just plays survival never downloads the hunter of the yard or the boss
ASKED = [n for n in ('late_vine.pck', 'late_yeti_shield.pck', 'late_yeti_dagger.pck', 'late_hunters.pck', 'late_spar.pck', 'late_shield.pck', 'late_mammoth.pck', 'late_band.pck', 'late_arena.pck', 'late_elk.pck', 'late_fox.pck', 'late_raven.pck', 'late_golem.pck') if os.path.exists(os.path.join(D, n))]
LATER = [n for n in LATER if n not in ('late_spar.pck', 'late_shield.pck', 'late_mammoth.pck', 'late_band.pck')]


def entry(name):
    b = open(os.path.join(D, name), 'rb').read()
    e = dict(size=len(b), hash=hashlib.sha256(b).hexdigest()[:16])
    if name.endswith('.wasm'):
        e['down'] = len(zlib.compress(b, 6))            # the server squeezes this one; the drawings are squeezed already
        tight = os.path.join(D, name + '.br')          # squeezed harder beforehand (tools/squeeze_wasm.mjs); older than the file itself = of another build
        if os.path.exists(tight) and os.path.getmtime(tight) >= os.path.getmtime(os.path.join(D, name)):
            e['br'], e['wire'] = name + '.br', os.path.getsize(tight)
    if name == 'index.pck':
        e['wire'] = round(len(zlib.compress(b, 6)) / 1e5) * 100000      # (about what comes over the line, for the number under the slider)
    return e


files = {}
for n in MUST + LATER + ASKED:
    files[n] = entry(n)
    small = n.replace('.pck', '_s.pck')
    if small != n and os.path.exists(os.path.join(D, small)):
        files[n]['apple' if n == 'index.pck' else 'phone'] = dict(file=small, **entry(small))      # (the main file with the smaller village: only iPhones and iPads need it)
# the songs (index.music.js), as the score's own tool lists them (scene -> its songs), with what the loader wants to know about a file
songs = {}
if os.path.exists(os.path.join(D, 'index.music.json')):
    songs = {scene: [dict(s, **entry(s['file'])) for s in l] for scene, l in json.load(open(os.path.join(D, 'index.music.json'))).items()}
# the sound effects: two files, and what is where in them (index.sound.js)
sounds = None
if os.path.exists(os.path.join(D, 'index.sound.json')):
    where = json.load(open(os.path.join(D, 'index.sound.json'))); more = where.pop('more', {}); sounds = dict(list=[dict(name=f, file=f, **entry(f)) for f in where.pop('files')], map=where)
    # those that only some players need, each in a file of its own (index.sound.js also): Lofi's golem, once he is switched on
    if 'static var live := true' not in open(os.path.join(GAME, 'scripts', 'player', 'golem.gd'), encoding='utf-8').read() and '--golem' not in sys.argv:
        gone = more.pop('golem', None)
        if gone and os.path.exists(os.path.join(D, gone['file'])): os.remove(os.path.join(D, gone['file']))
    if more: sounds['more'] = {k: dict(name=v['file'], file=v['file'], takes=v['takes'], **entry(v['file'])) for k, v in more.items()}
# the storyteller's lines (index.voice.json from art_sources/intro/ship.py): one file, and where each line is in it
if sounds and os.path.exists(os.path.join(D, 'index.voice.json')):
    v = json.load(open(os.path.join(D, 'index.voice.json'))); sounds['voice'] = dict(name=v['file'], **v, **entry(v['file']))
LIST = os.path.join(D, 'index.files.json')
with open(LIST + '.new', 'w') as out: json.dump(dict(must=MUST, later=LATER, asked=ASKED, files=files, songs=songs, sounds=sounds), out, indent=1)
os.replace(LIST + '.new', LIST)      # (a new file: another build may share the old one, as a hard link)
w = lambda f: f.get('wire', f.get('down', f['size'])) / 1e6
for who, pick in (('computer', lambda f: f), ('Android', lambda f: f.get('phone', f)), ('iPhone', lambda f: {k: v for k, v in f.get('apple', f.get('phone', f)).items() if k != 'wire'})):
    print('%-9s before the start %5.1f MB, after it %5.1f MB, only when he gets there %5.1f MB' % (who, *(sum(w(pick(files[n])) for n in l) for l in (MUST, LATER, ASKED))))
if sounds: print('effects   %d, %.1f MB' % (len(sounds['map']['takes']), sum(s['size'] for s in sounds['list']) / 1e6))
if songs: print('songs     %s, %.1f MB' % ('  '.join('%s: %s' % (k, ' '.join(s['name'] for s in l)) for k, l in songs.items()), sum(s['size'] for l in songs.values() for s in l) / 1e6))
