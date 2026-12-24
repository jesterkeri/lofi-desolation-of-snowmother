extends Node
## Clip of the one continuous world (12 Dec): Lofi walks from the village over the bridge and up the snow shelf into the
## training yard (no scene change), breaks the practice rack with a full combo, and knocks the training dummy down with
## the slam. A small bot steers him with the stick actions and aims swings with a stand-in cursor.
## Run: godot --path <project> --write-movie build/clips/one_world.avi --fixed-fps 30 --quit-after 1500 res://tools/DemoWorld.tscn

const MOVES := ["move_left", "move_right", "move_up", "move_down"]

var lofi: Lofi
var caption: Label
var _plan: Array = []
var _i := 0
var _t := 0.0
var _press_k := -1


func _ready() -> void:
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	var y: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/yard2.json"))
	var off := Vector2(y["offset"][0], y["offset"][1])
	var to_bridge := [[815, 934], [990, 878], [889, 714], [831, 689], [835, 655], [868, 613], [874, 555], [903, 535], [951, 531], [1109, 452]]
	_plan.append(["wait", 0.5, "One map: the village and the training yard"])
	for p in to_bridge:
		_plan.append(["go", Vector2(p[0], p[1]) * 2.0, "Over the bridge"])
	var route: Array = y["corridor"]
	for i in range(1, 8):
		_plan.append(["go", Vector2(route[i][0], route[i][1]), "Up the snow shelf into the yard, no loading"])
	var rack := village.find_child("YardRack", true, false) as Node2D
	var dummy := village.find_child("TrainingDummy", true, false) as Node2D
	var ring := Vector2(y["marks"]["ring"][0], y["marks"]["ring"][1]) + off
	_plan.append(["go", ring + Vector2(-120, 170), "Into the clearing"])
	_plan.append(["go", (ring + rack.global_position) * 0.5 + Vector2(0, 120), "The practice rack (Astra's 3D, breaks for real)"])
	_plan.append(["go", rack.global_position + Vector2(10, 70), "The practice rack (Astra's 3D, breaks for real)"])
	_plan.append(["swing", [rack.global_position + Vector2(0, -40), 6], "A full combo ending in the slam"])
	_plan.append(["wait", 1.6, "It comes apart and lies as rubble"])
	_plan.append(["go", dummy.global_position + Vector2(-20, 90), "The training dummy"])
	_plan.append(["swing", [dummy.global_position + Vector2(0, -40), 2], "It wobbles away from each blow"])
	_plan.append(["wait", 0.8, ""])
	_plan.append(["swing", [dummy.global_position + Vector2(0, -40), 6], "The slam knocks it flat, then it gets back up"])
	_plan.append(["wait", 3.0, ""])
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
		"swing":
			_steer(Vector2.ZERO)
			lofi.mouse_aim = true
			lofi.fake_cursor = step[1][0]
			var k := int(_t / 0.45)
			var press := fmod(_t, 0.45) < 0.08 and k < int(step[1][1])
			if press and not Input.is_action_pressed("attack"):
				Input.action_press("attack")
			elif not press and Input.is_action_pressed("attack"):
				Input.action_release("attack")
			if _t > int(step[1][1]) * 0.45 + 1.4:
				lofi.mouse_aim = false
				lofi.fake_cursor = Vector2.INF
				_next()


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
