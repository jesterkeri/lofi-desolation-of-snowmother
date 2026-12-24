extends "res://scripts/fx/vine_show.gd"
## The vines that have torn off and stay tied round the legs of an animal too big to be held (thorns.gd): thorny ropes, a thin tendril and small flowers round each shin,
## their torn ends dragging behind. They go with the legs: where those are in every drawing, and what of them one can see from this side, comes from the 3D model
## (art_3d/leg_paths.py -> data/fx/legs_<who>.json). Each time the thorns bite the vines light up and lose a few leaves. (No class_name: preload it.)

const VIEW_AT := {"e": 0.0, "ese": 22.5, "se": 45.0, "sse": 67.5, "s": 90.0, "ene": -22.5, "ne": -45.0, "nne": -67.5, "n": -90.0,
	"d11": 11.25, "d34": 33.75, "d56": 56.25, "d79": 78.75, "u11": -11.25, "u34": -33.75, "u56": -56.25, "u79": -78.75}      ## which way each view looks, on the screen
const ROPES := [[1.0, 1.75, 17.0], [-1.0, 1.45, 14.5], [1.0, 2.6, 6.0]]      ## which way round, how many times, half as wide (px). From the knee down; the first and the thin one end in a torn, curled tip that drags behind on the ground
static var STEPS := 48                  ## points along each (fewer on phones)
static var _known := {}

var view: BeastView
var legs: Dictionary
var _ropes_: MeshInstance2D
var _blooms: MeshInstance2D
var _vine: ShaderMaterial
var _tuft_: ShaderMaterial
var _made := {}                         ## the drawings that have been laid out already
var _shown := ""
var _bite := 0.0
var _luck := 1
var _in_sight: Array = []               ## the legs one can see now: [their foot on the floor, metres to the right of the picture and toward us]
var _fly: Node2D
var _from := Vector2.ZERO


static func tie(beast: Node2D, seconds: float) -> Node2D:
	load_up()
	var its: BeastView = beast.get("view")
	var who := its.who if its else ""
	if not _known.has(who):
		var file := "res://data/fx/legs_%s.json" % who
		_known[who] = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else {}
	if (_known[who] as Dictionary).is_empty():
		return null
	var s = new()
	STEPS = 30 if TouchControls.active else 48
	s.name = "VineLegs"; s.view = its; s.legs = _known[who]; s.px = BeastView.PX_PER_M; s.ends = seconds; s.waits = false; s.rng.randomize(); s._luck = s.rng.randi() % 100000
	beast.add_child(s)
	s._begin()
	return s


func _begin() -> void:
	_vine = _mat("vine", {"quick": 0.45, "sway": 1.4}); _tuft_ = _mat("tuft"); mats = [_vine, _tuft_]
	_ropes_ = MeshInstance2D.new(); _ropes_.material = _vine; add_child(_ropes_)
	_blooms = MeshInstance2D.new(); _blooms.material = _tuft_; add_child(_blooms)
	_from = global_position
	_fly = Leaves.new(); _fly.show_ = self; _fly.z_index = 1; get_parent().get_parent().add_child(_fly); _fly.global_position = _from + Vector2(0, 120)
	_follow()
	_shed(14, 1.5)


## For so many seconds more.
func again(seconds: float) -> void:
	ends = t + seconds
	for m in mats:
		m.set_shader_parameter("ends", ends)
	_shed(8, 1.2)


func let_go() -> void:
	ends = minf(ends, t)
	for m in mats:
		m.set_shader_parameter("ends", ends)


## The thorns go in: they light up, and leaves tear off.
func bite() -> void:
	_bite = 1.0
	_shed(5, 1.0)


## The foot of one of the legs they are tied to, on the floor (px): where it bleeds.
func spot() -> Vector2:
	if _in_sight.is_empty():
		return global_position
	return global_position + (_in_sight[randi() % _in_sight.size()] as Vector2) * Vector2(1.0, ISO) * px


func _shed(count: int, force: float) -> void:
	if _in_sight.is_empty():
		return
	var off := global_position - _from
	for i in count:
		var foot: Vector2 = _in_sight[i % _in_sight.size()] + Vector2(off.x, off.y / ISO) / px
		leaves.append({"p": Vector3(foot.y + rng.randf_range(0.0, 0.25), foot.x + rng.randf_range(-0.2, 0.2), rng.randf_range(0.2, 0.8)), "v": Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(-1.3, 1.3), rng.randf_range(0.7, 2.2)) * force, "t": 0.0,
			"life": rng.randf_range(0.6, 1.2), "turn": rng.randf_range(-8.0, 8.0), "size": rng.randf_range(0.8, 1.35), "leaf": true})
	if leaves.size() > 60:
		leaves = leaves.filter(func(l: Dictionary) -> bool: return l["t"] < l["life"])


func _process(delta: float) -> void:
	t += delta
	_bite = maxf(_bite - delta / 0.22, 0.0)
	_vine.set_shader_parameter("t", t); _tuft_.set_shader_parameter("t", t); _vine.set_shader_parameter("bite", _bite)
	for l in leaves:
		l["t"] += delta; l["v"].z -= 3.4 * delta; l["v"] *= 1.0 - 1.7 * delta; l["p"] += l["v"] * delta; l["p"].z = maxf(l["p"].z, 0.02)
	_follow()
	if t > ends + 0.9:
		queue_free()


func _exit_tree() -> void:
	if is_instance_valid(_fly):
		_fly.queue_free()


