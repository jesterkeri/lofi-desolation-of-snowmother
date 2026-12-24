extends Node2D
## The light that shows a newcomer the way inside the village. A handful of soft ice-blue lights rise beside him, drift a short way along the path ahead
## of him, each with a thin tail, and go out; then nothing for a while. Around a thing he is to strike they circle quietly.
##   lead(way) way: Callable(px ahead) -> the point on the path there. Called every frame while there is a way to show
##   circle(at) round this spot, wide on the floor (px)
## Whoever stops calling lets them go out. (No class_name: whoever uses it preloads it. It stands in the world, so rocks and trees hide it.)

const WISP := preload("res://scripts/fx/wisp.gd")
const FLOCK := 6
const FAR := 330.0                          ## px ahead: no further
const FLIES := 2.1                          ## seconds one light is on its way
const APART := 0.15                         ## seconds between two of them
const PAUSE := 3.4                          ## seconds of nothing between two flights
const TAIL := 18
const NIGHT := Color(0.62, 0.88, 1.0)       ## what it lights at night

var lofi: Node2D
var _lights: Array[Dictionary] = []         # {node, born, way (points), side, high, phase, tail, a}
var _rest := 0.0
var _now := 0.0
var _way := Callable()
var _spot := Vector2.INF
var _wide := Vector2(60, 22)
var _asked := -1.0                          # when somebody last asked for it
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "WayLight"
	y_sort_enabled = true
	add_to_group("way_light")
	for i in FLOCK:
		var n := Node2D.new()
		var l := {"node": n, "born": INF, "way": PackedVector2Array(), "side": 0.0, "high": 0.0, "phase": 0.0, "tail": PackedVector2Array(), "a": 0.0}
		n.draw.connect(_paint.bind(l))
		n.visible = false
		add_child(n)
		_lights.append(l)


func lead(way: Callable) -> void:
	_way = way
	_spot = Vector2.INF
	_asked = _now


func circle(at: Vector2, wide: Vector2) -> void:
	_spot = at
	_wide = wide
	_asked = _now


## Is any of it to be seen? (tests)
func shining() -> bool:
	return _lights.any(func(l: Dictionary) -> bool: return l["a"] > 0.02)


## What gives light at night (DayNight): [where, how far, how strong, colour].
func night() -> Array:
	var middle := Vector2.ZERO
	var all := 0.0
	for l in _lights:
		middle += (l["node"] as Node2D).position * float(l["a"])
		all += l["a"]
	return [] if all < 0.05 else [[middle / all, 270.0, 0.95 * minf(all / 2.5, 1.0), NIGHT]]


func _process(delta: float) -> void:
	_now += delta
	var asked := _now - _asked < 0.2
	_rest -= delta
	if asked and _spot == Vector2.INF and _rest <= 0.0 and _lights.all(func(l: Dictionary) -> bool: return l["a"] <= 0.0) and is_instance_valid(lofi):
		_send()
	for i in _lights.size():
		var l := _lights[i]
		var at := Vector2.INF                         # on the floor
		var up := 0.0
		var a := 0.0
		if asked and _spot != Vector2.INF:
			var w := _now * 0.9 + TAU * i / FLOCK
			at = _spot + Vector2(cos(w), sin(w)) * _wide * (1.0 + 0.10 * sin(_now * 1.7 + i * 2.0))
			up = 44.0 + 26.0 * sin(_now * 1.1 + i * 1.9)
			a = 0.8 if i % 2 == 0 else 0.0            # three of them are enough here
			l["born"] = INF
		elif _now >= float(l["born"]):
			var t: float = (_now - l["born"]) / FLIES
			if t < 1.0:
				var s := t * t * (3.0 - 2.0 * t)
				var p := _along(l["way"], s)
				var q := _along(l["way"], minf(s + 0.03, 1.0))
				var across := (q - p).normalized().orthogonal() if q != p else Vector2.ZERO
				at = p + across * Vector2(1.0, 0.6) * float(l["side"]) * sin(t * 5.0 + float(l["phase"]))
				up = float(l["high"]) + 9.0 * sin(t * 7.0 + float(l["phase"]))
				a = smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.68, 1.0, t))
				if not asked:                         # nobody wants to be shown the way any more
					a *= maxf(1.0 - (_now - _asked) * 3.0, 0.0)
		var n: Node2D = l["node"]
		l["a"] = move_toward(l["a"], a, delta * (6.0 if at != Vector2.INF else 3.0))
		if at != Vector2.INF:
			if (l["tail"] as PackedVector2Array).is_empty() or n.position.distance_to(at) > 90.0:
				l["tail"] = PackedVector2Array()
			n.position = at
			l["up"] = up
			var tail: PackedVector2Array = l["tail"]
			tail.insert(0, at - Vector2(0, up))
			if tail.size() > TAIL:
				tail.resize(TAIL)
			l["tail"] = tail
		elif l["a"] <= 0.0:
			l["tail"] = PackedVector2Array()
		n.visible = l["a"] > 0.0
		if n.visible:
			n.queue_redraw()


## Off they go: from beside his feet, a short way ahead.
func _send() -> void:
	var way := PackedVector2Array()
	for k in 9:
		way.append(_way.call(lerpf(46.0, FAR, k / 8.0)))
	if way[0].distance_to(way[-1]) < 60.0:                # he is as good as there
		return
	for i in FLOCK:
		var l := _lights[i]
		l["born"] = _now + APART * i
		l["way"] = way
		l["side"] = _rng.randf_range(10.0, 24.0) * (1.0 if i % 2 == 0 else -1.0)
		l["high"] = _rng.randf_range(22.0, 44.0)
		l["phase"] = _rng.randf() * TAU
		l["tail"] = PackedVector2Array()
	_rest = FLIES + APART * FLOCK + PAUSE


## A point along these, 0 = the first, 1 = the last, rounded at the corners.
func _along(way: PackedVector2Array, s: float) -> Vector2:
	var x := clampf(s, 0.0, 1.0) * (way.size() - 1)
	var i := mini(int(x), way.size() - 2)
	return way[i].cubic_interpolate(way[i + 1], way[maxi(i - 1, 0)], way[mini(i + 2, way.size() - 1)], x - i)


func _paint(l: Dictionary) -> void:
	var n: Node2D = l["node"]
	var own := PackedVector2Array()
	for p: Vector2 in l["tail"]:
		own.append(p - n.position)
	WISP.paint(n, own, Vector2.ZERO, l["a"], 1.0, WISP.ICE)
