extends SceneTree
## A robot fights the wounded mammoth, without its drawings (the rules are the same): how long does it take, how much does it hurt, and does
## anything break? It steps aside when it is warned, and strikes from the side while the mammoth gets its breath back.
##   godot --headless --fixed-fps 60 --path. --script res://tests/probe_boss.gd -- --seed=1 [--level=3] [--skill=0.8] [--skip] [--vines] [--tornado] [--golem]
## skill: how often it notices a warning in time (1 = always).

const MOVES := ["move_left", "move_right", "move_up", "move_down"]
var lofi: Lofi
var story: Story
var skill := 0.8
var _sees := {}
var _wait := 0.0


func _init() -> void:
	_go.call_deferred()


func _arg(n: String, or_: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return or_


func _go() -> void:
	seed(int(_arg("seed", "1")))
	skill = float(_arg("skill", "0.8"))
	BossFight.blind = true
	FirstSteps.live = false
	Progress.file = "user://probe_boss_%d.json" % OS.get_process_id()
	Progress.forget()
	Growth.level = int(_arg("level", "3"))
	for own: String in ["vine", "tornado"]:                  # whatever he has bought he uses as soon as it is ready
		if "--%s" % {"vine": "vines"}.get(own, own) in OS.get_cmdline_user_args():
			Progress.owned[own] = true
	load("res://tests/robot.gd").has_golem()
	var world := Node2D.new()
	root.add_child(world)
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	world.add_child(village)
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	var at := Vector2(18214, -4572)                       # before the cleft
	lofi.global_position = at
	for i in 4:
		await physics_frame
	(village.get_node("OpenLand") as Outland).look(at, true)
	story = village.get_node("Story") as Story
	for i in 30:
		await physics_frame
	story.grow()
	lofi.heal(lofi.max_hp)
	print("there is a mammoth: %s, the two yetis are gone: %s" % [story.boss != null, not story.encounters.any(func(e: Encounter) -> bool: return str(e.name) == "TheEndOfTheTrail")])
	story.boss.gate.land.ready_to_load = true
	story.boss.gate.enter()
	var t := 0
	while story.boss.scene == null and t < 600:
		t += 1
		await physics_frame
	print("the scene begins at %s, camera free: %s" % [lofi.global_position.round(), story.room.guest])
	t = 0
	while story.boss.scene and t < 900:
		t += 1
		if _arg("skip", "") != "" or "--skip" in OS.get_cmdline_user_args():
			if t == 60:
				story.boss.scene._skip_it()
		await physics_frame
	print("it lasted %.1f s, the fight is on: %s, he can move: %s, blood on the ground: %d" % [t / 60.0, story.boss.fighting, not lofi.resting, Blood._lying.size()])
	var m := story.boss.who
	var began := Engine.get_physics_frames()
	var worst := lofi.hp
	var falls := 0
	var hurts := {}
	var was_hp := lofi.hp
	var states := {}
	m.hurt.connect(func() -> void: hurts["blows"] = int(hurts.get("blows", 0)) + 1)
	while is_instance_valid(m) and m.state != Mammoth.S.DEAD and Engine.get_physics_frames() - began < 60 * int(_arg("most", "300")):
		_play(m)
		await physics_frame
		if not is_instance_valid(m):
			break
		var s: String = Mammoth.S.keys()[m.state]
		if "--trace" in OS.get_cmdline_user_args() and m.state == Mammoth.S.TUSK and m._clip > 0.55 and m._clip < 0.85:
			print("      clip %.3f lofi %s roll pressed %s cool %.2f can %s safe %s dist %d menu %s" % [m._clip, Lofi.State.keys()[lofi.state], Input.is_action_pressed("roll"), lofi._roll_cooldown, lofi.can_roll(), lofi.invincible, m._to().length(), lofi._menu_press])
		states[s] = int(states.get(s, 0)) + 1
		if "--where" in OS.get_cmdline_user_args() and (Engine.get_physics_frames() - began) % 300 == 0:
			print("   %3d s  Lofi %s %s  mammoth %s %s facing %d, %d apart, hp %d" % [(Engine.get_physics_frames() - began) / 60, lofi.global_position.round(), Lofi.State.keys()[lofi.state], m.global_position.round(), s, rad_to_deg(m._yaw), m._to().length(), m.hp])
		if lofi.hp < was_hp:
			hurts[s] = int(hurts.get(s, 0)) + was_hp - lofi.hp
			if "--tell" in OS.get_cmdline_user_args():
				var to := Mammoth._floor(lofi.global_position - m.global_position)
				print("   %5.1f s  -%d  %s clip %.2f, he stood %d px away, %d degrees off its face, he was %s" % [(Engine.get_physics_frames() - began) / 60.0, was_hp - lofi.hp, s, m._clip, to.length(), rad_to_deg(absf(m._floor_dir().angle_to(to))), Lofi.State.keys()[lofi.state]])
		was_hp = lofi.hp
		worst = mini(worst, lofi.hp)
		if lofi.state == Lofi.State.DEAD:
			falls += 1
			break
	var secs := (Engine.get_physics_frames() - began) / 60.0
	var share := {}
	for s: String in states:
		share[s] = "%d%%" % roundi(100.0 * states[s] / maxf(secs * 60.0, 1.0))
	print("%s after %.0f s | mammoth %d of %d | Lofi %d of %d, lowest %d | taken by %s | time %s" % ["LOFI FELL" if falls else ("beaten" if not is_instance_valid(m) or m.state == Mammoth.S.DEAD else "NOT DONE"), secs, m.hp if is_instance_valid(m) else 0, m.max_hp if is_instance_valid(m) else 0, lofi.hp, lofi.max_hp, worst, hurts, share])
	_let_go()
	if not falls:
		t = 0
		while not EndingPage.is_open(self) and t < 700:
			t += 1
			await physics_frame
		print("the last page opens %.1f s after it fell: %s, saved: %s" % [t / 60.0, EndingPage.is_open(self), Progress.done])
	Progress.forget()
	quit()


func _let_go() -> void:
	for a in MOVES + ["attack", "roll", "flash_step", "flask", "vine", "tornado"]:
		if Input.is_action_pressed(a):
			Input.action_release(a)


func _steer(v: Vector2) -> void:
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for j in 4:
		if parts[j] > 0.05:
			Input.action_press(MOVES[j], parts[j])
		elif Input.is_action_pressed(MOVES[j]):
			Input.action_release(MOVES[j])


var _tapped := {}

## (A press counts one step later: pressed again every step it would never count.)
func _tap(a: String) -> void:
	if Engine.get_physics_frames() - int(_tapped.get(a, -99)) < 9:
		return
	_tapped[a] = Engine.get_physics_frames()
	Input.action_press(a)


func _play(m: Mammoth) -> void:
	for a in ["attack", "roll", "flash_step", "flask", "vine", "tornado", "golem"]:
		if Input.is_action_pressed(a) and Engine.get_physics_frames() - int(_tapped.get(a, -99)) >= 3:
			Input.action_release(a)
	_wait -= 1.0 / 60.0
	if lofi.state in [Lofi.State.ROLL, Lofi.State.FLASH_STEP, Lofi.State.TORNADO, Lofi.State.VINE]:
		return
	if lofi.knows_golem() and lofi.golem_ready() >= 1.0 and Golem.one(self) == null:
		_tap("golem")
		return
	var to := Mammoth._floor(m.global_position - lofi.global_position)
	if m.state in [Mammoth.S.OPEN, Mammoth.S.FLINCH, Mammoth.S.SKID] or m.state == Mammoth.S.STALK and to.length() > 500.0:
		if lofi.knows_tornado() and lofi.tornado_ready() >= 1.0 and to.length() < 900.0:
			_steer(Mammoth._screen(to.normalized()).normalized())
			_tap("tornado")
			return
		if lofi.knows_vines() and lofi.vines_ready() >= 1.0 and Mammoth._floor(m.near_point(lofi.global_position) - lofi.global_position).length() < 380.0:
			_steer(Mammoth._screen(to.normalized()).normalized())
			_tap("vine")
			return
	if lofi.flasks > 0 and lofi.hp < lofi.max_hp * 0.45 and not "--dry" in OS.get_cmdline_user_args():
		_tap("flask")                                    # he drinks as he runs (--dry: he never does)
	var near := m.near_point(lofi.global_position)
	var d := Mammoth._floor(near - lofi.global_position)
	var front := m._floor_dir()
	var side := front.orthogonal() * (1.0 if front.orthogonal().dot(-to) >= 0.0 else -1.0)
	# a shadow over him: out of it
	for ice: IceFall in get_nodes_in_group("ice_fall").filter(func(n: Node) -> bool: return n is IceFall and not (n as IceFall).landed and (n as IceFall)._t > 0.25):
		var off := Mammoth._floor(lofi.global_position - ice.global_position)
		if off.length() < IceFall.WIDE + 30.0 and _notice(ice):
			_steer(Mammoth._screen(off.normalized() if off.length() > 1.0 else side).normalized())
			return
	match m.state:
		Mammoth.S.TUSK:
			if m._clip < m._strike("tusk").y and to.length() < Mammoth.TUSKS + 90.0 and to.length() > Mammoth.NEAR_TUSKS and not m.at_the_spears(lofi.global_position) and _notice(m, "tusk%d" % m._row):
				_steer(Mammoth._screen(side * 0.9 - to.normalized() * 0.5).normalized())
				if m._clip > m._strike("tusk").x - 0.1 and lofi.can_roll():
					_tap("roll")
				return
		Mammoth.S.BRACE:
			_steer(Mammoth._screen(side).normalized())
			return
		Mammoth.S.CHARGE, Mammoth.S.TOSS:
			if -to.dot(m._dir) > 0.0 and to.length() < Mammoth.TUSKS + 420.0 and _notice(m, "charge%d" % int(m._ran < 0.0)):
				_steer(Mammoth._screen(side).normalized())
				if to.length() < Mammoth.TUSKS + (70.0 if m.state == Mammoth.S.CHARGE else -40.0) and lofi.can_roll():
					_tap("roll")
				return
		Mammoth.S.STOMP:
			var feet := to + front * Mammoth.LONG * 0.8
			if not m._landed and feet.length() < m.stomp_reach + 40.0 and _notice(m, "stomp"):
				_steer(Mammoth._screen(-feet.normalized()).normalized())
				if m._clip > m._strike("stomp").x - 0.3 and lofi.can_roll():
					_tap("roll")
				return
	if m.state in [Mammoth.S.OPEN, Mammoth.S.FLINCH, Mammoth.S.STALK, Mammoth.S.SKID, Mammoth.S.ROAR] or m.at_the_spears(lofi.global_position):
		# to its side, then strike
		var goal := m.global_position + Mammoth._screen(side * (Mammoth.WIDE + 95.0) - front * 60.0)
		var left := Mammoth._floor(goal - lofi.global_position)
		if d.length() < 125.0 and m.at_the_spears(lofi.global_position):
			_steer(Mammoth._screen(d.normalized()).normalized() * 0.4)
			if _wait <= 0.0:
				_tap("attack")
				_wait = 0.2
		else:
			_steer(Mammoth._screen(left.normalized()).normalized())
	else:
		_steer(Vector2.ZERO)


## Does it see this one coming? Decided once for every warning.
func _notice(who: Object, what := "") -> bool:
	var key := "%d %s %d" % [who.get_instance_id(), what, int(Engine.get_physics_frames() / 150.0)]
	if not _sees.has(key):
		_sees[key] = randf() < skill
	return _sees[key]
