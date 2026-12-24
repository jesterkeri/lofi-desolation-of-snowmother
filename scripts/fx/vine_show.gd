extends Node2D
## What there is to see of the vine attack: the snow turns green from the spot where Lofi planted his sword, eight thorny vines and as many thin tendrils
## shoot out of it and curl up, grass and small flowers stand up between them, and more vines tie themselves round whoever is held. Then they slide back.
## Drawn flat, in the greens of his swipe. Vines (vines.gd) has the rules. Everything is laid down once; the shaders let it grow and go. Each piece is
## sorted with the world by where it stands. (No class_name: preload it.)

const UP := 0.866
const ISO := 0.5
const FALL := Vector2(0.62, 0.34)       ## where the light throws a point one metre up (CastShadow.FALL)
const INK := Color(0.01, 0.09, 0.11)
const DEEP := Color(0.02, 0.45, 0.33)
const MID := Color(0.10, 0.80, 0.45)
const CREAM := Color(0.97, 1.0, 0.95)
static var shaders := {}
static var strip: Texture2D

var px := 186.0
var fw := Vector2.RIGHT                 ## ahead of him, on the floor
var rt := Vector2.DOWN
var ends := 3.0                         ## seconds: from here it withers
var t := 0.0
var waits := true
var mats: Array = []
var pieces: Array = []                  ## nodes in the world that go when this goes
var wraps: Array = []                   ## [{who, back, front, mat, t, ends, tall}]
var leaves: Array = []
var rng := RandomNumberGenerator.new()


static func load_up() -> void:
	if shaders.size():
		return
	shaders = {"vine": load("res://scripts/fx/vine.gdshader"), "ground": load("res://scripts/fx/vine_ground.gdshader"), "tuft": load("res://scripts/fx/vine_tuft.gdshader")}
	strip = load("res://art/fx/slash/strip.png")


## planted: where the sword stands. middle: the middle of the patch they cover, wide: how far it reaches (px on the floor). lasts: seconds until they wither.
## It waits, unseen, until start() says that the sword is in the ground.
static func ready_up(world: Node, planted: Vector2, middle: Vector2, wide: float, ahead: Vector2, px_per_m: float, lasts: float) -> Node2D:
	load_up()
	if world == null:
		return null
	var s = new()
	s.name = "VineShow"; s.px = px_per_m; s.ends = lasts; s.rng.randomize(); s.fw = ahead.normalized(); s.rt = Vector2(-s.fw.y, s.fw.x)
	world.add_child(s)
	s.global_position = planted
	s._lay(world, middle, wide / px_per_m)
	return s


## The sword is in the ground, here.
func start(planted: Vector2) -> void:
	var by := planted - global_position
	global_position = planted
	for p: Node2D in pieces:
		p.global_position += by
	waits = false
	t = 0.0


func _drop() -> void:
	for p in pieces:
		p.queue_free()
	for w in wraps:
		for n in w["nodes"]:
			n[0].queue_free()
	queue_free()


func screen(p: Vector3) -> Vector2:
	var fl := rt * p.x + fw * p.y
	return Vector2(fl.x, fl.y * ISO - p.z * UP) * px


func depth(p: Vector3) -> float:
	return (rt * p.x + fw * p.y).y


