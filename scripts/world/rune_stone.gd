class_name RuneStone
extends Node2D
## A teleport rune stone. (rays, bloom and light pool toned down to about half).
##   Asleep: its painted runes are dull carved grooves; light rays and faint motes rise from its ring, drawing players in.
##   Lofi walks up to it: it wakes. The runes light up from the bottom to the top, a bloom of them grows, light pools
##   in the ring, an ice-blue glint, the rays flare. Awake it stays lit and breathes.
## The glow shapes come from the painting's own runes (tools/art/cut_street.py: rune_mask, rune_bloom). Between woken stones he can
## travel (Story.at_the_stone). Which are awake is in the save (Progress.stones).
## The builder (tools/build_village_b.gd) puts this script on the street's rune stone cut-out (node with a "Sprite"); further ones
## stand in the story file and are made like it (like()).

signal woke(stone: RuneStone)

@export var stone_id := "village_street"
@export var title := ""                      ## what the travel page calls it
@export var stand := Vector2.ZERO            ## where he is after travelling here (world px)
@export var mask: Texture2D
@export var bloom_tex: Texture2D
@export var bloom_pad := 28.0
@export var wake_radius := 140.0             ## px from the stone's base where Lofi wakes it
@export var ring_offset := Vector2(-2, -16)  ## the ring's centre, from this node (the stone's front base point)

const ICE := Color(0.55, 0.9, 1.0)
const RAYS_SIZE := Vector2(150, 440)

var wake := 0.0
var _flash := 0.0
var _flare := 0.0
var _t := 0.0
var _sprite: Sprite2D
var _mat: ShaderMaterial
var _bloom: Sprite2D
var _pool: Sprite2D
var _rays: ColorRect
var _motes: CPUParticles2D


func _ready() -> void:
	add_to_group("night_light")
	set_meta("reach", 330.0)
	_sprite = get_node_or_null("Sprite") as Sprite2D
	if _sprite == null:
		return
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var glow: Texture2D = load("res://art/fx/glow_soft.png")
	# light pooling in the ring, on the ground under everything that stands
	_pool = Sprite2D.new()
	_pool.name = "Pool"
	_pool.texture = glow
	_pool.material = add
	_pool.position = ring_offset
	_pool.scale = Vector2(0.72, 0.3)
	_pool.z_as_relative = false
	_pool.z_index = -8
	_pool.modulate = Color(ICE, 0.0)
	add_child(_pool)
	if mask:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://scripts/fx/rune_stone.gdshader")
		_mat.set_shader_parameter("rune_mask", mask)
		_sprite.material = _mat
	if bloom_tex:
		_bloom = Sprite2D.new()
		_bloom.name = "Bloom"
		_bloom.texture = bloom_tex
		_bloom.centered = false
		_bloom.position = _sprite.position - Vector2(bloom_pad, bloom_pad)
		_bloom.material = add
		_bloom.modulate = Color(ICE, 0.0)
		add_child(_bloom)
	# rays rising from the ring
	_rays = ColorRect.new()
	_rays.name = "Rays"
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rays.size = RAYS_SIZE
	_rays.position = ring_offset + Vector2(-RAYS_SIZE.x * 0.5, -RAYS_SIZE.y + 14.0)
	var rm := ShaderMaterial.new()
	rm.shader = load("res://scripts/fx/rune_rays.gdshader")
	rm.set_shader_parameter("noise_tex", load("res://art/fx/noise_tile.png"))
	_rays.material = rm
	add_child(_rays)
	# motes drifting up out of the ring
	_motes = CPUParticles2D.new()
	_motes.name = "Motes"
	_motes.texture = glow
	_motes.material = add
	_motes.position = ring_offset
	_motes.amount = 14
	_motes.lifetime = 2.8
	_motes.preprocess = 2.8
	_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_motes.emission_rect_extents = Vector2(40, 7)
	_motes.direction = Vector2(0, -1)
	_motes.spread = 6.0
	_motes.gravity = Vector2(0, -8)
	_motes.initial_velocity_min = 28.0
	_motes.initial_velocity_max = 62.0
	_motes.scale_amount_min = 0.022
	_motes.scale_amount_max = 0.045
	var ramp := Gradient.new()
	ramp.set_color(0, Color(ICE, 0.0))
	ramp.set_color(1, Color(ICE, 0.0))
	ramp.add_point(0.2, Color(ICE, 0.85))
	ramp.add_point(0.7, Color(ICE, 0.5))
	_motes.color_ramp = ramp
	add_child(_motes)
	if is_awake():
		wake = 1.0
	_apply()


