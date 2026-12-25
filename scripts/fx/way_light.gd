extends Node2D
## The light that shows a newcomer the way inside the village. A dim ice-blue glow lies on the ground along the whole way, from just before his feet to
## whoever or whatever he is to go to, and it stays there. It brightens in slow waves that run toward the goal, a few small lights drift along in it, and
## the goal itself stands in a soft glow.
##   lead(way, goal, wide) way: the points of the path on the floor. goal: the spot it is about, INF = it just goes on along the way. wide: how
##                           far the glow round the goal reaches (px). Called every frame while there is a way to show.
## Whoever stops calling lets it go out. (No class_name: whoever uses it preloads it. The glow lies under everybody's feet; the small lights stand in the
## world, so rocks and trees hide them.)

const WISP := preload("res://scripts/fx/wisp.gd")
const FLOOR := Vector2(1.0, 2.0)            ## everything is measured on the floor, where up and down the screen is twice as far as it looks: so the glow is as strong there
const STEP := 24.0                          ## floor px between two blots of the glow
const NEAR := Vector2(44.0, 150.0)          ## px before his feet: from where it begins to where it is all there
const FAR := 2200.0                         ## px of the way that are shown: further than the screen reaches
const FADE := 260.0                         ## px in which it runs out there
static var DIM := 0.33                      ## how much of one blot there is by day (static only so that tools/probe_way.gd can try others); at night a fifth less
const DEEP := Color(0.10, 0.48, 1.0)        ## its colour on the snow, and in its middle
const PALE := Color(0.50, 0.86, 1.0)
const WAVE := 300.0                         ## px between two waves
const PACE := 210.0                         ## px a second they run
const MOTES := 7                            ## the small lights
const NIGHT := Color(0.62, 0.88, 1.0)       ## what it lights at night

var lofi: Node2D
var _way := PackedVector2Array()            # (on the floor)
var _given := PackedVector2Array()          # the same as it was given
var _far := PackedFloat32Array()            # how far along the way each of its points is
var _goal := Vector2.INF
var _wide := Vector2(74, 27)
var _asked := -1.0                          # when somebody last asked for it
var _now := 0.0
var _a := 0.0                               # how much of all of it is there
var _spots := PackedVector2Array()          # the glow's blots now ...
var _sizes := PackedFloat32Array()          # ... how strong each is ...
var _along := PackedFloat32Array()          # ... and how far along the way it lies: the waves lie on the ground, they don't run along with him
var _floor: Node2D
var _motes: Array[Dictionary] = []          # {node, s (px along the way), side, high, phase, tail, a}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "WayLight"
	y_sort_enabled = true
	add_to_group("way_light")
	_floor = Node2D.new()
	_floor.name = "Glow"
	_floor.z_index = -3                         # on the ground, under every shadow
	_floor.z_as_relative = false
	_floor.draw.connect(_paint_floor)
	add_child(_floor)
	for i in MOTES:
		var n := Node2D.new()
		var l := {"node": n, "s": -1.0, "side": 0.0, "high": 0.0, "phase": 0.0, "tail": PackedVector2Array(), "a": 0.0}
		n.draw.connect(_paint_mote.bind(l))
		n.visible = false
		add_child(n)
		_motes.append(l)


func lead(way: PackedVector2Array, goal := Vector2.INF, wide := Vector2(74, 27)) -> void:
	_asked = _now
	_goal = goal
	_wide = wide
	if way == _given:
		return
	_given = way
	_way = PackedVector2Array()
	_far = PackedFloat32Array()
	var s := 0.0
	for p in way:
		s += _way[-1].distance_to(p * FLOOR) if not _way.is_empty() else 0.0
		_way.append(p * FLOOR)
		_far.append(s)
	for l in _motes:
		l["s"] = -1.0


## Is it to be seen? (tests)
func shining() -> bool:
	return _a > 0.02 and (not _spots.is_empty() or _goal.is_finite())


## Where the glow lies now, from his feet on (tests).
func spots() -> PackedVector2Array:
	return _spots


## What gives light at night (DayNight): [where, how far, how strong, colour].
func night() -> Array:
	var out := []
	if _a < 0.05:
		return out
	for s: float in [190.0, 430.0, 670.0, 910.0, 1150.0]:           # a dim band of light, spot beside spot
		var k := roundi(s / STEP)
		if k < _spots.size():
			out.append([_spots[k], 210.0, 0.8 * _a * _sizes[k], NIGHT])
	if _goal.is_finite() and is_instance_valid(lofi) and lofi.global_position.distance_to(_goal) < 1300.0:
		out.append([_goal, 210.0, 0.7 * _a, NIGHT])
	return out


## The point so many px along the way.
func _at(s: float) -> Vector2:
	if _way.is_empty():
		return Vector2.ZERO
	var i := clampi(_far.bsearch(s), 1, maxi(_way.size() - 1, 1)) if _way.size() > 1 else 0
	return _way[i - 1].lerp(_way[i], clampf((s - _far[i - 1]) / maxf(_far[i] - _far[i - 1], 0.01), 0.0, 1.0)) if i > 0 else _way[0]


## How far along the way the place is that is nearest to him.
func _beside(p: Vector2) -> float:
	var best := INF
	var out := 0.0
	for i in _way.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, _way[i], _way[i + 1])
		var d := q.distance_squared_to(p)
		if d < best:
			best = d
			out = _far[i] + q.distance_to(_way[i])
	return out


