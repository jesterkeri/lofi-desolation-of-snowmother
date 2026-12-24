extends Node
## Pictures of the green lights that carry points to Lofi. godot --path. res://tools/ProbePoints.tscn -- <encounter number> <hour> <name>
## Writes build/clips/<name>_<n>.png

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args()
	Progress.file = "user://probe_points_%d.json" % OS.get_process_id()
	Progress.forget()
	FirstSteps.live = false
	TitleScreen.shown_once = true
	DayNight.hour = float(a[1])
	DayNight.held = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	preload("res://tools/no_pad.gd").off()
	await get_tree().process_frame
	await get_tree().process_frame
	var story := village.get_node("Story") as Story
	var en := story.encounters[int(a[0])]
	lofi.global_position = en.global_position + Vector2(-330, 60)
	var till := Time.get_ticks_msec() + 2200
	while Time.get_ticks_msec() < till:
		lofi.invincible = true
		await get_tree().process_frame
	var foe := en.living[0]
	foe.global_position = lofi.global_position + Vector2(260, -30)
	lofi.face_toward(Vector2.RIGHT)
	foe.call("take_hit", 99, lofi.global_position, Vector2.RIGHT)
	var t0 := Time.get_ticks_msec()
	for i in 12:
		while Time.get_ticks_msec() - t0 < 150 * i + 100:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		var k := im.get_width() / get_viewport().get_visible_rect().size.x
		var at := Vector2i(get_viewport().get_canvas_transform() * lofi.global_position * k)
		im.get_region(Rect2i(at - Vector2i(170, 260), Vector2i(560, 360))).save_png("res://build/clips/%s_%d.png" % [a[2], i])
		if i == 9:
			im.get_region(Rect2i(0, im.get_height() - 180, 560, 180)).save_png("res://build/clips/%s_hud.png" % a[2])
	Progress.forget()
	get_tree().quit()
