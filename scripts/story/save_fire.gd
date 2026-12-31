class_name SaveFire
extends Node2D
## A fire Lofi can rest at (LEVELS.md: "Save points are fires. Lofi lights each fire himself, so a lit fire shows at a glance
## that he has activated that save point"). The first press lights it, the next ones let him rest: health back, what he has
## learned becomes a level, the game is saved, and every enemy he had beaten is back. When he falls he wakes at
## the last one he rested at.
## Put it at the fire's middle; `stand` is where he is after resting. Story does the resting itself.

signal kindled(fire: SaveFire)
signal rested(fire: SaveFire)

@export var id := ""
@export var title := ""
@export var lit := false
@export var painted := false                    ## it already burns in the painting (the village's): nothing to add
@export var stand := Vector2.ZERO               ## world px
## The ring as it looks when it burns: {texture, top_left, sort_y, flame, size}, world px. Laid over the cold ring.
@export var burning := {}

## A cold ring of stones to put down here where the painting has none: {texture, top_left, sort_y}, world px (ring_like fills it).
var ring := {}

const RING := {"texture": "res://art/world/road/props/road_fire_ring_02.png", "top_left": [6203, 1579], "sort_y": 1724.0}      ## the snowfield's, as it was cut (so "like" in the story file says snowfield)

var spot: TalkSpot                              ## null once it is spent
var spent := false                              ## it has burnt down for good (a hunt)
var _burning := false
var may_light := Callable()                     ## asked before a press lights it (a hunt: not while he needs nothing from it); none = always


## The ring and the flames of another fire (`other` = its entry in the story file), moved to `here`.
func ring_like(other: Dictionary, burns: Dictionary, here: Vector2) -> void:
	var by := here - Vector2(other["at"][0], other["at"][1])
	ring = RING.duplicate()
	ring["top_left"] = [float(RING["top_left"][0]) + by.x, float(RING["top_left"][1]) + by.y]
	ring["sort_y"] = float(RING["sort_y"]) + by.y
	burning = burns.duplicate()
	for k in ["top_left", "flame"]:
		burning[k] = [float(burns[k][0]) + by.x, float(burns[k][1]) + by.y]
	burning["sort_y"] = float(burns["sort_y"]) + by.y


func _ready() -> void:
	add_to_group("save_fire")
	spot = TalkSpot.new()
	spot.name = "Spot"
	spot.radius = 170.0
	spot.prompt_offset = Vector2(0, -150)
	spot.word = "Rest" if lit else "Light the fire"
	spot.used.connect(_on_used)
	add_child(spot)
	if not ring.is_empty():
		_put_ring()
	if lit:
		burn(false)


func _put_ring() -> void:
	y_sort_enabled = true
	var cold := Node2D.new()
	cold.name = "Ring"
	cold.position = Vector2(0, float(ring["sort_y"]) - position.y)
	var pic := Sprite2D.new()
	pic.centered = false
	pic.position = Vector2(ring["top_left"][0], ring["top_left"][1]) - position - cold.position
	cold.add_child(pic)
	add_child(cold)
	LateArt.when("road", func() -> void: pic.texture = load(ring["texture"]))
	var body := StaticBody2D.new()                 # nobody walks through the stones
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionPolygon2D.new()
	var pts := PackedVector2Array()
	for i in 16:
		pts.append(Vector2(118, 0).rotated(TAU * i / 16.0) * Vector2(1.0, 0.56) + Vector2(0, -6))
	shape.polygon = pts
	body.add_child(shape)
	add_child(body)


func _on_used() -> void:
	if not lit:
		if may_light.is_null() or may_light.call():
			kindle()
	else:
		rested.emit(self)


func kindle() -> void:
	if lit or spent:
		return
	lit = true
	spot.word = "Rest"
	burn(true)
	Sound.at("fire_light", self, 1.0, 1.0, 0.0)
	kindled.emit(self)


## A hunt: it has given him what it had. It burns for a while yet, and then it is cold for good.
func spend(burns_on := 25.0) -> void:
	if spent:
		return
	spent = true
	spot.queue_free()
	spot = null
	var t := create_tween()
	t.tween_interval(burns_on)
	t.tween_callback(go_out)


## It has burnt down.
func go_out() -> void:
	if painted or not lit:
		return
	lit = false
	_burning = false
	if spot:
		spot.word = "Light the fire"
	for n in ["Fire", "Glow"]:
		var it := get_node_or_null(n)
		if it:
			it.name = "Old" + n
			var t := create_tween()
			t.tween_property(it, "modulate:a", 0.0, 1.2)
			t.tween_callback(it.queue_free)


