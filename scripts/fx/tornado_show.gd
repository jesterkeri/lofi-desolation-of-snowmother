extends Node2D
## What there is to see of Lofi's tornado. So it is drawn flat, like a picture in a comic, in the five colours of his blade: big dark crescents with sharp
## points are its weight, cut after cut of his blade whips round it, behind them burns one shape of the same fire, rags and splinters fly, and the ground
## breaks under it. All of it is laid down once; the shaders move what is drawn on it. This node is the far part and is sorted a little behind the spot
## where it stands, `near_part` a little before it, so whoever is whirled round it passes behind it and before it. `ground` lies under everybody's feet.
## Tornado (scripts/player/tornado.gd) has the rules. (No class_name: preload it.)

const UP := 0.866                       ## metres up -> metres on the screen
const ISO := 0.5
const TALL := 4.4                       ## metres (the mammoth: 3.3)
const RISES := 0.40                     ## seconds until it stands
const DIES := 0.60                      ## seconds until nothing of it is left
const APART := 14.0                     ## px: so far behind and before its spot its two parts are sorted
const STAMP := 1.5                      ## metres between two places where it breaks the ground
const COLD := 1.1                       ## seconds until a place it has left is cold ...
const FADES := 0.9                      ## ... and until the cracks are gone
const LIGHT := Color(0.62, 1.0, 0.76)   ## at night
const INK := Color(0.01, 0.10, 0.13)    ## the colours of his blade (slash.gdshader)
const DEEP := Color(0.0, 0.36, 0.30)
const MID := Color(0.10, 0.84, 0.46)

const DARK := 7                         ## dark strokes climb it at the same time
const CUTS := 13                        ## places up it where one cut after the other comes round
const WIND := 5                         ## the same for thin lines further out
const ALONG := 26                       ## pieces each stroke is laid down in
## Pieces of ice and stone: how each is cut, and its lit side
const LUMPS := [[Vector2(-1.0, 0.1), Vector2(-0.35, -0.75), Vector2(0.55, -0.6), Vector2(1.0, 0.15), Vector2(0.3, 0.8), Vector2(-0.6, 0.65)], [Vector2(-1.5, 0.15), Vector2(-0.1, -0.5), Vector2(1.5, -0.1), Vector2(0.2, 0.45)],
	[Vector2(-0.8, -0.5), Vector2(0.4, -0.85), Vector2(0.95, 0.35), Vector2(-0.2, 0.8)]]
const LIT := [[Vector2(-0.8, 0.05), Vector2(-0.3, -0.58), Vector2(0.46, -0.47), Vector2(0.1, 0.0)], [Vector2(-1.1, 0.08), Vector2(-0.08, -0.36), Vector2(1.1, -0.1), Vector2(0.0, 0.0)],
	[Vector2(-0.6, -0.36), Vector2(0.32, -0.66), Vector2(0.4, -0.1), Vector2(-0.2, 0.1)]]
const SOLID := 5.2                      ## metres: how wide its silhouette is kept (_solid)
const SWING := 6.5                      ## its mouth hangs behind when it runs, and swings over when it stops: how quickly ...
const HEAVY := 0.42                     ## ... and how much of that is lost each time (1 = it doesn't swing)

static var shaders := {}
static var tex := {}
static var meshes := {}

var px := 186.0
var t := 0.0
var waits := true
var over := -1.0                        ## seconds since it began to fly apart; under 0: it hasn't
var on_ice := false                     ## it stands on a lake: its ice has cracks of its own
var near_part: Node2D
var _loose: Node2D                      ## what flies about before it
var _line: Sprite2D                     ## Lofi's outline, where it hides him (: SeeThrough, Cover)
var _hides := 0.0
var ground: Node2D
var mats: Array = []
var places: Array = []                  ## where it has broken the ground: [{node, mat, t, heat, left}], the last one is where it stands
var bits: Array = []                    ## sparks: metres on the floor (right, toward us) and up, from where they were thrown
var lean := 0.30
var mouth := 0.0                        ## metres its mouth hangs behind its foot, and how fast it comes after
var mouth_v := 0.0
var was_x := 0.0
var rng := RandomNumberGenerator.new()
var rags: Array = []                    ## torn off its mouth: metres on the drawing (right, up) from its foot
var lumps: Array = []                   ## pieces of ice and stone it carries round and round
var _spark := 0.0
var _puff := 0.0
var _rag := 0.0


