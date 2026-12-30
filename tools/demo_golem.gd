extends Node
## Films Lofi's golem at work: he is called, and fights whoever comes.
##   godot --path. --write-movie build/clips/golem.avi --fixed-fps 30 --quit-after 600 --resolution 1920x1080 res://tools/DemoGolem.tscn -- [blows|call] [level=12] [at=x,y]
##   blows: he is there already, two yetis and two wolves come, one after the other. call: the same from Lofi's sword on
##   beam: only the beam, again and again, to all sides (beam=-40: only that way, degrees on the floor)
##   slam: the same with the great slam and its road of spikes (slam=20,160), somebody stands in its way every time
##   life: all of him: Lofi plants his sword, he climbs out and roars, goes along with Lofi, walking and running, beats three who come, gets his strength back when it is quiet, and falls
##         apart in the end. Ends by itself.
##   tell: says twice a second what he is doing and why (also headless)
const NO_PAD := preload("res://tools/no_pad.gd")
const COMING := [[1.2, "yeti", Vector2(760, -60)], [2.6, "wolf", Vector2(700, 260)], [6.5, "yeti", Vector2(820, 180)], [7.5, "wolf", Vector2(-720, 200)], [12.0, "yeti", Vector2(780, -120)], [12.4, "yeti", Vector2(820, 220)]]
const WAYS := [25.0, 90.0, -90.0, 160.0, -35.0]
var _how := "blows"
var _ways: Array = WAYS
var _shot := 0
var _at := Vector2(5650, 1560)
var _t := 0.0
var _sent := 0
var _lofi: Lofi
var _golem: Golem
var _quiet := 0.0                                                # (life: when the fight was over, and when he fell)
var _fell := 0.0
var _tells := false
var _told := 0.0
const WALKS := [[5.0, Vector2(1, 0.25)], [6.6, Vector2(0.2, -1)], [7.6, Vector2(-1, -0.3)], [9.0, Vector2(-0.3, 1)], [9.9, Vector2.ZERO]]      # (life: from when on Lofi runs which way ...
const LATER := [[0.0, Vector2(-1, 0.1)], [1.3, Vector2.ZERO], [2.6, Vector2(0.1, 1)], [3.5, Vector2(1, 0.2)], [4.6, Vector2.ZERO]]      # ... and once the fight is over)


func _ready() -> void:
	NO_PAD.out_of_sight()
	Progress.file = "user://demo_golem.json"
	Progress.reset()
	FirstSteps.live = false
	Shuffle.live = false
	Golem.live = true
	DayNight.hour = 13.0
	DayNight.held = true
	Growth.level = 12
	for a in OS.get_cmdline_user_args():
		if a.begins_with("level="):
			Growth.level = int(a.substr(6))
		elif a.begins_with("at="):
			_at = Vector2(float(a.substr(3).get_slice(",", 0)), float(a.substr(3).get_slice(",", 1)))
		elif a.begins_with("beam=") or a.begins_with("slam="):
			_how = a.left(4)
			_ways = Array(a.substr(5).split(",")).map(func(q: String) -> float: return float(q))
		elif a == "tell":
			_tells = true
		else:
			_how = a
	Progress.owned = {"vine": true, "golem": true}
	var land: Node = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(land)
	_lofi = land.find_child("Lofi", true, false) as Lofi
	_lofi.mouse_enabled = false
	NO_PAD.off.call_deferred()
	_lofi.global_position = _at
	_lofi.invincible = true
	InputDevice.reset()


