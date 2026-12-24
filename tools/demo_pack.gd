extends Node
## Clip of a wolf pack hunting Lofi (22 Dec): they come in as a file, close the ring and strike in tandem. A small bot plays
## Lofi: it stands and turns while they circle, flash steps when one leaps, and hits back at the wolf that just missed.
## Run: godot --path <project> --write-movie build/clips/pack.avi --fixed-fps 30 --quit-after 900 res://tools/DemoPack.tscn

const MOVES := ["move_left", "move_right", "move_up", "move_down"]

var lofi: Lofi
var world: Node2D
var _dash := 0
var _dir := Vector2.ZERO
var _attack_t := 0.0
var _done := {}


func _ready() -> void:
	seed(5)
	DireWolf.drawn = ResourceLoader.exists("res://art/characters/dire_wolf/coats.png")
	var room: Node = load("res://scenes/levels/TestRoom.tscn").instantiate()
	add_child(room)
	lofi = room.find_child("Lofi", true, false) as Lofi
	world = lofi.get_parent() as Node2D
	lofi.mouse_enabled = false
	await get_tree().create_timer(0.8).timeout
	for k in 4:
		var w := DireWolf.new()
		w.coat = [-1, 0, 1, 1][k]
		w.max_hp = 7
		w.target = lofi
		w.position = lofi.global_position + Vector2(620 + 50 * k, -40 + 45 * k)
		world.add_child(w)


func _physics_process(delta: float) -> void:
	if lofi == null:
		return
	_attack_t -= delta
	if Input.is_action_pressed("flash_step"):
		Input.action_release("flash_step")
	if Input.is_action_pressed("attack"):
		Input.action_release("attack")
	if _dash > 0:
		_dash -= 1
		_steer(_dir)
		return
	var open: DireWolf = null
	for n in get_tree().get_nodes_in_group("enemies"):
		var w := n as DireWolf
		if w == null:
			continue
		var off := WolfPack._floor(w.global_position - lofi.global_position)
		if w.state == DireWolf.S.LUNGE and off.length() < 330.0 and lofi._can_flash_step() and lofi.state != Lofi.State.ATTACK:
			var side := Vector2(-w._lunge_dir.y, w._lunge_dir.x)
			if side.dot(-WolfPack._floor(lofi.global_position - WolfPack.of(lofi)._centre)) < 0.0:
				side = -side
			_dir = Vector2(side.x, side.y * 0.5).normalized()
			Input.action_press("flash_step")
			_dash = 6
			_steer(_dir)
			return
		if (w.state == DireWolf.S.RECOVER or w.state == DireWolf.S.STAGGER) and off.length() < 230.0 and (open == null or off.length() < WolfPack._floor(open.global_position - lofi.global_position).length()):
			open = w
	if open:
		var to := open.global_position - lofi.global_position
		_steer(to.normalized() * (1.0 if WolfPack._floor(to).length() > 120.0 else 0.35))
		if _attack_t <= 0.0:
			Input.action_press("attack")
			_attack_t = 0.27
	else:
		_steer(Vector2.ZERO)


func _steer(v: Vector2) -> void:
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for j in 4:
		if parts[j] > 0.05:
			Input.action_press(MOVES[j], parts[j])
		elif Input.is_action_pressed(MOVES[j]):
			Input.action_release(MOVES[j])