static func load_up() -> void:
	if shaders.size():
		return
	for n in ["band", "cut", "core", "glow", "ring", "crack", "shade"]:
		shaders[n] = load("res://scripts/fx/tornado_%s.gdshader" % n)
	tex = {"cracks": load("res://art/fx/tornado/cracks.png"), "strip": load("res://art/fx/slash/strip.png"), "diamond": load("res://art/fx/slash/diamond.png"), "splinter": load("res://art/fx/slash/splinter.png"),
		"strokes": load("res://art/fx/tornado/strokes.png"), "solid": _solid()}


## Where it is solid when it stands straight, for the outline of somebody behind it: black on nothing, SOLID metres wide.
static func _solid() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var k := 1.0 - (y + 0.5) / 64.0
		for x in 64:
			if absf((x + 0.5) / 64.0 - 0.5) * SOLID < (0.36 + 0.32 * exp(-k * 12.0) + 1.95 * pow(k, 1.7)) * 0.95:
				img.set_pixel(x, y, Color.BLACK)
	return ImageTexture.create_from_image(img)


## It waits there, unseen, until start().
static func ready_up(world: Node, at: Vector2, px_per_m: float) -> Node2D:
	load_up()
	if world == null:
		return null
	var s = new()
	s.name = "TornadoShow"
	s.px = px_per_m
	s.rng.randomize()
	s.visible = false
	s.add_to_group("own_light")
	world.add_child(s)
	s._lay(world)
	s._stand(at)
	return s


## Now it rises, here.
func start(at: Vector2) -> void:
	waits = false
	t = 0.0
	was_x = at.x
	_stand(at)
	for n: CanvasItem in [self, near_part, ground]:
		n.visible = true
	_break_ground(at)
	for i in 40:
		_throw(2.0)


## Every step: where it stands (the floor, px).
func go(at: Vector2) -> void:
	_stand(at)
	var last: Dictionary = places[-1]
	var d: Vector2 = at - (last["at"] as Vector2)
	if over < 0.0 and not on_ice and (last["left"] <= 0.6 or Vector2(d.x, d.y / ISO).length() > STAMP * px):
		_break_ground(at)


## It flies apart, and then this is gone.
func stop() -> void:
	if over < 0.0:
		over = 0.0
		for i in 14:
			_throw(1.2)


## 0..1: how much of it there is.
func strength() -> float:
	return 0.0 if waits else smoothstep(0.0, RISES, t) * (1.0 - clampf(over / DIES, 0.0, 1.0))


## Its light at night (DayNight).
func night() -> Array:
	var s := strength()
	return [[global_position + Vector2(0, -80), 760.0 * s, s, LIGHT], [global_position + Vector2(90, -520), 740.0 * s, 0.85 * s, LIGHT]] if s > 0.02 else []


# --- laying it down ------------------------------------------------------------------------------------------------------

func _stand(at: Vector2) -> void:
	global_position = at + Vector2(0, -APART)
	near_part.global_position = at + Vector2(0, APART)
	ground.global_position = at


