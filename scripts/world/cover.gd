class_name Cover
extends Node2D
## Somebody so big that he can hide Lofi: the wounded mammoth. The same rule as behind a rock, for something that moves and whose drawing changes all the time: where its body lies over him, his thin
## outline shows on it. Put it into the big one, after its view.

const FADE_IN := 8.0                            ## per second
const FADE_OUT := 5.0

var view: BeastView                             ## the drawing of the big one
var _line: Sprite2D
var _amount := 0.0


func _ready() -> void:
	process_priority = 101                          # after everybody has moved and chosen a drawing
	_line = Sprite2D.new()
	_line.name = "Outline"
	_line.region_enabled = true
	_line.visible = false
	_line.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/xray_outline.gdshader")
	_line.material = m
	add_child(_line)


## 0..1: how clearly it shows just now.
func amount() -> float:
	return _amount


func _process(delta: float) -> void:
	var lofi := get_tree().get_first_node_in_group("player") as Node2D
	var his := SeeThrough.body_of(lofi) if lofi else null
	var hides := false
	if his and view and is_instance_valid(view) and view.is_visible_in_tree():
		var body := view._body
		# he stands behind it, and its drawing reaches over his
		hides = lofi.global_position.y < (get_parent() as Node2D).global_position.y \
				and (body.get_global_transform() * body.get_rect()).intersects(his.get_global_transform() * his.get_rect())
	_amount = move_toward(_amount, 1.0 if hides else 0.0, (FADE_IN if hides else FADE_OUT) * delta)
	_line.visible = _amount > 0.0 and his != null
	if not _line.visible:
		return
	SeeThrough.copy_drawing(_line, his)
	lay(_line, view._body, _amount)


## How a place in the world lands on the drawing that hides him (`body`): a piece of a big sheet, perhaps mirrored, perhaps leaning. The outline only shows where that one is solid.
static func lay(line: Sprite2D, body: Sprite2D, clear: float) -> void:
	var m := line.material as ShaderMaterial
	var into := body.get_global_transform().affine_inverse()
	var r := body.get_rect()
	var part := body.region_rect
	var sheet := body.texture.get_size()
	var kx := part.size.x / (r.size.x * sheet.x) * (-1.0 if body.flip_h else 1.0)
	var ky := part.size.y / (r.size.y * sheet.y)
	var x0 := (part.end.x if body.flip_h else part.position.x) / sheet.x
	m.set_shader_parameter("thing", body.texture)
	m.set_shader_parameter("thing_x", Vector3(into.x.x * kx, into.y.x * kx, x0 + (into.origin.x - r.position.x) * kx))
	m.set_shader_parameter("thing_y", Vector3(into.x.y * ky, into.y.y * ky, part.position.y / sheet.y + (into.origin.y - r.position.y) * ky))
	m.set_shader_parameter("thing_part", Vector4(part.position.x / sheet.x, part.position.y / sheet.y, part.end.x / sheet.x, part.end.y / sheet.y))
	m.set_shader_parameter("amount", clear)