## The ring burns: its burning picture, and on it the same moving flame, glow, embers and smoke as at the chief's fire.
## `fresh` = it catches from the first spark.
func burn(fresh: bool) -> void:
	if painted or _burning:
		return
	_burning = true
	var k := float(burning.get("size", 1.0))
	var at := Vector2.ZERO                                        # the flame's foot, from here
	var front := 40.0                                             # the ring's front edge, from here: everything sorts there
	if burning.has("flame"):
		at = Vector2(burning["flame"][0], burning["flame"][1]) - global_position
		front = float(burning["sort_y"]) - global_position.y
	var noise: Texture2D = load("res://art/fx/noise_tile.png")
	var glow: Texture2D = load("res://art/fx/glow_soft.png")
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var light := Sprite2D.new()                                   # on the snow, under everyone
	light.name = "Glow"
	light.texture = glow
	light.material = add
	light.modulate = Color(0.95, 0.62, 0.30, 0.35)
	light.position = at + Vector2(0, 6)
	light.scale = Vector2(1.7, 0.85) * k
	light.z_as_relative = false
	light.z_index = -2
	light.set_script(load("res://scripts/fx/flicker.gd"))
	add_child(light)
	y_sort_enabled = true
	var fire := Node2D.new()
	fire.name = "Fire"
	fire.position = Vector2(0, front + 1.0)
	add_child(fire)
	var ring: Sprite2D = null
	if burning.has("texture"):
		ring = Sprite2D.new()
		ring.name = "Burning"
		ring.texture = load(burning["texture"])
		ring.centered = false
		ring.position = Vector2(burning["top_left"][0], burning["top_left"][1]) - global_position - fire.position
		fire.add_child(ring)
	var up := Node2D.new()                                        # from here on as in the village, around the flame's foot
	up.name = "Flames"
	up.position = at - fire.position
	up.scale = Vector2.ONE * k
	fire.add_child(up)
	var flame := ColorRect.new()
	flame.name = "Flame"
	flame.size = Vector2(54, 74)
	flame.position = Vector2(-26, -69)
	flame.pivot_offset = Vector2(27, 70)
	flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new()
	fm.shader = load("res://scripts/fx/flame.gdshader")
	fm.set_shader_parameter("noise_tex", noise)
	fm.set_shader_parameter("round_foot", 1.0)
	flame.material = fm
	up.add_child(flame)
	var embers := _particles("Embers", glow, 12, 1.4, Vector2(0.15, -1.0), 22.0, Vector2(40, 80), Vector2(10, -14),
		Vector2(0.025, 0.05), Color(1.0, 0.62, 0.25, 0.95), 10.0)
	embers.material = add
	embers.position = Vector2(0, -20)
	up.add_child(embers)
	var smoke := _particles("Smoke", load("res://art/fx/smoke/puff_2.png"), 6, 4.5, Vector2(0.25, -1.0), 14.0,
		Vector2(18, 30), Vector2(6, -3), Vector2(0.35, 1.1), Color(0.55, 0.58, 0.64, 0.22), 8.0)
	smoke.position = Vector2(0, -56)
	smoke.z_index = 40
	up.add_child(smoke)
	if fresh:
		flame.scale = Vector2(0.15, 0.05)
		var t := create_tween().set_parallel(true)
		t.tween_property(flame, "scale", Vector2(1.25, 1.35), 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		t.chain().tween_property(flame, "scale", Vector2.ONE, 0.5)
		light.self_modulate.a = 0.0
		create_tween().tween_property(light, "self_modulate:a", 1.0, 0.6)
		if ring:
			ring.modulate.a = 0.0
			create_tween().tween_property(ring, "modulate:a", 1.0, 0.55)
		Fx.glint(get_parent(), global_position + at + Vector2(0, -26), 1.0, Color(1.0, 0.7, 0.35))


static func _particles(nm: String, tex: Texture2D, amount: int, life: float, dir: Vector2, spread: float, vel: Vector2,
		grav: Vector2, scale_range: Vector2, col: Color, radius: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = nm
	p.texture = tex
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = vel.x
	p.initial_velocity_max = vel.y
	p.gravity = grav
	p.scale_amount_min = scale_range.x
	p.scale_amount_max = scale_range.y
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(col.r, col.g, col.b, 0.0))
	ramp.set_color(1, Color(col.r, col.g, col.b, 0.0))
	ramp.add_point(0.15, col)
	ramp.add_point(0.6, Color(col.r, col.g, col.b, col.a * 0.7))
	p.color_ramp = ramp
	return p