func _mat(which: String, more := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = shaders[which]; m.set_shader_parameter("strip", strip); m.set_shader_parameter("t", 0.0); m.set_shader_parameter("ends", ends)
	for k in more:
		m.set_shader_parameter(k, more[k])
	return m


## A set of triangles that is still being put together.
class Heap:
	var V := PackedVector2Array()
	var U := PackedVector2Array()
	var C := PackedColorArray()
	var I := PackedInt32Array()

	func node(mat: Material) -> MeshInstance2D:
		var n := MeshInstance2D.new(); n.material = mat; var mesh := ArrayMesh.new(); n.mesh = mesh
		if I.size():
			var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = V; a[Mesh.ARRAY_TEX_UV] = U; a[Mesh.ARRAY_COLOR] = C; a[Mesh.ARRAY_INDEX] = I; mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return n


func _lay(world: Node, middle: Vector2, wide: float) -> void:
	var off := middle - global_position; var there := Vector2(off.x, off.y / ISO) / px; var mid := Vector2(there.dot(rt), there.dot(fw))      # the patch, as he sees it: right, ahead
	# the snow
	var far := wide * 1.4; var ground := Heap.new()
	for q in [Vector2(-far, -far), Vector2(far, -far), Vector2(far, far), Vector2(-far, far)]:
		ground.V.append(screen(Vector3(mid.x + q.x, mid.y + q.y, 0))); ground.U.append(q); ground.C.append(Color.WHITE)
	ground.I = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var gm := _mat("ground", {"wide": wide, "from": -mid, "seed": rng.randf()}); mats.append(gm); _put(world, ground.node(gm), 0.0, -2)
	# eight vines fanned out from his sword, lying on the snow in long swings, their tips curled up; thin tendrils between them
	var blooms := []; var vm := _mat("vine"); mats.append(vm); var sm := _mat("vine", {"shade": 1.0}); mats.append(sm); var shadow := Heap.new()
	for i in 16:
		if i % 3 == 2:
			await get_tree().process_frame                          # (a few at a time, while he leaps: no frame may wait for it)
		var thin := i >= 8; var share := (i % 8 + rng.randf_range(-0.22, 0.22)) / 7.0 * 2.0 - 1.0 if not thin else rng.randf_range(-1.0, 1.0); var length := wide * (rng.randf_range(1.75, 2.35) if not thin else rng.randf_range(1.3, 2.0))
		var turn := share * 1.40; var swing := rng.randf_range(0.50, 0.80) * (1.0 if i % 2 else -1.0); var curl := (-signf(share + 0.001) if not thin else (1.0 if i % 2 else -1.0)) * rng.randf_range(4.0, 5.8); var high := rng.randf_range(0.10, 0.22)
		var pts := PackedVector2Array(); var ys := PackedFloat32Array(); var fall := PackedVector2Array(); var p := Vector2.ZERO; var steps := 48; var lift := rng.randf_range(0.12, 0.32)
		for k in steps + 1:
			var u := float(k) / steps; var a := turn + swing * sin(u * 5.6) + curl * pow(clampf((u - 0.52) / 0.48, 0.0, 1.0), 1.9); p += Vector2(sin(a), cos(a)) * length / steps
			var z := high * sin(PI * pow(u, 0.8)) * smoothstep(0.0, 0.1, u) + lift * smoothstep(0.62, 0.9, u); var q := Vector3(p.x, p.y, z)
			pts.append(screen(q)); ys.append(depth(q) * ISO * px); fall.append(screen(Vector3(p.x, p.y, 0)) + Vector2(FALL.x, FALL.y * ISO) * z * px)
		var fat := (rng.randf_range(5.0, 6.6) if thin else rng.randf_range(20.0, 27.0)) * px / 186.0; var col := Color(rng.randf(), rng.randf_range(0.0, 0.10) + (0.08 if thin else 0.0), length / 10.0, 0.75 if thin else 1.0)
		_band(shadow, fall, 0, steps, fat * 0.9, col)
		var thorns := _thorn_spots(length, 0.24) if not thin else PackedFloat32Array()
		for c in 4:                                             # in four pieces, each sorted by where it stands. They lie under everybody's feet: who is held must stay in sight
			var a0 := c * steps / 4; var a1 := (c + 1) * steps / 4; var y := 0.0
			for k in range(a0, a1 + 1):
				y += ys[k] / (a1 - a0 + 1)
			var h := Heap.new()
			for spot in thorns:
				if spot > c / 4.0 and spot <= (c + 1) / 4.0:
					_thorn(h, pts, spot, fat, col)
			_band(h, pts, a0, a1, fat, col)
			if c > 0 and not thin or c == 2:
				for j in (1 if thin else 2):
					var f := rng.randf_range(c * 0.25 + 0.04, c * 0.25 + 0.21); blooms.append([pts[int(f * steps)] + Vector2(rng.randf_range(-0.4, 0.4), -0.5) * fat, col.g + 0.42 * f + 0.16, rng.randf_range(1.0, 1.5) * px / 186.0])
			var n := h.node(vm); n.position.y = -y; var holder := Node2D.new(); holder.add_child(n); _put(world, holder, y, -1)
	_put(world, shadow.node(sm), 0.0, -1)
	# grass and small flowers
	await get_tree().process_frame
	var tm := _mat("tuft"); mats.append(tm); var tufts := Heap.new(); var spots := []
	for i in 96:
		var a := rng.randf() * TAU; var r := sqrt(rng.randf()) * wide * 1.02; var p := mid + Vector2(cos(a), sin(a)) * r; spots.append([screen(Vector3(p.x, p.y, 0)), 0.10 + p.length() / 3.4 * 0.34 + rng.randf_range(0.0, 0.10), i % 5 < 3])
	spots.sort_custom(func(x, y): return x[0].y < y[0].y)
	for g in spots:
		if g[2]:
			_flower(tufts, g[0], g[1], rng.randf_range(0.9, 1.6) * px / 186.0, true)
		else:
			_tuft(tufts, g[0], g[1], rng.randf_range(0.8, 1.35) * px / 186.0)
	_put(world, tufts.node(tm), 0.0, -1)
	var on := Heap.new()
	for f in blooms:
		_flower(on, f[0], f[1], f[2], false)
	_put(world, on.node(tm), 1.0, -1)
	for i in 26:                                                # leaves and sparks thrown up
		var p := mid + Vector2(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.8, 0.6)) * wide
		leaves.append({"p": Vector3(p.x, p.y, 0.1), "v": Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.5, 0.9), rng.randf_range(1.4, 3.6)), "t": -p.length() / 3.4 * 0.30 - rng.randf_range(0.02, 0.16), "life": rng.randf_range(0.9, 1.9), "turn": rng.randf_range(-7.0, 7.0), "size": rng.randf_range(0.7, 1.3), "leaf": i % 3 != 0})
	var fly := Leaves.new(); fly.show_ = self; world.add_child(fly); fly.global_position = global_position + Vector2(0, 120); fly.z_index = 1; pieces.append(fly)


