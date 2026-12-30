extends Node2D
## The light of one blow, laid down along the way the blade really goes (slash_paths.json: from art_3d/show_moves.py, metres to his right, ahead, up).
## Made after the director's pictures and recording of 24 Dec. Every bit of it is put down once; the shader (slash.gdshader) lets it burn out, so it costs next to nothing.
## (No class_name: whoever uses it preloads it.) Lofi's drawings of the second combo carry no light of their own. He starts one with cut() and tells it with feed() which drawing he is on; when he
## stops telling (the move is over, or he rolled out of it) it lays down nothing more and burns out by itself. This node is what passes behind him, `front`
## what passes before him: both are sorted with the world. The colours belong to the weapon.

const UP := 0.866                       ## metres up -> metres on the screen
const ISO := 0.5
const ACROSS := 5                       ## points across the blade
const PATHS := "res://data/fx/slash_paths.json"
const TUSKS := "res://data/fx/tusk_paths.json"      ## the same for the mammoth's two tusks (art_3d/tusk_paths.py), used by mammoth_fx.gd
const FISTS := "res://data/fx/golem_paths.json"     ## ... and for the golem's fists (art_3d/giant_paths.py), used by golem_fx.gd
const NEARER := 60.0                    ## px: so far in front of him the front half is sorted, over whoever he is hitting
static var paths := {}
static var tex := {}
static var shaders := {}

## window: from which drawing to which the blade leaves light. life: seconds. sparks: how many, about, per five metres of blade way
const LOOK := {
	"atk_1": {"window": [5.4, 8.6], "life": 0.36, "sparks": 12},
	"atk_2": {"window": [5.4, 8.6], "life": 0.33, "sparks": 10},
	"atk_3": {"window": [4.6, 7.4], "life": 0.35, "sparks": 12},
	"atk_4": {"window": [5.6, 14.0], "life": 0.42, "sparks": 14},
	"atk_5": {"window": [9.6, 13.4], "life": 0.38, "sparks": 14},
	"tusk_r": {"window": [18.4, 28.6], "life": 0.50, "sparks": 7}, "tusk_l": {"window": [18.4, 28.6], "life": 0.50, "sparks": 7},      # (the mammoth's sweep and its throw)
	"toss_r": {"window": [10.4, 18.6], "life": 0.46, "sparks": 8}, "toss_l": {"window": [10.4, 18.6], "life": 0.46, "sparks": 8},
	"golem_1_r": {"window": [18.7, 22.0], "life": 0.44, "sparks": 7}, "golem_2_l": {"window": [17.4, 22.6], "life": 0.46, "sparks": 7},      # (the golem's fists: from above, a low sweep, ...
	"golem_3_l": {"window": [9.4, 15.0], "life": 0.46, "sparks": 7}, "golem_4_l": {"window": [18.3, 21.0], "life": 0.40, "sparks": 6}, "golem_4_r": {"window": [18.3, 21.0], "life": 0.40, "sparks": 6},      # ... the backhand, both together)
	"atk_vine": {"window": [6.6, 15.2], "life": 0.24, "sparks": 7},        # (not his blade: the cuts that circle him while he leaps, before the vines come)
}
## a, b: from where to where across the blade (1 = its tip). part: which stretch of the way
const STROKES := [
	{"a": 0.04, "b": 1.24, "life": 1.0, "late": 0.0, "heat": 1.0, "rim": 0.74, "inner": 0.03, "seed": 0.0, "part": Vector2(0.0, 1.0), "licks": 1.0},
	{"a": 1.20, "b": 1.42, "life": 0.95, "late": 0.03, "heat": 0.80, "rim": 0.50, "inner": 0.10, "seed": 0.41, "part": Vector2(0.58, 0.90), "licks": 0.8},
	{"a": 1.16, "b": 1.34, "life": 0.85, "late": 0.02, "heat": 0.62, "rim": 0.50, "inner": 0.10, "seed": 0.73, "part": Vector2(0.10, 0.44), "licks": 0.8},
]

var front: Node2D
var px := 186.0
var fw := Vector2.RIGHT                ## ahead of him, on the floor
var rt := Vector2.DOWN                 ## to his right, on the floor
var rows: Array = []
var look := {}
var at := 0
var now := 0.0
var last := []                          ## the newest bit: [born, origin, root, tip, metres so far]
var layers: Array = []                  ## [{node, mat, a, b, side, V, U, C, I}]
var painters: Array = []
var bits: Array = []                    ## sparks and splinters
var anchor := Vector2.INF
var spark_way := 0.75
var was_f := 0.0
var was_at := Vector2.ZERO
var rng := RandomNumberGenerator.new()
var paint := {}                         ## other colours than Lofi's green, by the shaders' own names: ink, deep, mid, pale, hot, tint
var _f := INF
var _origin := Vector2.ZERO
var _fed := false
var _begun := false                     ## it waits for the first word of him (before the slam he is gone in the smoke for a moment)
var _waited := 0.0


