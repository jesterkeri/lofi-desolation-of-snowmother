extends "res://tests/probe_boss.gd"
## A robot fights a survival wave with the mammoth in it: how long, how much does it hurt, do two of them behave?
##   godot --headless --fixed-fps 60 --path. --script res://tests/probe_giants.gd -- --wave=10 [--level=5] [--skill=0.8] [--seed=1] [--most=150]

func _go() -> void:
	seed(int(_arg("seed", "1")))
	skill = float(_arg("skill", "0.8"))
	Survival.blind = true
	Progress.file = "user://probe_giants_%d.json" % OS.get_process_id()
	Growth.level = int(_arg("level", "5"))
	var wave := int(_arg("wave", "10"))
	var surv: Survival = load("res://scenes/survival/Survival.tscn").instantiate()
	surv.wave = wave - 1
	root.add_child(surv)
	current_scene = surv
	lofi = surv.lofi
	lofi.mouse_enabled = false
	var steps := 0
	var shots := _arg("shots", "")                    # pictures into this file name, one every --every seconds (not headless)
	var every := int(_arg("every", "4")) * 60
	var closest := INF
	var both := 0
	var blows := {}
	var was := {}
	var hurts := {}
	var hp := lofi.hp
	var apart_sum := 0.0
	while steps < 60 * int(_arg("most", "150")) and not surv.over and surv.wave <= wave and surv.cleared == 0:
		steps += 1
		var giants := surv._giants.filter(func(m: Variant) -> bool: return is_instance_valid(m) and m.state != Mammoth.S.DEAD)
		var near: Node2D = null
		for e: Node2D in get_nodes_in_group("enemies"):
			if not (e is Mammoth) and (near == null or e.global_position.distance_to(lofi.global_position) < near.global_position.distance_to(lofi.global_position)):
				near = e
		var one: Mammoth = null
		for m: Mammoth in giants:
			if one == null or m._to().length() - (900.0 if m.state in [Mammoth.S.BRACE, Mammoth.S.CHARGE, Mammoth.S.TUSK, Mammoth.S.TOSS, Mammoth.S.STOMP] else 0.0) < one._to().length() - (900.0 if one.state in [Mammoth.S.BRACE, Mammoth.S.CHARGE, Mammoth.S.TUSK, Mammoth.S.TOSS, Mammoth.S.STOMP] else 0.0):
				one = m
		var danger := one and one.state in [Mammoth.S.BRACE, Mammoth.S.CHARGE, Mammoth.S.TUSK, Mammoth.S.TOSS, Mammoth.S.STOMP]
		if near and not danger and near.global_position.distance_to(lofi.global_position) < (260.0 if one else 5000.0):
			_wolf(near)
		elif one:
			_play(one)
		else:
			_let_go()
		await physics_frame
		if shots != "" and steps % every == 0:
			RenderingServer.force_draw()                    # (Windows stops drawing a window that lies behind others)
			root.get_texture().get_image().save_jpg("%s_%03d.jpg" % [shots, steps / 60], 0.85)
		if giants.size() == 2 and is_instance_valid(giants[0]) and is_instance_valid(giants[1]):
			var d := Mammoth._floor(giants[0].global_position - giants[1].global_position).length()
			closest = minf(closest, d)
			var hits := 0
			for m: Mammoth in giants:
				hits += 1 if m.state in [Mammoth.S.CHARGE, Mammoth.S.TUSK, Mammoth.S.TOSS, Mammoth.S.STOMP, Mammoth.S.BRACE] else 0
			both += 1 if hits == 2 else 0
		for m: Variant in surv._giants:
			if is_instance_valid(m):
				var id: int = surv._giants.find(m)
				if int(was.get(id, -1)) != m.state:
					var n: String = "%d %s" % [id + 1, Mammoth.S.keys()[m.state] if m.state != Mammoth.S.CHARGE else "CHARGE " + m._kind]
					blows[n] = int(blows.get(n, 0)) + 1
					was[id] = m.state
		if lofi.hp < hp:
			var by: String = Mammoth.S.keys()[one.state] if danger else ("wolf" if near else "ice")
			hurts[by] = int(hurts.get(by, 0)) + hp - lofi.hp
		hp = lofi.hp
	var left := 0
	for m: Variant in surv._giants:
		left += m.hp if is_instance_valid(m) else 0
	print("wave %d, level %d, seed %s: %s after %.0f s | mammoths %d of %d left | Lofi %d of %d | hurt by %s | score %d kills %d%s" % [wave, Growth.level, _arg("seed", "1"),
		"HE FELL" if surv.over else ("CLEARED" if surv.cleared else "NOT DONE"), steps / 60.0, left, surv._giants_hp, lofi.hp, lofi.max_hp, hurts, surv.score, surv.kills,
		"" if closest == INF else " | closest %d, both striking %d steps" % [closest, both]])
	if "--moves" in OS.get_cmdline_user_args():
		print("   ", blows)
	_let_go()
	quit()


func _wolf(w: Node2D) -> void:
	for a in ["attack", "roll", "flash_step"]:
		if Input.is_action_pressed(a) and Engine.get_physics_frames() - int(_tapped.get(a, -99)) >= 3:
			Input.action_release(a)
	_wait -= 1.0 / 60.0
	var to := w.global_position - lofi.global_position
	_steer(to.normalized() if to.length() > 90.0 else to.normalized() * 0.3)
	if to.length() < 130.0 and _wait <= 0.0:
		_tap("attack")
		_wait = 0.2
