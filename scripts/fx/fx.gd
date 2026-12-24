class_name Fx
extends RefCounted
## Small code-drawn effects: dust puffs, dash streaks and hit bursts.
## Each effect is a short-lived node added to the world (so it stays where it was spawned while the
## character moves on) and frees itself when its tween ends.
## Placeholders until the ChatGPT effects sheet (CHARACTER_DESIGN 9d) gives ink-style drawings.

const SNOW := Color(0.88, 0.91, 0.96, 0.85)
const SNOW_SHADE := Color(0.70, 0.76, 0.86, 0.75)
const SPARK := Color(0.85, 1.0, 0.88, 1.0)


static func _circle(r: float, steps := 10) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps:
		var a := TAU * i / steps
		pts.append(Vector2(cos(a), sin(a) * 0.6) * r)  # flattened: puffs sit on the floor
	return pts


## A cluster of snow puffs at a point on the floor.
## dir: the way the puffs drift (screen space). count/size scale the effect. Draws just behind
## whatever stands at feet_pos (the world Y-sorts, so the effect sits 1 px higher).
static func dust(world: Node, feet_pos: Vector2, dir := Vector2.ZERO, count := 3, size := 1.0, life := 0.38) -> void:
	if world == null:
		return
	var root := Node2D.new()
	root.position = feet_pos + Vector2(0, -1)
	world.add_child(root)
	var tween := root.create_tween().set_parallel(true)
	for i in count:
		var p := Polygon2D.new()
		p.polygon = _circle(randf_range(7.0, 12.0) * size)
		p.color = SNOW if i % 2 == 0 else SNOW_SHADE
		p.position = Vector2(randf_range(-8, 8), randf_range(-3, 2)) * size
		p.scale = Vector2(0.4, 0.4)
		root.add_child(p)
		var drift := dir * randf_range(14.0, 30.0) * size + Vector2(randf_range(-10, 10), randf_range(-14, -4)) * size
		var t := life * randf_range(0.8, 1.2)
		tween.tween_property(p, "position", p.position + drift, t).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.tween_property(p, "scale", Vector2.ONE * randf_range(1.2, 1.7), t).set_ease(Tween.EASE_OUT)
		tween.tween_property(p, "modulate:a", 0.0, t).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(root.queue_free)


## Speed lines left behind a dash: a few thin streaks along the motion that shrink and fade.
static func streaks(world: Node, pos: Vector2, dir: Vector2, color := Color(0.75, 1.0, 0.82, 0.8)) -> void:
	if world == null or dir == Vector2.ZERO:
		return
	var d := dir.normalized()
	var side := Vector2(-d.y, d.x)
	for i in 5:
		var line := Line2D.new()
		var off := side * randf_range(-30, 30) + Vector2(0, randf_range(-120, -15))
		var length := randf_range(80, 170)
		line.points = PackedVector2Array([off, off - d * length])
		line.width = randf_range(2.5, 4.5)
		line.default_color = color
		line.position = pos                        # (sorted with him: behind a rock they are hidden like him)
		world.add_child(line)
		var tween := line.create_tween().set_parallel(true)
		tween.tween_property(line, "modulate:a", 0.0, 0.18)
		tween.tween_property(line, "position", pos - d * 30.0, 0.18)
		tween.chain().tween_callback(line.queue_free)


## Hit burst: a white star that pops and fades, plus sparks flying out.
static func hit_burst(world: Node, pos: Vector2, dir: Vector2) -> void:
	if world == null:
		return
	var root := Node2D.new()
	root.position = pos
	root.z_index = 2
	world.add_child(root)
	var star := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16 + randf_range(-0.08, 0.08)
		var r := 34.0 if i % 2 == 0 else 10.0
		pts.append(Vector2(cos(a), sin(a)) * r * randf_range(0.7, 1.3))
	star.polygon = pts
	star.color = Color(1, 1, 1, 0.95)
	star.scale = Vector2(0.3, 0.3)
	star.rotation = randf() * TAU
	root.add_child(star)
	var tween := root.create_tween().set_parallel(true)
	tween.tween_property(star, "scale", Vector2(1.2, 1.2), 0.07).set_ease(Tween.EASE_OUT)
	tween.tween_property(star, "modulate:a", 0.0, 0.16).set_delay(0.05)
	var d := dir.normalized() if dir != Vector2.ZERO else Vector2.RIGHT
	for i in 7:
		var spark := Line2D.new()
		var a := d.angle() + randf_range(-1.0, 1.0)
		var v := Vector2(cos(a), sin(a))
		spark.points = PackedVector2Array([Vector2.ZERO, v * randf_range(10, 22)])
		spark.width = 2.0
		spark.default_color = SPARK
		root.add_child(spark)
		var dist := randf_range(40, 80)
		tween.tween_property(spark, "position", v * dist, 0.2).set_ease(Tween.EASE_OUT)
		tween.tween_property(spark, "modulate:a", 0.0, 0.2).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(root.queue_free)


