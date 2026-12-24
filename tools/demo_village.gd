extends Node
## Lofi in the village square for a recorded clip: runs, a sprint, flash steps and the full combo, so the snow
## simulation shows (footprints, skids, the slam crater, prints filling back in).
## Run: godot --path <project> --write-movie build/clips/village.avi --fixed-fps 30 --quit-after 600 res://tools/DemoVillage.tscn

var room: Node
var lofi: Node
var _steps: Array = []
var _step := 0
var _step_t := 0.0
const MOVES := ["move_left", "move_right", "move_up", "move_down"]


func _ready() -> void:
	room = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(room)
	lofi = room.find_child("Lofi", true, false)
	lofi.mouse_enabled = false
	if "--overview" in OS.get_cmdline_user_args():
		# the whole square in one picture: zoom the camera out to the room and stop
		var cam: Camera2D = lofi.get_node("Camera2D")
		var w: float = room.get("room_width"); var h: float = room.get("room_height")
		cam.zoom = Vector2.ONE * minf(1280.0 / w, 720.0 / h)
		cam.limit_left = -100000; cam.limit_right = 100000; cam.limit_top = -100000; cam.limit_bottom = 100000
		cam.position_smoothing_enabled = false
		cam.top_level = true
		cam.global_position = Vector2(w / 2.0, h / 2.0)
		_steps = [[[], 10.0, ""]]
		return
	if "--see" in OS.get_cmdline_user_args():
		# 8 Dec, village B (the painting): across the arena, up the stairs, round the log pile and rack, behind the
		# hut (his outline shows), then over the bridge to the far landing
		# re-routed after the director's playtest: up the stairs, in front of the hut door between the fire and the hut,
		# round the solid rack's right end, behind the hut (outline), over the bridge
		_steps = [[Vector2(1990, 1800), 0, ""], [Vector2(1784, 1424), 0, ""], [Vector2(1500, 1340), 0, ""], [[], 0.6, ""],
			[Vector2(1640, 1330), 0, ""], [Vector2(1716, 1282), 0, ""], [Vector2(1722, 1200), 0, ""], [Vector2(1800, 1120), 0, ""],
			[Vector2(1520, 1045), 0, ""], [Vector2(1370, 1005), 0, ""], [[], 1.0, ""], [Vector2(1722, 1150), 0, ""],
			[Vector2(1900, 1075), 0, ""], [Vector2(2260, 912), 0, ""], [Vector2(2320, 885), 0, ""], [[], 1.0, ""]]
		return
	# [held actions, seconds, tapped action] or [target point, 0, ""] to walk to a point (the boulder tour first)
	_steps = [
		[Vector2(1000, 700), 0, ""], [Vector2(1000, 430), 0, ""], [Vector2(800, 290), 0, ""], [Vector2(1130, 300), 0, ""],
		[Vector2(700, 255), 0, ""], [Vector2(450, 255), 0, ""], [Vector2(300, 470), 0, ""], [Vector2(600, 560), 0, ""],
		[Vector2(880, 700), 0, ""], [[], 0.6, ""],
		[[], 0.6, ""],
		[["move_up"], 1.4, ""],
		[["move_up", "move_right"], 1.0, ""],
		[["move_right"], 0.9, ""],
		[["move_down", "move_right"], 0.9, ""],
		[["move_down"], 0.8, ""],
		[[], 0.5, ""],
		[["move_left", "sprint"], 1.3, ""],
		[["move_left", "move_up"], 0.5, "flash_step"],
		[["move_up"], 0.6, ""],
		[[], 0.4, ""],
		[["move_down"], 0.15, ""],
		[[], 0.3, "attack"], [[], 0.3, "attack"], [[], 0.3, "attack"], [[], 0.3, "attack"], [[], 0.3, "attack"],
		[[], 0.3, "attack"], [[], 0.3, "attack"], [[], 0.3, "attack"], [[], 0.3, "attack"], [[], 2.4, "attack"],
		[["move_right"], 1.2, ""],
		[[], 2.5, ""],
	]


func _physics_process(delta: float) -> void:
	if _step >= _steps.size():
		return
	var s: Array = _steps[_step]
	if s[0] is Vector2:
		var d: Vector2 = s[0] - lofi.global_position
		_hold("move_right", d.x > 12.0); _hold("move_left", d.x < -12.0)
		_hold("move_down", d.y > 12.0); _hold("move_up", d.y < -12.0)
		_step_t += delta
		if (absf(d.x) <= 12.0 and absf(d.y) <= 12.0) or _step_t > 6.0:
			for a in MOVES:
				Input.action_release(a)
			_step += 1
			_step_t = 0.0
		return
	if _step_t == 0.0:
		for a in s[0]:
			Input.action_press(a)
		if s[2] != "":
			Input.action_press(s[2])
	elif s[2] != "" and _step_t > 0.05:
		Input.action_release(s[2])
	_step_t += delta
	if _step_t >= s[1]:
		for a in MOVES + ["sprint", "attack", "flash_step"]:
			Input.action_release(a)
		_step += 1
		_step_t = 0.0


func _hold(action: String, on: bool) -> void:
	if on and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not on and Input.is_action_pressed(action):
		Input.action_release(action)
