class_name CutoutView
extends Node2D
## One drawn view of a cut-out character.
## - Joints: an invisible Node2D tree that the AnimationPlayer moves.
## - Sprites: flat list of Sprite2D in draw order (back to front), so any part can sit in front of
##   or behind any other part without z_index (z_index would break the world's Y-sort).
## Each frame every sprite copies the transform of its joint.
## On top of the animation:
## - Cloth mesh (the cape): the cape image is cut into rows on a bendable mesh hung from a simulated
##   rope. The top rows stay on the shoulders; lower rows lag, sway and stream back with the air the
##   character moves through, so the cape bends and waves instead of turning like a board.
## - Cloth springs (the small front flaps): each swings on a spring driven by the character's speed.
## - Sword smear: while `trail_active`, a crescent is drawn along the path of the blade.
## - footstep(): called by the run animation (method track) on each foot contact.

signal stepped(foot: String)

## Sprite name -> joint path (relative to Joints), filled in by tools/build_scenes.gd.
@export var links: Dictionary = {}
## Sprite name -> its own scale on top of the joint transform.
@export var part_scales: Dictionary = {}
## Joint name -> [how much speed bends it (rad per px/s), stiffness, damping, max angle].
@export var cloth: Dictionary = {
	"FlapA": [0.0008, 110.0, 9.0, 0.8],
	"FlapB": [0.0008, 95.0, 8.0, 0.8],
	"Back": [0.00012, 170.0, 6.0, 0.3],  # the greatsword on his back rattles as he moves
}
## Joint that leans into speed changes: forward when Lofi speeds up, back when he skids to a stop.
@export var lean_joint := "Torso"
@export var lean_per_accel := 0.000032  ## radians per (view px / s^2) of forward acceleration
## Sprite name -> [rows, gravity, air drag, pull to rest at the top, at the bottom, pinned rows].
@export var cloth_meshes: Dictionary = {
	"cape": [12, 1600.0, 3.5, 0.30, 0.015, 2],
}
## Sprite that holds the blade, for the smear.
@export var sword_sprite := "greatsword_hand"

const SUBSTEP := 1.0 / 120.0
const SMEAR_LIFE := 0.2

var is_ghost := false       ## afterimage copies: no physics, no smear
var expression := "sleepy"  ## face shown: head_<expression> if this view has it, else the base head
var trail_active := false

var _pairs: Array = []
var _joint_extra := {}      ## joint node -> extra rotation from cloth springs
var _cloth_state := {}      ## joint node -> [angle, angular velocity, params]
var _meshes: Array = []     ## cloth mesh states (see _make_mesh)
var _body: CharacterBody2D
var _trail: Polygon2D
var _trail_pts: Array = []  ## [[base, tip, age, shoulder], ...] newest last, in view space
var _sword: Sprite2D
var _sword_shoulder: Node2D  ## the swing turns around this joint (the sword hand's grandparent)
var _accum := 0.0
var _lean_node: Node2D
var _lean := 0.0
var _lean_vel := 0.0
var _prev_vx := 0.0


func _ready() -> void:
	process_priority = 100  # after the AnimationPlayer has moved the joints this frame
	if is_ghost:  # a still copy: keep the pose it was copied with, drop the smear
		set_process(false)
		var old_trail := get_node_or_null("SwordTrail")
		if old_trail:
			old_trail.queue_free()
		return
	var joints: Node2D = $Joints
	for sprite_name in links:
		var sprite: Sprite2D = get_node("Sprites/" + str(sprite_name))
		var joint: Node2D = joints.get_node(str(links[sprite_name]))
		var s: Vector2 = part_scales.get(sprite_name, Vector2.ONE)
		_pairs.append([sprite, joint, s])
	for jname in cloth:
		var j := joints.find_child(str(jname), true, false) as Node2D
		if j:
			_cloth_state[j] = [0.0, 0.0, cloth[jname]]
			_joint_extra[j] = 0.0
	_lean_node = joints.find_child(lean_joint, true, false) as Node2D
	if _lean_node:
		_joint_extra[_lean_node] = 0.0
	var n := get_parent()
	while n and not n is CharacterBody2D:
		n = n.get_parent()
	_body = n as CharacterBody2D
	_sword = get_node_or_null("Sprites/" + sword_sprite)
	if links.has(sword_sprite):
		_sword_shoulder = joints.get_node(str(links[sword_sprite])).get_parent().get_parent() as Node2D
	_trail = Polygon2D.new()
	_trail.name = "SwordTrail"
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/fx/slash_trail.gdshader")
	var noise := NoiseTexture2D.new()
	noise.seamless = true
	noise.width = 256
	noise.height = 256
	var fnl := FastNoiseLite.new()
	fnl.frequency = 0.02
	noise.noise = fnl
	mat.set_shader_parameter("noise_texture", noise)
	_trail.material = mat
	# Polygon2D only passes UVs to its shader when it has a texture: a 1x1 white one keeps them as-is.
	var white := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	_trail.texture = ImageTexture.create_from_image(white)
	add_child(_trail)  # last child: drawn over the body, like a smear frame
	_sync()
	set_expression(expression)
	for sprite_name in cloth_meshes:
		if has_node("Sprites/" + str(sprite_name)):
			_meshes.append(_make_mesh(str(sprite_name)))


