extends Node2D
## How a frozen lake breaks (what that means in the game: ice_patch.gd). Whole, it draws nothing: the painting of the ground shows.
## Where a piece gives way, the painted open water shows, and the piece itself, cut from the painting along its own cracks, splits, tips
## toward the break and goes slowly under; some of it stays afloat. The pieces next to it come loose and rock on the waves.
## step_on() = Lofi stands there, slam() = his blow breaks all of it, from there outward, storm() = his tornado is over a piece, again() = frozen over.

signal shaken(slab: int)                          ## his blow has reached this piece: it cracks, and gives way CRACKS seconds later
signal closed(slab: int)                          ## nobody can stand on this piece any more
signal said(what: String, at: Vector2)            ## for the sounds: "crack", "break", "splash"

const WATER := preload("res://scripts/fx/ice_water.gdshader")
const PIECE := preload("res://scripts/fx/ice_piece.gdshader")
const STEP := 24.0                                ## px between the points of a broken edge
## How fast it goes.
const WAVE := 1000.0                              ## px a second the break runs out from a slam
const CRACKS := 0.45                              ## seconds the cracks spread through a piece before it comes apart
const WAIT := Vector2(0.4, 1.5)                   ## seconds a broken-off part still floats before it begins to go under
const SINK := 17.0                                ## px a second it goes down then (34 px under water nothing is left to see)
enum { WHOLE, CRACKING, LOOSE, GONE }


## One piece on the water.
class Bit:
	var node: Node2D
	var mat: ShaderMaterial
	var whole := false                            ## a whole piece that only rocks; otherwise a broken-off part
	var low := 1.0                                ## px its middle has gone down, and how fast
	var vlow := 0.0
	var eq := 0.0                                 ## where it floats
	var tilt := Vector2.ZERO                      ## px deeper per px, to the right and down the picture
	var vtilt := Vector2.ZERO
	var lean := Vector2.ZERO                      ## the way it wants to tip
	var slide := Vector2.ZERO
	var spin := 0.0
	var sink := -1.0                              ## the age at which it begins to go under, -1 = it floats
	var pull := 1.0                               ## how fast then
	var age := 0.0
	var phase := 0.0
	var amp := 0.016                              ## how much it rocks
	var wet := false
	var down := false


var slabs: Array[Dictionary] = []
var unit := 1.0                                   ## how big its pieces are beside the lake's (the pond: about 0.4); everything follows from it
var drop := 20.0                                  ## px the water lies under the top of the ice
var thick := 13.0                                 ## px the ice is thick
var fine := true                                  ## false = in fewer parts (phones)
var clock := 0.0
var rng := RandomNumberGenerator.new()

var _ice: Texture2D
var _ice_at := Vector2.ZERO
var _ice_k := Vector2.ONE                         ## its texture px per world px
var _water: Texture2D
var _water_at := Vector2.ZERO
var _water_k := Vector2.ONE
var _where := Vector4()                           ## the ice's picture, for the shader
var _middle := Vector2.ZERO
var _bits: Array[Bit] = []                        ## what floats, tips and sinks
var _rings: Array[Vector4] = []
var _todo: Array = []                             ## [when, what to do]
var _new := {}                                    ## openings to be cut anew at the end of this frame
var _holes := Node2D.new()
var _pieces := Node2D.new()
var _cracks := Node2D.new()
var _wet := ShaderMaterial.new()


