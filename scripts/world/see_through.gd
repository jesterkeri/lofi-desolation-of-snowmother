class_name SeeThrough
extends Node
## Something that can hide somebody. It simply draws over him where it is in front (Y-sort), so only the covered part of him disappears. On that part, and
## only there, it draws his faint outline. The same for whoever hunts him. For some hours that day the tall rocks turned half see-through instead: he
## looked like a ghost standing in front of them. Put it as a child of a Y-sorted node whose Sprite2D is "../Sprite". The things themselves do nothing:
## one look a frame goes through the few who can be hidden and asks only the things that stand where they are.

@export var sprite_path := NodePath("../Sprite")

const CELL := 400.0                             ## px: the world in squares, so a look finds the things near somebody at once
const NEAR := 1500.0                            ## px from Lofi: further away nobody sees an enemy anyway
const FADE_IN := 8.0                            ## per second
const FADE_OUT := 5.0
const ROOM := 4.0                               ## px of his sheet round the drawing, for the line outside it

static var _grid := {}                          ## square -> {id: thing}
static var _busy := {}                          ## id -> thing with an outline on it just now
static var _eye: Eye
static var _lofi_amount := 0.0
static var _shapes := {}                        ## picture -> where it is solid
static var _book := {}                          ## the ready-made ones (tools/art/split_grounds.py)

var _spr: Sprite2D
var _shape: Dictionary                          ## {bits, cells: Vector2i, over: Vector2}
var _area: Rect2                                ## where the picture lies in the world
var _into: Transform2D                          ## from the world onto the picture (its own px)
var _foot := 0.0                                ## whoever stands above this line is behind it
var _squares: Array[Vector2i] = []
var _outlines := {}                             ## who (id) -> {sprite, amount, now}


class Eye extends Node:
	func _process(delta: float) -> void:
		SeeThrough.look(get_tree(), delta)


static func any_covering() -> bool:
	return _lofi_amount > 0.0


## 0..1: how clearly Lofi's outline shows, where it shows most.
static func max_amount() -> float:
	return _lofi_amount


## This thing's outline of somebody: {sprite, amount}, or empty.
func outline_of(who: Node2D) -> Dictionary:
	return _outlines.get(who.get_instance_id(), {})


func _ready() -> void:
	_spr = get_node_or_null(sprite_path) as Sprite2D
	if _spr == null or _spr.texture == null:
		return
	_shape = shape_of(_spr.texture)
	var t := _spr.get_global_transform()
	_area = t * _spr.get_rect()
	_into = t.affine_inverse()
	_foot = (get_parent() as Node2D).global_position.y
	for x in range(floori(_area.position.x / CELL), floori(_area.end.x / CELL) + 1):
		for y in range(floori(_area.position.y / CELL), floori(_area.end.y / CELL) + 1):
			var c := Vector2i(x, y)
			_squares.append(c)
			(_grid.get_or_add(c, {}) as Dictionary)[get_instance_id()] = self
	if _eye == null or not is_instance_valid(_eye):
		_eye = Eye.new()
		_eye.name = "SeeThroughEye"
		_eye.process_priority = 100                 # after everybody has moved and chosen a drawing
		get_tree().root.add_child.call_deferred(_eye)


func _exit_tree() -> void:
	for c in _squares:
		if _grid.has(c):
			(_grid[c] as Dictionary).erase(get_instance_id())
			if (_grid[c] as Dictionary).is_empty():
				_grid.erase(c)
	_squares.clear()
	_busy.erase(get_instance_id())


## Where a picture is solid, one bit for every few px: from the book, or read from the picture itself (in the browser that makes the whole
## game wait for the graphics card, so everything in the world should be in the book).
static func shape_of(tex: Texture2D) -> Dictionary:
	var path := tex.resource_path
	if _shapes.has(path) and path != "":
		return _shapes[path]
	if _book.is_empty():
		_book = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/outlines.json"))
	var out := {}
	if (_book["of"] as Dictionary).has(path):
		var b: Array = _book["of"][path]
		var cell := float(_book["cell"])
		out = {"bits": Marshalls.base64_to_raw(b[2]), "cells": Vector2i(ceili(float(b[0]) / cell), ceili(float(b[1]) / cell)), "over": Vector2(b[0], b[1]) / cell}
	else:
		var img := tex.get_image()
		if img == null:
			return {}
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.resize(maxi(ceili(img.get_width() / 8.0), 1), maxi(ceili(img.get_height() / 8.0), 1), Image.INTERPOLATE_BILINEAR)
		var cells := Vector2i(img.get_size())
		var bits := PackedByteArray()
		bits.resize((cells.x * cells.y + 7) / 8)
		for y in cells.y:
			for x in cells.x:
				if img.get_pixel(x, y).a > 0.5:
					var i := y * cells.x + x
					bits[i >> 3] |= 1 << (i & 7)
		out = {"bits": bits, "cells": cells, "over": Vector2(cells)}
	if path != "":
		_shapes[path] = out
	return out


# --- one look a frame ----------------------------------------------------------------------------------------------------

