extends Node
## Pictures of a save fire burning, or of the roll. godot --path. res://tools/ProbeFire.tscn -- <village|snowfield|camp|roll>
## Writes build/clips/fire_<id>_<n>.png

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var id := OS.get_cmdline_user_args()[0]
	Progress.file = "user://probe_fire.json"
	Progress.forget()
	TitleScreen.shown_once = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	await get_tree().process_frame
	await get_tree().process_frame
	var story := village.get_node("Story") as Story
	for e in story.encounters:
		e.beaten = {0: true, 1: true, 2: true, 3: true}
	var shots := [2.2, 2.4]
	if id == "roll":
		lofi.global_position = Vector2(5500, 1700)
		shots = [0.0, 0.1, 0.2, 0.3, 0.4, 0.5]
	else:
		var f: SaveFire = story.fires[id]
		lofi.global_position = f.stand
		await get_tree().create_timer(0.6).timeout
		f.kindle()
	await get_tree().create_timer(1.2).timeout
	if id == "roll":
		Input.action_press("move_right")
		await get_tree().create_timer(0.35).timeout
		Input.action_press("roll")
		await get_tree().physics_frame
		await get_tree().physics_frame
		Input.action_release("roll")
	var t0 := Time.get_ticks_msec()
	for i in shots.size():
		while Time.get_ticks_msec() - t0 < shots[i] * 1000.0:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/clips/fire_%s_%d.png" % [id, i])
	Progress.forget()
	get_tree().quit()
