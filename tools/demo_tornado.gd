extends Node
## Clip of Lofi's tornado (25 Dec): it catches a wolf pack and a yeti in the training yard, or runs after the mammoth in its canyon.
## stills=<name>,<n>: no film, only n pictures of it, build/clips/<name>_<i>.jpg (quicker; without --write-movie).
## Run: godot --path <project> --write-movie build/clips/tornado.avi --fixed-fps 60 res://tools/DemoTornado.tscn -- <kinds ...> [hour=22] [hp=12] [level=4] [at=x,y] [secs=9]
##   kinds: wolf yeti shield dagger clubber spearman fox, or "mammoth" alone. aim=x,y = where he looks. off=x,y = where they stand from him, step=x,y = from each other. slow = they hardly move. cost = say what it costs the graphics card. It prints "FILM FROM <frame>" when the scene stands, for cutting off what comes before, and
##   "SND <frame> <name>" for every sound the browser would play (only there they are heard), so that a film can get them afterwards.
const NO_PAD := preload("res://tools/no_pad.gd")
var lofi: Lofi
var foes: Array = []
var mammoth: Mammoth
var t := -1.0
var secs := 9.0
var thrown := false
var _aim := Vector2.RIGHT
var stills := ""
var _still := 0.0
var _taken := 0
var _slow := false
var cost := false
var _cost := {"before": [], "stands": []}
var _from := -1.0
var _every := 0.0
var _heard := 0
var _roars := false


func _ready() -> void:
	NO_PAD.out_of_sight()
	seed(5)
	Progress.file = "user://demo_tornado.json"
	Progress.reset()
	FirstSteps.live = false
	Shuffle.live = false
	DayNight.hour = 12.0
	DayNight.held = true
	Weather.forced = "clear"
	Progress.owned["tornado"] = true
	var kinds: Array[String] = []
	var hp := 0
	var at := Vector2(3560, 170)
	var off := Vector2(470, -150)
	var aim := Vector2(1, 0.12)
	var step := Vector2.ZERO
	for a in OS.get_cmdline_user_args():
		if a.begins_with("hour="):
			DayNight.hour = float(a.substr(5))
		elif a.begins_with("hp="):
			hp = int(a.substr(3))
		elif a.begins_with("level="):
			Growth.level = int(a.substr(6))
		elif a.begins_with("secs="):
			secs = float(a.substr(5))
		elif a.begins_with("at="):
			at = Vector2(float(a.substr(3).get_slice(",", 0)), float(a.substr(3).get_slice(",", 1)))
		elif a.begins_with("stills="):
			stills = a.substr(7).get_slice(",", 0)
			_still = float(a.get_slice(",", 1))
		elif a.begins_with("seq="):                              # stills close after each other: from this second, every so many frames
			_from = float(a.substr(4).get_slice(",", 0))
			_every = float(a.get_slice(",", 1)) / 60.0
		elif a.begins_with("off="):
			off = Vector2(float(a.substr(4).get_slice(",", 0)), float(a.substr(4).get_slice(",", 1)))
		elif a.begins_with("step="):
			step = Vector2(float(a.substr(5).get_slice(",", 0)), float(a.substr(5).get_slice(",", 1)))
		elif a == "cost":
			cost = true
			RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		elif a == "slow":
			_slow = true
		elif a.begins_with("aim="):
			aim = Vector2(float(a.substr(4).get_slice(",", 0)), float(a.substr(4).get_slice(",", 1)))
		else:
			kinds.append(a)
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	for e in (village.get_node("Story") as Story).encounters:      # (only those of the film)
		e.set_physics_process(false)
	await get_tree().process_frame
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	NO_PAD.off()
	if "mammoth" in kinds:
		await _to_the_mammoth(village)
	else:
		lofi.global_position = at
		for o in village.find_children("*", "Node2D", true, false):
			if o is Outland:
				(o as Outland).look(at, true)
		for c in village.find_children("*", "Camera2D", true, false):
			(c as Camera2D).reset_smoothing()
		(village as Room)._update_camera(0.0, true)
		await get_tree().create_timer(1.2).timeout
		for i in kinds.size():
			_foe(kinds[i], off + (step * i if step != Vector2.ZERO else Vector2(95 * (i % 3), 105 * i)), hp)
	lofi._set_aim(aim.normalized(), true)
	_aim = aim.normalized()
	HitNumber._look()
	HitNumber.on = true
	Sound.listening = true
	Sound.heard.clear()
	print("FILM FROM ", Engine.get_frames_drawn())
	t = 0.0


