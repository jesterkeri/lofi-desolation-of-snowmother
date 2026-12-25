extends SceneTree
## The same fight again and again on open ground, against a robot that can fall: what does it cost Lofi? For comparing two ways of doing something, which the trail is too long and
## too varied for (tests/soak_trail.gd).
##   Godot --headless --fixed-fps 60 --path. --script res://tests/soak_fight.gd -- --who=shield,wolf --foe=9 --level=5 [--skill=0.8] [--times=40] [--first=1]
##       [--no-aim] [--tune=target_lunge:1.0,target_threat:0] (any number of PlayerTuning)

const ROBOT := preload("res://tests/robot.gd")
const LONGEST := 90.0                       ## seconds: then nobody has won


func _arg(n: String, or_: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return or_


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	Progress.file = "user://soak_fight_%d.json" % OS.get_process_id()
	Progress.forget()
	FirstSteps.live = false
	var kinds := _arg("who", "wolf,wolf").split(",")
	var foe := int(_arg("foe", "5"))
	var first := int(_arg("first", "1"))
	var times := int(_arg("times", "40"))
	Growth.level = int(_arg("level", "5"))
	var won := 0
	var left := 0.0
	var lost := 0.0
	var took := 0.0
	var blows := 0
	var hits := 0
	for n in range(first, first + times):
		seed(n)
		var world := Node2D.new()
		root.add_child(world)
		var lofi: Lofi = load("res://scenes/player/Lofi.tscn").instantiate()
		world.add_child(lofi)
		await physics_frame
		lofi.mouse_enabled = false
		lofi.tuning = lofi.tuning.duplicate()
		for one in _arg("tune", "").split(",", false):
			lofi.tuning.set(one.get_slice(":", 0), float(one.get_slice(":", 1)))
		lofi.max_hp = Growth.lofi_health(lofi.tuning.max_hp)
		lofi.hp = lofi.max_hp
		Lofi.flasks_full = 2
		lofi.fill_flasks()
		var robot: RefCounted = ROBOT.new(lofi, float(_arg("skill", "0.8")))
		var all: Array[Node2D] = []
		var turn := randf() * TAU
		for i in kinds.size():
			var e := Encounter.enemy(kinds[i], foe)
			e.position = Vector2.from_angle(turn + TAU * i / kinds.size()) * Vector2(1.0, 0.6) * randf_range(420.0, 560.0)
			e.set("target", lofi)
			world.add_child(e)
			all.append(e)
			e.connect("died", func(_a: Node2D, _b: bool) -> void: lost += 0.0)
		var was := lofi.hp
		var t := 0
		var state := lofi.state
		while t < 60 * LONGEST and lofi.state != Lofi.State.DEAD and all.any(func(e: Variant) -> bool: return is_instance_valid(e) and int(e.hp) > 0):
			robot.play(Vector2.ZERO)
			await physics_frame
			t += 1
			if lofi.hp < was:
				lost += float(was - lofi.hp) / lofi.max_hp
				hits += 1
			was = lofi.hp
			if lofi.state == Lofi.State.ATTACK and state != Lofi.State.ATTACK:
				blows += 1
			state = lofi.state
		robot.let_go()
		won += int(lofi.state != Lofi.State.DEAD and t < 60 * LONGEST)
		left += float(maxi(lofi.hp, 0)) / lofi.max_hp
		took += t / 60.0
		world.queue_free()
		await process_frame
	print("%-26s level %d against %d%s%s: won %d of %d | loses %3d%% of his health in %.1f hits | %.1f s a fight | %d%% left" % [_arg("who", ""), Growth.level, foe, "  NO AIM" if "--no-aim" in OS.get_cmdline_user_args() else "",
		"  " + _arg("tune", "") if _arg("tune", "") != "" else "", won, times, roundi(lost / times * 100.0), float(hits) / times, took / times, roundi(left / times * 100.0)])
	Progress.forget()
	quit()
