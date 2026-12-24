class_name WorldShade
extends Sprite2D
## The shade every tree, hut, fence and rock of a level throws on its ground: one mask from the 3D world
## (art_3d/world_shadow.py, tools/art/pack_cast_shadows.py). Drawn over the ground, under everyone's own shadow.

@export var rect := Rect2()                         ## where the mask lies in the world


func _ready() -> void:
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	position = rect.position
	scale = rect.size / texture.get_size()
	material = CastShadow.material_for("world")


func _enter_tree() -> void:
	CastShadow.set_world(texture, rect, get_instance_id())


func _exit_tree() -> void:
	CastShadow.set_world(null, Rect2(), get_instance_id())
