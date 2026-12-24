extends Node
## One picture of the main menu, on any window shape. godot --path. --resolution 1560x720 res://tools/ProbeTitle.tscn -- <name> [save] [row]
## Writes build/clips/title_<name>.png; "save" shows it as with a saved game (Continue).

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args()
	Progress.file = "user://probe_title.json"
	Progress.forget()
	if a.has("save"):
		Progress.save()
	await get_tree().process_frame
	var t := TitleScreen.open(get_tree())
	if a.size() > 2:
		t.focus = int(a[2])
	await get_tree().create_timer(2.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/clips/title_%s.png" % a[0])
	Progress.forget()
	get_tree().quit()
