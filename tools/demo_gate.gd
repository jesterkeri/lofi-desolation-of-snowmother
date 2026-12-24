extends Node
## A film of Lofi smashing the ice in the village gate. godot --path. --write-movie build/clips/gate.avi --fixed-fps 60 res://tools/DemoGate.tscn -- <slow|combo> [hour]

func _ready() -> void:
	get_tree().auto_accept_quit = false
	var a := OS.get_cmdline_user_args()
	Progress.file = "user://demo_gate_%d.json" % OS.get_process_id()
	Progress.forget()
	FirstSteps.live = false
	TitleScreen.shown_once = true
	DayNight.hour = float(a[1]) if a.size() > 1 else 12.0
	DayNight.held = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	preload("res://tools/no_pad.gd").off()
	await get_tree().process_frame
	lofi.global_position = Vector2(4868, -1640)
	await _wait(1.6)
	lofi.face_toward(Vector2.UP)
	if a[0] == "slow":
		for i in 6:
			lofi.global_position = Vector2(4868 + [0, 60, -40, 30, -90, 0][i], -1646)
			lofi.face_toward(Vector2.UP)
			Input.action_press("attack")
			await _wait(0.05)
			Input.action_release("attack")
			await _wait(0.95)
	else:
		for i in 14:
			Input.action_press("attack")
			await _wait(0.05)
			Input.action_release("attack")
			await _wait(0.17)
	await _wait(3.5)
	Progress.forget()
	get_tree().quit()


func _wait(s: float) -> void:
	for i in int(s * 60.0):
		await get_tree().physics_frame