func _shape(h: Heap, foot: Vector2, at: float, col: Color, pts: PackedVector2Array) -> void:
	var n0 := h.V.size(); var c := Color(col.r, col.g, col.b, at)
	for q in pts:
		h.V.append(foot + q); h.U.append(q); h.C.append(c)
	for k in range(1, pts.size() - 1):
		h.I.append(n0); h.I.append(n0 + k); h.I.append(n0 + k + 1)


## Five blades of grass.
func _tuft(h: Heap, foot: Vector2, at: float, s: float) -> void:
	for k in 5:
		var root := Vector2((k - 2) * 2.7, -absf(k - 2) * 0.7) * s; var tip := root + Vector2((k - 2) * 4.4 + rng.randf_range(-3, 3), -rng.randf_range(14, 25)) * s
		_shape(h, foot, at, INK, [root + Vector2(-2.4, 0) * s, root + Vector2(2.4, 0) * s, tip]); _shape(h, foot, at, DEEP if rng.randf() < 0.62 else MID, [root + Vector2(-1.1, -1.0) * s, root + Vector2(1.3, -1.0) * s, root.lerp(tip, 0.88)])


## A white flower with five petals, on a stem or sitting on a vine.
func _flower(h: Heap, foot: Vector2, at: float, s: float, stem: bool) -> void:
	var c := Vector2(rng.randf_range(-3, 3), -rng.randf_range(12, 22)) * s if stem else Vector2.ZERO; var turn := rng.randf() * TAU; var white := CREAM if rng.randf() < 0.75 else Color(0.80, 1.0, 0.84)
	if stem:
		_shape(h, foot, at, INK, [Vector2(-1.7, 0) * s, Vector2(1.7, 0) * s, c]); _shape(h, foot, at, DEEP, [Vector2(-0.7, 0) * s, Vector2(0.7, 0) * s, c]); _shape(h, foot, at, MID, [Vector2(0, -3) * s, Vector2(6.5, -8) * s, Vector2(1.5, -8) * s])
	for big in [1.0, 0.0]:
		for k in 5:
			var out_ := Vector2.from_angle(turn + k * TAU / 5.0); var side := out_.orthogonal(); var m := 1.3 * float(big); var pts := PackedVector2Array()
			for q: Vector2 in [Vector2(0.6 - m, 0), Vector2(3.0, 2.5 + m), Vector2(5.6 + m * 0.4, 2.1 + m), Vector2(6.8 + m, 0), Vector2(5.6 + m * 0.4, -2.1 - m), Vector2(3.0, -2.5 - m)]:
				var o := out_ * q.x + side * q.y; pts.append(c + Vector2(o.x, o.y * 0.78) * s)
			_shape(h, foot, at, INK if big > 0.5 else white, pts)
	_shape(h, foot, at, Color(0.96, 0.80, 0.24), [c + Vector2(-1.9, 0) * s, c + Vector2(-0.6, -1.5) * s, c + Vector2(1.4, -1.0) * s, c + Vector2(1.7, 0.6) * s, c + Vector2(0, 1.6) * s])


