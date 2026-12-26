class_name Room
extends Node2D
## A playable top-down room. Sets the player's camera limits to the room's edges.

@export var room_width := 2400
@export var room_height := 1500
@export var margin := 120   ## How far past the walls the camera may show (cliff tops and edges).


func _ready() -> void:
	var player := find_child("Lofi", true, false)
	if player == null or room_width <= 0:
		return  # room_width 0 = no camera limits
	var cam: Camera2D = player.get_node("Camera2D")
	cam.limit_left = -margin
	cam.limit_right = room_width + margin
	cam.limit_top = -margin - 180
	cam.limit_bottom = room_height + margin
	cam.reset_smoothing()
