extends Node
## Pictures of the hunt (scripts/modes/hunt.gd): godot --path. res://tools/ProbeHunt.tscn -- <x> <y> <seconds> | -- end
## Writes build/clips/hunt_<x>_<y>.png or hunt_end.png. He can't be hurt in them.
func _ready() -> void:
	preload("res://tools/no_pad.gd").out_of_sight()
	Progress.file = "user://probe_hunt.json"
	Progress.forget()
	Growth.level = 4
	Progress.save()
	var a := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/clips"))
	var hunt := Hunt.new()
	add_child(hunt)
	await get_tree().process_frame
	preload("res://tools/no_pad.gd").off()
	for i in 12:
		await get_tree().physics_frame
	hunt.lofi.mouse_enabled = false
	hunt.lofi.invincible = true
	var name_ := "end"
	if a.size() >= 3:
		name_ = "%s_%s" % [a[0], a[1]]
		hunt.lofi.global_position = Vector2(float(a[0]), float(a[1]))
		hunt._gap = 0.0
		hunt.t = 60.0
		await get_tree().create_timer(float(a[2])).timeout
	else:
		await get_tree().create_timer(1.5).timeout
		hunt.over = true
		HuntPage.show_run(hunt, {"time_ms": 272000, "kills": 23, "level": 4, "best_ms": 272000, "record": true})
		await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png("res://build/clips/hunt_%s.png" % name_)
	Progress.locked = false
	Progress.forget()
	get_tree().quit()