func _process(delta: float) -> void:
	_update_cloth(delta)
	_sync()
	_update_meshes(delta)
	_update_trail(delta)


func footstep(foot: String) -> void:
	if visible and not is_ghost:
		stepped.emit(foot)


## Air flowing past the character, in this view's own units and facing (mirroring included).
func _wind() -> Vector2:
	if _body == null:
		return Vector2.ZERO
	var w := -global_transform.affine_inverse().basis_xform(_body.velocity)
	w.y *= 0.35  # moving up or down the screen is mostly towards or away from the camera
	return w.limit_length(1100.0)


# --- Cloth springs (front flaps) ------------------------------------------------------------------

func _update_cloth(delta: float) -> void:
	if delta <= 0.0:
		return
	if _lean_node and _body:
		var vx := global_transform.affine_inverse().basis_xform(_body.velocity).x
		var target := clampf((vx - _prev_vx) / delta * lean_per_accel, -0.22, 0.24)
		_prev_vx = vx
		_lean_vel += ((target - _lean) * 90.0 - _lean_vel * 12.0) * delta
		_lean += _lean_vel * delta
		_joint_extra[_lean_node] = _lean
	var speed := _body.velocity.length() if _body else 0.0
	var t := Time.get_ticks_msec() / 1000.0
	for j in _cloth_state:
		var st: Array = _cloth_state[j]
		var p: Array = st[2]
		var target := minf(speed * float(p[0]), float(p[3]))
		target += sin(t * 17.0 + float(p[1])) * 0.05 * clampf(speed / 360.0, 0.0, 1.0)
		var acc := (target - float(st[0])) * float(p[1]) - float(st[1]) * float(p[2])
		st[1] = float(st[1]) + acc * delta
		st[0] = clampf(float(st[0]) + float(st[1]) * delta, -0.5, float(p[3]))
		_joint_extra[j] = st[0]


# --- Cloth mesh (cape) ----------------------------------------------------------------------------

func _make_mesh(sprite_name: String) -> Dictionary:
	var sprite: Sprite2D = get_node("Sprites/" + sprite_name)
	var pair: Array = []
	for p in _pairs:
		if p[0] == sprite:
			pair = p
	var cfg: Array = cloth_meshes[sprite_name]
	var rows: int = cfg[0]
	var tex_size := sprite.texture.get_size()
	var poly := Polygon2D.new()
	poly.name = sprite_name + "_cloth"
	poly.texture = sprite.texture
	poly.texture_filter = sprite.texture_filter
	var uv := PackedVector2Array()
	var polys: Array = []
	for i in rows + 1:
		var v := tex_size.y * i / rows
		uv.append(Vector2(0, v))
		uv.append(Vector2(tex_size.x, v))
	for i in rows:
		polys.append(PackedInt32Array([2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2]))
	poly.uv = uv
	poly.polygon = uv  # replaced every frame
	poly.polygons = polys
	var sprites: Node = sprite.get_parent()
	sprites.add_child(poly)
	sprites.move_child(poly, sprite.get_index())  # same place in the draw order
	sprite.visible = false
	var m := {"sprite": sprite, "joint": pair[1], "scale": pair[2], "poly": poly, "cfg": cfg,
		"tex": tex_size, "pts": [], "prev": [], "len": []}
	var rest := _mesh_rest(m)
	m["pts"] = rest.duplicate()
	m["prev"] = rest.duplicate()
	for i in rows:
		m["len"].append((rest[i + 1] as Vector2).distance_to(rest[i]))
	_mesh_draw(m, rest)
	return m


