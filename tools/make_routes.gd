extends SceneTree
## Finds the ways the first steps show (scripts/story/first_steps.gd) on the level's own floor: from where a new game starts up to the
## straw dummy, and from there down the street to the road. Writes data/story/routes.json. Run it again when the floor changes:
##   Godot --headless --path. --script res://tools/make_routes.gd

func _initialize() -> void:
	change_scene_to_file("res://scenes/levels/VillageSquare.tscn")
	for i in 12:
		await physics_frame
	var lofi := current_scene.find_child("Lofi", true, false) as Lofi
	var space := lofi.get_world_2d().direct_space_state
	var spots := Ground.reach(space, lofi.global_position, 8.0, 14.0, 160000)
	var most := 0.0
	for p: Vector2 in spots:
		most = maxf(most, p.x)
	print(spots.size(), " spots, as far as x ", most)
	var out := {}
	for way: Array in [["to_the_yard", lofi.global_position, Vector2(3462, 210)]]:
		var goal := Ground.nearest(spots, way[2], 14.0)
		var far := Ground.steps_from(spots, goal)
		var at := Ground.nearest(spots, way[1], 14.0)
		var path: Array[Vector2] = [at]
		while at != goal:
			var next := at
			for n: Vector2 in spots[at]:
				if int(far.get(n, 99999)) < int(far.get(next, 99999)):
					next = n
			if next == at:
				break
			at = next
			path.append(at)
		var line: Array[Vector2] = [path[0]]                       # straight where he can walk straight
		var i := 0
		while i < path.size() - 1:
			var j := mini(i + 60, path.size() - 1)
			while j > i + 1 and not Ground.clear_way(space, path[i], path[j], 12.0, 1.0):
				j -= 1
			line.append(path[j])
			i = j
		out[way[0]] = line.map(func(p: Vector2) -> Array: return [int(p.x), int(p.y)])
		print(way[0], ": ", path.size(), " steps, ", line.size(), " corners, ends at ", at, " (wanted ", way[2], ")  ", out[way[0]])
	# Back down the same way to the lower snow, then over the footbridge and along the street: the camera's own path there
	# (STREET_RAIL in tools/build_village_b.gd), and out between the low walls onto the snowfield (data/levels/road.json).
	var back: Array = (out["to_the_yard"] as Array).duplicate()
	back.reverse()
	back.pop_back()
	back.append_array([[1900, 1878], [2350, 1880], [2870, 1900], [3085, 1918], [3340, 1873], [3920, 1868], [4400, 1790], [4740, 1640], [4881, 1612], [5012, 1560], [5103, 1554], [5240, 1622]])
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
	out["down_to_the_road"] = [up[-1]] + down
	for way: Array in [out["to_the_gate"], out["down_to_the_road"]]:
		for i in way.size() - 1:
			var a := Vector2(way[i][0], way[i][1])
			var b := Vector2(way[i + 1][0], way[i + 1][1])
			if not Ground.clear_way(space, a, b, 7.0, 1.0):
				print("something stands between ", a, " and ", b)
	var f := FileAccess.open("res://data/story/routes.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit()
