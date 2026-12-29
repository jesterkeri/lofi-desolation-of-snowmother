extends SceneTree
## Where does Lofi get stuck? His real body is put on a grid over the whole floor and pushed into sixteen directions for a second and a half each.
##   godot --headless --fixed-fps 60 --path. -s tests/probe_stuck.gd -- [--land=res://data/levels/arena.json] [--grid=32] [--part=1/4] [--out=res://build/stuck.json]
##   ... -- --scene=res://scenes/levels/VillageSquare.tscn --from=x,y [--box=x,y,w,h] a whole level, from this spot on
## stands he pushes and stands still, although there is ground again behind the thing (within BEHIND px): it is no wall of the world
## trapped no direction gets him further than AWAY px from where he is
## For every place where he stands: where, which way he pushed, how thick the thing is.

const STEPS := 90
const STILL := 24                       ## frames at the end without a move
const BEHIND := 420.0
const AWAY := 60.0
const RUN := 470.0
const UP := 0.6

static var slide := 15.0                 ## degrees off head-on at which a body still stands still (the engine's own value; --slide=6 to try another)

var _grid := 32.0
var _part := [1, 1]
var _out := ""


func _arg(n: String, or_: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return or_


func _initialize() -> void:
	_run.call_deferred()


## Lofi's own body, without the rest of him.
static func body_like_his() -> CharacterBody2D:
	var b := CharacterBody2D.new()
	b.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	b.collision_layer = 0
	b.collision_mask = 1
	b.wall_min_slide_angle = deg_to_rad(slide)
	var s := CollisionShape2D.new()
	var c := CapsuleShape2D.new()
	c.radius = 8.0
	s.shape = c
	s.position = Vector2(0, -4)
	s.rotation = PI / 2.0
	b.add_child(s)
	return b


static func way(k: int, of := 16) -> Vector2:
	var a := TAU * k / of
	return Vector2(cos(a), sin(a) * UP) * RUN


func _run() -> void:
	_grid = float(_arg("grid", "32"))
	var p := _arg("part", "1/1")
	_part = [int(p.get_slice("/", 0)), int(p.get_slice("/", 1))]
	_out = _arg("out", "res://build/stuck.json")
	slide = float(_arg("slide", "15"))
	var world := Node2D.new()
	root.add_child(world)
	var from := Vector2.INF
	if _arg("scene", "") != "":
		var room: Node = load(_arg("scene", "")).instantiate()
		world.add_child(room)
		var f := _arg("from", "0,0")
		from = Vector2(float(f.get_slice(",", 0)), float(f.get_slice(",", 1)))
	else:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_arg("land", "res://data/levels/arena.json")))
		var stones: Array[PackedVector2Array] = []
		for h: Array in d["holes"]:
			stones.append(BossGate._points(h))
		world.add_child(BossGate.solid(BossGate._points(d["walk"]), stones))
		from = Vector2(22720, -4960)
	for i in 6:
		await physics_frame
	for e in get_nodes_in_group("player"):
		e.set_physics_process(false)
		(e as Node2D).global_position = Vector2(-99999, -99999)
	var body := body_like_his()
	world.add_child(body)
	await physics_frame
	var space := body.get_world_2d().direct_space_state
	var spots := Ground.reach(space, from, 9.0, _grid, 400000)
	var box := Rect2()
	if _arg("box", "") != "":
		var b := _arg("box", "").split(",")
		box = Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3]))
	print("%d spots, %.0f px apart" % [spots.size(), _grid])
	var found := []
	var trapped := []
	var n := 0
	var tried := 0
	for at: Vector2 in spots:
		n += 1
		if n % _part[1] != _part[0] - 1:
			continue
		if box.has_area() and not box.has_point(at):
			continue
		var furthest := 0.0
		for k in 16:
			var v := way(k)
			tried += 1
			body.global_position = at
			var still := 0
			for i in STEPS:
				body.velocity = v
				var was := body.global_position
				Ground.step(body)
				still = still + 1 if body.global_position.distance_to(was) < 0.3 else 0
				if still >= STILL:
					break
			furthest = maxf(furthest, body.global_position.distance_to(at))
			if still >= STILL:
				var thick := _behind(space, body.global_position + Ground.FEET, v.normalized(), spots)
				found.append([roundi(at.x), roundi(at.y), k, roundi(body.global_position.x), roundi(body.global_position.y), roundi(thick)])
		if furthest < AWAY:
			trapped.append([roundi(at.x), roundi(at.y)])
		if n % 400 == 0:
			await physics_frame
	var small := found.filter(func(f: Array) -> bool: return int(f[5]) >= 0)
	print("%d pushes, he stands still after %d of them, %d at something small; trapped at %d spots" % [tried, found.size(), small.size(), trapped.size()])
	FileAccess.open(_out, FileAccess.WRITE).store_string(JSON.stringify({"spots": spots.size(), "tried": tried, "found": found, "trapped": trapped}))
	quit()


## How far it is through the thing in front of him to ground he can walk on, -1 = there is none: a wall of the world.
func _behind(space: PhysicsDirectSpaceState2D, at: Vector2, dir: Vector2, spots: Dictionary) -> float:
	var q := PhysicsShapeQueryParameters2D.new()
	var c := CircleShape2D.new()
	c.radius = 9.0
	q.shape = c
	q.collision_mask = 1
	var far := 24.0
	while far < BEHIND:
		var p := at + dir * far
		q.transform = Transform2D(0.0, p)
		var by := Ground.nearest(spots, p, _grid)
		if space.intersect_shape(q, 1).is_empty() and spots.has(by) and by.distance_to(p) < _grid * 1.5 and space.intersect_ray(PhysicsRayQueryParameters2D.create(by, p, 1)).is_empty():
			return far
		far += 12.0
	return -1.0
