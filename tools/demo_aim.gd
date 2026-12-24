extends Node
## Clip of the controls, the Hades way: he runs where you push and faces his run; the cursor turns him
## when he stands and aims his swings; phones too. Part 1, keyboard and mouse: a drawn ring stands in for the cursor. Part 2, phone: two thumbs on the touch
## controls. A caption says what is held.
## Run: godot --path <project> --write-movie build/clips/aim_controls.avi --fixed-fps 30 --quit-after 450 res://tools/DemoAim.tscn

const MOVES := ["move_left", "move_right", "move_up", "move_down"]

var room: Node
var lofi: Lofi
var cursor: Node2D
var caption: Label
var t := 0.0
var _home := Vector2.ZERO
var _cursor_pos := Vector2.ZERO
var _phase := -1
var _tc: TouchControls

## [start second, caption, held keys, cursor mode]
const STEPS := [
	[0.0, "Mouse: standing, he faces the cursor", [], "park"],
	[1.0, "WASD: he runs where you push, facing his run", ["move_right"], "hold"],
	[2.3, "Turning: he swings round through his run", ["move_down"], "hold"],
	[3.3, "Turning: he swings round through his run", ["move_left"], "hold"],
	[4.3, "", ["move_up"], "hold"],
	[5.3, "Swing: he turns to the cursor, then back to his run", ["move_left"], "hold"],
	[7.6, "Phone: left thumb moves him, right thumb aims his swings", [], "phone"],
	[12.2, "Phone: tap Attack", [], "phone"],
	[14.2, "", [], "phone"],
]


func _ready() -> void:
	room = load("res://scenes/levels/TestRoom.tscn").instantiate()   # open floor: nothing in the way of the moves
	add_child(room)
	lofi = room.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false               # the desktop cursor over the recording window must not steer him
	_home = lofi.global_position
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
	_cursor_pos = _home + Vector2(340, -160)
	lofi.mouse_aim = true
	lofi.fake_cursor = _cursor_pos


func _physics_process(delta: float) -> void:
	t += delta
	var k := 0
	for i in STEPS.size():
		if t >= float(STEPS[i][0]):
			k = i
	if k != _phase:
		_enter(k)
	var mode: String = STEPS[k][3]
	match mode:
		"sweep":
			var a := (t - float(STEPS[k][0])) * 1.6
			_cursor_pos = lofi.global_position + Vector2(cos(0.4 + a), sin(0.4 + a) * 0.6) * 300.0
		"phone":
			_phone(t - float(STEPS[6][0]))
	if mode != "phone":
		lofi.fake_cursor = _cursor_pos
		cursor.position = _cursor_pos
	if _phase == 5:
		var since := t - float(STEPS[5][0])
		var press := (since > 0.1 and since < 0.17) or (since > 0.55 and since < 0.62)
		if press and not Input.is_action_pressed("attack"):
			Input.action_press("attack")
		elif not press and Input.is_action_pressed("attack"):
			Input.action_release("attack")


func _enter(k: int) -> void:
	_phase = k
	for a in MOVES:
		Input.action_release(a)
	for a in STEPS[k][2]:
		Input.action_press(a)
	caption.text = STEPS[k][1]
	caption.get_parent().visible = caption.text != ""
	if k == 6:
		cursor.visible = false
		lofi.mouse_aim = false
		lofi.fake_cursor = Vector2.INF
		_tc = TouchControls.instance()
		if _tc:
			_tc.mobile = true                    # recorded on a PC: play it as a phone would


## Two thumbs: the left one sweeps the move stick round, the right one aims the other way; then a tap on Attack.
func _phone(s: float) -> void:
	if _tc == null:
		return
	var scr := _tc._screen()
	var left := Vector2(250, scr.y - 230)
	var right := Vector2(scr.x * 0.6, scr.y * 0.42)
	if s < 0.05:
		_touch(0, left, true)
		return
	if s < 4.6:
		var a := s * 1.1
		_drag(0, left + Vector2(cos(a), sin(a)) * 80.0)
		if s > 1.2 and s < 1.25:
			_touch(1, right, true)
		elif s >= 1.25 and s < 4.0:
			var b := -PI * 0.5 + (s - 1.25) * 0.9
			_drag(1, right + Vector2(cos(b), sin(b)) * 70.0)
		elif s >= 4.0 and s < 4.05:
			_touch(1, right, false)
		return
	if s < 4.65:
		_touch(0, left, false)
		return
	var atk: Vector2 = _tc.buttons()["attack"][0]
	for tap in [5.0, 5.45, 5.9]:
		if s >= tap and s < tap + 0.05:
			_touch(2, atk, true)
		elif s >= tap + 0.12 and s < tap + 0.17:
			_touch(2, atk, false)


func _touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	_tc._input(e)
	lofi._input(e)


func _drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	_tc._input(e)
	lofi._input(e)
