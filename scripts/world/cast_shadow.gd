class_name CastShadow
extends Sprite2D
## The shadow something throws on the ground: its own shape, hard-edged and dark navy. One light for everybody: a point one metre up lands 0.62 m to the
## right on the screen and 0.34 m toward us.
##   characters drawings made from the 3D body pressed flat on the ground (art_3d/lofi_shadow.py, villager_shadow.py,
##               quad_shadow.py), one for every sprite frame: show_drawing()
##   props things without a 3D body of their own here (the training dummy): their picture laid down on the ground: lay_down()
##   the world one mask with the shade of every tree, hut, fence and rock (art_3d/world_shadow.py): WorldShade
## Shadows never add up (cast_shadow.gdshader), and whoever stands in the world's shade gets darker (in_shade()).

const DARK := Color(0.07, 0.106, 0.243, 0.62)       ## under characters
const WORLD_DARK := 0.45                            ## the world's shade: lighter, it covers much more
const FALL := Vector2(0.62, 0.34)                   ## metres right / toward us on the floor, for every metre up
const GAME_PX_PER_M := 186.0
const ISO := 0.5
## For a picture that stands upright: how far its shadow slides per screen px above the ground (cos 30 = how tall a metre looks).
const LEAN := Vector2(FALL.x / 0.8660254, FALL.y * ISO / 0.8660254)
const SHADE_TINT := Color(0.70, 0.75, 0.87)          ## what the world's shade does to someone standing in it

static var sun := "r"                               ## which side of the screen shadows fall to
static var _mats := {}
static var _sets := {}
static var _mask: Texture2D
static var _worlds := {}                            ## who put it there -> {mask, rect, image}
static var _mask_rect := Rect2()
static var _mask_owner := 0

@export var fixed := false                          ## a ready-made mask of one prop's shade, put there by the level builder

var _regions: Dictionary = {}
var _ppm := 40.0


func _init() -> void:
	centered = false
	z_as_relative = false
	z_index = -1                                    # on the ground, under everyone
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _ready() -> void:
	if fixed:
		z_index = -2
		material = material_for("prop")


## One material for all shadows of a kind, so they are drawn together.
static func material_for(kind: String) -> ShaderMaterial:
	if not _mats.has(kind):
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/fx/cast_shadow.gdshader")
		m.set_shader_parameter("tint", Color(DARK, (DARK.a if kind in ["drawing", "sprite"] else WORLD_DARK) * _faint))    # "world", "prop"
		m.set_shader_parameter("from_alpha", kind == "sprite")
		_mats[kind] = m
		_tell(m, kind)
	return _mats[kind]


## How dark shadows are now (1 = by day): the moon throws fainter ones (DayNight).
static var _faint := 1.0


static func fade(k: float) -> void:
	_faint = k
	for kind: String in _mats:
		_mats[kind].set_shader_parameter("tint", Color(DARK, (DARK.a if kind in ["drawing", "sprite"] else WORLD_DARK) * k))
		_tell(_mats[kind], kind)


static func _tell(m: ShaderMaterial, kind: String) -> void:
	m.set_shader_parameter("world_mask", _mask)
	m.set_shader_parameter("world_rect", Vector4(_mask_rect.position.x, _mask_rect.position.y, maxf(_mask_rect.size.x, 1.0), maxf(_mask_rect.size.y, 1.0)))
	m.set_shader_parameter("world_dark", WORLD_DARK * _faint if _mask and kind != "world" else 0.0)


## The shade of a stretch of the world (WorldShade calls this as it comes and goes). The village has one mask, the road another;
## the shadows' shader knows one at a time: the one Lofi is in (look_from).
static func set_world(mask: Texture2D, rect: Rect2, owner_id: int) -> void:
	if mask == null:
		_worlds.erase(owner_id)
		if owner_id == _mask_owner:
			_use(_worlds.keys().back() if not _worlds.is_empty() else 0)
		return
	_worlds[owner_id] = {"mask": mask, "rect": rect, "image": readable(mask)}
	_use(owner_id)


## A mask as the game itself can read it: its small copy beside it (tools/art/split_grounds.py), because reading the picture back from the
## graphics card makes everything wait. Without the copy it is read back after all.
static func readable(mask: Texture2D) -> Image:
	var low := mask.resource_path.get_basename() + "_low.png"
	if ResourceLoader.exists(low):
		return load(low) as Image
	var image := mask.get_image()
	if image and image.is_compressed():
		image.decompress()
	return image


