extends Node
## Clip of the controls, Path of Exile 2's way. Mouse: hold the left button and he runs to the cursor and follows it; a click sends him to that spot and
## he stops on it; right click swings toward the cursor; Space flash steps; WASD moves in screen directions. Controller: the left stick moves, the right
## stick aims. A drawn ring stands in for the cursor (it keeps its place on screen while the camera follows him, like a real mouse) and a fading ring
## marks each click. Run: godot --path <project> --write-movie build/clips/click_move.avi --fixed-fps 30 --quit-after 640 res://tools/DemoClick.tscn

const PADS := ["move_left", "move_right", "move_up", "move_down", "aim_left", "aim_right", "aim_up", "aim_down"]
const START := Vector2(1100, 1900)
## open snow on the square below the terrace, tried in order (one with a villager on it is skipped)
const SPOTS := [Vector2(1480, 1930), Vector2(1380, 2000), Vector2(900, 1940), Vector2(1000, 2010), Vector2(1250, 1960)]

## [start second, caption, held actions, cursor: angle in degrees (0 = right, 90 = down) at RADIUS from him,
## "sweep" (held, swinging from the right round below him to the left), "click" (a fixed spot, offset from where he
## stands when the step begins) or "off"; click offset]
const RADIUS := 250.0
const STEPS := [
	[0.0, "Mouse", [], -10.0, null],
	[1.4, "Hold left click: he runs to the cursor", ["move_mouse"], 0.0, null],
	[2.6, "Keep holding and move the mouse: he follows it", ["move_mouse"], "sweep", null],
	[4.8, "Let go: he stops where the cursor was", [], 180.0, null],
	[6.2, "Click a spot: he runs there and stops on it", [], "click", 0],
	[9.0, "Click a spot: he runs there and stops on it", [], "click", 2],
	[11.6, "Right click: swing toward the cursor", [], 200.0, null],
	[14.4, "Space: flash step", [], 20.0, null],
	[16.0, "WASD: screen directions, he faces his run", ["move_left"], "off", null],
	[17.0, "WASD: screen directions, he faces his run", ["move_down"], "off", null],
	[17.7, "Controller: left stick moves, right stick aims", ["move_right", "aim_up"], "off", null],
	[19.0, "Let go of the right stick: he faces his run", ["move_left"], "off", null],
	[20.2, "", [], "off", null],
]

var lofi: Lofi
var cursor: Node2D
var marker: Node2D
var caption: Label
var t := 0.0
var _phase := -1
var _angle := 0.0
var _spot := Vector2.INF
var _feet := Vector2.ZERO            ## his feet from the screen's centre when the camera is settled (angle 0 = level with them)


func _ready() -> void:
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false               # the desktop cursor over the recording window must not steer him
	lofi.global_position = START
	lofi.camera.reset_smoothing()
	_feet = -lofi.camera.position            # the camera looks a little above his feet
	cursor = _ring(14.0, 1.0)
	marker = _ring(22.0, 0.0)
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


func _ring(r: float, alpha: float) -> Node2D:
	var n := Node2D.new()
	n.z_index = 100
	n.modulate.a = alpha
	n.draw.connect(func() -> void:
		n.draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color(0.05, 0.06, 0.08, 0.9), 5.0, true)
		n.draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color(1, 1, 1, 0.95), 2.5, true)
		n.draw_circle(Vector2.ZERO, 3.0, Color(1, 1, 1, 0.95)))
	lofi.get_parent().add_child(n)
	return n


func _physics_process(delta: float) -> void:
	t += delta
	var k := 0
	for i in STEPS.size():
		if t >= float(STEPS[i][0]):
			k = i
	if k != _phase:
		_enter(k)
	var since := t - float(STEPS[k][0])
	var mode = STEPS[k][3]
	marker.modulate.a = maxf(marker.modulate.a - delta * 0.8, 0.0)
	if mode is String and mode == "off":
		cursor.visible = false
		lofi.mouse_aim = false
		lofi.fake_cursor = Vector2.INF
		return
	cursor.visible = true
	lofi.mouse_aim = true
	if mode is String and mode == "click":
		# the cursor glides onto the spot, clicks, then drifts off while he runs there
		var on := clampf(since / 0.5, 0.0, 1.0)
		var pos := _screen_cursor()
		var target := _spot if since < 0.9 else _spot + Vector2(160, -140)
		lofi.fake_cursor = pos.lerp(target, on) if since < 0.9 else lofi.fake_cursor.move_toward(target, 300.0 * delta)
		var down := since > 0.55 and since < 0.62
		_tap("move_mouse", down)
		if down:
			marker.position = _spot
			marker.modulate.a = 1.0
	else:
		if mode is String:                   # "sweep": from his right, round below him, to his left
			_angle = lerpf(0.0, 180.0, clampf(since / 2.0, 0.0, 1.0))
		else:
			_angle = move_toward(_angle, float(mode), 400.0 * delta)
		lofi.fake_cursor = _screen_cursor()
	cursor.position = lofi.fake_cursor
	if k == 6:
		_tap("attack_mouse", fmod(since, 0.55) < 0.07 and since > 0.3 and since < 2.0)
	elif k == 7:
		_tap("flash_step", since > 0.4 and since < 0.47)


## The click lands on open snow: the lanky kid and the toddler walk a loop round this square, so a spot with one of
## them on it is skipped for the next.
func _clear_spot(first: int) -> Vector2:
	for i in SPOTS.size():
		var p: Vector2 = SPOTS[(first + i) % SPOTS.size()]
		var clear := p.distance_to(lofi.global_position) > 220.0
		for v in get_tree().get_nodes_in_group("villagers"):
			if (v as Node2D).global_position.distance_to(p) < 120.0:
				clear = false
		if clear:
			return p
	return SPOTS[first]


## Like a real mouse, the cursor keeps its place on the screen (not on the floor) while the camera follows him.
func _screen_cursor() -> Vector2:
	return lofi.camera.get_screen_center_position() + _feet + Vector2(RADIUS, 0).rotated(deg_to_rad(_angle))


func _tap(action: String, down: bool) -> void:
	if down and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not down and Input.is_action_pressed(action):
		Input.action_release(action)


func _enter(k: int) -> void:
	_phase = k
	for a in PADS + ["move_mouse", "attack_mouse", "flash_step"]:
		Input.action_release(a)
	for a in STEPS[k][2]:
		Input.action_press(a)
	if STEPS[k][4] != null:
		_spot = _clear_spot(int(STEPS[k][4]))
	caption.text = STEPS[k][1]
	caption.get_parent().visible = caption.text != ""
