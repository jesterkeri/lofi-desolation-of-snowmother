extends Node2D
## What the mammoth's blows look like. Painted by the same hands as Lofi's (slash.gd, blast.gd), but in the colours of ivory, dust and earth, because the
## colour belongs to the weapon. It sits in the mammoth and is told what happens. (No class_name: mammoth.gd preloads it.)

const SLASH := preload("res://scripts/fx/slash.gd")
const BLAST := preload("res://scripts/fx/blast.gd")
const WAVE := preload("res://scripts/fx/charge_wave.gd")
const PAINT := {"ink": Color(0.13, 0.08, 0.06), "deep": Color(0.45, 0.29, 0.19), "mid": Color(0.86, 0.65, 0.42), "pale": Color(0.99, 0.90, 0.74),
	"hot": Color(1.0, 0.99, 0.95), "tint": Color(0.76, 0.55, 0.34)}
const EARTH := Color(0.70, 0.60, 0.50, 0.92)             ## the dust of its own ground
const PX := 186.0

var who: Node2D                          ## the mammoth
var view: BeastView
var wave: Node2D
var _cuts: Array = []                    ## the light behind its two tusks
var _t := 0.0
var _puff_t := 0.0
var _ghost_t := 0.0
var _line_t := 0.0


static func put_on(mammoth: Node2D, its_view: BeastView) -> Node2D:
	SLASH.load_up()
	BLAST.load_up()
	var f = new()
	f.name = "Effects"
	f.who = mammoth
	f.view = its_view
	mammoth.add_child(f)
	f.wave = WAVE.put_on(mammoth, PX, PAINT)
	return f


func _world() -> Node:
	return who.get_parent()


func _on(ahead: float, side: float, dir: Vector2) -> Vector2:              ## a spot round it: metres ahead and to its right -> the world
	var f := dir * ahead + Vector2(-dir.y, dir.x) * side
	return who.global_position + Vector2(f.x, f.y * 0.5) * PX


# --- the tusks ------------------------------------------------------------------------------------------------------------

## It sweeps them across ("tusk") or throws them up ("toss"): an arc of light behind each of the two.
func swing(what: String, dir: Vector2) -> void:
	_cuts.clear()
	for n: String in ["_r", "_l"]:
		var c: Node2D = SLASH.cut(_world(), what + n, who.global_position, dir, view.mirrored() if view else false, PX, PAINT)
		if c:
			_cuts.append(c)


## Every step of the blow: how far it is in the move (seconds).
func follow(clip: float) -> void:
	for c in _cuts:
		if is_instance_valid(c):
			c.feed(clip * 30.0 + 1.0, who.global_position, who.global_position)


func swung() -> void:
	_cuts.clear()


# --- the ground -----------------------------------------------------------------------------------------------------------

## Both front feet come down: the ground bursts, a wave runs out from there, clods fly.
func stomp(dir: Vector2) -> void:
	var at := _on(1.62, 0.0, dir)
	BLAST.strike(_world(), at, dir, PX, 1.45, PAINT, Vector3(2.9, 2.9, 2.6))
	_later(0.07, func() -> void: BLAST.strike(_world(), at, dir, PX, 1.45, PAINT, Vector3(4.2, 4.2, 4.0), true))
	for k in 3:
		Fx.rocks(_world(), at + Vector2(randf_range(-120, 120), randf_range(-50, 60)), Vector2.from_angle(randf() * TAU), 2.3)
	for k in 7:
		var a := Vector2.from_angle(TAU * k / 7.0 + randf() * 0.4)
		_cloud(at + Vector2(a.x, a.y * 0.5) * 230.0, 1.5, Vector2(a.x, a.y * 0.5) * 150.0, 0.75)


## Its head runs into the rocks.
func crash(dir: Vector2) -> void:
	var at := _on(3.7, 0.0, dir)
	BLAST.strike(_world(), at, dir, PX, 1.6, PAINT, Vector3(2.4, 2.8, 2.4))
	for k in 5:
		Fx.rocks(_world(), at + Vector2(randf_range(-150, 150), randf_range(-60, 40)), -dir + Vector2.from_angle(randf() * TAU) * 0.6, 2.8)
	for k in 6:
		_cloud(at + Vector2(randf_range(-170, 170), randf_range(-90, 40)), 1.7, Vector2(-dir.x, -dir.y * 0.5) * 120.0 + Vector2(0, -40), 0.9)


## Head down, a front foot scrapes the ground: twice, and every time clods fly back.
func scrape(dir: Vector2) -> void:
	var at := _on(1.5, 0.45, dir)
	Fx.rocks(_world(), at, Vector2(-dir.x, -dir.y * 0.5), 1.7)
	for k in 3:
		_cloud(at, 0.8, Vector2(-dir.x, -dir.y * 0.5) * randf_range(70, 150), 0.55)


