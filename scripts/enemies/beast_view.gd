class_name BeastView
extends Node2D
## Draws an animal or a yeti enemy from its rendered frames (tools/art/pack_beast.py) with its flat shadow drawing under it. The owner says which way it
## faces and which move it plays; loops can follow the ground speed so paws don't slide. Drawn in nine views from S to N, the left side is mirrored:
## sixteen directions. The two-legged enemies also have the eight views between those for the moves they turn in (standing, walking, running): thirty-two.

const PX_PER_M := 186.0                 ## game px per metre, Lofi's scale
const ISO := 0.5
## Sixteen directions, evenly spaced on the screen, clockwise from east. Until 22 Dec there were eight, picked as if they were spaced on the floor: a wolf
## could be drawn facing 18 degrees off its own path.
const VIEWS := ["e", "d11", "ese", "d34", "se", "d56", "sse", "d79", "s", "d79", "sse", "d56", "se", "d34", "ese", "d11",
	"e", "u11", "ene", "u34", "ne", "u56", "nne", "u79", "n", "u79", "nne", "u56", "ne", "u34", "ene", "u11"]

@export var who := "dire_wolf"
@export var coat := -1                  ## row of the coat strip; -1 = as drawn
@export var sun := "r"                  ## which side of the screen shadows fall to

var move := ""
var done := false                       ## a move that doesn't loop has reached its last drawing
var _t := 0.0
var _dir := 0                           ## 0..31; even where a move only has the sixteen
var _angle := 0.0                       ## the exact screen angle, for moves that only have the eight main directions
var _len := 0.0                         ## seconds this move is stretched to (0 = as made)
var _known: Dictionary                  ## (as in _cache)
var _data: Dictionary
var _body: Sprite2D
var _shade: Sprite2D
var flies := 0.0                        ## px from the ground to the middle of its body while something carries it off its feet; 0 = it stands

static var _cache := {}                 ## name -> {"data", "dir", "pages" and "shadow_pages": the pictures, null as long as nobody has needed one, "first", "whole"}
static var _line: Array[String] = []    ## who is being unpacked slowly, and who comes after


## Loads an animal's drawings ahead of time. In the browser that takes seconds, so do it while a level loads, never when
## the first one jumps out (22 Dec: the game froze for about ten seconds as the first wolf appeared).
static func warm(name_: String) -> void:
	var c := _begin(name_)
	for list: String in ["pages", "shadow_pages"]:
		for i in (c[list] as Array).size():
			_page(c, list, i)
	c["whole"] = true


## What is known of its drawings, without a single picture yet.
static func _begin(name_: String) -> Dictionary:
	if not _cache.has(name_):
		var dir := "res://art/characters/%s/" % name_
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + name_ + ".json"))
		var c := {"data": d, "dir": dir, "pages": [], "shadow_pages": [], "first": false, "whole": false}
		for list: String in ["pages", "shadow_pages"]:
			(c[list] as Array).resize((d[list] as Array).size())
		_cache[name_] = c
	return _cache[name_]


## One of its pictures. Whoever is shown before all of them are unpacked gets the one he needs at once.
static func _page(c: Dictionary, list: String, i: int) -> Texture2D:
	if c[list][i] == null:
		c[list][i] = load(c["dir"] + c["data"][list][i])
	return c[list][i]


## Are its drawings unpacked? In the browser nobody should be put into the world before: he would hold everything up for a second.
static func at_hand(name_: String) -> bool:
	return not OS.has_feature("web") or _cache.has(name_) and _cache[name_]["whole"]


## 0..1: how many of them are unpacked by now, of those that have to be there before it can show itself.
static func share(name_: String) -> float:
	return 1.0 if begun(name_) else float(_cache[name_].get("share", 0.0)) if _cache.has(name_) else 0.0


## Are those here that it is seen in first (warm_first)?
static func begun(name_: String) -> bool:
	return at_hand(name_) or _cache.has(name_) and _cache[name_]["first"]


## Only these moves, seen from these sides: {move: [views]}. The rest can come while it is on already (warm_slowly).
static func warm_first(name_: String, seen: Dictionary, tree: SceneTree) -> void:
	var c := _begin(name_)
	var sides := {"pages": c["data"]["regions"], "shadow_pages": c["data"]["shadows"]["l"]}
	for list: String in sides:
		for m: String in seen:
			for view: String in seen[m]:
				for r: Array in (sides[list].get(view, {}) as Dictionary).get(m, []):
					var i := int(r[0])
					if c[list][i] == null:
						c[list][i] = await Gently.picture(c["dir"] + c["data"][list][i], tree)
	c["first"] = true


## Lets an animal's drawings go again (they take a lot of memory). Whoever is on screen keeps his.
static func forget(name_: String) -> void:
	_cache.erase(name_)


