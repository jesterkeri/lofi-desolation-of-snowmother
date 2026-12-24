extends Node
## Plays the talk box by itself for a recorded clip: Lofi runs up to the straw dummy, the "E Talk" prompt shows,
## E opens the box, the lines type out and move on, the box closes.
## Run: godot --path <project> --write-movie build/clips/talk.avi --fixed-fps 30 --quit-after 270 res://tools/DemoTalk.tscn

var room: Node
var lofi: Node2D
var _t := 0.0
var _done := {}
# [time in seconds, action, hold seconds]
const SCRIPT := [[0.3, "move_right", 0.32], [1.4, "interact", 0.05], [4.2, "interact", 0.05], [6.9, "interact", 0.05]]


func _ready() -> void:
	room = load("res://scenes/levels/TestRoom.tscn").instantiate()
	add_child(room)
	lofi = room.find_child("Lofi", true, false)
	lofi.mouse_enabled = false  # the desktop cursor over the recording window must not steer him
	var talk: Node2D = room.find_child("TalkSpot", true, false)
	lofi.global_position = talk.global_position + Vector2(-200, 24)


func _physics_process(delta: float) -> void:
	_t += delta
	for i in SCRIPT.size():
		var s: Array = SCRIPT[i]
		if _t >= s[0] and not _done.has(i):
			_done[i] = true
			Input.action_press(s[1])
			get_tree().create_timer(s[2]).timeout.connect(func(): Input.action_release(s[1]))