## Air pushed aside by a running body: two curved white wisps peeling off behind him, at body
## height. Only for runs that cross the screen: running straight up or down, the wisps would line up
## with his body and read as scratches.
static func air(world: Node, pos: Vector2, dir: Vector2) -> void:
	if world == null or dir == Vector2.ZERO or absf(dir.normalized().x) < 0.4:
		return
	var d := dir.normalized()
	var side := Vector2(-d.y, d.x)
	for i in 2:
		var line := Line2D.new()
		var h := randf_range(-110, -50)
		var start := -d * 34.0 + side * randf_range(-12, 12) + Vector2(0, h)
		var pts := PackedVector2Array()
		var bend := randf_range(-14, 14)
		for k in 6:
			var t := k / 5.0
			pts.append(start - d * t * 70.0 + Vector2(0, sin(t * PI) * bend))
		line.points = pts
		line.width = 3.0
		line.default_color = Color(1, 1, 1, 0.4)
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.2))
		curve.add_point(Vector2(0.4, 1.0))
		curve.add_point(Vector2(1, 0.0))
		line.width_curve = curve
		line.position = pos                        # (sorted with him: behind a rock they are hidden like him)
		world.add_child(line)
		var tween := line.create_tween().set_parallel(true)
		tween.tween_property(line, "position", pos - d * 40.0, 0.3).set_ease(Tween.EASE_OUT)
		tween.tween_property(line, "modulate:a", 0.0, 0.3).set_ease(Tween.EASE_IN)
		tween.chain().tween_callback(line.queue_free)


# --- Teleport smoke (Kenney "Smoke Particles", CC0: art/fx/smoke/) ------------------------------

const SMOKE_PUFFS := [
	preload("res://art/fx/smoke/puff_0.png"), preload("res://art/fx/smoke/puff_1.png"),
	preload("res://art/fx/smoke/puff_2.png"), preload("res://art/fx/smoke/puff_3.png"),
	preload("res://art/fx/smoke/puff_4.png"), preload("res://art/fx/smoke/puff_5.png"),
	preload("res://art/fx/smoke/puff_6.png"), preload("res://art/fx/smoke/puff_7.png"),
]
const SMOKE_GREEN := [
	preload("res://art/fx/smoke/green_0.png"), preload("res://art/fx/smoke/green_1.png"),
	preload("res://art/fx/smoke/green_2.png"), preload("res://art/fx/smoke/green_3.png"),
]
const SMOKE_FLASH := [preload("res://art/fx/smoke/flash_0.png"), preload("res://art/fx/smoke/flash_1.png")]


