class_name Breakable
extends Node2D
## A prop that breaks.
##
## Standing, it is the painted cut-out like the other props (Y-sorted at its base line, a faint outline of Lofi when it
## hides him), solid on its footprint, hittable like the dummy (a Hurtbox on layer 64, take_hit). Its break is the real
## 3D prop from Astra's scene knocked apart by Blender's rigid body physics, with the painting projected onto every
## piece (tools/art/yard_break_3d.py), rendered from the game camera at 15 frames a second:
##   every hit it shakes on its base, flashes, and throws splinters or straw
##   half its hits it cracks: the loosest top parts come off and fall (the crack frames), and it stands damaged
##   the last hit everything goes (the break frames): it tumbles, lands and lies as rubble under everyone's feet;
##                  its footprint goes with it, so Lofi can walk where it stood
##
## Children (made by the level builder): Pivot/Sprite (+ Pivot/SeeThrough), Anim (the rendered frames), Body
## (StaticBody2D, the footprint), Hurtbox (Area2D). The node sits on the prop's front base line.

signal cracked
signal broken

const ICE := preload("res://scripts/fx/ice_burst.gd")
const ISO := 0.55                ## sideways-on-screen vs up-the-screen speed on the floor (the floor is seen at an angle)

@export var hp := 4
@export var kind := "wood"                   ## "wood", "straw" or "ice"
@export var frames: Array[Texture2D] = []    ## the 3D render: frame 0 standing, then the crack, then the break
@export var crack_range := Vector2i(1, 18)   ## first and last frame of the crack
@export var break_range := Vector2i(19, 36)  ## first and last frame of the break (the last one is the rubble)
@export var fps := 15.0

var max_hp := 0
var is_cracked := false
var is_broken := false
var playing := false
var frame := 0                               ## the frame showing now
var _end := 0                                ## the last frame of the beat that is playing
var _clock := 0.0
var _pivot: Node2D
var _spr: Sprite2D
var _anim: Sprite2D
var _ice: Node2D                             ## how a thing of ice goes to pieces (ice_burst.gd); null for everything else
var _from := Vector2.ZERO                    ## where the last blow came from


func _ready() -> void:
	max_hp = hp
	_pivot = get_node_or_null("Pivot") as Node2D
	_spr = get_node_or_null("Pivot/Sprite") as Sprite2D
	_anim = get_node_or_null("Anim") as Sprite2D
	if _anim:
		_anim.visible = false
	if kind == "ice":
		_ice = ICE.make(self, _spr)
		if _ice:
			add_child(_ice)
	set_process(false)


func take_hit(damage: int, from_position: Vector2, direction: Vector2) -> void:
	if is_broken:
		return
	var push := direction.normalized() if direction != Vector2.ZERO else (global_position - from_position).normalized()
	if name == &"GateIce" and (Story.hunting or VillagePath.holds()):      # in a hunt the village stays shut, and nobody leaves before the chief has spoken
		_shake(push)
		if _ice:
			_ice.call("shrug", from_position)
		Sound.at("ice_hit", self, 0.8)
		return
	hp -= maxi(damage, 1)
	_from = from_position
	_shake(push)
	if _ice and hp > 0:
		_ice.call("hit", hp, max_hp, from_position)
	var whole := hp > 0 and (is_cracked or hp * 2 > max_hp)          # only a dent this time
	if kind == "ice":
		Sound.at("ice_hit" if hp > 0 else "ice_break", self)
	else:
		Sound.at("dummy" if kind == "straw" else "break_wood", self, 0.55 if whole else 1.0, 1.15 if whole else 1.0)
	if hp <= 0:
		break_apart(push)
	elif not is_cracked and hp * 2 <= max_hp:
		_crack(push)
	else:
		_bits(push, 0.35)


## Half its hits gone: the loosest parts fall off and it stands damaged.
func _crack(push: Vector2) -> void:
	is_cracked = true
	_bits(push, 0.6)
	_play(crack_range.x, crack_range.y)
	cracked.emit()


func break_apart(push: Vector2) -> void:
	if is_broken:
		return
	is_broken = true
	is_cracked = true
	for n in ["Body", "Hurtbox"]:                      # no longer solid, no longer hittable
		var c := get_node_or_null(n)
		if c:
			c.queue_free()
	if _ice:
		_ice.call("burst", _from)
	else:
		_bits(push, 1.0)
	var shade := get_node_or_null("Shade") as CanvasItem
	if shade:                                          # nothing left standing to throw one
		create_tween().tween_property(shade, "modulate:a", 0.0, 0.3)
	Fx.dust(get_parent(), global_position, push, 8, 1.6, 0.55)
	if frames.size() > break_range.y:
		_play(break_range.x, break_range.y)
	elif _pivot and _ice == null:
		_pivot.visible = false
	broken.emit()


## Shows the rendered frames from `from` to `to` (the painted cut-out gives way to the 3D render, which starts from the
## same picture).
func _play(from: int, to: int) -> void:
	if _anim == null or frames.is_empty():
		return
	if _pivot:
		_pivot.visible = false
	_anim.visible = true
	frame = from
	_end = to
	_clock = 0.0
	_anim.texture = frames[frame]
	playing = true
	set_process(true)


func _process(delta: float) -> void:
	if not playing:
		return
	_clock += delta
	var step := 1.0 / fps
	while _clock >= step and frame < _end:
		_clock -= step
		frame += 1
		_anim.texture = frames[frame]
	if frame >= _end:
		playing = false
		set_process(false)
		if is_broken:
			_anim.z_index = -1                     # rubble lies on the ground: everyone walks over it


## Shakes on its base and flashes, like a heavy thing taking a blow.
func _shake(push: Vector2) -> void:
	var target: CanvasItem = _anim if (_anim and _anim.visible) else _spr
	if target == null:
		return
	var side := signf(push.x) if absf(push.x) > 0.2 else 1.0
	target.modulate = Color(1.6, 1.6, 1.6)
	var t := create_tween()
	t.tween_property(target, "modulate", Color.WHITE, 0.14)
	if _pivot and _pivot.visible:
		var r := create_tween()
		r.tween_property(_pivot, "rotation", 0.06 * side, 0.05)
		r.tween_property(_pivot, "rotation", -0.03 * side, 0.08)
		r.tween_property(_pivot, "rotation", 0.0, 0.12)


## Splinters or straw thrown off by a hit (amount = 0..1 of a full break).
func _bits(push: Vector2, amount: float) -> void:
	if _ice:
		return
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = int((26 if kind == "straw" else 16) * amount) + 2
	p.lifetime = 0.7
	p.direction = Vector2(push.x, push.y * ISO - 0.6).normalized()
	p.spread = 65.0
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 320.0
	p.gravity = Vector2(0, 700)
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = 1.5 if kind == "straw" else 2.0
	p.scale_amount_max = 3.5 if kind == "straw" else 4.5
	p.color = {"straw": Color(0.82, 0.68, 0.36), "ice": Color(0.66, 0.88, 0.97)}.get(kind, Color(0.42, 0.33, 0.26))
	if kind == "ice":                              # splinters of ice: more of them, some big ones
		p.amount = int(34 * amount) + 4
		p.scale_amount_max = 7.0
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		p.emission_rect_extents = Vector2(_wide() * 0.35, 26.0)
	p.position = global_position + Vector2(0, -30)
	p.emitting = true
	get_parent().add_child(p)
	get_tree().create_timer(1.2, false).timeout.connect(p.queue_free)


## How wide the thing is on the screen (px).
func _wide() -> float:
	return _spr.texture.get_width() * _spr.scale.x if _spr and _spr.texture else 60.0
