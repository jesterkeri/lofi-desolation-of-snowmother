extends Node
## Plays Lofi's run by itself for a recorded clip: long runs in each direction so the stride reads, then a stop.
## Run: godot --path <project> --write-movie build/clips/run.avi --fixed-fps 30 --quit-after 300 res://tools/DemoRun.tscn

var room: Node
var _steps: Array = []
var _step := 0
var _step_t := 0.0
const MOVES := ["move_left", "move_right", "move_up", "move_down"]


func _ready() -> void:
	room = load("res://scenes/levels/TestRoom.tscn").instantiate()
	add_child(room)
	room.find_child("Lofi", true, false).mouse_enabled = false  # ignore the desktop cursor
	# Each step: [held actions, seconds]. The path comes back to where it started.
	_steps = [
		[[], 1.0],
		[["move_down"], 1.2],
		[["move_right"], 1.0],
		[["move_up"], 1.2],
		[["move_left"], 1.0],
		[["move_down", "move_right"], 1.0],
		[["move_up", "move_left"], 1.0],
		[[], 1.4],
	]


func _physics_process(delta: float) -> void:
	if _step >= _steps.size():
		return
	var s: Array = _steps[_step]
	if _step_t == 0.0:
		for a in s[0]:
			Input.action_press(a)
	_step_t += delta
	if _step_t >= s[1]:
		for a in MOVES:
			Input.action_release(a)
		_step += 1
		_step_t = 0.0
