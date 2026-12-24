class_name LofiShadow
extends CastShadow
## Lofi's own shadow: for every drawing of him there is one of his body, cape and sword pressed flat on the ground
## (art_3d/lofi_shadow.py). Looks at the sprite that is showing and picks the shadow that belongs to it.

const DIR := "res://art/characters/lofi3d/"

var _lofi: Node2D
var _rig: Node2D
var _late := false                                  ## the attacks' shadows come with the attacks (LateArt)
var _where := {}                                    ## view -> {picture: {region: [move, frame]}}
var _sheets := {}


func _ready() -> void:
	name = "CastShadow"
	_lofi = get_parent() as Node2D
	_rig = _lofi.get_node("Rig")
	var data := CastShadow.read(DIR + "lofi3d_shadow.json")
	if data.is_empty() or not ResourceLoader.exists(DIR + "lofi3d_shadow.png"):
		visible = false
		set_process(false)
		return
	use_drawings(data["shadows"], float(data["px_per_m"]))
	_sheets["body"] = load(DIR + "lofi3d_shadow.png")
	texture = _sheets["body"]
	var oval := _lofi.get_node_or_null("Shadow") as CanvasItem
	if oval:
		oval.visible = false                        # the plain dark oval he had until 23 Dec
	LateArt.when("attacks", func() -> void:
		if is_inside_tree() and ResourceLoader.exists(DIR + "lofi3d_atk_shadow.png"):
			_sheets["atk"] = load(DIR + "lofi3d_atk_shadow.png")
			_late = true)


func _process(delta: float) -> void:
	CastShadow.look_from(_lofi.global_position)
	CastShadow.in_shade(_lofi, delta)
	var view := _lofi.get("_view") as SpriteView
	if view == null or not _rig.visible or not view.is_visible_in_tree():
		visible = false
		return
	var now := drawing_of(view)
	if now.is_empty():
		visible = false
		return
	var late: bool = SpriteView.on_packed_sheet(now[0])
	var data := CastShadow.read(DIR + "lofi3d_shadow.json")
	if late and not _late:
		visible = false
		return
	_regions = data["late"] if late else data["shadows"]
	texture = _sheets["atk" if late else "body"]
	show_drawing(view.view_key, now[0], now[1], _rig.scale.x < 0.0)
	position = CastShadow.slide(maxf(-_rig.position.y, 0.0))
	modulate.a = _rig.modulate.a


## [move, frame] of the drawing this view shows right now.
func drawing_of(view: SpriteView) -> Array:
	var meta := SpriteView.info()
	var atk := view.get_node_or_null("BodyAtk") as Sprite2D
	if atk and atk.visible:
		if not _where.has(view.view_key):
			var all := {}
			var groups: Dictionary = meta["views"][view.view_key].get("groups", {})
			for g in groups:
				if not groups[g].has("regions"):
					continue
				for m in groups[g]["regions"]:
					var rows: Array = groups[g]["regions"][m]
					for i in rows.size():
						var r: Array = rows[i]
						var page := String(groups[g]["pages"][int(r[0])])
						if not all.has(page):
							all[page] = {}
						all[page][Rect2(r[1], r[2], r[3], r[4])] = [m, i]
			_where[view.view_key] = all
		if atk.texture == null:
			return []
		return (_where[view.view_key].get(atk.texture.resource_path.get_file(), {}) as Dictionary).get(atk.region_rect, [])
	var body := view.get_node("Body") as Sprite2D
	for m in meta["anims"]:
		var a: Dictionary = meta["anims"][m]
		if a["group"] == "body" and body.frame >= int(a["start"]) and body.frame < int(a["start"]) + int(a["frames"]):
			return [m, body.frame - int(a["start"])]
	return []
