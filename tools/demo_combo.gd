extends "res://tools/demo_driver.gd"
## Records the 5-hit combo next to the straw dummy (Godot Movie Maker), then the 3-hit from the front.
## Run: godot --path <project> --write-movie build/clips/combo.avi --fixed-fps 30 --quit-after 480 res://tools/DemoCombo.tscn
## Add "-- --smooth" at the end to record the old timing (every rendered frame, no anticipation hold) for comparison.


func _ready() -> void:
	super._ready()
	if "--smooth" in OS.get_cmdline_user_args():
		lofi.tuning.attack_step = 1
		lofi.tuning.strike_step = 1
		lofi.tuning.anticipation_hold = 0.0
	_steps = [
		[[], 0.8, ""],
		[[], Vector2(-300, 0), ""],              # well to the dummy's left: the combo carries him far
		[["move_right"], 0.1, ""],               # face it
		[[], 0.5, ""],
	]
	for i in 12:
		_steps.append([[], 0.22, "attack"])      # keep pressing: all five moves
	_steps += [
		[[], 1.4, ""],
		[[], Vector2(0, -230), ""],              # above it, facing down toward the camera
		[["move_down"], 0.1, ""],
		[[], 0.5, ""],
		[[], 0.22, "attack"], [[], 0.22, "attack"], [[], 0.22, "attack"], [[], 0.22, "attack"],   # the 3-hit
		[[], 2.0, ""],
	]
