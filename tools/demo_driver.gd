extends Node
## Plays the isometric test room by itself for a recorded clip (Godot Movie Maker).
## Run: godot --path <project> --write-movie build/clips/m1.avi --quit-after 720 res://tools/DemoM1.tscn

var room: Node
var lofi: Lofi
var dummy: Node2D
var _steps: Array = []
var _step := 0
var _step_t := 0.0
const MOVES := ["move_left", "move_right", "move_up", "move_down"]


func _ready() -> void:
	room = load("res://scenes/levels/TestRoom.tscn").instantiate()
	add_child(room)
	lofi = room.find_child("Lofi", true, false)
	lofi.mouse_enabled = false  # the desktop cursor over the recording window must not steer him
	dummy = room.find_child("StrawDummy", true, false)
	# Each step: [held actions, seconds | Vector2 offset from the dummy to walk to, tap action]
	_steps = [[[], 2.6, ""]]  # stand still first: idle breathing and a blink
	for dir in [["move_right"], ["move_right", "move_down"], ["move_down"], ["move_down", "move_left"],
			["move_left"], ["move_left", "move_up"], ["move_up"], ["move_up", "move_right"]]:
		_steps.append([dir, 0.32, ""])           # a full circle: all 8 facings
	_steps += [
		[["move_right"], 0.3, "flash_step"],
		[[], Vector2(-95, 0), ""],               # walk to the dummy's left
		[["move_right"], 0.04, ""],              # face it
		[[], 0.42, "attack"], [[], 0.42, "attack"], [[], 0.42, "attack"],
		[[], Vector2(0, 70), ""],                # walk below it
		[["move_up"], 0.42, "attack"], [["move_up"], 0.42, "attack"],
		[[], Vector2(100, -20), ""],             # walk to its right
		[["move_left"], 0.42, "attack"],
		[["move_left"], 0.3, "flash_step"],      # dash straight through it
		[[], 0.4, ""],
		[["move_up", "move_left"], 0.3, "flash_step"],
		[[], 1.0, ""],
	]


func _physics_process(delta: float) -> void:
	if _step >= _steps.size():
		return
	var s: Array = _steps[_step]
	var done := false
	if s[1] is Vector2:
		var d: Vector2 = dummy.global_position + s[1] - lofi.global_position
		_hold("move_right", d.x > 10.0)
		_hold("move_left", d.x < -10.0)
		_hold("move_down", d.y > 10.0)
		_hold("move_up", d.y < -10.0)
		done = absf(d.x) <= 10.0 and absf(d.y) <= 10.0
	else:
		if _step_t == 0.0:
			for a in s[0]:
				Input.action_press(a)
			if s[2] != "":
				Input.action_press(s[2])
		elif s[2] != "" and _step_t > 0.05:
			Input.action_release(s[2])
		done = _step_t >= s[1]
	_step_t += delta
	if done:
		for a in MOVES + ["attack", "flash_step"]:
			Input.action_release(a)
		_step += 1
		_step_t = 0.0


func _hold(action: String, on: bool) -> void:
	if on and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not on and Input.is_action_pressed(action):
		Input.action_release(action)
