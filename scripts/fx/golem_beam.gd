extends Node2D
## The golem's beam. What it has to look like: one round beginning that runs on as the ray, never a ball and a ray; it doesn't touch the golem's body, and
## isn't far from it either; the light round it is the fire of Lofi's own attacks; its bands turn, and there are plenty of dark ones; a ring of fire stands round its beginning. No ball in his chest,
## no smooth circle, no runes.
## So: a ball of light turns and grows in front of him, a ring of Lofi's fire closes round it, a star flashes; a white flash, a black one, then all of it at once: the ball runs on as ONE round ray whose
## light and dark bands turn round it, the ring of fire stands round its beginning, more of Lofi's swipes wind round it, every second one almost black. Where it meets the ground Lofi's slam bursts open and
## then goes on burning for as long as the beam does (before that it was a star of straight points). The ray is rough, not smooth.
## The same in 3D: art_3d/giant_moves.py, class Light. What jumps (bolts, flashes) jumps fifteen times a second, like drawings.
## golem.gd tells it with feed() how far the move is; nobody tells it any more = it is over. (No class_name: whoever uses it preloads it.)

const RAY := preload("res://scripts/fx/golem_beam.gdshader")
const RIBBON := preload("res://scripts/fx/golem_ribbon.gdshader")
const ORB := preload("res://scripts/fx/golem_orb.gdshader")
const BLAST := preload("res://scripts/fx/blast.gd")
const SLASH := preload("res://scripts/fx/slash.gd")
const UP := 0.866                       ## metres up -> metres on the screen
const ISO := 0.5
const EYE := Vector3(0.0, 0.866, 0.5)   ## towards us (x east, y south, z up)
const BEAT := 15.0                      ## drawings a second
const GATHERS := 1.0                    ## seconds before the shot
const LOCKS := 0.16                     ## until so shortly before the shot he can still turn
const AWAY := 0.70                      ## metres: the light begins so far ahead of the middle of his chest, as high as that: half a metre of air between
const BODY := 0.40                      ## metres: half the ray
const MIDDLE := 0.376                   ## metres from where it begins to the middle of its round beginning
const RING := 1.12                      ## metres: the ring of fire round its beginning, how far ahead of it that stands, and half as wide as its flames are
const AHEAD := 0.55
const BROAD := 0.43
const TRACKS := [[1.00, 0.10], [1.85, 0.267], [2.65, 0.417], [3.75, 0.20], [4.75, 0.35]]      ## where ribbons wind: metres ahead, seconds after the shot. The last two only when it goes far
const USUAL := 4.8                      ## metres: so long is the ray when it meets the ground five metres before him. It carries eight, and the further it goes the stouter it is and the harder it hits,
const FAR := 7.2                        ## or it would be a thread
const ROUND := 0.467                    ## seconds from one ribbon to the next at the same place
const RUNS := 0.233                     ## seconds until the head of a ribbon has run through (golem_ribbon.gdshader)
## How long it is: it ends at whom it is meant for, near or far. Far off it meets the ground at his feet, nearer it hits him in the middle, and right before
## the golem the light begins a little lower and points down steeply, or it would go over a wolf's head.
const SHORT := 0.75                     ## metres on the floor: this much ray there is at least, even if somebody stands at his feet
const STEEP := 1.15                     ## ... and it never points down more steeply than this (49 degrees)
const LOWER := 0.35                     ## metres: so much lower it begins then
const WAIST := 0.5                      ## metres over the ground: there it hits somebody near
const TREMBLE := [0.0, 0.05, -0.04, 0.03, -0.02, 0.06, -0.05, 0.01]
## (seconds from the shot, value) ...
const BALL := [[-1.0, 0.0], [-0.867, 0.075], [-0.667, 0.13], [-0.267, 0.23], [-0.167, 0.27], [-0.08, 0.13], [-0.047, 0.055], [0.0, 0.06]]
const STAR := [[-0.207, 0.0], [-0.187, 0.60], [-0.147, 0.66], [-0.127, 0.80], [-0.075, 0.88], [-0.07, 0.0]]
const TURNED := [[-0.147, 0.1], [-0.12, 0.785], [-0.085, 0.785], [-0.07, 1.5708]]
const BIG := [[-0.073, 0.0], [-0.07, 0.92], [-0.05, 1.0], [-0.033, 0.0]]
const WIDE := [[0.0, 0.05], [0.05, 0.07], [0.067, 1.65], [0.10, 1.45], [0.15, 1.16], [0.233, 1.0], [0.833, 1.0], [0.933, 1.22], [1.067, 1.03], [1.367, 1.0], [1.467, 1.16], [1.60, 1.02], [99.0, 1.0]]
const HEAT := [[0.0, 0.5], [0.067, 0.24], [0.20, 0.08], [0.333, 0.0], [0.867, 0.0], [0.933, 0.10], [1.033, 0.0]]
const DIES := [[0.0, 1.0], [0.067, 0.52], [0.133, 0.17], [0.20, 0.07], [0.28, 0.0]]                       ## ... and from the moment it thins out
const SIZE := [[-0.667, 1.25], [-0.40, 1.0], [-0.067, 0.93], [0.033, 0.93], [0.073, 1.20], [0.20, 1.0], [0.833, 1.0], [0.933, 1.10], [1.10, 1.0], [1.80, 1.0], [2.03, 1.22]]      ## the ring
const HIT := [[0.047, 0.0], [0.067, 1.25], [0.10, 1.50], [0.17, 1.22], [0.26, 1.0], [0.867, 1.0], [0.933, 1.30], [1.067, 1.04], [1.40, 1.0], [1.467, 1.24], [1.60, 1.02], [1.767, 1.0], [1.867, 0.70], [1.98, 0.34], [2.08, 0.0]]      ## the fire where it hits
const MID := Color(0.10, 0.84, 0.46)
const DEEP := Color(0.0, 0.36, 0.30)
const INK := Color(0.01, 0.10, 0.13)
const FRAME := {"inner": 0.55, "outer": 1.05, "strength": 0.42}      ## the dark frame, as vignette.gdshader has it
const SHINE := Color(0.84, 1.0, 0.91)  ## what it gives to the night
const SLIDE := [[-0.667, -0.40], [-0.40, 0.0], [0.0, -0.05], [0.053, 0.30], [0.233, 0.0]]