## Lofi is here now: take the shade of the stretch he is in.
static func look_from(at: Vector2) -> void:
	if _mask_rect.has_point(at):
		return
	for id: int in _worlds:
		if (_worlds[id]["rect"] as Rect2).has_point(at):
			_use(id)
			return


static func _use(id: int) -> void:
	var w: Dictionary = _worlds.get(id, {})
	_mask_owner = id
	_mask = w.get("mask")
	_mask_rect = w.get("rect", Rect2())
	for kind in _mats:
		_tell(_mats[kind], kind)


## 0..1: how much of the world's shade lies on this spot of the ground.
static func shade_at(at: Vector2) -> float:
	var here: Dictionary = _worlds.get(_mask_owner, {})
	if here.is_empty() or not (here["rect"] as Rect2).has_point(at):
		here = {}
		for w: Dictionary in _worlds.values():
			if (w["rect"] as Rect2).has_point(at):
				here = w
	if here.is_empty() or here["image"] == null:
		return 0.0
	var _mask_image: Image = here["image"]
	var rect: Rect2 = here["rect"]
	var per_px := Vector2(_mask_image.get_size()) / rect.size
	var sum := 0.0
	for d: Vector2 in [Vector2.ZERO, Vector2(10, 0), Vector2(-10, 0), Vector2(0, 6), Vector2(0, -6)]:      # (a body's width round his feet)
		var q := ((at + d - rect.position) * per_px).clamp(Vector2.ZERO, Vector2(_mask_image.get_size() - Vector2i.ONE))
		sum += _mask_image.get_pixel(int(q.x), int(q.y)).r
	return sum / 5.0


## Someone's colour for where they stand, easing over as they walk in and out of the shade.
static func in_shade(who: Node2D, delta: float) -> void:
	var want := Color.WHITE.lerp(SHADE_TINT, shade_at(who.global_position))
	want.a = who.modulate.a
	who.modulate = who.modulate.lerp(want, minf(9.0 * delta, 1.0)) if delta > 0.0 else want


# --- drawings: one for every sprite frame ------------------------------------------------------------------------------

static func read(json_path: String) -> Dictionary:
	if not _sets.has(json_path):
		_sets[json_path] = JSON.parse_string(FileAccess.get_file_as_string(json_path)) if FileAccess.file_exists(json_path) else {}
	return _sets[json_path]


## regions: sun -> view -> move -> [[x, y, w, h, offset x, offset y] per frame], in a sheet of ppm px a metre.
func use_drawings(regions: Dictionary, ppm: float) -> void:
	_regions = regions
	_ppm = ppm
	region_enabled = true
	scale = Vector2.ONE * GAME_PX_PER_M / ppm
	material = material_for("drawing")


func has_drawing(view: String, move: String) -> bool:
	return not _regions.is_empty() and (_regions["r"].get(view, {}) as Dictionary).has(move)


## The shadow that goes with one drawing of the body. A mirrored body uses the other light, mirrored too.
func show_drawing(view: String, move: String, i: int, flip: bool) -> void:
	var side := sun if not flip else ("l" if sun == "r" else "r")
	var rows: Array = ((_regions.get(side, {}) as Dictionary).get(view, {}) as Dictionary).get(move, [])
	if rows.is_empty():
		visible = false
		return
	var r: Array = rows[clampi(i, 0, rows.size() - 1)]
	visible = true
	region_rect = Rect2(r[0], r[1], r[2], r[3])
	flip_h = flip
	offset = Vector2(-float(r[4]) - float(r[2]) if flip else float(r[4]), r[5])


## Off the ground: its shadow stays down there and slides away from under it (screen px he is lifted).
static func slide(lift: float) -> Vector2:
	return LEAN * lift


# --- pictures without a body: laid down on the ground from their base line -----------------------------------------------

## Follows `of` (a sprite standing upright, its base on the parent's origin line): same picture, laid down.
func lay_down(of: Sprite2D) -> void:
	material = material_for("sprite")
	texture = of.texture
	region_enabled = of.region_enabled
	region_rect = of.region_rect
	flip_h = of.flip_h
	offset = of.offset
	var side := 1.0 if sun == "r" else -1.0
	# (x, up) -> (x + up * lean, down a little): the picture's own height becomes the shadow's length
	transform = Transform2D(Vector2(1, 0), Vector2(-LEAN.x * side, -LEAN.y), Vector2.ZERO) * of.transform
	visible = of.visible
