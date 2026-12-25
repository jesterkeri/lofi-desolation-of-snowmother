extends Node
## Pictures of the assassin's poison in Lofi and of his stamina bar. godot --path. res://tools/ProbePoison.tscn -- <hour> <name> <x> <y> [phone]
## Writes build/clips/<name>_<n>.png: 0 to 5 poisoned, 6 out of breath.

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Progress.file = "user://probe_poison_%d.json" % OS.get_process_id()
	Progress.reset()
	FirstSteps.live = false
	TitleScreen.shown_once = true
	DayNight.hour = float(a[0])
	DayNight.held = true
	Growth.level = 8
	HitNumber._look()
	HitNumber.on = true                       # (whatever the settings on this computer say)
	if "phone" in a:
		TouchControls.active = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	preload("res://tools/no_pad.gd").off()
	await get_tree().process_frame
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	lofi.invincible = true
	lofi.global_position = Vector2(float(a[2]), float(a[3]))
	var story := get_tree().get_first_node_in_group("story") as Story
	for e in story.encounters:
		e.set_physics_process(false)
	await get_tree().create_timer(1.5).timeout
	var e := Encounter.enemy("dagger", 9)
	e.position = lofi.global_position + Vector2(240, 30)
	story.world.add_child(e)
	e.set("target", lofi)
	lofi.hp = int(lofi.max_hp * 0.62)
	lofi.poison(Growth.venom(9))
	lofi.stamina = 55.0
	lofi._stamina_wait = 9.0
	for i in 6:
		await get_tree().create_timer(0.42).timeout
		await _shot(a[1], i)
	e.queue_free()
	lofi.cure()
	lofi.stamina = 0.0
	lofi._stamina_wait = 0.0
	Input.action_press("move_right")
	Input.action_press("sprint")
	lofi.winded = true
	await get_tree().create_timer(0.4).timeout
	await _shot(a[1], 6)
	Progress.forget()
	get_tree().quit()


func _shot(name_: String, i: int) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/clips/%s_%d.png" % [name_, i])
