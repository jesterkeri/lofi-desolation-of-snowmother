extends SceneTree
## Does the straw dummy fall to five steady blows, wherever Lofi stands and however fast somebody presses? (The first lesson asks for
## it.) godot --headless --fixed-fps 60 --path. --script res://tests/probe_dummy.gd -- <frames between two presses> [enemies]
## "enemies": a club yeti that stands still instead of the dummy, to see whether the slam lands on whoever he fights.

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	FirstSteps.live = false
	var args := OS.get_cmdline_user_args()
	var every := int(args[0]) if not args.is_empty() else 12
	var village: Node = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	root.add_child(village)
	for i in 30:
		await physics_frame
	paused = false
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	var dummy := village.find_child("TrainingDummy", true, false) as TrainingDummy
	var fell := [0]
	dummy.toppled.connect(func() -> void: fell[0] += 1)
	var good := 0
	var all := 0
	for way in 8:
		for far: float in [70.0, 130.0, 200.0]:
			while dummy.down:
				await physics_frame
			var from := Vector2.from_angle(way * TAU / 8.0)
			from.y *= 0.5
			for i in 100:
				lofi.global_position = dummy.global_position + from * far
				lofi.velocity = Vector2.ZERO
				await physics_frame
			lofi.aim = -from.normalized()
			fell[0] = 0
			var hits := dummy.hits
			var most := -1
			for i in 60 + every * 40:
				if i % every == 0:
					Input.action_press("attack")
				elif i % every == 2:
					Input.action_release("attack")
				await physics_frame
				most = maxi(most, lofi.combo_index)
				if fell[0] > 0 or most == 4 and lofi.combo_index in [-1, 0]:
					break
			Input.action_release("attack")
			for i in 20:
				await physics_frame
			all += 1
			good += 1 if fell[0] > 0 else 0
			if fell[0] == 0:
				print("  from %s at %d: got to move %d, %d hits, still stands, he ends %d px away" % [from.snapped(Vector2(0.1, 0.1)), far, most + 1, dummy.hits - hits, lofi.global_position.distance_to(dummy.global_position)])
	print("a press every %d frames: toppled %d of %d" % [every, good, all])
	quit()
