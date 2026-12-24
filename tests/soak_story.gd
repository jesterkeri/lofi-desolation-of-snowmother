extends SceneTree
## A robot walks the story's whole way by itself and fights whoever comes: village gate, gully, snowfield, forest, camp, thaw, rock spires.
## It finds what no single test does: somebody stuck, a hole in the floor, freed things that are still asked something.
##   Godot --headless --fixed-fps 60 --path. --script res://tests/soak_story.gd -- --seed=1 [--minutes=4]
## (it can't be hurt, so it gets everywhere; the clock is the game's, not the wall's)

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var minutes := 4.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed(int(a.get_slice("=", 1)))
		if a.begins_with("--minutes="):
			minutes = float(a.get_slice("=", 1))
	Progress.file = "user://soak_story.json"
	Progress.forget()
	FirstSteps.live = false
	var village: Room = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	root.add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	for i in 10:
		await physics_frame
	var way := PackedVector2Array()
	var routes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/routes.json"))
	for k in ["to_the_gate", "down_to_the_road"]:
		for q: Array in routes[k]:
			way.append(Vector2(q[0], q[1]))
	var road: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/road.json"))["routes"]
	for q: Array in road["snowfield"]["road"]:
		if q[0] > 6100.0:
			way.append(Vector2(q[0], q[1]))
	for k: Array in [["forest", "road"], ["last_clearing", "arrival"], ["last_clearing", "exit"]]:
		for q: Array in road[k[0]][k[1]]:
			way.append(Vector2(q[0], q[1]))
	var open: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/open.json"))["routes"]["open_land"]
	for q: Array in open["trail"]:
		if q[0] > 11900.0:
			way.append(Vector2(q[0], q[1]))
	lofi.global_position = way[0]
	var at := 0
	var stuck := 0
	var worst := 0
	var beaten := 0
	var held := {}
	var frames := int(minutes * 3600.0)
	for f in frames:
		lofi.invincible = true
		var goal := way[at]
		var foe: Node2D = null
		for e: Node2D in get_nodes_in_group("enemies"):
			if e.global_position.distance_to(lofi.global_position) < 420.0 and (foe == null or e.global_position.distance_to(lofi.global_position) < foe.global_position.distance_to(lofi.global_position)):
				foe = e
		var ice: Node2D = null
		if foe == null:
			for land in get_nodes_in_group("outland"):
				for t: Dictionary in (land as Outland).tiles:
					if t["loaded"]:
						for c in (t["standing"] as Node2D).get_children():
							if c is Breakable and not (c as Breakable).is_broken and String(c.name) == "GateIce" and (c as Node2D).global_position.distance_to(lofi.global_position) < 170.0:
								ice = c
		var to := (foe.global_position if foe else (ice.global_position + Vector2(0, -20) if ice else goal)) - lofi.global_position
		var dir := Vector2(to.x, to.y * 1.6).normalized()
		for p: Array in [["move_left", -dir.x], ["move_right", dir.x], ["move_up", -dir.y], ["move_down", dir.y]]:
			if float(p[1]) > 0.25:
				Input.action_press(p[0], float(p[1]))
			else:
				Input.action_release(p[0])
		if (foe or ice) and f % 14 == 0 and to.length() < 230.0:
			Input.action_press("attack")
		elif f % 14 == 2:
			Input.action_release("attack")
		var was := lofi.global_position
		await physics_frame
		if foe == null and ice == null:
			if lofi.global_position.distance_to(goal) < 60.0:
				at += 1
				stuck = 0
				if at >= way.size():
					print("the whole way done after %.1f minutes of play" % (f / 3600.0))
					break
			elif lofi.global_position.distance_to(was) < 1.0:
				stuck += 1
				if stuck == 90:
					held[str(lofi.global_position.round())] = str(goal)
					at = mini(at + 1, way.size() - 1)
					stuck = 0
		if f % 1800 == 0:
			print("%.1f min  at %s  way %d of %d  place %s  weather %s  level %d  beaten so far %d" % [f / 3600.0, lofi.global_position.round(), at, way.size(), village.hud.area, Weather.kind, Growth.level, village.get_node("Story").encounters.reduce(func(n: int, e: Encounter) -> int: return n + e.beaten.size(), 0)])
	print("held up at: ", held)
	var story := village.get_node("Story") as Story
	print("beaten: ", story.encounters.map(func(e: Encounter) -> String: return "%s %d/%d" % [e.name, e.beaten.size(), e.members().size()]))
	Progress.forget()
	quit()