var px := 186.0
var long := 5.3                         ## metres on the floor to where it meets the ground
var strike := Vector2(1.533, 3.3)       ## seconds in the move: the shot, and when it thins out
var fw := Vector2.RIGHT                 ## the way he faces, on the floor
var rt := Vector2.DOWN
var axis := Vector3.RIGHT               ## the way of the beam, its upper side as we see it, and the side towards us
var over := Vector3(0, 0, 1)
var near := EYE
var chest := Vector3(0.0, 0.3, 1.8)     ## metres: to his right, ahead, up
var h := Vector3.ZERO                   ## where the light begins, in metres in the world, from his feet
var goal := Vector3.ZERO                ## ... and where it ends: on the ground, or on what stands in its way
var t := -9.0                           ## seconds since the shot
var drawn := -1
var world: Node
var at := Vector2.ZERO
var ground: Node2D                      ## its light on the floor
var holder: Node2D
var ray: MeshInstance2D
var orb: MeshInstance2D
var bolts: Bolts
var lift: CanvasLayer                   ## over the dark frame round the picture (only where there is one) ...
var copies := {}                        ## ... what shines there once more: the thing itself -> its copy
var ring: Array = []                    ## [behind, before]
var fires: Array = []                   ## the fire where it hits: [flat on the ground, standing]
var tongues: Array = []                 ## ... and what shoots out of it: eight handfuls that take turns, each [node, when it began]
var _tongue := 0.0
var ribbons: Array = []                 ## [behind, before, when it began, how long a bit of it burns]
var rng := RandomNumberGenerator.new()
var _fed := 0.0
var _bursts := 0
var _next := [0, 0, 0, 0, 0]
var _quad_to := 0.0                     ## metres: so long is the piece of paper the ray is painted on
var _ring_way := Vector3.ZERO           ## for which way the ring is laid out


static func load_up() -> void:
	SLASH.load_up()
	BLAST.load_up()


## long_px: floor px to where it meets the ground. mirrored: his drawing is.
static func begin(world_: Node, long_px: float, px_per_m: float, strike_: Vector2) -> Node2D:
	load_up()
	var b = new()
	b.name = "Beam"
	b.add_to_group("own_light")
	b.world = world_
	b.px = px_per_m
	b.long = long_px / px_per_m
	b.strike = strike_
	b.rng.randomize()
	b.ground = Glow.new()
	b.ground.beam = b
	b.ground.z_index = -1
	b.holder = Node2D.new()
	b.add_child(b.holder)
	world_.add_child(b.ground)
	world_.add_child(b)
	b._build()
	return b


## clip: seconds in the move. ahead: the way he faces on the floor, until just before the shot. chest_: metres to his right, ahead, up.
func feed(clip: float, at_: Vector2, ahead: Vector2, mirrored: bool, chest_: Vector3, long_px := 0.0) -> void:
	_fed = 0.12
	at = at_
	t = clip - strike.x
	chest = chest_
	if t < -LOCKS or drawn < 0:
		fw = ahead.normalized()
		rt = Vector2(-fw.y, fw.x) * (-1.0 if mirrored else 1.0)
		if long_px > 0.0:
			long = long_px / px
	_look()


func _process(delta: float) -> void:
	_fed -= delta
	if _fed <= 0.0 or t > strike.y - strike.x + 0.6:
		ground.queue_free()
		queue_free()


static func _at(marks: Array, x: float) -> float:
	if x <= float(marks[0][0]):
		return float(marks[0][1])
	for i in range(1, marks.size()):
		if x <= float(marks[i][0]):
			return lerpf(marks[i - 1][1], marks[i][1], clampf(inverse_lerp(marks[i - 1][0], marks[i][0], x), 0.0, 1.0))
	return float(marks[-1][1])


## Seconds since it began to thin out (minus = it still burns).
func ending() -> float:
	return t - (strike.y - strike.x)