## The same, a page every few frames, so the picture keeps moving meanwhile (Gently), and one animal after the other: whoever was asked for
## first is there first (the wolves, in a survival run). Await it.
## Whoever has pages for its first moves of their own ("first" in its file: pack_beast.py --order) comes in two parts: those go in between at once, and all its others when their turn has come.
static func warm_slowly(name_: String, tree: SceneTree) -> void:
	if _whole(name_):
		return
	if name_ in _line or name_ + FIRST in _line:       # already asked for: wait for it, don't unpack it twice
		while (name_ in _line or name_ + FIRST in _line) and not _whole(name_):
			await tree.process_frame
		return
	var c := _begin(name_)
	var first: Array = (c["data"] as Dictionary).get("first", [])
	if not first.is_empty() and not c["first"]:
		await _turn(name_ + FIRST, tree, true)
		await _unpack(c, [int(first[0]), int(first[1])], tree, name_ + FIRST)
		c["first"] = true
		_line.pop_front()
	await _turn(name_, tree, false)
	await _unpack(c, [(c["pages"] as Array).size(), (c["shadow_pages"] as Array).size()], tree, name_)
	c["whole"] = true
	_line.pop_front()


const FIRST := "!"                              ## (in the line: only its first moves)


## It is here already: the rest of its drawings are next.
static func hurry(name_: String) -> void:
	if _line.find(name_) > 1:
		_line.erase(name_)
		_line.insert(1, name_)


## Waits until this one stands at the head of the line. next: right behind whoever is being unpacked just now.
static func _turn(token: String, tree: SceneTree, next: bool) -> void:
	if next and _line.size() > 1:
		_line.insert(1, token)
	else:
		_line.append(token)
	while _line[0] != token:
		await tree.process_frame


## Its pages up to these: [of the body, of the shadows]. token: its place in the line; it steps aside for somebody's first moves.
static func _unpack(c: Dictionary, upto: Array, tree: SceneTree, token: String) -> void:
	var all := float(int(upto[0]) + int(upto[1]) + 1)
	var n := 0
	for k in 2:
		var list: String = ["pages", "shadow_pages"][k]
		for i in int(upto[k]):
			n += 1
			if not c["first"]:
				c["share"] = n / all
			if c["whole"]:                     # somebody needed them all at once meanwhile
				return
			if _line.size() > 1 and _line[0] == token and _line[1].ends_with(FIRST) and not token.ends_with(FIRST):
				_line[0] = _line[1]
				_line[1] = token
				while _line[0] != token:
					await tree.process_frame
			if c[list][i] == null:
				c[list][i] = await Gently.picture(c["dir"] + c["data"][list][i], tree)


static func _whole(name_: String) -> bool:
	return _cache.has(name_) and _cache[name_]["whole"]


func _ready() -> void:
	var dir := "res://art/characters/%s/" % who
	_known = _begin(who)
	_data = _known["data"]
	_shade = _sprite("Shade", float(_data["shadow_px_per_m"]))
	_shade.material = CastShadow.material_for("sprite")       # hard-edged navy, never twice as dark in the world's shade
	_shade.z_as_relative = false
	_shade.z_index = -1                   # on the ground, under everyone
	_body = _sprite("Body", float(_data["px_per_m"]))
	_body.material = Fine.paint()
	if coat >= 0:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://scripts/fx/coat.gdshader")
		mat.set_shader_parameter("strip", load(dir + "coats.png"))
		mat.set_shader_parameter("row", coat)
		_body.material = mat
	play("idle")


