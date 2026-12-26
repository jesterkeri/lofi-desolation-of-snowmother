extends SceneTree
## Headless logic tests (top-down). Run: tools/run_tests.ps1
## Each test builds a tiny world, presses keys through the Input singleton and steps physics
## frames. These prove the movement rules; feel and looks are checked by playing.

var _failures := 0
var _passes := 0
var _world: Node2D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_idle_at_start()
	await _test_straight_speed()
	await _test_diagonal_not_faster()
	await _test_eight_facings()
	await _test_wall_blocks()
	await _test_flash_step_distance_and_invincibility()
	await _test_flash_step_diagonal()
	await _test_flash_step_cooldown()
	await _test_attack_hits_in_aim_direction()
	await _test_attack_misses_behind()
	print("\n%d passed, %d failed" % [_passes, _failures])
	quit(1 if _failures > 0 else 0)


# --- Helpers --------------------------------------------------------------------------------

func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("  PASS  ", label)
	else:
		_failures += 1
		print("  FAIL  ", label)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _release_all() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "attack", "flash_step"]:
		Input.action_release(a)


## Fresh empty world with Lofi at the origin, optionally with a wall at wall_x.
func _setup(wall_x := 0.0) -> Lofi:
	_release_all()
	Engine.time_scale = 1.0
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	if wall_x != 0.0:
		var wall := StaticBody2D.new()
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(40, 2000)
		shape.shape = rect
		wall.position = Vector2(wall_x, 0)
		wall.add_child(shape)
		_world.add_child(wall)
	var lofi: Lofi = load("res://scenes/player/Lofi.tscn").instantiate()
	_world.add_child(lofi)
	await _frames(5)
	return lofi


func _press_for(action: String, frames: int) -> void:
	Input.action_press(action)
	await _frames(frames)
	Input.action_release(action)


# --- Tests -----------------------------------------------------------------------------------

func _test_idle_at_start() -> void:
	print("Start")
	var lofi := await _setup()
	await _frames(10)
	_check(lofi.state == Lofi.State.IDLE, "IDLE when no key is held")
	_check(lofi.position.length() < 0.5, "does not drift (no gravity)")


func _test_straight_speed() -> void:
	print("Moving right")
	var lofi := await _setup()
	Input.action_press("move_right")
	await _frames(30)
	var speed := lofi.velocity.length()
	Input.action_release("move_right")
	print("    speed %.0f px/s (tuning %.0f)" % [speed, lofi.tuning.run_speed])
	_check(absf(speed - lofi.tuning.run_speed) < 5.0, "reaches run speed")
	_check(lofi.state == Lofi.State.RUN, "state is RUN while moving")
	_check(lofi.aim.is_equal_approx(Vector2.RIGHT), "faces right")


func _test_diagonal_not_faster() -> void:
	print("Moving diagonally and vertically")
	var lofi := await _setup()
	Input.action_press("move_right")
	Input.action_press("move_up")
	await _frames(30)
	var v := lofi.velocity
	_release_all()
	var t := lofi.tuning
	print("    diagonal velocity (%.0f, %.0f) px/s" % [v.x, v.y])
	_check(absf(v.x - t.run_speed * 0.7071) < 5.0, "diagonal: horizontal part is run_speed / sqrt 2 (not faster)")
	_check(absf(-v.y - t.run_speed * 0.7071 * t.vertical_speed_scale) < 5.0, "diagonal: vertical part is foreshortened")
	lofi = await _setup()
	Input.action_press("move_down")
	await _frames(30)
	var vy := lofi.velocity.y
	_release_all()
	print("    straight down %.0f px/s" % vy)
	_check(absf(vy - t.run_speed * t.vertical_speed_scale) < 5.0, "up/down is slower on screen (floor seen at an angle)")


