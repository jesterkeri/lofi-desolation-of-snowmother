extends Node
## Pictures of survival in the Bone Canyon.
##   godot --path. res://tools/ProbeCanyon.tscn -- <name> [--size=1280x720] [--wave=N] [--level=N] [--at=x,y] [--shots=0.1,0.6,1.5,3] [--robot]
## Each shot (seconds after the start of the scene) goes to build/clips/canyon_<name>_<n>.png
var surv: Survival
var _t := 0.0
var _shots: Array[float] = []
var _n := 0
var _name := "a"
var _robot: RefCounted
var _at := Vector2.INF


func _arg(n: String, or_: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return or_


func _ready() -> void:
	preload("res://tools/no_pad.gd").out_of_sight()
	(func() -> void: preload("res://tools/no_pad.gd").off()).call_deferred()
	seed(int(_arg("seed", "1")))
	_name = OS.get_cmdline_user_args()[0]
	var size := _arg("size", "1280x720")
	get_window().size = Vector2i(int(size.get_slice("x", 0)), int(size.get_slice("x", 1)))
	for s in _arg("shots", "0.1,0.6,1.5,3").split(","):
		_shots.append(float(s))
	Progress.file = "user://probe_canyon.json"
	Progress.forget()
	Growth.level = int(_arg("level", "10"))
	Progress.save()
	var at := _arg("at", "")
	surv = load("res://scenes/survival/Survival.tscn").instantiate()
	surv.wave = int(_arg("wave", "1")) - 1
	if at != "":
		_at = Vector2(float(at.get_slice(",", 0)), float(at.get_slice(",", 1)))
	add_child(surv)
	if _at.is_finite():
		surv.lofi.global_position = _at
	surv.lofi.mouse_enabled = false
	if _arg("hour", "") != "":
		DayNight.hour = float(_arg("hour", "15"))
	surv.lofi.max_hp = 100000
	surv.lofi.hp = 100000
	if "--robot" in OS.get_cmdline_user_args():
		_robot = load("res://tests/robot.gd").new(surv.lofi, 0.7)


func _physics_process(_delta: float) -> void:
	if _robot:
		_robot.play(surv.start)


func _process(delta: float) -> void:
	_t += delta
	if _n < _shots.size() and _t >= _shots[_n]:
		_n += 1
		await RenderingServer.frame_post_draw
		var file := "res://build/clips/canyon_%s_%d.png" % [_name, _n]
		get_viewport().get_texture().get_image().save_png(file)
		print("%s  %.2f s, lit %s, wave %d, %d alive at %s, Lofi %s, view %s" % [file, _t, surv.lit, surv.wave, surv.alive(), get_tree().get_nodes_in_group("enemies").map(func(e: Node2D) -> Vector2: return (e.global_position - surv.lofi.global_position).round()), surv.lofi.global_position.round(), surv._picture()])
		if _n == _shots.size():
			Progress.forget()
			get_tree().quit()
