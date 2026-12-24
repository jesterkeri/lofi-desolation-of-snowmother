extends Node2D
## The big wave in front of a charging mammoth: it tears open at its head, as high as Lofi, and licks back along both sides to behind its tail.
## charge_wave.gdshader paints it. One half passes behind the animal, one before it. (No class_name: whoever uses it preloads it. mammoth_fx.gd does.)

const UP := 0.866                       ## metres up -> metres on the screen
const ISO := 0.5
const STEPS := 24                       ## pieces along each side
const NOSE := 5.4                       ## metres ahead of its middle: just before its tusks
const BACK := 9.4                       ## metres from there to where it ends, behind its tail
const WIDE := 3.1                       ## metres to each side, at the end

var px := 186.0
var way := Vector2.RIGHT               ## where it runs, on the floor
var speed := 0.0                        ## metres a second
var on := false
var power := 0.0
var _ran := 0.0
var _behind: MeshInstance2D
var _before: MeshInstance2D
var _mat: ShaderMaterial
var _glow: Sprite2D
static var _along: Array = []           ## for every step of one side: [inner, outer, metres from the nose]


## Into the mammoth: one mesh under its drawing, one over it.
static func put_on(who: Node2D, px_per_m: float, paint: Dictionary) -> Node2D:
	var w = new()
	w.name = "ChargeWave"
	w.px = px_per_m
	w._mat = ShaderMaterial.new()
	w._mat.shader = load("res://scripts/fx/charge_wave.gdshader")
	w._mat.set_shader_parameter("strip", load("res://art/fx/slash/strip.png"))
	for k: String in paint:
		w._mat.set_shader_parameter(k, paint[k])
	w._behind = MeshInstance2D.new()
	w._behind.name = "ChargeWaveBehind"
	w._behind.material = w._mat
	who.add_child(w._behind)
	who.move_child(w._behind, 0)
	w._before = MeshInstance2D.new()
	w._before.material = w._mat
	w.add_child(w._before)
	w._glow = Sprite2D.new()                                    # its light on the ground ahead
	w._glow.texture = load("res://art/fx/glow_soft.png")
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	w._glow.material = add
	w._glow.scale = Vector2(6.4, 3.7)
	w._behind.add_child(w._glow)
	who.add_child(w)
	w._measure()
	return w


func _measure() -> void:
	if not _along.is_empty():
		return
	var last := Vector3.ZERO
	var far := 0.0
	for i in STEPS + 1:
		var u := float(i) / STEPS
		var ahead := NOSE - BACK * pow(u, 1.25)
		var side := WIDE * pow(u, 0.5)
		var inner := Vector3(side * 0.78, ahead - 0.30, 1.35 + 1.45 * sin(PI * pow(u, 0.75)))      # up at its flank
		var outer := Vector3(side * 1.24, ahead + 0.34 * (1.0 - u), 0.03)                          # outside, on the ground
		var mid := inner.lerp(outer, 0.6)
		far += mid.distance_to(last) if i > 0 else 0.0
		last = mid
		_along.append([inner, outer, far])


func go(way_: Vector2, metres_a_second: float) -> void:
	on = true
	way = way_.normalized()
	speed = metres_a_second


func _process(delta: float) -> void:
	power = move_toward(power, 1.0 if on else 0.0, delta * (3.6 if on else 4.5))
	visible = power > 0.01
	_behind.visible = visible
	if not visible:
		return
	_ran += maxf(speed, 3.0) * delta
	_mat.set_shader_parameter("ran", _ran)
	_mat.set_shader_parameter("power", power)
	_mat.set_shader_parameter("all", float(_along[-1][2]))
	_lay()
	_glow.position = _screen(Vector3(0, 4.4, 0.4))
	_glow.modulate = Color(1.0, 0.74, 0.40, 0.42 * power * (0.85 + 0.15 * sin(_ran * 5.0)))
	on = false                                                  # (whoever charges says so again, every step)


func _screen(p: Vector3) -> Vector2:
	var fl := Vector2(-way.y, way.x) * p.x + way * p.y
	return Vector2(fl.x, fl.y * ISO - p.z * UP) * px


func _lay() -> void:
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var i_behind := PackedInt32Array()
	var i_before := PackedInt32Array()
	for s: float in [-1.0, 1.0]:
		for i in _along.size():
			var a: Vector3 = _along[i][0]
			var b: Vector3 = _along[i][1]
			var n := v.size()
			v.append(_screen(Vector3(a.x * s, a.y, a.z)))
			v.append(_screen(Vector3(b.x * s, b.y, b.z)))
			uv.append(Vector2(_along[i][2], 0.0))
			uv.append(Vector2(_along[i][2], 1.0))
			if i == 0:
				continue
			var deep := (Vector2(-way.y, way.x) * b.x * s + way * b.y).y          # further down the screen than its middle: before it
			var into := i_before if deep >= 0.0 else i_behind
			into.append_array([n - 2, n - 1, n, n - 1, n + 1, n])
	_put(_behind, v, uv, i_behind)
	_put(_before, v, uv, i_before)


func _put(on_: MeshInstance2D, v: PackedVector2Array, uv: PackedVector2Array, idx: PackedInt32Array) -> void:
	var m := on_.mesh as ArrayMesh
	if m == null:
		m = ArrayMesh.new()
		on_.mesh = m
	m.clear_surfaces()
	if idx.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