func _put(world: Node, n: Node2D, y: float, z := 0) -> void:
	world.add_child(n); n.z_index = z; n.global_position = global_position + Vector2(0, y); pieces.append(n)


static func _long(pts: PackedVector2Array) -> float:
	var l := 0.0
	for k in range(1, pts.size()):
		l += pts[k].distance_to(pts[k - 1])
	return l


func _thorn_spots(length: float, apart: float) -> PackedFloat32Array:
	var all := PackedFloat32Array(); var at := 0.16
	while at < length * 0.86:
		all.append(at / length); at += apart * rng.randf_range(0.75, 1.35)
	return all


## A stretch (from point a to point b) of one vine, laid along pts, thinner toward its tip. fat: half as wide as it is at the root, px. On the inside of a tight bend it
## is only as wide as there is room, or it would fold over itself. Across always runs downward on the screen: the light comes from above.
func _band(h: Heap, pts: PackedVector2Array, a: int, b: int, fat: float, col: Color) -> void:
	var last := pts.size() - 1; var n0 := h.V.size()
	for k in range(a, b + 1):
		var k0 := maxi(k - 2, 0); var k1 := mini(k + 2, last); var d := (pts[k1] - pts[k0]).normalized(); var off := Vector2(-d.y, d.x); var room := [1.0, 1.0]; var w := fat * (1.0 - 0.58 * float(k) / last)
		if k > 0 and k < last:
			var in_ := pts[k] - pts[k0]; var on := pts[k1] - pts[k]; var bend := in_.angle_to(on); var r := (in_.length() + on.length()) * 0.5 / maxf(absf(bend), 0.001)
			room[1 if bend > 0.0 else 0] = clampf(r * 0.92 / w, 0.35, 1.0)
		for e in 2:
			h.V.append(pts[k] + off * w * (e * 2 - 1) * room[e]); h.U.append(Vector2(float(k) / last, e)); h.C.append(col)
		if k < b:
			var j := n0 + (k - a) * 2; h.I.append_array([j, j + 1, j + 2, j + 1, j + 3, j + 2])