func _sprite(n: String, ppm: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = n
	s.centered = false
	s.region_enabled = true
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.scale = Vector2.ONE * PX_PER_M / ppm
	add_child(s)
	return s


## Starts a move (or carries on with it if it is already playing). seconds > 0 stretches a one-shot to that length.
func play(m: String, seconds := 0.0, restart := false) -> void:
	if m == move and not restart:
		return
	var keep := move.begins_with("prowl") and m.begins_with("prowl")     # the head turns to the other side mid-stride
	move = m
	_len = seconds
	done = false
	if not keep:
		_t = 0.0
	if _dir % 2 != 0 and not fine(m):      # from an in-between view into a move that has none
		_settle(0.0)


## Which way it faces, from a direction on the screen. A little stickiness stops it flickering between two views.
func face(dir: Vector2) -> void:
	if dir.length() < 0.01:
		return
	_angle = dir.angle()
	_settle(0.62)


## The view nearest to the angle, among those this move is drawn in.
func _settle(sticky: float) -> void:
	var step := 1 if fine(move) else 2
	var a := fposmod(_angle, TAU) / (TAU / 32.0)
	if _dir % step != 0 or absf(fposmod(a - _dir + 16.0, 32.0) - 16.0) > sticky * step:
		_dir = int(round(a / step)) * step % 32


## Does this move have the in-between views?
func fine(m: String) -> bool:
	return (_data["regions"].get("d11", {}) as Dictionary).has(m)


## The drawing for this direction: [view, mirrored]. A move not drawn this way round uses the nearest way that is.
func _drawing(m: String) -> Array:
	var exact := fposmod(_angle, TAU) / (TAU / 32.0)
	var toward := 1 if fposmod(exact - _dir + 16.0, 32.0) - 16.0 >= 0.0 else -1     # which neighbour is closer
	for away in 17:
		for side in [toward, -toward]:
			var k := posmod(_dir + side * away, 32)
			if (_data["regions"].get(VIEWS[k], {}) as Dictionary).has(m):
				return [VIEWS[k], k > 8 and k < 24]
	return [VIEWS[0], false]


## Is this move drawn the other way round just now? (Its left is on the right then.)
func mirrored() -> bool:
	return _drawing(move)[1]


## speed: how fast it moves over the floor (floor px/s); running and walking loops keep step with it.
func advance(delta: float, speed := 0.0) -> void:
	var an: Dictionary = _data["anims"][move]
	var secs := float(an["seconds"])
	var stride := float(an["stride_mps"]) * PX_PER_M
	var rate := clampf(absf(speed) / stride, 0.55, 1.9) * (-1.0 if speed < 0.0 else 1.0) if stride > 0.0 else (secs / _len if _len > 0.0 else 1.0)
	_t += delta * rate
	if an["loop"]:
		_t = fposmod(_t, secs)                 # a negative speed walks it backwards
	elif _t >= secs:
		_t = secs
		done = true
	var at: Array = an["at"]
	var i := at.size() - 1
	while i > 0 and float(at[i]) > _t + 0.0005:
		i -= 1
	_show(i)


## Shows the move at a moment of its own time (for moves whose owner keeps the clock: a held wind-up, a fast strike).
func at(seconds: float) -> void:
	var an: Dictionary = _data["anims"][move]
	_t = clampf(seconds, 0.0, float(an["seconds"]))
	done = seconds >= float(an["seconds"])
	var times: Array = an["at"]
	var i := times.size() - 1
	while i > 0 and float(times[i]) > _t + 0.0005:
		i -= 1
	_show(i)


## Seconds into the move that is on.
func clock() -> float:
	return _t


## The move that is on goes on from this moment of it (somebody sets off in the middle of a step).
func wind(seconds: float) -> void:
	_t = seconds


## The way nearest to this one, an angle on the screen, in which a move is drawn. (Lofi's golem only climbs out of the ground facing us.)
func nearest(m: String, angle: float) -> float:
	var exact := fposmod(angle, TAU) / (TAU / 32.0)
	var best := angle
	var least := INF
	for k in 32:
		var off := absf(fposmod(k - exact + 16.0, 32.0) - 16.0)
		if off < least and (_data["regions"].get(VIEWS[k], {}) as Dictionary).has(m):
			least = off
			best = k * TAU / 32.0
	return best


func has(m: String) -> bool:
	return (_data["anims"] as Dictionary).has(m)


## What the drawings know about a move: seconds, strike (when the weapon is at full swing), path (metres it steps forward, per drawing).
func about(m: String) -> Dictionary:
	return _data["anims"][m]


## Off its feet (Lofi's tornado, whirled.gd): the middle of this drawing so many px over the spot where it stands, turned over by so much. Its shadow stays on the ground and
## slides away from under it. Say it again after every new drawing; land() puts it back.
func fly(high: float, turn: float) -> void:
	flies = high
	var c := (_body.offset + _body.region_rect.size * 0.5) * _body.scale
	_body.rotation = turn
	_body.position = Vector2(0, -high) - c.rotated(turn)
	_shade.position = CastShadow.slide(maxf(high + c.y, 0.0))


## How high the middle of this drawing is when it stands.
func middle() -> float:
	return -(_body.offset.y + _body.region_rect.size.y * 0.5) * _body.scale.y


func land() -> void:
	flies = 0.0
	_body.position = Vector2.ZERO
	_body.rotation = 0.0
	_shade.position = Vector2.ZERO


## A still, tinted copy that fades where it was, like the ones Lofi's flash step leaves behind.
func afterimage(tint: Color, life: float) -> void:
	var ghost := Sprite2D.new()
	ghost.texture = _body.texture
	ghost.region_enabled = true
	ghost.region_rect = _body.region_rect
	ghost.centered = false
	ghost.offset = _body.offset
	ghost.flip_h = _body.flip_h
	ghost.texture_filter = _body.texture_filter
	ghost.material = _body.material
	ghost.modulate = tint
	ghost.z_index = -1
	owner_node().add_child(ghost)
	ghost.global_transform = _body.global_transform
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, life)
	tween.tween_callback(ghost.queue_free)


## The world the animal stands in (its owner's parent).
func owner_node() -> Node:
	return get_parent().get_parent()


func _show(i: int) -> void:
	var d := _drawing(move)
	var view: String = d[0]
	var flip: bool = d[1]
	var m := move
	if flip and m.begins_with("prowl"):    # a mirrored drawing looks the other way
		m = "prowl_r" if m == "prowl_l" else "prowl_l"
	_put(_body, "pages", _data["regions"][view][m][i], flip)
	var side := sun if not flip else ("l" if sun == "r" else "r")
	_put(_shade, "shadow_pages", _data["shadows"][side][view][m][i], flip)


func _put(s: Sprite2D, list: String, r: Array, flip: bool) -> void:
	s.texture = _page(_known, list, int(r[0]))
	s.region_rect = Rect2(r[1], r[2], r[3], r[4])
	s.flip_h = flip
	s.offset = Vector2(-float(r[5]) - float(r[3]) if flip else float(r[5]), r[6])
