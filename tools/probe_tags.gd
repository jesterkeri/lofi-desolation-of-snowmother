extends Node
## Pictures of the levels and health bars over the enemies. godot --path. res://tools/ProbeTags.tscn -- <hour> <Lofi's level> <name> <kind:level:right:down[:hurt]> ...
## Writes build/clips/<name>_<n>.png. A kind with ! behind it has not seen him yet.

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Progress.file = "user://probe_tags_%d.json" % OS.get_process_id()
	Progress.reset()
	FirstSteps.live = false
	TitleScreen.shown_once = true
	DayNight.hour = float(a[0])
	DayNight.held = true
	Growth.level = int(a[1])
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	preload("res://tools/no_pad.gd").off()
	await get_tree().process_frame
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	lofi.invincible = true
	lofi.global_position = Vector2(14900, -1650)
	var story := get_tree().get_first_node_in_group("story") as Story
	for e in story.encounters:
		e.set_physics_process(false)
	await get_tree().create_timer(1.5).timeout
	for w in a.slice(3):
		var p := w.split(":")
		var kind := p[0].trim_suffix("!")
		var e := Encounter.enemy(kind, int(p[1]))
		e.position = lofi.global_position + Vector2(float(p[2]), float(p[3]))
		story.world.add_child(e)
		if p[0].ends_with("!"):
			e.set("target", null)
		if p.size() > 4:
			get_tree().create_timer(0.55).timeout.connect(func() -> void: e.call("take_hit", int(p[4]), lofi.global_position, Vector2.RIGHT))
	for i in 3:
		await get_tree().create_timer(0.75 if i == 0 else 0.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/clips/%s_%d.png" % [a[2], i])
	Progress.forget()
	get_tree().quit()