func wide() -> float:
	if t < 0.0:
		return 0.0
	return _at(WIDE, t) * (_at(DIES, ending()) if ending() > 0.0 else 1.0) * (1.0 + (float(TREMBLE[posmod(drawn, 8)]) if t > 0.23 else 0.0))


## Metres in the world, from his feet -> px on the screen.
func screen(p: Vector3) -> Vector2:
	return Vector2(p.x, p.y * ISO - p.z * UP) * px


## A place along the beam: metres ahead of where it begins, metres over its middle line -> px on the screen, from his feet.
func along(x: float, v: float) -> Vector2:
	return screen(h + axis * x + over * v)


## The middle of its round beginning, in px from his feet, and the way it goes on the screen.
func heart() -> Vector2:
	return screen(h) + way() * MIDDLE * px


func way() -> Vector2:
	var w := screen(axis)
	return w.normalized() if w.length() > 1.0 else Vector2.DOWN


func reach() -> float:
	return (goal - h).length()


## 0 = no further than usual .. 1 = as far as it can.
func far_off() -> float:
	return clampf((reach() - USUAL) / (FAR - USUAL), 0.0, 1.0)


## Seconds: so long its head is on the way. (Far off one sees it dart there.)
func flight() -> float:
	return 0.06 + 0.04 * far_off()


## The ground under where it ends.
func foot() -> Vector2:
	return screen(Vector3(goal.x, goal.y, 0.05))


## What gives light at night (day_night.gd): [where, how far (world px), how strong, its colour].
func night() -> Array:
	var s := clampf(_at(BALL, t) / 0.25, 0.0, 1.0) * 0.8 if t < 0.0 else minf(wide(), 1.15)
	if s < 0.03 or drawn < 0:
		return []
	return [[at + heart(), 520.0, s, SHINE]] if t < 0.0 else [[at + heart(), 640.0, 0.9 * s, SHINE], [at + screen(goal), 760.0, s, SHINE]]


func _build() -> void:
	var luck := rng.randf()
	for back in 2:
		ring.append(_mesh(RIBBON, {"ring": 1.0, "far": TAU * RING, "seed": luck}))
	ray = MeshInstance2D.new()
	ray.mesh = ArrayMesh.new()
	ray.material = _paint(RAY, {"body": BODY})
	orb = MeshInstance2D.new()
	orb.mesh = _quad(Vector2(-3.1, -3.1), Vector2(3.1, 3.1))
	orb.material = _paint(ORB, {"seed": luck})
	for k in 2:
		var f := MeshInstance2D.new()
		f.mesh = _quad(Vector2(-3.6, -3.6), Vector2(3.6, 3.6))
		f.material = _paint(ORB, {"mode": 1, "seed": luck, "reach": Vector3(2.7, 2.4, 1.9), "flame": 0.24, "body": 0.40, "white": 0.16, "heat": 0.62, "halo": 0.55} if k == 0
			else {"mode": 2, "seed": luck + 0.37, "reach": Vector3(1.90, 1.25, 0.80), "flame": 0.18, "body": 0.30, "white": 0.33, "heat": 1.0, "halo": 0.0, "glow": 0.25})
		f.visible = false
		fires.append(f)
	ground.add_child(fires[0])
	bolts = Bolts.new()
	bolts.beam = self
	bolts.material = _bright()
	for n: Node in [ring[0], ray, ring[1], fires[1], bolts, orb]:
		holder.add_child(n)
	visible = false
	_over_the_frame()


## The picture has a dark frame (Vignette), and the beam goes so far that it always ends in it: white-hot became grey. So its light shines once more over the frame, there just as much as that took away.
func _over_the_frame() -> void:
	var room := world
	while room and not room.has_node("Frame/Vignette"):
		room = room.get_parent()
	if room == null:
		return
	var m := (room.get_node("Frame/Vignette") as CanvasItem).material as ShaderMaterial
	if m == null:
		return
	var is_ := func(k: String) -> float:
		var v = m.get_shader_parameter(k)
		if v == null:
			v = RenderingServer.shader_get_parameter_default(m.shader.get_rid(), k)
		return float(v if v != null else FRAME[k])                                  # (without a graphics card nobody knows them)
	lift = CanvasLayer.new()
	lift.layer = (room.get_node("Frame") as CanvasLayer).layer + 1
	lift.follow_viewport_enabled = true
	lift.visible = false
	add_child(lift)
	for n: MeshInstance2D in [fires[0], ray, fires[1]]:
		var c := MeshInstance2D.new()
		c.mesh = n.mesh
		c.material = n.material.duplicate()
		c.material.set_shader_parameter("frame", Vector3(is_.call("inner"), is_.call("outer"), is_.call("strength")))
		lift.add_child(c)
		copies[n] = c


