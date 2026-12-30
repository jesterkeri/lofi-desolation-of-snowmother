extends SceneTree
## A robot is hunted (scripts/modes/hunt.gd): how long does it hold out, who beats it, does anybody get stuck, does anything break?
##   Godot --headless --fixed-fps 60 --path. --script res://tests/soak_hunt.gd -- --seed=1 [--level=5] [--skill=0.7] [--most=600] [--wave=15] [--vines] [--tornado] [--golem] [--tell] [--real=80] [--news=<file>] (--news, --real: soak_waves.gd)
## It runs from fire to fire, fights whoever is close, rolls out of the way of the blows it sees coming (skill = how often), and drinks when it is hurt.

class Me extends Node2D:
	var detour := Vector2.INF

const MOVES := ["move_left", "move_right", "move_up", "move_down"]
var hunt: Hunt
var lofi: Lofi
var skill := 0.7
var _hands: RefCounted                                             ## tests/robot.gd
var _goal := Node2D.new()
var _me := Me.new()
var _i := 0


func _arg(n: String, or_: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return or_


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(_arg("seed", "1")))
	skill = float(_arg("skill", "0.7"))
	FirstSteps.live = false
	Progress.file = "user://soak_hunt_%d.json" % OS.get_process_id()
	Progress.forget()
	Growth.level = int(_arg("level", "5"))
	if "--vines" in OS.get_cmdline_user_args():
		Progress.owned["vine"] = true
	if "--tornado" in OS.get_cmdline_user_args():
		Progress.owned["tornado"] = true
	load("res://tests/robot.gd").has_golem()
	Progress.save()
	Hunt.from_wave = int(_arg("wave", "1"))
	hunt = Hunt.new()
	root.add_child(hunt)
	for i in 12:
		await physics_frame
	lofi = hunt.lofi
	lofi.mouse_enabled = false
	_hands = load("res://tests/robot.gd").new(lofi, skill)
	root.add_child(_goal)
	root.add_child(_me)
	var ways: Array = Hunt.STARTS.duplicate()
	ways.shuffle()
	_goal.global_position = ways[0]
	var taken := {}
	var was := lofi.hp
	var still := {}
	var stuck := []
	var stays := [lofi.global_position, 0]                       # Lofi himself: where he was, and for how many seconds he has hardly left it
	var worst := 0
	var most := int(_arg("most", "600"))
	var tell := "--tell" in OS.get_cmdline_user_args()
	var end := Time.get_ticks_msec() + int(_arg("real", "100000")) * 1000
	while lofi.state != Lofi.State.DEAD and hunt.t < most and Time.get_ticks_msec() < end:
		_play(ways)
		_hands.watch_golem()
		var b := Time.get_ticks_usec()
		await physics_frame
		worst = maxi(worst, Time.get_ticks_usec() - b)
		if lofi.hp < was:
			var near: Array = hunt.alive().filter(func(e: Node) -> bool: return e is Node2D)
			near.sort_custom(func(a: Node2D, c: Node2D) -> bool: return a.global_position.distance_to(lofi.global_position) < c.global_position.distance_to(lofi.global_position))
			var who := "nobody" if near.is_empty() else (named(near[0]))
			taken[who] = int(taken.get(who, 0)) + was - lofi.hp
		was = lofi.hp
		if tell and Engine.get_physics_frames() % 600 == 0:
			var all: Array = hunt.alive().filter(func(e: Node) -> bool: return e is Node2D)
			print("%s at %s hp %d | %d beaten | %s" % [Hunt.clock(hunt.t), lofi.global_position.round(), lofi.hp, hunt.kills, all.map(func(e: Node2D) -> String: return "%s %s %d st %s" % [named(e), e.global_position.round(), int(e.global_position.distance_to(lofi.global_position)), e.get("state")])])
		if Engine.get_physics_frames() % 60 == 0:                # somebody who hunts him and doesn't come any closer?
			stays = [stays[0], stays[1] + 1] if lofi.global_position.distance_to(stays[0]) < 160.0 else [lofi.global_position, 0]
			if int(stays[1]) in [25, 60, 120]:
				var by: Array = hunt.alive().filter(func(e: Node) -> bool: return e is Node2D)
				print("HE STAYS at %s for %d s (%s): way to go on %s, detour %s, state %d | %s" % [lofi.global_position.round(), stays[1], Hunt.clock(hunt.t), _goal.global_position, _me.detour, lofi.state, by.map(func(e: Node2D) -> String: return "%s %s %d st %s det %s" % [named(e), e.global_position.round(), int(e.global_position.distance_to(lofi.global_position)), e.get("state"), e.get("detour")])])
			for e: Node in hunt.alive():
				if e is Node2D and (e as Node2D).global_position.distance_to(lofi.global_position) > 900.0:
					var k := e.get_instance_id()
					var s: Array = still.get(k, [(e as Node2D).global_position, 0])
					s[1] = int(s[1]) + 1 if (e as Node2D).global_position.distance_to(s[0]) < 60.0 else 0
					s[0] = (e as Node2D).global_position
					still[k] = s
					if s[1] == 8:
						stuck.append([(e as Node2D).global_position.round(), named(e)])
	if _arg("news", "") != "":
		SuiLink.pretend().write_down(_arg("news", ""))
	if not _hands.golems.is_empty():
		print(_hands.about_golems())
	print("%s after %s | level %d, wave %d | %d beaten | flasks left %d | health taken by %s | stood still for 8 s: %s | longest step %d ms" % ["FELL" if lofi.state == Lofi.State.DEAD else "HELD OUT", Hunt.clock(hunt.t), Growth.level, hunt.foe(), hunt.kills, lofi.flasks, taken, stuck, worst / 1000])
	for a in MOVES + ["attack", "roll", "flask", "vine", "tornado"]:
		if Input.is_action_pressed(a):
			Input.action_release(a)
	Progress.locked = false
	Progress.forget()
	quit()


