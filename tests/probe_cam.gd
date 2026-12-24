extends SceneTree
## Walks the camera path (as a pure function of Lofi's spot) for several window shapes and prints how fast the camera
## moves against him, how far it zooms, and whether the view ever leaves the paintings.
##   godot --headless --path. --script res://tests/probe_cam.gd [-- <link>] (0 = village to yard, 1 = to the street)

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var village: Room = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	root.add_child(village)
	await process_frame
	print("headless viewport ", village.get_viewport_rect().size)
	var args := OS.get_cmdline_user_args()
	var li := int(args[0]) if args.size() > 0 else 0
	var rail: PackedVector2Array = village.link_rails[li]
	print("link ", li, " ", village.link_zones[li])
	var pts: Array[Vector2] = []
	for i in rail.size() - 1:
		var steps := maxi(1, int(rail[i].distance_to(rail[i + 1]) / 3.0))
		for k in steps:
			pts.append(rail[i].lerp(rail[i + 1], float(k) / steps))
	for vp in [Vector2(1280, 720), Vector2(1364, 720), Vector2(1700, 720), Vector2(1280, 960), Vector2(1280, 1280), Vector2(1280, 2144)]:
		var worst := 0.0
		var at := 0.0
		var zmax := 0.0
		var bad := 0
		var last := Vector2.INF
		for p in pts:
			var f: Vector3 = village._frame(p, p + Vector2(0, -60), vp)
			var c := Vector2(f.x, f.y)
			var z: float = village._cover_zoom(c, f.z, vp)
			if z > f.z + 0.001:
				bad += 1
			zmax = maxf(zmax, z)
			if last != Vector2.INF and c.distance_to(last) / 3.0 > worst:
				worst = c.distance_to(last) / 3.0
				at = Room._project(rail, p).x
			last = c
		var cuts: Vector4 = village._link_plan(li, vp)["cuts"]
		print("vp %s: camera/lofi max %.2f (at s %.0f), zoom max %.3f, frames needing the safety zoom %d, cuts %s" % [vp, worst, at, zmax, bad, cuts])
	# every walkable spot near the path (16 px grid): how much the camera moves between neighbours (1 = his own step)
	var walk := (village.find_child("WalkOutline", true, false) as CollisionPolygon2D).polygon
	var solid: Array[PackedVector2Array] = []          # rocks, and the cliffs inside a round way
	for c in village.find_child("Walls", true, false).get_children():
		if c is CollisionPolygon2D and c.name != "WalkOutline":
			solid.append((c as CollisionPolygon2D).polygon)
	for vp in [Vector2(1280, 720), Vector2(1364, 720), Vector2(1700, 720)]:
		var cams := {}
		var box := Rect2(rail[0], Vector2.ZERO)
		for rp in rail:
			box = box.expand(rp)
		box = box.grow(500)
		for gx in range(int(box.position.x), int(box.end.x), 16):
			for gy in range(int(box.position.y), int(box.end.y), 16):
				var q := Vector2(gx, gy)
				# every walkable spot in the box, near the path or not, so a jump where the path's reach ends shows too
				if Geometry2D.is_point_in_polygon(q, walk) and not solid.any(func(h: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(q, h)):
					cams[q] = true
		var worst := 0.0
		var at := Vector2.ZERO
		var over := 0
		var hot := {}                               # 64 px cells with a step over 2.5x
		for q in cams:
			for d in [Vector2(16, 0), Vector2(0, 16)]:
				if cams.has(q + d):
					# one step, as walked: away from every path the camera keeps the painting he was last in, so each
					# step starts from the same state (fresh, as if he came from that painting) instead of from wherever
					# the scan was before
					village._zone = -1
					var f0: Vector3 = village._frame(q, q + Vector2(0, -60), vp)
					var f1: Vector3 = village._frame(q + d, q + d + Vector2(0, -60), vp)
					var r: float = Vector2(f1.x, f1.y).distance_to(Vector2(f0.x, f0.y)) / 16.0
					if r > 2.5:
						over += 1
						var cell := Vector2i(int(q.x) / 64 * 64, int(q.y) / 64 * 64)
						hot[cell] = maxf(hot.get(cell, 0.0), r)
					if r > worst:
						worst = r
						at = q
		print("grid vp %s: worst camera/lofi %.2f at %s (%d spots, %d steps over 2.5x)" % [vp, worst, at, cams.size(), over])
		if vp == Vector2(1280, 720) and not hot.is_empty():
			print("  over 2.5x in cells: ", hot)
	quit()
