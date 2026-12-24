extends SceneTree
## A robot (SoakPlayer) plays survival for a long time, as fast as this machine allows, and says when the game stops, breaks or loses track.
##   Godot --headless --fixed-fps 60 --path. --script res://tests/soak.gd -- --seconds=50 --seed=3 --wave=6 [--restarts]
## seconds = real ones; wave = the wave it starts with. The exit code says whether it found a fault.

var seconds := 50.0
var player: Node
var beat := 0                                 ## read by the watchdog: which frame is being worked on
var _dog := Thread.new()
var _over := false


func _initialize() -> void:
	var from := 1
	var wave := 6
	for a in OS.get_cmdline_user_args():
		match a.get_slice("=", 0):
			"--seconds":
				seconds = float(a.get_slice("=", 1))
			"--wave":
				wave = int(a.get_slice("=", 1))
			"--seed":
				from = int(a.get_slice("=", 1))
	seed(from)
	player = load("res://tests/soak_player.gd").new(from)
	player.first_wave = wave
	player.restarts = "--restarts" in OS.get_cmdline_user_args()
	root.add_child.call_deferred(player)
	_dog.start(_watch)
	change_scene_to_file("res://scenes/survival/Survival.tscn")
	_run()


## Another thread: when the game hasn't finished a frame for ten seconds, it says where it stood and ends it.
func _watch() -> void:
	var last := -1
	var still := 0
	while not _over:
		OS.delay_msec(500)
		still = still + 1 if beat == last else 0
		last = beat
		if still >= (100 if last <= 5 else 20):                    # (the level itself may take its time to load)
			print("STUCK in frame %d for 10 s, doing: %s" % [beat, player.doing])
			OS.kill(OS.get_process_id())


func _run() -> void:
	for i in 20:
		await physics_frame
		beat += 1
	var began := Time.get_ticks_msec()
	var worst := 0
	var from := [Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), OS.get_static_memory_usage()]
	while Time.get_ticks_msec() - began < seconds * 1000.0:
		var t := Time.get_ticks_usec()
		await physics_frame
		beat += 1
		worst = maxi(worst, Time.get_ticks_usec() - t)
	_over = true
	_dog.wait_to_finish()
	print("%s: %.1f minutes of play, wave %d, %d beaten in the last run, longest frame %d ms, time scale %.2f | objects %d to %d, nodes %d to %d, orphans %d, memory %.0f to %.0f MB" % [
		"FAULTS" if player.bad else "ok", beat / 3600.0, player.surv.wave, player.surv.kills, worst / 1000.0, Engine.time_scale, from[0], Performance.get_monitor(Performance.OBJECT_COUNT),
		from[1], Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), from[2] / 1e6, OS.get_static_memory_usage() / 1e6])
	for b in player.bad:
		print("  ", b)
	quit(1 if player.bad else 0)