func _mat(which: String, more := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shaders[which]
	m.set_shader_parameter("px", px)
	m.set_shader_parameter("tall", TALL)
	m.set_shader_parameter("strip", tex["strip"])
	for k: String in more:
		m.set_shader_parameter(k, more[k])
	mats.append(m)
	return m


func _put(parent: Node2D, mesh: Mesh, mat: Material, down := 0.0) -> MeshInstance2D:
	var n := MeshInstance2D.new()
	n.mesh = mesh
	n.material = mat
	n.position.y = down
	parent.add_child(n)
	RenderingServer.canvas_item_set_custom_rect(n.get_canvas_item(), true, Rect2(-5.0 * px, -6.0 * px, 10.5 * px, 9.0 * px))      # (the shader says where it really is)
	return n


func _lay(world: Node) -> void:
	if meshes.is_empty():
		meshes = {"bands": _strokes(range(DARK).map(func(i: int) -> Color: return Color(float(i) / DARK, float(i) / DARK, 0.0))), "core": _core(), "shade": _flat(),
			"cuts": _strokes(_places())}
	ground = Node2D.new()
	ground.name = "TornadoGround"
	ground.z_index = -1
	near_part = Node2D.new()
	near_part.name = "TornadoNear"
	world.add_child(ground)
	world.add_child(near_part)
	near_part.visible = false
	ground.visible = false
	_put(ground, meshes["shade"], _mat("shade", {"tint": Color(CastShadow.DARK, 0.42 * CastShadow._faint), "fall": CastShadow.FALL}))
	var ring := _put(ground, _square(2.75), _mat("ring"))
	ring.scale = Vector2(px, px * ISO)
	RenderingServer.canvas_item_set_custom_rect(ring.get_canvas_item(), false)
	_put(self, meshes["shade"], _mat("glow"), APART)
	_put(self, meshes["core"], _mat("core"), APART)
	_put(near_part, meshes["bands"], _mat("band", {"strokes": tex["strokes"]}), -APART)
	_put(near_part, meshes["cuts"], _mat("cut"), -APART)
	_loose = Near.new()
	_loose.show_ = self
	near_part.add_child(_loose)
	_line = Sprite2D.new()
	_line.name = "Outline"
	_line.region_enabled = true
	_line.visible = false
	_line.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/xray_outline.gdshader")
	m.set_shader_parameter("thing", tex["solid"])
	m.set_shader_parameter("opacity", 1.0)                       # (so much moves there that a faint line is lost)
	m.set_shader_parameter("width_px", 4.0)
	_line.material = m
	near_part.add_child(_line)


static func _mesh(v: PackedVector2Array, uv: PackedVector2Array, idx: PackedInt32Array, c := PackedColorArray()) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = idx
	if c.size():
		a[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


static func _square(half: float) -> ArrayMesh:
	var q := PackedVector2Array([Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)])
	return _mesh(q, q, PackedInt32Array([0, 1, 2, 0, 2, 3]))


## Where up it the cuts come round (r), the luck of each (g) and whether it is a cut (b = 1) or a line of wind further out (0).
static func _places() -> Array:
	var out := []
	for i in CUTS + WIND:
		var n := i if i < CUTS else i - CUTS
		out.append(Color((n + 0.5) / float(CUTS if i < CUTS else WIND) * 0.96, fposmod(i * 0.618, 1.0), 1.0 if i < CUTS else 0.0))
	out.sort_custom(func(a: Color, b: Color) -> bool: return fposmod(a.r * 7.7, 1.0) < fposmod(b.r * 7.7, 1.0))      # (not always the higher one on top)
	return out


## Strokes that lie one over the other; the shader puts them up the tornado. of: a colour for each, which tells the shader who it is. (The first and the last of the climbing
## ones never meet, so their order holds however far they have climbed.)
static func _strokes(of: Array) -> ArrayMesh:
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	for i in of.size():
		for j in ALONG + 1:
			for e in 2:
				uv.append(Vector2(float(j) / ALONG, e))
				v.append(uv[-1])
				c.append(of[i])
			if j < ALONG:
				var n := v.size() - 2
				idx.append_array([n, n + 1, n + 2, n + 1, n + 3, n + 2])
	return _mesh(v, uv, idx, c)


static func _grid(wide: int, high: int, at: Callable, of: Callable) -> ArrayMesh:
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for y in high + 1:
		for x in wide + 1:
			v.append(at.call(float(x) / wide, float(y) / high))
			uv.append(of.call(float(x) / wide, float(y) / high))
			if x < wide and y < high:
				var n := y * (wide + 1) + x
				idx.append_array([n, n + 1, n + wide + 1, n + 1, n + wide + 2, n + wide + 1])
	return _mesh(v, uv, idx)


static func _core() -> ArrayMesh:
	return _grid(12, 22, func(x: float, y: float) -> Vector2: return Vector2(x, y), func(x: float, y: float) -> Vector2: return Vector2(x, y))


static func _flat() -> ArrayMesh:
	return _grid(8, 14, func(x: float, y: float) -> Vector2: return Vector2(x * 2.0 - 1.0, y), func(x: float, y: float) -> Vector2: return Vector2(x * 2.0 - 1.0, y))


# --- the ground ----------------------------------------------------------------------------------------------------------

func _break_ground(at: Vector2) -> void:
	var holder := Node2D.new()
	holder.name = "TornadoCracks"
	holder.z_index = -1
	holder.scale = Vector2(px, px * ISO)
	get_parent().add_child(holder)
	holder.global_position = at
	var m := ShaderMaterial.new()
	m.shader = shaders["crack"]
	m.set_shader_parameter("cracks", tex["cracks"])
	var q := MeshInstance2D.new()
	var half := 2.9
	q.mesh = _mesh(PackedVector2Array([Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)]),
		PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), PackedInt32Array([0, 1, 2, 0, 2, 3]))
	q.material = m
	q.rotation = rng.randf() * TAU
	q.scale = Vector2.ONE * rng.randf_range(0.92, 1.12) * (1.0 if places.is_empty() else 0.9)
	holder.add_child(q)
	places.append({"node": holder, "at": at, "mat": m, "t": 0.0, "heat": 1.0, "left": 1.0})


