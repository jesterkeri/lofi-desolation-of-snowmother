extends Node
## Clip of the controls: he always faces the mouse cursor (or the controller's right stick). W runs
## toward the cursor and moving the mouse steers him; S backs away from it and A / D step to its sides, still facing it.
## Left click swings toward the cursor, right click flash steps. Controller: twin-stick, the left stick moves him in
## screen directions and the right stick sets where he faces. A drawn ring stands in for the cursor; it keeps its place
## on screen like a real mouse while the camera follows him.
## Run: godot --path <project> --write-movie build/clips/steer_controls.avi --fixed-fps 30 --quit-after 600 res://tools/DemoSteer.tscn

const MOVES := ["move_left", "move_right", "move_up", "move_down", "aim_left", "aim_right", "aim_up", "aim_down"]

## [start second, caption, held actions, cursor angle (degrees, 0 = right, -90 = up) or "sweep" / "off"]
const STEPS := [
	[0.0, "Mouse: he always faces the cursor", [], 0.0],
	[1.2, "W: runs toward the cursor", ["move_up"], 0.0],
	[2.2, "Move the mouse to steer", ["move_up"], "sweep"],
	[5.2, "S: backs away, still facing it", ["move_down"], -20.0],
	[6.6, "A and D: side steps round it", ["move_left"], 100.0],
	[7.9, "A and D: side steps round it", ["move_right"], 100.0],
	[9.2, "W and D together: forward and aside", ["move_up", "move_right"], 140.0],
	[10.4, "Left click: swing toward the cursor", [], 180.0],
	[12.2, "Right click: flash step", ["move_up"], 200.0],
	[13.6, "Controller: left stick moves, right stick faces", ["move_right", "aim_up"], "off"],
	[15.0, "Controller: left stick moves, right stick faces", ["move_down", "aim_up"], "off"],
	[16.4, "Let go of the right stick: he faces his run", ["move_left"], "off"],
	[17.8, "", [], "off"],
]

var lofi: Lofi
var cursor: Node2D
var caption: Label
var t := 0.0
var _phase := -1
var _angle := 0.0


func _ready() -> void:
	var room: Node = load("res://scenes/levels/TestRoom.tscn").instantiate()   # open floor: nothing in the way
	add_child(room)
	lofi = room.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false               # the desktop cursor over the recording window must not steer him
	cursor = Node2D.new()
	cursor.z_index = 100
	cursor.draw.connect(func() -> void:
		cursor.draw_arc(Vector2.ZERO, 14.0, 0, TAU, 32, Color(0.05, 0.06, 0.08, 0.9), 5.0, true)
		cursor.draw_arc(Vector2.ZERO, 14.0, 0, TAU, 32, Color(1, 1, 1, 0.95), 2.5, true)
		cursor.draw_circle(Vector2.ZERO, 3.0, Color(1, 1, 1, 0.95)))
	lofi.get_parent().add_child(cursor)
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
	t += delta
	var k := 0
	for i in STEPS.size():
		if t >= float(STEPS[i][0]):
			k = i
	if k != _phase:
		_enter(k)
	var mode = STEPS[k][3]
	if mode is String and mode == "off":
		cursor.visible = false
		lofi.mouse_aim = false
		lofi.fake_cursor = Vector2.INF
	else:
		if mode is String:                       # sweep the mouse round from the right, over the top, to the left
			_angle = lerpf(0.0, -300.0, clampf((t - float(STEPS[k][0])) / 3.0, 0.0, 1.0))
		else:
			_angle = move_toward(_angle, float(mode), 400.0 * delta)
		var rel := Vector2(cos(deg_to_rad(_angle)), sin(deg_to_rad(_angle))) * 300.0 + Vector2(0, -60)
		lofi.mouse_aim = true
		lofi.fake_cursor = lofi.global_position + rel
		cursor.visible = true
		cursor.position = lofi.fake_cursor
	var since := t - float(STEPS[k][0])
	if k == 7:
		_tap("attack_mouse", since > 0.2 and since < 0.27 or since > 0.75 and since < 0.82)
	elif k == 8:
		_tap("dash_mouse", since > 0.5 and since < 0.57)


func _tap(action: String, down: bool) -> void:
	if down and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not down and Input.is_action_pressed(action):
		Input.action_release(action)


func _enter(k: int) -> void:
	_phase = k
	for a in MOVES:
		Input.action_release(a)
	for a in STEPS[k][2]:
		Input.action_press(a)
	caption.text = STEPS[k][1]
	caption.get_parent().visible = caption.text != ""