## The ropes for the drawing that is up now.
func _follow() -> void:
	var m := view.move
	if not (legs["at"] as Dictionary).has(m):
		return
	var at: Array = view.about(m)["at"]; var i := at.size() - 1
	while i > 0 and float(at[i]) > view._t + 0.0005:                  # (as BeastView picks it)
		i -= 1
	var d := view._drawing(m); var key := "%s %s %d %d" % [d[0], m, i, int(d[1])]
	if key == _shown or i >= (legs["at"][m] as Array).size() or not (legs["see"].get(d[0], {}) as Dictionary).has(m):
		return
	_shown = key
	if not _made.has(key):
		_made[key] = _lay_out(d[0], d[1], legs["at"][m][i], legs["see"][d[0]][m][i])
	_ropes_.mesh = _made[key][0]; _blooms.mesh = _made[key][1]; _in_sight = _made[key][2]


func _lay_out(v: String, flip: bool, where: Array, see: Array) -> Array:
	var a := deg_to_rad(float(VIEW_AT[v])); var on := Vector2(cos(a), sin(a) / ISO).normalized(); var side := Vector2(-on.y, on.x)      # on the floor: ahead of it, and to its right
	var to_us := Vector3(side.y * 0.866, on.y * 0.866, 0.5); var across := Vector3(side.x, on.x, 0.0); var levels := int(legs["levels"]); var top := levels - 1.0; var ropes := Heap.new(); var blooms := Heap.new(); var sight := []
	for leg in where.size():
		var p: Array = where[leg]; var P := [Vector3(p[0], p[1], p[2]), Vector3(p[3], p[4], p[5]), Vector3(p[6], p[7], p[8])]; var bits := int(see[leg])
		if bits == 0:
			continue
		var foot: Vector2 = side * P[0].x + on * P[0].y; sight.append(Vector2(-foot.x if flip else foot.x, foot.y))
		for r in ROPES.size():
			var way: float = ROPES[r][0]; rng.seed = _luck + leg * 31 + r * 7; var a0 := rng.randf() * TAU; var rounds: float = float(ROPES[r][1]) + rng.randf_range(-0.2, 0.2); var fat: float = float(ROPES[r][2]) * px / 186.0; var col := Color(rng.randf(), 0.05 * leg + 0.06 * r, 0.32, 0.75 if r == 2 else 1.0)
			var drag := Vector2(rng.randf_range(-0.30, 0.30), rng.randf_range(-1.0, -0.7)); var coil := 1.0 if r == 1 else 0.62; var pts := PackedVector2Array(); var seen := PackedByteArray(); var length := 0.0; var before := Vector3.ZERO
			for k in STEPS + 1:
				var u := float(k) / STEPS; var h := 1.0 - minf(u / coil, 1.0); var turn := a0 + way * h * TAU * rounds; var q := h * 0.94 + 0.02
				var c: Vector3 = P[0].lerp(P[1], q * 2.0) if q < 0.5 else P[1].lerp(P[2], q * 2.0 - 1.0); var lv := q * top; var wide: Array = legs["wide"][leg]
				var out := (lerpf(float(wide[int(lv)]), float(wide[mini(int(lv) + 1, int(top))]), lv - int(lv)) + 0.012) * (1.0 + 0.16 * h * h); var n := Vector3(cos(turn), sin(turn), 0.0)
				var s := c + n * out; var front := n.dot(to_us) > -0.10 and (bits >> (int(round(lv)) + levels * clampi(roundi(n.dot(across) * 1.3) + 1, 0, 2))) & 1 == 1
				if u > coil:                                          # the torn end
					var g := (u - coil) / (1.0 - coil); var low := maxf(P[0].z - 0.42, 0.02); var bend := sin(g * 5.2 + a0) * 0.13 * g; var curl := pow(maxf(g - 0.62, 0.0) / 0.38, 1.5) * 4.6 * way
					var tip := Vector2(drag.x + bend, drag.y).lerp(Vector2(drag.x + 0.16 * sin(curl), drag.y + 0.16 * (1.0 - cos(curl))), smoothstep(0.62, 0.7, g)); var go := minf(g / 0.62, 1.0)
					s = Vector3(lerpf(s.x, P[0].x + tip.x, go), lerpf(s.y, P[0].y + tip.y, go), lerpf(s.z, low, smoothstep(0.0, 0.45, g)) + 0.10 * smoothstep(0.6, 1.0, g)); front = (bits >> levels) & 1 == 1
				if k > 0:
					length += s.distance_to(before)
				before = s; var fl: Vector2 = side * s.x + on * s.y; var at := Vector2(fl.x, fl.y * ISO - s.z * UP) * px
				pts.append(Vector2(-at.x, at.y) if flip else at); seen.append(1 if front else 0)
			col.b = minf(length / 10.0, 1.0); var from := 0; var thorns := _thorn_spots(2.2, 0.24) if r < 2 else PackedFloat32Array()
			while from < STEPS:
				if seen[from] == 0:
					from += 1
					continue
				var to := from
				while to < STEPS and seen[to + 1] == 1:
					to += 1
				if to > from:
					for spot_ in thorns:
						if spot_ * STEPS > from and spot_ * STEPS <= to:
							rng.seed = _luck + leg * 31 + r * 7 + int(spot_ * 1000.0); _thorn(ropes, pts, spot_, fat, col)
					_band(ropes, pts, from, to, fat, col)
				from = to + 1
			for f in 5 if r < 2 else 0:
				rng.seed = _luck + leg * 977 + r * 131 + f * 17; var u := 0.05 + 0.85 * (f + rng.randf()) / 5.0; var k := int(u * STEPS)
				if seen[k] == 1 and seen[maxi(k - 1, 0)] == 1:
					_flower(blooms, pts[k], 0.25 + 0.3 * u, rng.randf_range(1.15, 1.65) * px / 186.0, false)
	return [ropes.node(null).mesh, blooms.node(null).mesh, sight]