## The way, the colours and the shaders, once.
static func load_up() -> void:
	if paths.size():
		return
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATHS))
	for more: String in [TUSKS, FISTS]:
		if FileAccess.file_exists(more):
			all.merge(JSON.parse_string(FileAccess.get_file_as_string(more)))
	for k in all:
		var raw: Array = all[k]
		var fine := []                                        # a smooth way: one more point between two
		for i in raw.size() - 1:
			var p := [raw[maxi(i - 1, 0)], raw[i], raw[i + 1], raw[mini(i + 2, raw.size() - 1)]]
			for j in 2:
				var u := j / 2.0
				var row := [lerpf(raw[i][0], raw[i + 1][0], u)]
				for q in range(1, 7):
					row.append(cubic_interpolate(float(p[1][q]), float(p[2][q]), float(p[0][q]), float(p[3][q]), u))
				fine.append(row)
		fine.append(raw[-1])
		all[k] = fine
	paths = all
	for n in ["strip", "diamond", "splinter"]:
		tex[n] = load("res://art/fx/slash/%s.png" % n)
	shaders = {"slash": load("res://scripts/fx/slash.gdshader"), "glow": load("res://scripts/fx/slash_glow.gdshader")}


## The light of one move. world: where he stands, sorted by height on the screen. ahead: where he looks, on the floor. mirrored: his drawing is.
static func cut(world: Node, move: String, origin: Vector2, ahead: Vector2, mirrored: bool, px_per_m: float, paint_ := {}) -> Node2D:
	load_up()
	if world == null or not paths.has(move):
		return null
	var s = new()
	s.name = "Slash"
	s.front = Node2D.new()
	s.paint = paint_
	s._origin = origin
	world.add_child(s)
	world.add_child(s.front)
	s._begin(move, ahead, mirrored, px_per_m)
	return s


## Every step of the move: f = the drawing he is on, with its fraction; origin = where his feet are (lifted when he hangs in the air).
func feed(f: float, origin: Vector2, on_floor: Vector2) -> void:
	_f = f
	_origin = origin
	_fed = true
	_begun = true
	global_position = on_floor + Vector2(0, -1)
	front.global_position = on_floor + Vector2(0, NEARER)


func _physics_process(delta: float) -> void:
	if not _begun:
		_waited += delta
		if _waited > 1.5:                                      # he never came to it
			front.queue_free()
			queue_free()
		return
	_step(_f if _fed else INF, _origin, delta)
	_fed = false


func _begin(move: String, ahead_on_floor: Vector2, mirrored: bool, px_per_m: float) -> void:
	px = px_per_m
	look = LOOK[move]
	rows = paths[move]
	rng.randomize()
	fw = ahead_on_floor.normalized()
	rt = Vector2(-fw.y, fw.x) * (-1.0 if mirrored else 1.0)
	for s in range(-1, STROKES.size()):                       # -1 = the glow, under everything
		var luck := rng.randf()                                # the same torn edge on both halves, or a seam shows
		var st: Dictionary = STROKES[maxi(s, 0)]
		for side in 2:
			var m := MeshInstance2D.new()
			m.mesh = ArrayMesh.new()
			var mat := ShaderMaterial.new()
			mat.shader = shaders["glow" if s < 0 else "slash"]
			m.material = mat
			mat.set_shader_parameter("life", float(look["life"]) * float(st["life"]))
			for k: String in paint:
				if (k == "tint") == (s < 0):                       # (the glow knows one colour, the strokes five)
					mat.set_shader_parameter(k, paint[k])
			if s >= 0:
				for k in ["late", "heat", "rim", "inner", "part", "licks"]:
					mat.set_shader_parameter(k, st[k])
				mat.set_shader_parameter("seed", float(st["seed"]) + luck)
				mat.set_shader_parameter("strip", tex["strip"])
			[self, front][side].add_child(m)
			layers.append({"node": m, "mat": mat, "side": side, "a": float(st["a"]) - (0.45 if s < 0 else 0.0), "b": float(st["b"]) + (0.38 if s < 0 else 0.0),
				"V": PackedVector2Array(), "U": PackedVector2Array(), "C": PackedColorArray(), "I": PackedInt32Array()})
	for side in 2:
		var d := Bits.new()
		d.slash = self
		d.side = side
		[self, front][side].add_child(d)
		painters.append(d)


func screen(p: Vector3) -> Vector2:
	var fl := rt * p.x + fw * p.y
	return Vector2(fl.x, fl.y * ISO - p.z * UP) * px


func depth(p: Vector3) -> float:
	return (rt * p.x + fw * p.y).y