func _cool(delta: float) -> void:
	for i in places.size():
		var p: Dictionary = places[i]
		p["t"] += delta
		if i < places.size() - 1 or over >= 0.0 or on_ice:       # it has moved on
			p["heat"] = maxf(p["heat"] - delta / COLD, 0.0)
			if p["heat"] < 0.35:
				p["left"] = maxf(p["left"] - delta / FADES, 0.0)
		for k: String in ["t", "heat", "left"]:
			(p["mat"] as ShaderMaterial).set_shader_parameter(k, p[k])
		if p["left"] <= 0.0 and is_instance_valid(p["node"]):
			(p["node"] as Node2D).queue_free()
	var last: Dictionary = places[-1] if places.size() else {}
	places = places.filter(func(p: Dictionary) -> bool: return p["left"] > 0.0 or over < 0.0 and is_same(p, last))      # (the last one stays in the list: how far it has come since)


# --- sparks --------------------------------------------------------------------------------------------------------------

func _throw(force := 1.0) -> void:
	var a := rng.randf() * TAU
	var out := Vector2(cos(a), sin(a))
	var on := Vector2(sin(a), -cos(a))                           # the way it turns: from left to right on our side
	var v := on * rng.randf_range(2.8, 5.6) + out * rng.randf_range(0.4, 2.2)
	bits.append({"at": ground.global_position, "p": Vector3(out.x, out.y, 0.0) * rng.randf_range(0.8, 1.5) + Vector3(0, 0, 0.03), "v": Vector3(v.x, v.y, rng.randf_range(1.0, 5.0)) * force,
		"t": 0.0, "life": rng.randf_range(0.35, 0.95), "size": rng.randf_range(0.7, 1.6), "ink": rng.randf() < 0.32})


## A lump of the ground comes up at its foot and goes round with it until it is flung out of its mouth.
func _lift(k := 0.0) -> void:
	lumps.append({"k": k, "a": rng.randf() * TAU, "out": rng.randf_range(0.12, 0.75), "pace": rng.randf_range(7.0, 10.5), "up": rng.randf_range(0.14, 0.32), "size": rng.randf_range(0.07, 0.20) * (1.0 if rng.randf() < 0.8 else 1.6),
		"turn": rng.randf() * TAU, "spin": rng.randf_range(-9.0, 9.0), "kind": rng.randi() % 3})


## The same shape as in tornado.gdshaderinc: half as wide as it is at this height, and how far its middle hangs over, metres.
func _wall(k: float) -> float:
	return (0.36 + 0.32 * exp(-k * 12.0) + 1.95 * pow(k, 1.7)) * smoothstep(0.0, RISES, t)


func _middle(k: float) -> float:
	return lean * pow(k, 1.3) + (0.20 * sin(t * 2.9 + k * 3.2) + 0.09 * sin(t * 6.3 - k * 5.0)) * k


## The lumps on this side of it (near) or behind it, onto the part of the drawing that is sorted there.
func _draw_lumps(on: Node2D, near: bool) -> void:
	var gone := clampf(over / DIES, 0.0, 1.0)
	for l in lumps:
		var a: float = l["a"]
		if (sin(a) > 0.0) != near:
			continue
		var k: float = l["k"]
		var r: float = _wall(k) + float(l["out"]) + 3.0 * gone
		var at := ground.global_position + Vector2(_middle(k) + cos(a) * r, sin(a) * r * 0.34 - k * TALL * 0.94) * px - on.global_position
		var big: float = float(l["size"]) * px * minf(k * 9.0, 1.0) * (1.0 - gone)
		if big < 2.0:
			continue
		var turned := Transform2D(float(l["turn"]), Vector2(big, big), 0.0, at)
		on.draw_colored_polygon(turned * PackedVector2Array(LUMPS[l["kind"]]), INK)
		on.draw_colored_polygon(turned * PackedVector2Array(LIT[l["kind"]]), DEEP if k > 0.4 or int(l["kind"]) == 1 else MID)


