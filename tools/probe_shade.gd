extends Node
## Pictures of the village with and without the shadows, same spots: godot --path. res://tools/ProbeShade.tscn -- 3820,150 1450,1520
##   -> build/clips/shade_<n>_on.png / _off.png
var spots: Array[Vector2] = []
var village: Node2D
var lofi: Lofi
var _k := 0
var _t := 0.0
var _off := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		spots.append(Vector2(float(a.get_slice(",", 0)), float(a.get_slice(",", 1))))
	village = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	lofi = village.find_child("Lofi", true, false)
	lofi.mouse_enabled = false
	for a in ["move_left", "move_right", "move_up", "move_down", "attack", "flash_step", "sprint"]:      # a controller lying around must not move him
		if InputMap.has_action(a):
			InputMap.action_erase_events(a)
	lofi.global_position = spots[0]
	var w := DireWolf.new()                    # one of each to look at, standing still
	w.position = spots[0] + Vector2(260, 60)
	w.set_physics_process(false)
	village.find_child("World", true, false).add_child(w)


func _process(delta: float) -> void:
	_t += delta
	if _t < (3.0 if _k == 0 and not _off else 0.9):
		return
	_t = 0.0
	get_viewport().get_texture().get_image().save_png("res://build/clips/shade_%d_%s.png" % [_k, "off" if _off else "on"])
	if not _off:
		_off = true
		_show(false)
		return
	_off = false
	_show(true)
	_k += 1
	if _k >= spots.size():
		get_tree().quit()
		return
	lofi.global_position = spots[_k]


func _show(on: bool) -> void:
	for n in get_tree().root.find_children("*", "Sprite2D", true, false):
		if n is CastShadow or n is WorldShade:
			(n as Sprite2D).self_modulate.a = 1.0 if on else 0.0
