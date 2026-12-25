class_name IcePatch
extends Node2D
## A frozen lake or pond that Lofi can use as a trap (data/levels/lake.json, pond.json from tools/art/cut_lake.py). - A piece gives way a second after
## Lofi has stepped on it (not when he flash steps over it). Enemies alone don't break it. - His slam on the ice, or from the bank into it, breaks all of
## it, from the blow outward. Whoever strikes from the bank stays on the
##   bank: every move of the combo carries him forward, the slam over 200 px, and he would go in with the ones he has trapped.
## - "Break the ice": on the bank, after he has crossed it or while a hunter is on it, one press of the talk button does the slam at once.
##   His other strikes don't break it.
## - His tornado breaks the pieces it passes over. Whom it carries is in the air and doesn't fall in; whoever comes
##   down over open water does. It never works against him: the piece he stands on and those next to it wait until he is off them, his own weight still
##   breaks the one under him a second after he has stepped on it, and if he goes in because it has cut him off, that costs him nothing.
## - Whoever is on a piece as it goes drowns, and counts as beaten. Lofi himself loses a little health and is back on the bank.
## - What is broken is shut for everybody until he rests at a fire: walls, and the enemies' net leads round it (Ways).
## Its pictures are only there while he is near. While the open water isn't painted yet (no "water" in the file) the ice is firm ground.
## How the breaking looks: ice_sheet.gd. Put it into a level beside the World; group "ice": again() after a rest.

signal fell_in(who: Node2D)

const SHEET := preload("res://scripts/world/ice_sheet.gd")
const UNDER := preload("res://scripts/fx/ice_under.gdshader")
const NEAR := 1750.0                              ## px between Lofi and the ice when its pictures come, and when they go (like Outland)
const FAR := 3200.0
const UNDER_FOOT := 1.0                           ## seconds from his first step on a piece until it gives way
const REACH := 430.0                              ## px from the edge of the ice where he is offered to break it: running, he is that far within a second
const NEAR_IT := 190.0                            ## ... and from closer than this he slams where he stands; from further away he comes down BESIDE it
const BESIDE := 130.0
const SLID := 110.0                               ## px he may be back on the ice when he has pressed: turning round at a run carries him that far
const COST := 0.10                                ## of his health, when he falls in himself. It never kills him.
const ROOM := 26.0                                ## px an enemy keeps from the edge of the water
const RIM := 1 << 20                              ## a collision layer of its own: the edge of the ice, only for strikes from the bank
const DOWN := 0.9                                 ## seconds until the water has closed over him ...
const OUT := 0.42                                 ## ... and from the edge of the water back onto his feet
const GONE_UNDER := 4.4                           ## seconds until nothing is left of somebody who drowns

@export_file("*.json") var data_path := ""
@export var pack := ""                            ## the web file its pictures come in (LateArt); empty = always there

var ice := PackedVector2Array()                   ## its edge
var box := Rect2()
var gone := {}                                    ## the pieces nobody can stand on, until he rests: number -> true
var sheet: Node2D                                 ## how it looks, while he is near
var _d := {}
var _walls: StaticBody2D
var _net := PackedInt32Array()                    ## spots of the enemies' net (Ways) that are off meanwhile
var _drowning: Array[Dictionary] = []
var _his := {}                                    ## Lofi's own way through the water, while it lasts
var _firm := Vector2.INF                          ## where he last stood beside the ice
var _landed := true
var _strikes := false                             ## he is in the middle of his combo ...
var _from_bank := false                           ## ... and began it beside the ice
var _held := false                                ## so its edge holds him back just now
var _ask: TalkSpot                                ## "Break the ice", with the button of the device in hand
var _crossed := false                             ## he has been on it, and is still about
var _wish := 0.0                                  ## seconds that his press still counts
var _meant := false                               ## this slam is meant for the ice
var _struck := false                              ## his slam is on its way through all of it: nothing left to offer
var _slides := 0.26                               ## (his own wall_min_slide_angle)
var _coming := false
var _ear := Node2D.new()                          ## where a sound comes from
var _heard := {}
var _his_piece := -1                              ## the piece under his feet, and how long he has been on it
var _his_time := 0.0
var _cut_off := false                             ## his tornado has broken ice while he was on it himself


