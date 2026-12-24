extends Node2D
## Where the slam comes down: a
## white-hot heart where the blade meets the ground, tongues of fire and glints flying out ahead of it, a wide sheet of fire flat on the floor (as wide as
## the blow hits) and a glowing crack that cools down. In the slash's own colours: they belong to the weapon.
## Everything is laid down once in strike(); the shaders let it burn out. (No class_name: whoever uses it preloads it.)
## This node stands up and is sorted with the world a little in front of the spot; `ground` lies flat under everybody's feet.

const UP := 0.866                       ## metres up -> metres on the screen
const ISO := 0.5
const NEARER := 66.0                    ## px: so far in front of the spot the standing part is sorted
const LAST := 1.75                      ## seconds
static var shaders := {}
static var tex := {}

var ground: Node2D
var heart: Node2D
var px := 186.0
var fw := Vector2.RIGHT                ## the way he struck, on the floor
var rt := Vector2.DOWN
var t := 0.0
var size := 1.0
var mats: Array = []
var bits: Array = []
var rng := RandomNumberGenerator.new()
var paint := {}                         ## other colours than Lofi's green: ink, deep, mid, pale, hot
var reach := Vector3(3.10, 2.20, 1.35)  ## metres its fire runs over the floor: ahead, to the sides, behind
var flat := false                       ## only the sheet on the floor


static func load_up() -> void:
	if shaders.size():
		return
	shaders = {"fire": load("res://scripts/fx/blast.gdshader"), "spray": load("res://scripts/fx/blast_spray.gdshader")}
	for n in ["strip", "diamond"]:
		tex[n] = load("res://art/fx/slash/%s.png" % n)


## at: the spot on the floor. ahead: the way he struck, on the floor (metres, not the screen). big: 1 = the slam.
static func strike(world: Node, at: Vector2, ahead: Vector2, px_per_m: float, big := 1.0, paint_ := {}, reach_ := Vector3.ZERO, flat_ := false) -> Node2D:
	load_up()
	if world == null:
		return null
	var b = new()
	b.name = "Blast"; b.px = px_per_m; b.size = big; b.rng.randomize(); b.paint = paint_; b.flat = flat_
	if reach_ != Vector3.ZERO:
		b.reach = reach_
	b.fw = ahead.normalized() if ahead != Vector2.ZERO else Vector2.RIGHT
	b.rt = Vector2(-b.fw.y, b.fw.x)
	b.ground = Node2D.new(); b.ground.z_index = -1
	world.add_child(b.ground); world.add_child(b)
	b.ground.global_position = at
	b.global_position = at + Vector2(0, NEARER)
	b._light()
	return b


func screen(p: Vector3) -> Vector2:
	var fl := rt * p.x + fw * p.y
	return Vector2(fl.x, fl.y * ISO - p.z * UP) * px * size


