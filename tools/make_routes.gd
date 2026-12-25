extends SceneTree
## Finds the ways the first steps show (scripts/story/first_steps.gd) on the level's own floor: from where a new game starts up to the
## straw dummy, to everybody the village sends him to, and out onto the road. Writes data/story/routes.json. Run it again when the floor changes:
##   Godot --headless --path. --script res://tools/make_routes.gd
## They keep away from corners where there is room, so that somebody who runs straight at the light doesn't catch on them (_test_village_path runs them all).

const ROOM := [[24.0, 1], [14.0, 2], [6.0, 6], [1.0, 14]]      # this much free around his feet -> what a step there costs

var _space: PhysicsDirectSpaceState2D
var _rooms := {}


## Lofi's feet (30 x 16 px, tools/build_scenes.gd) with so much air around them: may they stand here, or go straight from here to there?
func _fits(at: Vector2, air: float, motion := Vector2.ZERO) -> bool:
	var feet := CapsuleShape2D.new()
	feet.radius = 8.0 + air
	feet.height = 30.0 + 2.0 * air
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = feet
	q.collision_mask = 1
	q.transform = Transform2D(PI / 2, at + Ground.FEET)
	q.motion = motion
	return _space.intersect_shape(q, 1).is_empty() if motion == Vector2.ZERO else _space.cast_motion(q)[0] >= 1.0


## How much room there is around this spot: an entry of ROOM, -1 = he doesn't fit.
func _room(at: Vector2) -> int:
	if not _rooms.has(at):
		_rooms[at] = ROOM.find_custom(func(r: Array) -> bool: return _fits(at, r[0]))
	return _rooms[at]


## The cheapest way over the floor's spots, then straight wherever he can go straight with the same room.
func _way(spots: Dictionary, from: Vector2, to: Vector2) -> Array[Vector2]:
	var cost := {to: 0}
	var todo := [[to]]                                # by what they cost: todo[7] = everything that costs 7
	var c := 0
	while c < todo.size() and not (cost.has(from) and cost[from] <= c):
		for p: Vector2 in todo[c]:
			if cost[p] < c:
				continue
			for n: Vector2 in spots.get(p, []):
				var r := _room(n)
				var now := c + (ROOM[r][1] as int if r >= 0 else 60)
				if now < cost.get(n, 1 << 30):
					cost[n] = now
					while todo.size() <= now:
						todo.append([])
					todo[now].append(n)
		c += 1
	var path: Array[Vector2] = [from]
	while path[-1] != to:
		var next := path[-1]
		for n: Vector2 in spots[path[-1]]:
			if cost.get(n, 1 << 30) < cost.get(next, 1 << 30):
				next = n
		if next == path[-1]:
			break
		path.append(next)
	var line: Array[Vector2] = [path[0]]
	var i := 0
	while i < path.size() - 1:
		var j := mini(i + 60, path.size() - 1)
		while j > i + 1:
			var worst := 0
			for k in range(i + 1, j):
				worst = maxi(worst, _room(path[k]) if _room(path[k]) >= 0 else ROOM.size() - 1)
			if _fits(path[i], minf(ROOM[worst][0], 14.0), path[j] - path[i]):
				break
			j -= 1
		line.append(path[j])
		i = j
	return line


func _initialize() -> void:
	change_scene_to_file("res://scenes/levels/VillageSquare.tscn")
	for i in 12:
		await physics_frame
	var lofi := current_scene.find_child("Lofi", true, false) as Lofi
	var space := lofi.get_world_2d().direct_space_state
	_space = space
	lofi.collision_layer = 0
	var spots := Ground.reach(space, lofi.global_position, 8.0, 14.0, 160000)
	var most := 0.0
	for p: Vector2 in spots:
		most = maxf(most, p.x)
	print(spots.size(), " spots, as far as x ", most)
	var out := {}
	const BRIDGE := [[1900, 1878], [2350, 1880], [2870, 1900], [3085, 1918], [3340, 1873]]      # the footbridge to the street: too narrow for the search below
	const CHIEF := Vector2(1400, 1520)                 # in front of him, beside the child, at the workshop
	const CHILD := Vector2(1040, 1500)
	const MERCHANT := Vector2(3640, 2460)
	for way: Array in [["to_the_yard", lofi.global_position, Vector2(3462, 210)], ["to_the_chief", Vector2(3462, 210), CHIEF], ["to_the_child", CHIEF, CHILD], ["_stairs", CHILD, Vector2(1862, 1792)], ["_street", Vector2(BRIDGE[-1][0], BRIDGE[-1][1]), MERCHANT], ["_up", MERCHANT, Vector2(4400, 1790)]]:
		var line := _way(spots, Ground.nearest(spots, way[1], 14.0), Ground.nearest(spots, way[2], 14.0))
		out[way[0]] = line.map(func(p: Vector2) -> Array: return [int(p.x), int(p.y)])
		print(way[0], ": ", line.size(), " corners, ends at ", line[-1], " (wanted ", way[2], ")  ", out[way[0]])
	# Back down the same way to the lower snow, then over the footbridge and along the street: the camera's own path there
	# (STREET_RAIL in tools/build_village_b.gd), and out between the low walls onto the snowfield (data/levels/road.json).
	var back: Array = (out["to_the_yard"] as Array).duplicate()
	back.reverse()
	back.pop_back()
	back.append_array(BRIDGE + [[3920, 1868], [4400, 1790], [4740, 1640], [4881, 1612], [5012, 1560], [5103, 1554], [5240, 1622]])
	out["to_the_road"] = back
	for i in back.size() - 1:
		var a := Vector2(back[i][0], back[i][1])
		var b := Vector2(back[i + 1][0], back[i + 1][1])
		if not Ground.clear_way(space, a, b, 7.0, 1.0):
			print("something stands between ", a, " and ", b)
	# The story's own way: from the ring up to the gate that Ullr froze shut, and behind it down the gully to the snowfield
	# (the trodden path in data/levels/pass.json).
	var middle: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/pass.json"))["routes"]["way_out"]["middle"]
	var up := [[3458, 210], [3610, 190], [3730, -30], [3918, -214], [4250, -452], [4404, -576], [4540, -760]]
	var down := []
	for q: Array in middle:
		var at := [int(q[0]), int(q[1])]
		if q[1] > -1640.0 and q[0] < 5000.0:
			up.append(at)
		else:
			down.append(at)
	down.append_array([[6034, 1100], [6023, 1505]])
	out["to_the_gate"] = up
	# down the stairs, over the footbridge and along the street to the merchant, and from him out onto the snowfield
	var street: Array = out["_street"]
	out["to_the_merchant"] = out["_stairs"] + BRIDGE + street.slice(1)
	out["from_the_merchant"] = out["_up"] + back.slice(back.find([4740, 1640]))
	for part in ["_stairs", "_street", "_up"]:
		out.erase(part)
	out["down_to_the_road"] = [up[-1]] + down
	for way: Array in [out["to_the_gate"], out["down_to_the_road"], out["to_the_chief"], out["to_the_child"], out["to_the_merchant"], out["from_the_merchant"]]:
		for i in way.size() - 1:
			var a := Vector2(way[i][0], way[i][1])
			var b := Vector2(way[i + 1][0], way[i + 1][1])
			if not Ground.clear_way(space, a, b, 7.0, 1.0):
				print("something stands between ", a, " and ", b)
	var f := FileAccess.open("res://data/story/routes.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit()
