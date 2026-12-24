extends Node
## Pictures of the healing light. godot --path. res://tools/ProbeHeal.tscn -- <kill|rest|quiet|run> <x> <y> [hour] [weather]
## Writes build/clips/heal_<what>_<n>.png

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args()
	var what := a[0]
	Progress.file = "user://probe_heal.json"
	Progress.forget()
	TitleScreen.shown_once = true
	DayNight.hour = float(a[3]) if a.size() > 3 else 12.0
	DayNight.held = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	preload("res://tools/no_pad.gd").off()
	await get_tree().process_frame
	await get_tree().process_frame
	var story := village.get_node("Story") as Story
	for e in story.encounters:
		e.beaten = {0: true, 1: true, 2: true, 3: true}
	lofi.global_position = Vector2(float(a[1]), float(a[2]))
	await get_tree().create_timer(2.6).timeout
	lofi.hp = 40
	lofi.health_changed.emit(40, lofi.max_hp)
	var shots := [0.10, 0.22, 0.38, 0.6, 0.85, 1.1]
	match what:
		"kill":
			lofi.on_enemy_beaten()
		"run":
			Input.action_press("move_right")
			await get_tree().create_timer(0.3).timeout
			lofi.on_enemy_beaten()
		"quiet":
			lofi.calm = 60.0
			shots = [0.5, 1.2, 1.9, 2.6, 3.3, 4.0]
		"rest":
			var f: SaveFire = story.fires.values()[0]
			for id: String in story.fires:
				if (story.fires[id] as SaveFire).global_position.distance_to(lofi.global_position) < f.global_position.distance_to(lofi.global_position):
					f = story.fires[id]
			f.kindle()
			story.rest(f)
			DayNight.hour = float(a[3]) if a.size() > 3 else 12.0
			shots = [1.7, 2.1, 2.6, 3.1, 3.7, 4.3]
	var t0 := Time.get_ticks_msec()
	for i in shots.size():
		while Time.get_ticks_msec() - t0 < shots[i] * 1000.0:
			await get_tree().process_frame
		if a.size() > 3:
			DayNight.hour = float(a[3])
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		var at: Vector2 = get_viewport().get_canvas_transform() * lofi.global_position
		var k := im.get_width() / get_viewport().get_visible_rect().size.x
		im.get_region(Rect2i(Vector2i(at * k) - Vector2i(260, 300), Vector2i(520, 420))).save_png("res://build/clips/heal_%s_%d.png" % [what, i])
	Progress.forget()
	get_tree().quit()
