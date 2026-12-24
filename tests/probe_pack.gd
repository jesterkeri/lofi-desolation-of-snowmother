extends SceneTree
## Watches a wolf pack round a standing Lofi and says what it does: how it lines up, how far apart the bites come.
## godot --headless --path. --fixed-fps 60 -s tests/probe_pack.gd -- [wolves] [seconds]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 4
	var secs := float(a[1]) if a.size() > 1 else 24.0
	seed(7)
	var world := Node2D.new()
	root.add_child(world)
	var lofi: Lofi = load("res://scenes/player/Lofi.tscn").instantiate()
	world.add_child(lofi)
	lofi.invincible = true
	var pack: Array[DireWolf] = []
	for k in n:
		var w := DireWolf.new()
		w.position = Vector2(760 + 60 * k, -160 + 70 * k)
		w.target = lofi
		world.add_child(w)
		pack.append(w)
	var leaps: Array = []
	var was := {}
	var most := 0
	for i in int(secs * 60):
		await physics_frame
		var busy := 0
		for w in pack:
			if w.state == DireWolf.S.LUNGE and was.get(w, -1) != DireWolf.S.LUNGE:
				var off := WolfPack._floor(w.global_position - lofi.global_position)
				leaps.append([snappedf(i / 60.0, 0.01), pack.find(w), int(rad_to_deg(off.angle())), int(off.length())])
			was[w] = w.state
			if w.state == DireWolf.S.WINDUP or w.state == DireWolf.S.LUNGE:
				busy += 1
		most = maxi(most, busy)
		if i % 60 == 0:
			var p := WolfPack.of(lofi)
			var s := ""
			for w in pack:
				var off := WolfPack._floor(w.global_position - lofi.global_position)
				s += " %4d/%3d/%3d%s" % [rad_to_deg(off.angle()), off.length(), WolfPack._floor(w.velocity).length(), DireWolf.S.keys()[w.state][0]]
			print("%4.1f way %+d gap %3d open %.2f ring %s |%s" % [i / 60.0, p.way, rad_to_deg(p._gap), p._open, p.ring.map(func(w: DireWolf) -> int: return pack.find(w)), s])
	print("most attacking at once: ", most)
	print("leaps [time, wolf, angle, distance]: ", leaps)
	quit()
