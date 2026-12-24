extends SceneTree
## A pack after a Lofi who runs away in a straight line: how fast they really run and whether they close in.
## godot --headless --path. --fixed-fps 60 -s tests/probe_chase.gd -- <wolves> <run_speed>
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	seed(3)
	var world := Node2D.new()
	root.add_child(world)
	var lofi: Lofi = load("res://scenes/player/Lofi.tscn").instantiate()
	world.add_child(lofi)
	lofi.mouse_enabled = false
	var pack: Array[DireWolf] = []
	for k in int(a[0]):
		var w := DireWolf.new()
		w.run_speed = float(a[1])
		w.position = Vector2(-420 - 60 * k, 40 * k - 60)
		w.target = lofi
		world.add_child(w)
		pack.append(w)
	for i in 60:
		await physics_frame
	Input.action_press("move_right")
	var top := 0.0
	var bites := 0
	for i in 60 * 8:
		await physics_frame
		var near := INF
		var v := 0.0
		for w in pack:
			var f := Vector2(w.velocity.x, w.velocity.y * 2.0).length()
			if w.state != DireWolf.S.LUNGE:
				v = maxf(v, f)
			near = minf(near, Vector2(w.global_position.x - lofi.global_position.x, (w.global_position.y - lofi.global_position.y) * 2.0).length())
		top = maxf(top, v)
		if lofi.hp < lofi.max_hp:
			bites += 1
			lofi.hp = lofi.max_hp
			Engine.time_scale = 1.0
		if i % 60 == 0:
			print("%.0fs  nearest %4.0f px  fastest wolf %3.0f  lofi %3.0f" % [i / 60.0, near, v, lofi.velocity.length()])
	print("run_speed ", a[1], ": top speed ", int(top), ", bites on a fleeing Lofi: ", bites)
	quit()