## A hooked thorn: flat, with its ink round it.
func _thorn(h: Heap, pts: PackedVector2Array, at: float, fat: float, col: Color) -> void:
	var f := at * (pts.size() - 1); var k := clampi(int(f), 0, pts.size() - 2); var p := pts[k].lerp(pts[k + 1], f - k); var d := (pts[k + 1] - pts[k]).normalized(); var off := Vector2(-d.y, d.x) * (1.0 if rng.randf() < 0.5 else -1.0)
	var w := fat * (1.0 - 0.58 * at); var s := (3.4 * px / 186.0 + w * 0.17) * rng.randf_range(0.85, 1.2); var foot := p + off * w * 0.80
	for big in [0.25, 0.5]:
		var m := 1.7 * px / 186.0 if big < 0.4 else 0.0; var n0 := h.V.size(); var c := Color(col.r, col.g, col.b, big)
		for q in [[foot - d * (s * 0.62 + m), 0.0], [foot + d * (s * 0.50 + m), 0.0], [foot + off * (s * 0.95 + m * 0.5) - d * (s * 0.10 + m), 0.5], [foot + off * (s * 1.00 + m * 0.5) + d * (s * 0.46 + m), 0.5], [foot + off * (s * 1.55 + m) + d * (s * 1.15 + m * 1.6), 1.0]]:
			h.V.append(q[0]); h.U.append(Vector2(at, q[1])); h.C.append(c)
		h.I.append_array([n0, n0 + 1, n0 + 2, n0 + 1, n0 + 3, n0 + 2, n0 + 2, n0 + 3, n0 + 4])


## More of them tie themselves round somebody like a rope, half of it before him and half behind, and hold him. size: how far round him they go, and how high
## (metres; right, toward us, up). long: a beast seen from the side: they wind along its body; otherwise from the shins up to the chest.
func wrap(who: Node2D, seconds: float, size: Vector3, long: bool) -> void:
	var world := get_parent(); var mat := _mat("vine", {"quick": 0.40, "ends": seconds, "sway": 1.6}); var back := Heap.new(); var front := Heap.new()
	for i in 3:                                                    # two ropes, one against the other, and a thin tendril
		var thin := i == 2; var way := 1.0 if i % 2 == 0 else -1.0; var rounds: float = [2.05, 1.7, 2.6][i]; var a0: float = float(([2.5, 2.2, 2.8] if long else [2.6, 0.4, 2.2])[i]) + rng.randf_range(-0.2, 0.2); var pts := PackedVector2Array(); var near := PackedByteArray(); var steps := 66
		for k in steps + 1:
			var u := float(k) / steps; var rope := clampf((u - 0.16) / 0.72, 0.0, 1.0); var a := a0 + way * rope * TAU * rounds; var q := Vector3.ZERO                 # (first out of the ground, then round and round, then the tip curls off)
			if long:
				var body := lerpf(-0.74, 0.62, rope if way > 0.0 else 1.0 - rope) * size.x; q = Vector3(body, sin(a) * size.y, size.z * 0.68 + cos(a) * size.z * 0.27)
			else:
				q = Vector3(cos(a) * size.x * lerpf(0.86, 1.0, rope), sin(a) * size.y, lerpf(0.10, 0.84, rope) * size.z)
			var root := Vector3(q.x + (0.16 if q.x > 0.0 else -0.16), 0.24, -0.04)
			if u < 0.16:
				var g := u / 0.16; q = Vector3(lerpf(root.x, q.x, g * g), lerpf(root.y, q.y, g), lerpf(root.z, q.z, smoothstep(0.0, 1.0, g)))
			var off := clampf((u - 0.88) / 0.12, 0.0, 1.0); var tip := Vector2(cos(a), -absf(sin(a)) - 0.4) * off * off * 0.20
			pts.append((Vector2(q.x, q.y * ISO - q.z * UP) + tip) * px); near.append(1 if q.y >= 0.0 or u < 0.14 or off > 0.3 else 0)
		var length := _long(pts) / px; var fat := ((5.0 if thin else 10.5) if long else (5.4 if thin else 12.5)) * px / 186.0; var col := Color(rng.randf(), i * 0.06, minf(length / 10.0, 1.0), 0.75 if thin else 1.0); var from := 0
		var thorns := _thorn_spots(length, 0.26) if not thin else PackedFloat32Array()
		while from < steps:
			var to := from + 1
			while to < steps and near[to] == near[from]:
				to += 1
			var h := front if near[from] else back
			for spot in thorns:
				if spot * steps > from and spot * steps <= to:
					_thorn(h, pts, spot, fat, col)
			_band(h, pts, from, to, fat, col); from = to
	var tied := {"who": who, "mat": mat, "t": 0.0, "ends": seconds, "nodes": []}
	for h in [[back, -2.0], [front, 2.0]]:
		var holder := Node2D.new(); var m: MeshInstance2D = h[0].node(mat); m.position.y = -h[1]; holder.add_child(m); world.add_child(holder); holder.global_position = who.global_position + Vector2(0, h[1]); tied["nodes"].append([holder, h[1]])
	wraps.append(tied)


