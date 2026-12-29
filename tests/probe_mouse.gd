extends SceneTree
## The real Lofi in survival's canyon and the mouse: a spot on the far side of every thing, once clicked and once with the button held (then the cursor keeps
## its place on the screen, so the spot runs along with him). Does he get past it?
##   godot --headless --fixed-fps 60 --path. -s tests/probe_mouse.gd -- [--part=1/4] [--land=<arena.json of another version>] [--only=log] [--tell]
const THINGS := {
	"log": [Vector2(22780, -5413), Vector2(110, 40)], "tusk_12": [Vector2(21900, -5110), Vector2(110, 45)], "hide": [Vector2(23636, -5305), Vector2(175, 14)],
	"fire": [Vector2(23850, -3935), Vector2(118, 58)], "ribs_01": [Vector2(22260, -5370), Vector2(220, 80)], "ribs_02": [Vector2(24350, -4640), Vector2(140, 110)],
	"tusk_21": [Vector2(24290, -4380), Vector2(110, 45)]}
const WAYS := 24


func _arg(n: String, or_: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return or_


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	Progress.file = "user://probe_mouse_%d.json" % OS.get_process_id()
	Progress.forget()
	var surv: Survival = load("res://scenes/survival/Survival.tscn").instantiate()
	root.add_child(surv)
	surv.set_physics_process(false)
	var lofi := surv.lofi
	lofi.max_hp = 100000
	lofi.hp = 100000
	await create_timer(1.0).timeout
	lofi.resting = false
	if _arg("land", "") != "":
		surv.world.get_node("ArenaWalls").free()
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_arg("land", "")))
		var stones: Array[PackedVector2Array] = []
		for h: Array in d["holes"]:
			stones.append(BossGate._points(h))
		surv.walls = BossGate._points(d["walk"])
		surv.world.add_child(BossGate.solid(surv.walls, stones))
	await physics_frame
	var spots := Ground.reach(lofi.get_world_2d().direct_space_state, surv.start, 9.0, 16.0, 400000)
	var part := _arg("part", "1/1")
	var n := 0
	var sum := {}
	for thing: String in THINGS:
		if _arg("only", thing) != thing:
			continue
		var c: Vector2 = THINGS[thing][0]
		var r: Vector2 = THINGS[thing][1] + Vector2(110, 100)
		for k in WAYS:
			var out := Vector2.from_angle(TAU * k / WAYS) * r
			var from := c + out
			var goal := c - out
			if not spots.has(from.snapped(Vector2(16, 16))) or not spots.has(goal.snapped(Vector2(16, 16))):
				continue
			for held in [false, true]:
				n += 1
				if n % int(part.get_slice("/", 1)) != int(part.get_slice("/", 0)) - 1:
					continue
				var got: Array = await _go(lofi, from.snapped(Vector2(16, 16)), goal.snapped(Vector2(16, 16)), held)
				var key := "%s %s" % [thing, "held" if held else "clicked"]
				var s: Array = sum.get_or_add(key, [0, 0, 0, 0.0, 0])
				s[0] += 1
				s[1] += int(got[0])
				s[2] += int(got[1])
				s[3] = maxf(s[3], got[2])
				s[4] = maxi(s[4], got[3])
				if "--tell" in OS.get_cmdline_user_args() and not got[0]:
					print("  %s from %s to %s: ends at %s, turned %d" % [key, from.round(), goal.round(), lofi.global_position.round(), got[3]])
	for key: String in sum:
		print("%-16s tries %2d  past it %2d  stands for good %2d  longest %.1f s  most sharp turns %d" % ([key] + sum[key]))
	Progress.forget()
	quit()


## [he got past it, he stands still at the end, seconds, sharp turns on the way]
func _go(lofi: Lofi, from: Vector2, goal: Vector2, held: bool) -> Array:
	Input.action_release("move_mouse")
	lofi.global_position = from
	lofi.velocity = Vector2.ZERO
	lofi._goal = Vector2.INF
	lofi.fake_cursor = Vector2.INF
	for i in 20:
		await physics_frame
	var off := goal - from
	lofi.fake_cursor = goal
	lofi.mouse_enabled = true
	Input.action_press("move_mouse")
	await physics_frame
	await physics_frame
	if not held:
		Input.action_release("move_mouse")
	var still := 0
	var turns := 0
	var dir := Vector2.ZERO
	for i in 300:
		if held:
			lofi.fake_cursor = lofi.global_position + off
		var was := lofi.global_position
		await physics_frame
		var d := lofi.global_position - was
		still = still + 1 if d.length() < 0.4 else 0
		if d.length() > 2.0:
			if dir != Vector2.ZERO and absf(dir.angle_to(d)) > 1.0:
				turns += 1
			dir = d.normalized()
		var past := lofi.global_position.distance_to(goal) < 60.0 if not held else (lofi.global_position - from).dot(off.normalized()) > off.length()
		if past:
			Input.action_release("move_mouse")
			return [true, false, i / 60.0, turns]
		if still > 60:
			Input.action_release("move_mouse")
			return [false, true, i / 60.0, turns]
	Input.action_release("move_mouse")
	return [false, false, 5.0, turns]