## d = the patch's file (tools/art/cut_lake.py), with its pictures.
func setup(d: Dictionary, ice: Texture2D, water: Texture2D, front: Texture2D = null) -> void:
	rng.seed = 7
	_ice = ice
	_ice_at = _v(d["picture"]["at"])
	_ice_k = ice.get_size() / _v(d["picture"]["size"])
	_where = Vector4(_ice_at.x, _ice_at.y, d["picture"]["size"][0], d["picture"]["size"][1])
	_water = water
	_water_at = _v(d["water"]["at"])
	_water_k = water.get_size() / _v(d["water"]["size"])
	_wet.shader = WATER
	for n: Node2D in [_holes, _pieces, _cracks]:
		add_child(n)
	var number := {}
	for s: Dictionary in d["slabs"]:
		number[s["name"]] = slabs.size()
		var p := PackedVector2Array((s["outline"] as Array).map(_v))
		slabs.append({"outline": p, "poly": _rough(p, 1.4), "middle": _v(s["middle"]), "near": s["touches"], "shore": s["shore"],
			"state": WHOLE, "adrift": false, "open": false, "bit": null, "holes": [], "around": [], "cracks": null})
	var area := 0.0
	for s in slabs:
		s["near"] = (s["near"] as Array).map(func(n: String) -> int: return number[n])
		area += _size(s["poly"]) / slabs.size()
		_middle += (s["middle"] as Vector2) / slabs.size()
	var boxes := slabs.map(func(s: Dictionary) -> Rect2: return _box(s["poly"]))
	for i in slabs.size():
		for j in slabs.size():
			if j != i and (boxes[i] as Rect2).grow(50.0).intersects(boxes[j]):
				slabs[i]["around"].append(j)
	unit = clampf(sqrt(area / 34000.0), 0.35, 1.2)
	drop = lerpf(9.0, 20.0, unit)
	thick = lerpf(5.0, 13.0, unit)
	if front:                                     # what stands in front of it (the pond's stones and grass)
		var f := Sprite2D.new()
		f.name = "Front"
		f.texture = front
		f.centered = false
		f.position = _v(d["front"]["at"])
		f.scale = _v(d["front"]["size"]) / front.get_size()
		add_child(f)