func _foe(kind: String, off: Vector2, hp: int) -> void:
	var e: Node2D
	if kind == "fox":
		e = load("res://scripts/world/fox.gd").new()
	else:
		e = DireWolf.new() if kind == "wolf" else YetiMob.make(kind)
		e.set("target", lofi)
	if hp > 0:
		e.set("max_hp", hp)
	if _slow:
		e.set("run_speed", 40.0)
		e.set("walk_speed", 20.0)
	e.position = lofi.global_position + off
	lofi.get_parent().add_child(e)
	foes.append(e)


func _to_the_mammoth(village: Node2D) -> void:
	Mammoth.live = true
	BossFight.blind = true
	lofi.global_position = Vector2(18214, -4572)
	Progress.met["mammoth"] = true
	for i in 4:
		await get_tree().physics_frame
	(village.get_node("OpenLand") as Outland).look(lofi.global_position, true)
	var story := village.get_node("Story") as Story
	story.boss.gate.land.ready_to_load = true
	story.boss.gate.enter()
	while not story.boss.fighting:
		await get_tree().physics_frame
	await get_tree().create_timer(1.2).timeout
	mammoth = story.boss.who
	mammoth._go(Mammoth.S.STALK)
	mammoth.global_position = Vector2(23500, -4600)
	mammoth.face(Vector2.LEFT)
	lofi.global_position = mammoth.global_position + Vector2(-820, 150)
	lofi.tuning = lofi.tuning.duplicate()
	mammoth._cool = 99.0


func _physics_process(delta: float) -> void:
	if t < 0.0:
		return
	t += delta
	lofi.hp = lofi.max_hp
	if not thrown and t > 0.55:
		thrown = true
		lofi._tornado_wait = 0.0
		lofi._start_tornado(_aim)
	if mammoth and is_instance_valid(mammoth):                    # he backs away before it, then it charges, and he steps aside
		lofi.invincible = true
		if t > 1.9 and t < 4.4:
			lofi.tuning.run_speed = 235.0
			Input.action_press("move_left")
		elif t >= 4.4 and Input.is_action_pressed("move_left"):
			Input.action_release("move_left")
			lofi.tuning.run_speed = 470.0
			mammoth._begin("run")
		if t > 5.35 and t < 5.9:
			Input.action_press("move_down")
		elif t >= 5.9 and Input.is_action_pressed("move_down"):
			Input.action_release("move_down")
	if cost:                                                      # what the graphics card and the script need, before it and while it stands
		var v := get_viewport().get_viewport_rid()
		var part := "before" if t < 0.5 else ("stands" if t > 2.0 and t < 6.0 else "")
		if part != "":
			_cost[part].append([RenderingServer.viewport_get_measured_render_time_gpu(v), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	while _heard < Sound.heard.size():
		print("SND ", Engine.get_frames_drawn(), " ", Sound.heard[_heard])
		_heard += 1
	var stands := not get_tree().get_nodes_in_group("tornado").filter(func(n: Node) -> bool: return not (n as Tornado).over).is_empty()
	if stands != _roars:
		_roars = stands
		print("SND ", Engine.get_frames_drawn(), " ", "+tornado_loop" if stands else "-tornado_loop")
	if stills != "" and (t >= _from + _every * _taken and _taken < _still if _from >= 0.0 else t >= secs / _still * (_taken + 0.5)):
		_taken += 1
		get_viewport().get_texture().get_image().save_jpg("res://build/clips/%s_%02d.jpg" % [stills, _taken], 0.9)
	if cost and t > 6.2:
		for k: String in _cost:
			var g: Array = _cost[k].map(func(c: Array) -> float: return c[0])
			var p: Array = _cost[k].map(func(c: Array) -> float: return c[1])
			g.sort()
			p.sort()
			print("COST %s: graphics card %.2f ms, script %.2f ms (middle of %d)" % [k, g[g.size() / 2], p[p.size() / 2], g.size()])
		get_tree().quit()
	if t > secs or _from >= 0.0 and _taken >= _still:
		get_tree().quit()