func _ready() -> void:
	add_to_group("ice")
	z_as_relative = false
	z_index = -5                                  # over the ground's pictures and the prints in them, under shade, shadows and everybody
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(data_path)) if FileAccess.file_exists(data_path) else null
	if d is Dictionary:
		_d = d
	if not _d.get("water") is Dictionary or not _d.get("picture") is Dictionary:
		set_physics_process(false)
		return
	ice = _points(_d["ice"])
	box = Rect2(ice[0], Vector2.ZERO)
	for p in ice:
		box = box.expand(p)
	add_child(_ear)
	_walls = StaticBody2D.new()
	_walls.name = "Walls"
	_walls.collision_layer = 1
	_walls.collision_mask = 0
	add_child(_walls)
	var rim := StaticBody2D.new()
	rim.name = "Rim"
	rim.collision_layer = RIM
	rim.collision_mask = 0
	var edge := CollisionPolygon2D.new()
	edge.polygon = ice
	rim.add_child(edge)
	add_child(rim)
	_ask = TalkSpot.new()
	_ask.name = "Ask"
	_ask.word = "Break the ice"
	_ask.radius = 0.0                             # (off)
	add_child(_ask)
	_ask.used.connect(func() -> void: _wish = 0.6)


func _exit_tree() -> void:
	_open_net()


static func _points(a: Array) -> PackedVector2Array:
	return PackedVector2Array(a.map(func(q: Array) -> Vector2: return Vector2(q[0], q[1])))


func _physics_process(delta: float) -> void:
	var lofi := get_tree().get_first_node_in_group("player") as Lofi
	if lofi == null:
		return
	_look_after(lofi)
	_under(delta)
	if not _his.is_empty():
		_his_way(lofi, delta)
	if sheet == null:
		_hold_back(lofi, false)
		_ask.radius = 0.0
		return
	_blow(lofi)
	_offer(lofi, delta)
	var i := _piece(lofi.global_position)
	_his_time = _his_time + delta if i == _his_piece else 0.0
	_his_piece = i
	if i < 0:
		if _his.is_empty():
			_firm = lofi.global_position
			_cut_off = false
	elif _stands(lofi):
		if not gone.has(i):
			sheet.step_on(lofi.global_position, UNDER_FOOT)
		elif _in_water(lofi.global_position):
			_he_falls(lofi)


## The pictures come when he comes near and go when he is far away; what is broken stays broken.
func _look_after(lofi: Lofi) -> void:
	var far := Outland.distance(box, lofi.global_position)
	if sheet and far > FAR and _his.is_empty():
		sheet.queue_free()
		sheet = null
	elif sheet == null and far < NEAR and not _coming and (pack == "" or LateArt.has(pack)):
		_coming = true
		var got := {}
		for what: String in ["picture", "water", "front"]:
			if _d.get(what) is Dictionary:
				got[what] = await Gently.picture(_d[what]["texture"], get_tree())
				if not is_inside_tree():
					return
		_coming = false
		sheet = SHEET.new()
		sheet.name = "Sheet"
		_struck = false
		sheet.set("fine", not (OS.has_feature("web_android") or OS.has_feature("web_ios")))
		add_child(sheet)
		sheet.setup(_d, got["picture"], got["water"], got.get("front"))
		if not gone.is_empty():
			sheet.already(gone.keys())
		sheet.connect("shaken", _on_shaken)
		sheet.connect("closed", _on_closed)
		sheet.connect("said", _say)


# --- breaking ---------------------------------------------------------------------------------------------------------

