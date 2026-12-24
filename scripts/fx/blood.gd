class_name Blood
extends RefCounted
## Blood: dark, flat red shapes with an ink edge, darker than
## the bright berry red so nobody takes it for something to pick up. A few drops fly, a splash stays on the ground for as long as the
## fight goes on. The shape is the ink splash of the talk box (art/ui/ink_splatter.png), laid flat on the ground.

const RED := Color(0.36, 0.05, 0.075)
const EDGE := Color(0.10, 0.03, 0.05)
const MOST := 46                                ## splashes on the ground at once; the oldest go first
const PRINT := preload("res://art/ui/ink_splatter.png")

static var _lying: Array[int] = []              ## (their ids: a splash may be gone with its level)


## A blow or a point has gone in at `at` (screen px), and drives it along `dir`.
static func splash(world: Node, at: Vector2, dir: Vector2, size := 1.0) -> void:
	if world == null:
		return
	var d := dir.normalized() if dir != Vector2.ZERO else Vector2.RIGHT
	for i in roundi(4 + 4 * size):
		_drop(world, at + Vector2(randf_range(-10, 10), randf_range(-95, -60)), at, d, size)
	spot(world, at + Vector2(d.x, d.y * 0.5) * randf_range(20.0, 70.0) + Vector2(randf_range(-14, 14), randf_range(-8, 8)), size * randf_range(0.7, 1.0))


## A splash on the ground: the ink first, a little larger, then the red.
static func spot(world: Node, at: Vector2, size := 1.0) -> Node2D:
	var root := Node2D.new()
	root.position = at
	root.z_index = -1                           # on the ground, under everyone
	root.rotation = 0.0
	root.scale = Vector2(1.0, 0.5) * 0.26 * size
	world.add_child(root)
	var turn := randf() * TAU
	for edge in [true, false]:
		var s := Sprite2D.new()
		s.texture = PRINT
		s.rotation = turn
		s.scale = Vector2.ONE * (1.07 if edge else 1.0)
		s.modulate = Color(EDGE, 0.8) if edge else Color(RED, 0.94)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		root.add_child(s)
	var to := root.scale
	root.scale = to * 0.3
	root.create_tween().tween_property(root, "scale", to, 0.12).set_ease(Tween.EASE_OUT)
	_lying.append(root.get_instance_id())
	while _lying.size() > MOST:
		var old := _lying[0]
		_lying.remove_at(0)
		if is_instance_id_valid(old):
			_fade(instance_from_id(old) as Node2D, 1.5)
	return root


## The fight is over, or Lofi wakes at a fire: it goes.
static func clear() -> void:
	for id in _lying:
		if is_instance_id_valid(id):
			(instance_from_id(id) as Node2D).queue_free()
	_lying.clear()


static func _fade(who: Node2D, seconds: float) -> void:
	var t := who.create_tween()
	t.tween_property(who, "modulate:a", 0.0, seconds)
	t.tween_callback(who.queue_free)


static func _drop(world: Node, from: Vector2, ground: Vector2, d: Vector2, size: float) -> void:
	var p := Polygon2D.new()
	var r := randf_range(3.0, 7.0) * (0.7 + 0.4 * size)
	var pts := PackedVector2Array()
	for i in 7:
		pts.append(Vector2.from_angle(TAU * i / 7.0) * r * randf_range(0.8, 1.15))
	p.polygon = pts
	p.color = RED
	p.position = from
	p.z_index = 2
	world.add_child(p)
	var land := ground + Vector2(d.x, d.y * 0.5).rotated(randf_range(-0.8, 0.8)) * randf_range(30.0, 150.0) * (0.6 + 0.5 * size)
	var life := randf_range(0.28, 0.5)
	var t := p.create_tween().set_parallel(true)
	t.tween_property(p, "position:x", land.x, life)
	t.tween_property(p, "position:y", minf(from.y, land.y) - randf_range(10.0, 60.0), life * 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_property(p, "position:y", land.y, life * 0.6).set_delay(life * 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_property(p, "scale", Vector2(1.5, 0.6), 0.05).set_delay(life)
	t.tween_property(p, "modulate:a", 0.0, 0.5).set_delay(life + 0.5)
	t.chain().tween_callback(p.queue_free)
