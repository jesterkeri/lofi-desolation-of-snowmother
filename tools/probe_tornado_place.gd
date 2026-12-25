extends Node2D
## Lofi's tornado in the game itself, for a look at it: stills on snow and on earth, by day and by night. With "film" as its only second: it rises, moves on and flies apart (--write-movie).
##   godot --path. --resolution 1920x1080 res://tools/ProbeTornadoPlace.tscn -- <x,y> <hour> <name> <second> <second> ... -> build/clips/tornado_at_<name>_<second>.png
const SHOW := preload("res://scripts/fx/tornado_show.gd")
var _lofi: Lofi
var _show: Node2D
var _t := -1.0
var _name := ""
var _times: Array[float] = []
var _film := false
var _at := Vector2.ZERO


func _ready() -> void:
	seed(3)
	preload("res://tools/no_pad.gd").out_of_sight()
	Progress.file = "user://probe_tornado.json"
	Progress.reset()
	FirstSteps.live = false
	Shuffle.live = false
	var a := OS.get_cmdline_user_args()
	var at := Vector2(float(a[0].get_slice(",", 0)), float(a[0].get_slice(",", 1)))
	DayNight.hour = float(a[1])
	DayNight.held = true
	Weather.forced = "clear"
	_name = a[2]
	_film = a.size() > 3 and a[3] == "film"
	for i in range(3, a.size() if not _film else 3):
		_times.append(float(a[i]))
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	await get_tree().process_frame
	_lofi = village.find_child("Lofi", true, false) as Lofi
	_lofi.mouse_enabled = false
	preload("res://tools/no_pad.gd").off()
	_lofi.global_position = at
	for o in village.find_children("*", "Node2D", true, false):
		if o is Outland:
			(o as Outland).look(at, true)
	_lofi._set_aim(Vector2.RIGHT, true)
	(village as Room).wide = Tornado.BACK
	for c in village.find_children("*", "Camera2D", true, false):
		(c as Camera2D).reset_smoothing()
	await get_tree().create_timer(2.6).timeout
	_show = SHOW.ready_up(_lofi.get_parent(), at + Vector2(340, 30), 186.0)
	await get_tree().process_frame
	_at = at + Vector2(340, 30)
	if _film:
		print("FILM FROM ", Engine.get_frames_drawn())
		await get_tree().create_timer(0.35).timeout
	_show.start(_at)
	_t = 0.0


func _process(delta: float) -> void:
	if _t < 0.0:
		return
	_t += delta
	_lofi.hp = _lofi.max_hp
	if _film:
		var by := Vector2(230, -20) if _t > 1.3 and _t < 2.6 else Vector2.ZERO
		_at += by * delta
		if is_instance_valid(_show):
			_show.go(_at)
			if _t > 3.1:
				_show.stop()
		if _t > 4.3:
			get_tree().quit()
		return
	_show.go(_at)
	if not _times.is_empty() and _t >= _times[0]:
		var s: float = _times.pop_front()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/clips/tornado_at_%s_%.2f.png" % [_name, s])
		if _times.is_empty():
			get_tree().quit()
