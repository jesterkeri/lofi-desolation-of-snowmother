extends Node
## Films Lofi doing what the thumb says (30 Dec, after the first review from outside): he turns round at a run and runs out of a blow.
##   Godot --path. --write-movie build/clips/answers.avi --fixed-fps 60 --quit-after 560 res://tools/DemoAnswers.tscn [-- --old]
## --old = with the numbers from before that review.

const KEYS := ["move_left", "move_right", "move_up", "move_down"]
const OLD := {"turn_angle": 135.0, "turn_sharp": 1100.0, "turn_sharp_from": 181.0, "turn_grip": 1.0, "recover_run": 9.0, "recover_run_slam": 9.0, "push_memory": 0.0}
## [from this step on, where the stick points, is attack pressed at that step]
const DO := [[40, Vector2.RIGHT, false], [80, Vector2.LEFT, false], [125, Vector2.RIGHT, false], [165, Vector2.UP, false], [195, Vector2.DOWN, false], [225, Vector2.ZERO, false],
	[250, Vector2.RIGHT, false], [262, Vector2.ZERO, true], [268, Vector2.LEFT, false], [310, Vector2.ZERO, true], [316, Vector2.RIGHT, false], [358, Vector2.ZERO, true],
	[372, Vector2.ZERO, true], [398, Vector2.ZERO, true], [410, Vector2.LEFT, false], [460, Vector2.RIGHT, false], [490, Vector2.ZERO, false]]
var lofi: Lofi
var _i := 0


func _ready() -> void:
	seed(3)
	var room: Node = load("res://scenes/levels/TestRoom.tscn").instantiate()
	add_child(room)
	lofi = room.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	if "--old" in OS.get_cmdline_user_args():
		lofi.tuning = lofi.tuning.duplicate()
		for k: String in OLD:
			lofi.tuning.set(k, OLD[k])


func _physics_process(_delta: float) -> void:
	_i += 1
	Input.action_release("attack")
	for d: Array in DO:
		if d[0] == _i:
			var way: Vector2 = d[1]
			for k in KEYS:
				Input.action_release(k)
			for p: Array in [["move_right", way.x], ["move_left", -way.x], ["move_down", way.y], ["move_up", -way.y]]:
				if p[1] > 0.0:
					Input.action_press(p[0], p[1])
			if d[2]:
				Input.action_press("attack")