static func _v(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


static func _box(p: PackedVector2Array) -> Rect2:
	var b := Rect2(p[0], Vector2.ZERO)
	for q in p:
		b = b.expand(q)
	return b


## A straight cut looks sawn; broken ice has a slightly uneven edge.
func _rough(p: PackedVector2Array, by: float) -> PackedVector2Array:
	var r := PackedVector2Array()
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var n := maxi(int(a.distance_to(b) / STEP), 1)
		for k in n:
			var q := a.lerp(b, float(k) / n)
			if k > 0:
				q += Vector2(rng.randf_range(-by, by), rng.randf_range(-by, by) * 0.7)
			r.append(q)
	return r


## Which piece is this spot on? -1 = none, that is the bank.
func slab_at(p: Vector2) -> int:
	for i in slabs.size():
		if Geometry2D.is_point_in_polygon(p, slabs[i]["outline"]):
			return i
	return -1


## Can nobody stand on this piece any more? Open water; after a slam also the floes that are left.
func is_shut(i: int) -> bool:
	return i >= 0 and (slabs[i]["state"] == GONE or slabs[i]["adrift"])


# --- what breaks it ---------------------------------------------------------------------------------------------------

## He stands there: cracks spread under his feet, and `wait` seconds later the piece gives way.
func step_on(p: Vector2, wait := 1.0) -> void:
	var i := slab_at(p)
	if i < 0 or slabs[i]["adrift"] or slabs[i]["state"] in [CRACKING, GONE]:
		return
	slabs[i]["state"] = CRACKING
	var rays := _rays(i, p, 6 if fine else 4)
	_crack(i, rays, wait * 0.85)
	said.emit("crack", p)
	_after(wait, func() -> void: _give_way(i, p, rays, 0.16))


## Everything breaks, from the blow outward.
func slam(p: Vector2) -> void:
	for i in slabs.size():
		if is_shut(i):
			continue
		var far := ((slabs[i]["middle"] as Vector2) - p) * Vector2(1.0, 1.6)
		_after(far.length() / WAVE + rng.randf_range(0.0, 0.16), _shake.bind(i, p))


## The blow has reached this piece.
func _shake(i: int, from: Vector2) -> void:
	if slabs[i]["state"] == GONE:
		return
	var c := _toward(i, from)
	var rays := _rays(i, c, rng.randi_range(3, 5) if unit > 0.7 and fine else rng.randi_range(2, 3))
	slabs[i]["state"] = CRACKING
	_crack(i, rays, CRACKS)
	shaken.emit(i)
	_after(CRACKS, func() -> void:
		if slabs[i]["state"] == GONE:
			return
		if rng.randf() < 0.80:
			_give_way(i, c, rays, 0.22)
		else:                                     # this one stays whole, but nothing holds it any more
			slabs[i]["state"] = LOOSE
			_loosen(i, from, 2.6)
			slabs[i]["adrift"] = true
			closed.emit(i))


## Lofi's tornado is over this piece: it cracks and gives way, but not while `spared` (a function that is asked about the piece) says that it has to wait.
func storm(i: int, from: Vector2, spared: Callable) -> void:
	if is_shut(i) or slabs[i]["state"] in [CRACKING, GONE]:
		return
	slabs[i]["state"] = CRACKING
	var c := _toward(i, from)
	var rays := _rays(i, c, 5 if unit > 0.7 and fine else 3)
	_crack(i, rays, CRACKS)
	said.emit("crack", c)
	_after(CRACKS, _storm_on.bind(i, c, rays, spared))


func _storm_on(i: int, c: Vector2, rays: Array, spared: Callable) -> void:
	if slabs[i]["state"] != CRACKING:
		return
	if spared.call(i):
		_after(0.1, _storm_on.bind(i, c, rays, spared))
	else:
		_give_way(i, c, rays, 0.22)


## Somebody goes in here, where the ice is shut: the floe under him breaks up, and what lies round him goes down with him.
func plunge(p: Vector2, force := 1.0) -> void:
	var i := slab_at(p)
	if i >= 0 and slabs[i]["state"] != GONE:
		_give_way(i, p, _rays(i, p, 4), 0.0)
	for b in _bits:
		var from := p - b.node.position
		if b.whole or from.length() > 170.0 * unit:
			continue
		if b.sink < 0.0:
			b.lean = from.normalized() * 0.4
			b.sink = b.age + 0.05
		b.sink = minf(b.sink, b.age + 0.05)
		b.pull = 2.6
	ring(p, 1.4 * force)
	spray(p, 1.8 * force)


## Frozen over again: every piece stands, and only the painting shows.
func again() -> void:
	_todo.clear()
	_new.clear()
	_rings.clear()
	for b in _bits.duplicate():
		_drop_bit(b)
	for s in slabs:
		for n: Node in s["holes"]:
			n.queue_free()
		s["holes"] = []
		s["bit"] = null
		_no_cracks(s)
		s["open"] = false
		s["adrift"] = false
		s["state"] = WHOLE


## He comes back to it: these pieces are gone, a few of them drift as floes.
func already(shut: Array) -> void:
	for i: int in shut:
		slabs[i]["adrift"] = shut.size() > slabs.size() / 2.0 and rng.randf() < 0.2
		slabs[i]["state"] = LOOSE if slabs[i]["adrift"] else GONE
		_open(i)
	for i: int in shut:
		if slabs[i]["adrift"]:
			_loosen(i, _middle, 0.0)
		for j: int in slabs[i]["near"]:
			if slabs[j]["state"] == WHOLE:
				_loosen(j, slabs[i]["middle"], 0.0)


## A point in the piece, on the side where the blow came from.
func _toward(i: int, p: Vector2) -> Vector2:
	var m: Vector2 = slabs[i]["middle"]
	for t: float in [0.75, 0.6, 0.45, 0.3, 0.15]:
		var q := m + (p - m).limit_length(170.0 * unit) * t
		if Geometry2D.is_point_in_polygon(q, slabs[i]["poly"]):
			return q
	return m


func _after(wait: float, what: Callable) -> void:
	_todo.append([clock + wait, what])


# --- cracks -----------------------------------------------------------------------------------------------------------

## The cracks that run from a point to the edge of its piece; the piece will split along them.
func _rays(i: int, c: Vector2, n: int) -> Array:
	var poly: PackedVector2Array = slabs[i]["poly"]
	var turn := rng.randf() * TAU
	var out := []
	for k in n:
		var a := turn + TAU * (k + rng.randf_range(-0.26, 0.26)) / n
		var dir := Vector2(cos(a), sin(a) * 0.6).normalized()
		var end := c + dir * 40.0
		var best := INF
		for e in poly.size():
			var hit: Variant = Geometry2D.segment_intersects_segment(c, c + dir * 1200.0, poly[e], poly[(e + 1) % poly.size()])
			if hit != null and c.distance_to(hit) < best:
				best = c.distance_to(hit)
				end = hit
		var pts := PackedVector2Array([c])
		var steps := maxi(int(c.distance_to(end) / (22.0 * maxf(unit, 0.55))), 1)
		for m in range(1, steps):
			pts.append(c.lerp(end, float(m) / steps) + dir.orthogonal() * rng.randf_range(-1.0, 1.0) * minf(9.0 * unit, c.distance_to(end) * 0.09))
		pts.append(end)
		out.append({"dir": dir, "pts": pts})
	return out


func _crack(i: int, rays: Array, seconds: float) -> void:
	var lines := []                                           # [points, when it begins, how long it grows, how wide]
	for r: Dictionary in rays:
		lines.append([r["pts"], clock, seconds, 1.0])
		var p: PackedVector2Array = r["pts"]
		for m in range(1, p.size() - 1):                      # short ones branch off
			if rng.randf() < 0.5:
				var d := (r["dir"] as Vector2).rotated(rng.randf_range(0.5, 1.1) * (1.0 if rng.randf() < 0.5 else -1.0)) * rng.randf_range(14.0, 44.0) * unit
				var q := PackedVector2Array([p[m], p[m] + d * 0.5 + Vector2(rng.randf_range(-4, 4), rng.randf_range(-3, 3)), p[m] + d])
				if Geometry2D.is_point_in_polygon(q[2], slabs[i]["poly"]):
					lines.append([q, clock + seconds * m / p.size(), seconds * 0.4, 0.55])
	_no_cracks(slabs[i])
	var n := Node2D.new()
	n.set_meta("until", clock + seconds * 1.5)
	n.draw.connect(_draw_cracks.bind(n, lines))
	_cracks.add_child(n)
	slabs[i]["cracks"] = n


func _no_cracks(s: Dictionary) -> void:
	if s["cracks"]:
		(s["cracks"] as Node).queue_free()
		s["cracks"] = null


func _draw_cracks(on: Node2D, lines: Array) -> void:
	for l: Array in lines:
		var t := clampf((clock - float(l[1])) / float(l[2]), 0.0, 1.0)
		if t <= 0.0:
			continue
		t = 1.0 - pow(1.0 - t, 1.7)
		var p: PackedVector2Array = l[0]
		var q := p
		if t < 1.0:
			var upto := t * (p.size() - 1)
			var k := int(upto)
			q = p.slice(0, k + 1)
			q.append(p[k].lerp(p[k + 1], upto - k))
		if q[0].distance_to(q[-1]) < 1.0:
			continue
		on.draw_polyline(q, Color(0.22, 0.44, 0.65, 0.8), 7.0 * lerpf(0.35, 1.0, unit) * float(l[3]), true)
		on.draw_polyline(q, Color(0.88, 0.96, 1.0, 1.0), 3.0 * lerpf(0.40, 1.0, unit) * float(l[3]), true)


# --- giving way -------------------------------------------------------------------------------------------------------

## afloat: the share of its parts that stay on the water.
func _give_way(i: int, c: Vector2, rays: Array, afloat: float) -> void:
	var s := slabs[i]
	if s["state"] == GONE:
		return
	s["state"] = GONE
	_open(i)
	if s["bit"]:
		_drop_bit(s["bit"])
		s["bit"] = null
	_no_cracks(s)
	for k in rays.size():
		var a: Dictionary = rays[k]
		var b: Dictionary = rays[(k + 1) % rays.size()]
		var w := PackedVector2Array(a["pts"])
		var turn := fposmod((b["dir"] as Vector2).angle() - (a["dir"] as Vector2).angle(), TAU)
		for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			w.append(c + (a["dir"] as Vector2).rotated(turn * t) * 1200.0)
		var back := PackedVector2Array(b["pts"])
		back.reverse()
		w.append_array(back.slice(0, back.size() - 1))
		for part: PackedVector2Array in Geometry2D.intersect_polygons(s["poly"], w):
			if part.size() < 3 or _size(part) < 160.0 * unit * unit:
				continue
			var bit := _bit(part)
			var to := c - bit.node.position
			var lean := to.normalized() * clampf(46.0 * unit / maxf(to.length(), 30.0 * unit), 0.18, 0.62) * lerpf(0.62, 1.0, unit)      # its tip at the break goes down first
			var apart := -to.normalized()
			if s["shore"] and apart.dot(_middle - c) < 0.0:   # at the bank they can only drift away from it
				apart = (_middle - bit.node.position).normalized() * 0.6
			bit.vlow = rng.randf_range(14.0, 28.0) * lerpf(0.4, 1.0, unit)
			bit.slide = apart * Vector2(1.0, 0.6) * rng.randf_range(13.0, 30.0) * unit
			bit.spin = rng.randf_range(-0.05, 0.05)
			if rng.randf() < afloat and _size(part) > 1800.0 * unit * unit:
				bit.lean = lean * 0.12
				bit.vtilt = lean * 0.7
			else:
				bit.lean = lean
				bit.vtilt = lean * 0.4
				bit.sink = rng.randf_range(WAIT.x, WAIT.y)
	ring(c, lerpf(0.5, 1.0, unit))
	spray(c, lerpf(0.2, 0.55, unit))
	said.emit("break", c)
	for j: int in s["near"]:
		_loosen(j, c, 1.0)
	closed.emit(i)


## A piece next to open water is no longer held: it rocks on the waves.
func _loosen(j: int, from: Vector2, force: float) -> void:
	var s := slabs[j]
	if s["state"] == GONE:
		return
	var to := (from - (s["middle"] as Vector2)).normalized()
	var b: Bit = s["bit"]
	if b == null:
		if s["state"] == WHOLE:
			s["state"] = LOOSE
		_open(j)
		b = _bit(s["poly"])
		b.whole = true
		b.eq = 3.0 * unit
		b.low = 0.0
		b.amp = 0.010
		s["bit"] = b
	b.vtilt += to * 0.10 * force
	b.vlow += 12.0 * unit * force
	b.amp = minf(b.amp + 0.004 * force, 0.03)


static func _size(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return absf(a) / 2.0


## The open water where a piece was, with the cracks round it and, at the bank, the strip up to the snow. Only ice that still stands
## bounds it: where two openings meet they overlap, so no line is left between them.
func _open(i: int) -> void:
	if slabs[i]["open"]:
		return
	slabs[i]["open"] = true
	_new[i] = true
	for j: int in slabs[i]["near"]:
		if slabs[j]["open"]:
			_new[j] = true


func _hole(i: int) -> void:
	var s := slabs[i]
	for n: Node in s["holes"]:
		n.queue_free()
	s["holes"] = []
	var parts: Array = Geometry2D.offset_polygon(s["poly"], (46.0 if s["shore"] else 9.0) * lerpf(0.5, 1.0, unit))
	for j: int in s["around"]:
		if slabs[j]["open"]:
			continue
		var left := []
		for p: PackedVector2Array in parts:
			left.append_array(Geometry2D.clip_polygons(p, slabs[j]["poly"]))
		parts = left
	for p: PackedVector2Array in parts:
		if p.size() < 3 or Geometry2D.is_polygon_clockwise(p) != Geometry2D.is_polygon_clockwise(s["poly"]):
			continue
		var n := Polygon2D.new()
		n.polygon = p
		n.texture = _water
		n.uv = _on(_water_at, _water_k) * p
		n.material = _wet
		n.antialiased = true
		_holes.add_child(n)
		s["holes"].append(n)


## From a place in the world to the point of a picture that lies there: at = its corner, k = its px per world px.
static func _on(at: Vector2, k: Vector2) -> Transform2D:
	return Transform2D(Vector2(k.x, 0.0), Vector2(0.0, k.y), -at * k)


func _bit(p: PackedVector2Array) -> Bit:
	var c := Vector2.ZERO
	for q in p:
		c += q
	c /= p.size()
	var b := Bit.new()
	b.node = Node2D.new()
	b.node.position = c
	b.mat = ShaderMaterial.new()
	b.mat.shader = PIECE
	b.mat.set_shader_parameter("drop", drop)
	b.mat.set_shader_parameter("thick", thick)
	b.mat.set_shader_parameter("sheet", _where)
	var shape := Transform2D(0.0, -c) * p
	var uv := _on(_ice_at, _ice_k) * p
	for side: float in [1.0, 0.0]:                # its cut edge below, its top over it
		var n := Polygon2D.new()
		n.polygon = shape
		n.texture = _ice
		n.uv = uv
		n.color = Color(side, 1.0, 1.0)           # (the shader asks which of the two it is)
		n.antialiased = true
		n.material = b.mat
		b.node.add_child(n)
	_pieces.add_child(b.node)
	b.eq = drop - 7.0 * maxf(unit, 0.5)
	b.phase = rng.randf() * TAU
	_bits.append(b)
	return b


func _drop_bit(b: Bit) -> void:
	b.node.queue_free()
	_bits.erase(b)


# --- water ------------------------------------------------------------------------------------------------------------

## A ring runs out over the water.
func ring(at: Vector2, force: float) -> void:
	_rings.append(Vector4(at.x, at.y, clock, force))
	if _rings.size() > 12:
		_rings = _rings.slice(_rings.size() - 12)


## Drops and splinters thrown up by the break.
func spray(at: Vector2, force: float) -> void:
	for kind in 2:
		var p := CPUParticles2D.new()
		p.one_shot = true
		p.explosiveness = 0.92
		p.amount = int((26 if kind == 0 else 9) * force) + 3
		p.lifetime = 0.75
		p.direction = Vector2(0, -1)
		p.spread = 52.0
		p.initial_velocity_min = 110.0
		p.initial_velocity_max = 330.0 * sqrt(force)
		p.gravity = Vector2(0, 880)
		p.angle_max = 180.0
		p.scale_amount_min = 1.4
		p.scale_amount_max = (3.6 if kind == 0 else 7.5) * lerpf(0.6, 1.0, unit)
		p.color = Color(0.80, 0.92, 0.98, 0.9) if kind == 0 else Color(0.62, 0.85, 0.96)
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		p.emission_rect_extents = Vector2(38, 12) * lerpf(0.5, 1.0, unit)
		p.position = at
		p.z_index = 6
		add_child(p)
		p.emitting = true
		get_tree().create_timer(1.4, false).timeout.connect(p.queue_free)


func _process(delta: float) -> void:
	clock += delta
	var now := _todo.filter(func(t: Array) -> bool: return t[0] <= clock)
	if not now.is_empty():
		_todo = _todo.filter(func(t: Array) -> bool: return t[0] > clock)
		for t in now:
			(t[1] as Callable).call()
	for i: int in _new:
		_hole(i)
	_new.clear()
	for n: Node2D in _cracks.get_children():
		if clock < float(n.get_meta("until")) + 0.1:
			n.queue_redraw()
	if _bits.is_empty() and _rings.is_empty():
		return
	var under: Array[Bit] = []
	var dt := minf(delta, 0.05)
	for b in _bits:
		_move(b, dt)
		if b.sink >= 0.0 and b.low > drop * 0.8:
			if not b.wet:
				b.wet = true
				ring(b.node.position + b.tilt.normalized() * 24.0 * unit, 0.45 * lerpf(0.5, 1.0, unit))
				said.emit("splash", b.node.position)
			elif b.low > drop + 70.0:
				under.append(b)
	for b in under:
		_drop_bit(b)
	_wet.set_shader_parameter("clock", clock)
	var r: Array[Vector4] = _rings.filter(func(q: Vector4) -> bool: return clock - q.z < 6.0)
	_rings = r.duplicate()
	while r.size() < 12:
		r.append(Vector4(0, 0, -99, 0))
	_wet.set_shader_parameter("rings", r)
	_wet.set_shader_parameter("ring_count", _rings.size())


## Floating: pushed back up to its level, rocking; sinking: the water has it.
func _move(b: Bit, dt: float) -> void:
	b.age += dt
	if b.sink >= 0.0 and b.age > b.sink:
		if not b.down:                            # what goes under goes under the floes
			b.down = true
			_pieces.move_child(b.node, 0)
		b.eq = minf(b.eq + SINK * b.pull * lerpf(0.6, 1.0, unit) * dt, 130.0)
		b.lean *= 1.0 + 0.20 * dt
	b.vlow += (15.0 * (b.eq + sin(clock * 1.5 + b.phase) * 1.2 - b.low) - 6.0 * b.vlow) * dt
	b.low += b.vlow * dt
	var to := b.lean + Vector2(sin(clock * 1.7 + b.phase), cos(clock * 1.25 + b.phase * 1.7)) * b.amp
	b.vtilt += (8.0 * (to - b.tilt) - 4.0 * b.vtilt) * dt
	b.tilt += b.vtilt * dt
	var tilt := b.tilt
	if not b.whole:
		b.node.position += b.slide * dt
		b.node.rotation += b.spin * dt
		b.slide *= 1.0 - 0.7 * dt
		b.spin *= 1.0 - 0.6 * dt
		tilt = tilt.rotated(-b.node.rotation)
	b.mat.set_shader_parameter("pose", Vector3(tilt.x, tilt.y, b.low))
