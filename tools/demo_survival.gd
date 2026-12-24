extends Node
## Clip of survival mode in the fenced training yard (23 Dec): waves of club yetis and dire wolves. A small bot plays
## Lofi: it runs at the nearest enemy, swings when close, and flash steps sideways when one is about to strike.
## "-- 3" starts at wave 3; the bot's Lofi gets his health back at half, so the clip shows more than one wave.
## Run: godot --path <project> --write-movie build/clips/survival.avi --fixed-fps 30 --quit-after 1500 res://tools/DemoSurvival.tscn

const MOVES := ["move_left", "move_right", "move_up", "move_down"]

var surv: Survival
var lofi: Lofi
var _attack_t := 0.0
var _dash_hold := 0
var _dash_dir := Vector2.ZERO


func _ready() -> void:
	surv = load("res://scenes/survival/Survival.tscn").instantiate()
	add_child(surv)
	lofi = surv.lofi
	lofi.mouse_enabled = false
	for a in MOVES + ["attack", "flash_step", "sprint", "aim_left", "aim_right", "aim_up", "aim_down"]:     # a controller lying around must not join in
		if InputMap.has_action(a):
			InputMap.action_erase_events(a)
	for a in OS.get_cmdline_user_args():
		surv.wave = maxi(int(a) - 1, 0)


func _physics_process(delta: float) -> void:
	if lofi == null or surv.over:
		_steer(Vector2.ZERO)
		_release("attack")
		return
	_attack_t -= delta
	_release("flash_step")
	if _dash_hold > 0:                              # finishing a dash: keep the direction held a moment
		_dash_hold -= 1
		_steer(_dash_dir)
		return
	if lofi.hp < lofi.max_hp * 0.5:
		lofi.heal(100)
	var nearest: Node2D = null
	var best := INF
	var threat: Node2D = null
	for n in get_tree().get_nodes_in_group("enemies"):
		var w := n as Node2D
		if w == null or w.look.modulate.a < 1.0:
			continue
		var d := _floor(w.global_position - lofi.global_position).length()
		if d < best:
			best = d
			nearest = w
		if w is DireWolf and w.state == DireWolf.S.WINDUP and w._t > 0.25 and d < 420.0:
			threat = w
		elif w is YetiMob and w.state in [YetiMob.S.SWING, YetiMob.S.SMASH] and w._clip > w._strike().x - 0.25 and w._clip < w._strike().x and d < 420.0:
			threat = w
	if threat and lofi.state != Lofi.State.ATTACK and lofi._can_flash_step():
		var to := (threat.global_position - lofi.global_position).normalized()
		_dash_dir = Vector2(-to.y, to.x) * (1.0 if randf() < 0.5 else -1.0)
		Input.action_press("flash_step")
		_dash_hold = 6
		_steer(_dash_dir)
		return
	if nearest == null:
		_steer(Vector2.ZERO)
		_release("attack")
		return
	var to_w := nearest.global_position - lofi.global_position
	if best > 150.0:
		_steer(to_w.normalized())
		_release("attack")
	else:
		_steer(to_w.normalized() * 0.3)
		if _attack_t <= 0.0:
			Input.action_press("attack")
			_attack_t = 0.28
		else:
			_release("attack")


func _release(action: String) -> void:
	if Input.is_action_pressed(action):
		Input.action_release(action)


func _steer(v: Vector2) -> void:
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for j in 4:
		if parts[j] > 0.05:
			Input.action_press(MOVES[j], parts[j])
		elif Input.is_action_pressed(MOVES[j]):
			Input.action_release(MOVES[j])


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / 0.5)