func _test_eight_facings() -> void:
	print("Eight facings")
	var lofi := await _setup()
	var cases := [
		[["move_up"], "N", "N", false], [["move_down"], "S", "S", false], [["move_left"], "W", "E", true],
		[["move_right"], "E", "E", false], [["move_down", "move_left"], "SW", "SE", true],
		[["move_up", "move_right"], "NE", "NE", false], [["move_up", "move_left"], "NW", "NE", true],
		[["move_down", "move_right"], "SE", "SE", false],
	]
	for c in cases:
		for a in c[0]:
			Input.action_press(a)
		await _frames(4)
		_release_all()
		var view: Node2D = lofi.get_node("Rig/" + c[2])
		var rig_node: Node2D = lofi.get_node("Rig")
		var mirrored := rig_node.scale.x < 0.0
		_check(lofi.facing == c[1] and view.visible and mirrored == c[3],
			"%s: shows view %s%s (got %s, mirrored %s)" % [c[1], c[2], " mirrored" if c[3] else "", lofi.facing, mirrored])


func _test_wall_blocks() -> void:
	print("Walls")
	var lofi := await _setup(150.0)
	Input.action_press("move_right")
	await _frames(60)
	Input.action_release("move_right")
	print("    stopped at x %.0f" % lofi.position.x)
	_check(lofi.position.x < 150.0 - 20.0 + 1.0, "stops at the wall")


func _test_flash_step_distance_and_invincibility() -> void:
	print("Flash step")
	var lofi := await _setup()
	Input.action_press("flash_step")
	await _frames(2)
	_check(lofi.state == Lofi.State.FLASH_STEP, "enters FLASH_STEP")
	_check(lofi.invincible, "invincible during the dash")
	Input.action_release("flash_step")
	await _frames(20)
	print("    distance %.0f px" % lofi.position.length())
	_check(lofi.position.x > 180.0 and lofi.position.x < 320.0, "dash covers about 200 to 300 px in the facing direction")
	_check(not lofi.invincible, "invincibility ends with the dash")
	_check(_world.get_child_count() > 1, "afterimages were spawned")


func _test_flash_step_diagonal() -> void:
	print("Flash step diagonal")
	var lofi := await _setup()
	Input.action_press("move_down")
	Input.action_press("move_left")
	Input.action_press("flash_step")
	await _frames(2)
	Input.action_release("flash_step")
	await _frames(12)
	_release_all()
	var p := lofi.position
	print("    moved to (%.0f, %.0f)" % [p.x, p.y])
	_check(p.x < -100.0 and p.y > 80.0, "dashes down-left when down-left is held")
	_check(absf(absf(p.y) - absf(p.x) * lofi.tuning.vertical_speed_scale) < 25.0, "diagonal dash keeps the floor's foreshortening")


func _test_flash_step_cooldown() -> void:
	print("Flash step cooldown")
	var lofi := await _setup()
	await _press_for("flash_step", 2)
	await _frames(12)
	await _press_for("flash_step", 2)
	_check(lofi.state != Lofi.State.FLASH_STEP, "second dash blocked during cooldown")
	await _frames(45)
	await _press_for("flash_step", 2)
	_check(lofi.state == Lofi.State.FLASH_STEP, "dash available again after cooldown")


func _spawn_dummy(at: Vector2) -> StrawDummy:
	var dummy: StrawDummy = load("res://scenes/props/StrawDummy.tscn").instantiate()
	dummy.position = at
	_world.add_child(dummy)
	return dummy


func _test_attack_hits_in_aim_direction() -> void:
	print("Attack upward")
	var lofi := await _setup()
	var dummy := _spawn_dummy(Vector2(0, -60))
	await _frames(3)
	Input.action_press("move_up")
	Input.action_press("attack")
	await _frames(2)
	_release_all()
	_check(lofi.state == Lofi.State.ATTACK, "enters ATTACK")
	_check(lofi.aim.is_equal_approx(Vector2.UP), "attack aims where the player pushes")
	await _frames(40)
	_check(dummy.hits == 1, "one swing = exactly one hit (got %d)" % dummy.hits)
	await _press_for("attack", 2)
	await _frames(40)
	_check(dummy.hits == 2, "second swing = second hit (got %d)" % dummy.hits)
	_check(Engine.time_scale == 1.0, "hitstop releases time scale")


func _test_attack_misses_behind() -> void:
	print("Attack facing away")
	var lofi := await _setup()
	var dummy := _spawn_dummy(Vector2(-90, 0))   # behind Lofi, who faces right
	await _frames(3)
	await _press_for("attack", 2)
	await _frames(40)
	_check(dummy.hits == 0, "a dummy behind Lofi is not hit (got %d)" % dummy.hits)
