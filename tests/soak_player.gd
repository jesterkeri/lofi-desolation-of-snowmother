extends Node
## A robot that plays survival without end, to find out what stops the game. Used by tests/soak.gd (no picture, much faster than real) and by a web build
## made for it (tools/web_soak.ps1), where it tells the page how it goes: window.__soak. He can't fall: his health is refilled all the time, so the waves
## go on and on.

var first_wave := 6
var surv: Survival
var lofi: Lofi
var frames := 0
var doing := ""
var bad: Array[String] = []
var restarts := false                          ## now and then a new run, as after "Try again"
var _next := {}
var _r := RandomNumberGenerator.new()
var _paused_for := 0
var _slow := 0
var _kills := 0
var _quiet := 0
var _told := 0
var _ground := {}                              ## every spot of the yard (12 px apart); not worked out in the browser
var _way := {}                                 ## where everyone was in the last moments: how did he get there?


func _init(from := 0) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "SoakPlayer"
	if from:
		_r.seed = from


func _physics_process(_delta: float) -> void:
	var now := get_tree().current_scene as Survival
	if now == null or now.lofi == null or not now.lofi.is_node_ready():
		return
	if now != surv:
		surv = now
		lofi = surv.lofi
		surv.wave = first_wave - 1
		lofi.max_hp = 100000
		frames = 0
		_quiet = 0
		_ground = {}
		if not OS.has_feature("web"):
			_ground = Ground.reach(lofi.get_world_2d().direct_space_state, surv.start, 6.0, 12.0, 60000)
	lofi.hp = 100000
	frames += 1
	_play()
	_look()
	_quiet = 0 if surv.kills != _kills or paused_now() else _quiet + 1
	_kills = surv.kills
	if _quiet == 60 * 90:
		_say("nobody fell for 90 s of play: %s" % _who())
		_quiet = 0
	if restarts and frames > 60 * 100:
		surv.restart()


func paused_now() -> bool:
	return get_tree().paused


## Once a second, for the page around it.
func _process(_delta: float) -> void:
	if OS.has_feature("web") and Time.get_ticks_msec() - _told > 1000 and surv:
		_told = Time.get_ticks_msec()
		JavaScriptBridge.eval("window.__soak = %s" % JSON.stringify({"frames": frames, "wave": surv.wave, "kills": surv.kills, "doing": doing, "alive": surv.alive(),
			"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "objects": Performance.get_monitor(Performance.OBJECT_COUNT), "orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
			"video": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED), "scale": Engine.time_scale, "paused": get_tree().paused, "bad": bad}), true)


func _press(action: String, on: bool, strength := 1.0) -> void:
	if on:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


## Runs at the nearest one, swings, rolls, flash steps, sprints, breaks off, stops for a moment and opens the menu, at a player's pace.
func _play() -> void:
	if _paused_for > 0:
		_paused_for -= 1
		if _paused_for == 0:
			PauseMenu.instance().close()
		return
	if get_tree().paused and PauseMenu.is_open():               # it opened by itself: he was away
		doing = "back again"
		_paused_for = 25
		return
	var near: Node2D = null
	for e in get_tree().get_nodes_in_group("enemies"):
		if near == null or (e as Node2D).global_position.distance_to(lofi.global_position) < near.global_position.distance_to(lofi.global_position):
			near = e
	for a in ["attack", "roll", "flash_step", "sprint_toggle"]:
		if _next.get(a, 0) == -1:                              # a press lasts one or two frames
			_press(a, false)
			_next[a] = frames + _r.randi_range(4, {"attack": 22, "roll": 160, "flash_step": 110, "sprint_toggle": 400}[a])
		elif frames >= int(_next.get(a, 30)):
			_press(a, true)
			doing = a
			_next[a] = -1
	if frames >= int(_next.get("way", 0)):
		_next["way"] = frames + _r.randi_range(3, 40)
		var d := Vector2.from_angle(_r.randf() * TAU)
		if near and _r.randf() < 0.75:
			d = (near.global_position - lofi.global_position).normalized() * (1.0 if _r.randf() < 0.85 else -1.0)
		if _r.randf() < 0.12:
			d = Vector2.ZERO
		for pair in [["move_left", -d.x], ["move_right", d.x], ["move_up", -d.y], ["move_down", d.y]]:
			_press(pair[0], pair[1] > 0.0, clampf(pair[1], 0.0, 1.0))
		var aims := _r.randf() < 0.15
		var a := Vector2.from_angle(_r.randf() * TAU)
		for pair in [["aim_left", -a.x], ["aim_right", a.x], ["aim_up", -a.y], ["aim_down", a.y]]:
			_press(pair[0], aims and pair[1] > 0.0, clampf(pair[1], 0.0, 1.0))
	if _r.randf() < 0.0004:
		doing = "pause"
		PauseMenu.open(get_tree())
		_paused_for = _r.randi_range(1, 40)


func _look() -> void:
	var all: Array = get_tree().get_nodes_in_group("enemies")
	all.append(lofi)
	for n: CharacterBody2D in all:
		if not n.global_position.is_finite() or not n.velocity.is_finite():
			_say("%s has no real place: %s %s" % [n.get_class(), n.global_position, n.velocity])
		elif not _ground.is_empty():
			var way: Array = _way.get_or_add(n.get_instance_id(), [])
			way.append("%s %s v%s" % [n.global_position.round(), n.get("state"), n.velocity.round()])
			if way.size() > 30:
				way.pop_front()
			if not _inside(n.global_position):
				_say("%s left the yard: %s after %s" % [_name(n), n.global_position.round(), " > ".join(way.slice(maxi(way.size() - 30, 0)))])
	if Engine.time_scale < 0.9:
		_slow += 1
		if _slow == 240:
			_say("time has stood nearly still for 240 frames (%.2f)" % Engine.time_scale)
	else:
		_slow = 0
	if get_tree().paused and _paused_for == 0 and not PauseMenu.is_open():
		_say("the game is paused and no menu is open")


func _say(what: String) -> void:
	var kind := what.get_slice(":", 0)
	if not bad.any(func(b: String) -> bool: return b.contains(kind)):                  # each fault once
		bad.append("frame %d, wave %d, %s: %s" % [frames, surv.wave, doing, what])


func _name(n: Node) -> String:
	return "Lofi" if n == lofi else "the yeti" if n is YetiMob else "the wolf"


func _who() -> String:
	return ", ".join(get_tree().get_nodes_in_group("enemies").map(func(n: Node) -> String: return "%s at %s state %s" % [_name(n), (n as Node2D).global_position.round(), n.get("state")]))


func _inside(p: Vector2) -> bool:
	var c := p.snapped(Vector2(12, 12))
	for x in range(-3, 4):
		for y in range(-3, 4):
			if _ground.has(c + Vector2(x, y) * 12.0):
				return true
	return false
