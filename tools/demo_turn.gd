extends Node
## Clip of the turning: Lofi runs a wide circle, a figure of zigzags and a square, then two wolves circle him. Run: godot --path <project> --write-movie
## build/clips/turn.avi --fixed-fps 30 --quit-after 720 res://tools/DemoTurn.tscn

const KEYS := ["move_left", "move_right", "move_up", "move_down"]
var lofi: Lofi
var _t := 0.0
var _wolves := false


func _ready() -> void:
	seed(3)
	var room: Node = load("res://scenes/levels/TestRoom.tscn").instantiate()
	add_child(room)
	lofi = room.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false


func _steer(dir: Vector2) -> void:
	for k in KEYS:
		Input.action_release(k)
	if dir.x > 0.0: Input.action_press("move_right", dir.x)
	if dir.x < 0.0: Input.action_press("move_left", -dir.x)
	if dir.y > 0.0: Input.action_press("move_down", dir.y)
	if dir.y < 0.0: Input.action_press("move_up", -dir.y)


func _physics_process(delta: float) -> void:
	_t += delta
	if _t < 1.0:
		return
	if _t < 6.0:                                    # a stick going round slowly: one full circle in 2.5 s
		_steer(Vector2.from_angle((_t - 1.0) * TAU / 2.5))
	elif _t < 10.0:                                 # keys: a square, sharp corners
		_steer([Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP][int((_t - 6.0) / 0.5) % 4])
	elif _t < 12.0:                                 # keys: diagonals
		_steer([Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)][int((_t - 10.0) / 0.5) % 4])
	else:
		_steer(Vector2.ZERO)
		if not _wolves:
			_wolves = true
			lofi.invincible = true
			for k in 3:
				var w := DireWolf.new()
				w.coat = k - 1
				w.target = lofi
				w.position = lofi.global_position + Vector2(560 + 90 * k, -60 + 90 * k)
				lofi.get_parent().add_child(w)
