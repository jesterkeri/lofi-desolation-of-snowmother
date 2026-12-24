class_name SnowTrail
extends Node2D
## A small snow simulation for a room's ground.
##
## A low-res "depth" map covers the whole room. Every step, skid or impact stamps into it (additive, so prints that
## overlap pack down into a trodden path), and the snow slowly fills back in (a constant amount subtracted per
## second). The map is never cleared, so the cost does not grow with the number of prints. The ground's shader reads
## it: deeper = packed, bluer snow; the slopes of each print are lit or shaded by the sun from the top left.

@export var area := Vector2(1766, 994)     ## the room's ground in game px (the map covers this, from this node's origin)
@export var texel := 1.0                   ## game px per map texel (1 = full detail in the prints)
@export var refill_per_second := 0.035     ## depth the snow fills back per second (a full print fades in about 30 s)
@export var ground_path: NodePath          ## the ground whose shader reads the map (gets the texture at start)
@export var surface_mask: Texture2D         ## white = snow, black = hard ground (stairs, bridge); none = all snow
@export var carry_loss := 0.72              ## share of the snow on his feet left after each step on hard ground

## Snow on Lofi's feet: stepping in snow loads them (1); each step on hard ground leaves a flat pale print of what he carries and loses some, so a trail
## of prints fades out a few steps onto the bridge or the stairs.
var feet_snow := 1.0
var _surface: Image                         ## the mask as the game reads it (whoever builds the ground may hand it over)

const ISO_Y := 0.55                        ## the camera tilt squashes anything lying on the ground
const FOOT := preload("res://art/fx/footprint_mask.png")
const CRATER := preload("res://art/fx/crater_mask.png")

var _vp: SubViewport
var _fill: ColorRect
var _fill_acc := 0.0
var _add := CanvasItemMaterial.new()


func _ready() -> void:
	add_to_group("snow_trail")
	if TouchControls.is_mobile_device():
		texel = maxf(texel, 2.0)               # phones: half detail, a quarter of the memory (25 MB for each painting at full)
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_vp = SubViewport.new()
	_vp.name = "DepthMap"
	_vp.size = Vector2i(ceili(area.x / texel), ceili(area.y / texel))
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE   # cleared to zero once, then it keeps everything
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_fill = ColorRect.new()
	_fill.name = "Refill"
	_fill.size = Vector2(_vp.size)
	var sub := CanvasItemMaterial.new()
	sub.blend_mode = CanvasItemMaterial.BLEND_MODE_SUB
	_fill.material = sub
	_fill.visible = false
	_vp.add_child(_fill)
	if surface_mask and _surface == null:
		_surface = CastShadow.readable(surface_mask)
	var ground := get_node_or_null(ground_path) as CanvasItem
	if ground and ground.material is ShaderMaterial:
		var m := ground.material as ShaderMaterial
		m.set_shader_parameter("trail", _vp.get_texture())
		m.set_shader_parameter("trail_origin", global_position)
		m.set_shader_parameter("area", area)
		m.set_shader_parameter("trail_texel", Vector2(1.0 / _vp.size.x, 1.0 / _vp.size.y))


func depth_texture() -> Texture2D:
	return _vp.get_texture()


func _process(delta: float) -> void:
	# the snow fills back: subtract whole 1/255 steps (8-bit maps would get stuck with tiny fades)
	_fill_acc += refill_per_second * delta
	var steps := floori(_fill_acc * 255.0)
	if steps > 0:
		_fill_acc -= steps / 255.0
		var v := steps / 255.0
		_fill.color = Color(v, v, v, 1.0)
		_fill.visible = true
	else:
		_fill.visible = false


## A footprint (or a skid when stretch > 1) at a ground point, lying along the screen direction dir.
## left = the left foot (the stamp is a right foot, mirrored for the left). Each step varies a little.
## 1 = snow, 0 = hard ground, at a world point.
func surface_at(world_pos: Vector2) -> float:
	if _surface == null:
		return 1.0
	var uv := (world_pos - global_position) / area
	var px := Vector2i(int(uv.x * _surface.get_width()), int(uv.y * _surface.get_height()))
	px = px.clamp(Vector2i.ZERO, Vector2i(_surface.get_width() - 1, _surface.get_height() - 1))
	return _surface.get_pixelv(px).r


func stamp(world_pos: Vector2, dir: Vector2, length_px := 46.0, depth := 0.8, stretch := 1.0, left := false) -> void:
	if surface_at(world_pos) > 0.5:
		feet_snow = 1.0                                   # fresh snow on his feet
	else:
		depth *= 0.55 * feet_snow                         # only the snow he carries, fading step by step
		feet_snow *= carry_loss
		if depth < 0.04:
			return
	var turn := randf_range(-0.1, 0.1)
	_press(FOOT, world_pos, dir.rotated(turn), length_px * randf_range(0.95, 1.05), depth * randf_range(0.92, 1.0), stretch, -1.0 if left else 1.0)


## A round crater (the slam landing).
func crater(world_pos: Vector2, radius_px := 70.0, depth := 1.0) -> void:
	if surface_at(world_pos) < 0.5:
		depth *= 0.3                                      # stone and wood only take a dusting of snow
	_press(CRATER, world_pos, Vector2.DOWN, radius_px * 2.0, depth, 1.0, 1.0)


func _press(tex: Texture2D, world_pos: Vector2, dir: Vector2, length_px: float, depth: float, stretch: float, width: float,
		echo := true) -> void:
	if _vp == null:
		return
	if echo and is_inside_tree():
		# where paintings overlap (the street fading over the square, the painting below the square) every trail under
		# the spot takes the print, so it shows on whichever is on top there (21 Dec: on the snowed-over ledge to the
		# bridge the prints went into the square's trail, hidden under the street's painting)
		for t in get_tree().get_nodes_in_group("snow_trail"):
			if t != self and Rect2((t as Node2D).global_position, t.get("area")).has_point(world_pos):
				t.call("_press", tex, world_pos, dir, length_px, depth, stretch, width, false)
	var g := Vector2(dir.x, dir.y / ISO_Y)
	g = g.normalized() if g.length() > 0.01 else Vector2.DOWN
	var holder := Node2D.new()
	holder.position = (world_pos - global_position) / texel
	holder.scale = Vector2(1.0, ISO_Y)                 # lying on the ground, seen from the tilted camera
	var s := Sprite2D.new()
	s.texture = tex
	s.material = _add
	s.rotation = g.angle() + PI / 2.0                  # the masks point up
	var k := length_px / texel / tex.get_height()
	s.scale = Vector2(k * width, k * stretch)
	s.modulate = Color(depth, depth, depth, 1.0)
	holder.add_child(s)
	_vp.add_child(holder)
	# drawn once is enough (the map keeps it); remove it after a couple of frames
	await get_tree().process_frame
	await get_tree().process_frame
	holder.queue_free()
