extends Node
## Clip of Ullr's yetis hunting Lofi (24 Dec) in the training yard. A small bot plays Lofi: he turns to whoever winds up, flash steps out of the blow and hits back
## while the yeti stands open; against a shield he goes in and hits it until it bursts.
## Run: godot --path <project> --position 7000,4000 --write-movie build/clips/yetis.avi --fixed-fps 60 --quit-after 1200 res://tools/DemoYetis.tscn -- yeti yeti yeti
##   kinds: yeti (the club), shield, dagger. seed=3: another fight. hp=8: how much each can take.
const MOVES := ["move_left", "move_right", "move_up", "move_down"]
var lofi: Lofi
var home := Vector2.ZERO
var _dash := 0
var _dir := Vector2.ZERO
var _attack_t := 0.0
var _away := 0.0


func _ready() -> void:
	var kinds: Array[String] = []
	var luck := 7
	var hp := 14
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seed="):
			luck = int(a.substr(5))
		elif a.begins_with("hp="):
			hp = int(a.substr(3))
		else:
			kinds.append(a)
	if kinds.is_empty():
		kinds = ["yeti", "yeti", "yeti"]
	seed(luck)
	Progress.file = "user://demo_yetis_%s.json" % "_".join(kinds)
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
	home = (village.find_child("Trainer", true, false) as Node2D).global_position + Vector2(-330, 190)
	lofi.global_position = home
	for c in village.find_children("*", "Camera2D", true, false):
		(c as Camera2D).reset_smoothing()
	await get_tree().create_timer(0.4).timeout
	for k in kinds.size():
		var y := YetiMob.make(kinds[k])
		if kinds[k] != "shield":
			y.max_hp = hp
		y.target = lofi
		y.position = home + Vector2(400 + 50 * k, -70 + 70 * k)
		lofi.get_parent().add_child(y)


func _physics_process(delta: float) -> void:
	if lofi == null or home == Vector2.ZERO:
		return
	lofi.hp = maxi(lofi.hp, 30)
	_attack_t -= delta
	_away -= delta
	for a in ["flash_step", "attack"]:
		if Input.is_action_pressed(a):
			Input.action_release(a)
	if _dash > 0:
		_dash -= 1
		_steer(_dir)
		return
	var open: YetiMob = null
	for n in get_tree().get_nodes_in_group("enemies"):
		var y := n as YetiMob
		if y == null:
			continue
		var off := YetiMob._floor(y.global_position - lofi.global_position)
		var winding := y.state in [YetiMob.S.SWING, YetiMob.S.SMASH]
		var st := y._strike() if winding else Vector2.ZERO
		var portal: bool = y.get("_out") == true and float(y.get("_gone")) > 1.12                 # it flares up: he is about to come out
		if (portal or winding and y._clip > st.x - 0.13 and y._clip < st.x) and off.length() < 420.0 and lofi._can_flash_step():
			var side := Vector2(-off.y, off.x).normalized()
			if side.dot(YetiMob._floor(home - lofi.global_position)) < 0.0:
				side = -side
			_dir = Vector2(side.x, side.y * 0.5).normalized()
			Input.action_press("flash_step")
			_dash = 7
			_away = 0.12
			_steer(_dir)
			return
		if y.get("_gone") != null and float(y.get("_gone")) >= 0.0:
			continue
		var ripe := (winding and y._clip > st.y) or y.state == YetiMob.S.STAGGER or (y.guards() and not winding and off.length() < 260.0)
		if ripe and off.length() < 330.0 and (open == null or off.length() < YetiMob._floor(open.global_position - lofi.global_position).length()):
			open = y
	if open and _away <= 0.0:
		var to := open.global_position - lofi.global_position
		_steer(to.normalized() * (1.0 if YetiMob._floor(to).length() > 130.0 else 0.35))
		if _attack_t <= 0.0 and YetiMob._floor(to).length() < 200.0:
			Input.action_press("attack")
			_attack_t = 0.25
	else:
		_steer(Vector2.ZERO)


func _steer(v: Vector2) -> void:
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for j in 4:
		if parts[j] > 0.05:
			Input.action_press(MOVES[j], parts[j])
		elif Input.is_action_pressed(MOVES[j]):
			Input.action_release(MOVES[j])
