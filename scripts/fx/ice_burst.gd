extends Node2D
## How Ullr's ice goes to pieces under Lofi's blows. The painted ice is taken apart into its crystals (tools/art/cut_gate_ice.py ->
## data/fx/ice_burst.json): every blow drives cracks through the ones near it and brings some of them down, the small ones in front first; the last blow
## bursts all that is left, from there outward. A crystal that goes breaks along its own cracks into splinters cut from the painting; they fly, tumble,
## land, lie a while and melt.
##   for a Breakable of kind "ice" (breakable.gd): make(it, its Sprite2D) -> this, or null when nothing is known about that picture
##   hit(left, most, from) a blow; left: what is left of its strength
##   burst(from) the last one
## (No class_name: whoever uses it preloads it.)

const FILE := "res://data/fx/ice_burst.json"
const FALL := 1500.0                        ## px a second, every second
const INK := Color(0.03, 0.09, 0.19)
const DEEP := Color(0.11, 0.29, 0.47)       ## the broken side of a splinter
const PALE := Color(0.86, 0.96, 1.0)
const LIES := Vector2(3.5, 6.0)             ## seconds a splinter lies there before it melts
const WAVE := 1500.0                        ## px a second the last blow runs outward

static var _all := {}

var _data := {}
var _sheet: Texture2D
var _spr: Sprite2D
var _whole := true                          ## still the one painted picture
var _stands: Array[Dictionary] = []         ## {name, node, hit, foot, splinters, cracks, lines, shown}
var _step := 0                              ## the blows' own count: which crystals have gone (1 ... 6)
var _rng := RandomNumberGenerator.new()


static func make(who: Node2D, spr: Sprite2D) -> Node2D:
	if _all.is_empty() and FileAccess.file_exists(FILE):
		_all = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var key := String(who.name).to_snake_case()
	if spr == null or spr.texture == null:
		return null
	for k: String in _all:                                   # (the node's name comes from the picture's: GateIce, IceShards02)
		if k.replace("_", "") == key.replace("_", ""):
			var b: Node2D = load("res://scripts/fx/ice_burst.gd").new()
			b._data = _all[k]
			b._spr = spr
			return b
	return null


## The splinters' own way: up, down, a bounce, and then it lies. Everything in px; `floor_at` is where on the ground, z how high above it.
class Splinter:
	extends Node2D
	var body := Node2D.new()
	var z := 0.0
	var vz := 0.0
	var way := Vector2.ZERO
	var spin := 0.0
	var wait := 0.0
	var lies := 0.0
	var landed := false
	var melt := 1.2
	var flat := 1.0

	func _process(delta: float) -> void:
		if wait > 0.0:
			wait -= delta
			if wait > 0.0:
				return
			visible = true
		if lies <= 0.0:
			vz -= FALL * delta
			z += vz * delta
			position += way * delta
			body.rotation += spin * delta
			if z <= 0.0 and vz < 0.0:
				z = 0.0
				landed = true
				if vz > -150.0:
					lies = 0.001
				vz *= -0.26
				way *= 0.45
				spin *= 0.35
		else:
			lies += delta
			way = way.move_toward(Vector2.ZERO, 500.0 * delta)
			position += way * delta
			var gone := (lies - melt) / 1.3
			if gone > 0.0:
				modulate.a = 1.0 - gone
				if gone >= 1.0:
					queue_free()
					return
		if landed:
			flat = move_toward(flat, 0.66, delta * 2.4)
		body.position = Vector2(0, -z)
		body.scale.y = flat


func _ready() -> void:
	name = "IceBurst"
	_rng.seed = hash(str(get_parent().name))


## Out of the one picture into its crystals, each a piece of its own. It looks the same as before.
func _take_apart() -> void:
	if not _whole:
		return
	_whole = false
	_sheet = load(_data["sheet"]) if _data.has("sheet") else _spr.texture
	var single := (_data["parts"] as Array).size() == 1
	for p: Dictionary in _data["parts"]:
		var n: Node2D
		if single:
			n = _spr
		else:
			var s := Sprite2D.new()
			s.texture = _sheet
			s.region_enabled = true
			s.region_rect = Rect2(p["region"][0], p["region"][1], p["region"][2], p["region"][3])
			s.centered = false
			s.position = Vector2(p["at"][0], p["at"][1])
			n = s
			_spr.add_child(n)
		if p.has("splinters"):
			var lines := Node2D.new()
			lines.name = "Cracks"
			if not single:
				lines.position = -n.position
			n.add_child(lines)
			var d := {"name": p["name"], "node": n, "hit": int(p["hit"]), "foot": Vector2(p["foot"][0], p["foot"][1]), "region": p["region"], "at": Vector2(p["at"][0], p["at"][1]),
				"splinters": (p["splinters"] as Array).map(_poly), "cracks": (p["cracks"] as Array).map(_poly), "lines": lines, "shown": 0.0, "from": Vector2.ZERO}
			lines.draw.connect(_draw_cracks.bind(d))
			_stands.append(d)
	if not single:
		_spr.self_modulate.a = 0.0                          # its crystals stand in for it


