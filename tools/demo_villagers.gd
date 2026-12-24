extends Node
## Clip of the village with its people. Lofi stands at the start while the lanky kid and the toddler walk round him, goes over to the round one, past the
## hunter (who stops and looks at him), up the stairs and past the elder, the mother and her sleepy child. Run: godot --path <project> --write-movie
## build/clips/villagers.avi --fixed-fps 30 --quit-after 1260 res://tools/DemoVillagers.tscn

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
	_plan = [
		["wait", 4.0, "The village"],
		["go", Vector2(900, 1860), "The round one, resting by the bench"],
		["go", Vector2(760, 1880), "The round one, resting by the bench"],
		["wait", 1.6, "The round one, resting by the bench"],
		["go", Vector2(1500, 1900), "The lanky kid and the toddler"],
		["wait", 2.4, "The lanky kid and the toddler"],
		["go", Vector2(1900, 1840), "The hunter stops for Lofi"],
		["go", Vector2(2080, 1860), "The hunter stops for Lofi"],
		["wait", 2.6, "The hunter stops for Lofi"],
		["go", Vector2(1960, 1700), "Up to the elder"],
		["go", Vector2(1880, 1560), "Up to the elder"],
		["go", Vector2(1640, 1480), "Up to the elder"],
		["go", Vector2(1500, 1500), "The elder, the mother and her sleepy child"],
		["wait", 1.2, "The elder, the mother and her sleepy child"],
		["go", Vector2(1180, 1490), "The elder, the mother and her sleepy child"],
		["wait", 3.0, "The elder, the mother and her sleepy child"],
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


func _physics_process(_delta: float) -> void:
	if _i >= _plan.size():
		_steer(Vector2.ZERO)
		return
	var step: Array = _plan[_i]
	caption.text = step[2]
	_t += _delta
	match step[0]:
		"wait":
			_steer(Vector2.ZERO)
			if _t >= step[1]:
				_next()
		"go":
			var to: Vector2 = step[1] - lofi.global_position
			if to.length() < 22.0 or _t > 6.0:
				_next()
			else:
				_steer(Vector2(to.x, to.y / lofi.tuning.vertical_speed_scale).normalized() * 0.6)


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