static func _puff(root: Node2D, tex: Texture2D, at: Vector2, s0: float, s1: float, drift: Vector2, life: float, tint: Color, tween: Tween) -> void:
	var s := Sprite2D.new()
	s.texture = tex
	s.position = at
	s.rotation = randf() * TAU
	s.scale = Vector2.ONE * s0
	s.modulate = tint
	root.add_child(s)
	tween.tween_property(s, "position", at + drift, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(s, "scale", Vector2.ONE * s1, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(s, "rotation", s.rotation + randf_range(-0.6, 0.6), life)
	tween.tween_property(s, "modulate:a", 0.0, life * 0.7).set_delay(life * 0.3).set_ease(Tween.EASE_IN)


## Lofi's teleport: a pop of light, a burst of white smoke rolling outward with a green core (his crystal
## colour), drifting up as it fades. pos is the middle of his body; size scales the whole poof.
static func smoke_poof(world: Node, pos: Vector2, size := 1.0, green := true) -> void:
	if world == null:
		return
	var root := Node2D.new()
	root.position = pos
	root.z_index = 3   # in front of Lofi: the smoke hides him as he vanishes
	world.add_child(root)
	var tween := root.create_tween().set_parallel(true)
	var flash := Sprite2D.new()
	flash.texture = SMOKE_FLASH[randi() % SMOKE_FLASH.size()]
	flash.scale = Vector2.ONE * 0.25 * size
	flash.modulate = Color(1.0, 1.0, 0.9, 0.95)
	root.add_child(flash)
	tween.tween_property(flash, "scale", Vector2.ONE * 0.9 * size, 0.09).set_ease(Tween.EASE_OUT)
	tween.tween_property(flash, "modulate:a", 0.0, 0.16).set_delay(0.04)
	for i in 8:
		var a := TAU * i / 8.0 + randf_range(-0.3, 0.3)
		var out := Vector2(cos(a), sin(a) * 0.6)   # flattened: the floor is seen at an angle
		_puff(root, SMOKE_PUFFS[i % SMOKE_PUFFS.size()], out * 10.0 * size, 0.18 * size, randf_range(0.5, 0.7) * size,
			out * randf_range(34.0, 52.0) * size + Vector2(0, -randf_range(10.0, 26.0) * size), randf_range(0.45, 0.6),
			Color(0.94, 0.97, 1.0, 0.95), tween)
	for i in (3 if green else 0):
		_puff(root, SMOKE_GREEN[randi() % SMOKE_GREEN.size()], Vector2(randf_range(-8, 8), randf_range(-6, 6)) * size,
			0.12 * size, 0.38 * size, Vector2(randf_range(-10, 10), -randf_range(12, 24)) * size, 0.35,
			Color(0.75, 1.0, 0.8, 0.7), tween)
	tween.chain().tween_callback(root.queue_free)


## The finisher landing: stone spikes burst out
## of the ground in a line toward the target, rock chunks fly up and tumble down, and a heavy cloud of smoke
## rolls out along the floor. feet_pos: Lofi's feet; strike_pos: where the blade hits; dir: his aim.
static func slam_impact(world: Node, feet_pos: Vector2, strike_pos: Vector2, dir: Vector2, size := 1.0, smoke := true) -> void:
	if world == null:
		return
	var d := dir.normalized() if dir != Vector2.ZERO else Vector2.RIGHT
	# the dust: puffs rolling out flat along the floor around the strike, and a big cloud on it
	for i in 8:
		var a := TAU * i / 8.0
		dust(world, strike_pos + Vector2(cos(a), sin(a) * 0.5) * 30.0 * size, Vector2(cos(a), sin(a) * 0.5), 2, 1.8 * size, 0.6)
	# plain dust (the green core is the teleport's), a little lighter and a beat late so the slam burst shows first
	if smoke:
		world.get_tree().create_timer(0.1, true, false, true).timeout.connect(func() -> void:
			smoke_poof(world, strike_pos + Vector2(0, -16), 1.1 * size, false)
			smoke_poof(world, (feet_pos + strike_pos) / 2.0 + Vector2(0, -12), 0.7 * size, false))
	rocks(world, strike_pos, d, size)


const ROCKS := [
	preload("res://art/fx/rocks/rock_0.png"), preload("res://art/fx/rocks/rock_1.png"), preload("res://art/fx/rocks/rock_2.png"),
	preload("res://art/fx/rocks/rock_3.png"), preload("res://art/fx/rocks/rock_4.png"), preload("res://art/fx/rocks/rock_5.png"),
]
const ROCK_LIT := Color("6f7d93")    # the room's boulder colours (build_scenes ROCK / ROCK_DARK)
const ROCK_SHADE := Color("56637a")
const SPIKES := [preload("res://art/fx/rocks/spike_0.png"), preload("res://art/fx/rocks/spike_1.png"), preload("res://art/fx/rocks/spike_2.png")]


## Rocks from the slam (sprites rendered from Blender in the game's toon look): spikes jut up out of the
## floor along the strike, then sink; chunks fly up in arcs, spin, land and fade.
static func rocks(world: Node, pos: Vector2, dir: Vector2, size := 1.0) -> void:
	var d := dir.normalized() if dir != Vector2.ZERO else Vector2.RIGHT
	var side := Vector2(-d.y, d.x)
	for i in 0:  # stone spikes off; they come back as green crystal shards with the swing effects
		var s := Sprite2D.new()
		s.texture = SPIKES[i % SPIKES.size()]
		s.centered = false
		s.offset = Vector2(-s.texture.get_width() / 2.0, -s.texture.get_height())   # grows up from its base
		s.position = pos + Vector2(d.x, d.y * 0.5) * (10.0 + 26.0 * i) * size + side * randf_range(-14, 14)
		s.rotation = randf_range(-0.35, 0.35) + (0.25 if d.x >= 0 else -0.25)
		var big := randf_range(1.35, 1.9) * size   # tall shards, about his height
		s.scale = Vector2(big, 0.0)
		s.z_index = 1
		s.modulate = Color(0.8, 0.84, 0.94)
		world.add_child(s)
		var t := s.create_tween()
		t.tween_interval(0.03 * i)
		t.tween_property(s, "scale", Vector2(big, big * randf_range(0.9, 1.15)), 0.07).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		t.tween_interval(0.45)
		t.tween_property(s, "scale:y", 0.0, 0.25).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(s, "modulate:a", 0.0, 0.25)
		t.tween_callback(s.queue_free)
	for i in 8:
		# flat two-tone chips in the room's own stone colours, so they belong to the 2D world
		var r := Node2D.new()
		var k := randf_range(5.0, 9.0) * size
		var pts := PackedVector2Array()
		for j in 5:
			var aa := TAU * j / 5.0 + randf_range(-0.35, 0.35)
			pts.append(Vector2(cos(aa), sin(aa) * 0.8) * k * randf_range(0.7, 1.15))
		var face := Polygon2D.new(); face.polygon = pts; face.color = ROCK_LIT
		var shade := Polygon2D.new(); shade.polygon = PackedVector2Array([pts[0], pts[1], pts[2], Vector2.ZERO]); shade.color = ROCK_SHADE
		r.add_child(face); r.add_child(shade)
		r.position = pos + Vector2(randf_range(-10, 10), randf_range(-6, 4))
		r.rotation = randf() * TAU
		r.z_index = 2
		world.add_child(r)
		var a := d.angle() + randf_range(-1.6, 1.6)
		var out := Vector2(cos(a), sin(a) * 0.5) * randf_range(30.0, 70.0) * size
		var up := randf_range(30.0, 70.0) * size
		var life := randf_range(0.45, 0.65)
		var land := r.position + out
		var t := r.create_tween().set_parallel(true)
		t.tween_property(r, "position:x", land.x, life)
		t.tween_property(r, "position:y", land.y - up, life * 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		t.tween_property(r, "position:y", land.y, life * 0.55).set_delay(life * 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.tween_property(r, "rotation", r.rotation + randf_range(-6.0, 6.0), life)
		t.tween_property(r, "modulate:a", 0.0, 0.3).set_delay(life + 0.35)
		t.chain().tween_callback(r.queue_free)


## A bright star of light that pops and fades (the flash from the smoke pack, added on top): the glint on
## Lofi's raised blade at the top of the slam.
static func glint(world: Node, pos: Vector2, size := 1.0, tint := Color(1.0, 1.0, 0.85, 1.0)) -> void:
	if world == null:
		return
	var s := Sprite2D.new()
	s.texture = SMOKE_FLASH[randi() % SMOKE_FLASH.size()]
	s.position = pos
	s.z_index = 4
	s.scale = Vector2.ONE * 0.08 * size
	s.rotation = randf() * TAU
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	s.material = mat
	s.modulate = tint
	world.add_child(s)
	var tween := s.create_tween().set_parallel(true)
	tween.tween_property(s, "scale", Vector2.ONE * 0.55 * size, 0.08).set_ease(Tween.EASE_OUT)
	tween.tween_property(s, "rotation", s.rotation + 0.8, 0.22)
	tween.tween_property(s, "modulate:a", 0.0, 0.16).set_delay(0.06)
	tween.chain().tween_callback(s.queue_free)