static func _poly(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Array in a:
		out.append(Vector2(q[0], q[1]))
	return out


## Where his blow lands, in the picture's px: on the ice nearest to him, at the height of his blade.
func _struck(from: Vector2) -> Vector2:
	var at := _spr.get_global_transform().affine_inverse() * (from + Vector2(0, -70))
	return at.clamp(Vector2(40, 60), _spr.texture.get_size() - Vector2(40, 70))


func hit(left: int, most: int, from: Vector2) -> void:
	_take_apart()
	var at := _struck(from)
	var was := _step
	_step = maxi(most - left, was + 1)
	var share := float(_step) / most
	for s in _stands:
		var near := _middle(s).distance_to(at)
		if s["shown"] <= 0.0:
			s["from"] = at
		s["shown"] = maxf(s["shown"], clampf(share * 520.0 - near * 0.55, 60.0 if near < 170.0 else 0.0, 900.0))
		(s["lines"] as Node2D).queue_redraw()
	for s in _stands.duplicate():
		if int(s["hit"]) <= _step and left > 0 and most > 2:
			_down(s, at, 0.02 + _middle(s).distance_to(at) / WAVE * 0.5, 0.75)
	_chips(at, 9 + 3 * _step)


## A blow that does nothing to it: a few chips.
func shrug(from: Vector2) -> void:
	_chips(_struck(from), 6)


func burst(from: Vector2) -> void:
	_take_apart()
	var at := _struck(from)
	for s in _stands.duplicate():
		_down(s, at, _middle(s).distance_to(at) / WAVE, 1.0)
	_chips(at, 26)
	var world := _world()
	var base := _spr.get_global_transform()
	var size := _spr.texture.get_size()
	var many := 5 if size.x > 300.0 else 2
	for i in many:                                             # the snow it threw up: low, here and there, no wall of it
		var p := base * Vector2(size.x * (i + _rng.randf_range(0.15, 0.85)) / many, size.y * (0.76 + 0.10 * i / many))
		get_tree().create_timer(0.04 + 0.09 * absf(p.x - (base * at).x) / 100.0, false).timeout.connect(func() -> void:
			if is_instance_valid(world):
				Fx.dust(world, p, Vector2(signf(p.x - (base * at).x), 0.0), 8, 2.0, 0.75)
				if i % 2 == 0:
					Fx.smoke_poof(world, p + Vector2(0, -16), 0.62, false))
	if many == 2:
		_spr.visible = false
	else:                                                      # what else the picture held: the snow at its foot, bits of the gate
		var t := _spr.create_tween()
		t.tween_interval(0.30)
		t.tween_property(_spr, "modulate:a", 0.0, 0.35)
	if size.x > 300.0:
		var lofi := get_tree().get_first_node_in_group("player")
		if lofi and lofi.has_method("_shake"):
			lofi.call("_shake", 2.6)


func _middle(s: Dictionary) -> Vector2:
	return (s["at"] as Vector2) + Vector2(s["region"][2], s["region"][3]) * 0.5


## Where its splinters go: beside the Breakable, sorted with everything else that stands there.
func _world() -> Node:
	return get_parent().get_parent()


## One crystal comes down: it is gone, and its splinters fly from where they were.
func _down(s: Dictionary, at: Vector2, wait: float, wild: float) -> void:
	_stands.erase(s)
	var xf := _spr.get_global_transform()
	var foot: Vector2 = s["foot"]
	var world := _world()
	var tex := _sheet
	var ts := tex.get_size()
	var shift := Vector2(s["region"][0], s["region"][1]) - (s["at"] as Vector2)
	for poly: PackedVector2Array in s["splinters"]:
		var c := Vector2.ZERO
		for q in poly:
			c += q / poly.size()
		var sp := Splinter.new()
		var out := (c - at).normalized() if c != at else Vector2.UP
		var push := lerpf(330.0, 120.0, clampf(c.distance_to(at) / 330.0, 0.0, 1.0)) * wild
		sp.z = maxf(foot.y - c.y, 4.0)
		sp.position = xf * Vector2(c.x, foot.y) + Vector2(0, _rng.randf_range(-8.0, 12.0))
		sp.way = Vector2(out.x * push + _rng.randf_range(-70.0, 70.0), _rng.randf_range(-70.0, 130.0) * wild)
		sp.vz = maxf(-out.y, 0.0) * push * 0.9 + _rng.randf_range(20.0, 210.0) * wild
		sp.spin = _rng.randf_range(-7.0, 7.0)
		sp.wait = wait + _rng.randf_range(0.0, 0.05)
		sp.melt = _rng.randf_range(LIES.x, LIES.y)
		sp.visible = false
		sp.body.position = Vector2(0, -sp.z)
		var own := PackedVector2Array()
		var uv := PackedVector2Array()
		for q in poly:
			own.append(q - c)
			uv.append((q + shift) / ts)
		sp.body.draw.connect(_draw_splinter.bind(sp.body, own, uv, tex))
		sp.draw.connect(func() -> void: sp.draw_colored_polygon(_round(Vector2(9.0, 4.0) + Vector2.ONE * sqrt(_size(own)) * 0.22), Color(0.10, 0.14, 0.30, 0.20)))
		sp.add_child(sp.body)
		world.add_child(sp)
	var n: Node2D = s["node"]
	if n == _spr:
		n = null
	if wait <= 0.0:
		if n:
			n.queue_free()
	elif n:
		get_tree().create_timer(wait, false).timeout.connect(func() -> void:
			if is_instance_valid(n):
				n.queue_free())
	if wild < 1.0:                                             # a puff of snow at its foot
		Fx.dust(world, xf * foot, Vector2(signf(foot.x - at.x), 0.0), 5, 1.3, 0.5)


static func _size(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return absf(a) * 0.5


static func _round(r: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 12:
		out.append(Vector2.from_angle(TAU * i / 12.0) * r)
	return out


func _draw_splinter(n: Node2D, own: PackedVector2Array, uv: PackedVector2Array, tex: Texture2D) -> void:
	if Geometry2D.triangulate_polygon(own).is_empty():
		return
	var side := PackedVector2Array()
	for q in own:
		side.append(q + Vector2(3.0, 5.0))
	if not Geometry2D.triangulate_polygon(side).is_empty():
		n.draw_colored_polygon(side, DEEP)
	var ring := own.duplicate()
	ring.append(own[0])
	var under := side.duplicate()
	under.append(side[0])
	n.draw_polyline(under, INK, 1.8, true)
	n.draw_polygon(own, PackedColorArray([Color.WHITE]), uv, tex)
	n.draw_polyline(ring, INK, 1.8, true)
	for i in own.size():                                       # light on the edges that look up
		var a := own[i]
		var b := own[(i + 1) % own.size()]
		var away := (b - a).orthogonal().normalized()
		if away.dot((a + b) * 0.5) < 0.0:
			away = -away
		if away.dot(Vector2(-0.5, -0.86)) > 0.45:
			n.draw_line(a - away * 1.8, b - away * 1.8, Color(PALE, 0.75), 1.5, true)


## The cracks spread from where the blow landed: dark lines with a light edge, as far as they have come.
func _draw_cracks(s: Dictionary) -> void:
	var n: Node2D = s["lines"]
	var far: float = s["shown"]
	if far <= 0.0:
		return
	for line: PackedVector2Array in s["cracks"]:
		var part := PackedVector2Array()
		for q in line:
			if q.distance_to(s["from"]) < far:
				part.append(q)
		if part.size() < 2:
			continue
		var light := PackedVector2Array()
		for q in part:
			light.append(q + Vector2(1.5, 1.7))
		n.draw_polyline(light, Color(PALE, 0.85), 1.7, true)
		n.draw_polyline(part, Color(INK, 0.90), 2.2, true)


## Small bits that spray from the blow.
func _chips(at: Vector2, many: int) -> void:
	var xf := _spr.get_global_transform()
	var world := _world()
	var ground: float = (_stands[0]["foot"] as Vector2).y if not _stands.is_empty() else _spr.texture.get_size().y * 0.85
	for i in many:
		var sp := Splinter.new()
		var r := _rng.randf_range(4.0, 10.0)
		var own := PackedVector2Array()
		for k in 4:
			own.append(Vector2.from_angle(TAU * (k + _rng.randf_range(-0.3, 0.3)) / 4.0) * r * Vector2(1.0, _rng.randf_range(0.5, 0.9)))
		var tone := DEEP.lerp(PALE, _rng.randf_range(0.35, 1.0))
		sp.z = maxf(ground - at.y, 10.0) + _rng.randf_range(-30.0, 40.0)
		sp.position = xf * Vector2(at.x + _rng.randf_range(-22.0, 22.0), ground + 10.0)
		sp.way = Vector2(_rng.randf_range(-260.0, 260.0), _rng.randf_range(-40.0, 150.0))
		sp.vz = _rng.randf_range(60.0, 380.0)
		sp.spin = _rng.randf_range(-14.0, 14.0)
		sp.melt = _rng.randf_range(0.8, 2.4)
		sp.body.position = Vector2(0, -sp.z)
		sp.body.draw.connect(func() -> void:
			if Geometry2D.triangulate_polygon(own).is_empty():
				return
			sp.body.draw_colored_polygon(own, tone)
			var ring := own.duplicate()
			ring.append(own[0])
			sp.body.draw_polyline(ring, Color(INK, 0.8), 1.3, true))
		sp.add_child(sp.body)
		world.add_child(sp)
