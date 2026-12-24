extends Node
## A film of this morning's changes: the blue light up the stairs, the ice in the gate, a wolf's points flying to Lofi.
## godot --path. --position 7000,4000 --write-movie build/clips/new.avi --fixed-fps 60 res://tools/DemoNew.tscn

var lofi: Lofi


func _ready() -> void:
	get_tree().auto_accept_quit = false
	Progress.file = "user://demo_new_%d.json" % OS.get_process_id()
	Progress.forget()
	FirstSteps.file = "user://demo_new_steps_%d.json" % OS.get_process_id()
	var f := FileAccess.open(FirstSteps.file, FileAccess.WRITE)
	f.store_string('["run"]')
	f.close()
	TitleScreen.shown_once = true
	DayNight.hour = 19.4
	DayNight.held = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	preload("res://tools/no_pad.gd").off()
	await get_tree().process_frame
	var story := village.get_node("Story") as Story
	var steps := story.get_node("FirstSteps") as FirstSteps
	lofi.global_position = Vector2(1800, 1850)
	await _wait(2.6)
	for p in [Vector2(1862, 1792), Vector2(1862, 1736), Vector2(1700, 1420), Vector2(1700, 1310), Vector2(1876, 1090)]:
		await _run_to(p)
	await _wait(1.4)
	# the gate
	DayNight.hour = 12.0
	steps.seen = {"run": true, "yard": true, "attack": true, "roll": true, "flash": true}
	steps.now = ""
	lofi.global_position = Vector2(4840, -1575)
	await _wait(1.6)
	await _run_to(Vector2(4868, -1650))
	lofi.face_toward(Vector2.UP)
	for i in 14:
		Input.action_press("attack")
		await _wait(0.05)
		Input.action_release("attack")
		await _wait(0.17)
	await _wait(1.8)
	# a wolf
	steps.seen["gate"] = true
	steps.seen["road"] = true
	steps.seen["growl"] = true
	var en := story.encounters[0]
	lofi.global_position = en.global_position + Vector2(-330, 60)
	await _wait(1.4)
	lofi.hp = 55
	lofi.health_changed.emit(55, lofi.max_hp)
	for i in 420:
		if en.living.is_empty():
			break
		var w := en.living[0]
		lofi.hp = maxi(lofi.hp, 55)
		if w.global_position.distance_to(lofi.global_position) < 235.0 and i % 14 == 0:
			lofi.face_toward(w.global_position - lofi.global_position)
			Input.action_press("attack")
		else:
			Input.action_release("attack")
		await get_tree().physics_frame
	Input.action_release("attack")
	await _wait(4.0)
	Progress.forget()
	DirAccess.remove_absolute(FirstSteps.file)
	get_tree().quit()


func _wait(s: float) -> void:
	for i in int(s * 60.0):
		await get_tree().physics_frame


func _run_to(at: Vector2) -> void:
	for i in 200:
		var d := at - lofi.global_position
		if d.length() < 34.0:
			break
		for k: Array in [["move_right", d.x > 14.0], ["move_left", d.x < -14.0], ["move_down", d.y > 10.0], ["move_up", d.y < -10.0]]:
			if k[1]:
				Input.action_press(k[0])
			else:
				Input.action_release(k[0])
		await get_tree().physics_frame
	for k in ["move_right", "move_left", "move_down", "move_up"]:
		Input.action_release(k)