## His tornado stands here and is so wide (floor px): the ice under it breaks, piece by piece.
func storm(at: Vector2, wide: float) -> void:
	if sheet == null or not box.grow(wide).has_point(at):
		return
	for i in sheet.slabs.size():
		if gone.has(i) or _spared(i) or not sheet.slabs[i]["state"] in [SHEET.WHOLE, SHEET.LOOSE]:
			continue
		if _off_piece(sheet.slabs[i]["outline"], at) < wide:
			sheet.storm(i, at, _spared)
			_cut_off = _cut_off or _his_piece >= 0


## Not under him, as long as the ice would hold him anyway, and not beside him: he can always get away.
func _spared(i: int) -> bool:
	return _his_piece >= 0 and (_his_time < UNDER_FOOT if i == _his_piece else _his_piece in sheet.slabs[i]["near"])


## Floor px from a spot to the nearest point of a piece.
static func _off_piece(p: PackedVector2Array, at: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(at, p):
		return 0.0
	var best := INF
	var on_floor := Vector2(1.0, 1.0 / Lofi.ISO_Y)
	for i in p.size():
		best = minf(best, Geometry2D.get_closest_point_to_segment(at * on_floor, p[i] * on_floor, p[(i + 1) % p.size()] * on_floor).distance_to(at * on_floor))
	return best


## Is there open water here, or ice? (for what stands or falls on it: Tornado)
func is_water(p: Vector2) -> bool:
	return sheet != null and gone.has(_piece(p))


func is_ice(p: Vector2) -> bool:
	return sheet != null and _on_it(p, 0.0)


## Somebody whom the tornado has let go of comes down here.
func comes_down(who: Node2D) -> void:
	if not is_water(who.global_position):
		return
	if int(who.get("hp")) > 0:
		_drown(who)
	elif who is DireWolf or who is YetiMob:
		_wash_away(who)


## The piece under these feet, -1 = none.
func _piece(p: Vector2) -> int:
	if not box.has_point(p):
		return -1
	var i: int = sheet.slab_at(p)
	if i < 0 and Geometry2D.is_point_in_polygon(p, ice):                    # right on a crack
		for by: Vector2 in [Vector2(9, 0), Vector2(-9, 0), Vector2(0, 7), Vector2(0, -7)]:
			if i < 0:
				i = sheet.slab_at(p + by)
	return i


## Is he really in the open water? A wolf's body behind him can shove him a few px over its edge: the wall there puts him back by itself.
func _in_water(p: Vector2) -> bool:
	return [Vector2(16, 0), Vector2(-16, 0), Vector2(0, 14), Vector2(0, -14)].all(func(by: Vector2) -> bool: return gone.has(_piece(p + by)))


## Has the ice his weight just now? Not while he is in the air (the slam's hang), flashes past, or somebody else moves him.
func _stands(lofi: Lofi) -> bool:
	return _his.is_empty() and not lofi.resting and lofi.state != Lofi.State.DEAD and lofi.state != Lofi.State.FLASH_STEP and lofi.rig.visible and lofi.rig.position.y > -12.0


## His combo: begun on the bank, the edge of the ice holds him back; and the moment his slam lands.
func _blow(lofi: Lofi) -> void:
	var strikes := lofi.state == Lofi.State.ATTACK
	if strikes and not _strikes:
		_from_bank = _piece(lofi.global_position) < 0
	_strikes = strikes
	_hold_back(lofi, strikes and _from_bank and _on_it(lofi.global_position, 260.0))
	var down: bool = strikes and lofi.combo_index == (lofi.get("_moves") as Array).size() - 1 and lofi.get("_slam_landed")
	var way := Vector2(lofi.aim.x, lofi.aim.y / Lofi.ISO_Y).normalized()
	way.y *= Lofi.ISO_Y
	if down and not _landed:
		var at := lofi.global_position + way * Lofi.SLAM_IMPACT_M * float(lofi.call("_px_per_m"))
		if _meant and not _on_it(at, 0.0):          # (somebody beside him drew the blow aside)
			at = _edge(at).move_toward(box.get_center(), 40.0)
		if _on_it(at, 40.0) or _on_it(lofi.global_position, 0.0):
			sheet.slam(at)
			_struck = true
			for e in get_tree().get_nodes_in_group("enemies"):      # his blade doesn't knock them off the ice he breaks under them
				if (e as Node2D).global_position.distance_to(at) < 380.0 and _piece((e as Node2D).global_position) >= 0:
					_stumble(e, 1.0)
	_landed = down
	if not strikes or down:
		_meant = false


## One press instead of the whole combo.
func _offer(lofi: Lofi, delta: float) -> void:
	var edge := _edge(lofi.global_position)
	var away := edge.distance_to(lofi.global_position)
	var on := _piece(lofi.global_position) >= 0
	if on:
		_crossed = true
	elif away > 700.0:
		_crossed = false
	var could: bool = not _struck and gone.size() < (_d["slabs"] as Array).size() and _his.is_empty() \
		and not lofi.resting and lofi.state != Lofi.State.DEAD and bool(lofi.get("_attacks_in")) and (_crossed or _hunted_over_it(lofi))
	var was := _ask.radius > 0.0
	var from := lofi.global_position                # where he slams from
	if could and on:
		from = edge + (edge - from).normalized() * 46.0
	elif could and away > NEAR_IT:
		from = edge + (from - edge).normalized() * BESIDE
	var can: bool = could and (away < SLID and was if on else away < (REACH + 60.0 if was else REACH)) \
		and (from == lofi.global_position or Ground.clear_way(get_world_2d().direct_space_state, lofi.global_position, from, 20.0, 4.0))
	var slams: bool = lofi.state == Lofi.State.ATTACK and lofi.combo_index == (lofi.get("_moves") as Array).size() - 1
	_ask.radius = REACH + 80.0 if can and not slams else 0.0
	if can:
		_ask.global_position = edge                 # as near as the ice is: beside a fire or a stone the nearer one answers
		(_ask.get("_prompt") as Control).position = lofi.global_position - edge + Vector2(-(_ask.get("_prompt") as Control).size.x / 2.0, -232.0)
	_wish = maxf(_wish - delta, 0.0)
	if _wish > 0.0 and can and not slams and lofi.state in [Lofi.State.IDLE, Lofi.State.RUN, Lofi.State.ATTACK]:      # (in a roll or a dash it waits for the end)
		_wish = 0.0
		_meant = true
		lofi.set("_goal", Vector2.INF)
		lofi.call("_set_sword_drawn", true)
		lofi.call("_begin_move", (lofi.get("_moves") as Array).size() - 1, _best_way(lofi, from))
		lofi.global_position = from                 # (he has vanished in smoke by now, and comes down at the edge)


## Where he turns for it: to the nearest hunter on the ice, or to its middle, and from there to where his blade meets ice that still
## holds. (He comes off it over pieces that are gone a moment later: straight back, the blow would land in the water.)
func _best_way(lofi: Lofi, at: Vector2) -> Vector2:
	var to := box.get_center()
	var near := INF
	for e in get_tree().get_nodes_in_group("enemies"):
		var there := (e as Node2D).global_position
		if there.distance_to(at) < near and e.get("target") == lofi and _piece(there) >= 0:
			near = there.distance_to(at)
			to = there
	var first := (to - at).normalized()
	for turn: float in [0.0, 0.2, -0.2, 0.4, -0.4, 0.6, -0.6, 0.8, -0.8, 1.0, -1.0, 1.2, -1.2]:
		var i := _piece(_lands_at(lofi, at, first.rotated(turn)))
		if i >= 0 and not gone.has(i) and not sheet.slabs[i]["state"] in [SHEET.CRACKING, SHEET.GONE]:
			return first.rotated(turn)
	return first


## Where his blade comes down when he slams that way from here: the move carries him to the edge of the ice at most (_hold_back).
func _lands_at(lofi: Lofi, from: Vector2, way: Vector2) -> Vector2:
	var step := Vector2(way.x, way.y / Lofi.ISO_Y).normalized() * float(lofi.call("_px_per_m"))
	step.y *= Lofi.ISO_Y
	var t := lofi.tuning
	var to := from + step * (t.slam_hop + t.slam_drift + t.slam_dive_forward) * t.combo_lunge_scale
	for i in ice.size():
		var edge: Variant = Geometry2D.segment_intersects_segment(from, to, ice[i], ice[(i + 1) % ice.size()])
		if edge != null:
			to = edge
	return to + step * Lofi.SLAM_IMPACT_M


## Is somebody who is after him on the ice just now?
func _hunted_over_it(lofi: Lofi) -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.get("target") == lofi and _piece((e as Node2D).global_position) >= 0:
			return true
	return false


func _hold_back(lofi: Lofi, on: bool) -> void:
	if on:
		if not _held:
			_slides = lofi.wall_min_slide_angle
		lofi.collision_mask |= RIM
		lofi.wall_min_slide_angle = 1.3             # he stops there, he doesn't slide along it
	elif _held:                                     # (also when he broke the move off, with a dash or a roll)
		lofi.collision_mask &= ~RIM
		lofi.wall_min_slide_angle = _slides
	_held = on


## He loses his footing for so long.
static func _stumble(e: Node, seconds: float) -> void:
	if e.has_method("hold"):
		e.call("hold", seconds)


## Is this spot on the ice, or at most so far from it?
func _on_it(p: Vector2, by: float) -> bool:
	return box.grow(by).has_point(p) and (Geometry2D.is_point_in_polygon(p, ice) or _edge(p).distance_to(p) < by)


## The point on its edge that is nearest to here.
func _edge(p: Vector2) -> Vector2:
	var best := Vector2.INF
	for i in ice.size():
		var q := Geometry2D.get_closest_point_to_segment(p, ice[i], ice[(i + 1) % ice.size()])
		if q.distance_squared_to(p) < best.distance_squared_to(p):
			best = q
	return best


## His blow has reached this piece. Whoever is on it loses his footing until it gives way: nobody outruns the break (it is slow, a wolf
## at full speed would be on the bank before it).
func _on_shaken(i: int) -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if _piece((e as Node2D).global_position) == i:
			_stumble(e, 0.7)


## A piece is gone: whoever is on it goes with it, and nobody comes there any more.
func _on_closed(i: int) -> void:
	if gone.has(i):
		return
	gone[i] = true
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Node2D and _piece((e as Node2D).global_position) == i and not e.has_node("Whirled"):
			_drown(e)
	var lofi := get_tree().get_first_node_in_group("player") as Lofi
	if lofi:
		for c in lofi.get_parent().get_children():        # and whoever lies there beaten
			if (c is DireWolf or c is YetiMob) and int(c.get("hp")) <= 0 and _piece((c as Node2D).global_position) == i and not c.has_node("Whirled"):
				_wash_away(c)
		if _stands(lofi) and _piece(lofi.global_position) == i:
			_he_falls(lofi)
	_wall(i)
	_shut_net(i)


func _wall(i: int) -> void:
	var c := CollisionPolygon2D.new()
	c.polygon = _points(_d["slabs"][i]["outline"])
	_walls.add_child(c)


## The enemies' net without the spots in this piece: they run round it.
func _shut_net(i: int) -> void:
	if not Ways._read():
		return
	var free := Ways._free
	for p: PackedVector2Array in Geometry2D.offset_polygon(_points(_d["slabs"][i]["outline"]), ROOM):
		var b := Rect2(p[0], Vector2.ZERO)
		for q in p:
			b = b.expand(q)
		var from := Vector2i(((b.position - Ways._from) / Ways._step).floor())
		var to := Vector2i(((b.end - Ways._from) / Ways._step).ceil())
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				var k := y * Ways._w + x
				if Ways._is_free(x, y) and not k in _net and Geometry2D.is_point_in_polygon(Ways._at(k), p):
					_net.append(k)
	for k in _net:
		free[k >> 3] = free[k >> 3] & ~(1 << (7 - (k & 7)))
	Ways._free = free
	Ways._goal = -1                                 # what it knows about distances is no longer true
	Ways.shut_big(_net)


func _open_net() -> void:
	if _net.is_empty():
		return
	var free := Ways._free
	for k in _net:
		free[k >> 3] = free[k >> 3] | (1 << (7 - (k & 7)))
	Ways._free = free
	Ways._goal = -1
	Ways.open_big()
	_net.clear()


## Frozen over again: he has rested at a fire (Story.things_again()), or a new game begins.
func again() -> void:
	gone.clear()
	_cut_off = false
	_crossed = false
	_struck = false
	if _walls:
		for c in _walls.get_children():
			c.queue_free()
	_open_net()
	for w in _drowning:
		if is_instance_valid(w["who"]):
			(w["who"] as Node).queue_free()
	_drowning.clear()
	if sheet:
		sheet.again()


# --- drowning ---------------------------------------------------------------------------------------------------------

## An enemy goes in. It counts like one that he has beaten: the points, his health, the pack, the place it kept.
func _drown(e: Node2D) -> void:
	var at := e.global_position
	sheet.plunge(at)
	_say("in", at)
	fell_in.emit(e)
	if not e.has_method("_die"):
		e.queue_free()
		return
	var ahead := (e.get("velocity") as Vector2).limit_length(480.0) * 0.145
	var giant := e is Mammoth                       # (one of the hunt's: the ice breaks under it as under anybody, and it goes in with a great splash)
	if giant:
		for side in [-1.0, -0.5, 0.5, 1.0]:
			sheet.plunge(at + Mammoth._screen((e as Mammoth)._floor_dir() * Mammoth.LONG * side), 1.6)
		_say("in", at)
	e.set("stays", true)                            # it doesn't fade away by itself: the water takes it
	e.set_meta("in_water", true)
	e.set("hp", 0)
	e.call("_die")
	_no_body(e)
	e.set_physics_process(false)
	e.set("velocity", Vector2.ZERO)
	var view := e.get("view") as BeastView
	if view:
		view.play("charge" if giant else "run", 0.0, true)
		wet(view.get_node("Body") as Sprite2D, int(e.get("coat")) if e.get("coat") != null else -1)
	_drowning.append({"who": e, "view": view, "at": at, "on": ahead, "tall": 3.4 if giant else (1.6 if e is YetiMob else 1.0), "s": 0.0, "lies": false})


## The place it kept doesn't look for its body any more (or a saved game would lay it onto the lake again).
func _no_body(who: Node2D) -> void:
	var story := get_tree().get_first_node_in_group("story")
	if story:
		for place: Encounter in story.get("encounters"):
			for k: int in place.fallen.keys():
				if is_same(place.fallen[k], who):
					place.fallen.erase(k)


## Someone who lies there beaten sinks with the ice.
func _wash_away(c: Node2D) -> void:
	if _drowning.any(func(w: Dictionary) -> bool: return is_same(w["who"], c)):
		return
	_no_body(c)
	c.set_physics_process(false)
	_drowning.append({"who": c, "view": null, "at": c.global_position, "on": Vector2.ZERO, "tall": 1.0, "s": 0.0, "lies": true})


## How deep somebody is after so many seconds: in he goes, paddles for a moment, and the water closes over him. Slowly, like the ice.
static func deep(s: float) -> float:
	if s < 0.9:
		return 46.0 * smoothstep(0.0, 0.9, s)
	if s < 2.1:
		return 46.0 + sin((s - 0.9) * 6.0) * 3.5
	return 48.8 + (s - 2.1) * 24.0 + pow(s - 2.1, 2.0) * 16.0


## What lies under the waterline is gone, and the fur keeps its colour.
static func wet(body: Sprite2D, coat := -1) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = UNDER
	m.set_shader_parameter("row", coat)
	if coat >= 0:
		m.set_shader_parameter("strip", load("res://art/characters/dire_wolf/coats.png"))
	body.material = m
	return m


func _under(delta: float) -> void:
	if _drowning.is_empty():
		return
	for w in _drowning:
		if not is_instance_valid(w["who"]):
			w["s"] = 99.0
			continue
		var who: Node2D = w["who"]
		var look: Node2D = who.get("look") if "look" in who else w["view"]
		if look == null:
			w["s"] = 99.0
			continue
		var was := float(w["s"])
		var s := was + delta
		w["s"] = s
		if w["lies"]:
			look.position.y = 9.0 * s
			look.modulate.a = 1.0 - smoothstep(0.3, 1.7, s)
			if s > 1.7:
				who.queue_free()
			continue
		var on := (w["on"] as Vector2) * (1.0 - exp(-2.4 * s))
		look.position = on + Vector2(0, deep(s) * float(w["tall"]))
		var view: BeastView = w["view"]
		if view:
			(view.get_node("Shade") as Sprite2D).modulate.a = 1.0 - clampf(s / 0.35, 0.0, 1.0)
			var m := (view.get_node("Body") as Sprite2D).material as ShaderMaterial
			m.set_shader_parameter("line", who.global_position.y + on.y + 15.0)
			m.set_shader_parameter("clock", s)
			view.advance(delta, 480.0 if s < 0.5 else (300.0 if s < 2.4 else 140.0))
		if sheet:
			for r: Array in [[0.4, 0.9], [1.0, 0.5], [1.7, 0.5], [2.4, 0.6], [3.2, 0.9]]:
				if was < float(r[0]) and s >= float(r[0]):
					sheet.ring((w["at"] as Vector2) + on, r[1])
					if float(r[0]) > 3.0:
						_say("splash", w["at"])
		if s > GONE_UNDER:
			who.queue_free()
	_drowning = _drowning.filter(func(w: Dictionary) -> bool: return float(w["s"]) <= GONE_UNDER and not (w["lies"] and float(w["s"]) > 1.7))


# --- Lofi himself -----------------------------------------------------------------------------------------------------

## The ice goes under his feet: down, along under water to the nearest bank, and out again, a little worse for it.
func _he_falls(lofi: Lofi) -> void:
	var at := lofi.global_position
	sheet.plunge(at)
	_say("in", at)
	fell_in.emit(lofi)
	lofi.call("_end_move_visuals")                  # whatever he was doing is over
	lofi.call("_cancel_move_tr")
	lofi.set("_after", "")
	lofi.set("_goal", Vector2.INF)
	lofi.set("_combo_next", 0)
	lofi.set("_combo_queued", false)
	lofi.set("_was_running", false)
	lofi.combo_index = -1
	lofi.hit_shape.set_deferred("disabled", true)
	lofi.call("_set_sword_drawn", false)
	lofi.state = Lofi.State.IDLE
	lofi.velocity = Vector2.ZERO
	lofi.resting = true
	lofi.invincible = true
	lofi.set_physics_process(false)
	lofi.call("_play", "run")
	var view := lofi.get("_view") as Node2D
	view.set_block_signals(true)                    # no steps in the water
	var body := lofi.body_sprite()
	var shadow := lofi.get_node_or_null("CastShadow") as Node2D
	if shadow:
		shadow.process_mode = Node.PROCESS_MODE_DISABLED
		shadow.visible = false
	var to := bank(at)
	_his = {"s": 0.0, "at": at, "to": to, "edge": _edge(to), "way": clampf(at.distance_to(to) / 1500.0, 0.25, 0.8), "put": at, "view": view, "body": body,
		"was": body.material if body else null, "shadow": shadow, "out": false}
	if body:
		wet(body).set_shader_parameter("line", at.y + 15.0)


## The nearest firm spot beside the ice: a spot of the enemies' net, so it is sure to be ground he can walk on.
func bank(p: Vector2) -> Vector2:
	var best := _firm
	var near := INF
	if Ways._read():
		var from := Vector2i(((box.position - Vector2(260, 260) - Ways._from) / Ways._step).floor())
		var to := Vector2i(((box.end + Vector2(260, 260) - Ways._from) / Ways._step).ceil())
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				if Ways._is_free(x, y):
					var q := Ways._at(y * Ways._w + x)
					if q.distance_squared_to(p) < near and not _on_it(q, 24.0):
						near = q.distance_squared_to(p)
						best = q
	return best if best.is_finite() else p


func _his_way(lofi: Lofi, delta: float) -> void:
	if lofi.global_position.distance_to(_his["put"]) > 8.0 or lofi.state == Lofi.State.DEAD:
		_he_is_out(lofi, false)                     # somebody else took him out (back to the last fire, a new game)
		return
	var s := float(_his["s"]) + delta
	_his["s"] = s
	var at: Vector2 = _his["at"]
	var to: Vector2 = _his["to"]
	var edge: Vector2 = _his["edge"]
	var way := float(_his["way"])
	if s < DOWN:
		lofi.rig.position.y = 185.0 * pow(s / DOWN, 1.5)
		var body := _his["body"] as Sprite2D
		if body and body.material is ShaderMaterial:
			(body.material as ShaderMaterial).set_shader_parameter("clock", s)
	elif s < DOWN + way:
		if lofi.rig.visible:
			lofi.rig.visible = false
			if sheet:
				sheet.ring(at, 0.8)
		lofi.global_position = at.lerp(edge, smoothstep(0.0, 1.0, (s - DOWN) / way))
	elif s < DOWN + way + OUT:
		if not _his["out"]:                         # he comes out of the water at the edge, with a hop
			_his["out"] = true
			_dry(lofi)
			lofi.rig.visible = true
			lofi.face_toward(to - edge)
			if sheet:
				sheet.ring(edge, 1.2)
				sheet.spray(edge, 1.3)
			_say("in", edge)
		var t := (s - DOWN - way) / OUT
		lofi.global_position = edge.lerp(to, t)
		lofi.rig.position.y = -sin(PI * t) * 58.0
	else:
		lofi.global_position = to
		_his["put"] = to
		_he_is_out(lofi, true)
		return
	_his["put"] = lofi.global_position


func _dry(lofi: Lofi) -> void:
	var body := _his["body"] as Sprite2D
	if is_instance_valid(body):
		body.material = _his["was"]
	var shadow := _his["shadow"] as Node2D
	if is_instance_valid(shadow):
		shadow.process_mode = Node.PROCESS_MODE_INHERIT
		shadow.visible = true
	lofi.rig.position.y = 0.0


func _he_is_out(lofi: Lofi, pays: bool) -> void:
	_dry(lofi)
	var view := _his["view"] as Node2D
	if is_instance_valid(view):
		view.set_block_signals(false)
	_his = {}
	lofi.rig.visible = true
	lofi.set_physics_process(true)
	lofi.invincible = lofi.state == Lofi.State.DEAD
	if not pays:
		return                                      # (whoever moved him also says when he may walk again)
	lofi.resting = false
	lofi.set("_anim_name", "")
	lofi.call("_play", "idle")
	if lofi.hp > 1 and not _cut_off:
		lofi.set("_invuln", 0.0)
		lofi.take_hit(mini(ceili(lofi.max_hp * COST), lofi.hp - 1), _edge(lofi.global_position), Vector2.ZERO)
	_cut_off = false
	lofi.set("_invuln", maxf(float(lofi.get("_invuln")), 1.2))      # a moment to find his feet


# --- sounds -----------------------------------------------------------------------------------------------------------

func _say(what: String, at: Vector2) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_heard.get(what, -999)) < 70:
		return
	_heard[what] = now
	_ear.global_position = at
	match what:
		"crack":
			Sound.at("ice_hit", _ear, 0.5, 0.9, 0.08)
		"break":
			Sound.at("ice_break", _ear, 0.7, 0.9, 0.08)
		"splash":
			Sound.at("splash", _ear, 0.4, 1.3, 0.12)
		"in":
			Sound.at("splash", _ear, 1.0, 1.0, 0.05)
