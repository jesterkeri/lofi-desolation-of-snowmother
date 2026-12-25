extends SceneTree
## Does Lofi find the one the player means (scripts/player/soft_target.gd)? A player with ordinary thumbs: they pick one enemy, push the stick roughly at it, let go of it now
## and then, and strike as soon as it is near; when it has fallen, or after a while, they go for another one. Counted is how often a strike reaches the one they mean.
##   Godot --headless --fixed-fps 60 --path. --script res://tests/probe_target.gd -- [--who=wolf,wolf,yeti] [--wobble=25] [--loose=0.35] [--seconds=120] [--seed=1] [--off] [--aims]
## wobble = degrees the thumb is off (half of the time less than two thirds of it), loose = share of the time without the stick, --off = as it was before there was a target,
## --aims = the right stick points at the one they mean, while the left one runs about, --set=target_keep:0.3,target_facing:0.6 = with other numbers (PlayerTuning),
## --from=360 = they strike from so far away already (floor px).

const MOVES := ["move_left", "move_right", "move_up", "move_down"]
const AIMS := ["aim_left", "aim_right", "aim_up", "aim_down"]

var lofi: Lofi
var world: Node2D
var means: Variant = null                      ## the enemy the player has in mind
var _until := 0
var _off := 0.0
var _push := true
var _thumb := 0
var _tap := 0


func _arg(n: String, or_: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return or_


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(_arg("seed", "1")))
	var kinds := _arg("who", "wolf,wolf,yeti").split(",")
	var wobble := float(_arg("wobble", "25"))
	var loose := float(_arg("loose", "0.35"))
	var aims := "--aims" in OS.get_cmdline_user_args()
	var secs := float(_arg("seconds", "120"))
	world = Node2D.new()
	root.add_child(world)
	lofi = load("res://scenes/player/Lofi.tscn").instantiate()
	world.add_child(lofi)
	lofi.mouse_enabled = false
	lofi.tuning = lofi.tuning.duplicate()
	lofi.tuning.hitstop_time = 0.0                 # (it waits real time)
	if "--off" in OS.get_cmdline_user_args():
		lofi.tuning.target_range = 0.0
	for pair in _arg("set", "").split(",", false):
		lofi.tuning.set(pair.get_slice(":", 0), float(pair.get_slice(":", 1)))
	for i in 5:
		await physics_frame
	var foes: Array[Node2D] = []
	var beaten := [0]
	var strikes := {"all": 0, "any": 0, "meant": 0, "near": 0}
	var now := {"meant": null, "any": false, "hit": false, "open": false, "near": false}
	var close := func() -> void:                   # the strike before this one is over: what did it reach?
		if now["open"]:
			strikes["all"] += 1
			strikes["any"] += int(now["any"])
			strikes["near"] += int(now["near"])
			strikes["meant"] += int(now["hit"] and now["near"])
		now["open"] = false
	lofi.attacked.connect(func() -> void:
		close.call()
		now["open"] = is_instance_valid(means)
		now["meant"] = means
		now["any"] = false
		now["hit"] = false
		now["near"] = is_instance_valid(means) and _far(means) < maxf(330.0, float(_arg("from", "0"))))
	lofi.hit_landed.connect(func(e: Node) -> void:
		now["any"] = true
		now["hit"] = now["hit"] or is_same(e, now["meant"]))
	var agree := [0, 0]
	var changes := 0
	var back := 0
	var was: Variant = null
	var before: Variant = null
	var since := 0
	for i in int(secs * 60.0):
		for k in kinds.size():
			if foes.size() <= k or not is_instance_valid(foes[k]) or int(foes[k].get("hp")) <= 0:
				if foes.size() > k and is_instance_valid(foes[k]):
					beaten[0] += 1
				var e: Node2D = DireWolf.new() if kinds[k] == "wolf" else YetiMob.make(kinds[k])
				var a := randf() * TAU
				e.position = lofi.global_position + Vector2(cos(a), sin(a) * 0.5) * 560.0
				e.set("target", lofi)
				world.add_child(e)
				if foes.size() > k:
					foes[k] = e
				else:
					foes.append(e)
		lofi.hp = lofi.max_hp
		_choose(foes, i)
		_thumbs(i, wobble, loose, aims)
		await physics_frame
		var foe := lofi.meant.foe()
		if is_instance_valid(means) and _far(means) < 330.0 and lofi.tuning.target_range > 0.0:
			agree[0] += 1
			agree[1] += int(is_same(foe, means))
		if not is_same(foe, was) and foe != null:
			changes += 1
			if is_same(foe, before) and i - since < 30:
				back += 1                                # there and back again within half a second: that is flicker
			before = was
			since = i
			was = foe
	close.call()
	print("%s | %d strikes, %d%% hit somebody | %d with the meant one near: %d%% hit that one | %d beaten | marked was the meant one %s | the mark changed %.2f times a second, %d there and back" % [
		"OFF" if lofi.tuning.target_range <= 0.0 else "ON ", strikes["all"], roundi(100.0 * strikes["any"] / maxi(strikes["all"], 1)), strikes["near"], roundi(100.0 * strikes["meant"] / maxi(strikes["near"], 1)),
		beaten[0], "%d%% of the time" % roundi(100.0 * agree[1] / maxi(agree[0], 1)) if agree[0] > 0 else "-", changes / secs, back])
	quit()


func _far(e: Node2D) -> float:
	var d := lofi._nearest_of(e) - lofi.global_position
	return Vector2(d.x, d.y / Lofi.ISO_Y).length()


## The nearest one, usually; for some seconds, or until it falls.
func _choose(foes: Array[Node2D], i: int) -> void:
	if is_instance_valid(means) and int(means.get("hp")) > 0 and i < _until and _far(means) < 700.0:
		return
	var on := foes.filter(func(e: Node2D) -> bool: return is_instance_valid(e) and int(e.get("hp")) > 0)
	on.sort_custom(func(a: Node2D, b: Node2D) -> bool: return _far(a) < _far(b))
	means = on[0] if randf() < 0.7 or on.size() < 2 else on[1]
	_until = i + randi_range(90, 260)


func _thumbs(i: int, wobble: float, loose: float, aims: bool) -> void:
	if i >= _thumb:
		_thumb = i + randi_range(9, 24)
		_off = deg_to_rad(randfn(0.0, wobble))
		_push = randf() >= loose
	var to := (means as Node2D).global_position - lofi.global_position
	var way := to.normalized().rotated(_off)
	if aims:
		_stick(AIMS, way)
		_stick(MOVES, Vector2.from_angle(i / 60.0) if _push else Vector2.ZERO)
	else:
		_stick(MOVES, way if _push or _far(means) > 330.0 else Vector2.ZERO)
	if Input.is_action_pressed("attack") and i >= _tap - 9:
		Input.action_release("attack")
	if i >= _tap and _far(means) < float(_arg("from", "320")):
		Input.action_press("attack")
		_tap = i + randi_range(11, 17)


func _stick(names: Array, v: Vector2) -> void:
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for j in 4:
		if parts[j] > 0.02:
			Input.action_press(names[j], parts[j])
		elif Input.is_action_pressed(names[j]):
			Input.action_release(names[j])
