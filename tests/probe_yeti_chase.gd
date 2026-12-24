extends SceneTree
## How fast the club yeti really gets about: seconds until he strikes a Lofi who stands still 800 px away, and whether he
## catches one who runs away. godot --headless --path. --fixed-fps 60 -s tests/probe_yeti_chase.gd
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	seed(4)
	for away in [false, true]:
		var world := Node2D.new()
		root.add_child(world)
		var lofi: Lofi = load("res://scenes/player/Lofi.tscn").instantiate()
		world.add_child(lofi)
		lofi.mouse_enabled = false
		var y := YetiMob.new()
		y.position = Vector2(-800, 0)
		y.target = lofi
		world.add_child(y)
		await physics_frame
		y._cool = 0.0
		if away:
			y.position = Vector2(-300, 0)
			Input.action_press("move_right")
		var ran := 0
		var struck := -1.0
		var hit := -1.0
		var gaps := []
		for i in 60 * 9:
			await physics_frame
			ran += 1 if y.view.move == "run" else 0
			if struck < 0.0 and (y.state == YetiMob.S.SWING or y.state == YetiMob.S.SMASH):
				struck = i / 60.0
			if hit < 0.0 and lofi.hp < lofi.max_hp:
				hit = i / 60.0
			lofi.hp = lofi.max_hp
			Engine.time_scale = 1.0
			if i % 90 == 0:
				gaps.append(int(YetiMob._floor(y.global_position - lofi.global_position).length()))
		Input.action_release("move_right")
		print("%s: first blow starts after %.1f s, first hit after %.1f s, running %d%% of the time, gap every 1.5 s: %s" % ["Lofi runs away" if away else "Lofi stands 800 px off", struck, hit, ran * 100 / 540, gaps])
		world.queue_free()
		await process_frame
	quit()
