extends "res://tools/demo_driver.gd"
## Lofi at two paces with the same button presses, for a side by side. Nothing here changes the game. Run: godot --path <project> --write-movie
## build/clips/pace.avi --fixed-fps 60 --quit-after 900 res://tools/DemoPace.tscn -- [fast]

const FAST := {"run_speed": 470.0, "sprint_speed_scale": 1.3, "accel": 7000.0, "decel": 7000.0, "stop_slide_time": 0.15, "turn_rate": 1100.0,
	"combo_speed": 1.7, "recover_rate": 1.5, "recover_cancel": 0.25, "combo_lunge_scale": 1.3,
	"slam_hang": 0.3, "slam_dive": 0.15, "slam_hold": 0.28, "roll_rate": 1.4}


func _ready() -> void:
	FirstSteps.live = false
	DayNight.hour = 12.0
	DayNight.held = true
	room = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(room)
	lofi = room.find_child("Lofi", true, false)
	lofi.mouse_enabled = false
	var trainer := room.find_child("Trainer", true, false) as Node2D
	lofi.global_position = trainer.global_position + Vector2(-520, 330)
	trainer.visible = false
	if "fast" in OS.get_cmdline_user_args():
		lofi.tuning = lofi.tuning.duplicate()
		for k: String in FAST:
			lofi.tuning.set(k, FAST[k])
	_steps = [
		[[], 0.6, ""],
		[["move_right"], 0.9, ""], [["move_left"], 0.9, ""], [["move_down", "move_right"], 0.6, ""], [["move_up"], 0.6, ""], [["move_left"], 0.5, "roll"], [[], 0.6, ""],
		[["move_right"], 0.1, ""],
	]
	for i in 14:
		_steps.append([[], 0.18, "attack"])
	_steps += [[[], 1.6, ""], [["move_left"], 0.35, ""], [[], 0.18, "attack"], [[], 0.18, "attack"], [["move_left"], 0.7, ""], [[], 0.8, ""]]
