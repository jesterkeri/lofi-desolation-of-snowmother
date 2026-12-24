extends Node2D
## A portal the dagger yeti goes in or comes out by (yeti_dagger.gd): a dark, starry hole with a flowing blue-violet rim that stands on the snow. A bright
## point, and it opens from there while it fades in; it waits, flares up just before he comes out of it, and closes toward the point as it fades out, the
## wisps last. An aura of blue and violet wisps burns round it, its light lies on the ground under it. (No class_name: preload it.)

const HIGH := 0.70  ## metres from the ground to its middle, seen upright
const SIZE := Vector2(0.67, 0.85)       ## metres from its middle to the edge of its square (the hole is two thirds of that)
const AURA := 1.7                       ## how much wider its aura's square is
static var shader: Shader
static var aura: Shader
static var strip: Texture2D

var px := 186.0
var t := 0.0
var _mat: ShaderMaterial
var _wisps: ShaderMaterial
var _floor: MeshInstance2D
const POINT := 0.07                     ## seconds: only the bright point
const OPENS := 0.36                     ## then it opens to its full size
const FADE_OUT := 0.36
const LINGER := 0.10                    ## so much longer the wisps are there
var _shut := INF                        ## when it begins to shut
var _flare := 0.0
var _sparks: Array = []
var rng := RandomNumberGenerator.new()


static func load_up() -> void:
	if shader == null:
		shader = load("res://scripts/fx/portal.gdshader")
		aura = load("res://scripts/fx/portal_aura.gdshader")
		strip = load("res://art/fx/slash/strip.png")


## at: where it stands on the floor. stays: seconds until it shuts (INF: until shut() is called).
static func open(world: Node, at: Vector2, px_per_m: float, stays := INF) -> Node2D:
	load_up()
	var p = new()
	p.name = "Portal"
	p.px = px_per_m
	p._shut = stays
	world.add_child(p)
	p.global_position = at
	p._lay()
	return p


func _lay() -> void:
	rng.randomize()
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_mat.set_shader_parameter("strip", strip)
	_mat.set_shader_parameter("seed", rng.randf())
	_mat.set_shader_parameter("open", 0.0)
	_wisps = ShaderMaterial.new()
	_wisps.shader = aura
	_wisps.set_shader_parameter("strip", strip)
	_wisps.set_shader_parameter("seed", _mat.get_shader_parameter("seed"))
	_wisps.set_shader_parameter("open", 0.0)
	_wisps.set_shader_parameter("wide", AURA)
	var round_it := MeshInstance2D.new()
	round_it.mesh = _square(SIZE * px * AURA)
	round_it.material = _wisps
	round_it.position = Vector2(0, -HIGH * 0.866 * px)
	add_child(round_it)
	var up := MeshInstance2D.new()
	up.mesh = _square(SIZE * px)
	up.material = _mat
	up.position = Vector2(0, -HIGH * 0.866 * px)
	add_child(up)
	_floor = MeshInstance2D.new()                            # its light on the snow
	_floor.mesh = _square(Vector2(0.88, 0.40) * px)
	_floor.material = _light()
	_floor.z_index = -1
	add_child(_floor)
	for i in 16:
		_sparks.append({"a": rng.randf() * TAU, "r": rng.randf_range(0.75, 1.15), "t": -rng.randf() * 0.6, "life": rng.randf_range(0.4, 0.9), "s": rng.randf_range(1.6, 3.4)})


func _light() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/fx/portal_light.gdshader")
	return m


static func _square(half: Vector2) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## It flares up: somebody is about to come through.
func flare() -> void:
	_flare = 1.0


func shut() -> void:
	_shut = minf(_shut, t)


func _process(delta: float) -> void:
	t += delta
	_flare = maxf(_flare - delta * 2.6, 0.0)
	if t > _shut + FADE_OUT + LINGER:
		queue_free()
		return
	var gone := maxf(t - _shut, 0.0)
	var x := clampf((t - POINT) / OPENS, 0.0, 1.0)
	var o := maxf(1.05 * smoothstep(0.0, 0.8, x) - 0.05 * smoothstep(0.75, 1.0, x), 0.02) * lerpf(1.0, 0.35, pow(clampf(gone / (FADE_OUT + LINGER), 0.0, 1.0), 1.6))      # from the point, a little too far, and back
	var hole := smoothstep(0.0, POINT + 0.07, t) * (1.0 - smoothstep(0.0, FADE_OUT, gone))
	var air := smoothstep(POINT, POINT + 0.12, t) * (1.0 - smoothstep(LINGER, LINGER + FADE_OUT, gone))
	var hot := maxf(_flare, 1.0 - smoothstep(POINT, POINT + OPENS, t))
	for m in [_mat, _wisps]:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("open", o)
		m.set_shader_parameter("flare", hot)
		m.set_shader_parameter("fade", hole if m == _mat else air)
	(_floor.material as ShaderMaterial).set_shader_parameter("strength", air * minf(o, 1.0) * (0.55 + 0.45 * hot))
	for s in _sparks:
		s["t"] += delta
		if s["t"] > s["life"]:
			s["t"] = 0.0
			s["a"] = rng.randf() * TAU
	queue_redraw()


## Small lights that are pulled into it.
func _draw() -> void:
	if t < POINT + 0.16:                                      # the point it starts from: a small star
		var u := t / (POINT + 0.16)
		var long := px * 0.17 * minf(u * 4.0, 1.0) * (1.0 - smoothstep(0.55, 1.0, u))
		var star := PackedVector2Array()
		for k in 8:
			star.append(Vector2(0, -HIGH * 0.866 * px) + Vector2.from_angle(PI * k / 4.0) * long * (0.24 if k % 2 else (1.0 if k % 4 else 0.7)))
		if long > 1.0:
			draw_colored_polygon(star, Color(0.94, 0.97, 1.0))
			star.append(star[0])
			draw_polyline(star, Color(0.27, 0.36, 0.90), 2.0)
	if t > _shut or t < POINT + OPENS:
		return
	for s in _sparks:
		if s["t"] <= 0.0:
			continue
		var u: float = s["t"] / s["life"]
		var way := Vector2.from_angle(float(s["a"]) + u * 0.9)
		var at := Vector2(way.x * SIZE.x, way.y * SIZE.y) * px * lerpf(float(s["r"]), 0.45, u * u) + Vector2(0, -HIGH * 0.866 * px)
		var r: float = float(s["s"]) * sin(u * PI) * px / 186.0
		draw_circle(at, r + 1.4, Color(0.16, 0.14, 0.50))
		draw_circle(at, r, Color(0.80, 0.90, 1.0))
