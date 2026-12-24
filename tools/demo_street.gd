extends Node
## Lofi walks from the village square into the new village street for a recorded clip (20 Dec): across the square's
## lower snow (21 Dec: from below the stairs, so the camera's slide toward the street shows), low along the snowed-over
## ledge through the spot where he used to snag, over the footbridge, past his hut and the longhouse, to the rune stone.
## Run: godot --path <project> --write-movie build/clips/street.avi --fixed-fps 30 --quit-after 480 res://tools/DemoStreet.tscn

const ROUTE := [Vector2(2100, 1800), Vector2(2450, 1930), Vector2(2703, 1982), Vector2(2900, 1975), Vector2(3085, 1925),
	Vector2(3340, 1873), Vector2(3420, 1862), Vector2(3600, 1880), Vector2(3900, 1700), Vector2(4150, 1760), Vector2(4120, 2000)]
const MOVES := ["move_left", "move_right", "move_up", "move_down"]
var lofi: Lofi
var _i := 0
var _wait := 1.0


func _ready() -> void:
	var village: Node = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false                    # ignore the desktop cursor
	lofi.global_position = Vector2(1760, 1780)


func _physics_process(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		return
	for a in MOVES:
		Input.action_release(a)
	if _i >= ROUTE.size():
		return
	var to: Vector2 = ROUTE[_i] - lofi.global_position
	if to.length() < 28.0:
		_i += 1
		return
	var d := to.normalized()
	if d.x > 0.05: Input.action_press("move_right", d.x)
	if d.x < -0.05: Input.action_press("move_left", -d.x)
	if d.y > 0.05: Input.action_press("move_down", d.y)
	if d.y < -0.05: Input.action_press("move_up", -d.y)
