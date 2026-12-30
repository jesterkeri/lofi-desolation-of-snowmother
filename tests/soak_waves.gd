extends SceneTree
## A robot that can fall plays survival: which wave does it reach at which level?
##   Godot --headless --fixed-fps 60 --path. --script res://tests/soak_waves.gd -- --seed=1 [--skill=0.7] [--level=1] [--vines] [--tornado] [--golem] [--most=900] [--real=80] [--news=<file>]
## --news writes down what the run has told Sui, for web/tests/robot_runs.mjs. --real = seconds until it stops, however far it is.
## (tests/soak.gd is the other one: its robot can't fall and looks for faults.)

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
	root.size = Vector2i(1280, 720)                   # (without a window it is a square, and they come in outside the picture)
	Progress.file = "user://soak_waves_%d.json" % OS.get_process_id()
	Progress.forget()
	FirstSteps.live = false
	Growth.level = int(_arg("level", "1"))
	if "--vines" in OS.get_cmdline_user_args():
		Progress.owned["vine"] = true
	if "--tornado" in OS.get_cmdline_user_args():
		Progress.owned["tornado"] = true
	ROBOT.has_golem()
	Progress.save()
	change_scene_to_file("res://scenes/survival/Survival.tscn")
	for i in 20:
		await physics_frame
	var run := current_scene as Survival
	var lofi := run.lofi
	lofi.mouse_enabled = false
	var robot: RefCounted = ROBOT.new(lofi, float(_arg("skill", "0.7")))
	var t := 0
	var when := []
	var was := 0
	var end := Time.get_ticks_msec() + int(_arg("real", "100000")) * 1000
	while lofi.state != Lofi.State.DEAD and t < int(_arg("most", "900")) * 60 and Time.get_ticks_msec() < end:
		t += 1
		if run.wave != was:
			was = run.wave
			when.append("%d: %d s" % [was, t / 60.0])
		robot.play(run.start)
		robot.watch_golem()
		await physics_frame
	robot.let_go()
	if not robot.golems.is_empty():
		print(robot.about_golems())
	if _arg("news", "") != "":
		SuiLink.pretend().write_down(_arg("news", ""))
	print("%s in wave %d after %d:%02d, %d beaten | level %s, skill %s, health %d | waves began at %s" % ["FELL" if lofi.state == Lofi.State.DEAD else "STILL STANDING", run.wave, t / 3600, (t / 60) % 60, run.kills, _arg("level", "1"), _arg("skill", "0.7"), lofi.max_hp, ", ".join(when)])
	Progress.forget()
	quit()
