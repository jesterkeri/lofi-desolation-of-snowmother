extends SceneTree
## Prints the camera frame for Lofi at points along a line (debugging the camera links).
##   godot --headless --path. --script res://tests/probe_cam_line.gd -- x0 y0 x1 y1 [step] [vw vh]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var village: Room = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	root.add_child(village)
	await process_frame
	var a := OS.get_cmdline_user_args()
	var p0 := Vector2(float(a[0]), float(a[1]))
	var p1 := Vector2(float(a[2]), float(a[3]))
	var step := float(a[4]) if a.size() > 4 else 16.0
	var vp := Vector2(float(a[5]), float(a[6])) if a.size() > 6 else Vector2(1280, 720)
	var n := maxi(1, int(p0.distance_to(p1) / step))
	var last := Vector3.INF
	for k in n + 1:
		var p := p0.lerp(p1, float(k) / n)
		var f: Vector3 = village._frame(p, p + Vector2(0, -60), vp)
		var info := ""
		for i in village.link_rails.size():
			var pr := Room._project(village.link_rails[i], p)
			info += "  L%d s %.0f d %.0f near %.2f" % [i, pr.x, pr.y, village._near(i, pr.y)]
		var jump := 0.0 if last == Vector3.INF else Vector2(f.x, f.y).distance_to(Vector2(last.x, last.y)) / (p0.distance_to(p1) / n)
		print("p %s  cam (%.0f, %.0f) z %.3f  x%.2f %s" % [p, f.x, f.y, f.z, jump, info])
		last = f
	quit()