## Where each row's centre hangs when the cape is at rest (from the animated joint), in view space.
func _mesh_rest(m: Dictionary) -> Array:
	var sprite: Sprite2D = m["sprite"]
	var t := _joint_to_view(m["joint"], $Joints) * Transform2D(0.0, m["scale"], 0.0, Vector2.ZERO)
	var rows: int = m["cfg"][0]
	var pivot := -sprite.offset
	var out: Array = []
	for i in rows + 1:
		var y: float = m["tex"].y * i / rows
		out.append(t * Vector2(0, y - pivot.y))
	m["xf"] = t
	return out


func _update_meshes(delta: float) -> void:
	if _meshes.is_empty():
		return
	_accum = minf(_accum + delta, 0.1)
	var wind := _wind()
	var gravity := Vector2(0, 1)
	while _accum >= SUBSTEP:
		_accum -= SUBSTEP
		for m in _meshes:
			var rest := _mesh_rest(m)
			var cfg: Array = m["cfg"]
			var rows: int = cfg[0]
			var pinned: int = cfg[5]
			var pts: Array = m["pts"]
			var prev: Array = m["prev"]
			for i in rows + 1:
				if i < pinned:
					pts[i] = rest[i]
					prev[i] = rest[i]
					continue
				var p: Vector2 = pts[i]
				var vel := (p - (prev[i] as Vector2)) / SUBSTEP
				var acc := gravity * float(cfg[1]) + (wind - vel) * float(cfg[2])
				prev[i] = p
				pts[i] = p + vel * SUBSTEP * 0.985 + acc * SUBSTEP * SUBSTEP  # Verlet step with a little damping
			for _iter in 4:
				for i in rows:
					var a: Vector2 = pts[i]
					var b: Vector2 = pts[i + 1]
					var d := b - a
					var dist := d.length()
					if dist < 0.001:
						continue
					var diff: float = (dist - float(m["len"][i])) / dist
					if i + 1 < pinned:
						continue
					if i < pinned:
						pts[i + 1] = b - d * diff
					else:
						pts[i] = a + d * diff * 0.5
						pts[i + 1] = b - d * diff * 0.5
			# keep its drawn shape: each row is pulled a little towards where it hangs at rest
			for i in range(pinned, rows + 1):
				var k := lerpf(float(cfg[3]), float(cfg[4]), float(i) / rows)
				pts[i] = (pts[i] as Vector2).lerp(rest[i], k)
	for m in _meshes:
		_mesh_draw(m, m["pts"])


## Turn the rope into a strip of quads: each row keeps the cape's width, turned to follow the rope.
func _mesh_draw(m: Dictionary, pts: Array) -> void:
	var t: Transform2D = m["xf"]
	var sprite: Sprite2D = m["sprite"]
	var pivot := -sprite.offset
	var w: float = m["tex"].x
	var across := t.basis_xform(Vector2(1, 0))
	var down := t.basis_xform(Vector2(0, 1)).normalized()
	var rows: int = m["cfg"][0]
	var verts := PackedVector2Array()
	for i in rows + 1:
		var a: Vector2 = pts[maxi(i - 1, 0)]
		var b: Vector2 = pts[mini(i + 1, rows)]
		var dir := (b - a).normalized() if a.distance_to(b) > 0.01 else down
		var ang := down.angle_to(dir)
		var ax := across.rotated(ang)
		var c: Vector2 = pts[i]
		verts.append(c + ax * (0.0 - pivot.x))
		verts.append(c + ax * (w - pivot.x))
	(m["poly"] as Polygon2D).polygon = verts


# --- Sprites follow joints ------------------------------------------------------------------------

func _sync() -> void:
	var joints: Node2D = get_node_or_null("Joints")
	if joints == null:
		return
	for p in _pairs:
		var t := _joint_to_view(p[1], joints)
		(p[0] as Sprite2D).transform = t * Transform2D(0.0, p[2], 0.0, Vector2.ZERO)


func _joint_to_view(joint: Node2D, joints: Node2D) -> Transform2D:
	var t := Transform2D.IDENTITY
	var n: Node = joint
	while n != joints:
		var local := (n as Node2D).transform
		if _joint_extra.has(n):
			local = local * Transform2D(float(_joint_extra[n]), Vector2.ZERO)
		t = local * t
		n = n.get_parent()
	return t


