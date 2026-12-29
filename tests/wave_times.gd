extends SceneTree
## How fast can a wave of the canyon be cleared? The strongest Lofi with the quickest robot; one line for every wave, as soon as it is over. For the limits in move/sources/runs.move.
##   Godot --headless --fixed-fps 60 --path. --script res://tests/wave_times.gd -- --seed=1 [--level=30] [--vines] [--tornado] [--from=1] [--most=300] [--real=80]
const ROBOT := preload("res://tests/robot.gd")


func _arg(n: String, or_: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return or_


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(int(_arg("seed", "1")))
	root.size = Vector2i(1280, 720)
	Progress.file = "user://wave_times_%d.json" % OS.get_process_id()
	Progress.forget()
	FirstSteps.live = false
	Growth.level = int(_arg("level", "30"))
	for what: String in ["vine", "tornado"]:
		if "--" + ("vines" if what == "vine" else what) in OS.get_cmdline_user_args():
			Progress.owned[what] = true
	Progress.save()
	Survival.from_wave = int(_arg("from", "1"))
	change_scene_to_file("res://scenes/survival/Survival.tscn")
	for i in 20:
		await physics_frame
	var run := current_scene as Survival
	run.lofi.mouse_enabled = false
	var robot: RefCounted = ROBOT.new(run.lofi, 1.0)
	var end := Time.get_ticks_msec() + int(_arg("real", "80")) * 1000
	var t := 0
	var cleared := 0
	var kills := 0
	var at := 0.0
	while run.lofi.state != Lofi.State.DEAD and t < int(_arg("most", "300")) * 60 and Time.get_ticks_msec() < end:
		t += 1
		robot.play(run.start)
		await physics_frame
		if run.cleared != cleared:
			cleared = run.cleared
			var many := run.kills - kills
			print("WAVE %d enemies %d ms %d per %.0f" % [run.wave, many, roundi((run.run_time - at) * 1000.0), (run.run_time - at) * 1000.0 / many])
			kills = run.kills
			at = run.run_time
	robot.let_go()
	print("END wave %d, %d beaten, %.0f s played" % [run.wave, run.kills, run.run_time])
	Progress.forget()
	quit()
