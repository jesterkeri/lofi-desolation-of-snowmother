class_name IceFall
extends Node2D
## A piece of ice that the mammoth's stomp shakes loose (LEVELS.md: "Stomps that make ice fall from above; a shadow grows on the ground
## where each piece will land"). The shadow is there first, as wide as the piece will hit, and darkens until it comes down. What falls is
## one of the painted ice shards from below the village gate, point down; the others stand in the ground for a moment where it broke.

const ISO := 0.5
const WIDE := 82.0                              ## floor px round its middle: here it hits
const HIGH := 1500.0                            ## px up, out of the picture
const FALL := 0.2                               ## seconds
const SHARDS := "res://art/world/pass/ice/ice_shards_0%d.png"
const POINT := Rect2(48, 46, 40, 122)           ## the single spike in shards 2

var grow := 0.95                                ## seconds from the first shadow to the blow
var target: Node2D                              ## whom it was meant for (tests may have nobody else about)
var damage := 14
var landed := false
var _t := 0.0
var _wait := 0.0
var _shade: Polygon2D
var _rim: Line2D
var _piece: Sprite2D


static func drop(world: Node, at: Vector2, wait: float, seconds: float, whom: Node2D, harm: int) -> IceFall:
	var it := IceFall.new()
	it.position = at
	it.grow = seconds
	it.target = whom
	it.damage = harm
	it._wait = wait
	world.add_child(it)
	return it


func _ready() -> void:
	add_to_group("ice_fall")
	var ring := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		ring.append(Vector2(cos(a), sin(a) * ISO) * WIDE)
	_shade = Polygon2D.new()
	_shade.polygon = ring
	_shade.color = Color(CastShadow.DARK, 1.0)
	_shade.self_modulate.a = 0.0                # (how dark it is goes through here: a new `color` makes the engine build the shape anew each time)
	_shade.z_as_relative = false
	_shade.z_index = -1
	add_child(_shade)
	_rim = Line2D.new()                          # its edge shows from the start how wide it will be
	_rim.points = ring
	_rim.width = 3.0
	_rim.default_color = Color(CastShadow.DARK, 1.0)
	_rim.self_modulate.a = 0.0
	_rim.z_as_relative = false
	_rim.z_index = -1
	add_child(_rim)
	_piece = Sprite2D.new()
	_piece.texture = load(SHARDS % 2)
	_piece.region_enabled = true
	_piece.region_rect = POINT
	_piece.flip_v = true
	_piece.centered = false
	_piece.offset = Vector2(-POINT.size.x * 0.5, -POINT.size.y)
	_piece.scale = Vector2.ONE * 1.75
	_piece.visible = false
	_piece.z_index = 3
	add_child(_piece)


func _physics_process(delta: float) -> void:
	if landed:
		return
	if _wait > 0.0:
		_wait -= delta
		return
	_t += delta
	var k := clampf(_t / grow, 0.0, 1.0)
	_shade.scale = Vector2.ONE * lerpf(0.2, 1.0, k * k)
	_shade.self_modulate.a = lerpf(0.12, 0.62, k)
	_rim.self_modulate.a = lerpf(0.0, 0.5, minf(k * 4.0, 1.0))
	var left := grow - _t
	_piece.visible = left < FALL
	if left < FALL:
		_piece.position.y = -HIGH * maxf(left, 0.0) / FALL
	if left <= 0.0:
		_land()


func _land() -> void:
	landed = true
	var below := Golem.side(get_tree())                  # Lofi, and his golem
	if target and is_instance_valid(target) and not below.has(target):
		below.append(target)
	for v: Node2D in below:
		var to := v.global_position - global_position
		if not bool(v.get("invincible")) and int(v.get("state")) != Lofi.State.DEAD and Vector2(to.x, to.y / ISO).length() < WIDE + 14.0:
			v.call("take_hit", damage, global_position, to.normalized() if to != Vector2.ZERO else Vector2.DOWN)
	Sound.at("ice_break", self, 0.9, 0.9)
	for i in 5:
		var a := Vector2.from_angle(TAU * i / 5.0)
		Fx.dust(get_parent(), global_position + Vector2(a.x, a.y * ISO) * 24.0, Vector2(a.x, a.y * ISO), 2, 1.5, 0.5)
	_piece.visible = false
	_rim.visible = false
	var rest := Sprite2D.new()                   # what is left of it stands in the ground
	rest.texture = load(SHARDS % randi_range(3, 7))
	rest.centered = false
	rest.offset = Vector2(-rest.texture.get_width() * 0.5, -rest.texture.get_height() + 14.0)
	rest.flip_h = randf() < 0.5
	rest.scale = Vector2(0.9, 0.35)
	add_child(rest)
	var t := create_tween().set_parallel(true)
	t.tween_property(rest, "scale", Vector2(0.85, 0.85), 0.09).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	t.tween_property(_shade, "self_modulate:a", 0.0, 0.5)
	t.tween_property(rest, "scale", Vector2(0.7, 0.0), 0.35).set_delay(1.1).set_ease(Tween.EASE_IN)
	t.tween_property(rest, "modulate:a", 0.0, 0.35).set_delay(1.1)
	t.chain().tween_callback(queue_free)
