extends Node
## Clip of the camera crossing between the village and the training yard. Lofi runs from the hut over the bridge, up the snow shelf to the practice ring,
## then all the way back down. The camera should glide with him both ways and never show past the paintings. Run: godot --path <project> --write-movie
## build/clips/camera_glide.avi --fixed-fps 30 --quit-after 1200 res://tools/DemoCamera.tscn

const MOVES := ["move_left", "move_right", "move_up", "move_down"]

var lofi: Lofi
var caption: Label
var _plan: Array = []
var _i := 0
var _t := 0.0


func _ready() -> void:
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	var y: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/yard2.json"))
	var off := Vector2(y["offset"][0], y["offset"][1])
	var ring := Vector2(y["marks"]["ring"][0], y["marks"]["ring"][1]) + off
	var down: Array[Vector2] = []
	for p in [[815, 934], [990, 878], [889, 714], [831, 689], [835, 655], [868, 613], [874, 555], [903, 535], [951, 531], [1109, 452]]:
		down.append(Vector2(p[0], p[1]) * 2.0)
	var route: Array = y["corridor"]
	var up: Array[Vector2] = []
	for i in range(1, 10):
		up.append(Vector2(route[i][0], route[i][1]))
	_plan.append(["wait", 0.6, "Up to the training yard"])
	for p in down:
		_plan.append(["go", p, "Up to the training yard"])
	for p in up:
		_plan.append(["go", p, "Up to the training yard"])
	_plan.append(["go", ring + Vector2(-140, 160), "Up to the training yard"])
	_plan.append(["wait", 1.2, "And back down to the village"])
	var back: Array[Vector2] = up.duplicate()
	back.reverse()
	for p in back:
		_plan.append(["go", p, "And back down to the village"])
	var home := down.duplicate()
	home.reverse()
	for p in home:
		_plan.append(["go", p, "And back down to the village"])
	_plan.append(["wait", 2.0, ""])
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.07, 0.8)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 16; sb.content_margin_right = 16
	sb.content_margin_top = 8; sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	caption = Label.new()
	caption.add_theme_font_size_override("font_size", 26)
	caption.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	panel.add_child(caption)
	panel.position = Vector2(40, 60)
	layer.add_child(panel)


func _physics_process(delta: float) -> void:
	if _i >= _plan.size():
		_steer(Vector2.ZERO)
		return
	var step: Array = _plan[_i]
	if _t == 0.0 and step[2] != "":
		caption.text = step[2]
	panel_visible(step[2] != "")
	_t += delta
	match step[0]:
		"wait":
			_steer(Vector2.ZERO)
			if _t >= step[1]:
				_next()
		"go":
			var to: Vector2 = step[1] - lofi.global_position
			if to.length() < 22.0 or _t > 5.0:
				_next()
			else:
				_steer(Vector2(to.x, to.y / lofi.tuning.vertical_speed_scale).normalized())


func panel_visible(v: bool) -> void:
	caption.get_parent().visible = v


func _next() -> void:
	_i += 1
	_t = 0.0


func _steer(v: Vector2) -> void:
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for j in 4:
		if parts[j] > 0.05:
			Input.action_press(MOVES[j], parts[j])
		elif Input.is_action_pressed(MOVES[j]):
			Input.action_release(MOVES[j])