func _draw() -> void:
	_draw_lumps(self, false)


## A rag flies off its mouth, to the right and up, the way everything on it runs.
func _tear() -> void:
	var k := rng.randf_range(0.45, 1.0)
	var r := 0.36 + 1.95 * pow(k, 1.7)                            # (wall() in tornado.gdshaderinc)
	var s := rng.randf_range(0.55, 1.05)
	rags.append({"at": ground.global_position, "p": Vector2(lean * k + s * r, k * TALL * 0.94 + s * r * 0.24), "v": Vector2(rng.randf_range(4.0, 7.0), rng.randf_range(0.6, 2.2)), "turn": rng.randf_range(0.3, 2.2), "t": 0.0,
		"life": rng.randf_range(0.35, 0.65), "long": rng.randf_range(0.45, 1.15), "thick": rng.randf_range(0.13, 0.22), "flip": 1.0 if rng.randf() < 0.5 else -1.0, "green": rng.randf() < 0.35})


func _process(delta: float) -> void:
	if waits:
		return
	t += delta
	if over >= 0.0:
		over += delta
	var up := clampf(t / RISES, 0.0, 1.0)
	var grown := 1.0 - pow(1.0 - up, 3.0) + 0.10 * sin(up * PI)      # a little too high, and back
	var gone := clampf(over / DIES, 0.0, 1.0)
	mouth -= (ground.global_position.x - was_x) / px                 # its foot runs, its mouth has to come after
	was_x = ground.global_position.x
	mouth_v += (-mouth * SWING * SWING - 2.0 * HEAVY * SWING * mouth_v) * delta
	mouth += mouth_v * delta
	lean = 0.30 + clampf(mouth, -1.3, 1.3)
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("grown", grown)
		m.set_shader_parameter("gone", gone)
		m.set_shader_parameter("lean", lean)
	_cool(delta)
	if over < 0.0:
		_spark -= delta
		while _spark <= 0.0:
			_spark += 0.022
			_throw()
		_rag -= delta
		if _rag <= 0.0 and t > 0.25:
			_rag = rng.randf_range(0.035, 0.08)
			_tear()
		if lumps.size() < 16 and t > 0.08:
			_lift(0.0 if t > 0.5 else rng.randf() * 0.5)
		_puff -= delta
		if _puff <= 0.0:                                          # snow and earth come off the ground all round its foot
			_puff = 0.055
			var a := rng.randf() * TAU
			Fx.dust(get_parent(), ground.global_position + Vector2(cos(a), sin(a) * ISO) * px * 1.25, Vector2(sin(a) + cos(a) * 0.6, (-cos(a) + sin(a) * 0.6) * ISO) * 2.0, 2, 1.7, 0.5)
	for l in lumps:
		l["a"] = fposmod(float(l["a"]) - float(l["pace"]) * delta * (1.0 - 0.35 * float(l["k"])), TAU)
		l["k"] += float(l["up"]) * delta * (0.6 + float(l["k"]))
		l["turn"] += float(l["spin"]) * delta
	lumps = lumps.filter(func(l: Dictionary) -> bool: return float(l["k"]) < 1.04)
	for b in bits:
		b["t"] += delta
		b["v"].z -= 4.6 * delta
		b["v"] *= 1.0 - minf(2.2 * delta, 0.9)
		b["p"] += b["v"] * delta
		b["p"].z = maxf(b["p"].z, 0.02)
	bits = bits.filter(func(b: Dictionary) -> bool: return b["t"] < b["life"])
	for r in rags:
		r["t"] += delta
		r["v"] = (r["v"] as Vector2).rotated(float(r["turn"]) * delta) * (1.0 - minf(1.3 * delta, 0.9))
		r["p"] += r["v"] * delta
	rags = rags.filter(func(r: Dictionary) -> bool: return r["t"] < r["life"])
	_loose.queue_redraw()
	queue_redraw()
	_outline(delta)
	if over > DIES:
		visible = false
		near_part.visible = bits.size() + rags.size() > 0
		for n in near_part.get_children():
			(n as CanvasItem).visible = n == _loose
		ground.visible = false
		if places.is_empty() and bits.is_empty():
			queue_free()