func _process(delta: float) -> void:
	t += delta
	if waits:
		if t > 1.5:                                                # he never came to it
			_drop()
		return
	for m in mats:
		m.set_shader_parameter("t", t)
	for w in wraps:
		w["t"] += delta; var who = w["who"]
		if is_instance_valid(who) and int(who.get("hp") if who.get("hp") != null else 1) > 0:
			var pull: float = 1.0 + 0.30 * pow(1.0 - minf(w["t"] / 0.26, 1.0), 2.0); var fight := sin(w["t"] * 38.0) * 1.6 * exp(-fmod(w["t"], 0.75) * 7.0)
			for n in w["nodes"]:
				n[0].global_position = (who as Node2D).global_position + Vector2(fight, n[1]); n[0].scale = Vector2(pull, 1.0)
		elif w["t"] < w["ends"]:
			w["t"] = w["ends"]                                     # beaten: they let go of him
		w["mat"].set_shader_parameter("t", w["t"])
	for l in leaves:
		l["t"] += delta
		if l["t"] > 0.0:
			l["v"].z -= 3.4 * delta; l["v"] *= 1.0 - 1.7 * delta; l["p"] += l["v"] * delta; l["p"].z = maxf(l["p"].z, 0.02)
	if t > ends + 0.85 and wraps.all(func(w): return w["t"] > w["ends"] + 0.8):
		_drop()


## Leaves and sparks in the air.
class Leaves extends Node2D:
	var show_

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		for l in show_.leaves:
			var u: float = l["t"] / l["life"]
			if u <= 0.0 or u >= 1.0:
				continue
			var at: Vector2 = show_.screen(l["p"]) - Vector2(0, 120); var s: float = float(l["size"]) * show_.px / 186.0 * minf(1.0, (1.0 - u) * 3.0)
			if l["leaf"]:
				draw_set_transform(at, float(l["turn"]) * l["t"], Vector2(1.0, 0.45 + 0.5 * absf(sin(float(l["turn"]) * l["t"] * 1.3))))
				draw_colored_polygon(PackedVector2Array([Vector2(-9, 0) * s, Vector2(-2, -4.8) * s, Vector2(9.5, 0) * s, Vector2(-2, 4.8) * s]), INK); draw_colored_polygon(PackedVector2Array([Vector2(-6.4, 0) * s, Vector2(-1.6, -3.0) * s, Vector2(6.2, 0) * s]), MID); draw_colored_polygon(PackedVector2Array([Vector2(-6.4, 0) * s, Vector2(6.2, 0) * s, Vector2(-1.6, 3.0) * s]), DEEP)
			else:
				draw_set_transform(at, 0.0, Vector2.ONE); draw_circle(Vector2.ZERO, 3.6 * s, Color(0.0, 0.42, 0.33)); draw_circle(Vector2.ZERO, 2.3 * s, CREAM)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
