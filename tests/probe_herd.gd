extends SceneTree
## Watches the hunt's mammoths: where each one is, what it does, how far its way still is. Lofi can't be hurt; he stands still, or runs from place to place (--run).
##   Godot --headless --fixed-fps 60 --path. --script res://tests/probe_herd.gd -- [--wave=21] [--at=14000,-2010] [--seconds=60] [--run] [--quiet]

func _arg(n: String, or_: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return or_


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(_arg("seed", "1")))
	FirstSteps.live = false
	Progress.file = "user://probe_herd_%d.json" % OS.get_process_id()
	Hunt.from_wave = int(_arg("wave", "21"))
	var hunt := Hunt.new()
	root.add_child(hunt)
	for i in 12:
		await physics_frame
	var lofi := hunt.lofi
	lofi.mouse_enabled = false
	var at := _arg("at", "14000,-2010")
	lofi.global_position = Vector2(float(at.get_slice(",", 0)), float(at.get_slice(",", 1)))
	var hold := hunt.t
	var blows := {}
	var was := {}
	var gaps: Array[float] = []
	var last := 0.0
	var worst := 0
	var places := [Vector2(14000, -2010), Vector2(17300, -4000), Vector2(12500, -3900), Vector2(17300, 900), Vector2(12300, -300), Vector2(15400, -3200)]
	var seconds := int(_arg("seconds", "60"))
	for i in 60 * seconds:
		hunt.t = hold
		hunt._gap = 99.0
		hunt._giant_t = minf(hunt._giant_t, 2.0)
		lofi.invincible = true
		if "--run" in OS.get_cmdline_user_args() and i % 720 == 0:
			lofi.global_position = Ways.free_near(places[(i / 720) % places.size()])
		var b := Time.get_ticks_usec()
		await physics_frame
		worst = maxi(worst, Time.get_ticks_usec() - b)
		for m: Mammoth in hunt.the_giants():
			var s: int = m.state
			if s != int(was.get(m, -1)) and s in [Mammoth.S.TUSK, Mammoth.S.CHARGE, Mammoth.S.TOSS, Mammoth.S.STOMP]:
				var n: String = Mammoth.S.keys()[s]
				blows[n] = int(blows.get(n, 0)) + 1
				gaps.append(i / 60.0 - last)
				last = i / 60.0
			was[m] = s
		if i % 120 == 0 and not "--quiet" in OS.get_cmdline_user_args():
			print("%3d s  %s" % [i / 60, "  ".join(hunt.the_giants().map(func(m: Mammoth) -> String: return "%s%s %s to him %d way %d v %d" % ["*" if hunt.herd.whose == m else "", Mammoth.S.keys()[m.state], m.global_position.round(), m._to().length(), hunt.herd.left(m, lofi.global_position), Mammoth._floor(m.velocity).length()]))])
	gaps.sort()
	print("%d mammoths, %d blows in %d s: %s | seconds between two: middle %.1f, longest %.1f | longest step %d ms" % [hunt.the_giants().size(), gaps.size(), seconds, blows, gaps[gaps.size() / 2] if gaps else 0.0, gaps[-1] if gaps else 0.0, worst / 1000])
	Progress.locked = false
	Progress.forget()
	quit()