func _process(delta: float) -> void:
	_t += delta
	if _tells and _t > _told and is_instance_valid(_golem):
		_told = _t + 0.5
		var p: Node2D = _golem.prey if is_instance_valid(_golem.prey) else null
		print("%5.1f %s %s at %s rest %.1f stuck %.1f hp %d/%d calm %.1f | " % [_t, Golem.D.keys()[_golem.doing], _golem._move, _golem.global_position.round(), _golem._rest, _golem._stuck, _golem.hp, _golem.max_hp, _golem.calm],
			"nobody" if p == null else "%s at %s hp %s, %.0f away, seen %s, wanted %s, way %s" % [p.name, p.global_position.round(), p.get("hp"), _golem._to(p).length(), _golem._sees(p), _golem._wanted(p), _golem.detour])
	if _how == "life":
		_life()
		return
	if _t > 0.5 and _golem == null:
		_lofi.max_hp = Growth.lofi_health(_lofi.tuning.max_hp)
		_lofi.hp = _lofi.max_hp
		_lofi._set_aim(Vector2(1.0, 0.3).normalized(), true)
		_golem = Golem.rise(_lofi)
		if _how != "call":
			_golem._again = true
			_golem._come_up()
	if _how in ["beam", "slam"]:
		if is_instance_valid(_golem) and _t > 0.7 + (4.6 if _how == "beam" else 5.4) * _shot and _golem.doing != Golem.D.BLOW:
			_golem._yaw = deg_to_rad(_ways[_shot % _ways.size()])
			_golem.prey = null
			if _how == "slam":
				for k in 3:                                          # (held still, so that they stand there when it comes)
					var e := Encounter.enemy(["wolf", "yeti", "wolf"][k], Growth.level)
					e.position = _golem.global_position + Golem._screen(_golem.front().rotated([-0.30, 0.0, 0.26][k])) * [560.0, 760.0, 900.0][k]
					e.set("target", _lofi)
					_lofi.get_parent().add_child(e)
			_golem._begin("beam" if _how == "beam" else "great_slam", _golem.front() * 400.0)
			_shot += 1
		return
	_beside()
	var from := 0.0 if _how == "blows" else 2.5
	while _sent < COMING.size() and _t > from + float(COMING[_sent][0]):
		var c: Array = COMING[_sent]
		_sent += 1
		var e := Encounter.enemy(c[1], Growth.level)
		e.position = _lofi.global_position + c[2]
		e.set("target", _lofi)
		_lofi.get_parent().add_child(e)


## Lofi keeps beside him, so that both of them stay in the picture.
func _beside() -> void:
	if not is_instance_valid(_golem) or not _golem.up():
		for a in ["move_left", "move_right", "move_up", "move_down"]:
			Input.action_release(a)
		return
	var to := _golem.global_position + Vector2(-250, 70) - _lofi.global_position
	for d: Array in [["move_left", -to.x], ["move_right", to.x], ["move_up", -to.y], ["move_down", to.y]]:
		if float(d[1]) > (90.0 if not Input.is_action_pressed(d[0]) else 25.0):
			Input.action_press(d[0])
		else:
			Input.action_release(d[0])


func _life() -> void:
	if _t < 1.2:
		_lofi.max_hp = Growth.lofi_health(_lofi.tuning.max_hp)
		_lofi.hp = _lofi.max_hp
		_lofi._set_aim(Vector2(1.0, 0.45).normalized(), true)
	if _sent == 0:                                                 # (the land's own wolves would come while he only walks)
		for e in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
	if _shot == 0 and _t > 0.9:
		Input.action_press("golem")
		_shot = 1
	elif _shot == 1 and _t > 1.0:
		Input.action_release("golem")
		_shot = 2
	_golem = Golem.one(get_tree()) if _golem == null else _golem
	if not is_instance_valid(_golem):
		return
	_golem._great = 99.0                                           # (only his blows: the great ones have films of their own)
	if _sent == 0:
		_go(WALKS, _t)
	elif _sent == 1:
		_beside()
	else:
		_go(LATER, _t - _quiet)
	if _sent == 0 and _t > 10.2:
		_sent = 1
		_golem.hp = roundi(_golem.max_hp * 0.5)                       # (as if he had been in a fight before: else nobody would see that he recovers)
		for k in 3:
			var e := Encounter.enemy(["yeti", "wolf", "wolf"][k], Growth.level - 3)
			e.position = Tornado.reach(_golem.get_world_2d().direct_space_state, _golem.global_position, _golem.global_position + [Vector2(700, 60), Vector2(840, -140), Vector2(780, 230)][k], 70.0)
			e.set("target", _lofi)
			_lofi.get_parent().add_child(e)
	elif _sent == 1 and _t > 12.0 and _golem.calm > 0.8:
		_sent = 2
		_quiet = _t
	elif _sent == 2 and (_golem.calm > 8.5 or _t > _quiet + 20.0) and _golem.up() and _golem.doing == Golem.D.STAND:      # (four quiet seconds, and then he has recovered for four)
		_sent = 3
		_fell = _t
		_golem.hp = 1
		_golem.take_hit(10, _golem.global_position + Vector2(80, 0), Vector2.LEFT)
	elif _sent == 3 and _t > _fell + 6.5:
		get_tree().quit()


## Lofi runs as this list says: [from when on, which way].
func _go(list: Array, t: float) -> void:
	var way := Vector2.ZERO
	for w: Array in list:
		if t > float(w[0]):
			way = w[1]
	for d: Array in [["move_left", -way.x], ["move_right", way.x], ["move_up", -way.y], ["move_down", way.y]]:
		if float(d[1]) > 0.1:
			Input.action_press(d[0], float(d[1]))
		else:
			Input.action_release(d[0])