static func look(tree: SceneTree, delta: float) -> void:
	var lofi := tree.get_first_node_in_group("player") as Node2D
	if lofi:
		_look_for(lofi, body_of(lofi))
		for e: Node in tree.get_nodes_in_group("enemies"):
			if e is Node2D and (e as Node2D).global_position.distance_squared_to(lofi.global_position) < NEAR * NEAR:
				_look_for(e, body_of(e))
	_lofi_amount = 0.0
	for id: int in _busy.keys():
		var thing: SeeThrough = _busy[id]
		thing._fade(delta)
		if lofi:
			_lofi_amount = maxf(_lofi_amount, float(thing.outline_of(lofi).get("amount", 0.0)))


## The sprite somebody is drawn with just now, or null.
static func body_of(who: Node2D) -> Sprite2D:
	var s: Sprite2D = null
	if who.has_method("body_sprite"):
		s = who.call("body_sprite")
	elif who.get("view") is BeastView:
		s = (who.get("view") as BeastView)._body
	return s if s and s.texture and s.is_visible_in_tree() else null


static func _look_for(who: Node2D, body: Sprite2D) -> void:
	if body == null:
		return
	var box := body.get_global_transform() * body.get_rect()
	var y := who.global_position.y
	var asked := {}
	for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for cy in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			var here: Dictionary = _grid.get(Vector2i(cx, cy), {})
			for id: int in here:
				if asked.has(id):
					continue
				asked[id] = true
				var thing: SeeThrough = here[id]
				if y < thing._foot and thing._area.intersects(box) and thing._hides(box):
					thing._draw_outline(who, body)


## Does something solid of it lie over the drawing? Looks at a dozen spots in the drawing's middle (its edges are empty).
func _hides(box: Rect2) -> bool:
	if not is_instance_valid(_spr) or not _spr.is_visible_in_tree():
		return false
	if _shape.is_empty():
		return true
	var cells: Vector2i = _shape["cells"]
	var bits: PackedByteArray = _shape["bits"]
	var from := _spr.get_rect()
	var per_px: Vector2 = (_shape["over"] as Vector2) / from.size
	for down: float in [0.2, 0.42, 0.64, 0.86]:
		for across: float in [0.5, 0.28, 0.72]:
			var c := Vector2i(((_into * (box.position + box.size * Vector2(across, down))) - from.position) * per_px)
			if c.x >= 0 and c.y >= 0 and c.x < cells.x and c.y < cells.y:
				var i := c.y * cells.x + c.x
				if bits[i >> 3] & (1 << (i & 7)) != 0:
					return true
	return false


func _draw_outline(who: Node2D, body: Sprite2D) -> void:
	var id := who.get_instance_id()
	if not _outlines.has(id):
		var s := Sprite2D.new()
		s.name = "Outline"
		s.region_enabled = true
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/fx/xray_outline.gdshader")
		m.set_shader_parameter("thing", _spr.texture)
		var r := _spr.get_rect()
		m.set_shader_parameter("thing_x", Vector3(_into.x.x, _into.y.x, _into.origin.x - r.position.x) / r.size.x)
		m.set_shader_parameter("thing_y", Vector3(_into.x.y, _into.y.y, _into.origin.y - r.position.y) / r.size.y)
		s.material = m
		_spr.add_child(s)
		_outlines[id] = {"sprite": s, "amount": 0.0, "now": true}
		_busy[get_instance_id()] = self
	_outlines[id]["now"] = true
	copy_drawing(_outlines[id]["sprite"], body)


## The same drawing at the same place, with a little room round it for the line.
static func copy_drawing(s: Sprite2D, body: Sprite2D) -> void:
	var sheet := body.texture.get_size()
	var part := body.region_rect if body.region_enabled else Rect2(Vector2.ZERO, sheet)
	if body.hframes > 1 or body.vframes > 1:
		part = Rect2(part.position + Vector2(body.frame_coords) * part.size / Vector2(body.hframes, body.vframes), part.size / Vector2(body.hframes, body.vframes))
	s.texture = body.texture
	s.region_rect = part.grow(ROOM)
	s.centered = body.centered
	s.offset = body.offset if body.centered else body.offset - Vector2(ROOM, ROOM)
	s.flip_h = body.flip_h
	s.flip_v = body.flip_v
	s.global_transform = body.global_transform
	(s.material as ShaderMaterial).set_shader_parameter("drawing", Vector4(part.position.x / sheet.x, part.position.y / sheet.y, part.end.x / sheet.x, part.end.y / sheet.y))


func _fade(delta: float) -> void:
	for id: int in _outlines.keys():
		var o: Dictionary = _outlines[id]
		o["amount"] = move_toward(o["amount"], 1.0 if o["now"] else 0.0, (FADE_IN if o["now"] else FADE_OUT) * delta)
		if not o["now"]:                               # he has come out: the line goes with him while it fades
			var who := instance_from_id(id) as Node2D if is_instance_id_valid(id) else null
			var body := body_of(who) if who and who.is_inside_tree() else null
			if body:
				copy_drawing(o["sprite"], body)
			else:
				o["amount"] = 0.0
		o["now"] = false
		((o["sprite"] as Sprite2D).material as ShaderMaterial).set_shader_parameter("amount", o["amount"])
		if o["amount"] <= 0.0:
			(o["sprite"] as Sprite2D).queue_free()
			_outlines.erase(id)
	if _outlines.is_empty():
		_busy.erase(get_instance_id())
