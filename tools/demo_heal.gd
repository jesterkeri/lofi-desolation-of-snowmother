extends Node
## A film of the healing light: a wolf falls on the snowfield, a quiet moment, a rest at the fire.
## godot --path. --write-movie build/clips/heal.avi --fixed-fps 60 res://tools/DemoHeal.tscn

var lofi: Lofi


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		print("SOMEBODY CLOSES THIS WINDOW, frame ", Engine.get_frames_drawn())


func _ready() -> void:
	get_tree().auto_accept_quit = false            # the film is finished whatever happens to its window
	Progress.file = "user://demo_heal.json"
	Progress.forget()
	TitleScreen.shown_once = true
	DayNight.hour = 12.5
	DayNight.held = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	preload("res://tools/no_pad.gd").off()
	await get_tree().process_frame
	await get_tree().process_frame
	var story := village.get_node("Story") as Story
	for e in story.encounters:
		e.beaten = {0: true, 1: true, 2: true, 3: true}
	var steps := village.find_child("FirstSteps", true, false)
	if steps:
		steps.queue_free()
	lofi.global_position = Vector2(5480, 1560)
	await _wait(1.6)
	lofi.hp = 38
	lofi.health_changed.emit(38, lofi.max_hp)
	for at: Vector2 in [Vector2(430, 40), Vector2(560, -70)]:
		var w := DireWolf.new()
		w.position = lofi.global_position + at
		w.max_hp = 3
		w.target = lofi
		lofi.get_parent().add_child(w)
	for i in 420:
		var near: DireWolf = null
		for w in get_tree().get_nodes_in_group("enemies"):
			if w is DireWolf and w.hp > 0 and (near == null or w.global_position.distance_to(lofi.global_position) < near.global_position.distance_to(lofi.global_position)):
				near = w
		lofi.hp = maxi(lofi.hp, 38)
		if near == null:
			break
		if near.global_position.distance_to(lofi.global_position) < 235.0 and i % 14 == 0:
			lofi.face_toward(near.global_position - lofi.global_position)
			Input.action_press("attack")
		else:
			Input.action_release("attack")
		await get_tree().physics_frame
	Input.action_release("attack")
	print("they are down, frame ", Engine.get_frames_drawn())
	await _wait(2.4)
	print("quiet, frame ", Engine.get_frames_drawn())
	lofi.calm = 60.0
	await _wait(3.4)
	var f: SaveFire = story.fires.values()[1]
	await _run_to(f.global_position + Vector2(-230, 10))
	f.kindle()
	await _wait(1.0)
	lofi.hp = 60
	lofi.health_changed.emit(60, lofi.max_hp)
	lofi.calm = 0.0
	story.rest(f)
	await _wait(6.2)
	Progress.forget()
	get_tree().quit()


func _wait(s: float) -> void:
	for i in int(s * 60.0):
		await get_tree().physics_frame


func _run_to(at: Vector2) -> void:
	for i in 400:
		var d := at - lofi.global_position
		if d.length() < 60.0:
			break
		for k: Array in [["move_right", d.x > 24.0], ["move_left", d.x < -24.0], ["move_down", d.y > 16.0], ["move_up", d.y < -16.0]]:
			if k[1]:
				Input.action_press(k[0])
			else:
				Input.action_release(k[0])
		await get_tree().physics_frame
	for k in ["move_right", "move_left", "move_down", "move_up"]:
		Input.action_release(k)
