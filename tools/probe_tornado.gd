extends Node2D
## Pictures of Lofi's tornado on a plain ground, to paint it by. godot --path. res://tools/ProbeTornado.tscn -- dark|snow|earth <zoom> <second> <second> ...
## Writes build/clips/tornado_<ground>_<second>.png
const SHOW := preload("res://scripts/fx/tornado_show.gd")
const GROUNDS := {"dark": Color(0.20, 0.205, 0.27), "snow": Color(0.86, 0.89, 0.95), "earth": Color(0.46, 0.38, 0.30)}
var _show: Node2D
var _t := 0.0
var _times: Array[float] = []
var _ground := "dark"


func _ready() -> void:
	preload("res://tools/no_pad.gd").out_of_sight()
	var a := OS.get_cmdline_user_args()
	_ground = a[0] if a.size() else "dark"
	for i in range(2, a.size()):
		_times.append(float(a[i]))
	RenderingServer.set_default_clear_color(GROUNDS[_ground])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/clips"))
	var cam := Camera2D.new()
	cam.position = Vector2(80, -390)
	cam.zoom = Vector2.ONE * (float(a[1]) if a.size() > 1 else 1.1)
	add_child(cam)
	_show = SHOW.ready_up(self, Vector2.ZERO, 186.0)
	await get_tree().process_frame
	_show.start(Vector2.ZERO)


func _process(delta: float) -> void:
	if _show == null or _show.waits:
		return
	_t += delta
	_show.go(Vector2.ZERO)
	if not _times.is_empty() and _t >= _times[0]:
		var s: float = _times.pop_front()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/clips/tornado_%s_%.2f.png" % [_ground, s])
		if _times.is_empty():
			get_tree().quit()
