extends Node
## Pictures of the blue light that shows the way. godot --path. res://tools/ProbeWay.tscn -- <x> <y> <hour> [seen,seen...]
## Writes build/clips/way_<n>.png

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args()
	Progress.file = "user://probe_way_%d.json" % OS.get_process_id()
	Progress.forget()
	FirstSteps.file = "user://probe_way_steps_%d.json" % OS.get_process_id()
	var f := FileAccess.open(FirstSteps.file, FileAccess.WRITE)
	f.store_string(JSON.stringify(Array(a[3].split(",")) if a.size() > 3 else ["run"]))
	f.close()
	TitleScreen.shown_once = true
	DayNight.hour = float(a[2])
	DayNight.held = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	preload("res://tools/no_pad.gd").off()
	await get_tree().process_frame
	lofi.global_position = Vector2(float(a[0]), float(a[1]))
	for i in 40:
		await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	var name_ := a[4] if a.size() > 4 else "way"
	for i in 6:
		while Time.get_ticks_msec() - t0 < 430 * i + 150:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		var k := im.get_width() / get_viewport().get_visible_rect().size.x
		var at: Vector2 = get_viewport().get_canvas_transform() * lofi.global_position * k
		var r := Rect2i(Vector2i(at) - Vector2i(300, 250), Vector2i(600, 400)).intersection(Rect2i(Vector2i.ZERO, im.get_size()))
		var out := Image.create(600, 400, false, im.get_format())
		out.blit_rect(im, r, r.position - (Vector2i(at) - Vector2i(300, 250)))
		out.save_png("res://build/clips/%s_%d.png" % [name_, i])
	Progress.forget()
	DirAccess.remove_absolute(FirstSteps.file)
	get_tree().quit()
