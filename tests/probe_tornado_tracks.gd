extends "res://tests/run_tests.gd"
## How well Lofi's tornado finds and keeps those it goes after. They fight for real; Lofi runs about.
##   godot --headless --fixed-fps 60 --path. --script res://tests/probe_tornado_tracks.gd -- <kind,kind...> [runs=8] [level=5] [lofi=runs|stands]

func _run() -> void:
	FirstSteps.live = false
	Shuffle.live = false
	FirstSteps.file = "user://probe_tracks_%d.json" % OS.get_process_id()
	var kinds: PackedStringArray = []
	var runs := 8
	var level := 5
	var stands := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("runs="):
			runs = int(a.substr(5))
		elif a.begins_with("level="):
			level = int(a.substr(6))
		elif a.begins_with("lofi="):
			stands = a.ends_with("stands")
		else:
			kinds = a.split(",")
	var when: Array[float] = []
	var kept := 0.0
	var of := 0
	var missed := 0
	for r in runs:
		seed(100 + r)
		var lofi := await _setup()
		lofi.mouse_enabled = false
		Growth.level = level
		Progress.owned = {"tornado": true}
		lofi.hp = 99999
		lofi.max_hp = 99999
		var them: Array[Node2D] = []
		for i in kinds.size():
			var e: Node2D
			if kinds[i] == "fox":
				e = load("res://scripts/world/fox.gd").new()
			else:
				e = DireWolf.new() if kinds[i] == "wolf" else YetiMob.make(kinds[i])
				e.set("target", lofi)
			e.set("max_hp", 5000)
			var a := TAU * i / kinds.size() + randf() * 0.8
			e.position = Vector2(cos(a), sin(a) * 0.5) * randf_range(420.0, 760.0)
			_world.add_child(e)
			them.append(e)
		var turn := randf() * TAU
		for i in 150:                                      # they come at him, and he is on the move
			_run_about(lofi, i / 60.0 + turn, stands)
			await physics_frame
		_release_all()
		lofi._start_tornado((them[0].global_position - lofi.global_position).normalized())
		var it: Tornado = null
		while it == null:
			await physics_frame
			for n in get_nodes_in_group("tornado"):
				if not (n as Tornado).over:
					it = n
		var first := {}
		var held := {}
		var steps := 0
		while is_instance_valid(it) and not it.over:
			steps += 1
			_run_about(lofi, steps / 60.0 + turn, stands)
			await physics_frame
			for i in them.size():
				if is_instance_valid(them[i]) and them[i].get_node_or_null("Whirled") != null:
					held[i] = int(held.get(i, 0)) + 1
					if not first.has(i):
						first[i] = steps / 60.0
		_release_all()
		for i in them.size():
			of += 1
			if first.has(i):
				when.append(first[i])
				kept += float(held[i]) / steps
			else:
				missed += 1
	when.sort()
	print("%s, level %d, Lofi %s: %d of %d caught, half of them after %.1f s, nine of ten after %.1f s; in it for %d percent of its time (%.1f s)" % [
		",".join(kinds), level, "stands" if stands else "runs", of - missed, of, when[when.size() / 2] if when.size() else -1.0, when[int(when.size() * 0.9)] if when.size() else -1.0, roundi(100.0 * kept / of), Tornado.lasts(level)])
	quit()


func _run_about(_lofi: Lofi, t: float, stands: bool) -> void:
	if stands:
		return
	var way := Vector2.from_angle(sin(t * 0.7) * 3.0 + t * 0.6)
	for pair: Array in [["move_right", way.x > 0.35], ["move_left", way.x < -0.35], ["move_down", way.y > 0.35], ["move_up", way.y < -0.35]]:
		if pair[1]:
			Input.action_press(pair[0])
		else:
			Input.action_release(pair[0])
