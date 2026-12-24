extends SceneTree
## Does a flash step out of the way always beat a wolf's leap? One leap from each of 24 directions, dodged to either side.
## godot --headless --path. --fixed-fps 60 -s tests/probe_dodge.gd
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var bad := 0
	var world := Node2D.new()
	root.add_child(world)
	var lofi: Lofi = load("res://scenes/player/Lofi.tscn").instantiate()
	world.add_child(lofi)
	lofi.mouse_enabled = false
	for k in 48:
		lofi.global_position = Vector2.ZERO
		lofi.velocity = Vector2.ZERO
		lofi.hp = 100
		for i in 75:                             # rested: no safety left from the last bite, the dash ready
			await physics_frame
		lofi.global_position = Vector2.ZERO
		var wolf := DireWolf.new()
		var a := TAU * (k / 2) / 24.0
		wolf.position = Vector2(cos(a), sin(a) * 0.5) * 292.0
		wolf.target = lofi
		world.add_child(wolf)
		await physics_frame
		wolf._face = (lofi.global_position - wolf.global_position).normalized()
		wolf._go(DireWolf.S.WINDUP)
		wolf.look.modulate.a = 1.0
		for i in 60:
			await physics_frame
			if wolf.state == DireWolf.S.LUNGE:
				break
		var hp := lofi.hp
		var side := Vector2(-wolf._lunge_dir.y, wolf._lunge_dir.x) * (1.0 if k % 2 == 0 else -1.0)
		var key := ("move_right" if side.x > 0.0 else "move_left") if absf(side.x) > absf(side.y) else ("move_down" if side.y >= 0.0 else "move_up")
		Input.action_press(key)
		Input.action_press("flash_step")
		var log := ""
		for i in 34:
			await physics_frame
			if i == 1:
				Input.action_release("flash_step")
			if lofi.hp < hp and log == "":
				log = "HIT frame %d, wolf %s at %s, Lofi at %s, invincible %s" % [i, DireWolf.S.keys()[wolf.state], wolf.global_position.round(), lofi.global_position.round(), lofi.invincible]
		Input.action_release(key)
		if log != "":
			bad += 1
			print("from %3d deg, dodge %s: %s" % [rad_to_deg(a), key, log])
		wolf.queue_free()
		await process_frame
	print("%d of 48 dodges were bitten" % bad)
	world.queue_free()
	await process_frame
	quit()
