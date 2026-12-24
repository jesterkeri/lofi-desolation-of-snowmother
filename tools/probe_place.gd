extends Node
## Pictures of enemies at their places on the trail, and is there room for them? godot --path. --position 7000,4000 res://tools/ProbePlace.tscn -- "<name of the encounter>" ...
## Writes build/clips/place_<n>_<second>.png
func _ready() -> void:
	Progress.file = "user://probe_place.json"
	Progress.reset()
	FirstSteps.live = false
	DayNight.hour = 12.0
	DayNight.held = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	await get_tree().process_frame
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	preload("res://tools/no_pad.gd").off()
	var story: Story = village.find_children("*", "Story", true, false)[0] if not village.find_children("*", "Story", true, false).is_empty() else null
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/clips"))
	var n := 0
	for name_ in OS.get_cmdline_user_args():
		var en: Encounter = story.encounters.filter(func(e: Encounter) -> bool: return e.name == name_.to_pascal_case())[0]
		lofi.global_position = en.global_position + Vector2(-360, 90)
		lofi.velocity = Vector2.ZERO
		lofi.hp = lofi.max_hp
		for t in [1.2, 1.6, 1.6]:
			await get_tree().create_timer(t).timeout
			lofi.hp = lofi.max_hp
			get_viewport().get_texture().get_image().save_png("res://build/clips/place_%d_%s.png" % [n, "abc"[[1.2, 1.6].find(t)]])
		var space := village.get_world_2d().direct_space_state
		for w: Dictionary in en.members():
			var q := PhysicsShapeQueryParameters2D.new()
			var c := CircleShape2D.new()
			c.radius = 30.0
			q.shape = c
			q.collision_mask = 1
			q.transform = Transform2D(0.0, w["at"])
			print(name_, " ", w["kind"], " at ", w["at"], " free: ", space.intersect_shape(q).is_empty(), " awake ", en.awake, " living ", en.living.size(), " lofi at ", lofi.global_position)
		n += 1
	get_tree().quit()