func _mat(which: String, more := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = shaders[which]; m.set_shader_parameter("strip", tex["strip"]); m.set_shader_parameter("t", 0.0)
	for k in more:
		m.set_shader_parameter(k, more[k])
	for k: String in paint:
		if k != "tint":
			m.set_shader_parameter(k, paint[k])
	mats.append(m)
	return m


func _add(parent: Node2D, mesh: ArrayMesh, mat: ShaderMaterial) -> MeshInstance2D:
	var n := MeshInstance2D.new(); n.mesh = mesh; n.material = mat; parent.add_child(n)
	return n


static func _mesh(V: PackedVector2Array, U: PackedVector2Array, C: PackedColorArray, I: PackedInt32Array) -> ArrayMesh:
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = V; a[Mesh.ARRAY_TEX_UV] = U; a[Mesh.ARRAY_INDEX] = I
	if C.size():
		a[Mesh.ARRAY_COLOR] = C
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func _light() -> void:
	# the sheet of fire on the floor, and the crack
	var V := PackedVector2Array(); var U := PackedVector2Array(); var far := maxf(4.4, maxf(reach.x, maxf(reach.y, reach.z)) * 1.42)
	for q in [Vector2(-far, -far), Vector2(far, -far), Vector2(far, far), Vector2(-far, far)]:
		V.append(screen(Vector3(q.x, q.y, 0))); U.append(q)
	_add(ground, _mesh(V, U, PackedColorArray(), PackedInt32Array([0, 1, 2, 0, 2, 3])), _mat("fire", {"seed": rng.randf(), "reach": reach, "life": 0.58, "quick": 0.26, "flame": 0.15, "halo": 0.62, "heat": 0.90, "body_": 0.30} if not flat
		else {"seed": rng.randf(), "reach": reach, "life": 0.72, "quick": 0.40, "flame": 0.19, "halo": 0.34, "heat": 0.80, "body_": 0.10, "white": 0.12, "crack": 0.0}))
	if flat:
		return
	# the heart, standing: it leans the way he struck (towards us it lies down, or it would hide him)
	var lean := screen(Vector3(0, 0.75, 0.62 * (1.0 - 0.85 * maxf(fw.y, 0.0)))).normalized(); var off := Vector2(-lean.y, lean.x); far = 2.7
	V = PackedVector2Array(); var mid := screen(Vector3(0, 0, 0.10)) - Vector2(0, NEARER)
	for q in [Vector2(-far, -far), Vector2(far, -far), Vector2(far, far), Vector2(-far, far)]:
		V.append(mid + (off * q.x + lean * q.y) * px * size)
	U = PackedVector2Array([Vector2(-far, -far), Vector2(far, -far), Vector2(far, far), Vector2(-far, far)])
	heart = _add(self, _mesh(V, U, PackedColorArray(), PackedInt32Array([0, 1, 2, 0, 2, 3])), _mat("fire", {"seed": rng.randf(), "reach": Vector3(1.70, 1.10, 0.62), "life": 0.34, "quick": 0.07, "flame": 0.20, "halo": 0.30, "dusk": 0.0, "heat": 1.2, "white": 0.42, "crack": 0.0, "body_": 0.62}))
	_spray()
	# glints
	var shards := Shards.new(); shards.blast = self; add_child(shards)
	for i in 38:
		var wild := i % 5 == 0                                      # a few go anywhere
		var az := rng.randf_range(-PI, PI) if wild else rng.randfn(0.0, 0.62); var el := rng.randf_range(0.25, 1.2) if wild else absf(rng.randfn(0.42, 0.34))
		var v := Vector3(sin(az) * cos(el), cos(az) * cos(el), sin(el)) * rng.randf_range(4.5, 7.0 if wild else 12.5)
		bits.append({"p": v.normalized() * rng.randf_range(0.6, 1.3), "v": v, "t": -rng.randf_range(0.02, 0.07), "life": rng.randf_range(0.30, 0.95), "size": rng.randf_range(0.55, 1.25)})


func _spray() -> void:
	var V := PackedVector2Array(); var U := PackedVector2Array(); var C := PackedColorArray(); var I := PackedInt32Array()
	var all := []
	for i in 34:                                                     # shot out ahead, a fan of them
		var share := (i + rng.randf_range(-0.4, 0.4)) / 33.0 * 2.0 - 1.0; var fat := i % 3 == 0
		var az := share * 1.45 + rng.randf_range(-0.1, 0.1); var el := clampf(rng.randfn(0.50, 0.30), 0.06, 1.25)
		var dir := Vector3(sin(az) * cos(el), cos(az) * cos(el), sin(el)); var len := (rng.randf_range(1.5, 2.2) if fat else rng.randf_range(1.1, 2.9)) * lerpf(1.0, 0.68, absf(share))
		all.append([dir * rng.randf_range(0.05, 0.25), dir * len, rng.randf_range(0.15, 0.23) if fat else rng.randf_range(0.05, 0.095), rng.randf_range(0.0, 0.10), rng.randf_range(0.30, 0.46), 0.0, rng.randf_range(-0.10, 0.10)])
	for a in all:
		var from: Vector3 = a[0]; var way: Vector3 = a[1]; var luck := rng.randf(); var n0 := V.size(); var last := 7
		var p0 := screen(from) - Vector2(0, NEARER); var p1 := screen(from + way) - Vector2(0, NEARER); var along := (p1 - p0).normalized(); var off := Vector2(-along.y, along.x)
		for k in last + 1:
			var s := float(k) / last; var c := p0.lerp(p1, s) + off * sin(s * PI * 0.5) * float(a[6]) * p0.distance_to(p1)
			for e in 2:
				V.append(c + off * (e * 2 - 1) * float(a[2]) * px * size); U.append(Vector2(s, e)); C.append(Color(luck, a[3], a[4], a[5]))
			if k < last:
				I.append_array([n0 + k * 2, n0 + k * 2 + 1, n0 + k * 2 + 2, n0 + k * 2 + 1, n0 + k * 2 + 3, n0 + k * 2 + 2])
	_add(self, _mesh(V, U, C, I), _mat("spray"))


func _process(delta: float) -> void:
	t += delta
	for m in mats:
		m.set_shader_parameter("t", t)
	for b in bits:
		b["t"] += delta
		if b["t"] > 0.0:
			b["v"].z -= 6.0 * delta; b["v"] *= 1.0 - minf(4.2 * delta, 0.9); b["p"] += b["v"] * delta; b["p"].z = maxf(b["p"].z, 0.02)
	if heart:
		heart.visible = t < 0.51
	bits = bits.filter(func(b): return b["t"] < b["life"])
	if t > LAST:
		ground.queue_free()
		queue_free()


## Loose glints, drawn along the way they fly.
class Shards extends Node2D:
	var blast
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		for b in blast.bits:
			if b["t"] <= 0.0:
				continue
			var a: Vector2 = blast.screen(b["p"]) - Vector2(0, NEARER); var c: Vector2 = blast.screen(b["p"] + b["v"] * 0.05) - Vector2(0, NEARER); var u: float = b["t"] / b["life"]
			var grow: float = (1.0 - u * u) * float(b["size"]) * blast.px * blast.size / 186.0; var long: float = clampf(a.distance_to(c) * 2.4, 26.0, 104.0) * grow; var thin: float = 15.0 * grow
			draw_set_transform(a, (c - a).angle() + PI * 0.5, Vector2.ONE); var r := Rect2(-thin * 0.5, -long * 0.5, thin, long)
			draw_texture_rect(blast.tex["diamond"], r.grow(2.2), false, blast.paint.get("ink", Color(0.01, 0.16, 0.16))); draw_texture_rect(blast.tex["diamond"], r.grow(0.8), false, blast.paint.get("deep", Color(0.0, 0.42, 0.33))); draw_texture_rect(blast.tex["diamond"], r.grow(-thin * 0.17), false, blast.paint.get("pale", Color(0.66, 1.0, 0.74)) if u < 0.3 else blast.paint.get("mid", Color(0.12, 0.84, 0.47)))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
