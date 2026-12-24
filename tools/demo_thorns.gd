extends Node
## Clip of Lofi's vines round the mammoth's legs (24 Dec) in the Bone Canyon: they catch it, it walks, charges and stomps with them, and they go on biting.
## "turn" as a last word: it only stands there and shows them from all sides.
## Run: godot --path <project> --position 7000,4000 --write-movie build/clips/thorns.avi --fixed-fps 60 --quit-after 700 res://tools/DemoThorns.tscn
var _lofi: Lofi
var _m: Mammoth
var _t := -1.0
var _step := 0


func _ready() -> void:
	seed(4)
	Mammoth.live = true
	BossFight.blind = true
	FirstSteps.live = false
	DayNight.hour = 12.0
	DayNight.held = true
	Progress.file = "user://demo_thorns.json"
	Progress.forget()
	Vines.live = true
	Progress.owned["vine"] = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	_lofi = village.find_child("Lofi", true, false) as Lofi
	_lofi.mouse_enabled = false
	_lofi.global_position = Vector2(18214, -4572)
	Progress.met["mammoth"] = true
	for i in 4:
		await get_tree().physics_frame
	(village.get_node("OpenLand") as Outland).look(_lofi.global_position, true)
	var story := village.get_node("Story") as Story
	preload("res://tools/no_pad.gd").off()
	story.boss.gate.land.ready_to_load = true
	story.boss.gate.enter()
	while not story.boss.fighting:
		await get_tree().physics_frame
	await get_tree().create_timer(1.2).timeout
	_m = story.boss.who
	_m._go(Mammoth.S.STALK)
	_m.global_position = Vector2(23200, -4560)
	_m.face(Vector2.LEFT)
	_lofi.global_position = _m.global_position + Vector2(-520, 110)
	_t = 0.0


func _physics_process(delta: float) -> void:
	if _t < 0.0:
		return
	_t += delta
	_lofi.hp = _lofi.max_hp
	_m._cool = 99.0
	if "turn" in OS.get_cmdline_user_args():
		_lofi.global_position = _m.global_position + Vector2(-1500, 0)
		if _step == 0 or _m.get_node_or_null("Thorns") == null:
			_step = 1
			Vines.THORNS.into(_m)
		_m._go(Mammoth.S.OPEN)
		_m._open_for = 99.0
		_m.global_position = Vector2(23200, -4560)
		_m.face(Vector2.from_angle(PI * 0.25 * int(_t / 0.6) + 0.2) * Vector2(1.0, 1.0))
		return
	var plan: Array = [[0.5, func() -> void: _vines(Vector2.RIGHT)],
		[3.6, func() -> void: _lofi.global_position = _m.global_position + Vector2(-1050, 60); _m._begin("run")],
		[6.6, func() -> void: _m._go(Mammoth.S.STALK); _m._begin("stomp")]]
	if _step < plan.size() and _t >= float(plan[_step][0]):
		(plan[_step][1] as Callable).call()
		_step += 1


func _vines(aim: Vector2) -> void:
	_lofi._vine_wait = 0.0
	_lofi._set_aim(aim, true)
	_lofi._start_vines(aim)