func _process(delta: float) -> void:
	_now += delta
	var asked := _now - _asked < 0.2
	_a = move_toward(_a, 1.0 if asked else 0.0, delta * (1.6 if asked else 2.5))
	_spots.clear()
	_sizes.clear()
	_along.clear()
	if _a <= 0.0 or not is_instance_valid(lofi):
		for l in _motes:
			(l["node"] as Node2D).visible = false
			l["s"] = -1.0
		_floor.queue_redraw()
		return
	var here := lofi.global_position * FLOOR
	var all := _far[-1] if not _far.is_empty() else 0.0
	var on := _beside(here)
	var joins := _at(on) if _way.size() > 1 else here
	# from him to the way first, if he has left it; its blots keep their places on the way itself, so the glow never runs along with him
	var off := here.distance_to(joins) if _way.size() > 1 else 0.0
	var gone := 0.0
	if off > STEP * 1.5:
		var many := floori(off / STEP)
		for k in range(many, 0, -1):
			_lay(joins.move_toward(here, k * STEP), off - k * STEP, on - k * STEP, all)
		gone = off
	var s := ceilf(on / STEP) * STEP
	while s <= all and s - on + gone < FAR:
		_lay(_at(s), s - on + gone, s, all)
		s += STEP
	_floor.global_position = Vector2.ZERO
	_floor.queue_redraw()
	_drift(delta, on, all)


## One blot of the glow. far: px he has to run to it; along: where it lies on the way.
func _lay(p: Vector2, far: float, along: float, all: float) -> void:
	var a := smoothstep(NEAR.x, NEAR.y, far)
	if not _goal.is_finite() or all - along > FADE:                # (it ends at the goal itself, but runs out softly where it is cut off)
		a *= 1.0 - smoothstep(FAR - FADE, FAR, far)
	if not _goal.is_finite():
		a *= smoothstep(0.0, FADE, all - along)
	_spots.append(p / FLOOR)
	_sizes.append(a)
	_along.append(along)


func _paint_floor() -> void:
	if _a <= 0.0:
		return
	var dim := DIM * (1.0 - 0.2 * DayNight.dark())
	for k in _spots.size():
		var a := _sizes[k]
		if a <= 0.01:
			continue
		var wave := 0.5 + 0.5 * sin(TAU * (_along[k] - _now * PACE) / WAVE)
		WISP.blot(_floor, _spots[k], Vector2(118, 54) * (0.94 + 0.12 * wave), Color(DEEP, dim * a * _a * (0.70 + 0.30 * wave)))
		WISP.blot(_floor, _spots[k], Vector2(50, 21), Color(PALE, dim * 2.0 * a * _a * (0.45 + 0.55 * wave)))
	if _goal.is_finite():
		var breath := 0.85 + 0.15 * sin(_now * 1.9)
		WISP.blot(_floor, _goal, _wide * 4.2, Color(DEEP, dim * 1.5 * _a * breath))
		WISP.blot(_floor, _goal, _wide * 2.4, Color(PALE, dim * 1.3 * _a * breath))


## The small lights: they come up a little before him and drift on toward the goal, one after another.
func _drift(delta: float, on: float, all: float) -> void:
	var reach := minf(all - on, 1100.0)
	for i in _motes.size():
		var l := _motes[i]
		var n: Node2D = l["node"]
		if reach < 90.0:                                            # he is as good as there: they circle round the goal
			var w := _now * 0.8 + TAU * i / _motes.size()
			_show_mote(l, (_goal if _goal.is_finite() else _at(all) / FLOOR) + Vector2(cos(w), sin(w)) * _wide, 34.0 + 16.0 * sin(_now * 1.1 + i * 1.9), 0.0 if i % 2 or not _goal.is_finite() else 0.6, delta)
			l["s"] = -1.0
			continue
		var from := on + 60.0
		if float(l["s"]) < from or float(l["s"]) > on + reach:
			l["s"] = from + reach * (float(i) / _motes.size() if float(l["s"]) < 0.0 else 0.0) + _rng.randf_range(0.0, 40.0)
			l["side"] = _rng.randf_range(6.0, 20.0) * (1.0 if i % 2 == 0 else -1.0)
			l["high"] = _rng.randf_range(14.0, 34.0)
			l["phase"] = _rng.randf() * TAU
			l["tail"] = PackedVector2Array()
			l["a"] = 0.0
		l["s"] = float(l["s"]) + PACE * delta
		var x := (float(l["s"]) - from) / maxf(reach, 1.0)
		var p := _at(l["s"])
		var across := (_at(float(l["s"]) + 12.0) - p).normalized().orthogonal()
		p += across * float(l["side"]) * sin(_now * 2.1 + float(l["phase"]))
		_show_mote(l, p / FLOOR, float(l["high"]) + 6.0 * sin(_now * 3.0 + float(l["phase"])), 0.62 * smoothstep(0.0, 0.12, x) * (1.0 - smoothstep(0.86, 1.0, x)), delta)
		n.visible = float(l["a"]) > 0.0


func _show_mote(l: Dictionary, p: Vector2, up: float, a: float, delta: float) -> void:
	var n: Node2D = l["node"]
	l["a"] = move_toward(l["a"], a * _a, delta * 3.0)
	if n.global_position.distance_to(p) > 90.0:
		l["tail"] = PackedVector2Array()
	n.global_position = p
	var tail: PackedVector2Array = l["tail"]
	tail.insert(0, p - Vector2(0, up))
	if tail.size() > 12:
		tail.resize(12)
	l["tail"] = tail
	n.visible = float(l["a"]) > 0.0
	if n.visible:
		n.queue_redraw()


func _paint_mote(l: Dictionary) -> void:
	var n: Node2D = l["node"]
	var own := PackedVector2Array()
	for p: Vector2 in l["tail"]:
		own.append(p - n.global_position)
	WISP.paint(n, own, Vector2.INF, l["a"], 0.42, WISP.ICE)
