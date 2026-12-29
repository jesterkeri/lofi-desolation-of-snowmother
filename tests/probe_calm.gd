extends "res://tests/probe_mouse.gd"
## Is the way round a thing calm? The button held for eight seconds, 24 directions from open places (--calm). And does a roll, a flash step, a whole combo with its slam,
## or a crowd that pushes him ever leave him inside a thing or in a gap (--moves)?
const PLACES: Array[Vector2] = [Vector2(22720, -4960), Vector2(22400, -4300), Vector2(23500, -5000), Vector2(23900, -4400), Vector2(21800, -4750), Vector2(23300, -3850)]

func _run() -> void:
	seed(1)
	Progress.file = "user://probe_calm_%d.json" % OS.get_process_id()
	Progress.forget()
	var surv: Survival = load("res://scenes/survival/Survival.tscn").instantiate()
	root.add_child(surv)
	surv.set_physics_process(false)
	var lofi := surv.lofi
	lofi.max_hp = 1000000
	lofi.hp = 1000000
	await create_timer(1.0).timeout
	lofi.resting = false
	var p := _arg("part", "1/1")
	var part := int(p.get_slice("/", 0)) - 1
	var of := int(p.get_slice("/", 1))
	if "--calm" in OS.get_cmdline_user_args():
		await _calm(lofi, part, of)
	else:
		await _moves(surv, lofi, part, of)
	Progress.forget()
	quit()

func _calm(lofi: Lofi, part: int, of: int) -> void:
	var n := 0
	var most := 0
	var tries := 0
	var corners := {}
	for at in PLACES:
		for k in 24:
			n += 1
			if n % of != part:
				continue
			tries += 1
			Input.action_release("move_mouse")
			lofi._goal = Vector2.INF
			lofi.fake_cursor = Vector2.INF
			lofi.global_position = at
			for i in 20: await physics_frame
			var off := Vector2.from_angle(TAU * k / 24) * Vector2(420, 300)
			lofi.fake_cursor = at + off
			lofi.mouse_enabled = true
			Input.action_press("move_mouse")
			var rounds := 0
			var was := Vector2.INF
			var turns := 0
			var dir := Vector2.ZERO
			var trail := []
			for i in 480:
				lofi.fake_cursor = lofi.global_position + off
				var before := lofi.global_position
				await physics_frame
				if lofi._round.is_finite() and not was.is_finite():
					rounds += 1
					trail.append(lofi.global_position.round())
				was = lofi._round
				var d := lofi.global_position - before
				if d.length() > 2.0:
					if dir != Vector2.ZERO and absf(dir.angle_to(d)) > 1.0:
						turns += 1
					dir = d.normalized()
			corners[rounds] = int(corners.get(rounds, 0)) + 1
			most = maxi(most, turns)
			if rounds >= 3 or turns >= 4:
				print("  from %s way %d: %d corners at %s, %d sharp turns, ends at %s" % [at, k, rounds, trail, turns, lofi.global_position.round()])
	print("CALM tries %d, corners taken {how many: tries} %s, most sharp turns %d" % [tries, corners, most])

func _moves(surv: Survival, lofi: Lofi, part: int, of: int) -> void:
	var space := lofi.get_world_2d().direct_space_state
	var free := Ground.reach(space, surv.start, 9.0, 16.0, 400000)
	var stones: Array[PackedVector2Array] = []
	for c in surv.world.get_node("ArenaWalls").get_children():
		if (c as CollisionPolygon2D).build_mode == CollisionPolygon2D.BUILD_SOLIDS:
			stones.append((c as CollisionPolygon2D).polygon)
	var n := 0
	var bad := {}
	var done := {}
	for thing: String in THINGS:
		var c: Vector2 = THINGS[thing][0]
		var r: Vector2 = THINGS[thing][1] + Vector2(50, 45)
		for k in 16:
			var from := (c + Vector2.from_angle(TAU * k / 16) * r).snapped(Vector2(16, 16))
			if not free.has(from):
				continue
			for what: String in ["roll", "flash_step", "combo", "crowd"]:
				n += 1
				if n % of != part:
					continue
				lofi.global_position = from
				lofi.velocity = Vector2.ZERO
				lofi.mouse_enabled = false
				lofi.stamina = 100.0
				lofi._flash_cooldown = 0.0
				lofi._roll_cooldown = 0.0
				for i in 12: await physics_frame
				var to := (c - from).normalized()
				lofi._set_aim(to)
				var acts: Array[String] = []
				if absf(to.x) > 0.3: acts.append("move_right" if to.x > 0 else "move_left")
				if absf(to.y) > 0.3: acts.append("move_down" if to.y > 0 else "move_up")
				for a in acts: Input.action_press(a)
				var crowd: Array[CharacterBody2D] = []
				match what:
					"roll", "flash_step":
						await physics_frame
						await physics_frame
						Input.action_press(what)
						await physics_frame
						await physics_frame
						Input.action_release(what)
						for i in 60: await physics_frame
					"combo":
						for a in acts: Input.action_release(a)
						for i in 210:
							if i % 8 == 0 and i < 150: Input.action_press("attack")
							if i % 8 == 4: Input.action_release("attack")
							await physics_frame
						Input.action_release("attack")
					"crowd":
						for j in 5:
							var b := CharacterBody2D.new()
							b.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
							b.collision_layer = 4 if lofi.collision_mask & 4 else 1
							b.collision_mask = 1 | 2
							var s := CollisionShape2D.new()
							s.shape = CircleShape2D.new()
							(s.shape as CircleShape2D).radius = 26.0
							b.add_child(s)
							lofi.get_parent().add_child(b)
							b.global_position = from - to.rotated((j - 2) * 0.5) * (60.0 + 15.0 * j)
							crowd.append(b)
						for i in 150:
							for b in crowd:
								b.velocity = (lofi.global_position - b.global_position).normalized() * 430.0
								Ground.step(b)
							await physics_frame
				for a in acts: Input.action_release(a)
				for b in crowd: b.queue_free()
				for i in 6: await physics_frame
				done[what] = int(done.get(what, 0)) + 1
				var at := lofi.global_position
				var why := ""
				for s in stones:
					if Geometry2D.is_point_in_polygon(at + Ground.FEET, s): why = "inside"
				if not Geometry2D.is_point_in_polygon(at + Ground.FEET, surv.walls): why = "outside"
				if why == "" and not free.has(Ground.nearest(free, at, 16.0)): why = "gap"
				if why == "":
					var far := 0.0
					for q in 16:
						far = maxf(far, lofi._room(at, Vector2.from_angle(TAU * q / 16) * 80.0, -1.5))
					if far < 0.9: why = "no way out"
				if why != "":
					bad[what] = int(bad.get(what, 0)) + 1
					print("  %s at the %s from %s: %s at %s" % [what, thing, from, why, at.round()])
	print("MOVES done %s, bad %s" % [done, bad])