func is_awake() -> bool:
	return Progress.stones.has(stone_id)


## Another stone like this one, to stand somewhere else: the same cut-out, solid at its foot, with its own shadow and its outline
## when he is behind it.
func like(id: String, at: Vector2) -> RuneStone:
	var s := RuneStone.new()
	s.name = "RuneStone" + id.to_pascal_case()
	s.stone_id = id
	s.position = at
	s.mask = mask
	s.bloom_tex = bloom_tex
	s.bloom_pad = bloom_pad
	s.ring_offset = ring_offset
	var mine := get_node("Sprite") as Sprite2D
	var pic := Sprite2D.new()
	pic.name = "Sprite"
	pic.texture = mine.texture
	pic.centered = false
	pic.position = mine.position
	s.add_child(pic)
	var see := SeeThrough.new()
	see.name = "SeeThrough"
	s.add_child(see)
	var shade := CastShadow.new()
	shade.name = "Shade"
	s.add_child(shade)
	shade.lay_down(pic)
	var body := StaticBody2D.new()
	body.name = "Foot"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionPolygon2D.new()
	var pts := PackedVector2Array()
	for i in 12:
		pts.append(ring_offset + Vector2(44, 0).rotated(TAU * i / 12.0) * Vector2(1.0, 0.5))
	shape.polygon = pts
	body.add_child(shape)
	s.add_child(body)
	return s


## Its light flares up: somebody leaves here or arrives.
func flare() -> void:
	_flash = 1.0
	_flare = 1.0
	Sound.at("rune", self, 1.0, 1.0, 0.0)
	Fx.glint(get_parent(), global_position + ring_offset, 1.1, Color(0.7, 0.95, 1.0, 1.0))


func _process(delta: float) -> void:
	if _sprite == null:
		return
	_t += delta
	if not is_awake():
		wake = move_toward(wake, 0.0, delta)                      # (a new game: it sleeps again)
		var lofi := get_tree().get_first_node_in_group("player") as Node2D
		if lofi and lofi.global_position.distance_to(global_position + ring_offset) <= wake_radius:
			_wake_up()
	else:
		wake = move_toward(wake, 1.0, delta / 0.9)
	_flash = move_toward(_flash, 0.0, delta / 0.6)
	_flare = move_toward(_flare, 0.0, delta / 1.6)
	_apply()


func _wake_up() -> void:
	Sound.at("rune", self, 1.0, 1.0, 0.0)
	Progress.stones[stone_id] = true
	_flash = 1.0
	_flare = 1.0
	var world := get_parent()
	Fx.glint(world, global_position + Vector2(0, -170), 1.6, Color(0.7, 0.95, 1.0, 1.0))
	Fx.glint(world, global_position + ring_offset, 1.1, Color(0.7, 0.95, 1.0, 1.0))
	if _motes:
		_motes.amount = 24
	woke.emit(self)


func _apply() -> void:
	var pulse := 0.5 + 0.5 * sin(_t * 2.2)
	if _mat:
		_mat.set_shader_parameter("wake", wake)
		_mat.set_shader_parameter("pulse", pulse * wake)
		_mat.set_shader_parameter("flash", _flash)
	if _bloom:
		_bloom.modulate.a = wake * (0.3 + 0.14 * pulse) + _flash * 0.35
	if _pool:
		_pool.modulate.a = wake * (0.14 + 0.06 * pulse) + _flash * 0.2 + 0.03
	if _rays:
		(_rays.material as ShaderMaterial).set_shader_parameter("strength", 0.26 + 0.14 * wake + 0.45 * _flare)
