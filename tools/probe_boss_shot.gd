extends Node
## Pictures of the wounded mammoth in the Bone Canyon, at chosen seconds.
##   godot --path. res://tools/ProbeBoss.tscn --resolution 1600x900 -- scene 1.5,3.2,5,7
##   ... -- fight 1,3,6,9 the fight, with a robot that only walks about ... -- ice 1.2,1.6,2.0,2.4 one stomp
##   ... --write-movie build/clips/boss.avi --fixed-fps 30 -- film 40 the scene, then the robot fights: a film of 40 seconds
##   ... -- fx:tusk 0.6,0.7,0.8 one move and what it looks like, seconds from its beginning (tusk, stomp, run, toss, wild, roar)
##   ... -- end 1,3 the last page "phone" as a third word: as on a phone
## Writes build/clips/boss_<what>_<second>.png. Uses whatever drawings are in art/characters/mammoth (also a test set).
var _what := "scene"
var _at: Array = []
var _t := -1.0
var _story: Story
var _lofi: Lofi
var _phone := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args()
	_what = a[0] if a.size() > 0 else "scene"
	_at = Array((a[1] if a.size() > 1 else "1.5,3.2,5").split(",")).map(func(s: String) -> float: return float(s))
	_phone = a.size() > 2 and a[2] == "phone"
	Mammoth.live = true
	BossFight.blind = true                                # (no waiting for hunters that aren't drawn)
	FirstSteps.live = false
	DayNight.hour = 12.0
	DayNight.held = true
	Progress.file = "user://probe_boss_shot.json"
	Progress.forget()
	if _what == "end":
		await get_tree().process_frame
		EndingPage.open(get_tree())
		_t = 0.0
		return
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	village.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(village)
	_lofi = village.find_child("Lofi", true, false) as Lofi
	_lofi.mouse_enabled = false
	_lofi.global_position = Vector2(18214, -4572)
	if not _what in ["scene", "film"]:
		Progress.met["mammoth"] = true
	for i in 4:
		await get_tree().physics_frame
	(village.get_node("OpenLand") as Outland).look(_lofi.global_position, true)
	_story = village.get_node("Story") as Story
	preload("res://tools/no_pad.gd").off()
	get_tree().auto_accept_quit = false
	_story.boss.gate.land.ready_to_load = true
	_story.boss.gate.enter()                              # as he does it: through the cleft
	while _story.boss.scene == null and not _story.boss.fighting:
		await get_tree().physics_frame
	if _phone:
		var tc := TouchControls.instance()
		if tc:
			tc.mobile = true
			tc._set_shown(true)
	if _what.begins_with("fx:"):
		var m := _story.boss.who
		var move := _what.get_slice(":", 1)
		m._go(Mammoth.S.STALK)
		m._cool = 99.0
		m.global_position = Vector2(23300, -4560)
		_lofi.global_position = m.global_position + (Vector2(-1500, 120) if move in ["run", "toss", "wild"] else Vector2(-640, 60))
		m.face(_lofi.global_position - m.global_position)
		_lofi.invincible = true
		await get_tree().create_timer(1.6).timeout
		m.global_position = Vector2(23300, -4560)
		m._cool = 99.0
		if move == "roar":
			m.begin()
		else:
			m._begin(move)
		_t = 0.0
		return
	if _what == "ice":
		var m := _story.boss.who
		m._go(Mammoth.S.STALK)
		m._cool = 99.0
		m.face(Vector2.LEFT)
		await get_tree().create_timer(0.6).timeout
		m._begin("stomp")
	_t = 0.0


func _process(delta: float) -> void:
	if _t < 0.0 or _at.is_empty():
		return
	_t += delta
	if _what == "film":
		if _story.boss.fighting:
			_fight()
		if _t >= float(_at[0]):
			Progress.forget()
			get_tree().quit()
		return
	if _what == "fight" and _lofi:
		var way := Vector2.from_angle(_t * 1.3)
		for k in [["move_left", -way.x], ["move_right", way.x], ["move_up", -way.y], ["move_down", way.y]]:
			if k[1] > 0.1:
				Input.action_press(k[0], k[1])
			else:
				Input.action_release(k[0])
	if _t >= float(_at[0]):
		var s: float = _at.pop_front()
		get_viewport().get_texture().get_image().save_png("res://build/clips/boss_%s_%s%s.png" % [_what.replace(":", "_"), str(s), "_phone" if _phone else ""])
		if _at.is_empty():
			Progress.forget()
			get_tree().quit()


## Plays Lofi for the film: out of the way when it warns him, at its side and striking while it gets its breath back.
var _held_down := {}
var _next_blow := 0.0

func _press(a: String, on: bool, strength := 1.0) -> void:
	if on:
		Input.action_press(a, strength)
	elif _held_down.get(a, false):
		Input.action_release(a)
	_held_down[a] = on


func _steer(v: Vector2) -> void:
	_press("move_left", v.x < -0.1, -v.x)
	_press("move_right", v.x > 0.1, v.x)
	_press("move_up", v.y < -0.1, -v.y)
	_press("move_down", v.y > 0.1, v.y)


func _fight() -> void:
	var m := _story.boss.who
	if m == null or not is_instance_valid(m) or m.state == Mammoth.S.DEAD:
		_steer(Vector2.ZERO)
		return
	var to := m._to()                                      # (from it to him, on the floor)
	var front := m._floor_dir()
	var side := front.orthogonal() * (1.0 if front.orthogonal().dot(to) >= 0.0 else -1.0)
	_press("roll", false)
	_press("attack", false)
	var away := Vector2.ZERO
	match m.state:
		Mammoth.S.BRACE, Mammoth.S.CHARGE, Mammoth.S.TOSS:
			if to.dot(front) > 0.0:
				away = side
				if m.state == Mammoth.S.CHARGE and to.length() < Mammoth.TUSKS + 130.0 and _lofi.can_roll():
					_press("roll", true)
		Mammoth.S.STOMP:
			if not m._landed:
				away = (to - front * Mammoth.LONG * 0.8).normalized()
		Mammoth.S.TUSK:
			if m._clip < m._strike("tusk").y and not m.at_the_spears(_lofi.global_position):
				away = side - front * 0.4
	for ice in get_tree().get_nodes_in_group("ice_fall"):
		if ice is IceFall and not (ice as IceFall).landed and Mammoth._floor(_lofi.global_position - (ice as Node2D).global_position).length() < IceFall.WIDE + 30.0:
			away = Mammoth._floor(_lofi.global_position - (ice as Node2D).global_position + Vector2(0.1, 0)).normalized()
	if away != Vector2.ZERO:
		_steer(Mammoth._screen(away.normalized()).normalized())
		return
	var goal := m.global_position + Mammoth._screen(side * (Mammoth.WIDE + 95.0) - front * 60.0)
	var left := Mammoth._floor(goal - _lofi.global_position)
	if left.length() > 90.0:
		_steer(Mammoth._screen(left.normalized()).normalized())
		return
	_steer(Mammoth._screen(-side).normalized() * 0.5)
	if _t > _next_blow:
		_next_blow = _t + 0.22
		_press("attack", true)
