extends Node
## Clip of the dagger yeti's portal trick in the training yard, camera close. The first two times Lofi steps aside, the third time he is hit.
## Run: godot --path <project> --position 7000,4000 --write-movie build/clips/portal.avi --fixed-fps 60 --quit-after 900 res://tools/DemoPortal.tscn
const MOVES := ["move_left", "move_right", "move_up", "move_down"]
var lofi: Lofi
var y: YetiMob
var home := Vector2.ZERO
var dives := 0
var _open := 0.0
var _was := false
var _dash := 0
var _dir := Vector2.ZERO


func _ready() -> void:
	seed(3)
	Progress.file = "user://demo_portal.json"
	Progress.reset()
	FirstSteps.live = false
	DayNight.hour = 12.0
	DayNight.held = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	await get_tree().process_frame
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	preload("res://tools/no_pad.gd").off()
	home = (village.find_child("Trainer", true, false) as Node2D).global_position + Vector2(-330, 170)
	lofi.global_position = home
	for c in village.find_children("*", "Camera2D", true, false):
		(c as Camera2D).reset_smoothing()
	for c in village.find_children("*", "CanvasLayer", true, false):
		if c.name.to_lower().contains("hud"):
			(c as CanvasLayer).visible = false
	await get_tree().create_timer(0.5).timeout
	y = YetiMob.make("dagger")
	y.max_hp = 99
	y.set("portal_chance", 1.0)
	y.target = lofi
	y.position = home + Vector2(330, 30)
	lofi.get_parent().add_child(y)
	y._plan = YetiMob.S.SMASH


func _physics_process(delta: float) -> void:
	if y == null:
		return
	y.set("_portal_cool", minf(y.get("_portal_cool"), 0.7))
	lofi.hp = lofi.max_hp
	if Input.is_action_pressed("flash_step"):
		Input.action_release("flash_step")
	var out: bool = y.get("_out")
	if out and not _was:
		dives += 1
		_open = 0.0
	_was = out
	if out:
		_open += delta
	if _dash > 0:
		_dash -= 1
		_steer(_dir if _dash > 0 else Vector2.ZERO)
	elif out and _open > 0.52 and dives != 3:
		var off := y.global_position - lofi.global_position
		_dir = Vector2(-off.y * 2.0, off.x * 0.5).normalized()
		if _dir.dot(home - lofi.global_position) < 0.0:
			_dir = -_dir
		Input.action_press("flash_step")
		_dash = 8
		_steer(_dir)


func _steer(v: Vector2) -> void:
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for j in 4:
		if parts[j] > 0.05:
			Input.action_press(MOVES[j], parts[j])
		elif Input.is_action_pressed(MOVES[j]):
			Input.action_release(MOVES[j])