static func named(e: Node) -> String:
	return "wolf" if e is DireWolf else "mammoth" if e is Mammoth else str(e.get("who"))


func _steer(v: Vector2) -> void:
	_hands.steer(v)


func _tap(a: String) -> void:
	_hands.tap(a)


func _notice(e: Node, what: String) -> bool:
	return _hands._notice(e, what)


func _play(ways: Array) -> void:
	for a in ["attack", "roll", "flask", "vine", "tornado", "golem"]:
		if Input.is_action_pressed(a) and Engine.get_physics_frames() - int(_hands._tapped.get(a, -99)) >= 3:
			Input.action_release(a)
	if lofi.state in [Lofi.State.ROLL, Lofi.State.FLASH_STEP]:
		return
	var here := lofi.global_position
	var foes: Array = hunt.alive().filter(func(e: Node) -> bool: return e is Node2D and int(e.get("hp")) > 0)
	foes.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.distance_to(here) < b.global_position.distance_to(here))
	var near: float = foes[0].global_position.distance_to(here) if foes else INF
	for e: Node2D in foes.slice(0, 4):                            # a blow on its way?
		var d := e.global_position.distance_to(here)
		var warns: bool = e is DireWolf and e.state in [DireWolf.S.WINDUP, DireWolf.S.LUNGE] and d < 330.0 or e is YetiMob and e.state in [YetiMob.S.SWING, YetiMob.S.SMASH] and d < 300.0
		if warns and _notice(e, str(e.state)) and lofi.can_roll() and lofi._roll_cooldown <= 0.0:
			_steer((here - e.global_position).orthogonal().normalized() * (1.0 if e.get_instance_id() % 2 else -1.0))
			_tap("roll")
			return
	if lofi.flasks > 0 and lofi.hp < lofi.max_hp * 0.42 and (near > 380.0 or lofi.hp < lofi.max_hp * 0.22):
		_tap("flask")
	if near < 900.0 and _hands.calls():
		return
	var giants := foes.filter(func(e: Node2D) -> bool: return e is Mammoth and e.global_position.distance_to(here) < 1100.0)
	if not giants.is_empty():                                     # the one that strikes comes first, unless somebody small is at his heels
		giants.sort_custom(func(a: Mammoth, _b: Mammoth) -> bool: return a.state in [Mammoth.S.TUSK, Mammoth.S.BRACE, Mammoth.S.CHARGE, Mammoth.S.TOSS, Mammoth.S.STOMP])
		foes = foes.filter(func(e: Node2D) -> bool: return not e is Mammoth)
		near = foes[0].global_position.distance_to(here) if foes else INF
		if near > 230.0 or giants[0].state in [Mammoth.S.CHARGE, Mammoth.S.TOSS] and giants[0].global_position.distance_to(here) < 700.0:
			_hands._against(giants[0])
			return
	if near < 420.0:
		var to: Vector2 = foes[0].global_position - here
		_steer(Vector2(to.x, to.y * 1.5).normalized() * (0.5 if near < 90.0 else 1.0))
		if near < 210.0:
			_tap("tornado" if lofi.knows_tornado() and lofi.tornado_ready() >= 1.0 and foes.size() > 2 else ("vine" if lofi.knows_vines() and lofi.vines_ready() >= 1.0 and foes.size() > 1 else "attack"))
		return
	for f: SaveFire in hunt.story.fires.values():                 # a cold fire close by: light it
		if not f.lit and not f.painted and f.global_position.distance_to(here) < 230.0:
			f.kindle()
	if here.distance_to(_goal.global_position) < 160.0 or Engine.get_physics_frames() % 300 == 0 and Ways.steps(here, _goal.global_position) < 0:
		var on := ways.filter(func(w: Vector2) -> bool: return w != _goal.global_position and Ways.steps(here, w) > 3)       # (it only knows ways of up to 64 steps)
		_i += 1
		_goal.global_position = on.pick_random() if on else ways[_i % ways.size()]
	_me.global_position = here
	if Engine.get_physics_frames() % 12 == 0:
		Ways.show([_me], _goal)
	var at: Vector2 = _me.detour if _me.detour.is_finite() else _goal.global_position
	_steer((at - here).normalized())
