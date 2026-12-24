extends Node2D
## What Lofi gets for beating somebody, to be seen: green lights leave the fallen one, hang over it for a moment and stream into him. His points count up
## as they arrive (StoryHud).
##   send(world, from, worth, lofi) from: where the fallen one lies
## One of these is one enemy's lights; it goes when the last one has arrived. (No class_name: whoever uses it preloads it.)

const WISP := preload("res://scripts/fx/wisp.gd")
const CHEST := 92.0                         ## px over his feet: where they go in
const RISES := 0.42                         ## seconds they need to come up
const HANGS := 0.22                         ## ... and hang there
const FLIES := 0.55                         ## ... and fly to him, about
const NIGHT := Color(0.60, 1.0, 0.76)
const MOST := 26

static var coming := 0.0                    ## points that are still on their way to him
static var arrived := 0                     ## counts up with every light that goes in (the HUD's number answers to it)

var lofi
var worth := 0.0
var _lights: Array[Dictionary] = []
var _t := 0.0
var _flash := 0.0
var _rng := RandomNumberGenerator.new()


static func send(world: Node, from: Vector2, points: int, who, counted := true) -> void:
	var f: Node2D = load("res://scripts/fx/points_flow.gd").new()
	f.lofi = who
	f.worth = float(points) if counted else 0.0
	f._make(from, points)
	world.add_child(f)
	coming += f.worth


func _make(from: Vector2, points: int) -> void:
	name = "PointsFlow"
	y_sort_enabled = true
	add_to_group("way_light")
	var many := clampi(5 + roundi(points / 2.5), 8, MOST)
	var tail := 8 if TouchControls.active else 14
	for i in many:
		var n := Node2D.new()
		var a := _rng.randf() * TAU
		var l := {"node": n, "wait": 0.30 * _rng.randf(), "from": from + Vector2(cos(a), sin(a) * 0.5) * 46.0 * sqrt(_rng.randf()), "low": _rng.randf_range(12.0, 46.0),
			"to": from + Vector2(cos(a), sin(a) * 0.5) * _rng.randf_range(50.0, 125.0), "high": _rng.randf_range(62.0, 150.0), "goes": 0.045 * i, "flies": FLIES * _rng.randf_range(0.85, 1.2),
			"bow": _rng.randf_range(-150.0, 150.0), "size": _rng.randf_range(0.52, 0.86) * (1.0 if points < 100 else 1.25), "tail": PackedVector2Array(), "keep": tail, "a": 0.0, "in": false, "phase": _rng.randf() * TAU}
		n.position = l["from"]
		n.draw.connect(_paint.bind(l))
		add_child(n)
		_lights.append(l)


## What gives light at night (DayNight): [where, how far, how strong, colour].
func night() -> Array:
	var middle := Vector2.ZERO
	var all := 0.0
	for l in _lights:
		middle += (l["node"] as Node2D).position * float(l["a"])
		all += l["a"]
	return [] if all < 0.05 else [[middle / all, 260.0, 0.85 * minf(all / 4.0, 1.0), NIGHT]]


func _exit_tree() -> void:
	coming = maxf(coming - worth * float(_lights.filter(func(l: Dictionary) -> bool: return not l["in"]).size()) / maxi(_lights.size(), 1), 0.0)


func _process(delta: float) -> void:
	_t += delta
	var there: bool = is_instance_valid(lofi) and lofi.hp > 0
	var left := 0
	for l in _lights:
		var n: Node2D = l["node"]
		if l["in"]:
			l["a"] = move_toward(l["a"], 0.0, delta * 9.0)
			n.visible = l["a"] > 0.0
			left += 1 if n.visible else 0
			if n.visible:
				n.queue_redraw()
			continue
		left += 1
		var t: float = _t - l["wait"]
		if t < 0.0:
			continue
		var up := 1.0 - pow(1.0 - clampf(t / RISES, 0.0, 1.0), 2.4)
		var at: Vector2 = (l["from"] as Vector2).lerp(l["to"], up)
		var high := lerpf(l["low"], l["high"], up) + 5.0 * sin(t * 5.0 + float(l["phase"]))
		var fly: float = (t - RISES - HANGS - float(l["goes"])) / float(l["flies"])
		if fly > 0.0 and there:                               # off to him, wherever he is by now: slowly first, then faster
			var s := pow(minf(fly, 1.0), 2.1)
			var goal: Vector2 = lofi.global_position + Vector2(0, 2)
			var bow := (goal - at).normalized().orthogonal() * float(l["bow"]) * sin(minf(fly, 1.0) * PI) * 0.6
			at = at.lerp(goal, s) + bow * Vector2(1.0, 0.6)
			high = lerpf(high, CHEST - lofi.rig.position.y, s)
			if fly >= 1.0:
				l["in"] = true
				_arrive()
		l["a"] = move_toward(l["a"], 1.0 if there else 0.0, delta * (6.0 if there else 1.5))
		if not there and l["a"] <= 0.0:                        # he fell first: they go out
			l["in"] = true
			coming = maxf(coming - worth / _lights.size(), 0.0)
		n.position = at
		var tail: PackedVector2Array = l["tail"]
		tail.insert(0, at - Vector2(0, high))
		if tail.size() > int(l["keep"]):
			tail.resize(l["keep"])
		l["tail"] = tail
		l["high_now"] = high
		n.queue_redraw()
	if left == 0:
		queue_free()


func _arrive() -> void:
	arrived += 1
	coming = maxf(coming - worth / _lights.size(), 0.0)
	if lofi.aura:
		lofi.aura.sip()


func _paint(l: Dictionary) -> void:
	var n: Node2D = l["node"]
	var own := PackedVector2Array()
	for p: Vector2 in l["tail"]:
		own.append(p - n.position)
	WISP.paint(n, own, Vector2.ZERO if float(l.get("high_now", 0.0)) < 170.0 and not l["in"] else Vector2.INF, l["a"], l["size"], WISP.GREEN)
