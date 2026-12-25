extends SceneTree
## A robot that can fall goes from place to place along the trail and fights whoever stands there: how hard is it, and does it get harder?
##   Godot --headless --fixed-fps 60 --path. --script res://tests/soak_trail.gd -- --seed=1 [--skill=0.7] [--level=1] [--grow] [--vines] [--gap=1.15,1.33]
## skill = how often it sees a blow coming in time. Between two places he is well again (he heals on the way); his flasks are only filled at a fire that lies on the way
## and after a fall. --grow = he spends his mork on levels at those fires, as a player would. Whoever is beaten stays beaten when he falls, as in the game.

const ROBOT := preload("res://tests/robot.gd")
const PATIENCE := 100.0                     ## seconds for one place at the most

var village: Room
var story: Story
var lofi: Lofi
var skill := 0.7
var robot: RefCounted


func _arg(n: String, or_: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return or_


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(_arg("seed", "1")))
	skill = float(_arg("skill", "0.7"))
	var grows := "--grow" in OS.get_cmdline_user_args()
	Progress.file = "user://soak_trail_%d.json" % OS.get_process_id()
	Progress.forget()
	FirstSteps.live = false
	village = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	root.add_child(village)
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	robot = ROBOT.new(lofi, skill)
	for i in 12:
		await physics_frame
	story = village.get_node("Story") as Story
	Growth.level = int(_arg("level", "1"))
	if _arg("gap", "") != "":
		Growth.GAP = Vector2(float(_arg("gap", "").get_slice(",", 0)), float(_arg("gap", "").get_slice(",", 1)))
	if "--vines" in OS.get_cmdline_user_args():
		Progress.owned["vine"] = true
	story.grow()
	lofi.hp = lofi.max_hp
	lofi.fill_flasks()
	var falls := 0
	var was := Vector2(5400, 1600)
	var rows := []
	for e: Encounter in story.encounters:
		if e.mix == "":                                      # (the end of the trail: the mammoth has its own robot, tests/probe_boss.gd)
			continue
		var fire := _fire_on_the_way(was, e.global_position)
		if fire != "":
			lofi.fill_flasks()
			while grows and Growth.ready():
				Growth.level_up()
			story.grow()
		var from := _before(e, was)
		var at_level := Growth.level
		var fell := 0
		var began := Engine.get_physics_frames()
		var kinds := e.who.map(func(w: Dictionary) -> String: return w["kind"])
		var in_time := true
		while e.beaten.size() < e.who.size() and in_time:
			lofi.global_position = from
			lofi.velocity = Vector2.ZERO
			lofi.hp = lofi.max_hp
			await physics_frame
			while e.beaten.size() < e.who.size() and lofi.state != Lofi.State.DEAD and in_time:
				robot.mine = e.living                      # (not the sleeping ones of the next place)
				robot.play(e.global_position)
				await physics_frame
				in_time = Engine.get_physics_frames() - began < 60.0 * PATIENCE * (fell + 1)
			robot.let_go()
			if lofi.state == Lofi.State.DEAD:
				fell += 1
				for i in 60 * 14:                          # "You died", and he wakes at his fire
					await physics_frame
					if lofi.state != Lofi.State.DEAD and lofi.hp > 0 and i > 60:
						break
				if fell >= 4:
					break
		var left := float(lofi.hp) / lofi.max_hp
		for i in 200:                                      # the green lights reach him
			await physics_frame
		falls += fell
		rows.append(fell)
		print("%-24s level %2d  %-38s he is level %2d  fell %d  %3d%% health left, %d flasks  %3d s%s%s" % [e.name, e.place_level, ", ".join(kinds), at_level, fell, roundi(left * 100.0), lofi.flasks, roundi((Engine.get_physics_frames() - began) / 60.0), "  (rested at the %s before)" % fire if fire else "", "" if in_time and e.beaten.size() >= e.who.size() else "  NOT DONE"])
		was = e.global_position
	print("FALLS %d on the whole trail | skill %.2f, from level %s to %d, %d mork left | place by place %s" % [falls, skill, _arg("level", "1"), Growth.level, Growth.learned, rows])
	Progress.forget()
	quit()


## A fire that lies between two places, or close to the way: he rests there.
func _fire_on_the_way(a: Vector2, b: Vector2) -> String:
	for id: String in story.fires:
		var f: Vector2 = (story.fires[id] as Node2D).global_position
		if f.x > 5200.0 and (Geometry2D.get_closest_point_to_segment(f, a, b).distance_to(f) < 900.0) and a.distance_to(f) > 60.0:
			return id
	return ""


## Where he comes from: open ground some 700 px before the place, and not among the ones of the next (the tents would wake).
func _before(e: Encounter, was: Vector2) -> Vector2:
	var best := e.global_position + (was - e.global_position).normalized() * 600.0
	var near := INF
	for p in Ways.round_about(e.global_position, 8, 11):
		if Ways.roomy(p) and p.distance_to(was) < near and story.encounters.all(func(o: Encounter) -> bool: return o == e or o.members().all(func(w: Dictionary) -> bool: return p.distance_to(w["at"]) > 800.0)):
			near = p.distance_to(was)
			best = p
	return best
