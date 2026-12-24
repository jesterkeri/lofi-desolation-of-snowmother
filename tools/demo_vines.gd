extends Node
## Clip of the vine attack in the training yard: two wolves and a yeti, then a wolf and a yeti toward the camera.
## Run: godot --path <project> --write-movie build/clips/vines.avi --fixed-fps 60 --quit-after 660 res://tools/DemoVines.tscn
var lofi: Lofi
var foes: Array = []
var t := 0.0
var step := 0
var home := Vector2.ZERO


func _ready() -> void:
	seed(5)
	Progress.file = "user://demo_vines.json"
	Progress.reset()
	FirstSteps.live = false
	DayNight.hour = 12.0
	DayNight.held = true
	Vines.live = true
	Progress.owned["vine"] = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	await get_tree().process_frame
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	for a in ["move_left", "move_right", "move_up", "move_down", "aim_left", "aim_right", "aim_up", "aim_down", "roll", "attack", "flash_step"]:      # (a controller on this machine must not steer him)
		InputMap.action_erase_events(a)
	home = (village.find_child("Trainer", true, false) as Node2D).global_position + Vector2(-420, 120)
	lofi.global_position = home
	for c in village.find_children("*", "Camera2D", true, false):
		(c as Camera2D).reset_smoothing()


func _vines(aim: Vector2) -> void:
	lofi._vine_wait = 0.0
	lofi._start_vines(aim)


func _foe(kind: String, off: Vector2) -> void:
	var e: Node2D = DireWolf.new() if kind == "wolf" else YetiMob.new()
	e.set("max_hp", 30)
	e.set("target", lofi)
	e.position = lofi.global_position + off
	lofi.get_parent().add_child(e)
	foes.append(e)


func _clear() -> void:
	for e in foes:
		if is_instance_valid(e):
			e.queue_free()
	foes = []


func _physics_process(delta: float) -> void:
	if lofi == null or home == Vector2.ZERO:
		return
	t += delta
	lofi.hp = lofi.max_hp
	var plan: Array = [[0.5, func() -> void: lofi._set_aim(Vector2(1, 0.1).normalized(), true); _foe("wolf", Vector2(430, 60)); _foe("wolf", Vector2(560, -80)); _foe("yeti", Vector2(600, 130))],
		[1.1, func() -> void: _vines(Vector2(1, 0.1).normalized())],
		[5.6, func() -> void: _clear(); lofi.global_position = home + Vector2(120, -130); lofi._set_aim(Vector2.DOWN, true); _foe("yeti", Vector2(-120, 330)); _foe("wolf", Vector2(190, 290))],
		[6.1, func() -> void: _vines(Vector2.DOWN)]]
	while step < plan.size() and t >= float(plan[step][0]):
		(plan[step][1] as Callable).call()
		step += 1
