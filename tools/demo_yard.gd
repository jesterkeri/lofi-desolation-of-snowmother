extends Node
## Clip of the training yard (12 Dec): Lofi comes in off the bridge, breaks the practice rack and the straw bundles
## with his sword (the pieces fly, bounce and stay), then hits the dummy. A small bot steers him with the stick
## actions and aims with a stand-in cursor.
## Run: godot --path <project> --write-movie build/clips/training_yard.avi --fixed-fps 30 --quit-after 780 res://tools/DemoYard.tscn

const MOVES := ["move_left", "move_right", "move_up", "move_down"]

var yard: Node2D
var lofi: Lofi
var caption: Label
var _plan: Array = []
var _i := 0
var _t := 0.0
var _data: Dictionary


func _ready() -> void:
	yard = load("res://scenes/levels/TrainingYard.tscn").instantiate()
	add_child(yard)
	lofi = yard.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/training_yard.json"))
	var rack := _foot("rack")
	var sheaves := _foot("sheaves")
	var dummy := Vector2(_data["marks"]["dummy"][0], _data["marks"]["dummy"][1])
	# [kind, value, caption]: wait seconds | go to a point | swing at a point n times
	_plan = [
		["wait", 0.6, "Training yard: in off the bridge from the village"],
		["go", rack + Vector2(10, 92), "Walk up to the practice rack"],
		["swing", [rack, 3], "Each blow chips it; at half its hits it cracks"],
		["wait", 0.6, ""],
		["swing", [rack, 5], "A full combo ending in the slam: it comes apart as the real 3D rack"],
		["wait", 1.2, "The pieces tumble, land and stay as rubble"],
		["go", rack + Vector2(0, 0), "Lofi can walk where it stood"],
		["go", sheaves + Vector2(70, 80), ""],
		["swing", [sheaves, 5], "Straw takes fewer hits, and comes apart in clumps"],
		["swing", [sheaves, 2], ""],
		["wait", 1.4, ""],
		["go", dummy + Vector2(-20, 120), "The dummy stands in the ring"],
		["swing", [dummy, 3], ""],
		["wait", 1.0, ""],
	]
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


func _foot(nm: String) -> Vector2:
	for b in _data["breakables"]:
		if b["name"] == nm:
			var c := Vector2.ZERO
			for q in b["footprint"]:
				c += Vector2(q[0], q[1])
			return c / b["footprint"].size()
	return Vector2.ZERO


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
			if to.length() < 14.0 or _t > 6.0:
				_steer(Vector2.ZERO)
				_next()
			else:
				_steer(Vector2(to.x, to.y / lofi.tuning.vertical_speed_scale).normalized())
		"swing":
			_steer(Vector2.ZERO)
			var target: Vector2 = step[1][0]
			var n: int = step[1][1]
			lofi.mouse_aim = true
			lofi.fake_cursor = target
			var k := int(_t / 0.42)
			var press := fmod(_t, 0.42) < 0.07 and k < n
			if press and not Input.is_action_pressed("attack"):
				Input.action_press("attack")
			elif not press and Input.is_action_pressed("attack"):
				Input.action_release("attack")
			if _t > n * 0.42 + 1.1:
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