## Is Lofi behind it? Then his thin outline shows on it, only where it covers him.
func _outline(delta: float) -> void:
	var lofi := get_tree().get_first_node_in_group("player") as Node2D
	var his := SeeThrough.body_of(lofi) if lofi else null
	var foot := ground.global_position
	var high := TALL * 0.94 * px
	var behind := false
	if his and over < 0.0 and lofi.global_position.y < foot.y + APART:
		var d := (his.get_global_transform() * his.get_rect().get_center() - foot) / px
		var k := -d.y * px / high
		behind = k > 0.0 and k < 1.0 and absf(d.x - _middle(k)) < _wall(k) + 0.35
	_hides = move_toward(_hides, 1.0 if behind else 0.0, (8.0 if behind else 5.0) * delta)
	_line.visible = _hides > 0.0 and his != null
	if not _line.visible:
		return
	SeeThrough.copy_drawing(_line, his)
	var m := _line.material as ShaderMaterial
	m.set_shader_parameter("amount", _hides)
	m.set_shader_parameter("thing_x", Vector3(1.0 / (SOLID * px), lean / (SOLID * high), 0.5 - foot.x / (SOLID * px) - foot.y * lean / (SOLID * high)))
	m.set_shader_parameter("thing_y", Vector3(0.0, 1.0 / high, 1.0 - foot.y / high))


func _exit_tree() -> void:
	for n: Node in [near_part, ground]:
		if is_instance_valid(n):
			n.queue_free()
	for p: Dictionary in places:
		if is_instance_valid(p["node"]):
			(p["node"] as Node).queue_free()


## Rags, lumps and sparks before it: drawn along the way they fly, like those of his blade.
class Near extends Node2D:
	const RAG := [Vector2(-0.5, 0.02), Vector2(-0.22, -0.30), Vector2(0.10, -0.42), Vector2(0.5, 0.0), Vector2(0.16, -0.02), Vector2(0.24, 0.22), Vector2(-0.02, 0.10), Vector2(-0.20, 0.16)]
	const SHEEN := [Vector2(-0.30, -0.06), Vector2(-0.12, -0.24), Vector2(0.10, -0.30), Vector2(0.28, -0.14), Vector2(0.02, -0.14)]
	var show_

	func _draw() -> void:
		for r in show_.rags:
			var at: Vector2 = r["at"] + Vector2(r["p"].x, -r["p"].y) * show_.px - global_position
			var u: float = r["t"] / r["life"]
			var big: float = float(r["long"]) * show_.px * minf(u * 6.0, 1.0) * (1.0 - u * u)
			var to := Vector2(r["v"].x, -r["v"].y)
			var turned := Transform2D(to.angle(), Vector2(big, big * float(r["thick"]) * 2.4 * float(r["flip"])), 0.0, at)
			if big > 4.0:
				draw_colored_polygon(turned * PackedVector2Array(RAG), DEEP if r["green"] else INK)
				draw_colored_polygon(turned * PackedVector2Array(SHEEN), MID if r["green"] else DEEP)
		show_._draw_lumps(self, true)
		for b in show_.bits:
			var a := _on(b, b["p"])
			var c := _on(b, b["p"] + b["v"] * 0.05)
			var u: float = b["t"] / b["life"]
			var grow: float = (1.0 - u * u) * float(b["size"]) * show_.px / 186.0
			var long := clampf(a.distance_to(c) * 2.2, 14.0, 60.0) * grow
			var thin := 7.0 * grow
			draw_set_transform(a, (c - a).angle() + PI * 0.5, Vector2.ONE)
			var r := Rect2(-thin * 0.5, -long * 0.5, thin, long)
			if b["ink"]:
				draw_texture_rect(show_.tex["splinter"], r, false, INK)
			else:
				draw_texture_rect(show_.tex["diamond"], r.grow(1.8), false, DEEP)
				draw_texture_rect(show_.tex["diamond"], r, false, Color(0.97, 1.0, 0.95) if u < 0.45 else Color(0.35, 0.95, 0.60))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _on(b: Dictionary, p: Vector3) -> Vector2:
		return b["at"] + Vector2(p.x, p.y * 0.5 - p.z * 0.866) * show_.px - global_position