func _paint(shader: Shader, more: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("strip", SLASH.tex["strip"])
	for k: String in more:
		m.set_shader_parameter(k, more[k])
	return m


func _mesh(shader: Shader, more: Dictionary) -> MeshInstance2D:
	var n := MeshInstance2D.new()
	n.mesh = ArrayMesh.new()
	n.material = _paint(shader, more)
	return n


## Light of its own: the night does not dim it.
static func _bright() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return m


static func _quad(a: Vector2, b: Vector2) -> ArrayMesh:
	var p := PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = p
	arr[Mesh.ARRAY_TEX_UV] = p
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _tell(n: MeshInstance2D, what: Dictionary) -> void:
	var m: ShaderMaterial = n.material
	for k: String in what:
		m.set_shader_parameter(k, what[k])
	if copies.has(n):
		for k: String in what:
			copies[n].material.set_shader_parameter(k, what[k])


func _look() -> void:
	visible = t > -GATHERS
	ground.visible = visible
	var begins := chest.y + AWAY
	var ends := maxf(long, begins + SHORT)
	var high := chest.z - LOWER * (1.0 - smoothstep(1.9, 3.3, long))
	h = Vector3(rt.x * chest.x + fw.x * begins, rt.y * chest.x + fw.y * begins, high)
	goal = Vector3(fw.x * ends, fw.y * ends, maxf(lerpf(WAIST, 0.05, smoothstep(3.4, 5.0, long)), high - (ends - begins) * STEEP))
	axis = (goal - h).normalized()
	over = axis.cross(EYE).normalized()
	if screen(over).y > 0.0:
		over = -over
	near = axis.cross(over).normalized()
	if near.dot(EYE) < 0.0:
		near = -near
	# towards us and to the sides it lies over him and over whoever it hits, away from us behind him
	var far := at + Vector2(fw.x, fw.y * ISO) * ends * px
	global_position = Vector2(at.x, maxf(at.y, far.y) + 30.0 if fw.y > -0.30 else at.y - 3.0)
	holder.position = at - global_position
	ground.global_position = at
	var n := floori((t + 9.0) * BEAT)
	var new_one := n != drawn
	drawn = n
	var w := wide()
	var left := ending()
	# the light itself: first a ball, then the ray that comes out of it
	var ball := _at(BALL, t) if t < 0.0 else 0.0
	var L := reach()
	if absf(_quad_to - L) > 0.2:
		_quad_to = L
		ray.mesh = _quad(Vector2(-1.2, -1.5), Vector2(L + 1.6, 1.5))
	ray.visible = ball > 0.001 or (t >= 0.0 and w > 0.0)
	ray.transform = Transform2D(screen(axis), screen(over), screen(h) + way().orthogonal() * 34.0 * float(TREMBLE[posmod(n * 3 + 1, 8)]) * float(t > 0.0))      # (it shakes a little across its way)
	_tell(ray, {"t": t, "reach": L, "out_": lerpf(0.6, L + 1.6, clampf(t / flight(), 0.0, 1.0)), "wide": w * (1.0 + 0.20 * far_off()), "ball": ball * (1.0 + 1.4 * float(TREMBLE[posmod(n, 8)])), "shorter": screen(axis).length() / px, "drawn": float(posmod(n, 97)),
		"heat": (_at(HEAT, t) if t >= 0.0 else 0.16) + float(TREMBLE[posmod(n + 3, 8)]), "fade": clampf(left / 0.26, 0.0, 1.0)})
	# what flashes before and at the shot
	var star := _at(STAR, t) if t < 0.0 else 0.0
	var big := _at(BIG, t) if t < 0.0 else 0.0
	var flash := 1 if t >= 0.0 and t < 0.033 else (2 if t >= 0.0 and t < 0.067 else 0)
	orb.visible = star > 0.0 or big > 0.0 or flash > 0
	if orb.visible:
		orb.transform = Transform2D(way().orthogonal() * px, way() * px, heart())
		_tell(orb, {"star": star, "turn": _at(TURNED, t), "big": big, "flash": flash})
	_ring(left)
	if new_one:
		bolts.roll()
		ground.queue_redraw()
	bolts.queue_redraw()
	_wind()
	_hit(left)
	_burst()
	if lift:
		lift.visible = visible
		for q: MeshInstance2D in copies:
			copies[q].visible = q.visible
			copies[q].mesh = q.mesh
			copies[q].transform = q.global_transform


## The fire where it hits: a sheet of it flat on the ground, a white-hot heart that stands up out of that, and tongues that shoot out of it all the time, a new handful twenty times a second.
func _hit(left: float) -> void:
	var since := t - (flight() - 0.06)                           # (it only burns when the ray has got there)
	var size := _at(HIT, minf(since, 1.7) if left <= 0.0 else 1.767 + left) * (1.0 + 1.3 * float(TREMBLE[posmod(drawn, 8)])) * (1.0 + 0.16 * far_off()) * lerpf(0.80, 1.0, smoothstep(1.7, 3.0, long))      # (near him it stays small enough not to touch him)
	var on := since > 0.047 and size > 0.01
	var spot := screen(goal)
	fires[0].visible = on
	fires[1].visible = on
	if on:
		var side := Vector3(-fw.y, fw.x, 0.0)
		var ahead := Vector3(fw.x, fw.y, 0.0)
		fires[0].transform = Transform2D(screen(side), screen(ahead), foot())
		var lean := screen(ahead * 0.75 + Vector3(0, 0, 0.70 * (1.0 - 0.75 * maxf(fw.y, 0.0)))).normalized()      # it leans the way the beam goes (towards us it lies down)
		fires[1].transform = Transform2D(-lean.orthogonal() * px, lean * px, spot)
		for f: MeshInstance2D in fires:
			_tell(f, {"t": t, "much": size})
	if on and left < 0.10 and t >= _tongue:
		_tongue = t + 0.05
		_shoot(size)
	for q: Array in tongues:
		q[0].visible = t - float(q[1]) < 0.80
		if q[0].visible:
			_tell(q[0], {"t": t - float(q[1])})


## A handful of the tongues of Lofi's slam (blast_spray.gdshader paints them; laid out as in blast.gd): most ahead and to the sides, a few straight up, short ones back.
func _shoot(size: float) -> void:
	var one: Array
	if tongues.size() < 14:
		var n := MeshInstance2D.new()
		n.mesh = ArrayMesh.new()
		n.material = _paint(BLAST.shaders["spray"], {"t": 0.0})
		holder.add_child(n)
		holder.move_child(n, fires[1].get_index())
		one = [n, t]
		tongues.append(one)
	else:
		one = tongues.reduce(func(a: Array, b: Array) -> Array: return a if float(a[1]) < float(b[1]) else b)
		one[1] = t
	var V := PackedVector2Array()
	var U := PackedVector2Array()
	var C := PackedColorArray()
	var I := PackedInt32Array()
	var spot := screen(goal)
	for i in 7:
		var fat := i % 3 == 0
		var az := rng.randf_range(-PI, PI) if i % 7 > 4 else rng.randfn(0.0, 0.95)
		var el := clampf(rng.randfn(0.66, 0.38), 0.05, 1.50)
		var d := fw.rotated(az)
		var dir := Vector3(d.x * cos(el), d.y * cos(el), sin(el))
		var l := (rng.randf_range(1.3, 2.0) if fat else rng.randf_range(1.0, 2.8)) * lerpf(1.0, 0.55, clampf(absf(az) / PI, 0.0, 1.0)) * size
		var broad := (rng.randf_range(0.13, 0.21) if fat else rng.randf_range(0.05, 0.095)) * px * lerpf(1.0, size, 0.5)
		var p0 := spot + screen(dir * rng.randf_range(0.02, 0.22))
		var p1 := p0 + screen(dir * l)
		var off := (p1 - p0).normalized().orthogonal()
		var bend := rng.randf_range(-0.16, 0.16)
		var luck := Color(rng.randf(), rng.randf_range(0.0, 0.16), rng.randf_range(0.26, 0.42), 0.0)
		var n0 := V.size()
		for k in 8:
			var u := k / 7.0
			var c := p0.lerp(p1, u) + off * sin(u * PI * 0.5) * bend * p0.distance_to(p1)
			for e in 2:
				V.append(c + off * (e * 2 - 1) * broad)
				U.append(Vector2(u, e))
				C.append(luck)
			if k < 7:
				I.append_array([n0 + k * 2, n0 + k * 2 + 1, n0 + k * 2 + 2, n0 + k * 2 + 1, n0 + k * 2 + 3, n0 + k * 2 + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_TEX_UV] = U
	arr[Mesh.ARRAY_COLOR] = C
	arr[Mesh.ARRAY_INDEX] = I
	var m := one[0].mesh as ArrayMesh
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


## The ring of fire: laid out once for the way he looks, in the plane that stands across the beam, a little open towards the enemy; the fire on it runs by itself.
func _ring(left: float) -> void:
	var gone := clampf((left - 0.033) / 0.30, 0.0, 1.0)
	var on := t > -0.667 and gone < 1.0
	for back in 2:
		ring[back].visible = on
	if not on:
		return
	if _ring_way.distance_to(axis) > 0.01:
		_ring_way = axis
		var face := (axis + EYE * 0.45 * (1.0 - absf(axis.dot(EYE)))).normalized()      # (from the side it would only be a line: it turns towards us a little)
		var up := face.cross(EYE).normalized()
		if up.length() < 0.5:
			up = over
		if screen(up).y > 0.0:
			up = -up
		var to_us := face.cross(up).normalized()
		if to_us.dot(EYE) < 0.0:
			to_us = -to_us
		var P := []
		for i in 73:
			var deg := TAU * i / 72.0
			var out := (-up * cos(deg) + to_us * sin(deg))
			P.append([i / 72.0, screen(out * RING), screen(out * 0.914 + face * 0.407) * BROAD, sin(deg)])
		var parts := [[], []]
		_split(P, parts)
		for back in 2:
			_lay(ring[back], parts[back])
	var mid := along(AHEAD + _at(SLIDE, t), 0.0)
	var much := _at(SIZE, t if left <= 0.0 else 1.80 + left) if t < 1.767 or left > 0.0 else 1.0
	for back in 2:
		ring[back].position = mid
		ring[back].scale = Vector2.ONE * much
		_tell(ring[back], {"now": t, "there": clampf((t + 0.667) / 0.233, 0.0, 1.0), "gone": gone})


## Ribbons, one after the other at three places (five when it goes far): each is one of Lofi's swipes that runs round the ray and burns out.
func _wind() -> void:
	var stop := strike.y - strike.x - 0.10
	for i in TRACKS.size():
		var born: float = float(TRACKS[i][1]) + ROUND * _next[i]
		var place := float(TRACKS[i][0]) * minf(reach() / USUAL, 1.0)
		if t >= born and born < stop and (i < 3 or place + 1.9 < reach()):
			_next[i] += 1
			_ribbon(place, born, (i + _next[i]) % 2 == 0)
	for r: Array in ribbons:
		var age := t - float(r[2])
		var over_ := age > RUNS + float(r[3])
		for k in 2:
			r[k].position = screen(h)
			if over_:
				r[k].queue_free()
			else:
				_tell(r[k], {"now": age})
	ribbons = ribbons.filter(func(r: Array) -> bool: return not r[0].is_queued_for_deletion())


func _ribbon(from: float, born: float, black: bool) -> void:
	var a0 := -46.0 + rng.randf_range(-14, 14)
	var a1 := 262.0 + rng.randf_range(-10, 20)
	var start := from + rng.randf_range(-0.12, 0.12)
	var run := rng.randf_range(2.1, 2.6) * minf(reach() / USUAL, 1.0)
	var broad := rng.randf_range(0.27, 0.35)
	var where := []
	var length := 0.0
	for i in 49:
		var u := i / 48.0
		var deg := deg_to_rad(lerpf(a0, a1, u))
		var out := -over * cos(deg) + near * sin(deg)
		where.append([axis * (start + run * u) + out * (0.72 + 0.24 * pow(sin(PI * u), 0.8)), out, sin(deg)])
		if i:
			length += (where[i][0] as Vector3).distance_to(where[i - 1][0])
	var P := []
	for i in 49:
		var go: Vector3 = ((where[mini(i + 1, 48)][0] as Vector3) - (where[maxi(i - 1, 0)][0] as Vector3)).normalized()
		var out: Vector3 = where[i][1]
		var side := out.cross(go).normalized()
		if side.dot(axis) < 0.0:
			side = -side
		P.append([i / 48.0, screen(where[i][0]), screen((side * 0.94 - out * 0.34) * broad), where[i][2]])      # its bright edge ahead, its flames trail back and stand off a little
	var parts := [[], []]
	_split(P, parts)
	var luck := rng.randf()
	var life := rng.randf_range(0.33, 0.42)
	var both := []
	for k in 2:
		var n := _mesh(RIBBON, {"seed": luck, "far": length, "life": life, "dark": rng.randf_range(0.30, 0.42) if black else rng.randf_range(0.02, 0.12)})
		_lay(n, parts[k])
		holder.add_child(n)
		holder.move_child(n, ray.get_index() if k == 0 else ring[1].get_index())
		both.append(n)
	ribbons.append([both[0], both[1], born, life])


## Points [how far 0..1, where, half its width, towards us?] -> what lies behind the beam and what lies before it.
static func _split(P: Array, parts: Array) -> void:
	for i in P.size() - 1:
		parts[1 if float(P[i][3]) + float(P[i + 1][3]) > 0.0 else 0].append([P[i], P[i + 1]])


static func _lay(n: MeshInstance2D, bits: Array) -> void:
	var m := n.mesh as ArrayMesh
	m.clear_surfaces()
	if bits.is_empty():
		return
	var V := PackedVector2Array()
	var U := PackedVector2Array()
	var I := PackedInt32Array()
	for b: Array in bits:
		var k := V.size()
		for p: Array in b:
			V.append((p[1] as Vector2) - (p[2] as Vector2))
			V.append((p[1] as Vector2) + (p[2] as Vector2))
			U.append(Vector2(p[0], 0.0))
			U.append(Vector2(p[0], 1.0))
		I.append_array([k, k + 1, k + 3, k, k + 3, k + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_TEX_UV] = U
	arr[Mesh.ARRAY_INDEX] = I
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


## The moment it hits Lofi's slam bursts open, big, with its crack in the ground, and snow flies as long as it burns.
func _burst() -> void:
	if ending() > 0.0 or t < flight() - 0.01 + 0.13 * _bursts:
		return
	var spot := at + foot()
	if _bursts == 0:
		BLAST.strike(world, spot, fw, px, 1.15 * lerpf(0.75, 1.0, smoothstep(1.7, 3.0, long)), {}, Vector3(2.3, 2.1, 1.6))
	Fx.dust(world, spot + Vector2(rng.randf_range(-70, 70), rng.randf_range(-24, 24)), Vector2(fw.x, fw.y * ISO).rotated(rng.randf_range(-1.6, 1.6)), 2, 2.1, 0.5)
	_bursts += 1


## Its light on the floor, all the way.
class Glow extends Node2D:
	var beam

	func _draw() -> void:
		var w: float = beam.wide()
		var ends := Vector2(beam.goal.x, beam.goal.y).length()
		var to: Vector2 = Vector2(beam.fw.x, beam.fw.y * ISO) * ends * beam.px
		if w > 0.02:
			var side: Vector2 = Vector2(-beam.fw.y, beam.fw.x * ISO) * beam.px
			var from: Vector2 = to * ((beam.chest.y + AWAY + 0.3) / maxf(ends, 0.1))
			var full := Color(0.05, 0.62, 0.42, 0.34 * minf(w, 1.0) * smoothstep(2.4, 4.0, ends))
			var none := Color(0.05, 0.62, 0.42, 0.0)
			for s: float in [-1.0, 1.0]:
				draw_polygon(PackedVector2Array([from, to, to + side * s * 1.5, from + side * s * 0.7]), PackedColorArray([full * Color(1, 1, 1, 0.45), full, none, none]))

## The bolt that jumps along the ray, a few that jump from its beginning (to the sides and ahead, never back to him), what flies in before the shot and what flies off at the shot and at the end.
class Bolts extends Node2D:
	var beam
	var ways: Array = []                    ## [points, half as thick]
	var flecks: Array = []                  ## what flies in: [angle, from, begins, lasts]
	var smears: Array = []                  ## dark strokes that wind themselves in: [angle, from, how far round, begins, lasts, half as wide]
	var splinters: Array = []               ## what flies off at the shot: [angle from the way of the beam, from, how long, half as thick, colour]
	var embers: Array = []                  ## what stays in the air when it is gone: [how far along, beside, drifts, lasts, size]

	func _init() -> void:
		var r := RandomNumberGenerator.new()
		r.randomize()
		for i in 34:
			flecks.append([r.randf_range(0, TAU), r.randf_range(0.55, 1.05), r.randf_range(-1.0, -0.25), r.randf_range(0.20, 0.30)])
		for i in 13:
			smears.append([r.randf_range(0, TAU), r.randf_range(0.42, 0.75), deg_to_rad(r.randf_range(95, 165)), lerpf(-0.98, -0.33, i / 12.0), r.randf_range(0.40, 0.53), r.randf_range(0.035, 0.07)])
		for i in 46:
			var a := deg_to_rad(r.randf_range(-102, 102))
			var far := 1.55 + 1.15 * maxf(cos(a), 0.0) + 0.75 * pow(absf(sin(a)), 3.0)
			splinters.append([a, r.randf_range(0.55, 1.15) * far, r.randf_range(0.4, 1.3), r.randf_range(0.012, 0.045), [INK, INK, Color(0.0, 0.36, 0.30), Color(0.10, 0.84, 0.46), Color(1.0, 1.0, 0.96)][r.randi() % 5]])
		for i in 54:
			embers.append([r.randf(), r.randfn(0.0, 0.07), Vector2(r.randf_range(-24, 24), r.randf_range(-46, -6)), r.randf_range(0.28, 0.55), r.randf_range(7.0, 16.0)])

	func roll() -> void:
		var r: RandomNumberGenerator = beam.rng
		ways.clear()
		if beam.wide() > 0.3:
			var P: Array[Vector2] = [Vector2(r.randf_range(0.8, 1.2), 0.0)]
			var k := 1.0 if r.randf() < 0.5 else -1.0
			var long_: float = beam.reach()
			while P[-1].x < long_ - 1.0:
				var from := P[-1].x
				var a := k * r.randf_range(0.44, 0.58)
				var f := r.randf_range(0.75, 1.05)
				for q: Vector2 in [Vector2(0.42, 0.62), Vector2(0.90, 0.98), Vector2(1.12, 1.0), Vector2(1.18, 0.44), Vector2(1.36, 0.52), Vector2(1.41, -0.22), Vector2(1.72, -0.80), Vector2(1.88, -1.04), Vector2(1.98, -0.42), Vector2(2.70, -0.10), Vector2(3.10, 0.0)]:
					if from + f * q.x < long_:
						P.append(Vector2(from + f * q.x, q.y * a + r.randf_range(-0.03, 0.03)))
				if r.randf() < 0.6:
					k = -k
			ways.append([_crook(P.map(func(p: Vector2) -> Vector2: return beam.along(p.x, p.y)), r, 0.10), 4.3])
		if beam.t > -0.90 and beam.ending() < 0.12 and not (beam.t > -0.09 and beam.t < 0.066):
			var grown: float = clampf((beam.t + 0.95) / 0.7, 0.4, 1.0)
			var side := 1.0 if r.randf() < 0.5 else -1.0
			for i in 2 if beam.t > 0.0 else 3:
				var u: Vector2 = beam.way().rotated(deg_to_rad((side if i % 2 == 0 else -side) * (r.randf_range(48, 100) if i < 2 else r.randf_range(10, 40))))
				var v := u.orthogonal() * (1.0 if r.randf() < 0.5 else -1.0)
				var far: float = (r.randf_range(0.70, 1.10) if beam.t > 0.0 else r.randf_range(0.35, 0.72) * grown) * beam.px
				var m: Vector2 = beam.heart()
				ways.append([_crook([m + u * 0.22 * far, m + (u * 0.38 + v * 0.10) * far, m + (u * 0.50 - v * 0.10) * far, m + (u * 0.72 + v * r.randf_range(0.04, 0.18)) * far, m + (u + v * r.randf_range(-0.2, 0.2)) * far], r, 0.22), (4.0 if beam.t > 0.0 else 2.8) * grown])

	func _draw() -> void:
		var t: float = beam.t
		var m: Vector2 = beam.heart()
		if t < 0.0:
			for s: Array in smears:
				_smear(m, s, (t - float(s[3])) / float(s[4]))
			for f: Array in flecks:
				var q := (t - float(f[2])) / float(f[3])
				if q > 0.0 and q < 1.0:
					var u := Vector2.from_angle(f[0])
					_diamond(m + u * lerpf(f[1], 0.12, q * q) * beam.px, float(f[0]) + PI * 0.5, 30.0 * (0.35 + 0.65 * q) * (1.0 - smoothstep(0.8, 1.0, q)))
		elif t < 0.10:
			var w: Vector2 = beam.way()
			for i in splinters.size():
				if t < 0.067 and i % 2:
					continue
				var s: Array = splinters[i]
				var u: Vector2 = w.rotated(s[0])
				var a: Vector2 = m + u * (float(s[1]) + 2.6 * (t - 0.067)) * beam.px
				var b: Vector2 = a + u * float(s[2]) * beam.px
				var v: Vector2 = u.orthogonal() * float(s[3]) * beam.px * (1.0 if t >= 0.067 else 0.5)
				draw_colored_polygon(PackedVector2Array([a, a.lerp(b, 0.45) + v, b, a.lerp(b, 0.45) - v]), s[4])
		for w: Array in ways:
			_strand(w[0], float(w[1]) + 2.4, Color(0.0, 0.16, 0.18))
			_strand(w[0], float(w[1]), Color(1.0, 1.0, 0.97))
		var left: float = beam.ending()
		if left > 0.08:
			for e: Array in embers:
				var q := (left - 0.08) / float(e[3])
				if q < 1.0:
					_diamond(beam.along(float(e[0]) * beam.reach(), e[1]) + (e[2] as Vector2) * q * float(e[3]) * 2.0, (e[2] as Vector2).angle() + PI * 0.5, float(e[4]) * (1.0 - q))

	func _diamond(p: Vector2, a: float, big: float) -> void:
		if big < 1.0:
			return
		draw_set_transform(p, a, Vector2.ONE)
		var box := Rect2(-big * 0.13, -big * 0.5, big * 0.26, big)
		draw_texture_rect(SLASH.tex["diamond"], box.grow(1.6), false, Color(0.0, 0.30, 0.26))
		draw_texture_rect(SLASH.tex["diamond"], box, false, Color(0.86, 1.0, 0.90))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## One dark stroke on its way in: its head runs ahead, its tail follows, thick in the middle.
	func _smear(m: Vector2, s: Array, q: float) -> void:
		if q <= 0.0 or q >= 1.0:
			return
		var tip := 1.0 - pow(1.0 - minf(q / 0.55, 1.0), 2.0)
		var tail := pow(clampf((q - 0.12) / 0.88, 0.0, 1.0), 0.8)
		var a := PackedVector2Array()
		var b := PackedVector2Array()
		for i in 13:
			var u := i / 12.0
			var x := lerpf(tail, tip, u)
			var e := Vector2.from_angle(float(s[0]) - float(s[2]) * x)
			var r := float(s[1]) * pow(1.0 - x, 1.2) + 0.20
			var half := float(s[5]) * pow(sin(PI * clampf(u, 0.0, 1.0)), 0.7) * (1.0 - 0.5 * q)
			a.append(m + e * (r + half) * beam.px)
			b.append(m + e * (r - half) * beam.px)
		for i in 12:
			draw_colored_polygon(PackedVector2Array([a[i], a[i + 1], b[i + 1], b[i]]), INK if int(float(s[0]) * 10.0) % 3 else Color(0.0, 0.36, 0.30))

	## One bolt: broken once more between its points, never even, and it runs out sharp.
	func _strand(P: Array, thick: float, c: Color) -> void:
		var n := P.size()
		for i in n - 1:
			var a: Vector2 = P[i]
			var b: Vector2 = P[i + 1]
			if a.distance_squared_to(b) < 1.0:
				continue
			var k := (b - a).normalized().orthogonal()
			var wa := _fat(i, n) * thick
			var wb := _fat(i + 1, n) * thick
			var d := (b - a).normalized()
			draw_colored_polygon(PackedVector2Array([a - k * wa - d * wa * 0.5, a + k * wa - d * wa * 0.5, b + k * wb + d * wb * 0.5, b - k * wb + d * wb * 0.5]), c)

	static func _fat(i: int, n: int) -> float:
		var u := float(i) / (n - 1)
		return (0.30 + 0.70 * pow(sin(PI * clampf(u, 0.05, 1.0)), 0.6)) * (1.0 + 0.32 * sin(i * 5.3)) * (1.0 if u < 0.97 else 0.12)

	## Between two points one more, a little off the straight way.
	static func _crook(P: Array, r: RandomNumberGenerator, off: float) -> Array:
		var Q := [P[0]]
		for i in P.size() - 1:
			var a: Vector2 = P[i]
			var b: Vector2 = P[i + 1]
			Q.append(a.lerp(b, r.randf_range(0.35, 0.65)) + (b - a).orthogonal() * r.randf_range(-off, off))
			Q.append(b)
		return Q
