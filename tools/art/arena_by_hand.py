"""The canyon's solid shapes, set by hand (29 Dec 2026). cut_arena.py traces them from the 3D, and the traced ones held Lofi up: edges that were
almost level (a body that runs into a wall less than 15 degrees off head-on stands still), small notches, and two bays that ended at a line in open ground.

Rules for a shape: convex, a little smaller than the drawn foot, front and back edges rise 17 degrees or more, a gap is 60 px wide or shut.
Lofi's body is 30 x 16 px, its middle 4 px above his feet: in front of an edge his feet are 12 to 15 px below it, behind it 4 to 7 px above it.
SORT lies between the two for the whole piece, so nobody is ever drawn behind something he stands in front of.

  python tools/art/arena_by_hand.py [data/levels/arena.json]      puts them into a file that is there already (as often as you like)
cut_arena.py calls by_hand() itself."""
import json, os, sys

# name: (what it takes the place of: every traced hole whose middle lies in this box x0, y0, x1, y1; the new shapes)
HOLES = {
    'arena_tusk_11': ((22640, -5480, 22920, -5350), [[(22676, -5368), (22661, -5382), (22666, -5389), (22882, -5458), (22896, -5445), (22892, -5438)]]),
    'arena_tusk_12': ((21780, -5230, 22030, -5050), [[(21804, -5066), (21789, -5080), (21794, -5091), (21990, -5154), (22008, -5137), (22004, -5131)]]),
    'arena_torn_hide': ((23440, -5340, 23830, -5270), [[(23474, -5308), (23488, -5314), (23502, -5308), (23488, -5302)], [(23770, -5302), (23784, -5308), (23798, -5302), (23784, -5296)]]),
    'arena_cold_fire': ((23720, -4010, 23980, -3870), [[(23738, -3935), (23850, -3990), (23964, -3935), (23850, -3879)]]),
    'arena_ribs_02': ((24200, -4780, 24500, -4530), [[(24222, -4640), (24328, -4742), (24474, -4604), (24350, -4534)]]),
}
# name: the outline from the corner nearest to the first point to the one nearest to the last goes this way instead
OUTLINE = {
    'arena_ribs_01': [(21984, -5312), (22060, -5298), (22210, -5294), (22440, -5364), (22470, -5398), (22400, -5420), (22050, -5424), (22046, -5520), (22072, -5552), (22224, -5568)],
    'arena_ribs_02': [(24604, -4596), (24566, -4584), (24546, -4560), (24536, -4506), (24496, -4502), (24462, -4484), (24458, -4450), (24444, -4384)],
    'arena_tusk_21': [(24444, -4384), (24424, -4374), (24262, -4400), (24184, -4406), (24396, -4336), (24408, -4304)],
}
SORT = {
    'arena_tusk_11_a': -5425, 'arena_tusk_12_a': -5118, 'arena_cold_fire_a': -3931, 'arena_cold_fire_b': -3931,
    'arena_ribs_01_d': -5330, 'arena_ribs_01_e': -5400, 'arena_ribs_02_b': -4596, 'arena_tusk_21_a': -4392,
}


def splice(outline, way):
    near = lambda p: min(range(len(outline)), key=lambda i: (outline[i][0] - p[0]) ** 2 + (outline[i][1] - p[1]) ** 2)
    a, b = near(way[0]), near(way[-1])
    if a > b: raise SystemExit('the outline runs the other way at %s' % (way[0],))
    return outline[:a] + [[float(x), float(y)] for x, y in way] + outline[b + 1:]


def by_hand(outline, holes, props):
    """the same three things with the hand-set shapes in them"""
    outline, holes = [list(p) for p in outline], [list(h) for h in holes]
    for way in OUTLINE.values(): outline = splice(outline, way)
    for (x0, y0, x1, y1), shapes in HOLES.values():
        inside = lambda h: x0 <= sum(p[0] for p in h) / len(h) <= x1 and y0 <= sum(p[1] for p in h) / len(h) <= y1
        holes = [h for h in holes if not inside(h)] + [[[float(x), float(y)] for x, y in s] for s in shapes]
    for p in props: p['sort_y'] = float(SORT.get(p['name'], p['sort_y']))
    return outline, holes, props


if __name__ == '__main__':
    path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'data', 'levels', 'arena.json')
    d = json.load(open(path)); d['walk'], d['holes'], d['props'] = by_hand(d['walk'], d['holes'], d['props'])
    open(path, 'w').write(json.dumps(d)); print('outline %d points, %d holes' % (len(d['walk']), len(d['holes'])))