func _step(f: float, origin: Vector2, delta: float) -> void:
	now += delta
	if anchor == Vector2.INF:
		anchor = origin; was_at = origin
	var w: Array = look["window"]
	var fresh := false
	while at < rows.size() and float(rows[at][0]) <= f:
		var r: Array = rows[at]; at += 1; var rf := float(r[0])
		if f > 1e6 or rf < float(w[0]) or rf > float(w[1]):
			continue
		var root := Vector3(r[1], r[2], r[3]); var tip := Vector3(r[4], r[5], r[6]); var way := tip.distance_to(last[3]) if last.size() else 0.0
		var bit := [maxf(now - (f - rf) / 30.0, 0.0), was_at.lerp(origin, clampf((rf - was_f) / maxf(f - was_f, 0.001), 0.0, 1.0)), root, tip, (float(last[4]) if last.size() else 0.0) + way]      # (he moves while he cuts)
		_lay(bit); fresh = true; spark_way += way
		if spark_way > 1.0 and last.size():                       # so many to the metre, wherever the blade is fast or slow
			spark_way -= rng.randf_range(4.0, 6.5) / float(look["sparks"]); _spark(bit[1], last[3], tip)
		last = bit
	was_f = f; was_at = origin
	if last.size():
		var stopped := clampf((now - float(last[0])) / 0.10, 0.0, 1.0)
		for l in layers:
			if fresh and l["I"].size():
				var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = l["V"]; arr[Mesh.ARRAY_TEX_UV] = l["U"]; arr[Mesh.ARRAY_COLOR] = l["C"]; arr[Mesh.ARRAY_INDEX] = l["I"]
				var mesh: ArrayMesh = l["node"].mesh; mesh.clear_surfaces(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			l["node"].global_position = anchor; l["mat"].set_shader_parameter("now", now); l["mat"].set_shader_parameter("all", maxf(last[4], 0.01)); l["mat"].set_shader_parameter("stopped", stopped)
	if bits.size():
		for b in bits:
			b["t"] += delta; b["v"].z -= 5.5 * delta; b["v"] *= 1.0 - 3.2 * delta; b["p"] += b["v"] * delta; b["p"].z = maxf(b["p"].z, 0.02)
		bits = bits.filter(func(b): return b["t"] < b["life"])
		for d in painters:
			d.queue_redraw()
	if at >= rows.size() and bits.is_empty() and (last.is_empty() or now - float(last[0]) > float(look["life"]) * 1.2):
		front.queue_free()
		queue_free()


## One more bit of the way, on the half (behind him or before him) it belongs to.
func _lay(bit: Array) -> void:
	var here := 1 if depth(bit[2].lerp(bit[3], 0.7)) >= 0.0 else 0; var stamp := clampi(int(float(bit[0]) / 2.0 * 65535.0), 0, 65535); var col := Color8(stamp >> 8, stamp & 255, 0, 255); var o: Vector2 = bit[1] - anchor
	for l in layers:
		var n: int = l["V"].size(); var a := o + screen(bit[2].lerp(bit[3], l["a"])); var b := o + screen(bit[2].lerp(bit[3], l["b"]))
		for k in ACROSS:
			var v := float(k) / (ACROSS - 1); l["V"].append(a.lerp(b, v)); l["U"].append(Vector2(bit[4], v)); l["C"].append(col)
		if n and here == l["side"]:
			for k in ACROSS - 1:
				l["I"].append_array([n - ACROSS + k, n - ACROSS + k + 1, n + k, n - ACROSS + k + 1, n + k + 1, n + k])


func _spark(origin: Vector2, was: Vector3, tip: Vector3) -> void:
	var way := (tip - was).normalized(); var out := Vector3(tip.x, tip.y, 0).normalized()
	bits.append({"o": origin, "p": tip * rng.randf_range(0.86, 1.10), "v": way * rng.randf_range(1.0, 3.6) + out * rng.randf_range(0.2, 1.4) + Vector3(0, 0, rng.randf_range(0.0, 1.6)), "t": 0.0, "life": rng.randf_range(0.20, 0.55), "size": rng.randf_range(0.45, 1.0), "ink": rng.randf() < 0.4})


## Loose flecks: small flames and dark splinters, drawn along the way they fly.
class Bits extends Node2D:
	var slash
	var side := 1

	func _draw() -> void:
		for b in slash.bits:
			if (1 if slash.depth(b["p"]) >= 0.0 else 0) != side:
				continue
			var a: Vector2 = b["o"] + slash.screen(b["p"]) - global_position; var c: Vector2 = b["o"] + slash.screen(b["p"] + b["v"] * 0.05) - global_position; var u: float = b["t"] / b["life"]
			var grow: float = (1.0 - u * u) * float(b["size"]) * slash.px / 186.0; var long: float = clampf(a.distance_to(c) * 2.1, 10.0, 44.0) * grow; var thin: float = (6.0 if b["ink"] else 7.0) * grow
			draw_set_transform(a, (c - a).angle() + PI * 0.5, Vector2.ONE); var r := Rect2(-thin * 0.5, -long * 0.5, thin, long)
			if b["ink"]:
				draw_texture_rect(slash.tex["splinter"], r, false, slash.paint.get("ink", Color(0.01, 0.14, 0.15)))
			else:
				draw_texture_rect(slash.tex["diamond"], r.grow(1.6), false, slash.paint.get("deep", Color(0.0, 0.36, 0.30))); draw_texture_rect(slash.tex["diamond"], r, false, Color(0.97, 1.0, 0.95) if u < 0.35 else slash.paint.get("mid", Color(0.35, 0.95, 0.60)))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
