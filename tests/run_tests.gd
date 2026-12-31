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
	# -- --part=2/4 runs every fourth test, so four runs side by side do them all (tools/run_tests.ps1)
	var part := [1, 1]
	FirstSteps.live = false
	Shuffle.live = false                              # who stands where is as it is written, except in _test_shuffle
	FirstSteps.file = "user://test_first_steps_%d.json" % OS.get_process_id()        # (two sessions may test at once)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = [int(a.get_slice("=", 1).get_slice("/", 0)), int(a.get_slice("/", 1))]
	var all: Array[Callable] = [_test_idle_at_start, _test_straight_speed, _test_diagonal_not_faster, _test_eight_facings, _test_wall_blocks, _test_flash_step_distance_and_invincibility, _test_flash_step_diagonal, _test_flash_step_cooldown, _test_roll, _test_attack_hits_in_aim_direction, _test_attack_misses_behind, _test_faces_and_sword, _test_analog_run, _test_combo_chain, _test_sixteen_facings, _test_dialogue, _test_combo_recovery, _test_slash, _test_blast, _test_move_transitions, _test_answers, _test_sheet_matches_anim, _test_see_through, _test_village_collision, _test_street, _test_hard_floor_prints, _test_mouse_aim, _test_turning, _test_pivot, _test_pad_feel, _test_right_stick_aim, _test_touch_controls, _test_one_world, _test_yard_props, _test_health, _test_wolf, _test_wolf_pack, _test_pack_after_a_wave, _test_wolf_fury, _test_nerve, _test_yeti, _test_yeti_pack, _test_shield_yeti, _test_dagger_yeti, _test_hunters, _test_thirty_two_directions, _test_wildlife, _test_animals_at_home, _test_foxes, _test_fox_places, _test_new_yetis_on_the_road, _test_survival, _test_yard_holds, _test_villagers, _test_shadows, _test_interface, _test_growth, _test_kinds, _test_grit, _test_poise, _test_poison, _test_stamina, _test_road, _test_encounters, _test_followers, _test_shuffle, _test_flask, _test_map_and_profile, _test_hunt, _test_hunt_giants, _test_talk_by_touch, _test_damage_numbers, _test_points, _test_fires, _test_travel, _test_saving, _test_old_saves, _test_quiet_saves, _test_save_copies, _test_two_games, _test_fall, _test_hunter, _test_title, _test_judge, _test_run_menu, _test_vines, _test_healing, _test_sounds, _test_steps, _test_first_steps, _test_night, _test_sparring, _test_mammoth, _test_arena, _test_canyon_things, _test_picture_story, _test_open_land, _test_village_gate, _test_ground_parts, _test_village_path, _test_foe_tags, _test_soft_target, _test_read_finely]
	# -- --only=wolf --seed=3 runs just the tests with that in their name, on that luck
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.get_slice("=", 1)
		if a.begins_with("--seed="):
			seed(int(a.get_slice("=", 1)))
	for i in all.size():
		if (only == "" and i % part[1] == part[0] - 1) or (only != "" and String(all[i].get_method()).contains(only)):
			await all[i].call()
	print("\n%d passed, %d failed" % [_passes, _failures])
	quit(1 if _failures > 0 else 0)


# --- Helpers --------------------------------------------------------------------------------

## These three share one village and its HUD, in this order.
func _test_interface() -> void:
	await _test_hud()
	await _test_input_device()
	await _test_touch_layout()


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
	for a in ["move_left", "move_right", "move_up", "move_down", "attack", "flash_step", "interact",
			"aim_left", "aim_right", "aim_up", "aim_down", "sprint", "attack_mouse", "move_mouse"]:
		if InputMap.has_action(a):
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


## Waits until somebody speaks, then presses through it to the end. All that was said ("" = nobody spoke).
func _listen(wait := 0) -> String:
	for i in wait:
		if DialogueBox.active:
			break
		await physics_frame
	var said := ""
	for i in 80:
		if not DialogueBox.active:
			break
		for n in root.get_children():
			if n is DialogueBox and not said.contains((n as DialogueBox)._text.text):
				said += "%s: %s\n" % [(n as DialogueBox)._name.text, (n as DialogueBox)._text.text]
		await _press_for("interact", 2)
		await _frames(12)
	return said


## Does the blue light show something? (It takes a moment to come up.)
func _light_shows(steps: FirstSteps) -> bool:
	for i in 480:
		if steps._light.shining():
			return true
		await physics_frame
	return false


## Runs along one of the ways the blue light shows, as somebody does who follows it. How far he is from its end when he stops.
func _run_along(lofi: Lofi, steps: FirstSteps, way: PackedVector2Array) -> float:
	for i in 1500:
		if lofi.global_position.distance_to(way[-1]) < 40.0 or DialogueBox.active:
			break
		var to := steps._point_ahead(70.0, way) - lofi.global_position
		to = Vector2(to.x, to.y / lofi.tuning.vertical_speed_scale).normalized()
		for a: Array in [["move_right", to.x], ["move_left", -to.x], ["move_down", to.y], ["move_up", -to.y]]:
			if a[1] > 0.05:
				Input.action_press(a[0], a[1])
			else:
				Input.action_release(a[0])
		await physics_frame
	_release_all()
	await _frames(12)
	return lofi.global_position.distance_to(way[-1])


## Presses through whatever is being said, to the end. How many presses it took.
func _talk_through() -> int:
	var presses := 0
	for i in 60:
		if not DialogueBox.active:
			break
		await _press_for("interact", 2)
		await _frames(12)
		presses += 1
	return presses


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
	var cases: Array
	if lofi.get_node("Rig").has_node("S"):
		# 3D Lofi: five views (S, SE, E, NE, N), the left side mirrored
		cases = [
			[["move_up"], "N", "N", false], [["move_down"], "S", "S", false], [["move_left"], "W", "E", true],
			[["move_right"], "E", "E", false], [["move_down", "move_left"], "SW", "SE", true],
			[["move_up", "move_right"], "NE", "NE", false], [["move_up", "move_left"], "NW", "NE", true],
			[["move_down", "move_right"], "SE", "SE", false],
		]
	else:
		# cut-out Lofi: two drawn views
		cases = [
			[["move_up"], "N", "NE", false], [["move_down"], "S", "SE", false], [["move_left"], "W", "SE", true],
			[["move_right"], "E", "SE", false], [["move_down", "move_left"], "SW", "SE", true],
			[["move_up", "move_right"], "NE", "NE", false], [["move_up", "move_left"], "NW", "NE", true],
			[["move_down", "move_right"], "SE", "SE", false],
		]
	for c in cases:
		for a in c[0]:
			Input.action_press(a)
		await _frames(24)                            # he turns through the directions now
		_release_all()
		var view: Node2D = lofi.get_node("Rig/" + c[2])
		var rig_node: Node2D = lofi.get_node("Rig")
		var mirrored := rig_node.scale.x < 0.0
		_check(lofi.facing == c[1] and view.visible and mirrored == c[3],
			"%s: shows view %s%s (got %s, mirrored %s)" % [c[1], c[2], " mirrored" if c[3] else "", lofi.facing, mirrored])
		await _frames(70)                            # and let him stop: a reversal at a run plays the turn clip instead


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
	await _frames(40)  # the backhand lands by about 0.5 s; longer would outlast the combo window
	var blows: int = lofi._moves[0]["hits"].size()       # (the first combo's move 1 is a double swing, the showman's a single one)
	_check(dummy.hits == blows, "move 1 hits as often as it strikes (%d, got %d)" % [blows, dummy.hits])
	await _press_for("attack", 2)
	await _frames(40)
	_check(dummy.hits == blows + 1, "the next press carries on to move 2 = one more hit (got %d)" % dummy.hits)
	_check(Engine.time_scale == 1.0, "hitstop releases time scale")


## Tap attack every few frames until the combo reaches move `upto` (0-based); returns the moves seen.
func _tap_combo(lofi: Lofi, upto: int, gap := 10, limit := 400) -> Array:
	var seen := []
	for i in limit:
		if i % gap == 0 and (lofi.combo_index < upto or lofi.combo_index == -1) and not (seen.size() > upto):
			Input.action_press("attack")
		elif i % gap == 1:
			Input.action_release("attack")
		await _frames(1)
		if lofi.combo_index >= 0 and not lofi.combo_index in seen:
			seen.append(lofi.combo_index)
		if lofi.combo_index == upto:
			break
	Input.action_release("attack")
	return seen


func _test_combo_chain() -> void:
	print("Combo: tap 3 times, then all 5")
	var lofi := await _setup()
	if not lofi._has_anim("atk_1"):
		print("    (no combo frames in this rig: skipped)")
		return
	var seen := await _tap_combo(lofi, 2)
	await _frames(60)
	print("    3 taps: moves %s, then %s" % [seen, "idle" if lofi.state != Lofi.State.ATTACK else "still attacking"])
	_check(seen == [0, 1, 2] and lofi.state != Lofi.State.ATTACK, "three taps play moves 1, 2, 3 and stop")
	await _frames(40)   # longer than the combo window
	await _press_for("attack", 2)
	_check(lofi.combo_index == 0, "after a pause the next press starts over at move 1 (got %d)" % (lofi.combo_index + 1))
	lofi = await _setup()
	var x0 := lofi.global_position.x
	seen = await _tap_combo(lofi, 4)
	var hidden := false
	var x_before := lofi.global_position.x
	for i in 12:
		await _frames(1)
		hidden = hidden or not lofi.rig.visible
	var hop := lofi.global_position.x - x_before
	var high := 0.0
	for i in 100:
		await _frames(1)
		high = minf(high, lofi.rig.position.y)
		if lofi._slam_landed:
			break
	var landed_ahead := lofi.global_position.x - x_before
	await _frames(40)
	print("    5 taps: moves %s, gone in the smoke %s, teleport hop %.0f px, highest %.0f px, landed %.0f px ahead" % [seen, hidden, hop, -high, landed_ahead])
	_check(seen == [0, 1, 2, 3, 4], "keep pressing: all five moves play in order")
	_check(hidden and hop > 40.0, "move 5 vanishes in smoke and reappears ahead")
	_check(-high >= lofi.tuning.slam_height, "he hangs high in the air before the slam")
	_check(landed_ahead > 140.0, "the dive lands him well ahead, at an angle (%.0f px)" % landed_ahead)
	_check(lofi._slam_landed and lofi.rig.visible and lofi.rig.position.y == 0.0, "the slam lands and he is back on the floor")
	_check(lofi.state != Lofi.State.ATTACK and lofi._combo_next == 0, "after the slam the combo resets")
	_check(not lofi.invincible, "invincibility ends with the slam")
	_check(lofi.global_position.x > x0 + 200.0, "the combo carries him forward (%.0f px)" % (lofi.global_position.x - x0))


func _test_attack_misses_behind() -> void:
	print("Attack facing away")
	var lofi := await _setup()
	var dummy := _spawn_dummy(Vector2(-90, 0))   # behind Lofi, who faces right
	await _frames(3)
	await _press_for("attack", 2)
	await _frames(40)
	_check(dummy.hits == 0, "a dummy behind Lofi is not hit (got %d)" % dummy.hits)


func _test_sixteen_facings() -> void:
	print("Sixteen facings (stick)")
	var lofi := await _setup()
	if not lofi.get_node("Rig").has_node("ESE"):
		print("    (no 16-facing views: skipped)")
		return
	Input.action_press("move_right", 1.0)
	Input.action_press("move_down", 0.45)   # about 17 degrees below the horizon after the deadzone
	await _frames(6)
	var ese: bool = lofi.get_node("Rig/ESE").visible and lofi.get_node("Rig").scale.x > 0.0
	_release_all()
	await _frames(90)   # let him stop first: reversing while running plays the turn, which keeps his facing until it ends
	Input.action_press("move_left", 1.0)
	Input.action_press("move_up", 0.45)      # the mirror: about 17 degrees above the horizon, going left
	await _frames(20)
	var wnw: bool = lofi.get_node("Rig/ENE").visible and lofi.get_node("Rig").scale.x < 0.0
	_release_all()
	_check(ese, "stick slightly below right faces ESE")
	_check(wnw, "stick slightly above left faces WNW (ENE mirrored)")


func _test_analog_run() -> void:
	print("Analog stick (no walk, like Hades)")
	var lofi := await _setup()
	_check(not lofi._has_anim("walk"), "no walk animation")
	Input.action_press("move_right", 0.4)   # stick pushed under half way
	await _frames(30)
	var half_speed := lofi.velocity.length()
	var half_anim: String = lofi._anim_name
	Input.action_release("move_right")
	Input.action_press("move_right", 1.0)   # pushed all the way
	await _frames(30)
	var run_anim: String = lofi._anim_name
	Input.action_release("move_right")
	print("    half stick %.0f px/s (%s), full stick %s" % [half_speed, half_anim, run_anim])
	_check(half_anim == "run" and absf(half_speed - lofi.tuning.run_speed) < 8.0, "half-pushed stick runs at full pace")
	_check(run_anim == "run", "full stick runs")
	if lofi._has_anim("sprint"):
		Input.action_press("sprint")
		Input.action_press("move_right")
		await _frames(30)
		var sprint_speed := lofi.velocity.length()
		var sprint_anim: String = lofi._anim_name
		Input.action_release("move_right")
		Input.action_release("sprint")
		print("    sprint %.0f px/s (%s)" % [sprint_speed, sprint_anim])
		_check(sprint_anim == "sprint" and absf(sprint_speed - lofi.tuning.run_speed * lofi.tuning.sprint_speed_scale) < 8.0,
			"Shift sprints faster than the run")
		# Let go after the sprint: he must settle into the idle and keep breathing, not hold a pose.
		await _frames(40)
		var body: Node = lofi._view.get_node_or_null("Body")
		var f0: int = body.frame if body else 0
		await _frames(50)
		var f1: int = body.frame if body else 1
		print("    after letting go: %s, idle frame %d -> %d" % [lofi._anim_name, f0, f1])
		_check(lofi._anim_name == "idle" and lofi.velocity.length() < 1.0 and f0 != f1, "idle plays after a sprint")


func _test_faces_and_sword() -> void:
	print("Faces and greatsword")
	var lofi := await _setup()
	var view: Node = lofi.get_node("Rig/SE")
	# The cut-out views swap head and sword sprites; the 3D sheet views have neither (yet), so for them
	# only the state is checked.
	var cut := view.has_node("Sprites")
	await _frames(3)
	_check(lofi.face == "sleepy" and (not cut or view.get_node("Sprites/head_sleepy").visible), "sleepy face at rest")
	_check(not cut or (view.get_node("Sprites/greatsword_back").visible and not view.get_node("Sprites/greatsword_hand").visible),
		"greatsword on his back at rest")
	await _press_for("attack", 2)
	await _frames(2)
	_check(lofi.face == "shout" and (not cut or (view.get_node("Sprites/head_shout").visible and not view.get_node("Sprites/head_sleepy").visible)),
		"shouts on the strike (got %s)" % lofi.face)
	_check(lofi.sword_drawn and (not cut or view.get_node("Sprites/greatsword_hand").visible), "greatsword drawn when attacking")
	await _frames(40)
	_check(lofi.face == "determined", "determined while the sword is out (got %s)" % lofi.face)
	await _frames(int(lofi.tuning.sheathe_delay * 60) + 20)
	_check(not lofi.sword_drawn and (not cut or view.get_node("Sprites/greatsword_back").visible), "greatsword back on his back after the pause")
	_check(lofi.face == "sleepy", "sleepy again once the sword is away (got %s)" % lofi.face)


func _test_dialogue() -> void:
	print("Talk box")
	var lofi := await _setup()
	var box := DialogueBox.open(self, [
		{"name": "Lofi", "portrait": "lofi_standin", "text": "First line, long enough to still be typing."},
		{"name": "Lofi", "portrait": "lofi_standin", "text": "Second line."}])
	await _frames(20)
	_check(DialogueBox.active, "the talk box opens")
	Input.action_press("move_right")
	await _frames(25)
	Input.action_release("move_right")
	_check(lofi.position.length() < 2.0, "Lofi stands still while it is open (%.1f px)" % lofi.position.length())
	await _press_for("interact", 2)       # shows the whole first line
	await _frames(4)
	_check(box.line_done(), "a press while typing shows the whole line")
	await _press_for("interact", 2)       # second line
	await _frames(4)
	await _press_for("interact", 2)       # show it all
	await _frames(4)
	await _press_for("interact", 2)       # close
	await _frames(20)
	_check(not DialogueBox.active, "it closes after the last line")
	Input.action_press("move_right")
	await _frames(20)
	Input.action_release("move_right")
	_check(lofi.position.x > 20.0, "Lofi moves again after it closes")


func _test_combo_recovery() -> void:
	print("Combo recovery and guard")
	var lofi := await _setup()
	if not lofi._has_anim("atk_rec1"):
		print("  (no recovery frames packed yet: skipped)")
		return
	Input.action_press("move_right")
	await _frames(2)
	Input.action_release("move_right")
	await _press_for("attack", 2)
	var n := 0
	while lofi.state == Lofi.State.ATTACK and n < 120:
		await _frames(1)
		n += 1
	await _frames(2)
	_check(lofi._anim_name == "atk_rec1", "move 1 ends easing into the guard (got %s)" % lofi._anim_name)
	var p0 := lofi.position
	await _frames(10)
	_check(lofi.position.distance_to(p0) < 1.0, "planted while he recovers")
	await _frames(40)
	_check(lofi._anim_name == "atk_guard", "then he holds the guard (got %s)" % lofi._anim_name)
	Input.action_press("move_down")
	await _frames(20)
	Input.action_release("move_down")
	_check(lofi.state == Lofi.State.RUN and not lofi._anim_name.begins_with("atk_"), "moving leaves the guard")


## The light of every blow is laid down by the game (scripts/fx/slash.gd): each of the five moves must leave one, and it must be gone again afterwards.
func _test_slash() -> void:
	print("Slash")
	var lofi := await _setup()
	if not Lofi.second_combo():
		print("  (the first combo carries its light in its drawings: skipped)")
		return
	var laid := {}
	var most := 0
	for i in 420:
		if i % 10 == 0 and i < 200:
			Input.action_press("attack")
		elif i % 10 == 1:
			Input.action_release("attack")
		await _frames(1)
		var lights := _world.get_children().filter(func(n: Node) -> bool: return n.get_script() == Lofi.SLASH)
		most = maxi(most, lights.size())
		if is_instance_valid(lofi._slash) and lofi.combo_index >= 0:
			for l: Dictionary in lofi._slash.layers:
				laid[lofi.combo_index] = maxi(laid.get(lofi.combo_index, 0), l["I"].size())
		if i > 200 and lights.is_empty() and lofi.combo_index < 0:
			break
	var short := range(5).filter(func(k: int) -> bool: return laid.get(k, 0) < 200)
	_check(short.is_empty(), "every move of the combo leaves its slash (missing: moves %s)" % [short.map(func(k: int) -> int: return k + 1)])
	_check(_world.get_children().filter(func(n: Node) -> bool: return n.get_script() == Lofi.SLASH).is_empty() and most < 4, "and it burns out by itself (%d at once at most)" % most)


## Where the slam comes down (scripts/fx/blast.gd): it must light up, hit everybody the fire reaches, and be gone again.
func _test_blast() -> void:
	print("Slam blast")
	var lofi := await _setup()
	if not Lofi.second_combo():
		print("  (the first combo: skipped)")
		return
	lofi._begin_move(4, Vector2.RIGHT)
	var near := _spawn_dummy(Vector2.ZERO)
	var side := _spawn_dummy(Vector2.ZERO)
	var off := _spawn_dummy(Vector2.ZERO)
	var most := 0
	for i in 200:
		await _frames(1)
		if not lofi._slam_landed:                      # they stand round the spot where he comes down
			near.position = lofi.position + Vector2(560, 0)
			side.position = lofi.position + Vector2(250, 150)
			off.position = lofi.position + Vector2(-330, 0)
		most = maxi(most, _world.get_children().filter(func(n: Node) -> bool: return n.get_script() == Lofi.BLAST).size())
	_check(most == 1, "the slam lights up the ground (%d)" % most)
	_check(near.hits == 1 and side.hits == 1, "and hits everybody its fire reaches, once (%d, %d)" % [near.hits, side.hits])
	_check(off.hits == 0, "but nobody far behind him (%d)" % off.hits)
	_check(_world.get_children().filter(func(n: Node) -> bool: return n.get_script() == Lofi.BLAST).is_empty(), "and it burns out by itself")


func _test_move_transitions() -> void:
	print("Stop and turn")
	var lofi := await _setup()
	if not lofi._has_anim("run_stop"):
		print("  (no transition frames packed yet: skipped)")
		return
	Input.action_press("move_right")
	await _frames(40)
	Input.action_release("move_right")
	await _frames(3)
	_check(lofi._anim_name == "run_stop", "letting go plays the stop (got %s)" % lofi._anim_name)
	var x0 := lofi.position.x
	await _frames(20)
	_check(lofi.position.x > x0 + 5.0, "the stop carries him on a little (%.0f px)" % (lofi.position.x - x0))
	await _frames(60)
	_check(lofi._anim_name == "idle", "then he stands (got %s)" % lofi._anim_name)
	Input.action_press("move_right")
	await _frames(40)
	Input.action_release("move_right")
	Input.action_press("move_left")
	await _frames(3)
	Input.action_release("move_left")
	await _press_for("attack", 2)
	_check(lofi.aim.x < -0.9, "a blow in the middle of turning round goes the new way")


## He does what the thumb says, at once, and a blow goes where it is meant. (The first review from outside, 30 Dec: he answers the stick too late, and now and then
## a blow goes the other way. tests/probe_controls.gd prints all the numbers.)
func _test_answers() -> void:
	print("He does what the thumb says")
	var lofi := await _setup()
	if lofi._moves != Lofi.COMBO_2:
		return
	Input.action_press("move_right")
	await _frames(40)
	Input.action_release("move_right")
	var x0 := lofi.position.x
	var far := x0
	Input.action_press("move_left")
	for i in 7:
		await _frames(1)
		far = maxf(far, lofi.position.x)
	_check(lofi.position.x < x0 - 10.0 and far < x0 + 8.0 and lofi.aim.x < -0.9, "turning round at a run: back within an eighth of a second (%.0f px), and hardly on the old way first (%.0f px)" % [lofi.position.x - x0, far - x0])
	Input.action_release("move_left")
	# out of a blow: as soon as the blade has come through
	for k in 5:
		lofi = await _setup()
		lofi._combo_next = k
		lofi._combo_grace = 1.0
		await _press_for("attack", 1)
		var last := float(lofi._moves[k]["hits"][-1][1]) + 1.0
		for i in 90:
			if lofi._attack_time * 30.0 >= last and lofi._slam_hidden <= 0.0:
				break
			await _frames(1)
		Input.action_press("move_left")
		var n := 0
		while lofi.velocity.x > -200.0 and n < 40:
			await _frames(1)
			n += 1
		_check(n <= (12 if k == 4 else 6), "blow %d: he runs off %d ms after the blade has come through" % [k + 1, roundi(n * 1000.0 / 60.0)])
		Input.action_release("move_left")
	# but nobody strikes faster by it
	var when := []
	for early: bool in [false, true]:
		lofi = await _setup()
		var began := []
		lofi.attacked.connect(func() -> void: began.append(Engine.get_physics_frames()))
		await _press_for("attack", 2)
		await _frames(2)
		if early:
			for i in 60:
				if lofi._attack_time * 30.0 >= 9.0:
					break
				await _frames(1)
			Input.action_press("move_right")
			for i in 30:
				if lofi.state != Lofi.State.ATTACK:
					break
				await _frames(1)
			Input.action_release("move_right")
		await _press_for("attack", 2)
		for i in 60:
			if began.size() > 1:
				break
			await _frames(1)
		when.append(began[1] - began[0] if began.size() > 1 else 999)
	_check(when[1] >= when[0] - 1 and when[1] <= when[0] + 3, "running out of a blow brings the next one no sooner (%d and %d frames from one to the next)" % when)
	# a flick of the thumb during a blow: the next one goes there, although the stick has long been let go
	lofi = await _setup()
	await _press_for("attack", 2)
	await _frames(4)
	Input.action_press("move_left")
	await _press_for("attack", 2)
	await _frames(2)
	Input.action_release("move_left")
	for i in 60:
		if lofi.combo_index == 1:
			break
		await _frames(1)
	_check(lofi.combo_index == 1 and lofi.aim.x < -0.9, "a flick during a blow: the next one goes there")
	lofi = await _setup()
	Input.action_press("move_up")
	await _frames(3)
	Input.action_release("move_up")
	await _frames(5)
	await _press_for("attack", 2)
	_check(lofi.state == Lofi.State.ATTACK and lofi.aim.y < -0.9, "and a flick just before the first one counts too")
	# a phone's thumbs
	var tc := TouchControls.new()
	root.add_child(tc)
	await process_frame
	tc.mobile = true
	tc._set_shown(true)
	TouchLayout.reset()
	var s := tc._screen()
	var b: Array = tc.buttons()["attack"]
	var astray := 0
	for ring: float in [0.0, 30.0, 50.0, 70.0]:
		for k in 8:
			lofi = await _setup()
			tc._finger_down(1, Vector2(200, s.y - 200))
			tc._finger_move(1, Vector2(260, s.y - 200))
			await _frames(4)
			tc._finger_down(2, (b[0] as Vector2) + Vector2.from_angle(k * TAU / 8.0) * ring)
			await _frames(2)
			astray += int(lofi.state != Lofi.State.ATTACK or lofi.aim.x < 0.95)
			tc._finger_up(2)
			tc._finger_up(1)
	_check(astray == 0, "wherever on the attack button a thumb lands, the blow goes where the stick points (%d of 32 went astray)" % astray)
	lofi = await _setup()
	tc._finger_down(2, (b[0] as Vector2) + Vector2(-40, 30))
	tc._finger_move(2, (b[0] as Vector2) + Vector2(-40, -30))
	_check(tc.stick("attack").y < -0.5 and absf(tc.stick("attack").x) < 0.01, "a slide from there still aims, the way the thumb has slid")
	tc._finger_up(2)
	tc._finger_down(2, (b[0] as Vector2) + Vector2(0.0, 74.0 * 1.45))
	_check(tc._touches.has(2) and tc._touches[2]["kind"] == "attack", "and a thumb just beside the button means it")
	tc._finger_up(2)
	tc._finger_down(1, Vector2(30, s.y - 25))
	_check(tc.stick("move") == Vector2.ZERO and not Input.is_action_pressed("move_left") and not Input.is_action_pressed("move_down"), "a thumb that lands in the corner of the screen pushes nowhere yet")
	tc._finger_move(1, Vector2(44, s.y - 25))
	_check(Input.get_vector("move_left", "move_right", "move_up", "move_down").x > 0.99, "and 14 px are enough to send him off at full pace")
	tc._finger_move(1, Vector2(300, s.y - 25))
	tc._finger_move(1, Vector2(300 - 74, s.y - 25))
	_check(Input.get_vector("move_left", "move_right", "move_up", "move_down").x < -0.99, "from the far end of the stick back over its middle is a short way (74 px)")
	tc._finger_up(1)
	tc._release_everything()
	tc.queue_free()
	TouchControls.active = false
	await _frames(3)                               # (or the last tap would be the next test's)


func _test_sheet_matches_anim() -> void:
	print("Attack frames hand back to the body sheet")
	var lofi := await _setup()
	if lofi._view.get_node_or_null("BodyAtk") == null:
		return
	await _press_for("attack", 2)
	var n := 0
	while lofi.state == Lofi.State.ATTACK and n < 120:
		await _frames(1)
		n += 1
	Input.action_press("move_right")
	await _frames(40)
	Input.action_release("move_right")
	var atk_shown: bool = lofi._view.get_node("BodyAtk").visible
	_check(atk_shown == lofi._anim_name.begins_with("atk_"), "the sprite shown matches the animation (%s, attack sheet %s)" % [lofi._anim_name, atk_shown])


## A prop that hides Lofi stays solid, and he shows over it as a faint outline, only then.
func _test_see_through() -> void:
	print("Outline behind props")
	var lofi := await _setup()
	var prop := StaticBody2D.new()
	prop.position = Vector2(0, 100)
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	var img := Image.create(200, 300, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 0.6, 1.0))
	spr.texture = ImageTexture.create_from_image(img)
	spr.centered = false
	spr.position = Vector2(-100, -300)             # the prop rises 300 px above its base
	prop.add_child(spr)
	var see := SeeThrough.new()
	prop.add_child(see)
	_world.add_child(prop)
	lofi.global_position = Vector2(0, 50)          # behind it (higher on screen than its base) and covered
	await _frames(30)
	_check(lofi.xray_amount > 0.9 and not see.outline_of(lofi).is_empty(), "behind a prop: his outline shows (amount %.2f)" % lofi.xray_amount)
	var line: Sprite2D = see.outline_of(lofi)["sprite"]
	var body := lofi.body_sprite()
	_check(line.texture == body.texture and line.global_transform.is_equal_approx(body.global_transform), "the outline copies his current body frame")
	_check((line.material as ShaderMaterial).get_shader_parameter("thing") == spr.texture, "and shows only on the prop's own pixels")
	_check(spr.material == null and spr.self_modulate == Color.WHITE and spr.modulate == Color.WHITE, "the prop itself stays solid")
	# the same for whoever hunts him
	var w := DireWolf.new()
	w.position = Vector2(-20, 40)
	_world.add_child(w)
	w.set_physics_process(false)
	var y := YetiMob.new()
	y.position = Vector2(30, 200)
	_world.add_child(y)
	y.set_physics_process(false)
	for e: Node2D in [w, y]:                       # (they stand still for this: show them a drawing)
		(e.get("view") as BeastView).advance(0.01)
	await _frames(30)
	_check(float(see.outline_of(w).get("amount", 0.0)) > 0.9 and (see.outline_of(w)["sprite"] as Sprite2D).texture == w.view._body.texture, "a wolf behind it shows as an outline too")
	_check(see.outline_of(y).is_empty(), "a yeti in front of it does not")
	y.position = Vector2(30, 60)
	await _frames(30)
	_check(float(see.outline_of(y).get("amount", 0.0)) > 0.9, "once it is behind it, it does")
	w.queue_free()
	y.queue_free()
	await _frames(4)
	_check(see._outlines.size() == 1, "and whoever is gone leaves no line behind")
	lofi.global_position = Vector2(0, 200)         # in front of it
	await _frames(30)
	_check(see.outline_of(lofi).is_empty() and lofi.xray_amount < 0.05 and spr.get_child_count() == 0, "in front of it: no outline (amount %.2f)" % lofi.xray_amount)
	lofi.global_position = Vector2(420, 50)        # behind its line but off to the side: nothing covers him
	await _frames(30)
	_check(see.outline_of(lofi).is_empty() and lofi.xray_amount < 0.05, "beside it: no outline (amount %.2f)" % lofi.xray_amount)
	prop.queue_free()


## The painted village's collision matches the painting. Lofi's own capsule is placed at points (game px = painting px x 2) and checked against the
## village walls.
func _test_village_collision() -> void:
	print("Village collision")
	_release_all()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	_world.add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(3)
	var cs := lofi.get_node("CollisionShape2D") as CollisionShape2D
	var space := lofi.get_world_2d().direct_space_state
	var hits := func(p: Vector2) -> bool:
		var q := PhysicsShapeQueryParameters2D.new()
		q.shape = cs.shape
		q.transform = Transform2D(cs.rotation, p + cs.position)
		q.exclude = [lofi.get_rid()]
		return not space.intersect_shape(q, 4).is_empty()
	var free_spots := {
		"in front of the hut door, between the fire and the hut": Vector2(1500, 1340),
		"between the fire and the log pile": Vector2(1642, 1400),
		"in front of the fire, on the ledge": Vector2(1532, 1466),
		"between the hut and the rack (the way to the bridge)": Vector2(1716, 1280),
		"up past the hut's right end": Vector2(1722, 1210),
		"behind the rack's left half": Vector2(1840, 1200),
		"in front of the rack's right end": Vector2(2020, 1390),
		"on the stairs": Vector2(1880, 1600),
		"a step from the river's edge": Vector2(2640, 1680),
	}
	for k in free_spots:
		_check(not hits.call(free_spots[k]), "room to stand: " + k)
	var blocked := {
		"inside the drying rack's base": Vector2(1900, 1318),
		"the slope behind the rack's right half": Vector2(1932, 1200),
		"on the stairs' right side wall": Vector2(2062, 1640),
		"on the fire ring's stones": Vector2(1532, 1408),
		"in the water's edge": Vector2(2702, 1680),
	}
	for k in blocked:
		_check(hits.call(blocked[k]), "blocked: " + k)
	village.queue_free()


## Prints in snow are full depth; on the stairs and bridge they are snow carried on the feet, fading step by step.
func _test_hard_floor_prints() -> void:
	print("Prints on snow and on hard ground")
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	_world.add_child(village)
	await _frames(3)
	var trail := village.find_child("SnowTrail", true, false) as SnowTrail
	_check(trail.surface_at(Vector2(1200, 1900)) > 0.5, "the arena is snow")
	_check(trail.surface_at(Vector2(1880, 1600)) < 0.5, "the stairs are hard ground")
	_check(trail.surface_at(Vector2(2050, 990)) < 0.5, "the bridge is hard ground")
	trail.stamp(Vector2(1200, 1900), Vector2.UP)
	_check(is_equal_approx(trail.feet_snow, 1.0), "stepping in snow loads his feet")
	trail.stamp(Vector2(1880, 1600), Vector2.UP)
	var after_one := trail.feet_snow
	for i in 5:
		trail.stamp(Vector2(1880, 1600), Vector2.UP)
	_check(after_one < 1.0 and trail.feet_snow < after_one * 0.3, "each step on stone carries less snow (%.2f, then %.2f)" % [after_one, trail.feet_snow])
	village.queue_free()



## Moving with the mouse, Path of Exile 2's way: hold the left button and he runs to the cursor and follows it; let go, or just click, and he runs on to
## that spot and stops on it; a spot he can't reach (behind a wall) he gives up on; right click swings toward the cursor; Space flash steps; WASD moves in
## screen directions and he faces his run; moving the mouse alone neither moves nor turns him.
func _test_mouse_aim() -> void:
	print("Moving with the mouse (left-click move)")
	var lofi := await _setup()
	var run := lofi.tuning.run_speed
	# the camera follows him, so a cursor held still on screen keeps its place relative to him
	var hold := func(l: Lofi, rel: Vector2, frames: int) -> void:
		for i in frames:
			l.mouse_aim = true
			l.fake_cursor = l.global_position + rel
			await physics_frame
	var at := func(l: Lofi, p: Vector2, frames: int) -> void:     # the cursor on one spot of the floor
		for i in frames:
			l.mouse_aim = true
			l.fake_cursor = p
			await physics_frame
	var start_aim := lofi.aim
	await hold.call(lofi, Vector2(-300, -300), 20)
	_check(lofi.velocity.length() < 1.0 and lofi.aim.is_equal_approx(start_aim), "moving the mouse alone neither moves nor turns him")
	Input.action_press("move_mouse")                 # hold the left button, cursor to his right
	await hold.call(lofi, Vector2(500, 0), 25)
	var v := lofi.velocity
	_check(v.x > run * 0.9 and absf(v.y) < 40.0, "holding left click runs him to the cursor (%.0f, %.0f px/s)" % [v.x, v.y])
	_check(lofi.aim.x > 0.95, "facing his run")
	await hold.call(lofi, Vector2(0, 400), 40)       # move the mouse below him, button still held
	v = lofi.velocity.normalized()
	_check(v.y > 0.9 and lofi.aim.y > 0.9, "he follows the cursor: below him, he runs down (%.2f, %.2f)" % [v.x, v.y])
	var last := lofi.fake_cursor
	Input.action_release("move_mouse")
	await hold.call(lofi, Vector2(0, 400), 240)
	var off0 := last - lofi.global_position
	_check(lofi.velocity.length() < 5.0 and Vector2(off0.x, off0.y / Lofi.ISO_Y).length() < 45.0,
		"let go: he carries on to where the cursor was and stops there")
	var spot := lofi.global_position + Vector2(-420, 150)
	Input.action_press("move_mouse")                 # one click on a spot down and to his left
	await at.call(lofi, spot, 2)
	Input.action_release("move_mouse")
	await at.call(lofi, lofi.global_position + Vector2(400, -300), 6)   # the mouse moves on; he keeps going
	_check(lofi.velocity.x < -run * 0.5, "a click sends him running to that spot")
	await hold.call(lofi, Vector2(400, -300), 200)
	var off := spot - lofi.global_position
	var miss := Vector2(off.x, off.y / Lofi.ISO_Y).length()
	_check(miss < 45.0 and lofi.velocity.length() < 5.0, "and he stops on it (%.0f floor px off)" % miss)
	_check(lofi.aim.x < -0.5, "standing, he keeps facing the way he ran, not the cursor (%.2f, %.2f)" % [lofi.aim.x, lofi.aim.y])
	# a quick click that goes down and up inside one frame (a trackpad tap) still counts: the click event sets the spot
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	lofi.fake_cursor = lofi.global_position + Vector2(300, 0)
	lofi._input(tap)
	tap = tap.duplicate()
	tap.pressed = false
	lofi._input(tap)
	await hold.call(lofi, Vector2(-300, 200), 8)
	_check(lofi.velocity.x > run * 0.5, "a click quicker than a frame still sends him there")
	await hold.call(lofi, Vector2(-300, 200), 150)
	Input.action_press("move_mouse")                 # a click far to his right, then W: the keys take over
	await hold.call(lofi, Vector2(600, 0), 2)
	Input.action_release("move_mouse")
	await hold.call(lofi, Vector2(600, 0), 4)
	Input.action_press("move_up")
	await hold.call(lofi, Vector2(600, 0), 25)
	v = lofi.velocity.normalized()
	_check(v.y < -0.95 and lofi.aim.y < -0.9, "W takes over from a click: up the screen, facing his run, whatever the cursor (%.2f, %.2f)" % [v.x, v.y])
	Input.action_release("move_up")
	await hold.call(lofi, Vector2(600, 0), 110)            # the stop clip plays out
	_check(lofi.velocity.length() < 5.0, "and the click is forgotten: he stops when W is let go")
	_release_all()
	await hold.call(lofi, Vector2(-400, -60), 60)
	Input.action_press("attack_mouse")               # right click
	await hold.call(lofi, Vector2(-400, -60), 2)
	Input.action_release("attack_mouse")
	_check(lofi.state == Lofi.State.ATTACK and lofi.aim.x < -0.95, "right click swings toward the cursor")
	_release_all()
	await hold.call(lofi, Vector2(-400, -60), 120)
	Input.action_press("flash_step")                 # Space
	await hold.call(lofi, Vector2(0, 300), 2)
	Input.action_release("flash_step")
	_check(lofi.state == Lofi.State.FLASH_STEP and lofi._flash_dir.y > 0.9, "Space flash steps toward the cursor")
	_release_all()
	lofi = await _setup(200.0)                       # a wall 200 px to his right
	Input.action_press("move_mouse")                 # click a spot behind it
	await at.call(lofi, lofi.global_position + Vector2(500, 0), 2)
	Input.action_release("move_mouse")
	await at.call(lofi, lofi.global_position + Vector2(500, 0), 140)      # (the stop clip plays out against the wall)
	_check(lofi.velocity.length() < 5.0 and not lofi._goal.is_finite() and lofi._anim_name == "idle",
		"a spot behind a wall: he runs up to it and stops trying (%.0f px/s, %s)" % [lofi.velocity.length(), lofi._anim_name])
	_release_all()
	lofi = await _setup()
	lofi.mouse_aim = false
	lofi.fake_cursor = Vector2.INF
	Input.action_press("move_up")
	await _frames(20)
	v = lofi.velocity.normalized()
	_check(v.y < -0.95 and lofi.aim.y < -0.9, "with no mouse in use, W runs up the screen and he faces his run")
	_release_all()
	lofi.mouse_aim = false
	lofi.fake_cursor = Vector2.INF


## A running turn reads as a turn: from a run, a new direction 90 degrees off swings his facing through the facings
## between (not a snap), and he is facing it within a few frames.
func _test_turning() -> void:
	print("Turning while running")
	var lofi := await _setup()
	Input.action_press("move_right")
	await _frames(30)
	Input.action_release("move_right")
	Input.action_press("move_down")
	await _frames(2)
	var mid := lofi.aim
	await _frames(14)
	var after := lofi.aim
	_release_all()
	_check(mid.x > 0.2 and mid.y > 0.05, "two frames in he is part way round (%.2f, %.2f)" % [mid.x, mid.y])
	_check(after.y > 0.95, "and soon faces his new way")


## Setting off the other way from a standstill: he pivots through the directions and never steps the wrong way first.
func _test_pivot() -> void:
	print("Turning from a standstill")
	var lofi := await _setup()
	lofi.face_toward(Vector2.RIGHT)
	await _frames(3)
	var x0 := lofi.global_position.x
	Input.action_press("move_left")
	var furthest := x0
	var seen := {}
	for i in 24:
		await physics_frame
		furthest = maxf(furthest, lofi.global_position.x)
		seen[lofi._dir32] = true
	_release_all()
	_check(furthest - x0 < 1.0, "he doesn't step the old way first (%.1f px)" % (furthest - x0))
	_check(seen.size() >= 4 and lofi.aim.x < -0.95, "and turns through the directions between (%d of them)" % seen.size())


## A controller, twin-stick: the left stick moves him in
## screen directions; the right stick sets where he faces, even while running (he steps aside or backs off, a little
## slower); a light touch on it does nothing; let go and he faces his run again; swings go where it points.
func _test_right_stick_aim() -> void:
	print("Controller: twin-stick")
	var lofi := await _setup()
	var run := lofi.tuning.run_speed
	Input.action_press("move_right")
	await _frames(20)
	_check(lofi.velocity.x > run * 0.9 and lofi.aim.x > 0.95, "left stick right: runs right, facing right (%.0f px/s)" % lofi.velocity.x)
	Input.action_press("aim_up", 0.3)                # a thumb resting on the right stick
	await _frames(15)
	_check(lofi.aim.x > 0.95 and lofi.velocity.x > run * 0.9, "a light touch on the right stick does nothing")
	Input.action_press("aim_up")                     # pushed all the way up while running right
	await _frames(30)
	var v := lofi.velocity
	_check(lofi.aim.y < -0.9 and v.normalized().x > 0.95, "right stick up: he faces up and keeps going right (aim %.2f, %.2f)" % [lofi.aim.x, lofi.aim.y])
	Input.action_release("move_right")
	Input.action_press("move_down")                  # left stick down, still facing up
	await _frames(30)
	v = lofi.velocity
	_check(v.normalized().y > 0.95 and lofi.aim.y < -0.9, "left stick down: he backs off down the screen, facing the right stick")
	Input.action_release("aim_up")
	await _frames(30)
	_check(lofi.aim.y > 0.9, "let go of the right stick: he faces his run again")
	Input.action_release("move_down")
	Input.action_press("aim_left")
	await _frames(2)
	await _press_for("attack", 2)
	_check(lofi.state == Lofi.State.ATTACK and lofi.aim.x < -0.95, "a swing goes where the right stick points")
	_release_all()
	await _frames(90)
	Input.action_press("aim_down")
	await _frames(6)
	_check(lofi.aim.y > 0.95, "standing, the right stick turns him")
	_release_all()


## Phones: a move stick under the left thumb, an aim stick and buttons
## on the right. Fingers are fed to the controls as touch events.
func _test_touch_controls() -> void:
	print("Phone touch controls")
	var lofi := await _setup()
	await process_frame
	var tc := TouchControls.instance()
	_check(tc != null, "the touch controls are there")
	if tc == null:
		return
	var feed := func(e: InputEvent) -> void:
		tc._input(e)
		lofi._input(e)
	var touch := func(i: int, p: Vector2, down: bool) -> void:
		var e := InputEventScreenTouch.new()
		e.index = i
		e.position = p
		e.pressed = down
		feed.call(e)
	var drag := func(i: int, p: Vector2) -> void:
		var e := InputEventScreenDrag.new()
		e.index = i
		e.position = p
		feed.call(e)
	var s: Vector2 = tc._screen()
	var thumb := Vector2(240, s.y - 220)
	_check(not TouchControls.is_mobile_device() and not tc.shown, "on a PC (this machine) there are no buttons")
	touch.call(0, thumb, true)
	await _frames(5)
	_check(not tc.shown and not Input.is_action_pressed("move_right") and lofi.velocity.length() < 1.0,
			"a touch screen on a PC does not bring them up")
	touch.call(0, thumb, false)
	tc.mobile = true                                # from here on, as on a phone
	touch.call(0, thumb, true)
	_check(tc.shown and TouchControls.active, "on a phone a touch shows them")
	drag.call(0, thumb + Vector2(120, 0))           # left thumb pushed right, past the stick's edge
	await _frames(20)
	_check(lofi.velocity.x > lofi.tuning.run_speed * 0.9, "the move stick runs him right (%.0f px/s)" % lofi.velocity.x)
	var aim_p := Vector2(s.x * 0.6, s.y * 0.35)
	touch.call(1, aim_p, true)
	drag.call(1, aim_p + Vector2(0, -80))           # right thumb pushes up
	await _frames(6)
	_check(lofi.aim.x > 0.95 and lofi.velocity.x > 300.0, "running right he faces right, the aim stick held up")
	var b: Dictionary = tc.buttons()
	touch.call(2, b["attack"][0], true)
	await _frames(2)
	_check(lofi.state == Lofi.State.ATTACK and lofi.aim.y < -0.95, "a tap on Attack swings where the aim stick points")
	touch.call(1, aim_p + Vector2(0, -80), false)
	touch.call(2, b["attack"][0], false)
	await _frames(100)
	touch.call(3, b["roll"][0], true)
	await _frames(3)
	_check(lofi.state == Lofi.State.ROLL and lofi._anim_name == "roll", "a tap on Roll: he rolls the way he runs, with his own drawings")
	touch.call(3, b["roll"][0], false)
	var spots := ["attack", "roll", "dash", "sprint"].map(func(k: String) -> Array: return b[k])
	var clear := INF
	for i in spots.size():
		for j in range(i + 1, spots.size()):
			clear = minf(clear, (spots[i][0] as Vector2).distance_to(spots[j][0]) - float(spots[i][1]) - float(spots[j][1]))
	_check(clear > 8.0, "the thumb's buttons don't touch each other (%.0f px apart)" % clear)
	await _frames(60)
	touch.call(0, thumb + Vector2(120, 0), false)
	await _frames(3)
	_check(not Input.is_action_pressed("move_right") and not Input.is_action_pressed("aim_up"), "letting go releases the sticks")
	await _frames(90)
	_check(lofi.touch_mode, "Lofi knows a touch screen is in use")
	var from := lofi.global_position
	Input.action_press("move_mouse")                # the click a browser makes from a tap
	await _frames(12)
	var moved := lofi.global_position.distance_to(from) > 2.0
	Input.action_release("move_mouse")
	_check(not moved, "the click a tap makes does not send him running")
	tc._set_shown(false)
	tc.mobile = false
	_check(not TouchControls.active, "hidden again for the next tests")






## A thumbstick read like a person means it: a stick resting just off centre
## doesn't send him running, and the flick past the centre when you let go of a run doesn't turn him round.
func _test_pad_feel() -> void:
	InputSetup.ensure()
	var press := InputEventJoypadButton.new()         # two controllers paired: the one in hand can sit in the second slot
	press.button_index = JOY_BUTTON_X
	press.pressed = true
	press.device = 1
	var push := InputEventJoypadMotion.new()
	push.axis = JOY_AXIS_LEFT_X
	push.axis_value = 1.0
	push.device = 1
	_check(press.is_action_pressed("attack") and push.is_action_pressed("move_right"), "a controller in the second slot works too")
	print("Pad: dead zone and letting go")
	var lofi := await _setup()
	Input.action_press("move_right", 0.25)          # barely past the stick's own dead zone
	await _frames(20)
	_check(lofi.velocity.length() < 5.0, "a stick resting just off centre doesn't move him (%.0f px/s)" % lofi.velocity.length())
	Input.action_release("move_right")
	Input.action_press("move_right", 1.0)
	await _frames(30)
	Input.action_release("move_right")
	Input.action_press("move_left", 0.4)            # the stick springs back past the centre for a frame
	await _frames(1)
	Input.action_release("move_left")
	await _frames(40)
	_check(lofi.aim.x > 0.9 and lofi._move_tr != "turn", "letting go of a run doesn't turn him round")
	_release_all()
	var cam := lofi.get_node("Camera2D") as Camera2D
	_check(cam.zoom.x < 0.95, "the camera sits back (zoom %.2f)" % cam.zoom.x)



## One continuous world: the training yard is part of the village scene.
## Walking off the bridge's far landing, up the painted snow shelf, into the yard's ring needs no scene change; the
## camera keeps inside the painting he is in; his footprints go into the snow under his feet.
func _test_one_world() -> void:
	print("One world: village and training yard")
	_release_all()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	_world.add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	await _frames(3)
	var y: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/yard2.json"))
	var off := Vector2(y["offset"][0], y["offset"][1])
	_check(village.get_node_or_null("YardGround/Plate") != null and village.get_node_or_null("ToTrainingYard") == null,
		"the yard's painting is in the village scene, and there is no scene change on the bridge")
	var cs := lofi.get_node("CollisionShape2D") as CollisionShape2D
	var space := lofi.get_world_2d().direct_space_state
	var free_at := func(pt: Vector2) -> bool:
		var q := PhysicsShapeQueryParameters2D.new()
		q.shape = cs.shape
		q.transform = Transform2D(cs.rotation, pt + cs.position)
		q.exclude = [lofi.get_rid()]
		return space.intersect_shape(q, 4).is_empty()
	var walk := (village.find_child("WalkOutline", true, false) as CollisionPolygon2D).polygon
	# along the painted route from the bridge's landing up the snow shelf and on through the yard (every ~24 px)
	var route: Array = y["corridor"]
	var dummy_at := (village.find_child("TrainingDummy", true, false) as Node2D).global_position
	var bad := 0
	var n := 0
	for i in route.size() - 1:
		var a := Vector2(route[i][0], route[i][1])
		var b := Vector2(route[i + 1][0], route[i + 1][1])
		var steps := maxi(1, int(a.distance_to(b) / 24.0))
		for k in steps:
			var pt := a.lerp(b, float(k) / steps)
			if pt.distance_to(dummy_at) < 70.0:
				continue                               # the training dummy stands in the ring: walk round it
			n += 1
			if not (free_at.call(pt) and Geometry2D.is_point_in_polygon(pt, walk)):
				bad += 1
	_check(bad == 0, "the whole route from the bridge to the gate path is walkable (%d of %d points blocked)" % [bad, n])
	var ring := Vector2(y["marks"]["ring"][0], y["marks"]["ring"][1]) + off + Vector2(0, 130)
	_check(free_at.call(ring) and Geometry2D.is_point_in_polygon(ring, walk), "the practice ring round the dummy is open floor")
	var post := Vector2.ZERO
	for q in y["holes"]["yard_ivory_rail_19"]:
		post += Vector2(q[0], q[1])
	post = post / y["holes"]["yard_ivory_rail_19"].size() + off
	_check(not free_at.call(post), "the yard's fence still blocks")
	var glacier := off + Vector2(260, 500)
	_check(not Geometry2D.is_point_in_polygon(glacier, walk), "the glacier is not walkable")
	# the camera: inside the yard's painting there, back in the village's on the way home
	var cam := lofi.get_node("Camera2D") as Camera2D
	var yard_r := Rect2(off, Vector2(y["size"][0], y["size"][1]))
	var view := func() -> Rect2:
		var vs := cam.get_viewport_rect().size / cam.zoom
		return Rect2(cam.get_screen_center_position() - vs * 0.5, vs)
	lofi.global_position = ring
	await _frames(90)
	_check(yard_r.grow(1).encloses(view.call()), "in the yard the camera keeps to the yard's painting")
	_check(lofi._snow().name == "YardSnowTrail", "his footprints go into the yard's snow")
	# walking down the path to the village and back up at a run: the view stays on the paintings and glides with him
	var room := village as Room
	var rail: PackedVector2Array = room.link_rails[0]
	var pts: Array[Vector2] = []
	for i in rail.size() - 1:
		var steps := maxi(1, int(rail[i].distance_to(rail[i + 1]) / 6.0))   # 6 px a frame = his run
		for k in steps:
			pts.append(rail[i].lerp(rail[i + 1], float(k) / steps))
	var route_back := pts.duplicate()
	route_back.reverse()
	var worst := 0.0
	var off_paint := 0
	for leg in [route_back, pts]:
		lofi.global_position = leg[0]
		await _frames(60)
		var last: Vector2 = cam.get_screen_center_position()
		for pt in leg:
			lofi.global_position = pt
			await physics_frame
			await process_frame
			var now: Vector2 = cam.get_screen_center_position()
			worst = maxf(worst, now.distance_to(last))
			last = now
			if not room._covered(view.call().grow(-1.0)):
				off_paint += 1
	_check(off_paint == 0, "crossing between the village and the yard never shows past the paintings (%d frames did)" % off_paint)
	_check(worst < 14.0, "the camera glides at about his pace, no jump (fastest %.1f px a frame, he runs 6)" % worst)
	# a tall window (the browser pane on its side): the camera zooms in until the view fits the painting
	var tall := Vector2(1280, 2144)
	var f: Vector3 = room._frame(Vector2(1200, 1850), Vector2(1200, 1790), tall)
	var zt: float = room._cover_zoom(Vector2(f.x, f.y), f.z, tall)
	_check(room._covered(Rect2(Vector2(f.x, f.y) - tall / (2.0 * zt), tall / zt).grow(-1.0)),
		"in a tall window the view still fits the painting (zoom %.2f)" % zt)
	lofi.global_position = Vector2(1200, 1850)
	await _frames(90)
	# (the square's frame reaches down over the painting below it since 21 Dec, so the camera follows him there)
	var square_frame: Rect2 = room.zones[0]
	_check(square_frame.grow(1).encloses(view.call()) and room._covered(view.call().grow(-1.0)),
		"back in the village the camera keeps to the square's paintings (frame %s)" % square_frame)
	_check(square_frame.end.y > 2048.0 or not FileAccess.file_exists("res://data/levels/below.json"),
		"with the painting below the square in, the square's frame reaches down over it")
	if FileAccess.file_exists("res://data/levels/below.json"):
		# the floor runs down to the forest below the square, and the forest itself is off limits
		var walk_poly := (room.find_child("WalkOutline", true, false) as CollisionPolygon2D).polygon
		_check(Geometry2D.is_point_in_polygon(Vector2(1300, 2100), walk_poly), "Lofi can walk down to the forest's edge")
		_check(not Geometry2D.is_point_in_polygon(Vector2(1300, 2330), walk_poly), "but not into the forest")
		_check(room.find_child("BelowSnowTrail", true, false) != null, "and leaves prints in the snow down there")
	_check(lofi._snow().name == "SnowTrail", "and his footprints into the village's snow")
	village.queue_free()



## The yard's props are Astra's 3D assets: the rack takes a beating (8 hits,
## cracks at half, breaks into rubble that lies under everyone and stops blocking); the training dummy wobbles on a
## blow, goes down only to the slam, and gets back up.
func _test_yard_props() -> void:
	print("Yard props: breakables and the training dummy")
	_release_all()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	_world.add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(3)
	var rack := village.find_child("YardRack", true, false) as Breakable
	_check(rack != null and rack.hp == 8 and rack.frames.size() > rack.break_range.y, "the rack is Astra's, with 8 hits and its break frames")
	if rack == null:
		return
	var body_poly := (rack.get_node("Body/Footprint") as CollisionPolygon2D)
	var spot := Vector2.ZERO
	for q in body_poly.polygon:
		spot += q
	spot = rack.to_global(spot / body_poly.polygon.size())
	var cs := lofi.get_node("CollisionShape2D") as CollisionShape2D
	var space := lofi.get_world_2d().direct_space_state
	var free_at := func(pt: Vector2) -> bool:
		var q := PhysicsShapeQueryParameters2D.new()
		q.shape = cs.shape
		q.transform = Transform2D(cs.rotation, pt + cs.position)
		q.exclude = [lofi.get_rid()]
		return space.intersect_shape(q, 4).is_empty()
	_check(not free_at.call(spot), "standing, the rack is solid")
	for i in 3:
		rack.take_hit(1, spot + Vector2(0, 80), Vector2.UP)
	_check(not rack.is_cracked, "three blows only shake it")
	rack.take_hit(1, spot + Vector2(0, 80), Vector2.UP)
	_check(rack.is_cracked and not rack.is_broken, "at half its hits it cracks")
	while not rack.is_broken:
		rack.take_hit(1, spot + Vector2(0, 80), Vector2.UP)
	await _frames(int((rack.break_range.y - rack.break_range.x) / rack.fps * 60.0) + 20)
	_check(rack.frame == rack.break_range.y and (rack.get_node("Anim") as Sprite2D).z_index < 0, "it breaks and lies as rubble under everyone")
	_check(free_at.call(spot), "and Lofi can walk where it stood")
	var dummy := village.find_child("TrainingDummy", true, false) as TrainingDummy
	_check(dummy != null, "the training dummy stands in the ring")
	if dummy == null:
		return
	dummy.take_hit(1, dummy.global_position + Vector2(-80, 0), Vector2.RIGHT)
	await _frames(4)
	_check(dummy.frame >= dummy.ranges["wobble_right"].x and not dummy.down, "a blow makes it wobble")
	await _frames(60)
	_check(dummy.frame == 0, "and it settles back")
	dummy.take_hit(3, dummy.global_position + Vector2(-80, 0), Vector2.RIGHT)
	_check(dummy.down, "the slam knocks it down")
	await _frames(int((20 + 12) / 15.0 * 60.0) + int(dummy.get_up_after * 60.0) + 30)
	_check(not dummy.down and dummy.frame == 0, "and it gets back up")
	# Five steady blows fell it from wherever he stands (they used to carry him past it, and the slam came down behind it).
	lofi.process_mode = Node.PROCESS_MODE_INHERIT
	lofi.mouse_enabled = false
	var fell := [0]
	dummy.toppled.connect(func() -> void: fell[0] += 1)
	for from: Vector2 in [Vector2(-1, 0), Vector2(0.7, 0.35), Vector2(0, -0.5)]:
		while dummy.down:
			await physics_frame
		for i in 60:
			lofi.global_position = dummy.global_position + from * 120.0
			lofi.velocity = Vector2.ZERO
			await physics_frame
		lofi.aim = -from.normalized()
		for i in 420:
			if i % 14 == 0:
				Input.action_press("attack")
			elif i % 14 == 2:
				Input.action_release("attack")
			await physics_frame
			if dummy.down:
				break
		Input.action_release("attack")
	_check(fell[0] == 3, "five steady blows fell it from every side (%d of 3)" % fell[0])
	village.queue_free()



## Lofi's health (12 Dec, the Hades way): a hit takes health, flashes him and gives a moment's safety but doesn't stop
## him; the flash step dodges; at zero he goes down and can't act; revive brings him back.
func _test_health() -> void:
	print("Health: hurt, safety, down, back up")
	var lofi := await _setup()
	var changes := [0]
	lofi.health_changed.connect(func(_hp: int, _m: int) -> void: changes[0] += 1)
	var downs := [0]
	lofi.died.connect(func() -> void: downs[0] += 1)
	var full := lofi.hp
	_check(full == lofi.tuning.max_hp, "he starts with full health (%d)" % full)
	lofi.take_hit(10, lofi.global_position + Vector2(100, 0), Vector2.LEFT)
	_check(lofi.hp == full - 10 and changes[0] == 1, "a bite takes 10 health (%d left)" % lofi.hp)
	lofi.take_hit(10, lofi.global_position + Vector2(100, 0), Vector2.LEFT)
	_check(lofi.hp == full - 10, "straight after a hit he can't be hit again (he blinks)")
	for i in 600:
		await physics_frame
		if lofi._invuln <= 0.0:
			break
	await _frames(40)
	Input.action_press("move_up")
	await _frames(2)
	Input.action_press("flash_step")
	await _frames(2)
	Input.action_release("flash_step")
	lofi.take_hit(10, lofi.global_position + Vector2(100, 0), Vector2.LEFT)
	_check(lofi.state == Lofi.State.FLASH_STEP and lofi.hp == full - 10, "the flash step dodges a bite")
	_release_all()
	await _frames(40)
	lofi.take_hit(999, lofi.global_position + Vector2(100, 0), Vector2.LEFT)
	_check(lofi.state == Lofi.State.DEAD and lofi.hp == 0 and downs[0] == 1, "at zero health he goes down")
	await _frames(20)
	Input.action_press("attack")
	await _frames(4)
	Input.action_release("attack")
	Input.action_press("flash_step")
	await _frames(4)
	Input.action_release("flash_step")
	_check(lofi.state == Lofi.State.DEAD and lofi.combo_index == -1, "and can't swing or dash while down")
	lofi.revive(Vector2(40, 40))
	await _frames(3)
	_check(lofi.hp == lofi.max_hp and lofi.state != Lofi.State.DEAD and lofi.rig.modulate.a > 0.3, "revive: back up with full health")
	Engine.time_scale = 1.0


## The dire wolf (LEVELS.md Level 1: "Wolves lunge; the player learns to flash step through the lunge and strike from
## behind"): it closes in, crouches as a warning, lunges and bites; a flash step as it lunges dodges; Lofi's combo
## kills it; in a pack no more than two attack at once.
func _test_wolf() -> void:
	print("Dire wolf: warning, lunge, bite, dodge, death, pack")
	var lofi := await _setup()
	var wolf := DireWolf.new()
	wolf.position = Vector2(560, 80)
	wolf.target = lofi
	_world.add_child(wolf)
	var full := lofi.hp
	var saw_windup := false
	var bitten := false
	for i in 600:
		await physics_frame
		if wolf.state == DireWolf.S.WINDUP:
			saw_windup = true
		if lofi.hp < full:
			bitten = true
			break
	_check(saw_windup, "the wolf crouches as a warning before it lunges")
	_check(bitten and lofi.hp == full - wolf.bite_damage, "then lunges and bites (%d health left)" % lofi.hp)
	Engine.time_scale = 1.0
	# the next lunge: dash out of its path as it leaps
	var leapt := false
	for i in 900:
		await physics_frame
		if wolf.state == DireWolf.S.LUNGE and lofi._invuln <= 0.0 and wolf.state_time() < 0.04:      # a leap that has only just begun
			leapt = true
			break
	var before := lofi.hp
	var gap := wolf.global_position.distance_to(lofi.global_position)
	var could := lofi._can_flash_step()
	var side := Vector2(-wolf._lunge_dir.y, wolf._lunge_dir.x)
	if absf(side.x) > absf(side.y):                 # out of its path: it can come from any side
		Input.action_press("move_right" if side.x > 0.0 else "move_left")
	else:
		Input.action_press("move_down" if side.y >= 0.0 else "move_up")
	Input.action_press("flash_step")
	await _frames(2)
	Input.action_release("flash_step")
	await _frames(30)
	_release_all()
	_check(leapt and lofi.hp == before, "a flash step as it lunges dodges the bite (leapt %s, health %d to %d, leap %s, gap %.0f, could dash %s)" % [leapt, before, lofi.hp, wolf._lunge_dir.snapped(Vector2(0.01, 0.01)), gap, could])
	wolf.queue_free()
	# Lofi's combo: a wolf held in front of him goes down before the chain ends
	var w2 := DireWolf.new()
	w2.position = lofi.global_position + Vector2(105, 0)
	w2.target = lofi
	_world.add_child(w2)
	await _frames(2)
	w2.set_physics_process(false)                  # held still: this checks the blows, not the chase
	w2.state = DireWolf.S.CHASE
	var dead := [false]
	w2.died.connect(func(_w: DireWolf, _slam: bool) -> void: dead[0] = true)
	lofi.face_toward(Vector2.RIGHT)
	lofi.tuning = lofi.tuning.duplicate()
	lofi.tuning.hitstop_time = 0.0                 # the hit-stop waits real time: on a fast headless run it can stall the combo
	for k in 20:
		Input.action_press("attack")
		await _frames(3)
		Input.action_release("attack")
		await _frames(12)
		if dead[0]:
			break
	Engine.time_scale = 1.0
	_check(dead[0], "Lofi's combo kills it")
	await _frames(90)
	# a pack of four round him: never more than two attacking at once
	lofi.invincible = true
	var pack: Array[DireWolf] = []
	for k in 4:
		var w := DireWolf.new()
		var a := TAU * k / 4.0 + 0.4
		w.position = lofi.global_position + Vector2(cos(a) * 520.0, sin(a) * 260.0)
		w.target = lofi
		_world.add_child(w)
		pack.append(w)
	var most := 0
	var any := 0
	for i in 600:
		await physics_frame
		var n := 0
		for w in pack:
			if w.state == DireWolf.S.WINDUP or w.state == DireWolf.S.LUNGE:
				n += 1
		most = maxi(most, n)
		any += 1 if n > 0 else 0
	_check(most <= 2 and any > 0, "a pack of four never has more than two attacking at once (most %d)" % most)
	lofi.invincible = false
	Engine.time_scale = 1.0


## A pack hunts together: they come in as a file, close a ring round him all running the same way, and strike in tandem.
func _test_wolf_pack() -> void:
	print("Wolf pack: file, ring, tandem strikes")
	var lofi := await _setup()
	lofi.invincible = true
	seed(11)
	var pack: Array[DireWolf] = []
	for k in 4:
		var w := DireWolf.new()
		w.position = Vector2(700 + 60 * k, -120 + 60 * k)
		w.target = lofi
		_world.add_child(w)
		pack.append(w)
	var hunt := WolfPack.of(lofi)
	var ringed := false
	var same_way := 0
	var counted := 0
	var leaps: Array[float] = []
	var from: Array[float] = []
	var was := {}
	var most := 0
	for i in 1500:
		await physics_frame
		var busy := 0
		for w in pack:
			if w.state == DireWolf.S.LUNGE and was.get(w, -1) != DireWolf.S.LUNGE:
				leaps.append(i / 60.0)
				from.append(hunt._angle(w))
			was[w] = w.state
			busy += 1 if w.state == DireWolf.S.WINDUP or w.state == DireWolf.S.LUNGE else 0
		most = maxi(most, busy)
		if hunt.ring.size() == 4:
			var widest := 0.0
			for k in 4:
				widest = maxf(widest, hunt._behind(hunt._angle(hunt.ring[k]), hunt.ring[(k + 1) % 4]))
			ringed = ringed or widest < deg_to_rad(125.0)
			for w in hunt.ring:
				var off := hunt._offset(w)
				var v := WolfPack._floor(w.velocity)
				if v.length() > 60.0 and absf(off.length() - hunt.radius) < 60.0:
					counted += 1
					same_way += 1 if off.cross(v) * hunt.way > 0.0 else 0
	_check(ringed, "four wolves close the ring: no gap wider than a third of the way round")
	_check(counted > 0 and same_way > counted * 0.8, "they follow each other the same way round (%d%%)" % (100.0 * same_way / maxi(counted, 1)))
	var tandem := 0
	for k in range(1, leaps.size()):
		if leaps[k] - leaps[k - 1] < 1.3:
			tandem += 1
	_check(leaps.size() >= 6 and tandem >= leaps.size() / 3.0, "they strike in tandem (%d leaps, %d right after another)" % [leaps.size(), tandem])
	_check(most <= 2, "and never more than two at once (most %d)" % most)
	lofi.invincible = false
	Engine.time_scale = 1.0


## 23 Dec, The last wolf of a wave falls in the middle of its leap and is gone before the next ones come:
## the pack has to forget it. (Handing the deleted wolf to erase() reads freed memory in the released game, and it stood still.)
func _test_pack_after_a_wave() -> void:
	print("Wolf pack: a new wave after the last one fell in mid leap")
	var lofi := await _setup()
	lofi.invincible = true
	seed(4)
	var hunt := WolfPack.of(lofi)
	var come := func(n: int) -> Array[DireWolf]:
		var out: Array[DireWolf] = []
		for k in n:
			var w := DireWolf.new()
			w.position = Vector2(500 + 70 * k, -60 + 70 * k)
			w.target = lofi
			_world.add_child(w)
			out.append(w)
		return out
	var first: Array[DireWolf] = come.call(2)
	await _frames(40)
	hunt.strikers = first.duplicate()
	hunt._queue = first.duplicate()
	for w in first:
		w.take_hit(99, lofi.global_position, Vector2.RIGHT)
	await _frames(240)
	_check(not is_instance_valid(first[0]) and not is_instance_valid(first[1]), "both have been taken away")
	var second: Array[DireWolf] = come.call(3)
	var leaps := 0
	var was := {}
	for i in 900:
		await physics_frame
		for w in second:
			leaps += 1 if w.state == DireWolf.S.LUNGE and was.get(w, -1) != DireWolf.S.LUNGE else 0
			was[w] = w.state
	_check(hunt.strikers.all(func(w: Variant) -> bool: return is_instance_valid(w)) and hunt.ring.all(func(w: Variant) -> bool: return is_instance_valid(w)), "the pack only knows wolves that are there")
	_check(leaps >= 3, "and the new ones attack (%d leaps in 15 s)" % leaps)
	lofi.invincible = false
	Engine.time_scale = 1.0


## 23 Dec: a robot player was squeezed over the yard's edge in a corner, and enemies came in behind the fence. Survival's place has to hold him, and nobody may come in where
## he can't be reached or can't find him. (Since 25 Dec it is the Bone Canyon.)
func _test_yard_holds() -> void:
	print("Survival's canyon: nobody gets out, everybody can be reached")
	_release_all()
	Engine.time_scale = 1.0
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var surv: Survival = load("res://scenes/survival/Survival.tscn").instantiate()
	surv.over = true                                      # no waves
	_world.add_child(surv)
	await _frames(3)
	var lofi := surv.lofi
	var space := lofi.get_world_2d().direct_space_state
	var ground := {}
	ground = Ground.reach(space, surv.start, 6.0, 12.0, 60000)
	var edge: Array[Vector2] = []
	for p: Vector2 in ground:
		if not (ground.has(p + Vector2(12, 0)) and ground.has(p + Vector2(-12, 0)) and ground.has(p + Vector2(0, 12)) and ground.has(p + Vector2(0, -12))):
			edge.append(p)
	var out: Array[String] = []
	seed(9)
	var wolf := DireWolf.new()
	wolf.target = lofi
	surv.world.add_child(wolf)
	for i in 120:
		var at: Vector2 = edge[(i * 37) % edge.size()]
		var away := Vector2.ZERO
		for d in 16:
			var v := Vector2.from_angle(TAU * d / 16.0)
			if not ground.has((at + v * 40.0).snapped(Vector2(12, 12))):
				away += v
		away = away.normalized() if away != Vector2.ZERO else Vector2.RIGHT
		lofi.state = Lofi.State.IDLE
		lofi.global_position = at - away * 14.0
		lofi._flash_cooldown = 0.0
		lofi._roll_cooldown = 0.0
		wolf.global_position = at - away * 60.0
		wolf.state = DireWolf.S.CHASE
		if i % 2 == 0:
			lofi._start_flash_step(away)
		else:
			lofi._start_roll(away)
		for f in 26:
			await physics_frame
			if f == 12:
				lofi._flash_cooldown = 0.0
				lofi._start_flash_step(away.rotated(randf_range(-1.2, 1.2)))
		var c := lofi.global_position.snapped(Vector2(12, 12))
		var held := false
		for x in range(-3, 4):
			for y in range(-3, 4):
				held = held or ground.has(c + Vector2(x, y) * 12.0)
		if not held:
			out.append("%s to %s" % [at.round(), lofi.global_position.round()])
	_check(ground.size() > 30000 and out.is_empty(), "he stays in the canyon wherever he throws himself against its rocks (%d places, %d out: %s)" % [120, out.size(), ", ".join(out.slice(0, 4))])
	wolf.queue_free()
	# where the others come in, on a computer's screen, a wide phone's and in a square window
	var walk := Ground.reach(space, surv.start, 26.0, 24.0, 20000)
	var lost := 0
	var shown := {}
	var close := INF
	var twice := 0
	var sides := {}
	var window := root.size
	surv._look_at_the_ground()
	for screen: Vector2i in [Vector2i(1280, 720), Vector2i(1560, 720), Vector2i(900, 900)]:
		root.size = screen
		await _frames(2)
		shown[screen] = 0
		for i in 200:
			lofi.global_position = surv.start if i < 40 else surv._spots.keys().pick_random()
			surv.room._refit_camera()
			var p := surv._spawn_point()
			var c := p.snapped(Vector2(24, 24))
			var fine := false
			for x in range(-2, 3):
				for y in range(-2, 3):
					fine = fine or walk.has(c + Vector2(x, y) * 24.0)
			lost += 0 if fine else 1
			shown[screen] += int(surv._picture().has_point(p))
			close = minf(close, ((p - lofi.global_position) * Vector2(1.0, 2.0)).length())
			if i < 40 and screen.x == 1280:
				sides[wrapi(roundi(surv._sides[-1] / TAU * 4.0), 0, 4)] = true
				twice += int(surv._sides.size() > 1 and absf(angle_difference(surv._sides[0], surv._sides[1])) < 0.7)
	root.size = window
	_check(lost == 0, "every enemy comes in where it can walk to him (%d of 600 could not)" % lost)
	_check(shown[Vector2i(1280, 720)] == 0 and shown[Vector2i(1560, 720)] < 6 and shown[Vector2i(900, 900)] < 30, "and outside his picture, of 200 on each screen these inside it: %s" % shown)
	_check(close >= surv.comes_from.x - 40.0, "but not so near that he could be at one in less than half a second (the leaderboard counts on that): %d floor px" % close)
	_check(sides.size() >= 3 and twice == 0, "from all around, never twice running from the same side (%d of 4 sides, %d of 40 twice)" % [sides.size(), twice])
	# and they find the way: out of every corner of the canyon to wherever he stands
	var late: Array[String] = []
	var from: Array[Vector2] = [Vector2(22290, -5500), Vector2(22790, -5490), Vector2(23640, -5400), Vector2(24560, -4640), Vector2(24330, -4250), Vector2(21240, -3990)]
	var where: Array[Vector2] = [surv.start, Vector2(24330, -4450), Vector2(22330, -5270), Vector2(23650, -5260)]
	lofi.invincible = true
	for i in from.size() * where.size():
		@warning_ignore("integer_division")
		var at: Vector2 = Ground.nearest(surv._spots, from[i / where.size()], Survival.APART)
		lofi.global_position = where[i % where.size()]
		var e: CharacterBody2D = YetiMob.new() if i % 2 == int(i / 4.0) % 2 else DireWolf.new()
		e.set("target", lofi)
		e.position = at
		surv.world.add_child(e)
		var there := false
		for f in 60 * 10:
			surv._show_the_way(1.0 / 60.0)
			await physics_frame
			if (e.global_position - lofi.global_position).length() < 420.0 and Ground.clear_way(space, e.global_position, lofi.global_position):
				there = true
				break
		if not there:
			late.append("%s from %s to him at %s stopped at %s, detour %s" % ["yeti" if e is YetiMob else "wolf", at, lofi.global_position, e.global_position.round(), e.get("detour")])
		e.queue_free()
		await physics_frame
	_check(late.is_empty(), "they walk round what stands between them and him (%s)" % ("all %d came" % (from.size() * where.size()) if late.is_empty() else ", ".join(late)))
	# whoever is pushed across the rocks after all is put back at once: from out there nobody could come in again
	var astray := []
	for at: Vector2 in [Vector2(22850, -5660), Vector2(21480, -4600), Vector2(24230, -3800)]:
		var e := DireWolf.new()
		e.target = lofi
		e.position = at + Vector2(20, 0)
		surv.world.add_child(e)
		lofi.global_position = at
		surv._show_the_way(1.0)
		await _frames(2)
		for who: Node2D in [lofi, e]:
			if surv._beyond(who.global_position + Ground.FEET) or who.global_position.distance_to(at) > 220.0:
				astray.append(who.global_position.round())
		e.queue_free()
	_check(astray.is_empty(), "whoever gets across them after all is put back at once (%s)" % [astray])
	# the picture: never past the painting, on any screen, also with the camera further back for the mammoths
	var box := Rect2(21000, -6000, 3840, 2560)
	var past := []
	for screen: Vector2 in [Vector2(1280, 720), Vector2(1560, 720), Vector2(1280, 1280), Vector2(1280, 2276)]:      # (a computer, a wide phone, a square window, a phone held upright)
		for wide: float in [1.0, Survival.PULL_BACK[0], Survival.PULL_BACK[1]]:
			surv.room._back = wide
			for i in 60:
				var p: Vector2 = surv._spots.keys()[i * 37 % surv._spots.size()]
				var f: Vector3 = surv.room._frame(p, p + surv.room._cam_off, screen)
				var z: float = surv.room._cover_zoom(Vector2(f.x, f.y), f.z, screen)
				if not box.grow(1.0).encloses(Rect2(Vector2(f.x, f.y) - screen / (2.0 * z), screen / z)):
					past.append([screen, wide, p])
	_check(past.is_empty(), "on no screen does the camera show anything past the painting (%d times: %s)" % [past.size(), past.slice(0, 3)])
	surv.queue_free()


## The fewer wolves are left, the bolder they get: the last one of a pack attacks more often than a wolf that came alone, and some of its leaps come
## quicker.
func _test_wolf_fury() -> void:
	print("Wolves: bolder as they get fewer")
	var leaps := {}
	var crouches: Array[float] = []
	for size in [1, 4]:
		var lofi := await _setup()
		lofi.invincible = true
		seed(5)
		var pack: Array[DireWolf] = []
		for k in size:
			var w := DireWolf.new()
			w.position = Vector2(420 + 60 * k, -80 + 60 * k)
			w.target = lofi
			_world.add_child(w)
			pack.append(w)
		await _frames(60)
		var hunt := WolfPack.of(lofi)
		if size == 4:
			_check(is_zero_approx(hunt.fury()), "a whole pack is calm")
		while pack.size() > 1:
			pack.pop_back().take_hit(99, lofi.global_position, Vector2.RIGHT)
		await _frames(2)
		if size == 4:
			_check(is_equal_approx(hunt.fury(), 0.75), "the last of four is at its boldest (%.2f)" % hunt.fury())
		var last := pack[0]
		var was := last.state
		leaps[size] = 0
		for i in 1500:
			await physics_frame
			if last.state == DireWolf.S.LUNGE and was != DireWolf.S.LUNGE:
				leaps[size] += 1
				if size == 4:
					crouches.append(last._crouch / last.windup_time)
			was = last.state
		last.queue_free()
		lofi.invincible = false
	Engine.time_scale = 1.0
	_check(leaps[4] > leaps[1], "the last of a pack attacks more often than a lone wolf (%d against %d in 25 s)" % [leaps[4], leaps[1]])
	_check(crouches.any(func(c: float) -> bool: return c < 0.85) and crouches.all(func(c: float) -> bool: return c >= 0.65),
		"some of its leaps come quicker, but there is always a warning (%.2f to %.2f)" % [crouches.min(), crouches.max()])


## The same three wolves, by how sure of themselves they are.
func _test_nerve() -> void:
	print("Enemies: careful at the start, bold later")
	var leaps := {}
	var together := {}
	var warning := {}
	for nerve in [0.8, 1.0, 1.4]:
		var lofi := await _setup()
		lofi.invincible = true
		seed(11)
		var pack: Array[DireWolf] = []
		for k in 4:
			var w := DireWolf.new()
			w.nerve = nerve
			w.target = lofi
			w.position = Vector2(500 + 80 * k, -120 + 70 * k)
			_world.add_child(w)
			pack.append(w)
		leaps[nerve] = 0
		together[nerve] = 0
		warning[nerve] = INF
		var was := {}
		for i in 1500:
			await physics_frame
			var busy := 0
			for w in pack:
				busy += 1 if w.state in [DireWolf.S.WINDUP, DireWolf.S.LUNGE] else 0
				if w.state == DireWolf.S.LUNGE and was.get(w) != DireWolf.S.LUNGE:
					leaps[nerve] += 1
					warning[nerve] = minf(warning[nerve], w._crouch)
				was[w] = w.state
			together[nerve] = maxi(together[nerve], busy)
		lofi.invincible = false
	print("    leaps in 25 s %s, at once %s, shortest warning %s" % [leaps, together, warning])
	_check(leaps[0.8] < leaps[1.0] and leaps[1.0] < leaps[1.4], "they attack more often the higher their level")
	_check(together[0.8] == 1 and together[1.0] >= 2, "at the start only one comes at a time, later they come together")
	_check(warning[0.8] > 0.6 and warning[1.4] > 0.28, "and warn longer at the start; there is always a warning")
	var waves: Array = JSON.parse_string(FileAccess.get_file_as_string(Survival.WAVES))
	var many := waves.map(func(w: Dictionary) -> int: return int(w["yetis"]) + int(w["wolves"]))
	_check(many[0] == 1 and many[1] == 2 and many[-1] >= 5, "survival starts with one enemy and grows (%s)" % [many])


## Survival (TECH_PLAN 13, must-have): waves of wolves come in on open floor, kills and cleared waves score, a cleared
## wave gives a little health back and the next wave starts, and Lofi's fall ends the run with the score card.
func _test_survival() -> void:
	print("Survival: waves, score, healing, game over")
	_release_all()
	Engine.time_scale = 1.0
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var window := root.size
	root.size = Vector2i(1280, 720)                    # (else it is a square: he would see more than on any screen)
	# what he has bought in the story he has here too, also when survival is chosen straight from the menu
	Progress.file = "user://test_progress_%d.json" % OS.get_process_id()
	Progress.reset()
	Progress.owned = {"vine": true}
	Growth.level = 5
	Progress.save()
	Progress.reset()
	var surv: Survival = load("res://scenes/survival/Survival.tscn").instantiate()
	_world.add_child(surv)
	await _frames(3)
	var lofi := surv.lofi
	_check(lofi.knows_vines(), "the vines he has bought are his in survival too")
	_check(Growth.level == 5 and lofi.max_hp == Growth.lofi_health(lofi.tuning.max_hp) and lofi.max_hp > 140 and lofi.hp == lofi.max_hp and Growth.lofi_blow() > 1.39, "and so is his level: more health (%d) and harder blows (x%.1f)" % [lofi.max_hp, Growth.lofi_blow()])
	Progress.forget()
	surv.queue_free()
	await _frames(2)
	surv = load("res://scenes/survival/Survival.tscn").instantiate()
	_world.add_child(surv)
	await _frames(3)
	lofi = surv.lofi
	_check(not lofi.knows_vines() and lofi.max_hp == lofi.tuning.max_hp, "a new player has neither")
	# in the browser the canyon's pictures may still be on their way
	var hud := surv.room.hud
	var sheet := surv.room.get_node("Dark/Sheet") as ColorRect
	_check(not surv.lit and sheet.is_visible_in_tree() and sheet.modulate.a == 1.0 and (sheet.get_parent() as CanvasLayer).layer > 18, "at first it is dark: nobody sees an empty floor")
	surv.land.ready_to_load = false
	Input.action_press("move_right")
	await _frames(150)
	_check(not surv.lit and surv.wave == 0 and surv.run_time == 0.0 and sheet.modulate.a == 1.0, "as long as the canyon's pictures aren't there it stays dark, no wave comes and no time counts")
	_check(lofi.global_position.distance_to(surv.start) < 3.0 and surv.hud._banner.text == "The canyon is still loading", "he waits, and reads why (%s)" % surv.hud._banner.text)
	Input.action_release("move_right")
	surv.land.ready_to_load = true
	for i in 200:
		await physics_frame
		if surv.lit:
			break
	_check(surv.lit and surv.land.all_up() and not lofi.resting and surv.wave == 0, "then they go up, all of them, and he may begin")
	_check(hud.area == "The Bone Canyon" and hud.objective == "Hold out against the waves" and hud.map_texture == load("res://art/ui/hud/map_arena.webp") and hud.map_rect == Rect2(21000, -6000, 3840, 2560), "the plates and the small map are the canyon's (%s)" % hud.area)
	_check(lofi._snow() != null and lofi._snow().get("area") == Vector2(3840, 2560) and CastShadow.shade_at(Vector2(21700, -4900)) > 0.3 and CastShadow.shade_at(Vector2(22900, -4500)) < 0.1, "he leaves prints in its snow, and its rocks throw their shade")
	lofi.take_hit(30, lofi.global_position + Vector2(100, 0), Vector2.LEFT)
	Engine.time_scale = 1.0
	var hurt_hp := lofi.hp
	var arrived := false
	for i in 400:
		await physics_frame
		if surv.alive() >= 1:
			arrived = true
			break
	_check(surv.wave == 1 and arrived, "wave 1 starts with one enemy")
	_check(sheet.modulate.a == 0.0 and not sheet.visible, "and by then it is light")
	var space := lofi.get_world_2d().direct_space_state
	var first := get_nodes_in_group("enemies")[0] as Node2D
	_check(not surv._picture().has_point(first.global_position) and Ground.clear_way(space, first.global_position, lofi.global_position), "it comes in outside his picture, where nothing stands between them (%d floor px away)" % ((first.global_position - lofi.global_position) * Vector2(1, 2)).length())
	var reach := _flood(space, surv.start, 32.0)
	var walls := (surv.world.get_node("ArenaWalls").get_child(0) as CollisionPolygon2D).polygon
	var out := 0
	for p: Vector2 in reach:
		out += 0 if Geometry2D.is_point_in_polygon(p, walls) else 1
	_check(reach.size() > 3500 and out == 0 and reach.has(Vector2(21216, -3968)), "the canyon is closed, the cleft he once came through as well (%d spots, %d outside)" % [reach.size(), out])
	for i in 1200:
		await physics_frame
		for w in root.get_tree().get_nodes_in_group("enemies"):
			if int(w.get("max_hp")) > 0 and w.is_in_group("enemies"):
				for k in 40:
					w.take_hit(1, lofi.global_position, Vector2.RIGHT)
		if surv.wave == 2:
			break
	_check(surv.kills == 1 and surv.score == surv.wolf_points + surv.wave_points,
		"clearing wave 1 scores its wolf and the wave bonus (score %d)" % surv.score)
	var for_kill := ceili(lofi.max_hp * lofi.tuning.kill_heal)
	_check(lofi.hp == mini(hurt_hp + for_kill + ceili(lofi.max_hp * surv.heal_per_wave / 100.0), lofi.max_hp), "a cleared wave gives him a little health back (%d)" % lofi.hp)
	_check(surv.wave == 2, "and the next wave starts")
	# it is a big place, but nobody waits long for them: how soon after "Wave N" does the first one crouch to leap at somebody who only stands there?
	var soon := []
	lofi.invincible = true
	for where: Vector2 in [surv.start, Vector2(22900, -4500), Vector2(21400, -4020), Vector2(24500, -4900), Vector2(23300, -3720)]:
		for e in get_nodes_in_group("enemies"):
			e.free()
		surv._to_spawn.clear()
		lofi.global_position = where
		surv.room._refit_camera()
		surv.wave = 0
		surv._start_wave()
		for i in 600:
			await physics_frame
			if get_nodes_in_group("enemies").any(func(e: Node) -> bool: return e is DireWolf and (e as DireWolf).state == DireWolf.S.WINDUP):
				soon.append(snappedf(i / 60.0, 0.1))
				break
	_check(soon.size() == 5 and soon.max() < 4.0, "the first one is with him within four seconds, wherever he stands (%s)" % [soon])
	root.size = window
	lofi._invuln = 0.0
	lofi.invincible = false
	lofi.take_hit(999, lofi.global_position + Vector2(100, 0), Vector2.LEFT)
	for i in 600:
		await physics_frame
		if surv.hud.is_game_over_showing():
			break
	_check(surv.over and surv.hud.is_game_over_showing(), "when Lofi falls the run ends and the score card shows")
	Engine.time_scale = 1.0
	# higher waves: more of them, tougher, and they hit harder; never more than the leaderboard's server takes for a wave (2n + 6)
	var waves: Array = JSON.parse_string(FileAccess.get_file_as_string(Survival.WAVES))
	var many := func(n: int) -> int: return Survival.who_comes(waves, n).x + Survival.who_comes(waves, n).y
	var told := ""
	var grows := true
	for n in range(1, 100):
		grows = grows and many.call(n) <= 2 * n + 6 and many.call(n + 1) >= many.call(n) and Growth.foe_health("yeti", 8, n + 1) >= Growth.foe_health("yeti", 8, n) and Growth.foe_blow("yeti", 14, n + 1) >= Growth.foe_blow("yeti", 14, n)
	for n in [1, 3, 5, 10, 15, 20]:
		told += "  %d: %d of them, a yeti takes %d blows and gives %d" % [n, many.call(n), Growth.foe_health("yeti", 8, Survival.foe_level(n)), Growth.foe_blow("yeti", 14, Survival.foe_level(n))]
	_check(grows and many.call(1) == 1 and many.call(10) >= 10 and Growth.foe_health("yeti", 8, 3) < 13 and Growth.foe_health("yeti", 8, 10) > 40 and Growth.foe_blow("yeti", 14, 10) > lofi.tuning.max_hp, "every wave is harder than the last, and at level 1 the tenth is out of reach (%s)" % told.strip_edges())
	surv.over = false
	surv.wave = 8                                       # (the tenth is the mammoth's)
	surv._start_wave()
	surv.over = true
	_check(Survival.strength_of(surv._to_spawn) == Survival.who_comes(waves, 9).x * 2 + Survival.who_comes(waves, 9).y, "the ninth wave comes that way, as strong as it is written, whoever is in it (%s)" % [surv._to_spawn])
	surv.queue_free()


## Shadows: everyone throws his own
## shape on the ground in every move and direction, props throw theirs, and nobody is lit while standing in shade.
func _test_shadows() -> void:
	print("Shadows")
	_release_all()
	Engine.time_scale = 1.0
	var meta := SpriteView.info()
	var data := CastShadow.read("res://art/characters/lofi3d/lofi3d_shadow.json")
	var missing: Array[String] = []
	var n := 0
	for view in meta["views"]:
		for m in meta["anims"]:
			if meta["views"][view].has("only") and not m in meta["views"][view]["only"]:
				continue
			var from: Dictionary = data["late"] if SpriteView.on_packed_sheet(m) else data["shadows"]
			for side in (["r"] if view in ["s", "n"] else ["r", "l"]):
				var rows: Array = ((from[side].get(view, {}) as Dictionary)).get(m, [])
				n += 1
				if rows.size() != int(meta["anims"][m]["frames"]):
					missing.append("%s %s %s" % [side, view, m])
	_check(missing.is_empty(), "Lofi has a shadow for every drawing: all moves, all directions (%d sets, missing: %s)" % [n, missing.slice(0, 5)])
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	_world.add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	lofi.global_position = Vector2(3700, 100)
	await _frames(12)
	var shade := lofi.get_node("CastShadow") as LofiShadow
	_check(shade.visible and shade.region_rect.size.x > 8.0 and not (lofi.get_node("Shadow") as CanvasItem).visible, "standing, his own shape lies on the ground instead of the old oval")
	Input.action_press("move_left")
	await _frames(20)
	var now := shade.drawing_of(lofi._view)
	_check(shade.visible and shade.flip_h == (lofi.rig.scale.x < 0.0) and now[0] == "run", "running left it is the run's shadow, mirrored with him")
	Input.action_release("move_left")
	await _frames(40)
	Input.action_press("attack")
	await _frames(3)
	Input.action_release("attack")
	await _frames(8)
	now = shade.drawing_of(lofi._view)
	_check(shade.visible and now.size() == 2 and String(now[0]).begins_with("atk_") and shade.texture.resource_path.contains("atk"), "in a swing the sword's shadow is in it (%s)" % [now])
	await _frames(120)
	lofi.rig.position.y = -200.0
	await process_frame
	await process_frame
	_check(shade.position.x > 100.0 and shade.position.y > 20.0 and shade.position.y < 60.0, "off the ground his shadow stays on it and slides out from under him")
	lofi.rig.position.y = 0.0
	var without := 0
	for v in get_nodes_in_group("villagers"):
		var c := v.get_node_or_null("CastShadow") as CastShadow
		without += 0 if c and c.visible else 1
	_check(without == 0 and get_nodes_in_group("villagers").size() >= 7, "every villager throws a shadow")
	var world_shade := village.find_child("WorldShade", true, false) as WorldShade
	var dark := Vector2.INF
	for y in range(-700, 900, 24):
		for x in range(2400, 4600, 24):
			if dark == Vector2.INF and CastShadow.shade_at(Vector2(x, y)) > 0.95:
				dark = Vector2(x, y)
	_check(world_shade != null and dark != Vector2.INF and CastShadow.shade_at(Vector2(3700, 100)) == 0.0, "the yard's fences and trees shade the snow, the open middle is clear")
	lofi.global_position = dark
	lofi.set_physics_process(false)
	await _frames(50)
	_check(lofi.modulate.r < 0.8, "standing in that shade he is darker (%.2f)" % lofi.modulate.r)
	lofi.global_position = Vector2(3700, 100)
	await _frames(60)
	_check(lofi.modulate.r > 0.97, "and bright again outside it")
	lofi.set_physics_process(true)
	var rack := village.find_child("YardRack", true, false) as Breakable
	_check((rack.get_node("Shade") as CanvasItem).modulate.a > 0.9, "the weapon rack throws its own")
	rack.break_apart(Vector2.RIGHT)
	await _frames(40)
	_check((rack.get_node("Shade") as CanvasItem).modulate.a < 0.05, "which goes when it is smashed")


## The dodge roll. With the real drawings when they are in; until
## then with a stand-in clip, so its rules are checked all the same.
func _test_roll() -> void:
	print("Dodge roll")
	_release_all()
	Engine.time_scale = 1.0
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var lofi: Lofi = load("res://scenes/player/Lofi.tscn").instantiate()
	_world.add_child(lofi)
	lofi.mouse_enabled = false
	await _frames(4)
	if not lofi.can_roll():
		Input.action_press("roll")
		await _frames(2)
		Input.action_release("roll")
		_check(lofi.state == Lofi.State.FLASH_STEP, "without the roll's drawings its button is still a flash step")
		await _frames(60)
		var travel := []
		for i in 21:
			travel.append(1.8 * i / 20.0)
		for v in lofi.rig.get_children():
			if v is SpriteView and not SpriteView.info()["views"][v.view_key].has("only"):
				var a := Animation.new()
				a.length = 0.667
				(v.get_node("Anim") as AnimationPlayer).get_animation_library("").add_animation("roll", a)
				v.travels["roll"] = travel
	lofi.global_position = Vector2.ZERO
	lofi._set_aim(Vector2.RIGHT, true)
	await _frames(20)
	Input.action_press("move_down")
	Input.action_press("roll")
	var from := lofi.global_position
	await _frames(3)
	Input.action_release("roll")
	Input.action_release("move_down")
	var safe_at := []
	var took := 0
	for i in 90:
		await physics_frame
		took += 1
		if lofi.invincible:
			safe_at.append(i / 60.0)
		if lofi.state != Lofi.State.ROLL:
			break
	var went := lofi.global_position - from
	var floor_px := Vector2(went.x, went.y / Lofi.ISO_Y).length()
	_check(went.y > 60.0 and absf(went.x) < 12.0, "he rolls the way he pushes, not the way he faced (%d, %d)" % [went.x, went.y])
	_check(absf(floor_px - lofi.tuning.roll_distance) < 30.0 and took / 60.0 < 0.75, "it carries him %d floor px in %.2f s" % [floor_px, took / 60.0])
	_check(not safe_at.is_empty() and safe_at[0] < 0.1 and safe_at[-1] < took / 60.0 - 0.1 and not lofi.invincible, "nothing can hit him in the middle of it (%.2f to %.2f s), but he can be hit as he gets up" % [safe_at[0], safe_at[-1]])
	await _frames(30)
	Input.action_press("attack")
	await _frames(4)
	Input.action_release("attack")
	var swinging := lofi.state == Lofi.State.ATTACK
	Input.action_press("roll")
	await _frames(2)
	Input.action_release("roll")
	_check(swinging and lofi.state == Lofi.State.ROLL and lofi.combo_index == -1, "he can roll out of a swing")
	await _frames(8)
	Input.action_press("attack")
	await _frames(1)
	Input.action_release("attack")
	var then := false
	for i in 60:
		await physics_frame
		if lofi.state == Lofi.State.ATTACK:
			then = true
			break
	_check(then, "and a swing pressed during the roll comes right after it")
	await _frames(150)
	var wall := StaticBody2D.new()                         # an enemy's body in the way
	wall.collision_layer = 4
	var cs := CollisionShape2D.new()
	cs.shape = CircleShape2D.new()
	(cs.shape as CircleShape2D).radius = 30.0
	wall.add_child(cs)
	wall.position = lofi.global_position + Vector2(120, 0)
	_world.add_child(wall)
	lofi._set_aim(Vector2.RIGHT, true)
	await _frames(2)
	var x := lofi.global_position.x
	Input.action_press("roll")
	await _frames(2)
	Input.action_release("roll")
	await _frames(50)
	_check(lofi.global_position.x < x + 110.0, "an enemy's body stops the roll (only the flash step goes through)")


## Every spot he can walk to from `from`, in steps of `step` px (his body: 22 px round, stopped by walls only).
	# as far as the flash step: the same run, half a second later
	var reach := {}
	for what in ["flash_step", "roll"]:
		var runner := await _setup()
		runner.mouse_enabled = false
		Input.action_press("move_right")
		await _frames(40)
		var start := runner.global_position.x
		Input.action_press(what)
		await _frames(2)
		Input.action_release(what)
		await _frames(31)
		reach[what] = runner.global_position.x - start
		Input.action_release("move_right")
	_check(absf(reach["roll"] / reach["flash_step"] - 1.0) < 0.06, "running on, a roll takes him as far as a flash step (%d and %d px in 0.55 s)" % [reach["roll"], reach["flash_step"]])


func _flood(space: PhysicsDirectSpaceState2D, from: Vector2, step: float) -> Dictionary:
	var body := CircleShape2D.new()
	body.radius = 14.0
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = body
	q.collision_mask = 1
	var first := from.snapped(Vector2(step, step))
	var seen := {first: true}
	var todo: Array[Vector2] = [first]
	while not todo.is_empty() and seen.size() < 40000:
		var p: Vector2 = todo.pop_back()
		for d: Vector2 in [Vector2(step, 0), Vector2(-step, 0), Vector2(0, step), Vector2(0, -step)]:
			var n := p + d
			if seen.has(n):
				continue
			q.transform = Transform2D(0.0, p)
			q.motion = d
			if space.cast_motion(q)[0] < 1.0:
				continue
			seen[n] = true
			todo.append(n)
	return seen


## Ullr's club yeti: a clear warning before every blow, one attacker at a time,
## his blow hurts, hitting him in the wind-up breaks it off, and he can be beaten.
func _test_yeti() -> void:
	print("Club yeti")
	_release_all()
	Engine.time_scale = 1.0
	if _world:
		_world.queue_free()
		await process_frame
	seed(5)
	_world = Node2D.new()
	root.add_child(_world)
	var lofi: Lofi = load("res://scenes/player/Lofi.tscn").instantiate()
	_world.add_child(lofi)
	lofi.mouse_enabled = false
	var mobs: Array[YetiMob] = []
	for k in 2:
		var y := YetiMob.new()
		y.position = Vector2(420 - 840 * k, 60)
		y.target = lofi
		_world.add_child(y)
		mobs.append(y)
	var hits := 0
	var most := 0
	var shortest := INF
	var began := {}
	var moves := {}
	for i in 1500:
		await physics_frame
		var busy := 0
		var active: YetiMob = null
		for y in mobs:
			if y.state == YetiMob.S.SWING or y.state == YetiMob.S.SMASH:
				busy += 1
				active = y
				if not began.has(y):
					began[y] = i
					moves[y.state] = true
			else:
				began.erase(y)
		most = maxi(most, busy)
		if lofi.hp < lofi.max_hp:
			hits += 1
			if active:
				shortest = minf(shortest, (i - int(began[active])) / 60.0)
			lofi.hp = lofi.max_hp
			Engine.time_scale = 1.0
	_check(hits >= 2 and shortest >= 0.4, "his blows land on a Lofi who stands still, %.2f s after they begin at the soonest (%d hits)" % [shortest, hits])
	_check(moves.has(YetiMob.S.SWING), "he swings his tusks" + (" and leaps" if moves.has(YetiMob.S.SMASH) else ""))
	_check(most <= 2, "two of them hunt together (most at once: %d)" % most)
	var y := mobs[0]
	mobs[1].queue_free()
	var stride := float(y.view.about("run")["stride_mps"]) * BeastView.PX_PER_M
	_check(y.run_speed > lofi.tuning.run_speed and y.run_speed < lofi.tuning.run_speed * lofi.tuning.sprint_speed_scale and y.run_speed / stride > 0.9 and y.run_speed / stride < 1.6,
		"he is faster than a running Lofi, slower than his sprint, and his run is not in slow motion (%.2f of its own pace)" % (y.run_speed / stride))
	y.global_position = lofi.global_position + Vector2(-300, 0)
	y._go(YetiMob.S.STALK)
	y._plan = YetiMob.S.SWING                                 # (a leap he has begun as Lofi sets off would only land behind him)
	y._cool = 0.0
	Input.action_press("move_right")
	var near := INF
	for i in 330:
		await physics_frame
		near = minf(near, YetiMob._floor(y.global_position - lofi.global_position).length())
	Input.action_release("move_right")
	_check(near < 230.0, "a Lofi who runs away from him gets caught up (as close as %d px)" % near)
	lofi.hp = lofi.max_hp
	await _frames(30)
	y._go(YetiMob.S.STALK)
	y.global_position = lofi.global_position + Vector2(130, 0)
	y._plan = YetiMob.S.SWING
	y._cool = 0.0
	y._staggers = 0
	for i in 240:
		await physics_frame
		if y.state == YetiMob.S.SWING:
			break
	await _frames(6)
	y.take_hit(1, lofi.global_position, Vector2.RIGHT)
	_check(y.state == YetiMob.S.STAGGER, "a hit while he winds up breaks his swing off")
	var died := [false]
	y.died.connect(func(_m: YetiMob, _s: bool) -> void: died[0] = true)
	for k in 20:
		y.take_hit(1, lofi.global_position, Vector2.RIGHT)
	_check(died[0] and y.state == YetiMob.S.DEAD and not y.is_in_group("enemies"), "and he can be beaten")


## Ullr's yetis hunt together: they close a ring round him, two of them at the most
## strike at once, and when two do they come from different sides; careful ones come one at a time.
func _test_yeti_pack() -> void:
	print("The yetis hunt as a pack")
	var lofi := await _bare_ground(11)
	var mobs: Array[YetiMob] = []
	for k in 3:
		var y := YetiMob.new()
		y.position = Vector2(700, -60 + 60 * k)
		y.target = lofi
		_world.add_child(y)
		mobs.append(y)
	var closed := -1
	var most := 0
	var pairs := 0
	var apart := 0
	var blows := {}
	var was := {}
	for i in 2700:
		await physics_frame
		var at_it: Array = []
		var angles: Array = []
		for y in mobs:
			angles.append(fposmod(YetiMob._floor(y.global_position - lofi.global_position).angle(), TAU))
			if y.state == YetiMob.S.SWING or y.state == YetiMob.S.SMASH:
				at_it.append(y)
				if not was.get(y, false):
					blows[y] = int(blows.get(y, 0)) + 1
					if at_it.size() == 2:
						pairs += 1
						var a := YetiMob._floor(at_it[0].global_position - lofi.global_position).angle_to(YetiMob._floor(at_it[1].global_position - lofi.global_position))
						apart += 1 if absf(a) > PI * 0.4 else 0
			was[y] = y in at_it
		angles.sort()
		var gap: float = TAU - angles[-1] + angles[0]
		for k in 2:
			gap = maxf(gap, angles[k + 1] - angles[k])
		if closed < 0 and gap < PI:
			closed = i
		most = maxi(most, at_it.size())
		lofi.hp = lofi.max_hp
		Engine.time_scale = 1.0
	_check(closed >= 0 and closed < 300, "three of them close a ring round him within five seconds (%.1f s)" % (closed / 60.0))
	_check(most == 2, "never more than two strike at once (%d)" % most)
	_check(pairs >= 2 and apart * 10 >= pairs * 7, "and when two do, they come from different sides (%d of %d)" % [apart, pairs])
	_check(blows.size() == 3, "all three of them get their turn: %s blows" % [blows.values()])
	for y in mobs:
		y.nerve = 0.7
		y._go(YetiMob.S.STALK)
	most = 0
	for i in 1500:
		await physics_frame
		most = maxi(most, mobs.filter(func(y: YetiMob) -> bool: return y.state == YetiMob.S.SWING or y.state == YetiMob.S.SMASH).size())
		lofi.hp = lofi.max_hp
	_check(most == 1, "careful ones come one at a time")
	mobs[0].queue_free()                                     # and nothing breaks when one is suddenly gone
	mobs[1].take_hit(99, lofi.global_position, Vector2.RIGHT)
	var alone := false
	for i in 600:
		await physics_frame
		lofi.hp = lofi.max_hp
		alone = alone or mobs[2].state == YetiMob.S.SWING or mobs[2].state == YetiMob.S.SMASH
	_check(alone, "the last one goes on alone")


## The spear and shield yeti.
func _test_shield_yeti() -> void:
	print("The shield yeti")
	if not FileAccess.file_exists("res://art/characters/yeti_shield/yeti_shield.json"):
		print("  (not drawn yet)")
		return
	var lofi := await _bare_ground(4)
	var y: YetiMob = load("res://scripts/enemies/yeti_shield.gd").new()
	y.position = Vector2(620, 40)
	y.target = lofi
	_world.add_child(y)
	var hits := 0
	var steps := 0
	var hopping := false
	var blows := {}
	var warned := INF
	var began := 0
	for i in 1500:
		await physics_frame
		if y.get("_hop") >= 0.0 and not hopping:
			steps += 1
		hopping = y.get("_hop") >= 0.0
		if y.state == YetiMob.S.SWING and y._t < 0.02:
			began = i
			blows[y.get("_move")] = true
		if lofi.hp < lofi.max_hp:
			hits += 1
			warned = minf(warned, (i - began) / 60.0)
			lofi.hp = lofi.max_hp
			Engine.time_scale = 1.0
	_check(hits >= 4 and warned > 0.35, "his spear and his shield find a Lofi who stands still (%d hits), %.2f s after he coils at the soonest" % [hits, warned])
	_check(steps >= 3 and blows.has("shield_thrust"), "he flash steps to his place (%d times) and strikes from behind the shield: %s" % [steps, blows.keys()])
	y.set_physics_process(false)
	y._hop = -1.0
	y.collision_mask = 1 | 4
	var hp := y.hp
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		y.take_hit(2, y.global_position - way * 60.0, way)
	_check(y.hp == hp and not y.get("broken") and y.guards(), "behind his shield no blow hurts him, from no side")
	y.set_physics_process(true)
	y.hold(1.0)
	y.take_hit(5, lofi.global_position, Vector2.RIGHT)
	_check(y.hp == hp and y.get("broken") and y.state == YetiMob.S.HELD, "in the vines too the blows go into the shield, until it bursts")
	await _frames(70)
	y.queue_free()
	y = load("res://scripts/enemies/yeti_shield.gd").new()
	y.position = lofi.global_position + Vector2(130, 0)
	y.target = lofi
	_world.add_child(y)
	await _frames(40)
	y._hop = -1.0
	y.collision_mask = 1 | 4
	hp = y.hp
	y.take_hit(9, lofi.global_position, Vector2.RIGHT)
	_check(y.get("broken") and y.hp == hp and y.state == YetiMob.S.STAGGER and not y.guards(), "nine blows and it flies apart; he stands stunned, still whole himself")
	await _frames(60)
	_check(y.state == YetiMob.S.STAGGER, "long enough to hit him")
	y.take_hit(1, lofi.global_position, Vector2.RIGHT)
	_check(y.hp == hp - 1, "now he can be hurt")
	blows = {}
	for i in 900:
		await physics_frame
		if y.state == YetiMob.S.SWING:
			blows[y.get("_move")] = true
		lofi.hp = lofi.max_hp
	_check(blows.size() > 0 and blows.keys().all(func(m: String) -> bool: return m in ["thrust", "jabs"]) and not y.view.move.begins_with("shield"), "from then on he fights with the spear alone: %s" % [blows.keys()])
	y._hop = -1.0
	y.collision_mask = 1 | 4
	y.take_hit(99, lofi.global_position, Vector2.RIGHT)
	_check(y.state == YetiMob.S.DEAD and not y.is_in_group("enemies"), "and he can be beaten")
	await _frames(30)


## The dagger yeti, Ullr's assassin.
func _test_dagger_yeti() -> void:
	print("The dagger yeti")
	if not FileAccess.file_exists("res://art/characters/yeti_dagger/yeti_dagger.json"):
		print("  (not drawn yet)")
		return
	var lofi := await _bare_ground(6)
	var portals := func() -> Array: return _world.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Portal") or n.name.begins_with("@Node2D") and n.has_method("flare"))
	var y: YetiMob = load("res://scripts/enemies/yeti_dagger.gd").new()
	y.position = Vector2(620, 40)
	y.target = lofi
	_world.add_child(y)
	var behind := 0
	var dives := 0
	var soonest := INF
	var seen := -1
	var hits := {}
	var was_out := false
	var steps := 0
	var hopping := false
	var facing := YetiMob._floor(Vector2.from_angle(Lofi.SECTORS.find(lofi.facing) * PI / 4.0)).normalized()
	for i in 2400:
		await physics_frame
		var out: bool = y.get("_out")
		if out and not was_out:
			dives += 1
			seen = i
			behind += 1 if YetiMob._floor(y.global_position - lofi.global_position).normalized().dot(facing) < -0.7 and not y.view.visible and portals.call().size() >= 1 else 0
		if was_out and not out:
			soonest = minf(soonest, (i - seen) / 60.0)
		was_out = out
		steps += 1 if y.get("_hop") >= 0.0 and not hopping else 0
		hopping = y.get("_hop") >= 0.0
		if lofi.hp < lofi.max_hp:
			hits[y.get("_move")] = int(hits.get(y.get("_move"), 0)) + 1
			lofi.hp = lofi.max_hp
			Engine.time_scale = 1.0
	_check(dives >= 3 and behind == dives, "he goes into a portal and another one opens behind Lofi's back (%d of %d)" % [behind, dives])
	_check(soonest >= 0.5, "it stands there for at least %.2f s before he comes out" % soonest)
	_check(hits.has("cut") and hits.has("pounce"), "a Lofi who does nothing gets cut and stabbed: %s" % [hits])
	_check(steps >= 4, "he flash steps in and away (%d times)" % steps)
	# step aside when the portal opens
	for i in 240:                                            # (he may be in the middle of another one)
		if y.get("_gone") < 0.0 and y.state == YetiMob.S.STALK:
			break
		await physics_frame
	lofi.hp = lofi.max_hp
	y._go(YetiMob.S.STALK)
	y._cool = 0.0
	y._plan = YetiMob.S.SMASH
	y.set("_portal_cool", 0.0)
	y.global_position = lofi.global_position + Vector2(330, 0)
	for i in 400:
		await physics_frame
		if y.get("_out"):
			break
	_check(y.get("_out") and not y.hurtbox.monitorable, "while he is in between nothing can hit him")
	await _frames(12)
	var door := YetiMob._floor(y.global_position - lofi.global_position)
	var aside := "move_up" if absf(door.x) > absf(door.y) else "move_right"      # (it opens behind his back, whichever way he looks: aside, not into it)
	Input.action_press(aside)
	lofi.cure()                                              # (of his poison)
	lofi.hp = lofi.max_hp
	var hurt := false
	for i in 90:
		await physics_frame
		hurt = hurt or lofi.hp < lofi.max_hp
		if y.state == YetiMob.S.STALK and y.get("_gone") < 0.0:
			break
	Input.action_release(aside)
	_check(not hurt and y.view.visible, "run aside when it opens and he stabs the snow")
	# caught in the middle of a dive, and gone while the portal is open
	y._go(YetiMob.S.STALK)
	y.set("_hop", -1.0)
	y.call("_dive", Vector2.RIGHT)
	await _frames(3)
	y.hold(0.5)
	_check(y.state == YetiMob.S.HELD and y.view.visible and y.get("_gone") < 0.0 and y.collision_mask == 5, "vines catch him on his way in")
	await _frames(40)
	y._go(YetiMob.S.STALK)
	y.call("_dive", Vector2.RIGHT)
	for i in 60:
		await physics_frame
		if y.get("_out"):
			break
	y.queue_free()
	await _frames(40)
	_check(portals.call().is_empty(), "taken away in between, he leaves no portal behind")
	y = load("res://scripts/enemies/yeti_dagger.gd").new()
	y.position = Vector2(200, 0)
	_world.add_child(y)
	await _frames(40)
	y.take_hit(99, lofi.global_position, Vector2.RIGHT)
	_check(y.state == YetiMob.S.DEAD, "and he can be beaten")
	await _frames(20)


## Both of them keep a place in the story like everyone else (Encounter): {"kind": "shield"} and {"kind": "dagger"}.
func _test_new_yetis_on_the_road() -> void:
	print("Shield and dagger yeti on the road")
	if not LateArt.PACKS.has("yeti_shield") or not LateArt.has("yeti_shield") or not LateArt.has("yeti_dagger"):
		print("  (not in the game yet)")
		return
	var lofi := await _on_road(Vector2(5500, 1650))
	var story := _story()
	for e in story.encounters:
		e.set_physics_process(false)
	lofi.invincible = true
	var en := Encounter.new()
	en.who = [{"kind": "shield", "at": Vector2(6150, 1500), "coat": -1}, {"kind": "dagger", "at": Vector2(6250, 1420), "coat": -1}]
	en.position = Vector2(6200, 1460)
	en.place_level = 5
	en.wake = 300.0
	en.pack = "yeti"
	en.setup(lofi.get_parent(), lofi)
	en.fell.connect(story._on_fell.bind(en))
	story.add_child(en)
	story.encounters.append(en)
	await _frames(40)
	_check(en.living.size() == 2 and en.living[0].who == "yeti_shield" and en.living[1].who == "yeti_dagger" and not en.awake, "they stand at their place")
	if en.living.size() < 2:
		return
	var guard: YetiMob = en.living[0]
	var blade: YetiMob = en.living[1]
	_check(guard.get("shield") == Growth.foe_health("shield", 9, 5) and guard.get("shield") > 9 and blade.max_hp > 5 and blade.get("stab_damage") > 14, "stronger, like everyone at that level (shield %d, stab %d)" % [guard.get("shield"), blade.get("stab_damage")])
	_check(blade.max_hp * 3 < guard.max_hp + int(guard.get("shield")), "of the same level the assassin is by far the frailer one (%d against %d and %d)" % [blade.max_hp, guard.get("shield"), guard.max_hp])
	guard.take_hit(1, lofi.global_position, Vector2.RIGHT)
	await _frames(3)
	_check(en.awake and guard.target == lofi and blade.target == lofi and guard.hp == guard.max_hp, "a blow on the shield wakes them, though it doesn't hurt him")
	await _frames(200)
	var learned := Growth.learned
	for i in 200:                                             # (in the middle of his flash step nothing touches him)
		if guard.get("_hop") < 0.0:
			break
		await physics_frame
	guard._go(YetiMob.S.STALK)
	guard.take_hit(99, lofi.global_position, Vector2.RIGHT)
	guard.take_hit(99, lofi.global_position, Vector2.RIGHT)
	for i in 200:                                             # (between two portals nothing can hit him)
		if blade.get("_gone") < 0.0 and blade.get("_hop") < 0.0:
			break
		await physics_frame
	blade.take_hit(99, lofi.global_position, Vector2.RIGHT)
	await _frames(10)
	_check(en.cleared() and Growth.learned - learned == Growth.worth("shield", 5) + Growth.worth("dagger", 5) and Growth.worth("dagger", 5) > Growth.WORTH["dagger"], "beaten, they are worth %d points" % (Growth.learned - learned))
	await _frames(240)
	var kept := en.bodies()
	en.reset()
	en.beaten = {0: true, 1: true}
	en.lay(JSON.parse_string(JSON.stringify(kept)))
	_check(en.fallen.size() == 2 and en.fallen[0].who == "yeti_shield" and en.fallen[1].who == "yeti_dagger", "and in a saved game they lie where they fell")
	await _frames(5)


## The human hunters: a band circles Lofi, clubs up close, spears from further off that one
## can see coming; two strikes and one is down, off his feet and without his weapon.
func _test_hunters() -> void:
	print("The human hunters")
	if not FileAccess.file_exists("res://art/characters/hunter_club/hunter_club.json"):
		print("  (not drawn yet)")
		return
	var lofi := await _bare_ground(8)
	var band: Array[YetiMob] = []
	for k in 3:
		var h := Encounter.enemy(["clubber", "spearman", "clubber"][k], 4) as YetiMob
		h.position = Vector2(760, -80 + 80 * k)
		h.target = lofi
		_world.add_child(h)
		band.append(h)
	_check(band[0].damage > 10 and Growth.WORTH["clubber"] == Growth.WORTH["spearman"] and not YetiMob.FOLLOWERS.has("clubber") and Encounter.PACKS["spearman"] == "hunters", "both kinds are known everywhere, and don't count as Ullr's followers")
	var spears := func() -> Array: return _world.get_children().filter(func(n: Node) -> bool: return n.get_script() == load("res://scripts/enemies/thrown_weapon.gd"))
	var hits := {}
	var warned := INF
	var began := {}
	var most := 0
	var thrown := 0
	var last := 0
	var near := INF
	var close_for := 0
	var circled := 0
	var turned := 0.0
	var was_at := YetiMob._floor(band[0].global_position - lofi.global_position).angle()
	for i in 2700:
		await physics_frame
		var busy := 0
		for h in band:
			if h.state in [YetiMob.S.SWING, YetiMob.S.SMASH]:
				busy += 1
				if h._t < 0.02:
					began[h] = i
			circled += 1 if h.view.move == "circle" else 0
		most = maxi(most, busy)
		var now := YetiMob._floor(band[0].global_position - lofi.global_position).angle()
		turned += angle_difference(was_at, now)
		was_at = now
		var d := YetiMob._floor(band[1].global_position - lofi.global_position).length()
		near = minf(near, d) if i > 300 else near
		close_for += 1 if d < 300.0 else 0
		var n: int = spears.call().size()
		thrown += 1 if n > last else 0
		last = n
		if lofi.hp < lofi.max_hp:
			var by := "spear" if spears.call().any(func(s: Node2D) -> bool: return s.get("_damage") > 0 and s.global_position.distance_to(lofi.global_position) < 260.0) and band[1].get("_move") == "throw_spear" else "blow"
			hits[by] = int(hits.get(by, 0)) + 1
			for h in band:
				if h.state == YetiMob.S.SWING and h.get("_struck"):
					warned = minf(warned, (i - int(began.get(h, i))) / 60.0)
			lofi.hp = lofi.max_hp
			Engine.time_scale = 1.0
	_check(int(hits.get("blow", 0)) >= 4 and int(hits.get("spear", 0)) >= 2 and warned >= 0.4, "a Lofi who stands still is clubbed and hit by spears (%s), a blow comes %.2f s after it begins at the soonest" % [hits, warned])
	_check(most <= 2 and circled > 1500 and absf(turned) > TAU, "two at most come at a time, the others circle him (%.1f times round)" % (absf(turned) / TAU))
	_check(thrown >= 4 and close_for < 900, "the one with the spears keeps away and throws (%d spears, %d%% of the time close to him)" % [thrown, close_for * 100 / 2700])
	for h in band:
		h.queue_free()
	await _frames(400)
	_check(spears.call().is_empty(), "the thrown spears don't stay for ever")
	# a throw: stand there, or step aside
	for aside in [false, true]:
		var sp := Encounter.enemy("spearman", 4) as YetiMob
		sp.position = lofi.global_position + Vector2(-520, 0)
		sp.target = lofi
		_world.add_child(sp)
		await _frames(30)
		sp.global_position = lofi.global_position + Vector2(-520, 0)
		sp._go(YetiMob.S.STALK)
		sp._face = Vector2.RIGHT
		lofi.hp = lofi.max_hp
		sp.call("_begin", "throw_spear", Vector2(520, 0))
		var out := false
		for i in 110:
			await physics_frame
			sp._cool = 9.0
			if not out and not spears.call().is_empty():
				out = true
				if aside:
					Input.action_press("move_up")
		Input.action_release("move_up")
		_check(out and (lofi.hp == lofi.max_hp) == aside, "a spear flies at him: %s" % ("a few steps aside once it is in the air, and it goes past" if aside else "whoever stands there is hit (%d of %d)" % [lofi.hp, lofi.max_hp]))
		sp.queue_free()
		lofi.hp = lofi.max_hp
		await _frames(40)
	# back out of the way, and down
	var c := Encounter.enemy("clubber", 4) as YetiMob
	c.position = lofi.global_position + Vector2(170, 0)
	c.target = lofi
	_world.add_child(c)
	await _frames(40)
	c._cool = 99.0
	c._go(YetiMob.S.STALK)
	c.global_position = lofi.global_position + Vector2(170, 0)
	c.set("wary", 9.0)
	c.set("_spring_cool", 0.0)
	c.set("_saw", false)
	lofi._set_aim(Vector2.LEFT, true)
	Input.action_press("move_left")                   # (with the stick let go the blow would be meant for him)
	await _press_for("attack", 2)
	Input.action_release("move_left")
	await _frames(45)
	var back := YetiMob._floor(c.global_position - lofi.global_position).length()
	_check(back > 300.0 and c.hp == c.max_hp, "Lofi strikes, and he springs back (%d px away)" % back)
	c.hold(0.6)
	_check(c.state == YetiMob.S.HELD, "vines hold him")
	await _frames(60)
	c._go(YetiMob.S.STALK)
	c._cool = 99.0
	c.set("_spring", -1.0)
	c.stays = true
	c.take_hit(1, lofi.global_position, Vector2.RIGHT)
	_check(c.state == YetiMob.S.STAGGER and c.max_hp in range(5, 12), "a hit throws him off his balance; he can take %d" % c.max_hp)
	await _frames(50)
	var stood := c.global_position
	c.take_hit(99, lofi.global_position, Vector2.RIGHT)
	await _frames(100)
	var flew := YetiMob._floor(c.global_position - stood).length()
	_check(c.state == YetiMob.S.DEAD and not c.is_in_group("enemies") and flew > 250.0 and c.global_position.x > stood.x, "beaten, he is knocked off his feet, away from Lofi (%.1f m)" % (flew / BeastView.PX_PER_M))
	var clubs := func() -> int: return spears.call().filter(func(s: Node) -> bool: return s.get("_what") == "club").size()
	_check(clubs.call() == 1, "and what he held lies in the snow")
	await _frames(200)
	_check(is_instance_valid(c) and not c.is_physics_processing(), "in the story he lies there until Lofi rests")
	c.queue_free()
	await _frames(5)
	_check(clubs.call() == 0, "and with him goes his club")


## The animals of the open land.
## They are tested without drawings too, by the lengths Astra was asked for.
func _test_wildlife() -> void:
	print("The animals of the open land")
	const WILD := preload("res://scripts/world/wildlife.gd")
	const ELK := preload("res://scripts/enemies/elk.gd")
	var lofi := await _bare_ground(5)
	var w = WILD.new()
	w.blind = true
	w.setup(_world, lofi, {"elks": [{"at": [[330, 0], [720, -190], [700, 210]], "level": 4, "roam": 150}]})
	root.add_child(w)
	await _frames(40)
	var elks: Array = (w.herds[0]["here"] as Dictionary).values()
	var y := Encounter.enemy("yeti", 4) as YetiMob
	_check(elks.size() == 3 and elks[0].max_hp >= y.max_hp * 2 and elks[0].charge_speed > lofi.tuning.sprint_speed if "sprint_speed" in lofi.tuning else elks[0].max_hp >= y.max_hp * 2, "three elks stand there, each takes %d (a yeti of that place %d) and runs faster than he sprints" % [elks[0].max_hp, y.max_hp])
	y.free()
	Input.action_press("move_right")            # right past the first one
	Input.action_press("move_up")
	await _frames(25)
	Input.action_release("move_up")
	await _frames(120)
	_release_all()
	_check(lofi.hp == lofi.max_hp and get_nodes_in_group("enemies").is_empty() and not w.angry(), "he walks past them and nobody minds (he is at %s)" % lofi.global_position.round())
	lofi.global_position = Vector2.ZERO
	await _frames(500)
	_check(lofi.hp == lofi.max_hp and elks.all(func(e: Node2D) -> bool: return e.global_position.distance_to(e.home) < 330.0), "they graze round their place")
	# he strikes one
	var e: CharacterBody2D = elks[0]
	e.global_position = Vector2(300, 0)
	e._go(ELK.S.GRAZE)
	elks[1].global_position = Vector2(700, -190)
	elks[1]._go(ELK.S.GRAZE)
	var stood: Vector2 = elks[1].global_position
	e.take_hit(1, lofi.global_position, Vector2.RIGHT)
	elks[2].take_hit(1, lofi.global_position, Vector2.RIGHT)
	_check(e.angry() and e.state == ELK.S.WARN and e.is_in_group("enemies") and elks[2].state == ELK.S.FLEE and get_nodes_in_group("enemies").size() == 1, "he strikes one: it turns on him, and only that one (the next one he strikes runs)")
	await _frames(60)
	_check(lofi.hp == lofi.max_hp and e.state == ELK.S.WARN, "it warns him for a good second")
	var first := 60
	var hits := 0
	var charges := 0
	var was := -1
	var fastest := 0.0
	for i in 1500:
		await physics_frame
		if e.state == ELK.S.CHARGE and was != ELK.S.CHARGE:
			charges += 1
		was = e.state
		fastest = maxf(fastest, YetiMob._floor(e.velocity).length())
		if lofi.hp < lofi.max_hp:
			hits += 1
			first = i + 60 if hits == 1 else first
			lofi.hp = lofi.max_hp
			Engine.time_scale = 1.0
	_check(hits >= 3 and charges >= 3 and first > 66, "a Lofi who stands still is caught %d times in 25 s (%d runs), the first time %.1f s after his blow" % [hits, charges, first / 60.0])
	_check(fastest > 700.0, "it runs at %d (he sprints at 611)" % fastest)
	var off: float = YetiMob._floor(elks[1].global_position - lofi.global_position).length()
	_check(elks[1].global_position.distance_to(stood) > 200.0 and off > 600.0 and not elks[1].angry(), "the others have run away and keep away from him (%d px)" % off)
	# out of its way in time
	lofi.hp = lofi.max_hp
	hits = 0
	charges = 0
	was = -1
	for i in 1500:
		await physics_frame
		var to: Vector2 = YetiMob._floor(lofi.global_position - e.global_position)
		if e.state == ELK.S.CHARGE and was != ELK.S.CHARGE:
			charges += 1
		was = e.state
		if e.state in [ELK.S.CHARGE, ELK.S.GORE] and to.length() < 760.0 and to.dot(e._dir) > 0.0:
			var side: Vector2 = e._dir.orthogonal() * (-1.0 if e._dir.cross(to) >= 0.0 else 1.0)
			for a: Array in [["move_right", side.x], ["move_left", -side.x], ["move_down", side.y], ["move_up", -side.y]]:
				if a[1] > 0.35:
					Input.action_press(a[0])
			if e.state == ELK.S.GORE and e._clip > 0.1 and lofi._can_flash_step():
				Input.action_press("flash_step")
		else:
			_release_all()
		if lofi.hp < lofi.max_hp:
			hits += 1
			lofi.hp = lofi.max_hp
			Engine.time_scale = 1.0
	_release_all()
	_check(charges >= 3 and hits <= charges / 3.0, "whoever steps out of its way in time is not hit (%d of %d runs)" % [hits, charges])
	# vines, a slam, and far away
	e._go(ELK.S.OPEN)
	e._for = 5.0
	e.global_position = lofi.global_position + YetiMob._screen(YetiMob._floor(lofi.aim).normalized()) * 230.0
	e.velocity = Vector2.ZERO
	var had: int = e.hp
	Growth.level = 12
	Vines.burst(lofi)
	await _frames(20)
	_check(e.has_node("Thorns") and e.state != ELK.S.FLINCH and e.angry(), "his vines are not strong enough to hold it")
	lofi.invincible = true
	await _frames(390)
	Growth.reset()
	_check(e.hp < had and e.hp > 0, "but their thorns hurt it (%d of %d)" % [had - e.hp, e.max_hp])
	e._go(ELK.S.OPEN)
	e._for = 5.0
	e._steady = 0.0
	e.take_hit(3, lofi.global_position, Vector2.RIGHT)
	_check(e.state == ELK.S.FLINCH, "a slam throws it off")
	lofi.invincible = false
	e.global_position = e.home + Vector2(120, 0)
	lofi.global_position = e.home + Vector2(1950, 0)
	await _frames(130)
	_check(not e.angry() and not e.is_in_group("enemies"), "he is far away: it lets him be")
	await _frames(500)
	_check(e.state in [ELK.S.GRAZE, ELK.S.WALK] and e.hp == e.max_hp, "and grazes again, and is whole")
	# beaten
	lofi.global_position = e.global_position + Vector2(-260, 0)
	var mork := Growth.learned
	e.take_hit(99, lofi.global_position, Vector2.RIGHT)
	await _frames(150)
	_check(is_instance_valid(e) and e.state == ELK.S.DEAD and not e.is_physics_processing() and not e.is_in_group("enemies") and Growth.learned == mork + Growth.worth("elk", 4), "beaten, it lies there, and he gets %d mork" % Growth.worth("elk", 4))
	w.again()
	await _frames(20)
	elks = (w.herds[0]["here"] as Dictionary).values()
	_check(not is_instance_valid(e) and elks.size() == 3 and elks.all(func(o: Node2D) -> bool: return o.hp == o.max_hp and not o.angry()), "after his rest all three are back")
	w.queue_free()
	Story.hunting = true
	var none: bool = WILD.put_into(Story.new()) == null
	Story.hunting = false
	_check(none and WILD.put_into(null) == null, "in the hunt there are none")


## ... and where they live.
func _test_animals_at_home() -> void:
	print("The animals at home")
	const WILD := preload("res://scripts/world/wildlife.gd")
	const ELK := preload("res://scripts/enemies/elk.gd")
	seed(7)
	WILD.foxes_in = true
	var lofi := await _on_road(Vector2(15100, -3900))
	var land := _world.get_child(0).get_node("OpenLand") as Outland
	var story := _story()
	var w = story.get_node_or_null("Wildlife")
	if w == null:
		w = WILD.put_into(story)
	w._next = 9999.0
	_check(w.herds.is_empty() and not w.dens.is_empty() and get_nodes_in_group("wildlife").size() == 1, "foxes and ravens, but no elks: those wait for the frozen level")
	await _frames(40)
	if not LateArt.has("fox"):
		_check(w.dens.all(func(f: Dictionary) -> bool: return f["fox"] == null), "none of them comes before it is drawn")
	w.herds.append({"at": [Vector2(15760, -3840), Vector2(15780, -4170), Vector2(16160, -4400)], "level": 8, "roam": 220.0, "here": {}, "fallen": {}})      # (only here: how they do on real ground)
	w.blind = true
	for h: Dictionary in w.herds:                # (nothing is drawn yet, but here they know the ground)
		h["here"] = {}
	await _frames(20)
	var elks: Array = (w.herds[0]["here"] as Dictionary).values()
	for e: Node2D in elks:
		e.netted = true
	var spots: Array = w.herds[0]["at"] + w.dens.map(func(f: Dictionary) -> Vector2: return f["at"])
	var lonely: bool = spots.all(func(p: Vector2) -> bool: return _on_floor(p) and Ways.free_near(p).distance_to(p) < 80.0)
	var apart: float = w.herds[0]["at"].map(func(p: Vector2) -> float: return story.encounters.map(func(c: Encounter) -> float: return c.global_position.distance_to(p)).min()).min()
	var fires: float = w.herds[0]["at"].map(func(p: Vector2) -> float: return story.fires.values().map(func(f: SaveFire) -> float: return f.global_position.distance_to(p)).min()).min()
	_check(elks.size() == 3 and lonely and apart > 780.0 and fires > 1300.0, "the elks and the foxes live on open ground, %d px from the nearest enemies and %d from a fire" % [apart, fires])
	for c in story.encounters:
		c.set_physics_process(false)
	lofi.global_position = Vector2(15560, -3860)
	lofi.invincible = true
	var badly := []
	await _frames(300)
	elks[0].take_hit(1, lofi.global_position, Vector2.RIGHT)
	_check(elks[0].angry() and not story.hunted() and story.can_save() and story.encounters.all(func(c: Encounter) -> bool: return not c.awake), "he strikes one: no pack wakes, and it stands in the way of no fire and no save")
	var charges := 0
	var was := -1
	for i in 1500:
		await physics_frame
		if i % 240 == 0:                          # he moves about
			_release_all()
			Input.action_press(["move_left", "move_up", "move_right", "move_down"][(i / 240) % 4])
		if i % 240 == 90:
			_release_all()
		if elks[0].state == ELK.S.CHARGE and was != ELK.S.CHARGE:
			charges += 1
		was = elks[0].state
		for e: Node2D in elks:
			if i % 5 == 0 and not _on_floor(e.global_position):
				badly.append(e.global_position.round())
	_release_all()
	_check(charges >= 3 and badly.is_empty(), "it runs at him %d times in 25 s, and none of them ever leaves the ground (%d times)" % [charges, badly.size()])
	lofi.resting = true
	await _frames(5)
	_check(not w.angry(), "he sits down to rest: it lets him be")
	lofi.resting = false
	# the ravens
	lofi.global_position = Vector2(14600, -1000)
	var r: Node2D = w.send_raven()
	var closest := INF
	for i in 700:
		await physics_frame
		if not is_instance_valid(r):
			break
		closest = minf(closest, absf(r.global_position.x - lofi.global_position.x))
	_check(closest < 200.0 and not is_instance_valid(r), "a raven crosses his sky and is gone")
	var spot := Ways.free_near(lofi.global_position + Vector2(620, 60))
	r = w.send_raven(spot)
	var sat := false
	for i in 900:
		await physics_frame
		if not is_instance_valid(r) or r.state == 2:
			sat = is_instance_valid(r)
			break
	if not sat:
		_check(false, "a raven comes down at %s beside him at %s" % [spot, lofi.global_position])
		return
	_check(r.high == 0.0 and _on_floor(r.global_position), "another one comes down beside him")
	r.sits = 99.0
	await _frames(120)
	lofi.global_position = r.global_position + Vector2(-240, 0)
	await _frames(100)
	_check(r.state != 2 and r.high > 0.8 and r.global_position.distance_to(lofi.global_position) > 300.0, "and flies off as he walks up to it (%.1f m up)" % r.high)


## The foxes round the frozen lake, and what they are worth.
func _test_foxes() -> void:
	print("The foxes")
	const WILD := preload("res://scripts/world/wildlife.gd")
	var shown: bool = WILD.foxes_in
	WILD.foxes_in = false
	await _on_road(Vector2(5120, 1960))
	await _frames(40)
	var quiet = _story().get_node_or_null("Wildlife")
	_check((quiet == null or quiet.dens.is_empty()) and get_nodes_in_group("foxes").is_empty() and not _story().world.find_child("Hunter", true, false).has_node("Spot"), "switched off there is no fox, and the hunter says nothing of them")
	seed(7)
	WILD.foxes_in = true
	var lofi := await _on_road(Vector2(12900, -500))
	var land := _world.get_child(0).get_node("OpenLand") as Outland
	var story := _story()
	var w = story.get_node_or_null("Wildlife")
	if w == null:
		w = WILD.put_into(story)
	w._next = 9999.0
	w.blind = true
	for c in story.encounters:
		c.set_physics_process(false)
	var badly := []
	var ice: PackedVector2Array = PackedVector2Array(JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/lake.json"))["ice"].map(func(q: Array) -> Vector2: return Vector2(q[0], q[1])))
	# (asked twice, a hair apart: on a line with a corner of the lake the question alone can be answered wrongly)
	var wet := func(p: Vector2) -> bool: return [p, p + Vector2(0.37, 0.61)].all(func(q: Vector2) -> bool: return not _on_floor(q) or Geometry2D.is_point_in_polygon(q, ice))
	lofi.global_position = Vector2(12900, -500)
	land.look(lofi.global_position, true)
	await _frames(30)
	# fourteen on the whole map, each alone on ground of its own; wherever he goes the one that lives there is there, and never more than two are about him
	var all: Array = w.dens.duplicate()
	var about := func() -> int: return all.filter(func(f: Dictionary) -> bool: return is_instance_valid(f["fox"])).size()
	var tight := []
	for a in all.size():
		if not _on_floor(all[a]["at"]) or wet.call(all[a]["at"]):
			tight.append(all[a]["at"])
		for b in a:
			if (all[a]["at"] as Vector2).distance_to(all[b]["at"]) < 1100.0:
				tight.append([all[a]["at"], all[b]["at"]])
	_check(all.size() == 14 and tight.is_empty(), "fourteen foxes on the map, each with ground of its own (%s)" % [tight])
	var nobody := []
	var most := 0
	for f: Dictionary in all:
		lofi.global_position = Ways.free_near((f["at"] as Vector2) + Vector2(-420, 60))
		call_group("wildlife", "again")
		w._look_t = 0.0
		await _frames(2)
		most = maxi(most, about.call())
		if not is_instance_valid(f["fox"]):
			nobody.append(f["at"])
	_check(nobody.is_empty() and most == 2, "he begins beside any of them: there it is, and never more than two are about (missing %s, most %d)" % [nobody, most])
	nobody = []
	var way := [Vector2(12080, -1280), Vector2(13760, -2320), Vector2(15440, -4000), Vector2(17760, -4160), Vector2(17920, -2400), Vector2(16320, -1680), Vector2(14960, -400), Vector2(18240, 80)]
	lofi.global_position = way[0]
	call_group("wildlife", "again")
	for to: Vector2 in way.slice(1):
		while lofi.global_position.distance_to(to) > 60.0:
			lofi.global_position = lofi.global_position.move_toward(to, 117.0)       # (a quarter of a second at a run)
			w._back = 0.0
			w._look_t = 0.0
			await physics_frame
			most = maxi(most, about.call())
		if not all.any(func(f: Dictionary) -> bool: return f["at"] == to and is_instance_valid(f["fox"])):
			nobody.append(to)
	_check(nobody.is_empty() and most == 2, "and when he runs from one to the next each is there before he sees the place (missing %s)" % [nobody])
	w.dens.assign(all.filter(func(f: Dictionary) -> bool: return f["at"] in [Vector2(13560, 400), Vector2(14700, 1360), Vector2(15820, 960)]))      # from here on the three at the lake
	for f: Dictionary in all:
		w._send_home(f)
	lofi.global_position = Vector2(14500, -200)
	await _frames(20)
	call_group("wildlife", "again")
	w._look_t = 0.0
	await _frames(2)
	var foxes: Array = w.dens.map(func(f: Dictionary) -> Variant: return f["fox"]).filter(func(f: Variant) -> bool: return is_instance_valid(f))
	for f: Node2D in foxes:
		f.netted = true
	var went := 0.0
	var before: Array = foxes.map(func(f: Node2D) -> Vector2: return f.global_position)
	var alone := INF
	for i in 1500:
		await physics_frame
		for k in foxes.size():
			var p: Vector2 = foxes[k].global_position
			went += p.distance_to(before[k])
			before[k] = p
			if i % 5 == 0 and wet.call(p):
				badly.append(p.round())
		alone = minf(alone, YetiMob._floor(foxes[0].global_position - foxes[-1].global_position).length())
	_check(foxes.size() == 2 and went > 1200.0 and alone > 500.0 and badly.is_empty() and foxes.all(func(f: Node2D) -> bool: return f._off(f.global_position) < 700.0), "they roam round the frozen lake (%d px in 25 s), never on the ice (%s) and never nearer to each other than %d px" % [went, badly, alone])
	_check(foxes.all(func(f: Node2D) -> bool: return f.is_in_group("enemies") and f.get("target") == null) and story.can_save(), "his blade finds them, but they are after nobody: no fire and no save waits for them")
	# he goes after one, at a sprint, and strikes when he is near it
	for k in 12:                                 # from where the way to it is free
		lofi.global_position = Ways.free_near(foxes[0].global_position + Vector2.from_angle(TAU * k / 12.0) * Vector2(460, 230))
		if Ground.clear_way(_world.get_world_2d().direct_space_state, lofi.global_position, foxes[0].global_position, 26.0, 2.0):
			break
	var stuck := 0
	lofi.invincible = false
	var mork := Growth.learned
	var fox: Node2D = foxes[0]
	var there := fox.global_position
	var ran := 0.0
	var took := 0
	badly = []
	for i in 1200:
		await physics_frame
		_release_all()
		if fox.hp <= 0:
			break
		took = i
		var to: Vector2 = fox.global_position - lofi.global_position
		stuck = 40 if stuck == 0 and i > 10 and lofi.velocity.length() < 60.0 else maxi(stuck - 1, 0)
		if stuck > 0:                             # a rock: round it
			to = to.orthogonal()
		ran += fox.global_position.distance_to(there) if fox.state == 3 else 0.0
		there = fox.global_position
		Input.action_press("sprint")
		if absf(to.x) > 14.0:
			Input.action_press("move_right" if to.x > 0.0 else "move_left")
		if absf(to.y) > 14.0:
			Input.action_press("move_down" if to.y > 0.0 else "move_up")
		if YetiMob._floor(to).length() < 200.0 and i % 8 < 4:
			Input.action_press("attack")
		if i % 5 == 0 and wet.call(fox.global_position):
			badly.append(fox.global_position.round())
	_release_all()
	_check(fox.hp <= 0 and ran > 250.0 and badly.is_empty(), "he runs after one: it is off (%d px, over firm ground), and a sprint and one blow catch it after %.1f s" % [ran, took / 60.0])
	await _frames(160)
	_check(is_instance_valid(fox) and not fox.is_physics_processing() and not fox.is_in_group("enemies") and not wet.call(fox.global_position), "it lies there")
	_check(Growth.learned == mork + 20 and Growth.WORTH["fox"] > Growth.WORTH["wolf"] and lofi.hp == lofi.max_hp, "it brings him 20 mork, more than a wolf, and it never bit him")
	_check(w.dens.filter(func(f: Dictionary) -> bool: return is_instance_valid(f["fallen"])).size() == 1, "nobody else minds")
	var was_at := lofi.global_position
	lofi.global_position = Vector2(9000, 900)       # far away and back: beaten is beaten
	await _frames(40)
	lofi.global_position = was_at
	await _frames(40)
	_check(w.dens.all(func(f: Dictionary) -> bool: return f["fox"] == null or f["fallen"] == null) and is_instance_valid(fox) and fox.hp <= 0, "going away and coming back doesn't bring it back")
	call_group("wildlife", "again")
	await _frames(40)
	foxes = w.dens.map(func(f: Dictionary) -> Variant: return f["fox"]).filter(func(f: Variant) -> bool: return is_instance_valid(f))
	_check(not is_instance_valid(fox) and w.dens.all(func(f: Dictionary) -> bool: return f["fallen"] == null) and foxes.size() in [1, 2], "after his rest it is back")
	# the vines
	fox = foxes[0]
	lofi.global_position = fox.global_position + Vector2(-60, 0)
	lofi.aim = Vector2.RIGHT
	var v := Vines.burst(lofi)
	await _frames(30)
	_check(fox.hp <= 0 and v.reached.has(fox), "his vines catch one too")
	# one by the pond outside the village, for whoever is only beginning
	w.dens.assign(all)
	var pond: PackedVector2Array = PackedVector2Array(JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/pond.json"))["ice"].map(func(q: Array) -> Vector2: return Vector2(q[0], q[1])))
	lofi.global_position = Vector2(5120, 1960)
	call_group("wildlife", "again")
	(_world.get_child(0).get_node("Road") as Outland).look(lofi.global_position, true) if _world.get_child(0).has_node("Road") else null
	await _frames(30)
	foxes = w.dens.map(func(f: Dictionary) -> Variant: return f["fox"]).filter(func(f: Variant) -> bool: return is_instance_valid(f))
	for f: Node2D in foxes:
		f.netted = true
	badly = []
	went = 0.0
	before = foxes.map(func(f: Node2D) -> Vector2: return f.global_position)
	for i in 600:
		await physics_frame
		for k in foxes.size():
			var p: Vector2 = foxes[k].global_position
			went += p.distance_to(before[k])
			before[k] = p
			if i % 5 == 0 and (not _on_floor(p) or Geometry2D.is_point_in_polygon(p, pond) and Geometry2D.is_point_in_polygon(p + Vector2(0.37, 0.61), pond)):
				badly.append(p.round())
	_check(foxes.size() == 1 and went > 200.0 and badly.is_empty(), "one lives by the pond outside the village (%d px in 10 s), never on its ice (%s)" % [went, badly])
	# the hunter in the village street tells him
	var hunter := story.world.find_child("Hunter", true, false) as Villager
	var spot_ := hunter.get_node_or_null("Spot") as TalkSpot if hunter else null
	var said := DialogueBox.load_lines(spot_.dialogue) if spot_ else []
	_check(said.size() >= 4 and said.any(func(l: Dictionary) -> bool: return "fox" in str(l["text"])), "the hunter in the village street tells him about the foxes (%d lines)" % said.size())
	WILD.foxes_in = shown


## Every fox has a place where it can live: it roams there, stays near it, and never leaves the ground. (24 Dec: those far from the lake drifted towards its shore and then
## stood still, and one that stood right against a rock walked through its edge.)
func _test_fox_places() -> void:
	print("Where the foxes live")
	const FOX := preload("res://scripts/world/fox.gd")
	seed(3)
	var lofi := await _on_road(Vector2(12900, -500))
	var w = _story().get_node_or_null("Wildlife")
	for c in _story().encounters:
		c.set_physics_process(false)
	w.set_physics_process(false)
	lofi.global_position = Vector2(9000, 900)       # nobody near them
	var all := []
	for f: Dictionary in w.dens:
		if is_instance_valid(f["fox"]):
			f["fox"].queue_free()
		var x := FOX.new()
		x.position = f["at"]
		x.home = f["at"]
		x.roam = f["roam"]
		x.netted = true
		for lake in get_nodes_in_group("ice"):
			if lake.get("ice") is PackedVector2Array and not (lake.get("ice") as PackedVector2Array).is_empty():
				x.ice.append(lake.get("ice"))
		w.world.add_child(x)
		all.append({"fox": x, "was": x.position, "late": 0.0, "far": 0.0, "off": 0})
	for i in 2400:
		await physics_frame
		for a: Dictionary in all:
			var p: Vector2 = a["fox"].global_position
			a["late"] += p.distance_to(a["was"]) if i > 1000 else 0.0
			a["was"] = p
			a["far"] = maxf(a["far"], p.distance_to(a["fox"].home) - a["fox"].roam)
			if i % 10 == 0 and not _on_floor(p):
				a["off"] += 1
	var least: float = all.map(func(a: Dictionary) -> float: return a["late"]).min()
	_check(all.size() >= 10 and least > 250.0, "all %d foxes keep roaming round their places (each at least %d px in 23 s)" % [all.size(), least])
	_check(all.all(func(a: Dictionary) -> bool: return a["off"] == 0 and a["far"] < 260.0), "none leaves the ground or its own place")


## Every enemy on two legs is drawn in thirty-two directions when he stands and when he runs, as Lofi is.
func _test_thirty_two_directions() -> void:
	print("Turning")
	const TURNS := {"shield": ["idle", "run", "shield_idle", "shield_run"]}
	for kind: String in YetiMob.KINDS:
		var who: String = YetiMob.KINDS[kind][0]
		var file := "res://art/characters/%s/%s.json" % [who, who]
		if not FileAccess.file_exists(file):
			continue
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
		var missing := []
		for m: String in TURNS.get(kind, ["idle", "run"]):
			for v: String in BeastView.VIEWS:
				for set_: Dictionary in [d["regions"], d["shadows"]["r"], d["shadows"]["l"]]:
					if (set_.get(v, {}) as Dictionary).get(m, []).size() != int(d["anims"][m]["frames"]):
						missing.append([m, v])
		_check(missing.is_empty(), "%s: 32 directions, standing and running, with their shadows (%d missing)" % [who, missing.size()])


## Lofi alone on open ground, in the middle.
func _bare_ground(number: int) -> Lofi:
	_release_all()
	Engine.time_scale = 1.0
	if _world:
		_world.queue_free()
		await process_frame
	seed(number)
	_world = Node2D.new()
	root.add_child(_world)
	var lofi: Lofi = load("res://scenes/player/Lofi.tscn").instantiate()
	_world.add_child(lofi)
	lofi.mouse_enabled = false
	return lofi


## The village yetis: everyone is there, the still ones stay put, the
## walkers keep to the walkable floor, stop and look when Lofi comes close, and the toddler keeps up with the lanky kid.
func _test_villagers() -> void:
	print("Villagers")
	_release_all()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	_world.add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	await _frames(3)
	var who := {}
	for v in get_nodes_in_group("villagers"):
		who[String(v.name)] = v
	who.erase("YetiHunter")                       # he lives out at the camp (_test_hunter)
	_check(who.size() == 8, "seven villagers live here, and the hunter a second time in the training yard (%d)" % who.size())
	if who.size() < 8:
		village.queue_free()
		return
	lofi.global_position = Vector2(1716, 1280)            # out of everyone's way
	var start := {}
	for k in who:
		start[k] = who[k].global_position
	var hunter: Villager = who["Hunter"]
	var lanky: Villager = who["LankyKid"]
	var toddler: Villager = who["Toddler"]
	var walls := village.find_child("Walls", true, false) as StaticBody2D
	var space := lofi.get_world_2d().direct_space_state
	var off_floor := 0
	var apart := 0.0
	var outline: PackedVector2Array = (walls.get_node("WalkOutline") as CollisionPolygon2D).polygon
	var seen := {}
	for i in 60 * 40:                                    # forty seconds of village life
		await physics_frame
		if i % 10 == 0:
			for v in [hunter, lanky, toddler]:
				if not Geometry2D.is_point_in_polygon(v.global_position, outline):
					off_floor += 1
				seen[v.look()[0]] = true
				var q := PhysicsPointQueryParameters2D.new()
				q.position = v.global_position
				q.collision_mask = 1
				if not space.intersect_point(q, 1).is_empty():
					off_floor += 1
			if i > 600:
				apart = maxf(apart, Villager._floor(toddler.global_position - lanky.global_position).length())
	var still := 0.0
	for k in ["Elder", "Mother", "SleepyChild", "RoundOne", "Trainer"]:
		still = maxf(still, (who[k] as Node2D).global_position.distance_to(start[k]))
	_check(still == 0.0, "the elder, the mother, her child, the round one and the hunter in the yard stay where they are")
	var trainer: Villager = who["Trainer"]
	_check(trainer.who == hunter.who and Geometry2D.is_point_in_polygon(trainer.global_position, outline), "the yard's hunter is the street's, on open ground")
	_check(trainer.look() == ["se", true], "alone he faces the ring (%s)" % str(trainer.look()))
	lofi.global_position = trainer.global_position + Vector2(200, 0)
	await _frames(3)
	_check(trainer.look() == ["e", false], "and he turns to Lofi (%s)" % str(trainer.look()))
	lofi.global_position = Vector2(1716, 1280)
	_check(hunter.global_position.distance_to(start["Hunter"]) > 60.0 or hunter._leg > 0, "the hunter walks his loop (corner %d)" % hunter._leg)
	_check(lanky._leg > 0 or lanky.global_position.distance_to(start["LankyKid"]) > 60.0, "the lanky kid walks his (corner %d)" % lanky._leg)
	_check(off_floor == 0, "the walkers stay on the walkable floor (%d strays)" % off_floor)
	_check(seen.size() >= 2, "they turn with their path (%s)" % ", ".join(seen.keys()))
	_check(apart < 900.0, "the toddler keeps up (at most %.0f floor px behind)" % apart)
	# Lofi walks up to the hunter: he stops and looks at him, and goes on when Lofi leaves
	lofi.global_position = hunter.global_position + Vector2(-90, 0)
	await _frames(20)
	var at := hunter.global_position
	await _frames(60)
	_check(hunter.global_position.distance_to(at) < 0.5 and not hunter.walking, "the hunter stops when Lofi comes close")
	_check(hunter.look() == ["e", true], "and looks at him (%s)" % str(hunter.look()))
	lofi.global_position = Vector2(1716, 1280)
	await _frames(60 * 6)
	_check(hunter.global_position.distance_to(at) > 20.0, "he walks on when Lofi leaves")
	# solid: Lofi walks round them, his flash step goes through
	var round_one: Villager = who["RoundOne"]
	lofi.mouse_enabled = false
	lofi.global_position = round_one.global_position + Vector2(120, 0)
	await _frames(5)
	Input.action_press("move_left")
	await _frames(60)
	Input.action_release("move_left")
	_check(lofi.global_position.x > round_one.global_position.x + 20.0, "Lofi can't walk through the round one")
	village.queue_free()
	await _frames(2)


## The HUD. Its stand-in shapes were taken out of
## the village: the village has no HUD until the real art exists.
## The code (StoryHud) stays, and is checked here by switching it on for a test village: bound to Lofi, with the area,
## an objective and the minimap; health follows his hits; the feed shows pickups; on phones the plate moves to the top
## left and the action buttons go; it steps aside while someone talks.
func _test_hud() -> void:
	print("HUD")
	_release_all()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var plain: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	_world.add_child(plain)
	await _frames(2)
	_check(plain.get("hud") is StoryHud, "the village has the kit HUD (live since 18 Dec)")
	plain.queue_free()
	await process_frame
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	village.set("hud_area", "Snowmother Village")
	village.set("hud_objective", "Explore the village")
	village.set("hud_map", "res://art/ui/hud/map_village.webp")
	village.set("hud_map_rect", Rect2(0, -960, 4992, 3776))
	village.set("hud_fires", PackedVector2Array([Vector2(1536, 1408)]))
	_world.add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	await _frames(3)
	var hud := village.get("hud") as StoryHud
	_check(hud != null and hud.lofi == lofi, "switched on, the HUD is bound to Lofi")
	if hud == null:
		return
	_check(hud.area == "Snowmother Village" and hud.objective != "", "it names the area and gives an objective (%s / %s)" % [hud.area, hud.objective])
	var map := hud.find_child("Minimap", true, false) as Control
	_check(map != null and map.visible and hud.map_marks.size() >= 1, "the minimap shows, with the save fire marked")
	for n in ["portrait_lofi", "track_health", "fill_health", "track_flash", "fill_flash", "button", "button_attack", "plate_mid", "ring_bone"]:
		if hud._tex.get(n) == null:
			_check(false, "the kit piece %s loads" % n)
	_check(hud._font != null, "the HUD font (Crimson Pro) loads")
	var s := hud.get_viewport().get_visible_rect().size
	var por: Rect2 = hud._L.get("portrait", Rect2())
	_check(por.position.y > s.y * 0.6 and hud._L.has("attack"), "desktop: Lofi's badge bottom left, the buttons bottom right")
	TouchControls.active = true
	await _frames(2)
	await process_frame
	await process_frame
	por = hud._L.get("portrait", Rect2())
	var mr: Rect2 = hud._L.get("map", Rect2())
	_check(por.position.y < 40.0 and mr.position.x > s.x * 0.6 and not hud._L.has("attack"),
		"phone: badge top left, minimap top right, the touch controls do the buttons")
	TouchControls.active = false
	await process_frame
	await process_frame
	_check((hud._L.get("portrait", Rect2()) as Rect2).position.y > s.y * 0.6, "and back for the desktop")
	hud.pickup("Berries x3")
	_check(hud._feed.size() == 1, "a pickup shows in the feed")
	lofi.take_hit(10, lofi.global_position + Vector2(50, 0), Vector2.LEFT)
	await _frames(3)
	_check(lofi.hp < lofi.max_hp and hud._lag > float(lofi.hp) / lofi.max_hp, "a hit empties part of a slot, the lost part shows pale for a moment")
	DialogueBox.active = true
	await _frames(30)
	var faded := (hud.get_node("Root") as Control).modulate.a
	DialogueBox.active = false
	await _frames(30)
	_check(faded < 0.2 and (hud.get_node("Root") as Control).modulate.a > 0.8, "it steps aside while someone talks (%.2f)" % faded)


## Button tags, the help line and the talk prompt follow the controls in use.
func _test_input_device() -> void:
	print("Button prompts follow the device")
	_release_all()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	_world.add_child(village)
	await _frames(3)
	var hud := village.get("hud") as StoryHud
	_check(hud != null and village.find_child("Controls", true, false) == null,
		"the village has the HUD and no help line on the game screen (the controls are in the menu)")
	if hud == null:
		return
	var mouse_tex: Texture2D = hud._tex["icon_mouse_right"]
	var space_tex: Texture2D = hud._tex["icon_space"]
	InputDevice.reset()
	await _idle(3)
	_check(hud.key_tag("attack") == mouse_tex and hud.key_tag("roll") == space_tex and hud.key_tag("flash") == "Q",
		"to start: the mouse with its right button lit, the space bar for the roll, Q for the flash step")
	_check(_lists(PauseMenu.controls_list(), "Attack", "Right mouse") and _lists(PauseMenu.controls_list(), "Dodge roll", "Space") and _lists(PauseMenu.controls_list(), "Flash step", "Q"),
		"the menu's Controls tab names the mouse")
	_check(mouse_tex != null and mouse_tex.resource_path.ends_with("icon_mouse_right.png"), "the attack tag uses the mirrored kit mouse")
	InputDevice.note(_key_event(KEY_W))
	await _idle(3)
	_check(InputDevice.scheme() == "keys" and hud.key_tag("attack") == "J", "moving with keys before any click: keyboard only, J")
	_check(_lists(PauseMenu.controls_list(), "Move", "W A S D") and _lists(PauseMenu.controls_list(), "Attack", "J"),
		"and the Controls tab says so")
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	rmb.pressed = true
	rmb.device = 0
	InputDevice.note(rmb)
	_check(InputDevice.scheme() == "mouse" and hud.key_tag("attack") == mouse_tex, "a right click: back to the mouse")
	InputDevice.note(_key_event(KEY_W))
	InputDevice.note(_key_event(KEY_D))
	_check(InputDevice.scheme() == "mouse", "WASD with the mouse does not flip the tags (Path of Exile 2 players use both)")
	InputDevice.note(_key_event(KEY_J))
	_check(InputDevice.scheme() == "keys", "swinging with J: keyboard only")
	InputDevice.note(_key_event(KEY_K))
	_check(hud.key_tag("flash") == "K", "flash stepping with K: the tag says K")
	InputDevice.note(_key_event(KEY_SPACE))
	_check(hud.key_tag("flash") == "Q" and hud.key_tag("roll") == space_tex, "and Q again after a roll with the space bar")
	var nudge := InputEventJoypadMotion.new()
	nudge.axis = JOY_AXIS_LEFT_X
	nudge.axis_value = 0.3
	InputDevice.note(nudge)
	_check(InputDevice.scheme() == "keys", "a resting stick's drift changes nothing")
	nudge.axis_value = 0.8
	InputDevice.note(nudge)
	await _idle(3)
	_check(InputDevice.scheme() == "pad" and hud.key_tag("attack") == "X" and hud.key_tag("flash") == "A" and hud.key_tag("roll") == "B", "pushing the stick: the controller's X, A and B")
	_check(_lists(PauseMenu.controls_list(), "Move", "Left stick") and _lists(PauseMenu.controls_list(), "Attack", "X")
		and _lists(PauseMenu.controls_list(), "Menu", "Start"), "and the Controls tab names the controller")
	_check(InputDevice.key_name("talk") == "Y", "talk prompt: Y on the controller")
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.device = InputEvent.DEVICE_ID_EMULATION
	InputDevice.note(tap)
	_check(InputDevice.scheme() == "pad", "a mouse click made up from a touch does not count as the mouse")
	TouchControls.active = true
	_check(InputDevice.scheme() == "touch", "phone buttons showing: no tags (the buttons are the prompts)")
	TouchControls.active = false
	# through the real input path: the watcher node hears the events
	var pad_a := InputEventJoypadButton.new()
	pad_a.button_index = JOY_BUTTON_A
	pad_a.pressed = true
	InputDevice.reset()
	Input.parse_input_event(pad_a)
	await _idle(3)
	var up := pad_a.duplicate() as InputEventJoypadButton
	up.pressed = false
	Input.parse_input_event(up)
	await _idle(3)
	_check(InputDevice.scheme() == "pad", "the watcher hears a controller press in the game")
	InputDevice.reset()
	await _idle(3)
	_check(_lists(PauseMenu.controls_list(), "Attack", "Right mouse"), "reset: back to mouse and keys")


func _key_event(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return e


## A controller button goes down (and, after a moment, up again): the real event, as the browser sends it.
func _pad(button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	Input.parse_input_event(e)
	await _idle(2)
	await _frames(3)
	var up := e.duplicate() as InputEventJoypadButton
	up.pressed = false
	Input.parse_input_event(up)
	await _idle(2)


## Waits n drawn frames (process frames; _frames counts physics ticks, which can run ahead of _process).
func _idle(n: int) -> void:
	for i in n:
		await process_frame


## Phone controls the player moves and resizes, the editor, and the pause menu that opens it.
func _test_touch_layout() -> void:
	print("Phone controls: move and resize")
	_release_all()
	TouchLayout.forget()
	var tc := TouchControls.instance()
	_check(tc != null, "the touch controls are there")
	if tc == null:
		return
	var s := tc._screen()
	var b := tc.buttons()
	_check((b["attack"][0] as Vector2).is_equal_approx(Vector2(s.x - 150, s.y - 145)) and is_equal_approx(b["attack"][1], 74.0),
		"the starting layout is the old one")
	TouchLayout.set_scale("attack", 1.5, s)
	_check(is_equal_approx(tc.buttons()["attack"][1], 111.0), "a bigger attack button (x1.5)")
	TouchLayout.set_scale("attack", 3.0, s)
	_check(is_equal_approx(TouchLayout.scale_of("attack"), TouchLayout.MAX_SCALE), "no bigger than x%.1f" % TouchLayout.MAX_SCALE)
	TouchLayout.place("dash", Vector2(s.x - 400, 300), s)
	_check((tc.buttons()["dash"][0] as Vector2).distance_to(Vector2(s.x - 400, 300)) < 0.5, "flash step moved")
	var wide := s + Vector2(200, 0)
	_check(is_equal_approx(TouchLayout.centre("dash", wide).x, wide.x - 400), "on a wider phone it keeps its distance from the right edge")
	TouchLayout.place("sprint", Vector2(s.x + 50, -20), s)
	var sc := TouchLayout.centre("sprint", s)
	var sr := TouchLayout.radius("sprint")
	_check(sc.x <= s.x - sr + 0.5 and sc.y >= sr - 0.5, "a control dragged past the edge stays whole on the screen")
	TouchLayout.set_opacity(0.6)
	TouchLayout.save()
	TouchLayout._loaded = false
	TouchLayout.reset()
	TouchLayout.ensure_loaded()
	_check(is_equal_approx(TouchLayout.scale_of("attack"), TouchLayout.MAX_SCALE) and is_equal_approx(TouchLayout.opacity, 0.6)
		and TouchLayout.centre("dash", s).distance_to(Vector2(s.x - 400, 300)) < 0.5, "the layout is kept on the phone")
	# the thumbstick moved to the right: a free touch on the left aims, on the right it moves
	TouchLayout.reset()
	TouchLayout.place("move", Vector2(s.x - 200, s.y - 180), s)
	tc.mobile = true
	tc._set_shown(true)
	tc._finger_down(5, Vector2(200, 400))
	_check(tc._touches.has(5) and tc._touches[5]["kind"] == "aim", "stick on the right: a free touch on the left aims")
	tc._finger_up(5)
	tc._finger_down(6, Vector2(s.x * 0.62, s.y - 60))
	_check(tc._touches.has(6) and tc._touches[6]["kind"] == "move", "and a free touch on the right moves")
	tc._finger_up(6)
	TouchLayout.reset()
	# the editor
	paused = true
	TouchEditor.open(self)
	await _idle(2)
	var ed := TouchEditor.instance()
	_check(ed != null, "the control editor opens")
	if ed:
		var dc := TouchLayout.centre("dash", s)
		ed.press(1, dc)
		ed.drag(1, dc + Vector2(-60, -80))
		ed.release(1)
		_check(ed.selected == "dash" and TouchLayout.centre("dash", s).distance_to(dc + Vector2(-60, -80)) < 0.5, "dragging a control moves it")
		var ac := TouchLayout.centre("attack", s)
		ed.press(1, ac)
		ed.press(2, ac + Vector2(-60, 0))
		ed.drag(2, ac + Vector2(-90, 0))
		ed.release(2)
		ed.release(1)
		_check(ed.selected == "attack" and is_equal_approx(TouchLayout.scale_of("attack"), 1.5), "pinching makes it bigger (%.2f)" % TouchLayout.scale_of("attack"))
		var sz := ed.slider_rect("size")
		ed.press(3, Vector2(sz.position.x, sz.get_center().y))
		ed.release(3)
		_check(is_equal_approx(TouchLayout.scale_of("attack"), TouchLayout.MIN_SCALE), "the Size slider all the way left: smallest")
		ed.press(3, ed.slider_rect("see").get_center())
		ed.release(3)
		_check(absf(TouchLayout.opacity - lerpf(TouchLayout.MIN_OPACITY, 1.0, 0.5)) < 0.02, "See-through halfway")
		ed.press(4, ed.button_rect("reset").get_center())
		ed.release(4)
		_check(is_equal_approx(TouchLayout.scale_of("attack"), 1.0) and is_equal_approx(TouchLayout.opacity, 1.0)
			and TouchLayout.centre("dash", s).distance_to(dc) < 0.5, "Reset puts the starting layout back")
		TouchLayout.set_scale("sprint", 1.2, s)
		ed.press(4, ed.button_rect("done").get_center())
		ed.release(4)
		_check(not paused and not TouchEditor.is_open() and FileAccess.file_exists(TouchLayout.FILE), "Done saves it and goes back to the game")
	# the pause menu, opened by the phone's pause button
	var was_live := PauseMenu.live
	PauseMenu.live = true
	var pb: Array = tc.buttons().get("pause", [])
	_check(not pb.is_empty(), "the phone layout has a pause button")
	if not pb.is_empty():
		tc._finger_down(7, pb[0])
		await _idle(2)
		var pm := PauseMenu.instance()
		_check(paused and PauseMenu.is_open() and pm.tab == "game" and Array(pm.tabs()).filter(func(n: String) -> bool: return n != "map" and n != "lofi") == ["game", "controls", "settings"],
			"it pauses the game on the Game page, with Controls and Settings beside it")
		pm.set_tab("controls")
		_check(_lists(pm.items(), "Attack", "") and pm.items().size() == 8 + int(Lofi.flasks_full > 0), "the phone's controls are listed (%d rows)" % pm.items().size())
		var hud := (_world.get_child(0) as Node).get("hud") as StoryHud if _world.get_child_count() > 0 else null
		await create_timer(0.6, true).timeout   # real time (headless frames are short); runs while paused
		if hud:
			_check((hud.get_node("Root") as Control).modulate.a < 0.1, "the HUD fades away while the menu is open")
		var e_key := _key_event(KEY_E)
		Input.parse_input_event(e_key)
		await _idle(2)
		var e_up := e_key.duplicate() as InputEventKey
		e_up.pressed = false
		Input.parse_input_event(e_up)
		await _idle(2)
		var names := pm.items().map(func(r: Dictionary) -> String: return r["name"])
		_check(pm.tab == "settings" and names == ["Full screen", "Edit controls", "Damage numbers"], "E switches to the Settings tab (%s)" % [names])
		pm.focus = 1
		pm.activate()
		await _idle(2)
		_check(paused and TouchEditor.is_open() and not PauseMenu.is_open(), "Edit controls opens the editor, still paused")
		TouchEditor.instance().done()
		tc._finger_down(8, pb[0])
		await _idle(2)
		pm.back()
		_check(not paused and not PauseMenu.is_open(), "back goes to the game")
		await create_timer(0.6, true).timeout
		if hud:
			_check((hud.get_node("Root") as Control).modulate.a > 0.9, "and the HUD comes back (%.2f)" % (hud.get_node("Root") as Control).modulate.a)
		PauseMenu.open(self)
		await _idle(2)
		var b_btn := InputEventJoypadButton.new()
		b_btn.button_index = JOY_BUTTON_B
		b_btn.pressed = true
		Input.parse_input_event(b_btn)
		await _idle(3)
		var b_up := b_btn.duplicate() as InputEventJoypadButton
		b_up.pressed = false
		Input.parse_input_event(b_up)
		await _idle(2)
		_check(not paused and not PauseMenu.is_open(), "B on the controller backs out of the menu")
		tc._set_shown(false)
		PauseMenu.open(self)
		await _idle(2)
		_check(Array(pm.tabs()).filter(func(n: String) -> bool: return n != "map" and n != "lofi") == ["game", "controls", "settings"], "a PC has the same pages")
		pm.set_tab("settings")
		_check(pm.items().size() == 2 and pm.items()[0]["name"] == "Full screen", "with full screen as its setting")
		pm.back()
		tc._set_shown(true)
	PauseMenu.live = was_live
	paused = false
	tc._release_everything()
	tc._set_shown(false)
	tc.mobile = false
	TouchLayout.forget()


## Whether a Controls list has the row `what` with its button named `button`.
func _lists(list: Array, what: String, button: String) -> bool:
	for row in list:
		if row["name"] == what and str((row["tag"] as Dictionary).get("text", "")) == button:
			return true
	return false


## The village street: joined to the square on its right, one continuous world.
func _test_street() -> void:
	print("Village street")
	_release_all()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	_world.add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(3)
	_check(village.get("zones").size() == 9 + int(BossFight.here()) and Vector2i(0, 2) in village.get("link_zones") and Vector2i(2, 3) in village.get("link_zones"),
		"the street is a third painting, with its own camera path from the square and one on to Level 1's road")
	for n in ["StreetLofiHut", "StreetLonghouse", "StreetAframeHut", "StreetSodHut", "StreetWorkshop", "StreetWeaponRack",
			"StreetRuneStone", "StreetTotem", "StreetBigPine", "StreetBridgeNear", "StreetBridgeFar"]:
		if village.find_child(n, true, false) == null:
			_check(false, "the street has its %s" % n)
	var near := village.find_child("StreetBridgeNear", true, false) as Node2D
	var far := village.find_child("StreetBridgeFar", true, false) as Node2D
	_check(near != null and far != null and near.position.y > far.position.y + 20.0,
		"on the footbridge Lofi draws behind the near rail and in front of the far one")
	var cs := lofi.get_node("CollisionShape2D") as CollisionShape2D
	var space := lofi.get_world_2d().direct_space_state
	var hits := func(p: Vector2) -> bool:
		var q := PhysicsShapeQueryParameters2D.new()
		q.shape = cs.shape
		q.transform = Transform2D(cs.rotation, p + cs.position)
		q.exclude = [lofi.get_rid()]
		return not space.intersect_shape(q, 4).is_empty()
	# the way from the square's lower snow, across its corner, over the footbridge, to the street's common
	var route := [Vector2(2350, 1880), Vector2(2680, 1903), Vector2(2870, 1900), Vector2(3085, 1918), Vector2(3340, 1873),
		Vector2(3420, 1862), Vector2(3520, 1888), Vector2(3920, 1868)]
	var blocked := []
	for i in route.size() - 1:
		var a: Vector2 = route[i]
		var b: Vector2 = route[i + 1]
		var steps := int(a.distance_to(b) / 12.0)
		for k in steps + 1:
			var p := a.lerp(b, float(k) / steps)
			if hits.call(p):
				blocked.append(p.round())
				break
	_check(blocked.is_empty(), "nothing blocks the way from the square over the footbridge to the common %s" % [blocked])
	var solid := {"Lofi's hut": Vector2(3340, 1430), "the longhouse": Vector2(4000, 1310), "the rune stone": Vector2(4177, 2030),
		"the workshop": Vector2(3510, 2270)}
	for k in solid:
		_check(hits.call(solid[k]), "%s is solid" % k)
	# the rune stone: asleep until Lofi reaches it, then it lights up
	var stone := village.get_node_or_null("World/StreetRuneStone") as RuneStone   # (its collision shape shares the name)
	_check(stone != null, "the street's rune stone is a waypoint")
	if stone:
		Progress.stones.clear()
		stone.wake = 0.0
		lofi.global_position = Vector2(3700, 1860)
		await _idle(5)
		_check(not stone.is_awake() and stone.wake < 0.01, "far from it, the stone sleeps (its rays still rise)")
		lofi.global_position = stone.global_position + Vector2(0, 60)
		await create_timer(1.2, true).timeout
		_check(stone.is_awake() and stone.wake > 0.95, "Lofi walks up: it wakes and its runes light up (%.2f)" % stone.wake)
		Progress.stones.clear()
	# and he really walks over the bridge
	lofi.process_mode = Node.PROCESS_MODE_INHERIT
	lofi.global_position = Vector2(3110, 1913)
	await _frames(2)
	Input.action_press("move_right")
	await _frames(50)
	Input.action_release("move_right")
	_check(lofi.global_position.x > 3260.0, "walking right he crosses the footbridge (x %.0f)" % lofi.global_position.x)
	# from where he snagged in the director's recording (21 Dec), and from the top of the snow ledge: running
	# straight right takes him onto the bridge
	for start in [Vector2(2703, 1982), Vector2(2690, 1866)]:
		lofi.global_position = start
		await _frames(2)
		Input.action_press("move_right")
		await _frames(90)
		Input.action_release("move_right")
		_check(lofi.global_position.x > 3100.0, "from %s running right he reaches the footbridge (x %.0f)" % [start, lofi.global_position.x])


# --- Level 1's road and its rules (23 Dec) --------------------------------------------------------

## The village with the road joined on, Lofi at `at`, a new game, saves kept away from the real one.
func _on_road(at: Vector2) -> Lofi:
	_release_all()
	Engine.time_scale = 1.0
	Progress.file = "user://test_progress_%d.json" % OS.get_process_id()
	Progress.forget()
	if _world:
		_world.queue_free()
		await process_frame
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	_world.add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	lofi.global_position = at
	await _frames(4)
	(village.get_node("Road") as Outland).look(at, true)
	(village.get_node("OpenLand") as Outland).look(at, true)
	(village.get_node("VillageGate") as Outland).look(at, true)
	await _frames(2)
	return lofi


func _story() -> Story:
	return _world.get_child(0).get_node("Story") as Story


func _on_floor(p: Vector2) -> bool:
	var walls := _world.get_child(0).find_child("Walls", true, false)
	for c in walls.get_children():
		if c is CollisionPolygon2D:
			var inside := Geometry2D.is_point_in_polygon(p, (c as CollisionPolygon2D).polygon)
			if inside != (c.name == "WalkOutline"):
				return false
	return true


func _test_kinds() -> void:
	print("What a level makes of each kind, and of the gap to Lofi")
	Growth.reset()
	var body := {"wolf": 5, "dagger": 5, "yeti": 8, "shield": 16, "clubber": 5, "spearman": 4}
	var hits := {"wolf": 12, "dagger": 14, "yeti": 14, "shield": 9, "clubber": 12, "spearman": 10}
	var climbs := true
	for k: String in body:
		for lv in range(2, 30):
			Growth.level = lv
			climbs = climbs and Growth.foe_blow(k, hits[k], lv + 1) > Growth.foe_blow(k, hits[k], lv) and Growth.guard(k, lv + 1) > Growth.guard(k, lv) and Growth.poise(k, lv + 1) > Growth.poise(k, lv) \
				and float(body[k]) * (1.0 + Growth.KINDS[k]["health"] * lv) > float(body[k]) * (1.0 + Growth.KINDS[k]["health"] * (lv - 1))
	_check(climbs, "health, defence, blows and poise all grow with every level, for every kind")
	Growth.level = 15
	var of := {}
	for k: String in body:
		of[k] = Growth.foe_health(k, 1000, 15) / 1000.0
	_check(of["dagger"] < of["spearman"] and of["spearman"] < of["wolf"] and of["wolf"] < of["clubber"] and of["clubber"] < of["yeti"] and of["yeti"] < of["shield"], "but not in the same way: the assassin the least, the shield yeti the most (%s)" % [of])
	_check(Growth.foe_health("shield", 16, 15) > 5 * Growth.foe_health("dagger", 5, 15) and Growth.poise("dagger", 15) < 1.0 and Growth.poise("shield", 15) > 3.0, "at level 15 one takes %d blows, the other %d" % [Growth.foe_health("shield", 16, 15), Growth.foe_health("dagger", 5, 15)])
	# the gap: a level 11 Lofi and a level 15 yeti
	var fair := [Growth.foe_health("yeti", 8, 15), Growth.lofi_health(100) / float(Growth.foe_blow("yeti", 14, 15))]
	Growth.level = 11
	var above := [Growth.foe_health("yeti", 8, 15), Growth.lofi_health(100) / float(Growth.foe_blow("yeti", 14, 15)), Growth.lofi_health(100) / float(Growth.foe_blow("yeti", 22, 15))]
	_check(above[0] > fair[0] * 1.5 and above[0] < 30 and above[1] < 3.2 and above[1] > 2.0 and above[2] < 2.0 and fair[1] > 5.5, "level 11 against a level 15 yeti: %d blows instead of %d, and he can take %.1f of its swings, not %.1f" % [above[0], fair[0], above[1], fair[1]])
	Growth.level = 1
	_check(Growth.foe_health("yeti", 8, 21) > 300 and Growth.foe_blow("wolf", 12, 21) > 1000 and Growth.foe_blow("dagger", 6, 11) > 70, "level 1 against level 21 is hopeless (%d blows, and one bite is the end)" % Growth.foe_health("yeti", 8, 21))
	_check(Growth.gap(2) == 0 and Growth.gap(3) == 1 and Growth.gap(1) == 0 and Growth.blows("wolf", 2) < 1.0, "the first level above him doesn't count: nobody who learns the game meets it")
	# what he reads on them
	var y := Encounter.enemy("yeti", 21) as YetiMob
	var z := Encounter.enemy("yeti", 1) as YetiMob
	_check(Growth.shown(y) < 1.0 and is_equal_approx(Growth.shown(z), 10.0) and is_equal_approx(Growth.shown(), 10.0), "his ten points are ten on a level 1 yeti, and hardly one on a level 21 one (%.1f)" % Growth.shown(y))
	Growth.level = 21
	_check(Growth.shown(y) > 15.0, "when he has caught up they count again (%.1f)" % Growth.shown(y))
	y.free()
	z.free()
	Growth.level = 1
	_check(Growth.worth("yeti", 1) == 30 and Growth.worth("yeti", 9) > 60 and Growth.worth("mammoth", 15) == 200 and Growth.worth("fox") == 20, "a stronger one is worth more mork (%d at level 9)" % Growth.worth("yeti", 9))
	Growth.reset()


## Poise: the stronger somebody is, the more of Lofi's blows he takes without flinching, and the weaker Lofi is, the more of them it needs.
func _test_poise() -> void:
	print("Poise")
	var lofi := await _bare_ground(6)
	var count := func(kind: String, foe: int, his: int) -> int:         # how many light blows until this one flinches
		Growth.level = his
		var e := Encounter.enemy(kind, foe)
		e.set("max_hp", 500)
		e.position = Vector2(400, 0)
		_world.add_child(e)
		e.set("target", null)
		e.set("grit", 99)
		await _frames(35)
		var n := 0
		for i in 14:
			n += 1
			e.call("take_hit", 1, lofi.global_position, Vector2.RIGHT)
			if int(e.get("state")) == (DireWolf.S.STAGGER if e is DireWolf else YetiMob.S.STAGGER):
				break
			await _frames(6)
		e.queue_free()
		await _frames(2)
		return n
	var early: int = await count.call("yeti", 2, 1)
	var same: int = await count.call("yeti", 10, 10)
	var above: int = await count.call("yeti", 15, 11)
	var far: int = await count.call("yeti", 21, 1)
	_check(early == 1 and same == 2 and above == 3 and far > 7, "a tusk yeti flinches at the first blow at level 2, at the second at Lofi's own level, at the third four levels above him, at the %dth twenty above (%s)" % [far, [early, same, above]])
	var wolf: int = await count.call("wolf", 15, 11)
	var blade: int = await count.call("dagger", 15, 11)
	var club: int = await count.call("clubber", 15, 11)
	_check(blade == 1 and wolf == 2 and club == 3, "at that same level an assassin still flinches at every blow, a wolf at the second, the human with the club at the third (%d, %d, %d)" % [blade, wolf, club])
	Growth.level = 11
	var y := Encounter.enemy("yeti", 15) as YetiMob
	y.position = Vector2(400, 0)
	_world.add_child(y)
	y.target = null
	await _frames(35)
	y.take_hit(3, lofi.global_position, Vector2.RIGHT)
	_check(y.state == YetiMob.S.STAGGER, "the slam throws him back at once")
	await _frames(120)
	y.take_hit(1, lofi.global_position, Vector2.RIGHT)
	y.take_hit(1, lofi.global_position, Vector2.RIGHT)
	var stood := y.state != YetiMob.S.STAGGER
	await _frames(100)
	y.take_hit(1, lofi.global_position, Vector2.RIGHT)
	_check(stood and y.state != YetiMob.S.STAGGER, "after a pause he stands as steady as before")
	Growth.reset()


func _test_poison() -> void:
	print("The assassin's poison")
	Growth.reset()
	var lofi := await _bare_ground(3)
	await _frames(5)
	lofi.hp = 100
	var blade := Encounter.enemy("dagger", 6) as YetiMob
	blade.position = Vector2(330, 0)
	blade.target = lofi
	_world.add_child(blade)
	var struck := false
	for i in 1500:
		await physics_frame
		if lofi.hp < 100:
			struck = true
			break
	_check(struck and lofi.is_poisoned() and lofi._venom_bite == 2 and blade.get("venom") == Growth.venom(6), "his blades leave poison in Lofi, at level 6 two points of it")
	blade.queue_free()
	_check([1, 4, 5, 9, 21].map(func(l: int) -> int: return Growth.venom(l)) == [1, 1, 2, 3, 6], "one health a second at first, one more with every four levels")
	lofi.revive(Vector2.ZERO)
	_check(not lofi.is_poisoned() and lofi.hp == lofi.max_hp, "waking up at a fire he has none of it in him")
	await _frames(20)
	lofi._invuln = 0.0
	lofi.poison(2)
	var lost := []
	for s in 12:
		await _frames(60)
		lost.append(lofi.max_hp - lofi.hp)
	_check(lost == [2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 20, 20] and not lofi.is_poisoned(), "for ten seconds it takes its share every second, then it is over (%s)" % [lost])
	lofi.poison(1)
	await _frames(150)
	lofi.poison(3)
	lofi.poison(1)
	_check(lofi._venom_bite == 3 and is_equal_approx(lofi._venom, Lofi.VENOM_FOR), "another cut starts the time again, and the stronger poison counts")
	Input.action_press("move_right")
	await _frames(70)
	_check(lofi.velocity.length() > 300.0 and lofi.state == Lofi.State.RUN and lofi._invuln <= 0.0 and lofi.calm == 0.0, "it doesn't stop him, but nothing heals by itself meanwhile")
	Input.action_release("move_right")
	Lofi.flasks_full = 2
	lofi.fill_flasks()
	lofi.hp = 40
	await _press_for("flask", 2)
	await _frames(int(lofi.tuning.flask_sip * 60) + 6)
	_check(not lofi.is_poisoned() and lofi.flasks == 1, "a flask washes it out")
	Lofi.flasks_full = 0
	await _frames(80)
	lofi.hp = 2
	lofi.poison(2)
	await _frames(64)
	_check(lofi.state == Lofi.State.DEAD and lofi.hp == 0, "and it can be the end of him")
	Engine.time_scale = 1.0


func _test_stamina() -> void:
	print("Stamina")
	var lofi := await _setup()
	var t := lofi.tuning
	await _frames(20)
	_check(lofi.stamina == t.stamina, "he begins with all of it")
	Input.action_press("move_right")
	await _frames(60)
	_check(lofi.stamina == t.stamina, "running costs nothing")
	Input.action_press("sprint")
	await _frames(60)
	var after := lofi.stamina
	_check(lofi.sprinting and absf(t.stamina - after - t.sprint_stamina) < 1.0, "a second of sprinting takes %d of it" % roundi(t.stamina - after))
	var frames := 60
	while lofi.sprinting and frames < 900:
		frames += 1
		await physics_frame
	await _frames(25)
	_check(frames > 380 and frames < 480 and lofi.winded and absf(lofi.velocity.length() - t.run_speed) < 8.0, "after %.1f s he is out of breath and only runs, though the button is still held" % (frames / 60.0))
	await _frames(70)
	_check(not lofi.sprinting and lofi.stamina > t.stamina_again, "it comes back while he runs, but he doesn't start again by himself yet (%d)" % roundi(lofi.stamina))
	Input.action_release("sprint")
	await _frames(3)
	Input.action_press("sprint")
	await _frames(4)
	_check(lofi.sprinting, "let go and pressed again: he sprints")
	_release_all()
	# back again, a moment later
	lofi.stamina = 0.0
	lofi._stamina_wait = t.stamina_wait
	await _frames(int(t.stamina_wait * 60) - 3)
	_check(lofi.stamina == 0.0, "for a moment nothing comes back")
	var till := 0
	while lofi.stamina < t.stamina and till < 600:
		till += 1
		await physics_frame
	_check(till > 120 and till < 200, "then all of it in %.1f s" % (till / 60.0))
	# rolls and flash steps
	if lofi.can_roll():
		lofi._start_roll(Vector2.RIGHT)
		_check(is_equal_approx(lofi.stamina, t.stamina - t.roll_stamina), "a roll takes %d" % t.roll_stamina)
		await _frames(60)
	lofi.stamina = t.stamina
	await _press_for("flash_step", 2)
	_check(lofi.stamina < t.stamina - t.flash_stamina + 1.0 and lofi.state == Lofi.State.FLASH_STEP, "a flash step takes one part of the bar")
	await _frames(60)
	lofi.stamina = 5.0
	lofi._stamina_wait = 1.0
	await _press_for("flash_step", 2)
	_check(lofi.state != Lofi.State.FLASH_STEP and lofi.refused > 0.0, "without enough of it nothing happens, and the bar says why")
	if lofi.can_roll():
		await _press_for("roll", 2)
		_check(lofi.state != Lofi.State.ROLL, "nor does he roll")
	lofi.stamina = 5.0
	lofi._stamina_wait = 9.0
	await _press_for("attack", 2)
	await _frames(20)
	_check(lofi.state == Lofi.State.ATTACK and lofi.stamina == 5.0, "his blade costs nothing")
	await _frames(60)


## In the stronger places nobody can be kept flinching by hammering one button (24 Dec: robots that never dodged came through the whole trail like that).
func _test_grit() -> void:
	print("Enemies that have had enough")
	var lofi := await _setup()
	lofi.invincible = true
	var strike := func(e: Node2D) -> void:
		e.call("take_hit", 1, lofi.global_position, Vector2.RIGHT)
		await _frames(9)
	for grit in [0, 2]:
		var w := DireWolf.new()
		w.max_hp = 50
		w.grit = grit
		w.position = Vector2(160, 0)
		w.target = lofi
		_world.add_child(w)
		await _frames(40)
		var states := []
		for i in 4:
			await strike.call(w)
			states.append(w.state)
		if grit == 0:
			_check(states.all(func(s: int) -> bool: return s == DireWolf.S.STAGGER), "a wolf in the forest flinches at every blow (%s)" % [states])
		else:
			_check(states.slice(0, 2) == [DireWolf.S.STAGGER, DireWolf.S.STAGGER] and states[2] == DireWolf.S.WINDUP, "a stronger one only twice, then it crouches (%s)" % [states])
			var leapt := false
			for i in 40:
				await physics_frame
				leapt = leapt or w.state == DireWolf.S.LUNGE
			_check(leapt and w._blows == 0, "and leaps at him")
			await strike.call(w)
			_check(w.state == DireWolf.S.STAGGER, "after that it flinches again")
			for i in 3:
				w.call("take_hit", 1, lofi.global_position, Vector2.RIGHT)
			w.call("take_hit", 3, lofi.global_position, Vector2.RIGHT)
			_check(w.state == DireWolf.S.STAGGER, "the slam knocks everybody back")
		w.queue_free()
		await _frames(2)
	var lofi2 := await _on_road(Vector2(5500, 1650))
	var story := _story()
	var by_level := {}
	for e: Encounter in story.encounters:
		for lv in [2, 5, 9]:
			if by_level.has(lv) or e.mix == "":
				continue
			e.reset()
			e.place_level = lv
			e.take([{"kind": "wolf", "at": e.global_position, "coat": -1}])
			e._appear()
			by_level[lv] = (e.living[0] as DireWolf).grit
			e.reset()
			break
	_check(by_level == {2: 0, 5: 3, 9: 2} and lofi2 != null, "how soon it comes to that goes by the place (%s)" % [by_level])


func _test_growth() -> void:
	print("Growth: Lofi's level and the enemies'")
	Growth.reset()
	_check(Growth.lofi_health(100) == 100 and Growth.foe_health("yeti", 8, 1) < 8 and Growth.foe_blow("wolf", 12, 1) < 9, "at level 1 he is as tuned, and the first enemies are weaker (somebody who has never played must be able to win)")
	_check(Growth.foe_blow("wolf", 12, 1) < Growth.foe_blow("wolf", 12, 2) and Growth.foe_blow("wolf", 12, 2) < 12 and Growth.foe_blow("wolf", 12, 3) >= 12 and Growth.foe_health("yeti", 8, 3) >= 8, "from level 3 on they are what they should be")
	for i in 3:
		Growth.learn("wolf")
	_check(Growth.level == 1 and Growth.learned == 45 and Growth.ready() and Growth.level_up() and Growth.level == 2 and Growth.learned == 0, "the three wolves of the woods are worth the mork for a level")
	_check(not Growth.ready() and not Growth.level_up() and Growth.level == 2 and Growth.needed() == 55, "the next one costs more, and without the mork there is none")
	Growth.level = 10
	_check(Growth.lofi_health(100) > 180 and Growth.foe_blow("wolf", 12, Growth.foe_level(1)) > 18, "at level 10 he has far more health, and the same wolf bites much harder")
	_check(Growth.foe_level(14) == 14 and Growth.foe_level(3) == 7 and Growth.foe_health("yeti", 8, 14) > Growth.foe_health("yeti", 8, 10), "a place he comes to too early is stronger than he is, and one he has outgrown stays three levels behind him")
	_check(Growth.foe_health("yeti", 8, 7) < Growth.foe_health("yeti", 8, 10) and Growth.lofi_health(100) / float(Growth.foe_blow("yeti", 14, 7)) > Growth.lofi_health(100) / float(Growth.foe_blow("yeti", 14, 10)) + 1.0, "there he feels that he has become stronger")
	var few := []
	for l in [1, 4, 5, 9, 30]:
		Growth.level = l
		few.append(Growth.more())
	Growth.level = 1
	_check(few == [0, 0, 1, 2, 2], "the places get stronger ones as he grows, in two steps (%s)" % [few])
	_check(is_equal_approx(Growth.nerve(1), 0.8) and is_equal_approx(Growth.nerve(3), 1.0) and is_equal_approx(Growth.nerve(30), 1.4), "careful enemies at the start, bold ones later")
	Growth.reset()


func _test_road() -> void:
	print("Level 1's road")
	var lofi := await _on_road(Vector2(4740, 1640))
	var land := _world.get_child(0).get_node("Road") as Outland
	Input.action_press("move_right")
	await _frames(110)
	_release_all()
	_check(lofi.global_position.x > 5250.0, "he runs from the street between the low walls onto the snowfield (x %.0f)" % lofi.global_position.x)
	var snowfield := land.tiles[0]
	var camp := land.tiles[2]
	_check(snowfield["loaded"] and not camp["loaded"], "the snowfield's picture is loaded, the camp's not yet")
	var plate := (snowfield["holder"] as Node2D).get_node("Plate")
	var covers := 0.0
	for p: Sprite2D in plate.get_children():
		covers += p.get_rect().get_area() if p.texture and p.position.x >= 0.0 and p.position + p.get_rect().size <= Vector2(3072, 2048) else -1e9
	_check(plate.get_child_count() >= 20 and is_equal_approx(covers, 3072.0 * 2048.0) and (snowfield["standing"] as Node2D).get_child_count() >= 5, "its painting is there in all its parts, with its rocks, bushes and fire ring as pieces he can walk behind")
	var trails := get_nodes_in_group("snow_trail").filter(func(t: Node2D) -> bool: return Rect2(t.global_position, t.get("area")).has_point(lofi.global_position))
	_check(not trails.is_empty() and (trails[0] as SnowTrail).surface_at(Vector2(5700, 1700)) > 0.5, "and snow that takes his footprints")
	lofi.global_position = Vector2(10900, 0)
	await _frames(4)
	land.look(lofi.global_position, true)
	_check(camp["loaded"] and not snowfield["loaded"] and (snowfield["holder"] as Node2D).get_children().all(func(c: Node) -> bool: return c.is_queued_for_deletion()), "at the camp its picture is there and the snowfield's is let go")
	var shaded := 0
	for i in 800:
		if CastShadow.shade_at(Vector2(9800 + (i % 40) * 50, -500 + (i / 40) * 45)) > 0.5:
			shaded += 1
	CastShadow.look_from(lofi.global_position)
	_check(shaded > 30 and CastShadow._mask_rect.has_point(lofi.global_position), "the trees and rocks shade the ground out here too (%d of 800 spots in the camp)" % shaded)
	CastShadow.look_from(Vector2(1300, 1700))
	_check(CastShadow._mask_rect.has_point(Vector2(1300, 1700)), "and back home the village's own shade counts")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/level1.json"))
	var off: Array[String] = []
	for e: Dictionary in d["encounters"]:
		for w: Dictionary in e["who"]:
			if not _on_floor(Vector2(w["at"][0], w["at"][1])):
				off.append(e["name"])
	for f: Dictionary in d["fires"]:
		if not _on_floor(Vector2(f["stand"][0], f["stand"][1])):
			off.append(f["id"])
	for p: Dictionary in d["people"]:
		if not _on_floor(Vector2(p["at"][0], p["at"][1])):
			off.append(p["name"])
	_check(off.is_empty(), "everyone who waits on the road stands on its floor (off it: %s)" % [off])
	var kinds := {}
	for e: Dictionary in d["encounters"]:
		for w: Dictionary in e["who"]:
			if float(w["at"][0]) < 11900.0:
				kinds[w["kind"]] = true
	_check(kinds.keys() == ["wolf"], "in the narrow pass he only meets wolves")


func _test_encounters() -> void:
	print("Wolves in the pass")
	var lofi := await _on_road(Vector2(5900, 1560))
	var pass_ := _story().encounters[0]
	await _frames(20)
	var sizes := _story().encounters.slice(0, 3).map(func(e: Encounter) -> int: return e.members().size())
	_check(sizes == [1, 1, 1], "the pass has three wolves, each by itself (%s)" % [sizes])
	_check(Growth.foe_health("wolf", 5, 1) == 4 and Growth.foe_blow("wolf", 12, 1) == 7 and Growth.foe_blow("wolf", 12, 3) > 14, "the first wolves are weaker, from level 3 on they are themselves")
	_check(pass_.living.size() == 1 and not pass_.awake, "the first stands at the forest's mouth while he is still far off in the snowfield")
	var before := pass_.living[0].global_position
	await _frames(60)
	_check(pass_.living[0].global_position.distance_to(before) < 2.0, "and stays where it is")
	lofi.global_position = Vector2(7050, 1110)
	await _frames(5)
	_check(pass_.awake and pass_.living.all(func(w: Node2D) -> bool: return w.get("target") == lofi), "he comes near: it hunts him")
	await _frames(40)
	_check(pass_.living[0].global_position.distance_to(before) > 60.0, "and it runs")
	for w: DireWolf in pass_.living.duplicate():
		w.take_hit(99, lofi.global_position, Vector2.RIGHT)
	await _frames(10)
	_check(pass_.cleared() and pass_.living.is_empty() and Growth.learned == 15, "beaten, and he has learned something")
	await _frames(240)
	var body: Node2D = pass_.fallen.get(0)
	_check(is_instance_valid(body) and body.get("look").modulate.a == 1.0 and not body.is_in_group("enemies") and not body.is_physics_processing(), "its body stays where it fell")
	lofi.global_position = Vector2(1300, 1700)
	await _frames(10)
	lofi.global_position = Vector2(6300, 1400)
	await _frames(10)
	_check(pass_.living.is_empty() and is_instance_valid(body), "walking away and back does not bring it back, and it still lies there")
	var kept := pass_.bodies()
	_story().everyone_back()
	await _frames(10)
	_check(not is_instance_valid(body), "after a rest the body is gone")
	pass_.reset()
	pass_.beaten = {0: true}
	pass_.lay(JSON.parse_string(JSON.stringify({"0": kept["0"]})))
	var again: Node2D = pass_.fallen.get(0)
	_check(again != null and again.global_position.distance_to(Vector2(kept["0"][0], kept["0"][1])) < 2.0 and int(again.get("state")) == DireWolf.S.DEAD, "a saved game that goes on has it lying there again")
	_story().everyone_back()
	await _frames(10)
	_check(pass_.living.size() == 1 and not pass_.awake, "a rest does")
	pass_.rouse()
	lofi.global_position = Vector2(5790, 1590)
	await _frames(90)
	_check(pass_.awake and pass_.living.size() == 1 and pass_.living[0].get("target") == lofi, "1,800 px from its place it is still after him (%d px behind)" % (pass_.living[0].global_position.distance_to(lofi.global_position) if not pass_.living.is_empty() else -1))
	lofi.global_position = Vector2(4180, 2125)                    # the street: nobody follows him into the village
	await _frames(200)
	_check(not pass_.awake and pass_.living.is_empty() and not _story().hunted(), "in the village it lets him go")
	lofi.global_position = Vector2(5790, 1590)
	await _frames(10)
	_check(not pass_.awake and pass_.living.size() == 1 and pass_.living.all(func(w: Node2D) -> bool: return w.global_position.distance_to(pass_.global_position) < 200.0), "and when he comes back it is home again")
	Growth.level = 7
	_story().everyone_back()
	await _frames(10)
	_check(pass_.living.size() == 2, "at level 7 there are two of them")
	_check(pass_.living.all(func(w: Node2D) -> bool: return int(w.get("bite_damage")) > 12 and float(w.get("nerve")) > 1.05), "who bite harder and dare more")
	Growth.reset()


## The three tents between the rock spires are a camp of Ullr's followers, and they tell him what they think of him.
func _test_followers() -> void:
	print("The followers' camp")
	Growth.reset()
	var lofi := await _on_road(Vector2(13000, -3150))
	var story := _story()
	var camp := story.encounters.filter(func(e: Encounter) -> bool: return e.says.ends_with("followers.json"))[0] as Encounter
	for e in story.encounters:
		if e != camp:
			e.set_physics_process(false)
	await _frames(20)
	var kinds := camp.living.map(func(e: Node2D) -> String: return String((e.get_script() as Script).resource_path).get_file().get_basename())
	_check(kinds.size() == 5 and ["yeti_dagger", "yeti_mob", "yeti_shield"].all(func(k: String) -> bool: return kinds.has(k)) and not camp.awake and not DialogueBox.active, "five of Ullr's followers stand before their tents, every kind among them (%s)" % [kinds])
	_check(camp.living.all(func(e: Node2D) -> bool: return _on_floor(e.global_position)), "on the floor, not in the tents")
	var hp := lofi.hp
	lofi.global_position = Vector2(12480, -3470)
	await _frames(12)
	_check(DialogueBox.active and Encounter.talking and not camp.awake and story.room.guest.is_finite() and story._place == "The Followers' Camp", "they stop him before he is among them (%s)" % story._place)
	var words := DialogueBox.load_lines(camp.says)
	_check(words.any(func(l: Dictionary) -> bool: return String(l["text"]).contains("Traitor to all yetis")) and words.all(func(l: Dictionary) -> bool: return ResourceLoader.exists("res://art/ui/portraits/%s.png" % l["portrait"])), "and call him a traitor to all yetis, each with his own face")
	var stood := camp.living.map(func(e: Node2D) -> Vector2: return e.global_position)
	await _frames(150)
	_check(lofi.hp == hp and range(5).all(func(i: int) -> bool: return camp.living[i].global_position.distance_to(stood[i]) < 2.0), "nobody moves while they talk")
	var presses := await _talk_through()
	await _frames(3)
	_check(presses >= words.size() and not DialogueBox.active and not Encounter.talking and camp.awake and camp.living.all(func(e: Node2D) -> bool: return e.get("target") == lofi) and not story.room.guest.is_finite(), "after the last word they go for him (%d presses)" % presses)
	_check(Progress.restore() and Progress.met.has("talk followers"), "the save knows that it has been said")
	camp.reset()
	lofi.global_position = Vector2(13000, -3150)
	await _frames(20)
	lofi.global_position = Vector2(12480, -3560)
	await _frames(12)
	_check(camp.awake and not DialogueBox.active, "the next time they don't waste words on him")
	Progress.forget()


func _test_shuffle() -> void:
	print("Other enemies every time")
	Growth.reset()
	Shuffle.live = true
	var lofi := await _on_road(Vector2(5900, 1560))
	var story := _story()
	var woods := story.encounters.filter(func(e: Encounter) -> bool: return e.mix == "woods")
	var open := story.encounters.filter(func(e: Encounter) -> bool: return e.mix == "any")
	var camp := story.encounters.filter(func(e: Encounter) -> bool: return e.mix == "camp")[0] as Encounter
	var crowds := story.encounters.filter(func(e: Encounter) -> bool: return e.mix == "many")
	_check(woods.size() == 3 and open.size() == 13 and crowds.size() == 1, "three places in the woods, thirteen in the open land, and one last crowd before the mammoth (%d, %d, %d)" % [woods.size(), open.size(), crowds.size()])
	var kinds := func(e: Encounter) -> Array: return Shuffle._sorted(e.who.map(func(w: Dictionary) -> String: return w["kind"]))
	var off := []
	var close := []
	var same := 0
	var strong := []
	var seen := {}
	var first := {}
	var camps := {}
	var moved := 0.0
	var many := []
	var people := []
	var most := 0
	var three := true
	for round_ in 40:
		var was := {}
		for e in open:
			was[e] = kinds.call(e)
			moved = maxf(moved, (e.who[0]["at"] as Vector2).distance_to(e.first[0]["at"]))
		if round_ > 0:
			story.everyone_back()
		for e in woods:
			if kinds.call(e) != ["wolf"] or not _on_floor(e.who[0]["at"]) or e.pack != "wolves":
				off.append(e.name)
		many.append(open.reduce(func(n: int, e: Encounter) -> int: return n + e.who.size(), 0))
		three = three and crowds[0].who.size() == 3 and crowds[0].who.all(func(w: Dictionary) -> bool: return _on_floor(w["at"]))
		for e in open:
			var now: Array = kinds.call(e)
			most = maxi(most, now.size())
			same += 1 if round_ > 0 and now == was[e] else 0
			seen[str(now)] = true
			if e.name == "TheFirstPatchOfGrass":
				first[str(now)] = true
			if not Shuffle.HANDS[Shuffle.hand_level(e)].any(func(h: Array) -> bool: return Shuffle._sorted(h) == now):
				strong.append([e.name, now])
			for w: Dictionary in e.who:
				if w["kind"] in Encounter.HUMANS:
					people.append(e.name)
				if not _on_floor(w["at"]):
					off.append([e.name, w["at"]])
				if not Shuffle.allowed(story, e, w["at"]) and not e.first.any(func(f: Dictionary) -> bool: return (f["at"] as Vector2).distance_to(w["at"]) < 260.0):
					close.append([e.name, w["at"]])
				for f: SaveFire in story.fires.values():
					if f.global_position.distance_to(w["at"]) < 1250.0:
						close.append([e.name, f.id])
		var five: Array = kinds.call(camp)
		camps[str(camp.who.map(func(w: Dictionary) -> String: return w["kind"]))] = true
		if five.size() != 5 or not Shuffle.FOLLOWERS.all(func(k: String) -> bool: return five.has(k)) or not camp.who.all(func(w: Dictionary) -> bool: return _on_floor(w["at"])):
			strong.append(five)
	_check(same == 0 and seen.size() >= 10, "no place has the same ones twice in a row (%d times, %d different hands)" % [same, seen.size()])
	_check(first.keys().size() == 3 and strong.is_empty(), "right behind the camp it stays one alone, of any kind, and nowhere are they stronger than the place (%s)" % [strong])
	_check(people.is_empty() and story.encounters.all(func(e: Encounter) -> bool: return not e.humans), "no human hunters in Level 1: they come from Level 2 on (%s)" % [people.slice(0, 3)])
	for e in open:
		e.humans = true
	var bands := 0
	var mixed := 0
	for k in 12:
		story.everyone_back()
		for e in open:
			var men: int = e.who.filter(func(w: Dictionary) -> bool: return w["kind"] in Encounter.HUMANS).size()
			bands += 1 if men > 0 else 0
			mixed += 1 if men > 0 and men < e.who.size() else 0
	for e in open:
		e.humans = false
	story.everyone_back()
	_check(bands > 12 and bands < 84 and mixed == 0, "a land that has them deals them in, always as a band of their own (%d of 168 places, %d mixed)" % [bands, mixed])
	_check(off.is_empty() and close.is_empty(), "everyone on the floor, nobody near a fire, a stone or on the ice (off %s, close %s)" % [off, close])
	_check(moved > 120.0 and moved < 480.0, "and not always on the same spot (up to %.0f px away)" % moved)
	_check(most == 2 and three, "one or two at a place, never more; three only under the last spire (most %d)" % most)
	_check(many.min() >= 15 and many.max() <= 26, "%d to %d enemies in the open land" % [many.min(), many.max()])
	_check(camps.size() > 8, "the five at the tents stand there in another order every time (%d of 40)" % camps.size())
	# what was dealt is in the save, also who lies beaten
	var one := open[0] as Encounter
	one.who = [{"kind": "dagger", "at": one.first[0]["at"], "coat": -1}]
	one.beaten = {0: true}
	var before := {}
	for e in story.encounters:
		before[str(e.name)] = kinds.call(e)
	_check(story.save_here(), "saved")
	story.everyone_back()
	Progress.reset()
	Progress.restore()
	story.carry_on()
	_check(story.encounters.all(func(e: Encounter) -> bool: return kinds.call(e) == before[str(e.name)]) and one.beaten.has(0) and one.who[0]["kind"] == "dagger", "a game that goes on finds the same ones, and the beaten one stays beaten")
	# he falls: the beaten stay, everywhere else others wait
	var others := open.slice(1).map(func(e: Encounter) -> Array: return kinds.call(e))
	Shuffle.deal(story, false)
	_check(one.who[0]["kind"] == "dagger" and range(others.size()).all(func(i: int) -> bool: return kinds.call(open[i + 1]) != others[i]), "after a fall the beaten one lies there, everywhere else somebody new waits")
	# a save from before all this
	Progress.here = {"beaten": {"TheTents": [0], "AtTheLake": [0]}, "bodies": {}, "hour": 9.0}
	story.carry_on()
	_check(camp.who.size() == 5 and camp.beaten.has(0) and kinds.call(open.filter(func(e: Encounter) -> bool: return e.name == "AtTheLake")[0]) == ["wolf"], "and an older saved game still opens")
	# and one from the day the hunters still walked this land: somebody else stands there, and where all of them were beaten nobody comes before the next rest
	var lake := open.filter(func(e: Encounter) -> bool: return e.name == "AtTheLake")[0] as Encounter
	var pines := open.filter(func(e: Encounter) -> bool: return e.name == "UnderThePines")[0] as Encounter
	var two := func(e: Encounter) -> Array: return [["clubber", e.global_position.x, e.global_position.y, -1], ["spearman", e.global_position.x + 90.0, e.global_position.y, -1]]
	Progress.here = {"beaten": {"AtTheLake": [0], "UnderThePines": [0, 1]}, "bodies": {"UnderThePines": {"0": [12600, 1200, 0.0]}}, "hands": {"AtTheLake": two.call(lake), "UnderThePines": two.call(pines)}, "hour": 9.0}
	story.carry_on()
	_check([lake, pines].all(func(e: Encounter) -> bool: return not kinds.call(e).any(func(w: String) -> bool: return w in Encounter.HUMANS)) and lake.beaten.is_empty() and pines.cleared() and pines.fallen.is_empty(), "a game saved with human hunters goes on without them")
	# stronger with his level
	Growth.level = 9
	story.everyone_back()
	var more: int = open.reduce(func(n: int, e: Encounter) -> int: return n + e.who.size(), 0)
	_check(more > 18 and open.all(func(e: Encounter) -> bool: return e.who.size() <= 2) and woods.all(func(e: Encounter) -> bool: return e.members().size() == 2), "at level 9 there are more of them, but still two at the most (%d)" % more)
	Growth.reset()
	Shuffle.live = false
	lofi.velocity = Vector2.ZERO
	Progress.forget()


func _test_flask() -> void:
	print("The healing flask")
	Growth.reset()
	var lofi := await _on_road(Vector2(5500, 1650))
	var story := _story()
	for e in story.encounters:
		e.set_physics_process(false)
	var press := func(what: String) -> void:
		Input.action_press(what)
		await _frames(2)
		Input.action_release(what)
	_check(Lofi.flasks_full == 2 and lofi.flasks == 2, "he carries two")
	await press.call("flask")
	await _frames(40)
	_check(lofi.flasks == 2 and not lofi.drinking, "unhurt he doesn't touch them")
	lofi.hp = 30
	Input.action_press("move_right")
	await _frames(40)
	var pace := lofi.velocity.length()
	var from := lofi.global_position
	await press.call("flask")
	_check(lofi.drinking and lofi.flasks == 2 and lofi.hp == 30, "hurt: he drinks, and it takes a moment")
	var slowest := INF
	for i in int(lofi.tuning.flask_sip * 60) + 6:
		await physics_frame
		slowest = minf(slowest, lofi.velocity.length())
	var part := lofi.hp
	_check(lofi.flasks == 1 and part > 30 and part < 75 and lofi.aura.shine() > 0.2, "then it goes into his health, in the green light (%d)" % part)
	await _frames(30)
	_check(pace > lofi.tuning.run_speed * 0.9 and slowest > pace * 0.97 and lofi.state == Lofi.State.RUN and lofi._anim_name == "run" and lofi.global_position.x - from.x > pace * 0.8,
		"and all the while he runs on, as fast as before (%d of %d px a second at the slowest, %d px further)" % [slowest, pace, lofi.global_position.x - from.x])
	Input.action_release("move_right")
	await _frames(110)
	_check(lofi.hp == 75 and lofi.state == Lofi.State.IDLE and lofi.velocity.length() < 5.0, "almost half of it: 30 and 45 make %d (%s, %s, %s)" % [lofi.hp, lofi.state, lofi.velocity, lofi._anim_name])
	# a blow before he has drunk
	lofi.hp = 40
	await press.call("flask")
	await _frames(8)
	lofi.take_hit(10, lofi.global_position + Vector2(40, 0), Vector2.LEFT)
	await _frames(70)
	_check(lofi.flasks == 1 and lofi.hp == 30 and not lofi.drinking, "hit before he has drunk: nothing gained, nothing lost (%d)" % lofi.hp)
	# a roll out of it
	await _frames(40)
	await press.call("flask")
	await _frames(4)
	await press.call("roll")
	_check(lofi.state == Lofi.State.ROLL, "a roll gets him out of it")
	await _frames(90)
	_check(lofi.flasks == 1 and lofi.hp == 30, "and the flask stays full")
	# in the middle of a blow
	await press.call("attack")
	await press.call("flask")
	_check(lofi.state == Lofi.State.ATTACK and not lofi.drinking, "in the middle of a strike he finishes it first")
	for i in 60:
		if lofi.drinking:
			break
		await physics_frame
	_check(lofi.drinking, "and drinks straight after it")
	await press.call("attack")
	_check(lofi.drinking and lofi.state != Lofi.State.ATTACK, "a strike has to wait until he has drunk")
	await press.call("flask")
	for i in 30:
		if lofi.state == Lofi.State.ATTACK:
			break
		await physics_frame
	_check(lofi.state == Lofi.State.ATTACK and lofi.flasks == 0, "then it comes by itself")
	await _frames(80)
	_check(lofi.flasks == 0 and lofi.hp >= 75 and lofi.hp < 80, "the second one (%d; his wounds also close by themselves)" % lofi.hp)
	lofi.hp = 20
	await press.call("flask")
	await _frames(70)
	var hud := (_world.get_child(0) as Room).hud
	_check(lofi.hp < 28 and lofi.flasks == 0 and hud._feed.any(func(f: Dictionary) -> bool: return str(f["text"]).contains("empty")), "with none left he is told where to fill them (%d, %s)" % [lofi.hp, hud._feed])
	# saved, travelled, rested, fallen
	_check(story.save_here() and Progress.restore() and int(Progress.here["flasks"]) == 0, "the save knows how many are left")
	lofi.fill_flasks()
	story.carry_on()
	_check(lofi.flasks == 0, "and a game that goes on has no more than that")
	var fire: SaveFire = story.fires["snowfield"]
	fire.kindle()
	story.fires["camp"].kindle()
	story._travel(fire.stand, fire.global_position, "")
	await _until_free(story)
	_check(lofi.flasks == 0, "a journey doesn't fill them")
	story.rest(fire)
	await _until_free(story)
	_check(lofi.flasks == 2 and lofi.hp == lofi.max_hp, "a rest at a fire does")
	lofi.flasks = 0
	Growth.learned = 60
	story.at_the_fire(fire)
	var page := PauseMenu.trading as FirePage
	page.focus = 1
	page.activate()
	page.close()
	_check(Growth.level == 2 and lofi.flasks == 2, "a new level too")
	lofi.flasks = 0
	lofi._invuln = 0.0
	lofi.take_hit(9999, lofi.global_position + Vector2(50, 0), Vector2.LEFT)
	await create_timer(3.0, true, false, true).timeout
	await _until_free(story)
	_check(lofi.hp == lofi.max_hp and lofi.flasks == 2, "and when he wakes after a fall they are full")
	_check(PauseMenu.controls_list().any(func(r: Dictionary) -> bool: return r["name"] == "Flask") and TouchLayout.shown().has("flask"), "the controls page and the phone have its button")
	Growth.reset()
	# not in survival
	var survival := Survival.new()
	_world.queue_free()
	await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	_world.add_child(survival)
	await _frames(5)
	_check(Lofi.flasks_full == 0 and not TouchLayout.shown().has("flask"), "in survival there are none, so the scores stay comparable")
	Progress.forget()


func _test_damage_numbers() -> void:
	print("Damage numbers")
	Growth.reset()
	var lofi := await _bare_ground(5)
	HitNumber._read = true
	HitNumber.on = true
	var wolf := DireWolf.new()
	wolf.max_hp = 40
	wolf.target = lofi
	wolf.position = lofi.global_position + Vector2(95, 0)
	_world.add_child(wolf)
	await _frames(40)
	var seen := func() -> Array: return HitNumber._me._all.map(func(n: Dictionary) -> String: return n["text"]) if is_instance_valid(HitNumber._me) else []
	var blow := func() -> Array:
		wolf.velocity = Vector2.ZERO
		wolf.global_position = lofi.global_position + Vector2(95, 0)
		wolf.set_physics_process(false)
		lofi._set_aim(Vector2.RIGHT, true)
		lofi._combo_next = 0
		Input.action_press("attack")
		await _frames(3)
		Input.action_release("attack")
		var got := []
		for i in 40:
			await physics_frame
			for t: String in seen.call():
				if not got.has(t):
					got.append(t)
		await _frames(70)
		return got
	var first: Array = await blow.call()
	_check(first == ["10"], "his first swing takes 10 (%s)" % [first])
	Growth.level = 6
	var later: Array = await blow.call()
	_check(later == ["15"], "at level 6 the same one takes 15 (%s)" % [later])
	_check(seen.call().is_empty() and not HitNumber._me.is_processing(), "and the numbers fade")
	var guard := YetiMob.make("shield")
	guard.position = lofi.global_position + Vector2(400, 0)
	_world.add_child(guard)
	await _frames(3)
	var whole := HitNumber.life(guard)
	guard.take_hit(3, lofi.global_position, Vector2.RIGHT)
	HitNumber.from_blow(_world, guard, guard.global_position, whole, 3)
	_check(whole == guard.hp + 9 and HitNumber._me._all.size() == 1 and HitNumber._me._all[0]["tint"] == HitNumber.SHIELD, "what his shield takes is shown too, in grey")
	HitNumber.on = false
	HitNumber.pop(_world, Vector2.ZERO, 3)
	_check(HitNumber._me._all.size() == 1, "switched off there are none")
	HitNumber.on = true
	Growth.reset()


func _test_talk_by_touch() -> void:
	print("Talking on a phone")
	var lofi := await _bare_ground(3)
	await _frames(3)
	var lines := DialogueBox.load_lines("res://data/dialogue/yeti_hunter.json")
	var box := DialogueBox.open(self, lines)
	var done := [0]
	box.finished.connect(func() -> void: done[0] += 1)
	await create_timer(0.35).timeout
	var tap := func() -> void:
		for down in [true, false]:
			var e := InputEventScreenTouch.new()
			e.index = 0
			e.position = Vector2(700, 300)
			e.pressed = down
			Input.parse_input_event(e)
			await _idle(2)
	await tap.call()
	_check(box.line_done() and box._i == 0, "a tap shows the whole line")
	await tap.call()
	_check(box._i == 1, "the next one goes on to the next line (%d)" % box._i)
	var taps := 0
	while done[0] == 0 and taps < 60:
		taps += 1
		await tap.call()
		await _idle(6)
	_check(done[0] == 1 and not DialogueBox.active and lofi.state == Lofi.State.IDLE, "and so on to the end (%d taps for %d lines)" % [taps, lines.size()])


func _test_hunt() -> void:
	print("The hunt")
	_release_all()
	Growth.reset()
	Progress.file = "user://test_progress_%d.json" % OS.get_process_id()
	Progress.forget()
	Growth.level = 3
	Progress.owned["vine"] = true
	Progress.lit["camp"] = true
	Progress.save()
	var kept := FileAccess.get_file_as_string(Progress.file)
	Growth.reset()                                                   # (as in the main menu of a page that has just been opened: his level is only in the save)
	if _world:
		_world.queue_free()
		await process_frame
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var hunt := Hunt.new()
	var told := PlayCount.told
	_world.add_child(hunt)
	_check(SuiLink.pretend().run["mode"] == "hunt" and SuiLink.pretend().run["level"] == 3, "Sui is told the level he really has (%s)" % SuiLink.pretend().run["level"])
	await _frames(10)
	var story := hunt.story
	var lofi := hunt.lofi
	lofi.mouse_enabled = false
	_check(hunt._on and PlayCount.told == told + 1, "it counts as a run, like the waves in the canyon")
	_check(story != null and story.encounters.is_empty() and story.boss == null and story.get_node_or_null("FirstSteps") == null and story.world.find_children("*", "BossGate", true, false).is_empty(), "the land is there without its enemies, the mammoth and the lessons")
	_check(Growth.level == 3 and Progress.owned.has("vine") and lofi.max_hp == Growth.lofi_health(100) and lofi.hp == lofi.max_hp and Lofi.flasks_full == 2, "his level, what he has bought and his flasks count")
	_check(not Progress.lit.has("camp") and not story.fires["camp"].lit and not story.can_save(), "its fires are cold, and nothing can be saved")
	_check(Hunt.STARTS.all(func(p: Vector2) -> bool: return _on_floor(p) and Ways.free_near(p).is_finite()) and Hunt.STARTS.has(lofi.position), "he begins on open ground (%s)" % lofi.position)
	_check(hunt.alive().is_empty(), "nobody is there yet")
	lofi.invincible = true
	var spots := []
	var badly := []
	for p: Vector2 in Hunt.STARTS + [Vector2(8589, 1045), Vector2(8400, 960), Vector2(8400, 800), Vector2(6000, 2080), Vector2(9040, 1120), Vector2(8240, 800)]:       # (and where the forest is narrow: they used to begin inside the rocks there)
		lofi.global_position = p
		for i in 12:
			var s := hunt.spot()
			spots.append(s)
			if not _on_floor(s) or absf(s.x - p.x) < 1100.0 and absf(s.y - p.y) < 690.0 or Encounter.VILLAGE.has_point(s) or Ways.steps(s, p) < 1:
				badly.append([p, s])
	_check(badly.is_empty(), "they always come from out of sight, on ground that leads to him (%d of %d badly: %s)" % [badly.size(), spots.size(), badly.slice(0, 3)])
	await _frames(2)
	_check(not Ground.clear_way(lofi.get_world_2d().direct_space_state, Vector2(11250, 270), Vector2(11268, 420), 7.0, 4.0), "he can't hide behind the camp's fire, where nobody gets in")
	lofi.global_position = Vector2(14110, -2010)
	hunt._gap = 0.0
	var most := 0
	var came := {}
	for i in 60 * 24:
		await physics_frame
		most = maxi(most, hunt.alive().size())
		for e: Node in hunt.alive():
			came[e.get_instance_id()] = true
	_check(came.size() >= 2 and most <= Hunt.most(hunt.wave()) + 2 and hunt.alive().all(func(e: Node) -> bool: return e.get("target") == lofi), "they come for him, never too many at once (%d so far, %d at once)" % [came.size(), most])
	var near := hunt.alive().filter(func(e: Node2D) -> bool: return e.global_position.distance_to(lofi.global_position) < 700.0)
	_check(near.size() >= 1 and hunt.close_by(), "and find him (%d close by)" % near.size())
	_check(hunt.room.hud.objective.begins_with("Wave 1   0:"), "the wave and his time stand under the map (%s)" % hunt.room.hud.objective)
	var foes: Array = hunt.alive().duplicate()
	for e: Node2D in foes:
		e.call("take_hit", 99, lofi.global_position, Vector2.RIGHT)
		if e.get("shield") != null and e.call("guards"):
			e.call("take_hit", 99, lofi.global_position, Vector2.RIGHT)
	await _frames(5)
	_check(hunt.kills >= 1 and Growth.learned == 0, "whoever he beats counts, but there is no mork in it (%d)" % hunt.kills)
	_check(Hunt.most(1) == 3 and Hunt.most(8) > 5 and Hunt.most(99) == 8, "more and more at once, eight at most")
	_check(Hunt.PARTIES.all(func(p: Array) -> bool: return int(p[0]) >= 1 and int(p[0]) <= 15), "every party has its first wave")
	var was := hunt.foe()
	hunt.t += 200.0
	_check(hunt.foe() >= was + 6, "and stronger ones")
	var at_three := hunt.foe()
	Growth.level = 12
	_check(hunt.foe() == at_three and at_three == 1 + floori(hunt.t / Hunt.WAVE) and at_three == hunt.wave(), "they climb from level 1 whatever his own is, so his level carries him further (%d by now)" % at_three)
	Growth.level = 3
	# a fire
	lofi.hp = 10
	lofi.flasks = 0
	var fire: SaveFire = story.fires["valley"]
	_check(hunt.cold().size() == 3 and hunt.fires_left() == "3 fires left", "there are three cold fires out there")
	fire.kindle()
	await _frames(2)
	_check(lofi.flasks == 2 and lofi.hp >= 10 + int(lofi.max_hp * 0.4), "a fire he lights gives him health and full flasks (%d)" % lofi.hp)
	_check(fire.lit and fire.spent and fire.spot == null and hunt.fires_left() == "2 fires left" and hunt.room.hud.objective.ends_with("2 fires left"), "it burns, but there is nothing more to be had from it (%s)" % hunt.room.hud.objective)
	fire.go_out()
	lofi.hp = 10
	lofi.flasks = 0
	fire.kindle()
	fire.kindle()
	await _frames(2)
	_check(not fire.lit and lofi.hp < 20 and lofi.flasks == 0, "burnt down it is cold for good: nobody lights it again")
	story.fires["camp"].kindle()
	story.fires["snowfield"].kindle()
	await _frames(2)
	_check(hunt.cold().is_empty() and hunt.fires_left() == "No fires left", "and when all of them have burnt there is no more help")
	# the village
	var space := lofi.get_world_2d().direct_space_state
	_check(not Ground.clear_way(space, Vector2(5230, 1610), Vector2(4700, 1610)), "the village's street is barred")
	# the end
	lofi.invincible = false
	lofi._invuln = 0.0
	hunt.t = 125.0
	lofi.take_hit(99999, lofi.global_position + Vector2(50, 0), Vector2.LEFT)
	await create_timer(3.4, true, false, true).timeout
	await _idle(3)
	var page := PauseMenu.trading as HuntPage
	_check(hunt.over and page != null and paused and page.items()[0]["do"] == "again" and page.items()[-1]["do"] == "leave" and Hunt.clock(page.run["time_ms"] / 1000.0) == "2:05", "he falls: the page says how long he held out")
	_check(FileAccess.get_file_as_string(Progress.file) == kept, "and his save is untouched")
	if page:
		PauseMenu.trading = null
		page.free()
	paused = false
	DirAccess.remove_absolute(Hunt.BEST)
	_world.queue_free()
	await process_frame
	await process_frame
	_world = null
	_check(not Progress.locked and not Story.hunting, "afterwards the story is the story again")
	Progress.forget()


func _test_hunt_giants() -> void:
	print("Mammoths in the hunt")
	_release_all()
	Growth.reset()
	Progress.file = "user://test_progress_%d.json" % OS.get_process_id()
	Progress.forget()
	if _world:
		_world.queue_free()
		await process_frame
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	Hunt.from_wave = 14
	var hunt := Hunt.new()
	_world.add_child(hunt)
	await _frames(10)
	Hunt.from_wave = 1
	var lofi := hunt.lofi
	lofi.mouse_enabled = false
	var hold := [-1.0]                                               # (the wave stands still while something is looked at)
	var safe := func() -> void:
		lofi.invincible = true                                       # (whoever has been in the lake is not any more: so every step anew)
		if hold[0] >= 0.0:
			hunt.t = hold[0]
	physics_frame.connect(safe)
	_check([14, 15, 16, 17, 19, 21, 60].map(func(n: int) -> int: return Hunt.giants(n)) == [0, 1, 1, 2, 3, 4, 4], "none before wave 15, then one, and every second wave one more, four at the most")
	# their ground
	var open := Ways.field_at(Vector2(15400, 640))
	var wide := Ways.wide_spots(open)
	_check(open > 0 and Ways.field_at(Vector2(14000, -2010)) == open and Ways.fields().size() >= 3 and wide.size() > 1500, "the whole open land hangs together for them (%d places to turn round)" % wide.size())
	var odd := wide.filter(func(p: Vector2) -> bool: return not (_on_floor(p) or _on_floor(p + Vector2(0.37, 0.21))) or Encounter.VILLAGE.has_point(p))      # (a spot exactly level with a corner of a wall fools the engine's own check)
	_check(odd.is_empty(), "none of it in the rocks or in the village (%s: %s)" % [odd.slice(0, 6), _world.get_child(0).find_child("Walls", true, false).get_children().filter(func(c: Node) -> bool: return not odd.is_empty() and c is CollisionPolygon2D and Geometry2D.is_point_in_polygon(odd[0], (c as CollisionPolygon2D).polygon)).map(func(c: Node) -> String: return c.name)])
	_check(Ways.field_at(Vector2(8400, 960)) == 0 and Ways.room_near(Vector2(8400, 960)).is_finite(), "the forest path is too narrow for them")
	# the first one
	var at := Vector2(14000, -2010)
	lofi.global_position = at
	hunt._gap = 9999.0
	hunt._line.clear()
	await _frames(120)
	_check(hunt.wave() == 14 and hunt.the_giants().is_empty() and hunt._asked, "in wave 14 none is there, but its drawings are on the way")
	hold[0] = 14.0 * Hunt.WAVE + 0.1
	await _frames(40)
	var up := hunt.the_giants()
	_check(up.size() == 1, "wave 15: the first mammoth")
	if up.is_empty():
		return
	var m: Mammoth = up[0]
	_check((absf(m.global_position.x - at.x) > 1100.0 or absf(m.global_position.y - at.y) > 800.0) and Ways.field_at(m.global_position) == open and m.get_meta("level") == 15 and hunt.room.hud._feed.any(func(f: Dictionary) -> bool: return str(f["text"]).contains("mammoth")), "out of his sight, on its ground, as strong as the wave, and he is told")
	# it finds its way to him, wherever he goes
	var off := 0
	var ways := []
	for pair: Array in [[Vector2(12500, -3900), Vector2(14400, -2500)], [Vector2(17600, -4200), Vector2(17300, -2300)], [Vector2(12300, -300), Vector2(17300, 900)], [Vector2(17900, 500), Vector2(14000, -2010)], [Vector2(16700, -2300), Vector2(17500, 900)], [Vector2(13500, -1500), Vector2(12100, -3000)]]:
		m.global_position = Ways.room_near(pair[0], open)
		m.hp = m.max_hp
		m._go(Mammoth.S.STALK)
		m.face(m.global_position - (pair[1] as Vector2))            # (it looks away from him: it has to turn round)
		lofi.global_position = Ways.free_near(pair[1])
		var long: float = hunt.herd.left(m, lofi.global_position)
		var took := -1.0
		for i in 60 * 22:
			hunt._behind.clear()                                     # (it has to come on its own feet)
			await physics_frame
			off += int(Ways.field_at(m.global_position) == 0)
			if m._to().length() < 1100.0 and m._free_way():
				took = i / 60.0
				break
		ways.append([roundi(long), snappedf(took, 0.1)])
	_check(ways.all(func(w: Array) -> bool: return float(w[1]) >= 0.0), "from anywhere it comes round the rocks to him ([floor px, seconds] %s)" % [ways])
	var struck := false
	for i in 60 * 14:
		await physics_frame
		off += int(Ways.field_at(m.global_position) == 0)
		struck = struck or m.state in [Mammoth.S.TUSK, Mammoth.S.CHARGE, Mammoth.S.TOSS, Mammoth.S.STOMP]
	_check(struck and off == 0, "there it strikes, and it never stands in the rocks (%d steps)" % off)
	_check(hunt.room.wide < 0.9 and hunt.room.get_node("FoeTags").tag(m)["bar"], "the camera sits further back, and its health stands over it (%s, %s, %s, %s, over %s)" % [hunt.room.wide, hunt.room.get_node("FoeTags").tag(m), m._to().length(), hunt._on, hunt.over])
	# he gets away
	var hurt := m.hp - 7
	m.hp = hurt
	m._go(Mammoth.S.STALK)
	lofi.global_position = Vector2(5900, 1560)
	await _frames(60 * 6)
	_check(Ways.field_at(m.global_position) == hunt._his_field() and Ways.field_at(m.global_position) != open and m.hp == hurt, "he has got away to the snowfield: it picks up his trail there, as hurt as it was (%s in %d, his %d, state %d, lost %s, spot %s)" % [m.global_position, Ways.field_at(m.global_position), hunt._his_field(), m.state, hunt._behind, hunt.giant_spot()])
	lofi.global_position = Vector2(8400, 960)
	await _frames(60 * 3)
	_check(is_instance_valid(m) and Ways.field_at(m.global_position) > 0, "into the forest it can't follow him")
	lofi.global_position = Vector2(9065, 875)                        # (still in the forest, not far from where it ends)
	m.global_position = Ways.room_near(lofi.global_position)
	await _frames(20)
	var waits := [Mammoth._floor(m.global_position - lofi.global_position).length(), hunt._giants_near]
	lofi.global_position = at
	m.global_position = Ways.room_near(at + Vector2(900, 100))
	await _frames(20)
	_check(waits[0] < 2000.0 and waits[1] == 0 and hunt._giants_near == 1, "one that waits at its edge doesn't keep the others away from him, one that can get at him does (%s, %d)" % [waits, hunt._giants_near])
	# beaten, and more of them
	lofi.global_position = at
	await _frames(60 * 4)
	var before := hunt.kills
	m._go(Mammoth.S.STALK)
	m.take_hit(9999, lofi.global_position, Vector2.RIGHT)
	await _frames(4)
	_check(hunt.kills == before + 1 and hunt.the_giants().is_empty() and Growth.learned == 0, "beaten it counts like the others")
	hold[0] = 20.0 * Hunt.WAVE + 0.1
	var seen := 0
	var both := 0
	var struck_at := {}
	var was_in := {}
	hunt._giant_t = 0.0
	for i in 60 * 40:
		if i % 60 == 0:
			hunt._giant_t = minf(hunt._giant_t, 1.0)
		await physics_frame
		up = hunt.the_giants()
		seen = maxi(seen, up.size())
		both = maxi(both, up.filter(func(g: Mammoth) -> bool: return g.state in [Mammoth.S.TUSK, Mammoth.S.CHARGE, Mammoth.S.TOSS] or g.state == Mammoth.S.STOMP and not g._landed).size())
		for g: Mammoth in up:
			struck_at[g.state] = int(struck_at.get(g.state, 0)) + int(was_in.get(g, -1) != g.state)
			was_in[g] = g.state
	var blows: int = [Mammoth.S.TUSK, Mammoth.S.CHARGE, Mammoth.S.STOMP].reduce(func(n: int, s: int) -> int: return n + int(struck_at.get(s, 0)), 0)
	_check(seen == 4 and both == 1 and blows >= 12, "wave 21: four of them, one blow at a time, but one after another (%d, %d, %d blows in 40 s)" % [seen, both, blows])
	_check(up.all(func(g: Mammoth) -> bool: return up.all(func(o: Mammoth) -> bool: return o == g or Mammoth._floor(o.global_position - g.global_position).length() > 500.0)), "none of them stands in another")
	var close := up.filter(func(g: Mammoth) -> bool: return g._to().length() < 1700.0).size()
	_check(close >= 3, "they come up from different sides (%d close by)" % close)
	# the lake: it walks over the ice, and goes in where that breaks under it
	for g: Mammoth in up.slice(1):
		hunt.herd.leave(g)
		g.queue_free()
	hunt._giant_t = 999.0
	m = up[0]
	lofi.global_position = Vector2(14700, 1390)
	var lake: IcePatch = get_nodes_in_group("ice").filter(func(n: Node) -> bool: return n is IcePatch and (n as IcePatch).box.has_point(Vector2(14700, 900)))[0]
	for i in 600:
		if lake.is_ice(Vector2(14731, 892)):                        # (its picture has to come first)
			break
		await physics_frame
	m.global_position = Vector2(14700, 900)
	m._go(Mammoth.S.OPEN)
	m._open_for = 30.0
	await _frames(20)
	_check(Ways.field_at(Vector2(14700, 900)) > 0, "the ice of the lake is ground for it")
	before = hunt.kills
	for i in 60 * 5:
		if i % 10 == 0:
			lake.storm(Vector2(14700, 900), 200.0)
		if not is_instance_valid(m) or m.hp <= 0:
			break
		await physics_frame
	_check(m.hp <= 0 and hunt.kills == before + 1 and lake.gone.size() > 0, "the ice breaks under it, and it goes in and counts as beaten")
	_check(Ways.field_at(Vector2(14700, 900)) == 0 and Ways.big_way(Ways.room_near(Vector2(12300, -300), open), Ways.room_near(Vector2(17300, 900), open)).size() > 10, "open water is no ground any more, and the others find a way round it")
	await _frames(60 * 6)
	_check(not is_instance_valid(m), "and the lake keeps it")
	physics_frame.disconnect(safe)
	_world.queue_free()
	await process_frame
	await process_frame
	_world = null
	_check(Ways.field_at(Vector2(14700, 900)) > 0, "for the next hunt it is frozen over again")
	Progress.forget()


func _test_map_and_profile() -> void:
	print("The map and Lofi's page")
	Growth.reset()
	var lofi := await _on_road(Vector2(5500, 1650))
	var story := _story()
	for e in story.encounters:
		e.set_physics_process(false)
	Seen.reset()
	await _idle(40)
	_check(Seen.at(Vector2(5500, 1650)) and not Seen.at(Vector2(9000, 800)) and Seen.share(Rect2(4960, 384, 1790, 2048)) > 0.4, "what he sees of the land stays on the map (%.2f of the snowfield)" % Seen.share(Rect2(4960, 384, 1790, 2048)))
	var kept := Seen.text()
	Progress.save()
	Seen.reset()
	_check(not Seen.at(Vector2(5500, 1650)) and Progress.restore() and Seen.text() == kept and Seen.at(Vector2(5500, 1650)) and kept.length() < 200, "and in the save (%d letters)" % kept.length())
	PauseMenu.ensure(self)
	await _idle(2)
	var menu := PauseMenu.instance()
	var key := func(code: Key) -> void:
		for down in [true, false]:
			var k := InputEventKey.new()
			k.physical_keycode = code
			k.keycode = code
			k.pressed = down
			Input.parse_input_event(k)
			await _idle(2)
	await key.call(KEY_M)
	_check(PauseMenu.is_open() and paused and menu.tab == "map" and menu._map != null, "M opens the map")
	var page: MapPage = menu._map
	if page == null:
		menu.close()
		return
	await _idle(3)
	var w := page.window()
	var on := page.to_screen(lofi.global_position)
	_check(w.has_point(on) and absf((on.x - w.position.x) / w.size.x - (lofi.global_position.x - MapPage.WORLD.position.x) / MapPage.WORLD.size.x) < 0.01, "he stands on it where he is (%s in %s)" % [on, w])
	_check(page.get_viewport_rect().encloses(w) and w.size.x / w.size.y > 2.1, "the whole sheet is on the screen")
	menu.activate()
	await create_timer(0.7, true).timeout
	_check(page.closer and page._k > 2.6 and page.window().has_point(page.to_screen(lofi.global_position)), "one press brings it closer, round him")
	var was := page._at
	Input.action_press("move_right")
	await create_timer(0.3, true).timeout
	Input.action_release("move_right")
	_check(page._at.x > was.x + 300.0, "and it can be moved (%.0f px)" % (page._at.x - was.x))
	menu.next_tab(1)
	await _idle(3)
	_check(menu.tab == "lofi" and menu._map == null, "beside it is his own page, and the map is put away")
	var value := func(name: String) -> String:
		var r: Array = menu.items().filter(func(x: Dictionary) -> bool: return x["name"] == name)
		return "" if r.is_empty() else str(r[0]["keys"][0]).trim_prefix("~")
	_check(value.call("Level") == "1" and value.call("Health") == "100 of 100" and value.call("Swing") == "10" and value.call("Slam") == "30" and value.call("Flask") == "2 of 2" and value.call("Vines") == "", "level, health, what his blows take, flasks (%s)" % [menu.items().map(func(x: Dictionary) -> String: return "%s %s" % [x["name"], x["keys"][0]])])
	Growth.level = 6
	Progress.owned["vine"] = true
	story.grow()
	_check(value.call("Swing") == "15" and value.call("Slam") == "45" and value.call("Health") == "160 of 160" and value.call("Vines") == "2 x 15", "at level 6 all of it has grown")
	menu.close()
	await _idle(2)
	_check(not PauseMenu.is_open() and not paused and menu._map == null, "and back to the game")
	# on a phone: a tap on the small map, beside the pause button
	var pad := TouchControls.instance()
	var on_phone := pad.mobile
	pad.mobile = true
	for down in [true, false]:
		var tap := InputEventScreenTouch.new()
		tap.index = 0
		tap.position = StoryHud.phone_map(root.get_visible_rect().size).get_center()
		tap.pressed = down
		pad._input(tap)
		await _idle(2)
	_check(PauseMenu.is_open() and menu.tab == "map" and menu._map != null and pad._touches.is_empty(), "a tap on the small map opens the big one")
	menu.close()
	pad._set_shown(false)
	pad.mobile = on_phone
	await _idle(2)
	Growth.reset()
	Progress.owned = {}
	# a game from before there was a map
	Seen.reset()
	Progress.lit["valley"] = true
	story.carry_on()
	_check(Seen.at(Vector2(14110, -2010)) and Seen.at(Vector2(1500, 1500)) and not Seen.at(Vector2(18000, 1000)), "an older game knows the village and the land round its fires")
	Progress.forget()


## What he gets for a beaten enemy flies to him in green lights, and his number counts up as they arrive.
func _test_points() -> void:
	print("Points on their way")
	var flow: Script = load("res://scripts/fx/points_flow.gd")
	flow.set("coming", 0.0)
	Growth.reset()
	var lofi := await _on_road(Vector2(7250, 1010))
	var story := _story()
	lofi.invincible = true
	await _frames(20)
	var hud := (_world.get_child(0) as Room).hud
	var wolf := story.encounters[0].living[0]
	wolf.take_hit(99, lofi.global_position, Vector2.RIGHT)
	await _frames(12)
	var lights := story.world.get_children().filter(func(n: Node) -> bool: return n.is_in_group("way_light") and n.get("worth") != null)
	_check(lights.size() == 1 and lights[0]._lights.size() >= 8 and Growth.learned == 15 and float(flow.get("coming")) > 14.9 and roundi(hud._counted) == 0, "a wolf falls: its lights rise, the points are on their way (%.0f)" % flow.get("coming"))
	lofi.global_position += Vector2(-260, 120)
	await _frames(100)
	_check(float(flow.get("coming")) < 9.0, "they follow him wherever he goes")
	await _frames(110)
	_check(float(flow.get("coming")) < 0.01 and roundi(hud._counted) == 15 and not is_instance_valid(lights[0]), "all of them have gone into him, and his points say 15 (%.1f)" % hud._counted)
	Growth.reset()
	Progress.forget()


## Through the cleft at the end of the trail into the Bone Canyon, as he does it: one press, dark, and he stands in there.
func _into_canyon(lofi: Lofi, gate: BossGate) -> void:
	lofi.global_position = gate.back
	await _frames(4)
	gate.land.ready_to_load = true
	gate.enter()
	await _until_free(gate.story)


## Until the screen is light again.
func _until_free(story: Story) -> void:
	for i in 200:
		await physics_frame
		if not story.busy and i > 10:
			return
		if story.boss and story.boss.scene:                      # (the scene keeps it busy)
			return


## The mammoth has a canyon of its own, and a cleft leads there.
func _test_arena() -> void:
	print("The Bone Canyon")
	BossFight.blind = true
	Growth.reset()
	var lofi := await _on_road(Vector2(17900, -4420))
	var story := _story()
	for e in story.encounters:
		e.set_physics_process(false)
	var gate := story.get_children().filter(func(n: Node) -> bool: return n is BossGate)[0] as BossGate
	Progress.last_fire = "snowfield"
	Progress.met["mammoth"] = true
	await _frames(10)
	_check(story.boss.gate == gate and story.boss.who == null and not gate.spot.near, "it waits in its canyon, out of sight")
	_check(gate.has_node("WayIn") and (gate.get_node("WayIn") as Sprite2D).texture != null, "the painted cleft stands at the end of the trail")
	lofi.global_position = gate.back
	await _frames(4)
	_check(gate.spot.near and gate.spot._label.text.contains("Go in"), "one button there lets him in (%s)" % gate.spot._label.text)
	await _into_canyon(lofi, gate)
	_check(gate.here(lofi.global_position) and lofi.global_position.distance_to(gate.inside) < 60.0, "dark, and he stands in there (%s)" % lofi.global_position)
	await _frames(60)
	_check(story.boss.fighting and story.boss.who != null and story.hunted() and not gate.out.near, "the fight begins at once, and there is no way out")
	_check(story._place == "The Bone Canyon" and story.room.hud.map_texture == load("res://art/ui/hud/map_arena.webp"), "the plate says where he is (%s), and the canyon has its own map" % story._place)
	# the rocks hold him in
	lofi.invincible = true
	var left := 0
	for way: Array in [["move_left"], ["move_left", "move_down"], ["move_left", "move_up"], ["move_down"], ["move_right", "move_down"], ["move_right"], ["move_right", "move_up"], ["move_up"]]:
		lofi.global_position = Vector2(22600, -4500)
		for a: String in way:
			Input.action_press(a)
		for i in 330:
			await physics_frame
			if not Geometry2D.is_point_in_polygon(lofi.global_position, gate.walls):
				left += 1
		_release_all()
	_check(left == 0, "its rocks hold him in, whichever way he runs (%d)" % left)
	# and its own place holds the mammoth, whatever it does there
	var m := story.boss.who
	_check(m.ring.size() > 10 and m._held(m.global_position) == m.global_position and Geometry2D.is_point_in_polygon(Vector2(23200, -4600), m.ring) and not Geometry2D.is_point_in_polygon(gate.inside, m.ring), "it has its ground, well away from the rocks (%d corners)" % m.ring.size())
	var out := 0
	var crashed := 0
	var ran := 0
	for from: Array in [[Vector2(22100, -4600), Vector2(21400, -4640)], [Vector2(23700, -4700), Vector2(24420, -4700)], [Vector2(22900, -4500), Vector2(22700, -5500)], [Vector2(23000, -4700), Vector2(23200, -3720)], [Vector2(22400, -4900), Vector2(24300, -5100)]]:
		m._go(Mammoth.S.STALK)
		m.global_position = from[0]
		lofi.global_position = from[1]
		m.face(lofi.global_position - m.global_position)
		m._cool = 99.0
		m._begin("run")
		ran += 1
		for i in 260:
			await physics_frame
			if not Geometry2D.is_point_in_polygon(m.global_position, gate.walls) or m.global_position.distance_to(m._held(m.global_position)) > 1.0:
				out += 1
			if m.state == Mammoth.S.CHARGE and m._to().length() < Mammoth.TUSKS + 60.0:      # he steps aside at the last moment
				lofi.global_position += Mammoth._screen(m._dir.orthogonal()) * 24.0
			if m.state == Mammoth.S.FLINCH and m._open_after > 2.0:
				crashed += 1
				break
			if m.state == Mammoth.S.OPEN:
				break
	_check(out == 0, "%d charges at him with the rocks behind him: it never leaves its ground (%d)" % [ran, out])
	_check(crashed >= 1, "who steps aside too late for it to brake lets it run into the rocks (%d of %d)" % [crashed, ran])
	# he falls
	lofi.invincible = false
	lofi._invuln = 0.0
	lofi.take_hit(9999, lofi.global_position + Vector2(50, 0), Vector2.LEFT)
	await create_timer(4.2, true, false, true).timeout
	await _frames(20)
	_check(not gate.here(lofi.global_position) and lofi.hp == lofi.max_hp and story.boss.who == null and not story.boss.fighting, "he falls in there: he wakes at his fire, and it waits again")
	await _into_canyon(lofi, gate)
	await _frames(40)
	story.boss.who.take_hit(99999, lofi.global_position, Vector2.RIGHT)
	await _frames(30)
	_check(story.boss.beaten() and not story.boss.fighting, "beaten")
	lofi.global_position = gate.inside
	await _frames(6)
	_check(gate.out.near, "now the cleft leads back")
	gate.leave()
	await _until_free(story)
	_check(lofi.global_position.distance_to(gate.back) < 60.0, "and he is outside again")
	BossFight.blind = false
	Progress.forget()
	Growth.reset()


## From fire to fire and from stone to stone.
func _test_travel() -> void:
	print("Travelling")
	var lofi := await _on_road(Vector2(6215, 1590))
	var story := _story()
	for e in story.encounters:
		e.set_physics_process(false)                    # nobody hunts him meanwhile
	story.encounters[0].beaten = {0: true}
	var first: SaveFire = story.fires["snowfield"]
	first.kindle()
	Progress.last_fire = "snowfield"
	Growth.learned = 60
	story.fires["village"].lit = false
	story.at_the_fire(first)
	var page := PauseMenu.trading as FirePage
	var row: Dictionary = page.items()[2]
	_check(row["name"] == "Travel" and row["off"], "with one fire burning there is nowhere to travel yet")
	page.close()
	story.fires["village"].lit = true
	story.fires["camp"].kindle()
	lofi.hp = 40
	var hour := DayNight.hour
	story.at_the_fire(first)
	page = PauseMenu.trading as FirePage
	page.focus = 2
	page.activate()
	await process_frame
	var there := PauseMenu.trading as TravelPage
	_check(there != null and paused and there.items().map(func(r: Dictionary) -> String: return r["name"]) == ["The chief's fire", "The hunter's camp"] and there.items()[1]["keys"] == ["~The Hunter's Camp"], "at a burning fire he can choose every other fire he has lit")
	there.back()
	await process_frame
	_check(PauseMenu.trading is FirePage and paused, "and back out to the fire")
	page = PauseMenu.trading as FirePage
	page.focus = 2
	page.activate()
	await process_frame
	there = PauseMenu.trading as TravelPage
	there.focus = 1
	there.activate()
	for i in 400:
		await physics_frame
		if not story.busy and i > 10:
			break
	var camp: SaveFire = story.fires["camp"]
	_check(lofi.global_position.distance_to(camp.stand) < 40.0 and not paused and not lofi.resting, "he stands beside the hunter's fire (%s)" % lofi.global_position)
	_check(lofi.hp >= 40 and lofi.hp < 60 and absf(DayNight.hour - hour) < 0.3 and not story.encounters[0].beaten.has(0), "it is no rest: no healing, no time; but everyone he has beaten is back")
	_check(Progress.last_fire == "camp" and _on_floor(lofi.global_position), "and there he wakes if he falls")
	var tile: Dictionary = (_world.get_child(0).get_node("Road") as Outland).tiles[2]
	var under := (tile["holder"] as Node2D).get_node("Plate").get_children().filter(func(p: Sprite2D) -> bool: return Rect2(p.global_position, p.get_rect().size).grow(500.0).has_point(lofi.global_position))
	_check(tile["loaded"] and under.size() >= 6, "the land there is in its place (%d parts round him, %d pieces)" % [under.size(), (tile["standing"] as Node2D).get_child_count()])
	# the stones
	var street: RuneStone = story.stones["village_street"]
	var lake: RuneStone = story.stones["lake"]
	for s: RuneStone in [street, lake]:
		_check(_on_floor(s.stand) and s.stand.distance_to(s.global_position) < 130.0, "%s: he can stand before it" % s.title)
	var near := INF
	for e in story.encounters:
		for w: Dictionary in e.who:
			near = minf(near, (w["at"] as Vector2).distance_to(lake.global_position))
	_check(near > 850.0, "nobody waits close to the stone by the lake (%.0f px)" % near)
	lofi.global_position = lake.stand
	(_world.get_child(0).get_node("OpenLand") as Outland).look(lofi.global_position, true)
	await _frames(80)
	_check(lake.is_awake() and lake.wake > 0.9 and Progress.stones.has("lake") and not street.is_awake(), "walking up to the stone by the lake wakes it")
	story.at_the_stone(lake)
	there = PauseMenu.trading as TravelPage
	_check(there.items().size() == 1 and there.items()[0]["off"], "with no other stone awake it can't take him anywhere")
	there.close()
	Progress.stones["village_street"] = true
	story.at_the_stone(lake)
	there = PauseMenu.trading as TravelPage
	_check(there.items().map(func(r: Dictionary) -> String: return r["name"]) == ["The village stone"], "two awake: it takes him to the other one, and there is no levelling up here (%s)" % [there.items().map(func(r: Dictionary) -> String: return r["name"])])
	there.activate()
	for i in 400:
		await physics_frame
		if not story.busy and i > 10:
			break
	_check(lofi.global_position.distance_to(street.stand) < 40.0 and Progress.last_fire == "camp", "and he stands before the village's stone, but falls back to his fire")
	Progress.stones = {}
	_check(Progress.restore() and Progress.stones.has("lake") and Progress.stones.has("village_street"), "the save remembers the stones")
	# not in the middle of a hunt
	story.encounters[1].set_physics_process(true)
	lofi.global_position = story.encounters[1].who[0]["at"] + Vector2(150, 0)
	lofi.invincible = true
	await _frames(40)
	story.at_the_stone(street)
	_check(story.hunted() and not PauseMenu.is_open(), "nobody travels away from a hunt")
	Progress.forget()


func _test_fires() -> void:
	print("Save fires")
	var lofi := await _on_road(Vector2(6215, 1590))
	var story := _story()
	var fire: SaveFire = story.fires["snowfield"]
	for e in story.encounters:                         # nobody interrupts this one
		e.beaten = {0: true, 1: true, 2: true, 3: true}
		e._leave()
	await process_frame
	await process_frame
	_check(fire.spot.near and fire.spot.word == "Light the fire" and not fire.lit, "the old ring in the snowfield is cold and can be lit")
	Input.action_press("interact")
	await process_frame
	Input.action_release("interact")
	await process_frame
	_check(fire.lit and fire.has_node("Fire") and fire.spot.word == "Rest" and Progress.lit.has("snowfield"), "he lights it")
	lofi.hp = 20
	Growth.learned = 60
	DayNight.hour = 9.0
	Input.action_press("interact")
	await process_frame
	Input.action_release("interact")
	await process_frame
	var page := PauseMenu.trading as FirePage
	_check(page != null and paused and page.items()[0]["name"] == "Rest" and page.items()[1]["keys"] == ["~45 mork"] and not page.items()[1]["off"], "at a burning fire he can rest or spend his points")
	page.focus = 1
	story.encounters[3].beaten = {0: true}
	page.activate()
	_check(story.encounters[3].beaten.is_empty(), "levelling up brings back everyone he has beaten")
	_check(Growth.level == 2 and Growth.learned == 15 and lofi.max_hp > 100 and lofi.hp == lofi.max_hp and page.items()[1]["off"], "a level stronger for 45 mork, and whole again (%d of %d)" % [lofi.hp, lofi.max_hp])
	lofi.hp = 20
	page.focus = 0
	page.activate()
	await _frames(20)
	Input.action_press("move_left")
	await _frames(20)
	Input.action_release("move_left")
	_check(story.busy and lofi.global_position.distance_to(Vector2(6215, 1590)) < 30.0, "resting: the picture goes dark and he stays put")
	await _frames(110)
	_check(not story.busy and lofi.hp == lofi.max_hp and Growth.level == 2 and not PauseMenu.is_open() and not paused, "rested: full health (%d of %d)" % [lofi.hp, lofi.max_hp])
	_check(absf(DayNight.hour - 15.0) < 0.2, "and six hours have gone by (%.1f)" % DayNight.hour)
	DayNight.hour = 14.0
	DayNight.sleep()
	_check(DayNight.hour == 7.0 and DayNight.word() == "morning", "a rest that would end in the dark goes on until the morning")
	DayNight.hour = 2.0
	DayNight.sleep()
	_check(DayNight.hour == 8.0, "at night too it is six hours at least")
	_check(story.encounters[0].living.size() == 1, "and the wolf is back")
	Progress.lit = {}
	Progress.last_fire = ""
	Growth.reset()
	_check(Progress.restore() and Progress.last_fire == "snowfield" and Growth.level == 2 and Progress.lit.has("snowfield"), "it was saved, and can be read back")
	var gap := INF
	var ids: Array = story.fires.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			gap = minf(gap, (story.fires[ids[i]] as Node2D).global_position.distance_to((story.fires[ids[j]] as Node2D).global_position))
	var close := INF
	for e in story.encounters:
		for w: Dictionary in e.who:
			for f: SaveFire in story.fires.values():
				close = minf(close, f.global_position.distance_to(w["at"]))
	_check(close > 1200.0, "no enemy waits near a fire (the closest %.0f px away)" % close)
	story.encounters[0].rouse()
	story.encounters[0].living[0].global_position = fire.global_position + Vector2(-500, 0)
	var level := Growth.level
	story.rest(fire)
	_check(not story.busy and story.hunted() and Growth.level == level, "and he can't rest while they hunt him")
	story.encounters[0].living[0].queue_free()
	await _frames(3)
	lofi.hp = 30
	var light := 0.0
	story.rest(fire)
	for i in 240:
		await _frames(1)
		light = maxf(light, lofi.aura.shine())
	_check(not story.busy and lofi.hp == lofi.max_hp and light > 0.95, "rested: whole again, in the healing light (%.2f)" % light)
	_check(gap > 3500.0, "no two save fires are near each other (closest %.0f px, a screen is about 2060)" % gap)
	Progress.forget()


## The pause menu's Game page and what a save remembers.
func _test_saving() -> void:
	print("Saving from the pause menu")
	var lofi := await _on_road(Vector2(5900, 1560))
	var story := _story()
	var pack := story.encounters[0]
	PauseMenu.ensure(self)
	await _idle(2)
	var pm := PauseMenu.instance()
	var row := func(what: String) -> int: return pm.items().find_custom(func(r: Dictionary) -> bool: return r["do"] == what)
	var press := func(what: String) -> void:
		pm.focus = row.call(what)
		pm.activate()
	await _frames(20)
	pack.rouse()
	pack.living[0].global_position = lofi.global_position + Vector2(-500, 0)
	PauseMenu.open(self)
	_check(pm.tab == "game" and pm.items().map(func(r: Dictionary) -> String: return r["do"]) == ["resume", "save", "fire", "leave"], "Resume, Save, Back to the last fire, Main menu")
	press.call("save")
	_check(not Progress.has_save() and pm.items()[1]["off"] and pm.items()[2]["off"], "while he is hunted he can't save, nor get away to the fire")
	press.call("leave")
	_check(PauseMenu.is_open() and str(pm.items()[3]["name"]).begins_with("Leave?"), "and leaving asks first, because that part would be lost")
	pm.set_tab("controls")
	pm.set_tab("game")
	_check(pm.items()[3]["name"] == "Main menu", "it forgets that when he looks at something else")
	pm.close()
	for w: DireWolf in pack.living.duplicate():
		w.take_hit(99, lofi.global_position, Vector2.RIGHT)
	await _frames(10)
	_check(pack.cleared() and Progress.has_save() and Progress.here.get("beaten", {}).has(str(pack.name)), "a beaten pack is saved by itself")
	lofi.global_position = Vector2(6100, 1400)
	lofi.hp = 61
	Progress.lit["snowfield"] = true
	PauseMenu.open(self)
	press.call("save")
	_check(PauseMenu.is_open() and pm.items()[1]["name"] == "Saved", "Save says that it is saved")
	var full := PretendPage.new()                      # the browser's storage is full
	full.safe = ""
	SaveLink.pretend = full
	press.call("save")
	_check(pm.items()[1]["name"] == "Not saved" and full.given.size() == 1, "and says so when it could not be saved")
	SaveLink.pretend = null
	pm.focus = row.call("resume")
	await _pad(JOY_BUTTON_A)
	await _frames(6)
	_check(not PauseMenu.is_open() and not paused and lofi.state == Lofi.State.IDLE and lofi.global_position.distance_to(Vector2(6100, 1400)) < 5.0, "A on the controller resumes, and does not flash step")
	await _pad(JOY_BUTTON_START)
	_check(PauseMenu.is_open() and pm.tab == "game", "Start opens the menu")
	await _pad(JOY_BUTTON_B)
	await _frames(6)
	_check(not PauseMenu.is_open() and lofi.state == Lofi.State.IDLE, "B goes back, and does not roll")
	PauseMenu.open(self)
	pm.focus = row.call("resume")
	Input.action_press("attack")                      # X chooses too
	pm.activate()
	await _frames(6)
	_check(not PauseMenu.is_open() and not paused and lofi.state != Lofi.State.ATTACK, "Resume goes on, and the button that chose it is no swing")
	Input.action_release("attack")
	await _frames(2)
	Input.action_press("attack")
	await _frames(3)
	_check(lofi.state == Lofi.State.ATTACK, "the next press is")
	Input.action_release("attack")
	await _frames(90)
	var learned := Growth.learned
	lofi.global_position = Vector2(1300, 1700)
	lofi.hp = 100
	story.everyone_back()
	Progress.reset()
	_check(Progress.restore(), "later the save can be read")
	story.carry_on()
	await _frames(10)
	_check(lofi.global_position.distance_to(Vector2(6100, 1400)) < 5.0 and lofi.hp == 61 and Growth.learned == learned and learned == 15, "Continue: he stands where he stood, as he was (%s, %d)" % [lofi.global_position, lofi.hp])
	_check(pack.living.is_empty() and pack.cleared() and story.fires["snowfield"].lit, "the pack he beat stays beaten, the fire he lit burns")
	Progress.here["at"] = [5100.0, -400.0]
	Progress.last_fire = "snowfield"
	story.carry_on()
	_check(lofi.global_position.distance_to(story.fires["snowfield"].stand) < 5.0 and lofi.hp == lofi.max_hp, "a spot that is no floor any more: he wakes at his fire instead")
	lofi.global_position = Vector2(5700, 1500)
	PauseMenu.open(self)
	press.call("fire")
	_check(PauseMenu.is_open(), "Back to the last fire asks first")
	press.call("fire")
	for i in 600:
		if not story.busy:
			break
		await physics_frame
	_check(not paused and not lofi.resting and lofi.global_position.distance_to(story.fires["snowfield"].stand) < 40.0, "then he wakes there")
	await _frames(10)
	_check(not pack.cleared() and not Progress.here.has("at"), "and the wolf he beat is back, as after every travelling")
	Progress.forget()


## A save has to survive every update. tests/old_saves/ holds a real save of every version since
## 23 Dec, as the game of that day wrote it. Each is opened as it is, and once more with everything in it that a save of that day could hold.
func _test_old_saves() -> void:
	print("Saves of older versions")
	_check(str(ProjectSettings.get_setting("application/config/name")) == "Lofi: Desolation of Snowmother" and not ProjectSettings.get_setting("application/config/use_custom_user_dir", false)
		and Progress.FILE == "user://progress.json", "the browser's folder is called after the project: with another name every saved game would be gone")
	_check([Hunt.BEST, FirstSteps.FILE, SurvivalTips.FILE, Music.KEEP, Sound.KEEP, HitNumber.KEEP, TouchLayout.FILE].all(func(f: String) -> bool: return f.trim_prefix("user://") in SaveLink.MORE), "and the smaller files are all among those that go along")
	var lofi := await _on_road(Vector2(5900, 1560))
	var story := _story()
	var full := {"lit": ["snowfield", "camp"], "last_fire": "camp", "level": 7, "learned": 33, "fangs": 120, "owned": ["vine"], "sparred": 2, "opened": ["gate_ice"], "stones": ["village_street", "lake"],
		"met": ["mammoth"], "done": {"mammoth": [21000.0, -5000.0, 1.0]}, "told": ["begun", "called", "training", "sent", "chief", "child", "merchant", "out"]}
	var bad := []
	var files := DirAccess.get_files_at("res://tests/old_saves")
	for name in files:
		var raw := FileAccess.get_file_as_string("res://tests/old_saves/" + name)
		for rich in [false, true]:
			var was := Progress.read(raw)
			for k: String in full if rich else {}:
				if was.has(k):                                    # (only what a save of that day had)
					was[k] = full[k]
			var f := FileAccess.open(Progress.file, FileAccess.WRITE)
			f.store_string(JSON.stringify(was) if rich else raw)
			f.close()
			Progress.reset()
			Growth.level = 1
			lofi.global_position = Vector2(1500, 1700)
			SaveLink.meet()
			if not (Progress.has_save() and Progress.restore()):
				bad.append(name + ": can't be read")
				continue
			story.carry_on()
			await _frames(2)
			var h: Dictionary = was["here"] if was.get("here") is Dictionary else {}
			var spot: Vector2 = Vector2(h["at"][0], h["at"][1]) if h.has("at") else Vector2.INF
			if spot.is_finite() and story.on_floor(spot) and lofi.global_position.distance_to(spot) > 8.0:
				bad.append("%s: he stands at %s, not at %s" % [name, lofi.global_position, spot])
			if not story.on_floor(lofi.global_position):
				bad.append("%s: he stands in the rocks" % name)
			for id: String in was["lit"]:
				if story.fires.has(id) and not story.fires[id].lit:
					bad.append("%s: the fire %s is out" % [name, id])
			for who: String in h.get("beaten", {}):
				for e in story.encounters:
					if str(e.name) == who and e.beaten.is_empty() and not (h["beaten"][who] as Array).is_empty() and not h.has("hands"):
						bad.append("%s: %s are back" % [name, who])
			for e in story.encounters:
				e.calm()                                          # (some of them were saved beside a wolf, and he can't be saved while it hunts him)
			story.save_here()
			var now := Progress.read(Progress.text())
			if int(now.get("v", 0)) != Progress.VERSION or int(now.get("at", 0)) < 1_700_000_000_000:
				bad.append("%s: written anew without its moment" % name)
			for k: String in was:
				var same := true
				if k in ["here", "fangs", "v", "at"]:
					continue
				if was[k] is Array:
					same = (was[k] as Array).all(func(x: Variant) -> bool: return (now[k] as Array).has(x))
				elif was[k] is Dictionary:
					same = (now[k] as Dictionary).keys() == (was[k] as Dictionary).keys()
				elif k == "seen":
					same = str(now[k]).length() >= str(was[k]).length()
				else:
					same = str(now[k]).trim_suffix(".0") == str(was[k]).trim_suffix(".0")
				if not same:
					bad.append("%s: %s was %s and is %s" % [name, k, str(was[k]).left(60), str(now.get(k)).left(60)])
	_check(files.size() >= 9 and bad.is_empty(), "%d old saves, as they are and full of everything: all of them go on (%s)" % [files.size(), bad])
	# after the boss the story goes on
	_check(Progress.done.has("mammoth") and story.boss.beaten(), "the last of them had beaten the mammoth")
	var strong := Growth.level
	story.everyone_back()
	await _frames(10)
	var there := story.encounters.filter(func(e: Encounter) -> bool: return not e.cleared()).size()
	Growth.learned = Growth.needed()
	_check(there == story.encounters.size() and Growth.level_up() and Growth.level == strong + 1 and story.can_save() and not story.other_fires(story.fires["camp"]).is_empty(), "and he can go on: everyone is back after a rest, he gains levels and travels (%d places)" % there)
	var odd := Progress.read(Progress.text())
	odd["something new"] = {"from": "a later version"}
	odd["here"] = "nonsense"
	odd["level"] = 99
	Progress.put(JSON.stringify(odd))
	_check(Progress.restore() and Growth.level == Growth.TOP and Progress.here == {}, "and one with things in it that this version doesn't know")
	Progress.forget()


## The game saves by itself while he plays, and as he leaves the page.
func _test_quiet_saves() -> void:
	print("Quiet saves")
	var lofi := await _on_road(Vector2(5700, 1500))
	var story := _story()
	story.encounters[0].wake = 0.0
	story._keep_t = 0.0
	await _frames(20)
	_check(not Progress.has_save() and not story.keep_quietly(), "the village behind the main menu, or a place that is being tried out, is nobody's game")
	Story.begin_anew(self)
	Progress.told["called"] = true
	story._keep_t = 0.0
	await _frames(4)
	_check(Progress.has_save() and story._keep_t > Story.KEEP_EVERY - 1.0, "once he plays it is saved by itself")
	lofi.global_position = Vector2(6000, 1450)
	_check(story.keep_quietly() and Progress.restore() and absf(float(Progress.here["at"][0]) - 6000.0) < 1.0, "and as he leaves the page, where he stands just then")
	var before := Progress.text()
	story.encounters[0].rouse()
	story.encounters[0].living[0].global_position = lofi.global_position + Vector2(-500, 0)
	_check(not story.keep_quietly() and Progress.text() == before, "not while he is hunted: closing the page is no way out of a fight")
	story.encounters[0].calm()
	var talk := DialogueBox.open(self, [{"name": "Chief", "text": "Lofi!"}])
	_check(not story.keep_quietly(), "nor while somebody speaks to him")
	talk.queue_free()
	await _idle(3)
	if story.boss and story.boss.gate:
		lofi.global_position = story.boss.gate.inside
		_check(not story.keep_quietly(), "nor in the mammoth's canyon: he would find himself at a fire")
	lofi.global_position = Vector2(6000, 1450)
	story.busy = true
	_check(not story.keep_quietly(), "nor behind the dark")
	story.busy = false
	_check(story.keep_quietly(), "afterwards again")
	Progress.forget()


## The page, for the next two tests: it writes down what the game says to it, and answers what it is told to.
class PretendPage extends RefCounted:
	var given := []                                    # [everything, begun anew?]
	var met := {}
	var better := ""                                   # what meet() answers
	var state := ""
	var two := {}
	var there := ""                                    # what "there" puts into the files
	var chosen := ""
	var safe := "yes"                                  # what keep() answers
	var ours := "yes"                                  # "" = he plays in another tab
	var plays := 0
	func keep(t: String, anew: bool) -> String:
		given.append([JSON.parse_string(t), anew])
		return safe
	func play() -> void:
		plays += 1
	func mine() -> String:
		return ours
	func meet(t: String) -> String:
		met = JSON.parse_string(t)
		return better
	func look() -> String:
		return state
	func offer() -> String:
		return JSON.stringify(two)
	func choose(which: String) -> String:
		chosen = which
		state = ""
		return there if which == "there" else ""
	func server() -> String:
		return "yes"
	func whose() -> String:
		return ""


func _own_files(page: PretendPage) -> void:
	Progress.file = "user://test_progress_%d.json" % OS.get_process_id()
	SaveLink.folder = "user://test_copies_%d/" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(SaveLink.folder)
	SaveLink.pretend = page
	Progress.forget()


func _no_own_files() -> void:
	Progress.forget()
	SaveLink.pretend = null
	for n in DirAccess.get_files_at(SaveLink.folder):
		DirAccess.remove_absolute(SaveLink.folder + n)
	DirAccess.remove_absolute(SaveLink.folder)
	SaveLink.folder = "user://"


## The copies of the saved game in the browser and on the server (scripts/net/save_link.gd). What the page makes of them: web/tests/page_save.test.js.
func _test_save_copies() -> void:
	print("The saved game's copies")
	var page := PretendPage.new()
	_own_files(page)
	var write := func(n: String, t: String) -> void:
		var f := FileAccess.open(n, FileAccess.WRITE)
		f.store_string(t)
		f.close()
	write.call(SaveLink.folder + "hunt.json", '{"time_ms":90000}')
	Growth.level = 4
	Progress.save()
	Progress.save()
	var texts := page.given.map(func(g: Array) -> Dictionary: return Progress.read(g[0]["game"]))
	_check(page.given.size() == 2 and int(texts[0]["level"]) == 4 and page.given[0][0]["more"] == {"hunt.json": '{"time_ms":90000}'}, "every save is handed on, with the hunt and the rest")
	_check(page.given[0][1] == true and page.given[1][1] == false, "the first one of a new game says so, the next ones don't")
	_check(int(texts[1]["at"]) > int(texts[0]["at"]), "each is later than the one before, even within the same moment")
	Progress.forget()
	write.call(Progress.file, JSON.stringify(texts[1]))
	_check(Progress.restore(), "whoever changes his mind and continues")
	Progress.save()
	_check(page.given[2][1] == false, "goes on with the old game")
	# a file from before 25 Dec
	write.call(Progress.file, '{"lit":["camp"],"last_fire":"camp","level":9.0,"learned":40.0}')
	SaveLink.meet()
	var now := Progress.read(Progress.text())
	_check(int(now["at"]) > 1_700_000_000_000 and int(now["level"]) == 9 and now["lit"] == ["camp"] and Progress.read(page.met["game"]) == now, "an older save gets the moment of its file, and the page hears of it")
	# a broken one, and one that is gone
	write.call(Progress.file, '{"lit":["camp"],"level":')
	_check(not Progress.has_save() and not Progress.restore(), "half a file is no saved game")
	page.better = JSON.stringify({"game": '{"at":1766700000000,"level":6,"lit":["snowfield"],"last_fire":"snowfield"}', "more": {"hunt.json": '{"time_ms":120000}', "tips.json": '["roll"]', "other.exe": "x"}})
	SaveLink.meet()
	_check(Progress.restore() and Growth.level == 6 and Progress.last_fire == "snowfield", "the copy takes its place")
	_check(FileAccess.get_file_as_string(SaveLink.folder + "hunt.json") == '{"time_ms":120000}' and FileAccess.file_exists(SaveLink.folder + "tips.json") and not FileAccess.file_exists(SaveLink.folder + "other.exe"), "with the rest, and nothing that isn't ours")
	page.better = ""
	SaveLink.off = true
	Progress.save()
	SaveLink.off = false
	_check(page.given.size() == 3, "a place that is only tried out is never handed on")
	# he plays in another tab since: this one has an older game, and must not write it over the newer one
	_check(Progress.save(), "a save says when it is safe")
	var before := Progress.text()
	page.ours = ""
	Growth.level = 2
	_check(not Progress.save() and Progress.text() == before and page.given.size() == 4, "nothing is written while the game goes on in another tab")
	page.ours = "yes"
	page.safe = ""
	_check(not Progress.save(), "nor is it called safe when the browser has no room for it")
	Growth.level = 1
	_no_own_files()


## He has played on another device: the main menu.
func _test_two_games() -> void:
	print("A game from another device")
	var page := PretendPage.new()
	_own_files(page)
	_release_all()
	InputSetup.ensure()
	InputDevice.reset()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var words := func(t: TitleScreen) -> Array: return t.rows.map(func(r: Dictionary) -> String: return r["id"])
	var game := func(level: int, mork: int) -> String: return JSON.stringify({"at": 1766700000000 + level, "level": level, "learned": mork, "last_fire": "camp", "lit": ["camp"]})
	page.state = "take"
	page.there = JSON.stringify({"game": game.call(12, 40), "more": {}})
	var t := TitleScreen.open(self)
	await process_frame
	_check(words.call(t)[0] == "continue" and page.chosen == "there", "on a new device Continue is there from the start")
	t.queue_free()
	await _idle(2)
	Progress.forget()
	t = TitleScreen.open(self)
	await _idle(2)
	t._go_to(2)
	page.state = "take"
	await create_timer(0.5, true, false, true).timeout
	_check(words.call(t)[0] == "continue" and t.focus == 0, "or a moment later, when he has signed in, and then it is the chosen one")
	t._go_to(3)
	page.state = "take"
	await create_timer(0.5, true, false, true).timeout
	_check(t.rows[t.focus]["id"] == "board", "a newer one for a game that was there already: what he had chosen stays chosen (%s)" % t.rows[t.focus]["id"])
	# two games
	page.two = {"here": {"all": {"game": game.call(3, 25), "more": {}}, "ago": 3.0 * 24 * 3600000}, "there": {"all": {"game": game.call(12, 340), "more": {}}, "ago": 40.0 * 60000}, "profile": true}
	page.state = "ask"
	await create_timer(0.5, true, false, true).timeout
	var p := PauseMenu.trading as SavesPage
	var list := p.items()
	_check(PauseMenu.is_open() and t._busy() and list.map(func(r: Dictionary) -> String: return r["do"]) == ["there", "here", "later"], "two different games: he is asked, the one he played last stands first")
	_check(list[0]["name"] == "Your profile" and list[0]["keys"] == ["~Level 12"] and str(list[0]["text"]).contains("340 mork. Played 40 minutes ago") and str(list[1]["text"]).contains("3 days ago"), "with their levels and when he played them (%s)" % list[0]["text"])
	page.chosen = ""
	await _pad(JOY_BUTTON_A)
	_check(page.chosen == "" and str(p.items()[0]["name"]).begins_with("This one?"), "A asks once more")
	await _pad(JOY_BUTTON_A)
	await _idle(3)
	_check(page.chosen == "there" and not PauseMenu.is_open() and paused and int(Progress.read(Progress.text())["level"]) == 12, "and takes it")
	page.state = "ask"
	await create_timer(0.6, true, false, true).timeout
	_check(not PauseMenu.is_open(), "he is not asked twice in the same menu")
	t.queue_free()
	await _idle(2)
	t = TitleScreen.open(self)
	await _idle(4)
	p = PauseMenu.trading as SavesPage
	_check(PauseMenu.is_open() and p != null, "only when it opens again")
	page.chosen = ""
	p.focus = 2
	p.activate()
	await _idle(3)
	_check(page.chosen == "" and not PauseMenu.is_open() and page.state == "ask", "Decide later leaves both as they are")
	t.choose("continue")
	_check(t.leaving and Growth.level == 12, "and he can play on with the one on this device")
	# the page was left open and he has played on elsewhere
	PauseMenu.ensure(self)
	await _idle(2)
	var pm := PauseMenu.instance()
	var said := func() -> Array: return pm.items().map(func(r: Dictionary) -> String: return r["do"])
	await create_timer(1.3, true, false, true).timeout
	await _on_road(Vector2(6100, 1400))
	Progress.file = "user://test_progress_%d.json" % OS.get_process_id()
	page.state = ""
	PauseMenu.open(self)
	_check(not said.call().has("newer"), "nothing newer elsewhere, and the pause menu is as always")
	page.state = "take"
	var before := page.given.size()
	_check(said.call().slice(0, 3) == ["resume", "newer", "save"], "a newer game from another device has a line of its own there (%s)" % [said.call()])
	pm.focus = 1
	pm.activate()
	await _idle(2)
	_check(TitleScreen.is_open(self) and page.given.size() == before, "it leads to the main menu, and nothing is saved on the way")
	for n in root.get_children():
		if n is TitleScreen:
			for i in 600:
				if not (n as TitleScreen).coming:
					break
				await process_frame
			await _idle(3)
			n.queue_free()
	if current_scene:
		current_scene.queue_free()
	await _idle(2)
	_check([SavesPage.ago(1000), SavesPage.ago(61.0 * 60000), SavesPage.ago(5.0 * 3600000), SavesPage.ago(30.0 * 3600000), SavesPage.ago(9e15)] == ["just now", "an hour ago", "5 hours ago", "yesterday", "some time ago"], "the times read well")
	paused = false
	Growth.level = 1
	_no_own_files()


func _test_fall() -> void:
	print("Falling in the story")
	var lofi := await _on_road(Vector2(8300, 700))
	var story := _story()
	Progress.last_fire = "snowfield"
	story.encounters[0].beaten = {0: true}
	story.save_here()
	var far: Encounter = story.encounters.filter(func(e: Encounter) -> bool: return e.place_level == 8)[0]
	far.awake = true                                       # (the ones who beat him)
	lofi.take_hit(9999, lofi.global_position + Vector2(50, 0), Vector2.LEFT)
	far.awake = false
	_check(lofi.state == Lofi.State.DEAD, "he falls")
	Progress.here = {"at": [0, 0], "beaten": {}}
	_check(Progress.restore() and not Progress.here.has("at") and Progress.last_fire == "snowfield", "and that counts at once: no way back to an older save")
	await create_timer(3.0, true, false, true).timeout
	for i in 400:
		if not story.busy:
			break
		await physics_frame
	_check(not story.busy and lofi.state != Lofi.State.DEAD and lofi.hp == lofi.max_hp, "he wakes up whole")
	var told: Array = (_world.get_child(0) as Room).hud._feed.map(func(f: Dictionary) -> String: return f["text"])
	_check(told.has("They were level 8, you are level 1"), "and reads why, when they were far too strong for him (%s)" % [told])
	_check(lofi.global_position.distance_to(story.fires["snowfield"].stand) < 40.0, "at the fire he rested at last")
	await _frames(10)
	_check(story.encounters[0].living.is_empty() and story.encounters[0].cleared() and (Progress.here["beaten"] as Dictionary).has(str(story.encounters[0].name)), "the ones he has beaten stay beaten: only a rest brings them back")
	Progress.save()
	story.everyone_back()
	Progress.reset()
	Progress.restore()
	story.carry_on()
	_check(story.encounters[0].cleared() and lofi.global_position.distance_to(story.fires["snowfield"].stand) < 5.0, "also when he leaves the game there and comes back")
	story.everyone_back()
	await _frames(10)
	_check(story.encounters[0].living.size() == 1, "after a rest they are back")
	var survival := Survival.new()
	_world.queue_free()
	await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	_world.add_child(survival)
	await _frames(5)
	_check(survival.room.get_node_or_null("Story") == null or survival.room.get_node("Story").is_queued_for_deletion(), "survival in the yard has none of the story's enemies")
	Progress.forget()


func _test_hunter() -> void:
	print("The yeti hunter")
	var lofi := await _on_road(Vector2(11120, 285))
	await process_frame
	await process_frame
	var hunter := _world.find_child("YetiHunter", true, false) as Villager
	_check(hunter != null and hunter.get_node_or_null("Sprite") != null, "he stands in the camp by his tent")
	var spot := hunter.get_node("Spot") as TalkSpot
	var fire: SaveFire = _story().fires["camp"]
	_check(spot.near and not fire.spot.near, "beside him only he answers")
	lofi.global_position = Vector2(11330, 215)
	await process_frame
	await process_frame
	_check(fire.spot.near and not spot.near, "beside the fire only the fire does")
	var lines := DialogueBox.load_lines(spot.dialogue)
	var all := " ".join(lines.map(func(l: Dictionary) -> String: return l["text"]))
	_check(lines.size() >= 5 and all.contains("Ullr") and lines.all(func(l: Dictionary) -> bool: return ResourceLoader.exists("res://art/ui/portraits/%s.png" % l["portrait"])), "he knows where Ullr went, and both have a portrait")
	Progress.forget()


func _test_title() -> void:
	print("The main menu")
	Progress.file = "user://test_progress_%d.json" % OS.get_process_id()
	Progress.forget()
	_release_all()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var t := TitleScreen.open(self)
	await process_frame
	await process_frame
	var ids := t.rows.map(func(r: Dictionary) -> String: return r["id"])
	_check(paused and ids == ["new", "survival", "board", "account", "settings"], "without a saved game it starts with New Game (%s)" % [ids])
	# the hackathon's form holds the normal link: judges find the way to theirs in its menu, and it never comes first
	Judge.door = true
	t.fill()
	_check(t.rows.size() == 6 and t.rows[5] == {"id": "judges", "text": "For judges"} and t.focus == 0 and t.rows[0]["id"] == "new", "while the game is judged its last line leads judges to their link")
	var low := t._row_rect(5, t._view())
	_check(low.end.y <= t._view().y and low.position.y >= t._row_rect(4, t._view()).end.y - 1.0, "and it has room of its own on the screen")
	t.choose("judges")
	_check(not t._busy() and t.rows.size() == 6, "(outside a browser it leads nowhere)")
	Judge.door = false
	t.fill()
	# survival only after the story
	_check(not Progress.finished() and t.rows[1]["shut"], "survival is shut until the story is finished")
	t._go_to(1)
	t.choose("survival")
	_check(t.rows.size() == 5 and t.rows[0]["id"] == "new", "choosing it leads nowhere yet")
	t._go_to(0)
	Progress.done = {"mammoth": [22962.0, -4459.0, 2.85]}
	Progress.save()
	Progress.done = {}
	t.fill()
	_check(Progress.finished() and not t.rows.filter(func(r: Dictionary) -> bool: return r["id"] == "survival")[0]["shut"], "the mammoth is beaten: it opens")
	Progress.forget()
	t.fill()
	_check(Progress.finished() and not t.rows[1]["shut"], "and stays open when he begins a new game")
	t._go_to(1)
	t.choose("survival")
	_check(t.rows.map(func(r: Dictionary) -> String: return r["id"]) == ["canyon", "hunt", "back"], "with both kinds of it")
	t.choose("back")
	DirAccess.remove_absolute(FirstSteps.file)
	Progress.open_to_all = true
	_check(Progress.finished(), "whoever judges the game gets in with a link of their own")
	Progress.open_to_all = false
	t.fill()
	Growth.level = 3
	Progress.last_fire = "camp"
	Progress.save()
	t.fill()
	_check(t.rows[0]["id"] == "continue", "with one, Continue comes first")
	var s := t._view()
	var c := t.cover(s)
	_check(c.position.x <= 0.0 and c.position.y <= 0.0 and c.end.x >= s.x - 0.1 and c.end.y >= s.y - 0.1, "the painting fills the screen")
	_check(t._row_rect(t.rows.size() - 1, s).end.y < s.y and t._row_rect(0, s).position.y > c.position.y + 405.0 * c.size.y / 1024.0, "the words sit under the logo and on the screen")
	Input.parse_input_event(_key_event(KEY_DOWN))
	await _idle(2)
	_check(t.rows[t.focus]["id"] == "new", "the arrow key goes down a line")
	InputSetup.ensure()
	InputDevice.reset()
	await _pad(JOY_BUTTON_A)
	_check(InputDevice.scheme() == "pad", "it notices the controller, so the next page says A and B")
	InputDevice.reset()
	_check(Progress.has_save() and not t.leaving and String(t.rows[t.focus]["text"]).begins_with("Start over"), "A on the controller chooses New Game, which asks before it throws a saved game away")
	t.choose("settings")
	await _idle(2)
	_check(PauseMenu.is_open() and t._busy() and PauseMenu.instance().tab == "settings", "Settings opens the menu on top")
	_check(Array(PauseMenu.instance().tabs()) == ["controls", "settings"], "without the Game page: no game is running yet")
	PauseMenu.instance().close()
	await _idle(2)
	_check(paused, "and closing it does not start the game behind the picture")
	var word := func() -> String: return t.rows.filter(func(r: Dictionary) -> bool: return r["id"] == "account")[0]["text"]
	_check(word.call() == "Sign in", "a guest can sign in here")
	t.choose("account")
	var screens := root.get_children().filter(func(n: Node) -> bool: return n is ScoreScreens)
	_check(screens.size() == 1 and t._busy(), "that opens the sign-in list on top")
	SuiLink.pretend().address = "0x%064x" % 0xa11ce
	(screens[0] as ScoreScreens).back()
	await create_timer(0.5, true, false, true).timeout
	_check(word.call() == ScoreScreens.account_word() and word.call() != "Sign in" and paused and not t._busy(), "and once signed in, the menu says so (%s)" % word.call())
	SuiLink.pretend().address = ""
	t.choose("continue")
	_check(t.leaving and not paused and Growth.level == 3 and Progress.last_fire == "camp", "Continue brings back where he was and how strong")
	await create_timer(1.3, true, false, true).timeout
	_check(not is_instance_valid(t), "and the picture melts away")
	# from a game back to the menu
	Engine.time_scale = 0.3
	t = TitleScreen.back_to_menu(self)
	_check(t._busy() and paused and Engine.time_scale == 1.0, "Main menu: the painting comes up over the game")
	for i in 600:
		if not t.coming:
			break
		await process_frame
	await _idle(3)
	_check(current_scene is Room and paused and not t._busy(), "with the village standing behind it again")
	_check(t._story() != null and t.rows[0]["id"] == "continue", "ready to go on from the last fire")
	current_scene.queue_free()
	t.queue_free()
	await _idle(2)
	Progress.forget()
	paused = false


## <site>/?judge: every part of the game is one press away, with a Lofi lent for it, and nobody's own game is touched.
func _test_judge() -> void:
	print("The judges' link")
	var mine := "user://test_progress_%d.json" % OS.get_process_id()
	var steps := FirstSteps.file
	Progress.file = mine
	Progress.forget()
	if FileAccess.file_exists(steps):
		DirAccess.remove_absolute(steps)
	SurvivalTips.file = "user://test_judge_tips_%d.json" % OS.get_process_id()
	_release_all()
	InputDevice.reset()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	PauseMenu.ensure(self)
	TitleScreen.shown_once = true                     # (or the game would open one of its own as soon as the village stands)
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	await _idle(5)
	BossFight.blind = true
	Judge.on = true
	Judge.last = ""
	var t := TitleScreen.open(self)
	await _idle(3)
	var page := PauseMenu.trading as JudgePage
	_check(page != null and page.shown and paused and t._busy(), "opened with that link, the page comes up by itself over the menu")
	if page == null:
		Judge.on = false
		return
	_check(page.items().map(func(r: Dictionary) -> String: return r["do"]) == ["mammoth", "canyon", "hunt", "map", "story", "board"] and page.focus == 0, "with the mammoth first, and the story from its beginning")
	_check(Array(page.tabs()) == ["judge", "controls"] and page.items().all(func(r: Dictionary) -> bool: return r["keys"].size() == 1 and not str(r["keys"][0]).contains("Loading")), "everything is here, so every line says how long it takes")
	page.set_tab("controls")
	_check(["Tornado", "Vines", "Flask", "Attack"].all(func(n: String) -> bool: return page.items().any(func(r: Dictionary) -> bool: return r["name"] == n)) and Progress.owned.is_empty(), "its second page has the buttons, those of his abilities too")
	page.back()
	await _idle(14)
	_check(not PauseMenu.is_open() and paused and t.rows[0]["id"] == "judge" and t.rows[1]["id"] == "new" and is_zero_approx(t._aside), "Back leads to the main menu, where it is the first line")
	t.choose("judge")
	await _idle(2)
	page = PauseMenu.trading as JudgePage
	_check(page != null and page.shown, "and leads there again")
	# survival
	Growth.reset()
	Progress.reset()
	Progress.bring_along()
	_check(Growth.level == Judge.LEVEL and Vines.known() and Tornado.known(), "in survival Lofi is level 15 there and has everything")
	Growth.level = 22
	Progress.bring_along()
	_check(Growth.level == 22, "but nobody gets weaker")
	Growth.reset()
	Progress.reset()
	# the whole map
	page.focus = 3
	page.activate()
	await _idle(4)
	var story := t._story() if is_instance_valid(t) else null
	var lofi := story.lofi if story else null
	_check(story != null and t.leaving and not paused and Judge.stop == "map" and lofi.global_position.distance_to(Judge.CAMP) < 60.0, "the whole map: he stands at the hunter's camp")
	_check(Growth.level == Judge.LEVEL and lofi.max_hp == Growth.lofi_health(lofi.tuning.max_hp) and lofi.hp == lofi.max_hp and lofi.flasks == Lofi.flasks_full and Growth.learned == Judge.MORK, "level 15, healthy, with full flasks and some mork")
	_check(story.fires.values().all(func(f: SaveFire) -> bool: return f.lit) and story.stones.values().all(func(s: RuneStone) -> bool: return s.is_awake()) and VillagePath.step() == "" and is_equal_approx(Seen.share(Seen.LAND), 1.0), "every fire burns, both stones are awake, the map is open, and the village wants nothing of him")
	await _frames(80)
	var pm := PauseMenu.instance()
	PauseMenu.open(self)
	_check(pm.items().map(func(r: Dictionary) -> String: return r["do"]) == ["resume", "fire", "leave"], "the menu has nothing to save there")
	pm.close()
	_check(story.save_here() and SaveLink.off and not FileAccess.file_exists(mine) and not FileAccess.file_exists(steps), "and nothing of it goes into the player's own files")
	t = TitleScreen.back_to_menu(self)
	_check(Judge.stop == "" and Progress.file == mine and FirstSteps.file == steps and not SaveLink.off and not story.going and Progress.owned.is_empty(), "back in the menu they are his own again")
	for i in 600:
		if not t.coming:
			break
		await process_frame
	await _idle(4)
	page = PauseMenu.trading as JudgePage
	_check(page != null and page.shown and page.items()[page.focus]["do"] == "story" and not Progress.has_save(), "the page is there again and points to the next stop")
	# the mammoth. Its opening scene has to do with what is unpacked first (in the browser all of its pictures take many seconds)
	BeastView.forget(Mammoth.WHO)
	await BeastView.warm_first(Mammoth.WHO, MammothScene.SEEN, self)
	var known: Dictionary = BeastView._cache[Mammoth.WHO]
	var unpacked := func() -> int: return ["pages", "shadow_pages"].reduce(func(n: int, list: String) -> int: return n + (known[list] as Array).filter(func(p: Variant) -> bool: return p != null).size(), 0)
	var few: int = unpacked.call()
	page.focus = 0
	page.activate()
	for i in 900:
		await physics_frame
		if not is_instance_valid(t):
			break
	story = get_first_node_in_group("story") as Story
	lofi = story.lofi
	_check(not is_instance_valid(t) and story.boss.gate.here(lofi.global_position) and Growth.level == Judge.LEVEL and not paused, "the mammoth: straight into its canyon")
	for i in 600:
		await physics_frame
		if story.boss.scene != null:
			break
	_check(story.boss.scene != null, "first the hunters fight it")
	for i in 60 * 20:
		await physics_frame
		if story.boss.fighting:
			break
	_check(known["first"] and not known["whole"] and few < 90 and unpacked.call() <= few + 14, "with a few of its pictures the scene can play (%d of %d, %d when it was over)" % [few, known["pages"].size() + known["shadow_pages"].size(), unpacked.call()])
	_check(story.boss.fighting and story.boss._tips != null and story.boss._tips._on and SurvivalTips.rows().size() == 7, "then it is his, and he is told the buttons, those of the lent abilities too")
	lofi._invuln = 0.0
	lofi.invincible = false
	lofi.hp = 1
	story.boss.who._cool = 99.0
	lofi.take_hit(50, story.boss.who.global_position, Vector2.LEFT)
	_check(lofi.state == Lofi.State.DEAD, "it beats him")
	for i in 60 * 12:
		await physics_frame
		if i > 60 and not story.busy:
			break
	_check(lofi.state != Lofi.State.DEAD and lofi.global_position.distance_to(story.boss.gate.back) < 60.0 and Progress.met.has("mammoth"), "he wakes in front of the canyon, one press from the next try")
	_check(not FileAccess.file_exists(mine), "still nothing of it in his own file")
	# and the story as everybody begins it
	t = TitleScreen.back_to_menu(self)
	for i in 600:
		if not t.coming:
			break
		await process_frame
	await _idle(4)
	page = PauseMenu.trading as JudgePage
	_check(page != null and page.items()[page.focus]["do"] == "canyon", "after the mammoth it points to the canyon")
	page.focus = 4
	page.activate()
	await _idle(4)
	_check(Growth.level == 1 and Progress.owned.is_empty() and Growth.learned == 0 and Progress.file == mine and not SaveLink.off, "the story begins at level 1 with nothing bought, and it is his own game")
	Judge.on = false
	Judge.last = ""
	BossFight.blind = false
	for n in root.get_children():
		if n is TitleScreen or n is PictureStory:
			n.queue_free()
	if current_scene:
		current_scene.queue_free()
	await _idle(3)
	SurvivalTips.file = SurvivalTips.FILE
	Progress.forget()
	Growth.reset()
	paused = false


## In a survival run the Game page offers a new run, and the way out.
func _test_run_menu() -> void:
	print("The menu in a survival run")
	_release_all()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	PauseMenu.ensure(self)
	change_scene_to_file("res://scenes/survival/Survival.tscn")
	await _idle(5)
	var run := current_scene as Survival
	run.score = 500
	PauseMenu.open(self)
	var pm := PauseMenu.instance()
	_check(pm.items().map(func(r: Dictionary) -> String: return r["do"]) == ["resume", "again", "leave"], "Resume, Start again, Main menu; nothing to save in a run")
	pm.focus = 1
	pm.activate()
	_check(PauseMenu.is_open() and str(pm.items()[1]["name"]).begins_with("Start again?"), "a new run asks first: this one would be lost")
	pm.activate()
	await _idle(5)
	_check(not paused and current_scene is Survival and (current_scene as Survival).score == 0, "then it begins")
	var lofi := (current_scene as Survival).lofi
	lofi.mouse_enabled = false
	Input.action_press("attack")
	await _frames(8)
	Input.action_release("attack")
	var strike := lofi._view.get_node_or_null("BodyAtk") as Sprite2D
	_check(lofi.state == Lofi.State.ATTACK and strike != null and strike.visible and strike.texture != null and strike.region_rect.size.x > 50.0, "with his strikes drawn, the second time too")
	PauseMenu.open(self)
	pm.focus = 2
	pm.activate()
	pm.activate()
	for i in 600:
		if current_scene is Room:
			break
		await process_frame
	await _idle(3)
	_check(current_scene is Room and TitleScreen.is_open(self) and paused, "Main menu leaves the run")
	current_scene.queue_free()
	for n in root.get_children():
		if n is TitleScreen:
			n.queue_free()
	await _idle(2)
	paused = false


## An enemy too big for the vines (elk, smilodon, mammoth): it has no hold().
class Big extends Node2D:
	var hp := 30
	var hits := 0

	func _ready() -> void:
		add_to_group("enemies")

	func take_hit(damage: int, _from: Vector2, _dir: Vector2) -> void:
		hp -= damage
		hits += 1


## The vine attack: what it catches, what it holds, what it costs him, and where he gets it.
func _test_vines() -> void:
	print("The vine attack")
	Vines.live = true
	var lofi := await _on_road(Vector2(5500, 1650))
	var story := _story()
	for e in story.encounters:
		e.set_physics_process(false)
	for v in lofi.rig.get_children():                   # until his own drawings are in: a stand-in clip of the right length
		if v is SpriteView and not SpriteView.info()["views"][v.view_key].has("only") and not (v.get_node("Anim") as AnimationPlayer).has_animation("atk_vine"):
			var clip := Animation.new()
			clip.length = 1.7
			(v.get_node("Anim") as AnimationPlayer).get_animation_library("").add_animation("atk_vine", clip)
	lofi._set_aim(Vector2.RIGHT, true)
	var call_them := func() -> void:
		Input.action_press("vine")
		await _frames(3)
		Input.action_release("vine")
	await call_them.call()
	_check(lofi.state != Lofi.State.VINE and not lofi.knows_vines(), "before he has bought it the button does nothing")
	Progress.owned["vine"] = true
	var world := lofi.get_parent()
	var wolf := DireWolf.new()
	wolf.max_hp = 9
	wolf.target = lofi
	wolf.position = lofi.global_position + Vector2(330, 20)
	world.add_child(wolf)
	var yeti := YetiMob.new()
	yeti.max_hp = 9
	yeti.target = lofi
	yeti.position = lofi.global_position + Vector2(260, -70)
	world.add_child(yeti)
	var big := Big.new()
	big.position = lofi.global_position + Vector2(300, 60)
	world.add_child(big)
	var far := DireWolf.new()
	far.target = lofi
	far.run_speed = 1.0
	far.position = lofi.global_position + Vector2(-420, 0)
	world.add_child(far)
	lofi.invincible = true
	await _frames(2)
	await call_them.call()
	_check(lofi.state == Lofi.State.VINE and lofi.vines_ready() < 0.1, "bought, he calls them")
	var out := func() -> bool: return world.get_children().any(func(n: Node) -> bool: return n is Vines)
	for i in 120:
		if out.call():
			break
		await physics_frame
	await _frames(6)
	_check(out.call() and wolf.state == DireWolf.S.HELD and yeti.state == YetiMob.S.HELD, "the vines burst out and hold the wolf and the yeti")
	_check(big.hits == 1 and far.state != DireWolf.S.HELD, "a big animal is hurt but not held, and one behind him is not reached")
	var at := [wolf.global_position, yeti.global_position]
	wolf.take_hit(1, lofi.global_position, Vector2.RIGHT)
	await _frames(60)
	_check(wolf.global_position.distance_to(at[0]) < 1.0 and yeti.global_position.distance_to(at[1]) < 1.0 and wolf.state == DireWolf.S.HELD, "they can't move, and no blow knocks them out of the vines")
	var show := func() -> int: return world.get_children().filter(func(n: Node) -> bool: return n.get_script() == Vines.SHOW).size()
	_check(show.call() == 1 and world.get_children().filter(func(n: Node) -> bool: return n.get_script() == Vines.SHOW)[0].wraps.size() == 2, "and one can see them, tied round both")
	await _frames(200)
	_check(show.call() == 0, "after about three seconds they let go")
	_check(wolf.state != DireWolf.S.HELD and yeti.state != YetiMob.S.HELD and wolf.hp == 6 and yeti.hp == 7 and not out.call(), "then the vines wither; each of them has taken two blows (wolf %d, yeti %d)" % [wolf.hp, yeti.hp])
	for i in 200:
		if lofi.state != Lofi.State.VINE:
			break
		await physics_frame
	await call_them.call()
	_check(lofi.state != Lofi.State.VINE, "he has to wait before the next one")
	for n: Node in [wolf, yeti, big, far]:
		n.queue_free()
	# the round yeti
	Progress.owned = {}
	Growth.learned = 149
	var shop := _world.find_child("Trade", true, false) as TalkSpot
	_check(shop != null and shop.get_parent().name == "RoundOne", "the round yeti trades at his workshop")
	lofi.global_position = (shop.get_parent() as Node2D).global_position + Vector2(-110, 40)
	await _idle(3)
	_check(shop.near and shop.word == "Trade", "walk up to him and he offers it")
	shop.used.emit()
	await _idle(2)
	var page := PauseMenu.trading as TradePage
	_check(page != null and paused and PauseMenu.is_open() and page.items()[0]["name"] == "Vines" and page.items()[0]["off"], "his page opens; with 149 of 150 mork he can't buy yet")
	page.activate()
	page.activate()
	_check(not Progress.owned.has("vine") and Growth.learned == 149, "and pressing changes nothing")
	Growth.learned = 170
	page.activate()
	_check(not Progress.owned.has("vine") and str(page.items()[0]["name"]).begins_with("Buy?"), "with enough, it asks once")
	page.activate()
	_check(Progress.owned.has("vine") and Growth.learned == 20 and page.items()[0]["keys"] == ["~Yours"], "then they are his, and he has paid with the mork he levels up with")
	page.back()
	await _idle(2)
	_check(not paused and not PauseMenu.is_open() and not is_instance_valid(page), "back goes on with the game")
	Progress.reset()
	_check(Progress.restore() and Progress.owned.has("vine") and Growth.learned == 20, "and that is saved")
	_check(TouchLayout.shown().has("vine") and (PauseMenu.controls_list() as Array).any(func(r: Dictionary) -> bool: return r["name"] == "Vines"), "the phone gets its button, and the controls list names it")
	Vines.live = false
	_check(not TouchLayout.shown().has("vine") and not lofi.knows_vines(), "switched off, none of it shows")
	Vines.live = true
	Progress.forget()


func _test_healing() -> void:
	print("Healing")
	var lofi := await _setup()
	lofi.mouse_enabled = false
	lofi.hp = 40
	await _frames(60)
	_check(lofi.hp == 40, "right after a fight nothing heals yet")
	await _frames(60 * 9)
	print("    %d after ten quiet seconds" % lofi.hp)
	_check(lofi.hp >= 50 and lofi.hp <= 56, "left alone, his health comes back little by little")
	_check(lofi.aura.visible and lofi.aura.shine() > 0.3 and lofi.aura.shine() < 0.5, "and a faint green light says so (%.2f)" % lofi.aura.shine())
	Input.action_press("move_left")                   # (away from where the wolf will stand)
	await _frames(60)
	_check(lofi.aura.shine() == 0.0, "not while he runs")
	Input.action_release("move_left")
	var wolf := DireWolf.new()
	wolf.position = Vector2(700, 0)
	wolf.run_speed = 1.0                             # it only stands there and wants him
	_world.add_child(wolf)
	await _frames(30)
	var had := lofi.hp
	await _frames(60 * 6)
	_check(lofi.hp == had and lofi.calm == 0.0 and not lofi.aura.visible, "but not while something hunts him")
	wolf.take_hit(99, lofi.global_position, Vector2.RIGHT)
	_check(lofi.hp == had + 5, "a beaten enemy gives him 5%% of his health back (%d to %d)" % [had, lofi.hp])
	_check(lofi.aura.shine() == 0.0, "his blow burns out first")
	await _frames(34)
	_check(lofi.aura.shine() > 0.75 and lofi.aura._bits.size() > 8, "then the healing light shines round him for a moment (%.2f)" % lofi.aura.shine())
	await _frames(150)
	_check(not lofi.aura.visible and lofi.aura._bits.is_empty(), "then it is gone")
	lofi.hp = lofi.max_hp - 1
	lofi.on_enemy_beaten()
	_check(lofi.hp == lofi.max_hp, "never more than he has room for")
	await _frames(150)
	lofi.on_enemy_beaten()
	await _frames(20)
	_check(not lofi.aura.visible, "whole already: no light")


## Running, he is heard with every second step only: all of them, four to five a second, sounded like a horse.
func _test_steps() -> void:
	print("His steps in the snow")
	var lofi := await _on_road(Vector2(5150, 1720))
	var feet := [0]
	var count := func(_foot: String) -> void: feet[0] += 1
	Input.action_press("move_right")
	await _frames(12)
	lofi._view.stepped.connect(count)
	Sound.listening = true
	Sound.heard.clear()
	await _frames(100)
	var steps := Sound.heard.count("step_snow")
	Sound.listening = false
	_release_all()
	lofi._view.stepped.disconnect(count)
	_check(feet[0] >= 6 and absi(steps * 2 - feet[0]) <= 1, "of %d steps one hears %d" % [feet[0], steps])


## Sounds. Nothing sounds here, but every one that is asked for is written down: does each thing that happens
## ask for its sound, and does each name exist in the file the page loads?
func _test_sounds() -> void:
	print("Sounds: what happens can be heard")
	var lofi := await _setup()
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/web/index.sound.json"))
	Sound.listening = true
	Sound.heard.clear()
	var wolf := DireWolf.new()
	wolf.position = Vector2(95, 0)
	wolf.target = lofi
	wolf.max_hp = 4
	_world.add_child(wolf)
	await _frames(40)
	Input.action_press("move_right")
	await _frames(30)
	Input.action_release("move_right")
	lofi.global_position = wolf.global_position - Vector2(80, 0)
	lofi.face_toward(Vector2.RIGHT)
	for i in 300:
		if i % 9 == 0:
			Input.action_press("attack")
		elif i % 9 == 2:
			Input.action_release("attack")
		lofi.hp = lofi.max_hp
		await physics_frame
	Input.action_release("attack")
	lofi._start_flash_step(Vector2.RIGHT)
	await _frames(40)
	lofi._start_roll(Vector2.LEFT)
	await _frames(50)
	lofi._invuln = 0.0
	lofi.invincible = false
	lofi.take_hit(5, lofi.global_position + Vector2(50, 0), Vector2.LEFT)
	var yeti := YetiMob.new()
	yeti.position = lofi.global_position + Vector2(120, 0)
	yeti.target = lofi
	_world.add_child(yeti)
	await _frames(3)
	yeti._start(YetiMob.S.SMASH, Vector2.LEFT)
	await _frames(110)
	yeti._start(YetiMob.S.SWING, Vector2.LEFT)
	await _frames(20)
	yeti.take_hit(1, lofi.global_position, Vector2.RIGHT)
	yeti.take_hit(99, lofi.global_position, Vector2.RIGHT)
	lofi._invuln = 0.0
	lofi.invincible = false
	lofi.take_hit(999, lofi.global_position + Vector2(50, 0), Vector2.LEFT)
	var missing := ["step_snow", "draw", "swing", "spin", "hit", "hit_hard", "wolf_die", "heal", "flash", "roll", "hurt", "yeti_roar", "yeti_swing", "yeti_smash", "yeti_breath", "yeti_hurt", "yeti_die", "fall"].filter(
		func(n: String) -> bool: return not Sound.heard.has(n))
	_check(missing.is_empty(), "a fight asks for its sounds (missing: %s)" % [missing])
	var unknown := {}
	var code := RegEx.create_from_string("Sound\\.(?:at|play|menu|loop)\\((.*)")
	var names := RegEx.create_from_string("\"([a-z]+(?:_[a-z]+)*)\"")
	var asked := {}
	for dir in ["player", "enemies", "story", "world", "props", "modes", "ui", "audio"]:
		for f in DirAccess.get_files_at("res://scripts/" + dir):
			if f.ends_with(".gd") and f != "sound.gd":
				for m in code.search_all(FileAccess.get_file_as_string("res://scripts/%s/%s" % [dir, f])):
					for n in names.search_all(m.get_string(1)):
						asked[n.get_string(1)] = true
	for m: Dictionary in (map.get("more", {}) as Dictionary).values():      # (Lofi's golem has a file of his own)
		map["takes"].merge(m["takes"])
	for n: String in asked:
		if not map["takes"].has(n) and not map["loops"].has(n) and not n in ["small", "wolf", "straw", "slam", "hp", "kind", "title", "sounds"]:
			unknown[n] = true
	_check(asked.size() > 35 and unknown.is_empty(), "every name in the scripts is a sound we have (%d names, unknown: %s)" % [asked.size(), unknown.keys()])
	_check(Sound.ground(Vector2(2100, 985), false) == "step_wood" and Sound.ground(Vector2(3250, 1890), true) == "step_wood" and Sound.ground(Vector2(3000, 200), true) == "step_snow",
		"the bridges sound of wood, the yard of snow")
	Sound.listening = false
	Engine.time_scale = 1.0


## Help for somebody who has never played (23 Dec): each line comes when it is needed, goes when he has done it, and never comes again.
func _test_first_steps() -> void:
	print("First steps")
	DirAccess.remove_absolute(FirstSteps.file)
	FirstSteps.live = true
	var lofi := await _on_road(Vector2(1300, 1840))
	await _frames(20)
	var steps := _story().get_node("FirstSteps") as FirstSteps
	_check(steps != null and steps.now == "run", "it begins with running (%s)" % (steps.now if steps else "nothing"))
	Input.action_press("move_right")
	await _frames(130)
	Input.action_release("move_right")
	_check(steps.now == "yard" and steps.seen.has("run"), "he has run: on to the training yard (%s)" % steps.now)
	var way: PackedVector2Array = steps._routes["to_the_yard"]
	_check(way.size() > 5 and way[-1].distance_to(FirstSteps.DUMMY) < 160.0 and steps.ahead(way, Vector2(1700, 1420)).y < 1300.0, "the way leads up over the bridge to the dummy")
	await _frames(50)                                 # (he comes to a stop)
	lofi.global_position = Vector2(1700, 1420)
	await _frames(90)
	var dark := 0
	var gap := 0.0
	for i in 600:                                     # ten seconds: the old light went out after two and came back after six
		await _frames(1)
		dark += 0 if steps._light.shining() else 1
		var lies: PackedVector2Array = steps._light.spots()
		for k in range(1, lies.size()):
			gap = maxf(gap, lies[k].distance_to(lies[k - 1]))
	var lies: PackedVector2Array = steps._light.spots()
	_check(dark == 0 and gap < 40.0 and lies[0].distance_to(lofi.global_position) < 60.0, "a blue light lies on the way from his feet on, without a gap, and never goes out (%d frames without it, %.0f px apart)" % [dark, gap])
	_check(lies.size() > 60 and lies[-1].y < 700.0, "it goes on past the edge of the screen (to %s)" % lies[-1])
	lofi.global_position = Vector2(2900, 560)
	await _frames(30)
	lies = steps._light.spots()
	_check(lies[-1].distance_to(FirstSteps.DUMMY) < 130.0 and steps._light._goal.distance_to(FirstSteps.DUMMY) < 40.0, "and it ends at what he is looking for (%s)" % lies[-1])
	lofi.global_position = Vector2(3380, 200)
	await _frames(130)
	_check(steps.now == "attack" and steps._light.shining(), "there it asks for the five blows, and the dummy stands in the light (%s)" % steps.now)
	(_story().world.find_child("TrainingDummy", true, false) as Node2D).call("take_hit", 3, lofi.global_position, Vector2.RIGHT)
	await _frames(130)
	_check(steps.now == "roll", "the dummy is down: the roll (%s)" % steps.now)
	lofi._start_roll(Vector2.LEFT)
	await _frames(130)
	_check(steps.now == "flash", "then the flash step (%s)" % steps.now)
	lofi._start_flash_step(Vector2.LEFT)
	await _frames(130)
	_check(steps.now == "gate", "the gate is frozen shut: smash the ice (%s)" % steps.now)
	way = steps._routes["to_the_gate"]
	_check(way.size() > 5 and way[-1].distance_to(Vector2(4870, -1690)) < 120.0, "the way leads up to it")
	(_world.get_child(0).get_node("VillageGate") as Outland).look(Vector2(4749, -1330), true)
	((_world.get_child(0).get_node("VillageGate") as Outland).tiles[0]["standing"].get_node("GateIce") as Breakable).take_hit(6, lofi.global_position, Vector2.UP)
	await _frames(130)
	_check(steps.now == "road" and steps._gate().gone.has("gate_ice") and (steps._routes["down_to_the_road"] as PackedVector2Array)[-1].distance_to(Vector2(6023, 1505)) < 5.0, "and off after Ullr, down the gully (%s)" % steps.now)
	lofi.global_position = Vector2(5900, -700)
	await _frames(20)
	await _frames(60)
	_check(steps.now == "road" and not steps._light.shining(), "in the gully nothing leads him any more: there are the tracks")
	await _frames(420)
	_check(steps.now == "", "and the words go too")
	lofi.global_position = Vector2(5400, 1650)
	await _frames(130)
	_check(steps.now == "" and FirstSteps.over(), "on the road it is quiet (%s)" % steps.now)
	lofi.global_position = Vector2(6250, 1600)
	await _frames(20)
	_check(steps.now == "fire", "the first cold fire is explained (%s)" % steps.now)
	_story().fires["snowfield"].kindle()
	await _frames(130)
	_check(steps.now == "", "until it burns")
	lofi.invincible = true
	lofi.global_position = Vector2(7250, 1010)
	await _frames(20)
	_check(steps.now == "growl", "and the first wolf's growl (%s)" % steps.now)
	for w: DireWolf in _story().encounters[0].living.duplicate():
		w.take_hit(99, lofi.global_position, Vector2.RIGHT)
	await _frames(280)
	_check(steps.now == "", "until it is beaten")
	lofi = await _on_road(Vector2(1300, 1840))
	await _frames(30)
	_check((_story().get_node("FirstSteps") as FirstSteps).now == "", "a second game says nothing any more")
	DirAccess.remove_absolute(FirstSteps.file)
	lofi = await _on_road(Vector2(3380, 200))            # somebody who runs past the dummy without finishing it
	steps = _story().get_node("FirstSteps") as FirstSteps
	steps.seen = {"run": true, "yard": true}
	await _frames(20)
	_check(steps.now == "attack", "beside the dummy it asks for the five blows (%s)" % steps.now)
	lofi.global_position = Vector2(4870, -1640)
	await _frames(20)
	_check(steps.now == "gate", "at the frozen gate it speaks of the ice, not of the dummy (%s)" % steps.now)
	(_world.get_child(0).get_node("VillageGate") as Outland).look(Vector2(4749, -1330), true)
	((_world.get_child(0).get_node("VillageGate") as Outland).tiles[0]["standing"].get_node("GateIce") as Breakable).take_hit(6, lofi.global_position, Vector2.UP)
	await _frames(130)
	_check(steps.now == "roll" and steps.seen.has("attack"), "through it, nobody is sent back to the dummy (%s)" % steps.now)
	DirAccess.remove_absolute(FirstSteps.file)
	lofi = await _on_road(Vector2(5600, 1650))
	await _frames(30)
	_check((_story().get_node("FirstSteps") as FirstSteps).now == "", "and nobody who is past the village is sent back to school")
	steps = _story().get_node("FirstSteps") as FirstSteps
	steps.seen = {"run": true, "yard": true, "attack": true, "roll": true, "flash": true, "road": true}      # he left by the street: the gate's lesson never came
	await _frames(90)
	_check(steps.now == "" and not steps._light.shining(), "nor is he called back to the gate from the main road")
	lofi.global_position = Vector2(3920, 1868)
	steps.seen = {"run": true}
	await _frames(90)
	_check(steps.now == "" and not steps._light.shining(), "on the village street nothing pulls at him either")
	FirstSteps.live = false
	DirAccess.remove_absolute(FirstSteps.file)
	Progress.reset()


## Day and night.
func _test_night() -> void:
	print("Day and night")
	var lofi := await _on_road(Vector2(1500, 1700))
	var d := _story().room.get_node_or_null("DayNight") as DayNight
	_check(d != null, "the level has a sky")
	var before := DayNight.hour
	await _frames(300)
	_check(absf(fposmod(DayNight.hour - before, 24.0) - 5.0 * 24.0 / DayNight.DAY) < 0.02, "a day takes twelve minutes")
	_check(DayNight.tint_at(12.0) == Color(1, 1, 1) and DayNight.tint_at(23.0).get_luminance() < 0.5 and DayNight.tint_at(18.5).r > DayNight.tint_at(18.5).b, "noon is the painting as it is, night is dark, the evening is warm")
	var jump := 0.0
	for i in 2400:
		var a := DayNight.tint_at(i / 100.0)
		var b := DayNight.tint_at((i + 1) / 100.0)
		jump = maxf(jump, absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b))
	_check(jump < 0.03, "and it never jumps (%.3f)" % jump)
	DayNight.hour = 23.0
	await _frames(3)
	var lights := d._lights()
	_check(DayNight.dark() > 0.9 and lights.size() >= 3 and lights.any(func(l: Array) -> bool: return (l[0] as Vector2).distance_to(Vector2(1536, 1398)) < 30.0), "at night the chief's fire, the doorway and his blade give light (%d lights)" % lights.size())
	lofi.global_position = Vector2(1500, 1700)
	_story().save_here()
	var kept := float(Progress.here.get("hour", -1.0))
	DayNight.hour = 10.0
	_story().carry_on()
	_check(kept > 22.5 and absf(DayNight.hour - kept) < 0.05, "a saved game goes on at its own hour (%.1f)" % kept)
	DayNight.hour = DayNight.START
	Progress.reset()


## The hunter in the training yard spars (23 Dec): the spear alone, then spear and shield once Lofi has beaten that. The shield
## stops what comes from the front until a whole chain breaks his guard. It is practice: Lofi never falls. (Off in the game
## until his moves are drawn; the rules are checked without drawings.)
func _test_sparring() -> void:
	print("Sparring in the training yard")
	_check(SparPartner.live and SparPartner.drawn(0) and SparPartner.drawn(1), "the hunter is in the game, drawn for both his training plans")
	var kept := Progress.file
	Progress.file = "user://test_spar_%d.json" % OS.get_process_id()
	Progress.reset()
	_release_all()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	_world.add_child(village)
	await _frames(5)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	var trainer := village.find_child("Trainer", true, false) as Villager
	var spot := trainer.get_node_or_null("Spar") as TalkSpot
	_check(spot != null and spot.word == "Spar", "Lofi can press to spar with him")
	lofi.global_position = trainer.global_position + Vector2(-150, 60)
	await _frames(20)
	await _press_for("interact", 2)
	await _frames(20)
	_check(DialogueBox.active and trainer.visible and village.find_child("SparPartner", true, false) == null, "first he says a few words")
	await _talk_through()
	await _frames(3)
	var him := village.find_child("SparPartner", true, false) as SparPartner
	_check(him != null and not trainer.visible and him.plan == 0 and not him.shielded() and him.view != null, "then the first bout: the spear alone")
	_check(not spot.near, "and nobody to talk to while it lasts")
	if him == null:
		Progress.file = kept
		return
	him.pause = Vector2(0.1, 0.2)
	var full := lofi.hp
	var least := full
	for i in 60 * 12:
		await physics_frame
		least = mini(least, lofi.hp)
		if least < full:
			break
	_check(least < full and least >= full - 10, "standing still he gets hit (%d of %d left)" % [least, full])
	# fast, but fair: he freezes before he strikes, and
	# a step aside in the last moment is enough
	him.pause = Vector2(99, 99)
	for aside in [0.0, 95.0]:
		him._hop_cool = 99.0
		him._go(SparPartner.S.STALK, "guard")
		him.velocity = Vector2.ZERO
		lofi.global_position = him.global_position + Vector2(-370, 0)
		lofi.velocity = Vector2.ZERO
		lofi._invuln = 0.0
		lofi.hp = full
		await _frames(2)
		var start := him.global_position
		him._begin_blow("thrust", SparPartner._floor(lofi.global_position - him.global_position))
		var frozen := 0
		var moved := false
		for i in 120:
			await physics_frame
			if him.state != SparPartner.S.STRIKE:
				break
			if him._tell > 0.0 and him._clip >= him._first() - 0.035:
				frozen += 1
			if aside > 0.0 and not moved and him._tell < 0.06:
				moved = true
				lofi.global_position += Vector2(0, aside * 0.5)
		if aside == 0.0:
			_check(lofi.hp == full - 9 and start.distance_to(him.global_position) > 120.0, "he darts across the floor with his thrust and hits from two metres off (%d, %d px)" % [lofi.hp, start.distance_to(him.global_position)])
			_check(frozen >= 15, "but he freezes before it, so it can be read (%d frames)" % frozen)
		else:
			_check(lofi.hp == full, "and a step aside is enough (%d)" % lofi.hp)
	var at := him.global_position
	him._hop_cool = 99.0
	him._cool = 99.0                                  # no blow straight out of the landing
	him._begin_hop(Vector2(-215, 0))
	await _frames(6)
	_check(village.find_children("*", "Line2D", true, false).size() > 5, "his side step is Lofi's flash step, streaks and all")
	him.take_hit(1, lofi.global_position, Vector2.RIGHT)
	_check(him.hp == int(SparPartner.PLANS[0]["hp"]), "and nothing touches him in the middle of it")
	await _frames(14)
	_check(at.distance_to(him.global_position) > 90.0 and him.state == SparPartner.S.STALK, "in a third of a second he stands somewhere else (%d px)" % at.distance_to(him.global_position))
	him.pause = Vector2(0.1, 0.2)
	him._cool = 0.1
	lofi.hp = 4                                       # nearly beaten: the next blow must not finish him
	var bout := [0, false]
	him.ended.connect(func(won: bool) -> void:
		bout[0] += 1
		bout[1] = won)
	for i in 60 * 20:
		await physics_frame
		if bout[0] > 0:
			break
	await _frames(3)
	_check(bout[0] == 1 and not bout[1] and lofi.state != Lofi.State.DEAD, "beaten in practice Lofi doesn't fall, the bout just ends")
	_check(lofi.hp == full and Progress.sparred == 0, "with his health back, and the same plan next time")
	_check(trainer.visible and trainer.collision_layer == 4, "the hunter stands there again")
	_check(DialogueBox.active and await _talk_through() > 0, "and tells Lofi to try again")
	him = SparPartner.begin(trainer)
	await _frames(100)
	for i in 30:
		him.take_hit(1, lofi.global_position, Vector2.RIGHT)
		await physics_frame
		if him.state == SparPartner.S.DOWN:
			break
	_check(him.state == SparPartner.S.DOWN, "enough blows and he sits down")
	for i in 60 * 6:
		await physics_frame
		if not is_instance_valid(him):
			break
	_check(Progress.sparred == 1 and SparPartner.next_plan() == 1, "that plan is done, the shield comes next")
	await _talk_through()
	for about in ["spear", "spear_again", "shield", "shield_again", "more", "won_spear", "won_shield", "won_more", "lost"]:
		if not SparPartner.words(about).all(func(l: Dictionary) -> bool: return str(l["text"]).length() in range(10, 130) and ResourceLoader.exists("res://art/ui/portraits/%s.png" % l["portrait"])) or SparPartner.words(about).is_empty():
			_check(false, "he has words for \"%s\", and a portrait" % about)
	Progress.save()
	Progress.reset()
	_check(Progress.restore() and Progress.sparred == 1, "and the save remembers it")
	# spear and shield
	him = SparPartner.begin(trainer)
	him.pause = Vector2(99, 99)                       # he only defends here
	him._hop_cool = 99.0                              # and stands his ground
	lofi.global_position = trainer.global_position + Vector2(150, 0)
	await _frames(115)                                # they greet each other first
	var front := lofi.global_position
	var back := him.global_position * 2.0 - front
	var hp0 := him.hp
	_check(him.shielded() and him.covered(front) and not him.covered(back), "the shield covers his front, not his back")
	for i in 5:                                       # move 1 strikes twice, then moves 2, 3 and 4
		him.take_hit(1, front, Vector2.LEFT)
		await _frames(3)
	_check(him.hp == hp0 and him.guard == 1 and him.state == SparPartner.S.BLOCK, "five light blows do nothing to him, but his guard is worn (%d)" % him.guard)
	him.take_hit(3, front, Vector2.LEFT)
	_check(him.state == SparPartner.S.OPEN and him.hp == hp0, "the slam at the end of the chain breaks it")
	him.take_hit(1, front, Vector2.LEFT)
	_check(him.hp == hp0 - 1, "now he is open")
	await _frames(int(SparPartner.OPEN_FOR * 60) + 10)
	_check(him.covered(lofi.global_position) and him.guard == 6, "until the shield comes up again, whole")
	him.take_hit(1, him.global_position * 2.0 - lofi.global_position, Vector2.RIGHT)
	_check(him.hp == hp0 - 2, "a blow from behind gets past it")
	await _frames(40)
	him.take_hit(1, lofi.global_position, Vector2.LEFT)
	await _frames(int(SparPartner.GUARD_BACK * 60) + 40)
	_check(him.guard == 6, "left alone, his guard recovers")
	# his strikes find him: pushed aside he doesn't slip out of the combo, but nobody behind Lofi pulls the blade round
	him._cool = 99.0
	him._hop_cool = 99.0
	var straw := get_nodes_in_group("stops_lunge")      # (the dummy may stand right beside him: then the blade would rightly turn to that)
	for e in straw:
		e.remove_from_group("stops_lunge")
	for off: float in [45.0, 120.0]:
		lofi.global_position = him.global_position + Vector2(-150, 0)
		var way := Vector2.RIGHT.rotated(deg_to_rad(off))
		var found := lofi._seek(Vector2(way.x, way.y * 0.5))
		_check((found.distance_to(Vector2.RIGHT) < 0.1) if off < 60.0 else found == Vector2.ZERO, "an enemy %d degrees off his way %s his blade" % [off, "draws" if off < 60.0 else "doesn't draw"])
	for e in straw:
		e.add_to_group("stops_lunge")
	# the same with Lofi's own strikes: three presses don't break it, the whole chain does
	for presses in [3, 5]:
		him._cool = 99.0
		him._hop_cool = 0.9                           # (the first blow finds him standing)
		him.guard = 6
		him._go(SparPartner.S.STALK, "shield_guard")
		him.velocity = Vector2.ZERO
		lofi.global_position = him.global_position + Vector2(105, 0)
		him._face = Vector2.RIGHT
		lofi.face_toward(Vector2.LEFT)
		var opened := false
		var pressed := 0
		var log := []
		var was := him.guard
		for i in 60 * 6:
			if pressed < presses and (lofi.combo_index < 0 and pressed == 0 or lofi.combo_index == pressed - 1 and not lofi._combo_queued and pressed > 0):
				Input.action_press("attack")
				await _frames(2)
				Input.action_release("attack")
				pressed += 1
			await physics_frame
			opened = opened or him.state == SparPartner.S.OPEN
			if him.guard != was:
				was = him.guard
				log.append("%d@%d move %d %d px state %d" % [was, i, lofi.combo_index + 1, SparPartner._floor(him.global_position - lofi.global_position).length(), him.state])
		_check(opened == (presses == 5), "%d strikes in a row %s his guard %s" % [presses, "break" if presses == 5 else "don't break", log if opened != (presses == 5) else ""])
		await _frames(int(SparPartner.OPEN_FOR * 60))
	lofi.global_position = him.home + Vector2(-1700, 900)
	await _frames(4)
	_check(him.state == SparPartner.S.BYE, "walk away and the bout is over")
	for i in 60 * 4:
		await physics_frame
		if not is_instance_valid(him):
			break
	_check(not DialogueBox.active, "without a word: nobody is there to hear it")
	for i in 60 * 12:
		await physics_frame
		if trainer.path.is_empty():
			break
	_check(trainer.path.is_empty() and trainer.global_position.distance_to(Vector2(3860, -230)) < 12.0, "and he walks back to his place")
	if FileAccess.file_exists(Progress.file):
		DirAccess.remove_absolute(Progress.file)
	Progress.file = kept
	Progress.reset()
	village.queue_free()


## The boss at the end of the trail: its scene, its moves, and the last page. (Without its drawings: the rules are the same.)
func _test_mammoth() -> void:
	print("The wounded mammoth")
	BossFight.blind = true
	Growth.reset()
	var lofi := await _on_road(Vector2(17900, -4420))
	var story := _story()
	Growth.level = 15                                 # (as strong as it is: at level 1 its first blow would be the end)
	story.grow()
	lofi.hp = lofi.max_hp
	var fight := story.boss
	_check(fight != null and fight.gate != null and not story.encounters.any(func(e: Encounter) -> bool: return e.name == "TheEndOfTheTrail"), "it waits behind the end of the trail, and the two yetis make room for it")
	if fight == null or fight.gate == null:
		BossFight.blind = false
		return
	# the scene
	await _into_canyon(lofi, fight.gate)
	await _frames(6)
	var m := fight.who
	var scene := fight.scene
	_check(m != null and scene != null and lofi.resting and story.room.guest.is_finite() and story.room.wide < 1.0 and scene.band.size() == 7, "he comes in there: seven hunters are fighting it, the camera goes there and sits back")
	if scene == null:
		BossFight.blind = false
		return
	var at := lofi.global_position
	Input.action_press("move_right")
	await _frames(60 * 8 + 20)
	Input.action_release("move_right")
	_check(lofi.global_position.distance_to(at) < 3.0, "he can only watch")
	var down := scene.band.filter(func(x: MammothScene.Extra) -> bool: return x.down)
	var away := scene.band.filter(func(x: MammothScene.Extra) -> bool: return not x.down and x._goal.is_finite())
	_check(down.size() == 2 and away.size() == 5, "it kills two of them, the other five run (%d, %d)" % [down.size(), away.size()])
	_check(Blood._lying.size() >= 5, "there is blood (%d splashes)" % Blood._lying.size())
	for i in 60 * 5:
		if fight.fighting:
			break
		await physics_frame
	_check(fight.fighting and not lofi.resting and not lofi.invincible and not story.busy and not story.room.guest.is_finite() and m.state == Mammoth.S.ROAR, "then it roars, and the fight is on")
	_check(story.hunted() and not story.can_save() and Progress.met.has("mammoth"), "no saving and no resting meanwhile, and the scene never comes again")
	# its blows
	var full := lofi.hp
	var quiet := func() -> void:
		m.velocity = Vector2.ZERO
		m._cool = 99.0
		m._go(Mammoth.S.STALK)
		m.global_position = Vector2(23200, -4600)
		m.face(Vector2.LEFT)
		lofi.velocity = Vector2.ZERO
		lofi._invuln = 0.0
		lofi.invincible = false
		lofi.hp = full
		for piece in get_nodes_in_group("ice_fall"):
			piece.free()
	var stand := func(where: Vector2) -> void: lofi.global_position = m.global_position + where
	quiet.call()
	stand.call(Vector2(-560, 0))
	m._begin("tusk")
	await _frames(100)
	_check(lofi.hp < full, "its tusks reach whoever stands before it (%d of %d)" % [lofi.hp, full])
	quiet.call()
	stand.call(Vector2(-20, 110))
	m._begin("tusk")
	for i in 30:                                      # (it may turn to him while it draws back, but not that far)
		await physics_frame
	stand.call(Vector2(120, 100))
	await _frames(60)
	_check(lofi.hp == full, "but not whoever is at its legs")
	quiet.call()
	stand.call(Vector2(-1150, 0))
	m._begin("run")
	var warned := 0
	for i in 200:
		await physics_frame
		if m.state == Mammoth.S.BRACE:
			warned += 1
		if m.state == Mammoth.S.OPEN:
			break
	_check(lofi.hp < full and warned > 25, "it warns before it charges, and runs down whoever stays (%d frames, %d)" % [warned, lofi.hp])
	quiet.call()
	stand.call(Vector2(-1150, 0))
	m._begin("run")
	for i in 200:
		await physics_frame
		if m.state == Mammoth.S.CHARGE:
			Input.action_press("move_right")          # (toward it, and out behind it)
		if m.state == Mammoth.S.CHARGE and m._to().length() < Mammoth.TUSKS + 80.0 and m._to().dot(m._dir) > Mammoth.TUSKS - 60.0 and lofi.state != Lofi.State.FLASH_STEP:
			lofi._flash_cooldown = 0.0
			await _press_for("flash_step", 2)
		if m.state == Mammoth.S.OPEN:
			break
	Input.action_release("move_right")
	_check(lofi.hp == full, "a flash step goes right through it (%d)" % lofi.hp)
	var picks := {}
	for i in 80:
		m._row = 0
		picks[m.choose([300.0, 500.0, 740.0][i % 3], 0.2)] = true
	_check(not picks.has("run") and not picks.has("toss") and not picks.has("wild"), "it never charges at somebody within its reach (%s)" % [picks.keys()])
	picks.clear()
	for i in 80:
		m._row = 0
		picks[m.choose(1200.0, 0.2)] = true
	_check(picks.has("run") and picks.has("toss") and not picks.has("wild"), "from far off it has two kinds of charges, the wild one only when it is angry (%s)" % [picks.keys()])
	quiet.call()
	stand.call(Vector2(-1150, 0))
	m._begin("toss")
	var reached := 0
	var hit_at := 0
	for i in 260:
		await physics_frame
		if reached == 0 and m.state in [Mammoth.S.CHARGE, Mammoth.S.TOSS] and m._to().length() < Mammoth.TUSKS:
			reached = i
		if hit_at == 0 and lofi.hp < full:
			hit_at = i
		if m.state == Mammoth.S.OPEN:
			break
	_check(hit_at > reached + 10 and reached > 0, "the other one throws its tusks up in front of him: the blow comes later than the run would (%d frames)" % (hit_at - reached))
	# the stomp and the ice
	quiet.call()
	stand.call(Vector2(-900, 0))
	m._begin("stomp")
	var seen := 0
	for i in 75:
		await physics_frame
		seen = maxi(seen, get_nodes_in_group("ice_fall").filter(func(n: Node) -> bool: return n is IceFall).size())
	var ice: Array = get_nodes_in_group("ice_fall").filter(func(n: Node) -> bool: return n is IceFall and not (n as IceFall).landed)
	_check(seen in range(4, 9) and lofi.hp == full, "its stomp shakes ice loose: first there are only shadows (%d)" % seen)
	_check(ice.any(func(i: IceFall) -> bool: return i.global_position.distance_to(lofi.global_position) < 30.0), "one of them over him")
	await _frames(105)
	_check(lofi.hp < full, "stay there and it hits (%d)" % lofi.hp)
	quiet.call()
	stand.call(Vector2(-900, 0))
	m._begin("stomp")
	for i in 200:
		await physics_frame
		m._cool = 99.0                                  # (only the ice counts here: its next charge would hit him while he looks up)
		for piece: Node in get_nodes_in_group("ice_fall"):
			if piece is IceFall and not (piece as IceFall).landed and Mammoth._floor(lofi.global_position - (piece as IceFall).global_position).length() < 120.0 and (piece as IceFall)._t > 0.3:
				lofi.global_position += Mammoth._screen(Mammoth._floor(lofi.global_position - (piece as IceFall).global_position + Vector2(0.1, 0)).normalized()) * 8.0
	_check(lofi.hp == full, "a few steps out of the shadow are enough (%d)" % lofi.hp)
	# the spears
	quiet.call()
	var hp0 := m.hp
	m.take_hit(1, m.global_position + Vector2(-400, 0), Vector2.RIGHT)
	var head := hp0 - m.hp
	hp0 = m.hp
	m.take_hit(1, m.global_position + Vector2(0, 90), Vector2.UP)
	var flank := hp0 - m.hp
	m._breathe(2.0)
	hp0 = m.hp
	m.take_hit(1, m.global_position + Vector2(0, 90), Vector2.UP)
	_check([head, flank, hp0 - m.hp] == [1, 2, 3], "the spears in its back: twice the damage from the side, three times while it gets its breath back (%d, %d, %d)" % [head, flank, hp0 - m.hp])
	_check(m.near_point(m.global_position + Vector2(-600, 0)).x < m.global_position.x - 150.0, "a blade finds its head where the head is")
	m.hold(2.0)
	_check(m.state != Mammoth.S.WAIT and m.state == Mammoth.S.OPEN, "vines are not strong enough for it")
	# ... but some of them stay round its legs and hurt it
	quiet.call()
	stand.call(Vector2(-1500, 0))
	m.hp = m.max_hp
	m._pain = 0
	Growth.level = 1                                              # (what they take from it goes by his level)
	var patch := Vines.new()
	patch.position = m.global_position + Vector2(-560, 60)        # (its middle is out of reach there, its front legs aren't)
	story.world.add_child(patch)
	await _frames(24)
	_check(m.get_node_or_null("Thorns") != null and m.hp == m.max_hp, "the vines catch it by a leg, though its middle is far away")
	if m.view:
		var on_it := m.get_node_or_null("VineLegs")
		_check(on_it != null and on_it._ropes_.mesh.get_surface_count() == 1 and on_it._in_sight.size() >= 2, "and one can see them there")
		var bare := []                                        # (24 Dec: it had been given sixteen more directions, and in those nobody had told the vines)
		for way: String in m.view._data["regions"]:
			for move: String in m.view._data["regions"][way]:
				if not on_it.VIEW_AT.has(way) or not ((on_it.legs["see"] as Dictionary).get(way, {}) as Dictionary).has(move):
					bare.append([way, move])
		_check(bare.is_empty(), "whichever way it is drawn, they know where its legs are (%s)" % [bare.slice(0, 4)])
	for i in 400:
		await physics_frame
		m._cool = 99.0
	_check(absf(m.max_hp - m.hp - m.max_hp * 0.01) < 1.01 and m.state == Mammoth.S.STALK and m._pain == 0 and m.get_node_or_null("Thorns") == null, "at level 1 it hardly minds them, no flinch from it, nothing for the spears; then they let go (%d of %d)" % [m.max_hp - m.hp, m.max_hp])
	_check([[1, 0.01], [10, 0.03], [15, 0.05], [30, 0.08]].all(func(x: Array) -> bool: return is_equal_approx(Vines.bleeds(x[0]), x[1])), "the higher his level, the more they take ")
	var sums := []
	var due := []
	for lv: int in [1, 10, 15]:
		Growth.level = lv
		m.hp = m.max_hp
		Vines.THORNS.into(m)
		for i in 400:
			await physics_frame
			m._cool = 99.0
		sums.append(m.max_hp - m.hp)
		due.append(int(m.max_hp * Vines.bleeds(lv) + 0.0001))
	_check(sums == due, "and the sum is right at level 1, 10 and 15: %s of %d" % [sums, m.max_hp])
	Growth.level = 10
	m.hp = m.max_hp
	Vines.THORNS.into(m)
	for i in 190:
		await physics_frame
		m._cool = 99.0
	Vines.THORNS.into(m)                                          # the next burst: the time starts again, it doesn't add up
	for i in 400:
		await physics_frame
		m._cool = 99.0
	Growth.level = 1
	_check(m.max_hp - m.hp == int(m.max_hp * 0.03 * 1.5 + 0.0001) and m.get_node_or_null("Thorns") == null, "a second burst after three seconds only starts the time again (%d)" % (m.max_hp - m.hp))
	Vines.THORNS.into(m)
	m._go(Mammoth.S.WAIT)
	var before_wait := m.hp
	await _frames(60)
	_check(m.hp == before_wait, "nothing happens to it while it only waits")
	m._go(Mammoth.S.STALK)
	for i in 400:
		await physics_frame
		m._cool = 99.0
	m.hp = m.max_hp
	m._go(Mammoth.S.OPEN)
	if m.view:                                       # (as soon as it is drawn)
		var cover := m.get_node("Cover") as Cover
		quiet.call()
		stand.call(Vector2(30, 150))
		await _frames(30)
		var before := cover.amount()
		stand.call(Vector2(30, -90))
		m.global_position = Vector2(23200, -4600)
		await _frames(30)
		_check(before < 0.05 and cover.amount() > 0.95, "in front of it he is drawn as always, behind it he shows as an outline (%.1f, %.1f)" % [before, cover.amount()])
		quiet.call()
		var feet := 0.0
		m._begin("toss")
		m._kind = "toss"
		m._dir = Vector2.LEFT
		m._speed = 1020.0
		m._clip = 0.0
		m._go(Mammoth.S.TOSS)
		var stood := m.global_position
		stand.call(Vector2(900, 60))
		for i in 80:
			await physics_frame
			if m.state != Mammoth.S.TOSS:
				break
		feet = Mammoth._floor(stood - m.global_position).x
		_check(absf(feet - 1.92 * Mammoth.PX) < 25.0, "its steps are as long as in its drawings, so its feet don't slide (%d px)" % feet)
	# what its blows look like
	quiet.call()
	var seen_fx := {}
	var look := func() -> void:
		for n: Node in story.world.get_children():
			for k: String in ["Slash", "Blast"]:
				if String(n.name).begins_with(k) or n.get_script() != null and String((n.get_script() as Script).resource_path).ends_with("/%s.gd" % k.to_lower()):
					seen_fx[k] = maxi(int(seen_fx.get(k, 0)), story.world.get_children().filter(func(o: Node) -> bool: return o.get_script() == n.get_script()).size())
	stand.call(Vector2(-1500, 0))
	m._begin("tusk")
	for i in 70:
		await physics_frame
		look.call()
	_check(int(seen_fx.get("Slash", 0)) == 2, "an arc of light behind each of its two tusks (%s)" % [seen_fx])
	quiet.call()
	stand.call(Vector2(-1500, 0))
	m._begin("stomp")
	for i in 80:
		await physics_frame
		look.call()
	_check(int(seen_fx.get("Blast", 0)) >= 2, "the ground bursts under its feet, and a wave runs out (%s)" % [seen_fx])
	quiet.call()
	stand.call(Vector2(-1500, 0))
	m._begin("run")
	var most := 0.0
	for i in 130:
		await physics_frame
		await process_frame
		most = maxf(most, float(m.fx.wave.power))
		if m.state == Mammoth.S.SKID:
			break
	_check(most > 0.8, "charging it pushes a big wave ahead of it (%.2f)" % most)
	quiet.call()
	for i in 150:
		await process_frame
	look.call()
	seen_fx.clear()
	look.call()
	_check(float(m.fx.wave.power) < 0.05 and seen_fx.is_empty(), "and nothing of all that stays behind (%s)" % [seen_fx])
	# out of the clearing and back
	quiet.call()
	lofi.global_position = fight.gate.back
	await _frames(int(BossFight.AWAY * 60) + 30)
	_check(not fight.fighting and story.room.hud.boss == "", "take him out of the canyon and the fight is off")
	await _into_canyon(lofi, fight.gate)
	await _frames(20)
	m = fight.who
	_check(m != null and m.hp == m.max_hp and fight.scene == null and fight.fighting, "back again it is whole, and there is no scene this time")
	# the end of it
	m.hp = roundi(m.max_hp * Mammoth.RAGE)
	for i in 400:
		await physics_frame
		if m.angry:
			break
	_check(m.angry, "badly hurt it gets angry")
	lofi.hp = 40
	var points := Growth.learned
	m.hp = 1
	m.take_hit(1, m.global_position + Vector2(0, 90), Vector2.UP)
	await _frames(5)
	_check(m.state == Mammoth.S.DEAD and Progress.done.has("mammoth") and not story.hunted() and Growth.learned == points + 200 and lofi.hp == lofi.max_hp, "beaten: 200 points, and his health is back")
	_check(Progress.restore() and Progress.done.has("mammoth") and Progress.met.has("mammoth"), "the save knows it")
	story.everyone_back()
	await _frames(5)
	_check(is_instance_valid(m) and m.state == Mammoth.S.DEAD, "it stays down, also after a rest")
	for i in 60 * 12:
		if EndingPage.is_open(self):
			break
		await physics_frame
	_check(EndingPage.is_open(self) and paused, "and the trail ends: To be continued")
	await _idle(3)
	var over := root.find_children("*", "CanvasLayer", true, false).filter(func(l: CanvasLayer) -> bool: return l.visible and l.layer > 34 and l.get_children().any(func(c: Node) -> bool: return c is ColorRect and (c as ColorRect).visible and (c as ColorRect).modulate.a * (c as ColorRect).color.a > 0.05))
	_check(over.is_empty(), "with nothing dark lying over it (%s)" % [over.map(func(l: CanvasLayer) -> String: return l.name)])
	for n in root.get_children():
		if n is EndingPage:
			(n as EndingPage).free()
	paused = false
	# a saved game with it lying there
	lofi = await _on_road(Vector2(17900, -4420))
	Progress.done = {"mammoth": [22900, -4700, 2.0]}
	lofi.global_position = Vector2(22300, -4420)
	await _frames(20)
	m = _story().boss.who
	_check(m != null and m.state == Mammoth.S.DEAD and m.global_position.distance_to(Vector2(22900, -4700)) < 2.0 and not m.is_in_group("enemies"), "go on with that game and it lies where it fell")
	BossFight.blind = false
	Progress.forget()


## What lies about in the canyon never holds him up (29 Dec: he got stuck on a broken tusk that looks like a log): straight up or down against the log, a tusk, the cold fire
## or the ribs he slides off, a click behind them takes him round, and nothing is drawn over him that he stands in front of.
func _test_canyon_things() -> void:
	print("What lies about in the canyon")
	await _setup()
	Progress.forget()
	var surv := load("res://scenes/survival/Survival.tscn").instantiate() as Survival
	surv.set_physics_process(false)                       # no waves
	_world.add_child(surv)
	var lofi := surv.lofi
	for i in 200:
		await physics_frame
		if surv.lit:
			break
	lofi.resting = false
	lofi.invincible = true
	var hung := []
	var tries := 0
	# straight up from below and straight down from above, along the whole width of the thing: [name, from x, to x, y below, y above]
	for t: Array in [["log", 22700, 22864, -5300, -5530], ["left tusk", 21820, 21970, -5000, -5250], ["cold fire", 23760, 23940, -3810, -4060], ["right ribs", 24250, 24450, -4500, -4830], ["hide", 23520, 23750, -5230, -5520]]:
		for i in 5:
			var x := lerpf(t[1], t[2], i / 4.0)
			if t[0] == "cold fire" and absf(x - 23850.0) < 24.0 or t[0] == "right ribs" and absf(x - 24350.0) < 24.0:
				continue                                          # (dead on the one corner that points at him he may stop)
			for up in [true, false]:
				tries += 1
				lofi.global_position = Vector2(x, t[3] if up else t[4])
				lofi.velocity = Vector2.ZERO
				await _frames(3)
				Input.action_press("move_up" if up else "move_down")
				var past := false
				for f in 110:
					await physics_frame
					past = lofi.global_position.y < float(t[4]) + 20.0 if up else lofi.global_position.y > float(t[3]) - 20.0
					if past:
						break
				_release_all()
				if not past:
					hung.append("%s, %s at %s" % [t[0], "up" if up else "down", lofi.global_position.round()])
	_check(hung.is_empty(), "straight up or down against the log, the tusk, the fire, the ribs and the hide: he slides off or walks through (%d tries, held up: %s)" % [tries, hung])
	# in front of a thing he is drawn in front of it
	var wrong := []
	var props := {}
	for p: Dictionary in (JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/arena.json")) as Dictionary)["props"]:
		props[p["name"]] = float(p["sort_y"])
	for t: Array in [["arena_tusk_11_a", 22690, 22885], ["arena_tusk_12_a", 21815, 21995], ["arena_cold_fire_a", 23745, 23820], ["arena_cold_fire_b", 23835, 23955], ["arena_ribs_01_e", 22335, 22435]]:
		for i in 5:
			var x := lerpf(t[1], t[2], i / 4.0)
			for from_below in [true, false]:
				var y := float(props[t[0]]) + (110.0 if from_below else -110.0)
				var feet := y + (-200.0 if from_below else 200.0) * lofi._room(Vector2(x, y), Vector2(0, -200.0 if from_below else 200.0))
				if (feet < props[t[0]] + 1.0) if from_below else (feet > props[t[0]] + 30.0):      # (behind a flat thing his feet may cover its upper edge a little)
					wrong.append("%s %s it at (%d, %d)" % [t[0], "in front of" if from_below else "behind", x, feet])
	_check(wrong.is_empty(), "nothing is drawn over him that he stands in front of (wrong: %s)" % [wrong])
	# the mouse
	var click := func(from: Vector2, to: Vector2, held: bool, most: int) -> void:
		_release_all()
		lofi.fake_cursor = Vector2.INF
		lofi.global_position = from
		await _frames(20)
		lofi.fake_cursor = to
		Input.action_press("move_mouse")
		await _frames(2)
		if not held:
			Input.action_release("move_mouse")
		for f in most:
			if held:
				lofi.fake_cursor = lofi.global_position + to - from
			await physics_frame
	lofi.mouse_enabled = true
	var short := []
	for c: Array in [[Vector2(22780, -5280), Vector2(22780, -5540)], [Vector2(22780, -5550), Vector2(22780, -5280)], [Vector2(21900, -5250), Vector2(21900, -4980)], [Vector2(23850, -4070), Vector2(23850, -3800)], [Vector2(24180, -4640), Vector2(24540, -4680)]]:
		await click.call(c[0], c[1], false, 260)
		if lofi.global_position.distance_to(c[1]) > 60.0:
			short.append("%s to %s ends at %s" % [c[0], c[1], lofi.global_position.round()])
	_check(short.is_empty(), "a click behind a thing: he goes round it and on to the spot (%s)" % ("5 of 5" if short.is_empty() else ", ".join(short)))
	await click.call(Vector2(22780, -5280), Vector2(22780, -5540), true, 100)
	_check(lofi.global_position.y < -5450.0, "the button held: round it as well (%s)" % lofi.global_position.round())
	await click.call(Vector2(22720, -3800), Vector2(22720, -3500), true, 100)
	var there := lofi.global_position
	await _frames(120)
	_check(lofi.global_position.distance_to(there) < 4.0 and not lofi._round.is_finite(), "held against the rocks at the edge he just stands there (%s)" % lofi.global_position.round())
	_release_all()
	lofi.fake_cursor = Vector2.INF
	lofi.global_position = Vector2(22700, -4500)
	Input.action_press("move_right")
	await _frames(50)
	_release_all()
	var spot := lofi.global_position + Vector2(-400, 0)
	lofi.fake_cursor = spot
	Input.action_press("move_mouse")
	await _frames(2)
	_release_all()
	await _frames(150)
	_check(lofi.global_position.distance_to(spot) < 40.0, "a click behind him while he runs isn't forgotten over the sharp turn (%d px short)" % lofi.global_position.distance_to(spot))
	lofi.fake_cursor = Vector2.INF
	# both bays are open now as far as the painted ground goes
	var spots := _flood(lofi.get_world_2d().direct_space_state, surv.start, 16.0)
	_check(spots.has(Vector2(22096, -5488)) and spots.has(Vector2(24512, -4560)), "he can go behind the big ribs up to the rock, and all the way round the other ones")
	Progress.forget()


func _test_picture_story() -> void:
	print("The opening: pictures, the old yeti's words, and the way out")
	InputSetup.ensure()
	_release_all()
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var pic := "res://art/ui/title/title.png"
	var old_folder := PictureStory.folder
	PictureStory.folder = "user://"
	var name := "test_story_%d" % OS.get_process_id()
	var f := FileAccess.open("user://%s.json" % name, FileAccess.WRITE)
	f.store_string(JSON.stringify({"pictures": [
		{"picture": pic, "voice": "story_1", "dark": 1.2, "stay": 4.0, "snow": 1.0, "look": [[0.3, 0.4, 1.3], [0.6, 0.5, 1.0]], "around": {"fire": 0.6}, "sounds": [["yeti_breath", 1.0, 0.5]],
			"parts": [{"at": 0.0, "text": "Sit down, little ones."}, {"at": 1.5, "fresh": true, "text": "Once, when the world was mostly white, there lived a yeti named Lofi. He liked three things. Snow. Naps. And not being woken up."}]},
		{"picture": pic, "voice": "story_2", "stay": 3.0, "parts": [{"at": 0.0, "text": "Then, one morning, the icicles began to drip."}]},
		{"picture": pic, "voice": "story_3", "stay": 3.0, "parts": [{"at": 0.0, "text": "So he got up."}]}]}))
	f.close()
	_check(PictureStory.here(name) and not PictureStory.here("nothing_like_that"), "a story is told when its pictures are in the game, and only then")
	Sound.listening = true
	Sound.heard.clear()
	var back := [0]
	var s := PictureStory.play(self, name, func() -> void: back[0] += 1)
	_check(paused and PictureStory.is_open(self) and not PictureStory.around(self).is_empty(), "the game stands still behind it, and the pictures bring their own wind and fire")
	for i in 200:
		await process_frame
		if s.at == 0 and s.t > 1.0:
			break
	_check(s.at == 0 and not s._new.visible and s._fire.modulate.a > 0.1 and Sound.heard.has("story_1"), "it begins in the dark, by the light of a fire, with his voice (%s)" % [Sound.heard])
	for i in 300:
		await process_frame
		if s.t > 3.2:
			break
	var view := s._canvas.size
	var r := Rect2(s._new.position, s._new.size)
	_check(s._new.visible and r.position.x <= 0.0 and r.position.y <= 0.0 and r.end.x >= view.x - 0.1 and r.end.y >= view.y - 0.1, "then the picture is painted in and fills the whole screen")
	_check(Sound.heard.has("yeti_breath"), "its small sounds come at their second")
	var rows := {}
	for w: Array in s._lines.slice(4):
		rows[w[1]] = true
	var own := s._lay_out({"parts": [{"at": 0.0, "text": "Then, one morning, the icicles began to drip."}, {"at": 4.0, "text": "Drip."}, {"at": 5.0, "text": "Drop."}, {"at": 6.0, "text": "Nobody worried."}]}, view, 30)
	var line_of := func(k: int) -> Array: return own.filter(func(w: Array) -> bool: return w[3] == [0.0, 4.0, 5.0, 6.0][k]).map(func(w: Array) -> float: return w[1])
	_check(line_of.call(0)[0] < line_of.call(1)[0] and line_of.call(1)[0] == line_of.call(2)[0] and line_of.call(2)[0] < line_of.call(3)[0], "every sentence has its own line, only the very short ones share one")
	_check(s._lines.size() == 28 and rows.size() >= 2 and s._lines.all(func(w: Array) -> bool: return float(w[0]) > 0.0 and float(w[1]) < view.y - 10.0 and float(w[0]) < view.x), "all the words are on the screen, in %d lines" % rows.size())
	_check(float(s._lines[0][4]) < 1.5 and float(s._lines[4][4]) == INF, "and the greeting makes room for the story")
	for i in 300:
		await process_frame
		if s.at == 1 and s.t > 0.2:
			break
	_check(s.at == 1 and s._old.visible and s._new.visible, "after its time the next one is painted over it")
	Input.parse_input_event(_key_event(KEY_SPACE))
	await _idle(2)
	_check(s.at == 1, "a second press in the same moment doesn't count")
	for i in 60:
		await process_frame
	Input.parse_input_event(_key_event(KEY_SPACE))
	await _idle(3)
	_check(s.at == 2 and back[0] == 0, "a press goes on to the next picture")
	_check(is_equal_approx(s.song_at, 7.0), "and the song goes along to where that picture begins (%.1f s)" % s.song_at)
	for i in 60:
		await process_frame
	await _pad(JOY_BUTTON_START)
	_check(s.ending and back[0] == 1 and not paused and not PauseMenu.is_open() and not PictureStory.is_open(self), "Start (or Esc, B) goes straight into the game, once, and opens no menu")
	for i in 150:
		await process_frame
		if not is_instance_valid(s):
			break
	_check(not is_instance_valid(s), "and the picture melts away")
	s = PictureStory.play(self, name, func() -> void: back[0] += 1)
	for i in 1200:
		await process_frame
		if s.ending:
			break
	_check(s.ending and back[0] == 2 and Sound.heard.has("story_3"), "left alone, it tells everything and then begins the game")
	Sound.listening = false
	for i in 120:
		await process_frame
	await _test_new_game_after_the_opening(name)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://%s.json" % name))
	PictureStory.folder = old_folder
	for i in 120:
		await process_frame


## New Game by way of the opening: the main menu is gone by the time it ends, and the new game has to begin like one all the same (24 Dec: it didn't).
func _test_new_game_after_the_opening(name: String) -> void:
	var lofi := await _on_road(Vector2(1800, 1500))
	var story := _story()
	Growth.level = 6
	story.grow()
	Progress.opened["gate_ice"] = true
	Progress.save()
	_check(lofi.max_hp > 100, "(he comes from an older game: %d health)" % lofi.max_hp)
	DirAccess.copy_absolute("user://%s.json" % name, "user://intro.json")
	var t := TitleScreen.open(self)
	await _idle(3)
	t.choose("new")
	t.choose("new")
	var s: PictureStory = null
	for n in root.get_children():
		if n is PictureStory:
			s = n
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://intro.json"))
	if s == null:
		_check(false, "New Game tells the opening first")
		t.queue_free()
		return
	for i in 300:
		await process_frame
		if s.at == 0 and s.t > 0.5:
			break
	_check(not is_instance_valid(t) and s.at == 0 and paused, "New Game tells the opening first, and the main menu is gone behind it")
	Input.parse_input_event(_key_event(KEY_ESCAPE))
	await _idle(3)
	_check(s.ending and not paused and Growth.level == 1 and lofi.max_hp == 100 and lofi.hp == 100 and not Progress.opened.has("gate_ice"), "and then it really is a new game (level %d, %d health)" % [Growth.level, lofi.max_hp])
	Progress.forget()


## The big ground paintings come in parts (tools/art/split_grounds.py), so that new land does not stop the game for a moment.
func _test_ground_parts() -> void:
	print("The ground paintings in their parts")
	for land: String in ["road", "open", "pass"]:
		var dir := "res://art/world/%s/parts/" % land
		if not FileAccess.file_exists(dir + "made.json"):
			print("  (not made here: the game takes the whole pictures)")
			return
		var made: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "made.json"))
		var old := []
		var holes := []
		for g: Dictionary in (JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/%s.json" % land)) as Dictionary)["grounds"]:
			if not made.has(g["name"]) or made[g["name"]]["mark"][0] != FileAccess.get_md5(g["texture"]):
				old.append(g["name"])
			var size := Vector2(g["size"][0], g["size"][1])
			var parts := Outland.parts_of(g["texture"], size)
			var covers := 0.0
			for p: Array in parts:
				var r: Rect2 = p[1]
				covers += r.get_area()
				if parts.size() < 9 or not ResourceLoader.exists(p[0]) or not Rect2(Vector2.ZERO, size).encloses(r) or (load(p[0]) as Texture2D).get_size() != r.size + Vector2(8, 8):
					holes.append(p[0])
			if not is_equal_approx(covers, size.x * size.y):
				holes.append(g["name"])
		_check(old.is_empty(), "%s: the parts are cut from the paintings as they are now%s" % [land, "" if old.is_empty() else ", run tools/art/make_small.py: %s" % [old]])
		_check(holes.is_empty(), "%s: they cover them without a hole %s" % [land, holes])


func _test_open_land() -> void:
	print("The open land: the thaw and the rock spires")
	var lofi := await _on_road(Vector2(11440, -300))
	var land := _world.get_child(0).get_node("OpenLand") as Outland
	for e in _story().encounters:                  # nobody disturbs the walk
		e.set_physics_process(false)
	Input.action_press("move_right")
	Input.action_press("move_up")
	await _frames(100)
	Input.action_release("move_up")
	await _frames(40)
	_release_all()
	_check(lofi.global_position.x > 11950.0 and lofi.global_position.y < -380.0, "he runs up from the camp into the thaw (%s)" % lofi.global_position)
	land.look(lofi.global_position, true)
	var near := land.tiles.filter(func(t: Dictionary) -> bool: return t["loaded"])
	_check(near.size() >= 1 and near.size() < 12 and (near[0]["standing"] as Node2D).get_child_count() == (near[0]["props"] as Array).size(), "the pictures near him are there with all their pieces, the far ones not (%d of 12)" % near.size())
	await _frames(30)
	_check(Weather.kind == "rain" and _world.get_child(0).hud.area == "The Thaw", "here it rains (%s, %s)" % [Weather.kind, _world.get_child(0).hud.area])
	lofi.global_position = Vector2(14110, -2010)
	land.look(lofi.global_position, true)
	await _frames(20)
	_check(Weather.kind == "clear", "and between the rock spires it stops")
	var trails := get_nodes_in_group("snow_trail").filter(func(t: Node2D) -> bool: return Rect2(t.global_position, t.get("area")).has_point(Vector2(13300, -1990)))
	_check(not trails.is_empty() and trails.any(func(t: SnowTrail) -> bool: return t.surface_at(Vector2(13700, -2050)) > 0.5) and trails.all(func(t: SnowTrail) -> bool: return t.surface_at(Vector2(14600, -2250)) < 0.5), "his feet leave prints in the snow, not in the grass")
	var fire: SaveFire = _story().fires["valley"]
	_check(fire.has_node("Ring") and not fire.lit, "a cold ring of stones waits there")
	lofi.global_position = fire.global_position + Vector2(-260, -6)
	Input.action_press("move_right")
	await _frames(90)
	_release_all()
	_check(lofi.global_position.distance_to(fire.global_position) > 100.0 and (lofi.global_position.x < fire.global_position.x or absf(lofi.global_position.y - fire.global_position.y) > 50.0), "that he can't walk through")
	fire.kindle()
	await _frames(3)
	_check(fire.lit and fire.has_node("Fire") and (fire.get_node("Fire/Burning") as Sprite2D).global_position.distance_to(fire.global_position) < 260.0, "and it burns where it stands")
	# behind the biggest rock spire
	lofi.global_position = Vector2(15030, -2330)
	land.look(lofi.global_position, true)
	await _frames(40)
	var over: Array = land.tiles.filter(func(t: Dictionary) -> bool: return t["loaded"]).map(func(t: Dictionary) -> Array: return (t["standing"] as Node2D).get_children())
	var lines := 0
	var solid := true
	for list: Array in over:
		for n: Node in list:
			var see := n.get_node_or_null("SeeThrough") as SeeThrough
			if see and not see.outline_of(lofi).is_empty():
				lines += 1
				solid = solid and is_equal_approx((n.get_node("Sprite") as Sprite2D).self_modulate.a, 1.0)
	_check(_on_floor(Vector2(15030, -2330)) and _on_floor(Vector2(14700, -2150)) and not _on_floor(Vector2(15100, -1800)), "he can go behind the tall rocks, only their feet are solid")
	_check(SeeThrough.any_covering() and lines >= 1 and solid, "the rock stays solid and shows his outline while he is there")
	Input.action_press("move_left")
	await _frames(150)
	_release_all()
	_check(lofi.global_position.x < 14500.0, "he runs along behind it and out again (%s)" % lofi.global_position)
	# a rock spire between a wolf and him
	lofi.global_position = Vector2(12900, -1450)
	land.look(lofi.global_position, true)
	await _frames(3)
	var w := DireWolf.new()
	w.position = Vector2(12950, -2820)
	w.target = lofi
	_world.get_child(0).get_node("World").add_child(w)
	var space := lofi.get_world_2d().direct_space_state
	_check(not Ground.clear_way(space, w.global_position, lofi.global_position), "a wolf behind a spire can't see a way")
	lofi.invincible = true
	var came := false
	for i in 700:
		if i % 15 == 0:
			Ways.show([w], lofi)
		await physics_frame
		if w.global_position.distance_to(lofi.global_position) < 420.0:
			came = true
			break
	_check(came, "but it finds one round the rock (%s)" % w.global_position)
	lofi.invincible = false
	w.queue_free()
	var off: Array[String] = []
	var close: Array[String] = []
	for e in _story().encounters:
		for m: Dictionary in e.who:
			if not _on_floor(m["at"]):
				off.append(e.name)
			for f: SaveFire in _story().fires.values():
				if (m["at"] as Vector2).distance_to(f.global_position) < 1300.0 and float((m["at"] as Vector2).x) > 11900.0:
					close.append("%s at %s" % [e.name, f.id])
	_check(off.is_empty() and close.is_empty(), "everyone stands on the floor, and nobody near a fire (off %s, close %s)" % [off, close])


func _test_village_gate() -> void:
	print("The village gate that Ullr froze shut, and the way down")
	var lofi := await _on_road(Vector2(4749, -1330))
	var village := _world.get_child(0) as Room
	var land := village.get_node("VillageGate") as Outland
	var ice := (land.tiles[0]["standing"] as Node2D).get_node_or_null("GateIce") as Breakable
	_check(village.zones.size() == 9 + int(BossFight.here()) and village.link_zones.size() == 8 and land.tiles[0]["loaded"] and ice != null, "above the training yard stands the gate, and it is full of ice")
	Input.action_press("move_up")
	await _frames(150)
	_release_all()
	var stopped := lofi.global_position.y
	_check(stopped > -1860.0 and stopped < -1500.0, "he can't get through (y %.0f)" % stopped)
	ice.take_hit(1, lofi.global_position, Vector2.UP)
	await _frames(20)
	var wall: Node2D = ice._ice
	var bits := func() -> int: return (land.tiles[0]["standing"] as Node2D).get_children().filter(func(c: Node) -> bool: return c.get("vz") != null).size()
	_check(wall._stands.size() == 13 and int(bits.call()) > 8 and wall._stands.any(func(d: Dictionary) -> bool: return d["shown"] >= 60.0), "the first blow cracks it and brings down two of its fifteen crystals (%d pieces)" % bits.call())
	for i in 4:
		ice.take_hit(1, lofi.global_position, Vector2.UP)
	_check(wall._stands.size() == 8 and not ice.is_broken and not Progress.opened.has("gate_ice"), "five blows are not enough")
	ice.take_hit(1, lofi.global_position, Vector2.UP)
	await _frames(2)
	_check(ice.is_broken and Progress.opened.has("gate_ice") and Progress.has_save(), "with the sixth it shatters, and that is kept")
	_check(int(bits.call()) > 90, "in many splinters (%d)" % bits.call())
	Input.action_press("move_up")
	await _frames(110)
	_release_all()
	_check(lofi.global_position.y < stopped - 250.0, "now he runs through (y %.0f)" % lofi.global_position.y)
	await _frames(60 * 8)
	_check(int(bits.call()) == 0, "and the splinters have melted")
	var crystal: Breakable = null
	land.look(Vector2(5900, -700), true)
	for t in land.tiles:
		for c in (t["standing"] as Node2D).get_children():
			if c is Breakable and c != ice:
				crystal = c
	crystal.take_hit(2, lofi.global_position, Vector2.RIGHT)
	_check(crystal.is_broken and not Progress.opened.has("ice_shards_05"), "the ice crystals in the gully break too, but grow back another day")
	var blank: Array[Vector2] = []
	for p: Vector2 in [Vector2(4300, -520), Vector2(4650, -950), Vector2(4820, -1650), Vector2(5160, -1940), Vector2(5700, -1840), Vector2(5900, -1200), Vector2(5760, -400), Vector2(5850, 100), Vector2(6000, 560), Vector2(6030, 900), Vector2(6025, 1200)]:
		for vp: Vector2 in [Vector2(1280, 720), Vector2(1560, 720)]:
			var f := village._frame(p, p + Vector2(0, -60), vp)
			var z := village._cover_zoom(Vector2(f.x, f.y), f.z, vp)
			var see := Rect2(Vector2(f.x, f.y) - vp / (2.0 * z), vp / z)
			if z > 0.75 or not see.grow(-40.0).has_point(p):
				blank.append(p)
	_check(blank.is_empty(), "all the way down the camera sees him and stays on the paintings (%s)" % [blank])
	lofi.global_position = Vector2(6036, 640)
	await _frames(3)
	Input.action_press("move_down")
	await _frames(170)
	_release_all()
	_check(lofi.global_position.y > 1000.0, "and the gully comes out on the snowfield (%s)" % lofi.global_position)
	_story().everyone_back()                         # a rest
	await _frames(2)
	var there := func(what: String) -> bool: return land.tiles.any(func(t: Dictionary) -> bool: return is_instance_valid(t["standing"]) and (t["standing"] as Node2D).get_children().any(func(c: Node) -> bool: return c is Breakable and String(c.name).begins_with(what) and not c.is_queued_for_deletion()))
	_check(there.call("IceShards05") and not there.call("GateIce"), "after a rest the crystals stand again, the gate stays open")
	Progress.save()
	Progress.reset()
	_story().things_again()
	await _frames(2)
	_check(there.call("GateIce"), "in a new game it is frozen again")
	Progress.restore()
	_story().carry_on()
	await _frames(2)
	_check(not there.call("GateIce") and Progress.opened.has("gate_ice"), "and a game that goes on finds it open")
	Progress.forget()


## What sets Lofi on his way: the training ground first, then the chief, the sick child, the merchant, and out after Ullr. Played by
## somebody who follows the blue light and speaks to whom it shows him; before that by somebody who doesn't.
func _test_village_path() -> void:
	print("The village sends him on his way")
	DirAccess.remove_absolute(FirstSteps.file)
	FirstSteps.live = true
	var lofi := await _on_road(Vector2(1300, 1840))
	var story := _story()
	var world := story.world
	var steps := story.get_node("FirstSteps") as FirstSteps
	var hud := story.room.hud
	var gate := _world.get_child(0).get_node("VillageGate") as Outland
	var wall := story.path._wall
	await _frames(20)
	_check(VillagePath.step() == "" and not VillagePath.holds() and hud.objective == "Find Ullr's trail" and wall.collision_layer == 0, "a game from before this asks nothing of him, and nothing holds him")
	var bad := []
	var box := DialogueBox.open(self, [{"name": "Lofi", "portrait": "lofi_standin", "text": "..."}])
	await _idle(2)
	for f in DirAccess.get_files_at("res://data/dialogue"):
		var talks: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogue/" + f))
		for lines: Array in ((talks as Dictionary).values() if talks is Dictionary else [talks]):
			for l: Dictionary in lines:
				box._text.text = l["text"]
				if not ResourceLoader.exists("res://art/ui/portraits/%s.png" % l["portrait"]) or str(l["text"]).contains("\u2014") or box._text.get_line_count() > 3:
					bad.append(l["text"])
	_check(bad.is_empty() and box._text.get_line_count() == box._text.get_visible_line_count(), "everybody who speaks has a face, and what they say fits into the box %s" % [bad])
	box.free()
	DialogueBox.active = false
	Story.begin_anew(self)
	await _frames(40)
	_check(VillagePath.step() == "training" and VillagePath.holds() and hud.objective == "Go to the training ground" and steps.now == "" and not DialogueBox.active, "a new game: he has just woken up (%s)" % hud.objective)
	var said := await _listen(120)
	_check(said.begins_with("Chief: Lofi!") and said.contains("training ground first") and Progress.told.has("called") and Progress.has_save(), "the chief calls him and sends him to the training ground first")
	await _frames(20)
	_check(steps.now == "run", "then come the first lessons (%s)" % steps.now)
	# somebody who goes his own way
	lofi.global_position = Vector2(4760, 1640)
	Input.action_press("move_right")
	said = await _listen(200)
	_check(said.contains("training ground first"), "at the end of the street he remembers what the chief said")
	await _frames(120)
	lofi._start_flash_step(Vector2.RIGHT)
	await _frames(60)
	_release_all()
	_check(lofi.global_position.x < VillagePath.ROAD.position.x + 2.0 and not DialogueBox.active, "and doesn't leave, whatever he presses (x %.0f)" % lofi.global_position.x)
	lofi.global_position = Vector2(3000, 1000)
	await _frames(5)
	lofi.global_position = VillagePath.GATE + Vector2(0, 60)
	gate.look(lofi.global_position, true)
	said = await _listen(60)
	var ice := (gate.tiles[0]["standing"] as Node2D).get_node("GateIce") as Breakable
	for i in 8:
		ice.take_hit(1, lofi.global_position, Vector2.UP)
	_check(said.contains("training ground first") and not ice.is_broken and ice.hp == ice.max_hp and ice._ice._whole and steps.now != "gate", "nor through the gate: the ice holds, and not a crystal falls")
	var meet := func(who: String) -> String:
		lofi.global_position = (world.get_node(who) as Node2D).global_position + Vector2(50, 70)
		await _frames(35)
		await _press_for("interact", 2)
		return await _listen(10)
	_check((await meet.call("Elder")).contains("The training ground first") and (await meet.call("SleepyChild")).begins_with("Mother:"), "the chief sends him up again, and the child is asleep")
	said = await meet.call("RoundOne")
	_check(said.begins_with("Merchant: The chief") and PauseMenu.trading == null, "the merchant sends him to the chief, and sells nothing yet")
	# and somebody who follows the light
	lofi.global_position = Vector2(1300, 1840)
	await _frames(5)
	Input.action_press("move_right")
	await _frames(130)
	_release_all()
	var off := await _run_along(lofi, steps, steps._routes["to_the_yard"])
	_check(off < 60.0 and steps.now == "attack", "the light leads him up to the dummy (%.0f px from it; %s)" % [off, steps.now])
	(world.find_child("TrainingDummy", true, false) as Node2D).call("take_hit", 3, lofi.global_position, Vector2.RIGHT)
	await _frames(130)
	_check(VillagePath.step() == "chief" and hud.objective == "Speak to the chief" and steps.now == "roll" and not DialogueBox.active, "the dummy is down: he has trained, and the roll and the flash step come first (%s, %s)" % [hud.objective, steps.now])
	lofi._start_roll(Vector2.LEFT)
	await _frames(130)
	lofi._start_flash_step(Vector2.RIGHT)
	said = await _listen(300)
	_check(said.begins_with("Hunter:") and said.contains("go down to the chief"), "then the hunter sends him down to the chief")
	await _frames(100)
	_check(steps.now == "chief" and await _light_shows(steps), "the light leads there (%s)" % steps.now)
	off = await _run_along(lofi, steps, steps._routes["to_the_chief"])
	_check(off < 60.0 and (world.get_node("Elder/Talk") as TalkSpot).near, "he comes to the chief's hut (%.0f px)" % off)
	await _press_for("interact", 2)
	said = await _listen(10)
	_check(said.contains("Lofi: I told him to use it for our village, and let the rest of the world change.") and said.contains("yetis stand above every other creature") and said.contains("bring the gem home") and said.contains("the merchant"),
			"Lofi wants to save just the village, the chief tells him why Ullr wants the whole world frozen")
	Progress.reset()
	_check(Progress.restore() and Progress.told.has("chief") and VillagePath.step() == "child" and not VillagePath.holds(), "that is kept, and he may go")
	await _frames(5)
	_check(wall.collision_layer == 0 and hud.objective == "See the sick child" and steps.now == "child", "the road is open; the sick child is next (%s, %s)" % [hud.objective, steps.now])
	off = await _run_along(lofi, steps, steps._routes["to_the_child"])
	await _press_for("interact", 2)
	said = await _listen(10)
	_check(off < 60.0 and said.begins_with("Child: Lofi?") and said.contains("Mother:") and VillagePath.step() == "merchant", "he looks in on the sick child (%.0f px)" % off)
	await _frames(20)
	off = await _run_along(lofi, steps, steps._routes["to_the_merchant"])
	var shop := world.get_node("RoundOne/Trade") as TalkSpot
	_check(off < 60.0 and shop.near and shop.word == "Talk" and hud.objective == "Visit the merchant", "down the stairs and over the footbridge to the merchant (%.0f px)" % off)
	await _press_for("interact", 2)
	said = await _listen(10)
	await _idle(3)
	_check(said.contains("150 mork") and VillagePath.step() == "leave" and shop.word == "Trade" and PauseMenu.trading == null, "he hears about the vines")
	await _press_for("interact", 2)
	await _idle(3)
	_check(PauseMenu.trading == null and not DialogueBox.active, "one press too many at the end of a talk starts nothing")
	await _frames(35)
	await _press_for("interact", 2)
	await _idle(3)
	_check(PauseMenu.trading != null and paused, "and from now on they trade")
	(PauseMenu.trading as TradePage).close()
	await _idle(3)
	await _frames(20)
	_check(steps.now == "leave" and await _light_shows(steps) and hud.objective == "Follow Ullr's trail", "then off after Ullr (%s)" % steps.now)
	off = await _run_along(lofi, steps, steps._routes["from_the_merchant"])
	await _frames(20)
	_check(off < 60.0 and Progress.told.has("out") and VillagePath.step() == "" and not steps.now in FirstSteps.PATH, "out onto the snowfield, and the village asks nothing more (%.0f px, %s)" % [off, steps.now])
	_check((await meet.call("Elder")).contains("Find him before he finds the gem") and (await meet.call("SleepyChild")).contains("Did you find him"), "whoever comes back is known")
	# the other way out
	Progress.told.erase("out")
	Progress.told.erase("sent")
	lofi.global_position = VillagePath.GATE + Vector2(0, 50)
	gate.look(lofi.global_position, true)
	ice = (gate.tiles[0]["standing"] as Node2D).get_node("GateIce") as Breakable
	await _frames(100)
	_check(steps.now == "gate" and await _light_shows(steps) and not DialogueBox.active, "up at the gate it speaks of the ice (%s)" % steps.now)
	ice.take_hit(6, lofi.global_position, Vector2.UP)
	await _frames(130)
	_check(ice.is_broken and steps.now == "", "which breaks now, and behind it there are only the tracks (%s)" % steps.now)
	lofi.global_position = steps._routes["to_the_gate"][0]
	await _frames(5)
	off = await _run_along(lofi, steps, steps._routes["to_the_gate"])
	_check(off < 60.0, "(and the way up to the gate can be run as the light shows it: %.0f px)" % off)
	FirstSteps.live = false
	DirAccess.remove_absolute(FirstSteps.file)
	Progress.forget()


## Over every enemy stands its level, and its health while it fights him.
func _test_foe_tags() -> void:
	print("Levels and health bars over the enemies")
	var lofi := await _on_road(Vector2(5600, 1650))
	lofi.invincible = true
	var story := _story()
	var tags := story.room.get_node_or_null("FoeTags") as FoeTags
	_check(tags != null and tags.layer < 20 and tags.layer > 4, "one painter for all of them, over the night and under the HUD")
	var woods: Encounter = story.encounters[0]
	lofi.global_position = woods.global_position + Vector2(-900, 0)
	for i in 240:
		await physics_frame
		if not woods.living.is_empty():
			break
	var wolf: DireWolf = woods.living[0]
	wolf.set("target", null)
	var t := tags.tag(wolf)
	_check(t["level"] == 1 and not t["bar"] and not t["red"], "a wolf that has not seen him: only its level (%s)" % [t])
	lofi.global_position = wolf.global_position + Vector2(-330, 40)
	for i in 300:
		await physics_frame
		if woods.awake:
			break
	await _frames(20)
	t = tags.tag(wolf)
	_check(woods.awake and t["bar"] and t["health"] == 1.0 and float(tags._know[wolf.get_instance_id()]["bar"]) > 0.9, "it is after him: its health bar is there")
	wolf.take_hit(1, lofi.global_position, Vector2.RIGHT)
	await _frames(3)
	t = tags.tag(wolf)
	_check(t["health"] < 0.95 and t["health"] > 0.2 and float(tags._know[wolf.get_instance_id()]["lag"]) > t["health"], "a blow takes its share of it (%.2f left), and one sees what it took" % t["health"])
	lofi.global_position = Vector2(5600, 1650)
	woods.calm()
	await _frames(40)
	_check(woods.living.is_empty() or not tags.tag(woods.living[0]).get("bar", false), "it lets him be: only the level again")
	Growth.level = 1
	var strong := Encounter.enemy("yeti", 7)
	strong.position = lofi.global_position + Vector2(500, 0)
	story.world.add_child(strong)
	await _frames(3)
	t = tags.tag(strong)
	_check(t["level"] == 7 and t["red"], "far stronger than he is: in red, as on the map")
	Growth.level = 6
	_check(not tags.tag(strong)["red"], "until he has caught up")
	Growth.level = 1
	strong.call("take_hit", 99, lofi.global_position, Vector2.RIGHT)
	await _frames(2)
	_check(tags.tag(strong).is_empty(), "nothing stands over the dead")
	if LateArt.PACKS.has("yeti_shield") and LateArt.has("yeti_shield") and LateArt.has("yeti_dagger"):
		var guard := Encounter.enemy("shield", 4)
		guard.position = lofi.global_position + Vector2(420, 60)
		story.world.add_child(guard)
		await _frames(4)
		guard.call("take_hit", 1, lofi.global_position, Vector2.RIGHT)
		await _frames(2)
		t = tags.tag(guard)
		_check(t["shield"] > 0.3 and t["shield"] < 1.0 and t["health"] == 1.0, "his shield has a bar of its own, and it goes first (%.2f)" % t["shield"])
		guard.queue_free()
		var assassin := Encounter.enemy("dagger", 5)
		assassin.position = lofi.global_position + Vector2(420, -60)
		story.world.add_child(assassin)
		await _frames(4)
		_check(tags.tag(assassin)["level"] == 5, "the assassin has one too")
		(assassin.get("view") as CanvasItem).visible = false
		_check(tags.tag(assassin).is_empty(), "but between two portals nothing gives him away")
		assassin.queue_free()
	for f in get_nodes_in_group("foxes"):
		_check(tags.tag(f).is_empty(), "a fox is nobody's enemy")
		break
	_check(story.boss == null or story.boss.level == 15, "the story's mammoth is level 15")
	_check([1, 2, 10, 20, 30].all(func(n: int) -> bool: return Survival.foe_level(n) == n), "in survival they are as strong as the wave's number")
	lofi.invincible = false
	Progress.forget()


## Whom his blows are for, without a button and without holding on to anybody.
func _test_soft_target() -> void:
	print("Whom Lofi means")
	var lofi := await _setup()
	lofi.mouse_enabled = false
	lofi.tuning = lofi.tuning.duplicate()
	lofi.tuning.hitstop_time = 0.0
	var wolf := func(who: Lofi, at: Vector2) -> DireWolf:                     # it only stands there, seen from him
		var w := DireWolf.new()
		w.max_hp = 60
		w.target = who
		w.position = who.global_position + at
		who.get_parent().add_child(w)
		w.set_physics_process(false)
		w.state = DireWolf.S.CHASE
		return w
	var look := func(push: Vector2) -> Node2D:                                # (as if he had meant nobody before)
		lofi.meant._foe = null
		return lofi.meant.look(push)
	var a: DireWolf = wolf.call(lofi, Vector2(260, 0))
	var b: DireWolf = wolf.call(lofi, Vector2(-150, 0))
	await _frames(2)
	_check(look.call(Vector2.RIGHT) == a and look.call(Vector2(-0.9, 0.4)) == b, "the stick pushed: whoever stands that way, near or not")
	_check(look.call(Vector2.UP) == null and look.call(Vector2(0.4, -0.9)) == null, "pushed away from everybody: nobody")
	_check(look.call(Vector2.ZERO) == a and lofi.aim.x > 0.9, "let go: rather somebody in front of him")
	a.position = Vector2(540, 0)
	_check(look.call(Vector2.ZERO) == b, "but one behind him that he can reach before one far ahead")
	b.position = Vector2(-450, 0)
	_check(look.call(Vector2.ZERO) == a and look.call(Vector2.LEFT) == b, "out of reach only somebody straight ahead, or where he pushes")
	a.position = Vector2(700, 0)
	_check(look.call(Vector2.RIGHT) == null, "nobody seven hundred away")
	var fox: Node2D = load("res://scripts/world/fox.gd").new()
	fox.position = Vector2(170, 0)
	_world.add_child(fox)
	fox.set_physics_process(false)
	_check(look.call(Vector2.RIGHT) == null and lofi._seek(Vector2.RIGHT, false).x > 0.9, "a fox is nobody's enemy (his blade finds it all the same)")
	fox.free()
	# two of them side by side, never quite still
	a.position = Vector2(230, -40)
	b.position = Vector2(230, 40)
	var one: Node2D = look.call(Vector2.RIGHT)
	var changes := 0
	for i in 40:
		a.position.x = 230 + 25 * sin(i * 1.3)
		b.position.x = 230 + 25 * sin(i * 1.3 + 2.4)
		if lofi.meant.look(Vector2.RIGHT.rotated(0.09 * sin(i * 2.1)) if i < 20 else Vector2.ZERO) != one:
			changes += 1
			one = lofi.meant.foe()
	_check(one != null and changes == 0, "two wolves side by side: it stays with the one (%d changes in four seconds)" % changes)
	var other := a if one == b else b
	_check(lofi.meant.look(Vector2(1.0, 0.5 * signf(other.position.y))) == other, "until he pushes at the other: at once")
	a.position = Vector2(110, 0)
	b.position = Vector2(0, -80)
	_check(look.call(Vector2.ZERO) == a and lofi.meant.look(Vector2.UP) == b and lofi.meant.look(Vector2.ZERO) == b, "a flick at the other is enough: with the stick let go again he still means that one")
	a.position = Vector2(230, -40)
	b.position = Vector2(230, 40)
	for w: DireWolf in [a, b]:
		w.state = DireWolf.S.WINDUP
		_check(look.call(Vector2.RIGHT) == w, "of two alike the one that is about to leap")
		w.state = DireWolf.S.CHASE
	# the right stick
	b.position = Vector2(420, 0)
	a.position = Vector2(150, 75)
	Input.action_press("aim_right")
	await _frames(1)
	_check(look.call(Vector2.LEFT) == b, "the right stick chooses by its own way, whoever stands nearer and wherever he runs")
	Input.action_release("aim_right")
	Input.action_press("aim_up")
	await _frames(1)
	_check(look.call(Vector2.RIGHT) == null, "and never somebody it doesn't point at")
	Input.action_release("aim_up")
	# behind things, and off the screen
	var block := func(at: Vector2, size: Vector2) -> StaticBody2D:
		var s := StaticBody2D.new()
		var c := CollisionShape2D.new()
		c.shape = RectangleShape2D.new()
		(c.shape as RectangleShape2D).size = size
		s.position = at
		s.add_child(c)
		_world.add_child(s)
		return s
	a.position = Vector2(230, 0)
	b.position = Vector2(-300, 0)
	var crate: StaticBody2D = block.call(Vector2(120, 0), Vector2(40, 20))
	await _frames(2)
	_check(look.call(Vector2.RIGHT) == a, "a crate doesn't hide anybody")
	crate.free()
	var rock: StaticBody2D = block.call(Vector2(130, 0), Vector2(60, 150))
	await _frames(2)
	_check(look.call(Vector2.RIGHT) == null and look.call(Vector2.ZERO) == b, "a rock does")
	rock.free()
	a.position = Vector2(500, 0)
	lofi.camera.offset.x = -1400.0
	await _frames(3)
	_check(look.call(Vector2.RIGHT) == null and look.call(Vector2.LEFT) == b, "nobody far off whom one doesn't see on the screen")
	lofi.camera.offset.x = 0.0
	await _frames(3)
	_check(look.call(Vector2.RIGHT) == a, "back on the screen he counts again")
	# his strikes
	b.position = Vector2(-140, 0)
	lofi.face_toward(Vector2.RIGHT)
	await _press_for("attack", 2)
	_check(lofi.state == Lofi.State.ATTACK and lofi.aim.x < -0.99, "the stick let go, a strike turns round to the one within reach")
	await _frames(20)
	_check(b.hp < 60 and a.hp == 60, "and hits it")
	b.hp = 1
	a.position = lofi.global_position + Vector2(40, -120)
	for i in 60:
		if i % 12 == 0:
			Input.action_press("attack")
		elif i % 12 == 2:
			Input.action_release("attack")
		await physics_frame
		if a.hp < 60:
			break
	_release_all()
	_check(b.state == DireWolf.S.DEAD and lofi.meant.foe() == a and a.hp < 60, "it falls, and the next strike of the chain goes to the next one")
	await _frames(60)
	a.position = lofi.global_position + Vector2(150, 0)
	Input.action_press("move_up")
	Input.action_press("attack")
	await _frames(2)
	_check(lofi.state == Lofi.State.ATTACK and lofi.aim.y < -0.99, "pushed away from everybody, he strikes where he is pushed")
	_release_all()
	await _frames(60)
	a.position = lofi.global_position + Vector2(400, 150)
	Input.action_press("move_right")
	await _frames(14)
	_check(lofi.meant.foe() == a and absf(lofi.velocity.y) < 1.0 and lofi.aim.x > 0.999, "running he means it already, but his way isn't bent towards it")
	_release_all()
	await _frames(60)
	var from := lofi.global_position
	a.position = from + Vector2(330, 0)
	a.hp = 60
	lofi.face_toward(Vector2.LEFT)
	await _press_for("attack", 2)
	await _frames(22)
	var went := lofi.global_position.distance_to(from)
	_check(a.hp < 60 and went > 85.0 and went < 81.5 * lofi.tuning.target_lunge, "one at the end of his reach: his lunge gets a little longer (%d px), and he hits it" % went)
	await _frames(60)
	# with the mouse, and switched off
	lofi.global_position = Vector2.ZERO
	a.position = Vector2(200, 0)
	b = wolf.call(lofi, Vector2(-90, -190))
	var cursor := func(at: Vector2) -> void:
		for i in 8:
			lofi.mouse_aim = true
			lofi.fake_cursor = at
			await physics_frame
	await cursor.call(Vector2(-90, -220))
	_check(lofi.meant.foe() == b, "with the mouse it is the one under the cursor")
	await cursor.call(Vector2(-60, 200))
	_check(lofi.meant.foe() == null, "and nobody when nobody is there")
	Input.action_press("attack_mouse")
	await cursor.call(Vector2(-60, 200))
	Input.action_release("attack_mouse")
	_check(lofi.state == Lofi.State.ATTACK and lofi.aim.distance_to(Vector2(-60, 200).normalized()) < 0.03, "his strikes go where it points, as before")
	lofi.mouse_aim = false
	lofi.fake_cursor = Vector2.INF
	await _frames(60)
	lofi.tuning.target_range = 0.0
	lofi.global_position = Vector2.ZERO
	lofi.face_toward(Vector2.LEFT)
	await _frames(10)
	await _press_for("attack", 2)
	_check(lofi.meant.foe() == null and lofi.aim.x < -0.99, "switched off, nobody is meant and a strike goes straight ahead")
	# in the story: the gold corners, and his vines
	lofi = await _on_road(Vector2(5600, 1650))
	for e in _story().encounters:
		e.set_physics_process(false)
	lofi.face_toward(Vector2.RIGHT)
	await _frames(40)
	a = wolf.call(lofi, Vector2(220, 0))
	b = wolf.call(lofi, Vector2(-300, 30))
	var tags := _story().room.get_node("FoeTags") as FoeTags
	var corners := func() -> Array: return [a, b].map(func(w: DireWolf) -> float: return float(tags._know.get(w.get_instance_id(), {}).get("meant", 0.0)))
	await _idle(24)
	_check(corners.call() == [1.0, 0.0], "gold corners close in round the level of the one he means (%s)" % [corners.call()])
	Input.action_press("move_left")
	await _frames(8)
	await _idle(12)
	_release_all()
	_check(corners.call() == [0.0, 1.0], "a push at the other one, and they are round that (%s)" % [corners.call()])
	await _frames(40)
	Vines.live = true
	Progress.owned["vine"] = true
	a.position = lofi.global_position + Vector2(700, 0)
	b.position = lofi.global_position + Vector2(-440, 60)
	lofi.face_toward(Vector2.RIGHT)
	await _frames(8)
	_check(lofi.meant.foe() == null and lofi.knows_vines(), "nobody near or straight ahead: nobody is marked ...")
	await _press_for("vine", 2)
	_check(lofi.state == Lofi.State.VINE and lofi.aim.x < -0.9 and lofi.meant.foe() == b, "... but his vines look round for somebody before they are wasted")
	await _frames(130)
	b.free()
	a.position = lofi.global_position + Vector2(800, 0)
	await _idle(20)
	_check(lofi.meant.foe() == null and tags._know.values().all(func(k: Dictionary) -> bool: return k["meant"] == 0.0), "nobody there any more: no corners anywhere")
	_release_all()
	Progress.forget()


# --- How the drawings are read (31 Dec: the drawing files carry no shrunken copies of the sheets any more) ------------------------

## Whoever is drawn from one of the big sheets has to be read at four spots, or he would flicker in small windows.
func _test_read_finely() -> void:
	print("\n[drawings are read finely]")
	var lofi := await _setup()
	var views := lofi.rig.get_children().filter(func(n: Node) -> bool: return n is SpriteView)
	var plain := []
	for v: SpriteView in views:
		for part in ["Body", "BodyAtk"]:
			if v.has_node(part) and not Fine.reads(v.get_node(part)):
				plain.append("%s/%s" % [v.name, part])
	_check(views.size() > 0 and plain.is_empty(), "Lofi, from every side and in every move (%d views%s)" % [views.size(), "" if plain.is_empty() else ", not: " + ", ".join(plain)])
	_check(Fine.reads(SpriteView.make("d11").get_node("Body")), "his in-between sides too")
	for who: Array in [["dire_wolf", 1], ["dire_wolf", -1], ["yeti_club", -1], ["mammoth", -1], ["stone_golem", -1]]:
		var b := BeastView.new()
		b.who = who[0]
		b.coat = who[1]
		_world.add_child(b)
		_check(Fine.reads(b._body), "%s%s" % [who[0], " in another coat" if who[1] >= 0 else ""])
		IcePatch.wet(b._body, who[1])
		_check(Fine.reads(b._body), "... and in the water")
	var villager := Villager.new()
	villager.who = "mother"
	_world.add_child(villager)
	_check(Fine.reads(villager._sprite), "the villagers")
	# a shader that can't be read has no settings (the engine only says so in passing, and draws nothing)
	for file: String in ["coat", "ice_under", "scene_grade"]:
		_check((load("res://scripts/fx/%s.gdshader" % file) as Shader).get_shader_uniform_list().size() > 0, "%s.gdshader can be read" % file)
	await _frames(2)