# --- Sword smear ----------------------------------------------------------------------------------

func _update_trail(delta: float) -> void:
	if _trail == null or _sword == null:
		return
	_sword.modulate = Color(1.6, 2.2, 1.6) if trail_active else Color.WHITE  # the blade flares mid-swing
	for s in _trail_pts:
		s[2] = float(s[2]) + delta
	if trail_active:
		var tex_size := _sword.texture.get_size()
		var pivot_y := -_sword.offset.y
		var tip_local := _sword.offset + Vector2(tex_size.x * 0.5, pivot_y + (tex_size.y - pivot_y) * 1.15)
		var base_local := _sword.offset + Vector2(tex_size.x * 0.5, pivot_y + (tex_size.y - pivot_y) * 0.08)
		var shoulder := _joint_to_view(_sword_shoulder, $Joints).origin if _sword_shoulder else Vector2.ZERO
		_trail_pts.append([_sword.transform * base_local, _sword.transform * tip_local, 0.0, shoulder])
	while not _trail_pts.is_empty() and float(_trail_pts[0][2]) > SMEAR_LIFE:
		_trail_pts.pop_front()
	if _trail_pts.size() < 2:
		_trail.polygon = PackedVector2Array()
		return
	# A fast swing moves a long way between two frames, so fill in the arc between samples by
	# turning around the shoulder: the smear becomes a smooth crescent instead of a bent band.
	var dense: Array = []
	for i in _trail_pts.size():
		var s1: Array = _trail_pts[i]
		if i == 0:
			dense.append(s1)
			continue
		var s0: Array = _trail_pts[i - 1]
		for k in range(1, 7):
			var f := k / 6.0
			var c: Vector2 = (s0[3] as Vector2).lerp(s1[3], f)
			dense.append([_arc_point(s0[0], s1[0], s0[3], s1[3], c, f), _arc_point(s0[1], s1[1], s0[3], s1[3], c, f),
				lerpf(s0[2], s1[2], f), c])
	# A strip of quads, oldest to newest: each sample gives an outer point (the blade tip) and an
	# inner point (near the hilt). UVs feed slash_trail.gdshader: x = age, y = inner (0) to outer (1).
	# The shader does the look: white-hot rim, the body thinning down the trail, torn edges.
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var quads: Array = []
	var n := dense.size()
	for i in n:
		var s: Array = dense[i]
		var age := clampf(float(s[2]) / SMEAR_LIFE, 0.0, 1.0)
		pts.append(s[1])
		uvs.append(Vector2(age, 1.0))
		pts.append((s[1] as Vector2).lerp(s[0], 0.5))  # the outer half of the blade, towards the tip
		uvs.append(Vector2(age, 0.0))
		if i > 0:
			quads.append(PackedInt32Array([2 * i - 2, 2 * i - 1, 2 * i + 1, 2 * i]))
	_trail.polygon = pts
	_trail.uv = uvs
	_trail.polygons = quads


## A point between two smear samples, swung around the shoulder (angle and radius blended).
func _arc_point(p0: Vector2, p1: Vector2, c0: Vector2, c1: Vector2, c: Vector2, f: float) -> Vector2:
	var a0 := (p0 - c0).angle()
	var a1 := (p1 - c1).angle()
	var r := lerpf((p0 - c0).length(), (p1 - c1).length(), f)
	return c + Vector2.from_angle(a0 + wrapf(a1 - a0, -PI, PI) * f) * r


## Greatsword on the back (false) or in both hands (true).
func set_sword_drawn(drawn: bool) -> void:
	var back := get_node_or_null("Sprites/greatsword_back") as CanvasItem
	var hand := get_node_or_null("Sprites/greatsword_hand") as CanvasItem
	if back:
		back.visible = not drawn
	if hand:
		hand.visible = drawn


## Show one face: head_<face_name> (ChatGPT expressions sheet) if this view has it, else the base head.
## The blink head is separate: the idle animation flashes it on top for a moment.
func set_expression(face_name: String) -> void:
	expression = face_name
	var sprites := get_node_or_null("Sprites")
	if sprites == null:
		return
	var target := "head_" + face_name
	var has_target := sprites.has_node(target)
	for c in sprites.get_children():
		var n := String(c.name)
		if n == "head":
			(c as CanvasItem).visible = not has_target
		elif n.begins_with("head_") and n != "head_blink":
			(c as CanvasItem).visible = n == target
