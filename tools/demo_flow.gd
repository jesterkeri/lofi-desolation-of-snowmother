extends "res://tools/demo_driver.gd"
## Records the combo flow: two moves then stop (recovery into the guard, the guard, the sheathe), the full combo into
## the slam and getting up, then a run with a stop and a turn.
## Run: godot --path <project> --write-movie build/clips/flow.avi --fixed-fps 30 --quit-after 960 res://tools/DemoFlow.tscn


func _ready() -> void:
	super._ready()
	_steps = [
		[[], 0.8, ""],
		[[], Vector2(-200, 0), ""],
		[["move_right"], 0.1, ""],
		[[], 0.4, ""],
		[[], 0.22, "attack"], [[], 0.22, "attack"],   # moves 1 and 2, then stop
		[[], 4.4, ""],                                # eases into the guard, holds it, sheathes
		[[], Vector2(-300, 0), ""],
		[["move_right"], 0.1, ""],
		[[], 0.4, ""],
	]
	for i in 12:
		_steps.append([[], 0.22, "attack"])          # the full combo into the slam
	_steps += [
		[[], 4.6, ""],                                # gets up into the guard, sheathes
		[["move_down"], 0.9, ""],                     # run, then let go: the stop
		[[], 1.5, ""],
		[["move_right"], 0.9, ""], [["move_left"], 1.0, ""],   # the turn
		[[], 1.6, ""],
	]
