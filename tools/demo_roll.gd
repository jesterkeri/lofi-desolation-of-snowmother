extends Node
## Plays the dodge roll by itself for a recorded clip: out of a run to both sides, up, down, and from standing.
## Run: godot --path <project> --write-movie build/clips/roll.avi --fixed-fps 60 --quit-after 460 res://tools/DemoRoll.tscn

const MOVES := ["move_left", "move_right", "move_up", "move_down", "roll"]
## Each step: [held actions, seconds].
const STEPS := [
	[[], 1.0],
	[["move_right"], 0.55], [["move_right", "roll"], 0.1], [["move_right"], 0.85],
	[["move_left"], 0.7], [["move_left", "roll"], 0.1], [["move_left"], 0.8],
	[["move_down"], 0.4], [["move_down", "roll"], 0.1], [["move_down"], 0.6],
	[["move_up"], 0.4], [["move_up", "roll"], 0.1], [["move_up"], 0.6],
	[[], 0.6], [["roll"], 0.1], [[], 1.0],
]

var _step := 0
var _t := 0.0


func _ready() -> void:
	Progress.file = "user://demo_roll.json"
	Progress.forget()
	TitleScreen.shown_once = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	lofi.global_position = Vector2(5450, 1640)


func _physics_process(delta: float) -> void:
	if _step >= STEPS.size():
		return
	if _t == 0.0:
		for a in MOVES:
			if a in STEPS[_step][0]:
				Input.action_press(a)
			else:
				Input.action_release(a)
	_t += delta
	if _t >= STEPS[_step][1]:
		_step += 1
		_t = 0.0
