extends Node
## Clip of a bout in the training yard (23 Dec): the yeti hunter with his spear, or with spear and shield. A small bot plays Lofi:
## it reads the blow, rolls or steps aside at the last moment, and answers while he recovers.
## Run: godot --path <project> --write-movie build/clips/spar.avi --fixed-fps 30 --quit-after 1000 res://tools/DemoSpar.tscn -- <1|2> [seed]

const MOVES := ["move_left", "move_right", "move_up", "move_down"]

var lofi: Lofi
var him: SparPartner
var _roll := 0
var _dir := Vector2.ZERO
var _attack_t := 0.0
var _dodged := false
var _greedy := 0.0
var _file := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	seed(int(args[1]) if args.size() > 1 else 7)
	_file = Progress.file
	Progress.file = "user://demo_spar.json"
	Progress.reset()
	Progress.sparred = int(args[0]) - 1 if not args.is_empty() else 0
	SparPartner.live = true
	FirstSteps.live = false                               # no lessons over the picture, and daylight
	DayNight.hour = 12.0
	DayNight.held = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	await get_tree().process_frame
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	var trainer := village.find_child("Trainer", true, false) as Villager
	lofi.global_position = trainer.global_position + Vector2(-330, 90)
	for c in village.find_children("*", "Camera2D", true, false):
		(c as Camera2D).reset_smoothing()
	await get_tree().create_timer(0.6).timeout
	him = SparPartner.begin(trainer)
	if him:
		him.pause = Vector2(0.5, 0.9)


func _physics_process(delta: float) -> void:
	for a in ["attack", "roll", "flash_step"]:
		if InputMap.has_action(a) and Input.is_action_pressed(a):
			Input.action_release(a)
	if lofi == null or not is_instance_valid(him):
		_steer(Vector2.ZERO)
		return
	_attack_t -= delta
	_greedy -= delta
	if _roll > 0:
		_roll -= 1
		_steer(_dir)
		return
	var to := SparPartner._floor(him.global_position - lofi.global_position)
	var far := to.length()
	match him.state:
		SparPartner.S.STRIKE:
			var left := him._first() - him._clip                       # until his point comes
			var kind: String = SparPartner.BLOWS[him._move]["kind"]
			if not _dodged and kind != "" and left < 0.07 and left > -0.05:
				_dodged = true
				var side := to.orthogonal().normalized() * (1.0 if randf() < 0.5 else -1.0)
				_dir = SparPartner._screen(side * 0.9 + to.normalized() * (0.25 if kind == "line" else -0.6)).normalized()
				Input.action_press("roll")
				_roll = 9
				_steer(_dir)
				return
			if _clear():
				_go_at(to, far)
			else:
				_steer(Vector2.ZERO)
		SparPartner.S.OPEN, SparPartner.S.FLINCH:
			_go_at(to, far)
		SparPartner.S.BLOCK:
			_go_at(to, far)
		SparPartner.S.STALK:
			_dodged = false
			if him.shielded() or _greedy > 0.0:
				_go_at(to, far)
			elif far > 320.0:
				_steer(SparPartner._screen(to).normalized() * 0.8)
			else:
				_steer(Vector2.ZERO)
				lofi.face_toward(him.global_position - lofi.global_position)
				if randf() < 0.012:
					_greedy = 0.9
		_:
			_dodged = false
			_steer(Vector2.ZERO)


## His blow is over and on its way back.
func _clear() -> bool:
	var s := him._strikes()
	return not s.is_empty() and him._clip > float(s[-1][1]) + 0.04


func _go_at(to: Vector2, far: float) -> void:
	_steer(SparPartner._screen(to).normalized() * (1.0 if far > 135.0 else 0.35))
	if far < 215.0 and _attack_t <= 0.0:
		Input.action_press("attack")
		_attack_t = 0.25


func _steer(v: Vector2) -> void:
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for j in 4:
		if parts[j] > 0.05:
			Input.action_press(MOVES[j], parts[j])
		elif Input.is_action_pressed(MOVES[j]):
			Input.action_release(MOVES[j])


func _exit_tree() -> void:
	Progress.file = _file