## It starts to run: the ground behind it bursts away.
func launch(dir: Vector2) -> void:
	var at := _on(-1.7, 0.0, dir)
	BLAST.strike(_world(), at, -dir, PX, 1.0, PAINT, Vector3(3.2, 2.2, 1.2), true)
	for k in 5:
		_cloud(at + Vector2(randf_range(-90, 90), randf_range(-30, 40)), 1.4, Vector2(-dir.x, -dir.y * 0.5) * randf_range(120, 260), 0.8)
	Fx.rocks(_world(), at, Vector2(-dir.x, -dir.y * 0.5), 2.2)


## Every step of a charge.
func charge(dir: Vector2, speed: float, delta: float) -> void:
	wave.go(dir, speed / PX)
	_puff_t -= delta
	_ghost_t -= delta
	_line_t -= delta
	var back := Vector2(-dir.x, -dir.y * 0.5)
	if _puff_t <= 0.0:                                         # a cloud that stays behind it, and clods under its feet
		_puff_t = 0.07
		_cloud(_on(randf_range(-3.0, -1.0), randf_range(-1.4, 1.4), dir), randf_range(1.5, 2.5), back * randf_range(20, 90) + Vector2(0, -40), 1.0)
		if randf() < 0.5:
			Fx.rocks(_world(), _on(randf_range(-1.6, 1.6), randf_range(-0.8, 0.8), dir), back, 1.6)
	if _ghost_t <= 0.0 and view and speed > 500.0:             # its own shape, blurred by speed
		_ghost_t = 0.06
		view.afterimage(Color(1.0, 0.72, 0.42, 0.30), 0.20)
	if _line_t <= 0.0 and speed > 500.0:
		_line_t = 0.08
		Fx.streaks(_world(), _on(randf_range(-1.0, 3.6), randf_range(-1.9, 1.9), dir) + Vector2(0, -randf_range(0, 330)), Vector2(dir.x, dir.y * 0.5), Color(1.0, 0.90, 0.70, 0.75))


## It brakes with stiff legs: earth piles up before its feet.
func skid(dir: Vector2, speed: float, delta: float) -> void:
	_puff_t -= delta
	if _puff_t > 0.0 or speed < 150.0:
		return
	_puff_t = 0.05
	var out := Vector2(dir.x, dir.y * 0.5)
	for s: float in [-0.7, 0.7]:
		_cloud(_on(2.0, s, dir), 1.2, (out + Vector2(-dir.y, dir.x * 0.5) * s * 0.8) * randf_range(60, 150), 0.6)
	if randf() < 0.6:
		Fx.rocks(_world(), _on(2.2, randf_range(-0.8, 0.8), dir), out, 1.7)


# --- the roar -------------------------------------------------------------------------------------------------------------

func roar(dir: Vector2) -> void:
	var q := MeshInstance2D.new()
	q.name = "Roar"
	var far := 6.4
	var on := Vector2(dir.x, dir.y * 0.5).normalized()
	var off := Vector2(-on.y, on.x)
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		v.append((on * c.x + off * c.y) * far * PX)
		uv.append(c * far)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	q.mesh = m
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/fx/roar.gdshader")
	mat.set_shader_parameter("strip", load("res://art/fx/slash/strip.png"))
	mat.set_shader_parameter("far", far)
	mat.set_shader_parameter("seed", randf())
	for k: String in ["deep", "mid", "pale", "hot"]:
		mat.set_shader_parameter(k, PAINT[k])
	q.material = mat
	q.position = Vector2(dir.x, dir.y * 0.5) * 2.6 * PX + Vector2(0, -2.3 * 0.866 * PX)          # its mouth
	q.z_index = 1
	add_child(q)
	var tw := q.create_tween()
	tw.tween_method(func(t: float) -> void: mat.set_shader_parameter("t", t), 0.0, 1.6, 1.6)
	tw.tween_callback(q.queue_free)


# --- small things ---------------------------------------------------------------------------------------------------------

## One big puff in the colour of the ground, that rolls and thins out.
func _cloud(at: Vector2, size: float, drift: Vector2, life: float) -> void:
	var root := Node2D.new()
	root.position = at + Vector2(0, 6)
	_world().add_child(root)
	var tw := root.create_tween().set_parallel(true)
	var tint := EARTH.lerp(Color(0.92, 0.93, 0.97, 0.92), randf() * 0.55)
	Fx._puff(root, Fx.SMOKE_PUFFS[randi() % Fx.SMOKE_PUFFS.size()], Vector2(0, -26 * size), 0.32 * size, randf_range(0.85, 1.15) * size, drift + Vector2(0, -34 * size), life * randf_range(0.85, 1.2), tint, tw)
	tw.chain().tween_callback(root.queue_free)


func _later(seconds: float, what: Callable) -> void:
	var tw := create_tween()
	tw.tween_interval(seconds)
	tw.tween_callback(what)
