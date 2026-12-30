extends SceneTree
## How long does Lofi take to do what a thumb says, and does a blow go where it is meant? (The first review from outside, 30 Dec: he answers the stick too late,
## and now and then a blow goes the other way.)
##   Godot --headless --fixed-fps 60 --path. --script res://tests/probe_controls.gd [-- --set=turn_angle:200]
## Prints, for each case: ms until he moves the way of the push, ms until he has come 12 px that way, and how far he went the wrong way before.

const MOVES := ["move_left", "move_right", "move_up", "move_down"]
var lofi: Lofi
var world: Node2D
var touch: TouchControls


func _initialize() -> void:
	_run.call_deferred()


func _stick(v: Vector2) -> void:
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for i in 4:
		if parts[i] > 0.0:
			Input.action_press(MOVES[i], parts[i])
		else:
			Input.action_release(MOVES[i])


func _wait(n: int) -> void:
	for i in n:
		await physics_frame


func _anew(facing := Vector2.RIGHT) -> void:
	_stick(Vector2.ZERO)
	for a in ["attack", "roll", "aim_left", "aim_right", "aim_up", "aim_down"]:
		Input.action_release(a)
	if is_instance_valid(lofi):
		lofi.queue_free()
		await physics_frame
	lofi = load("res://scenes/player/Lofi.tscn").instantiate()
	world.add_child(lofi)
	lofi.mouse_enabled = false
	lofi.tuning = lofi.tuning.duplicate()
	lofi.tuning.hitstop_time = 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--set="):
			for pair in a.get_slice("=", 1).split(",", false):
				lofi.tuning.set(pair.get_slice(":", 0), float(pair.get_slice(":", 1)))
	await _wait(5)
	lofi.face_toward(facing)
	await _wait(10)


## From now on the thumb means `way`: watch him for a second.
func _watch(what: String, way: Vector2, each := Callable()) -> void:
	var dir := Vector2(way.x, way.y * lofi.tuning.vertical_speed_scale).normalized()
	var from := lofi.global_position
	var first := -1
	var there := -1
	var wrong := 0.0
	for i in 90:
		if each.is_valid():
			each.call(i)
		await physics_frame
		if first < 0 and lofi.velocity.dot(dir) > 30.0:
			first = i + 1
		var along := (lofi.global_position - from).dot(dir)
		wrong = maxf(wrong, -along)
		if there < 0 and along >= 12.0:
			there = i + 1
			break
	print("%-58s moves after %4d ms, 12 px after %4d ms, wrong way %3d px" % [what, roundi(first * 1000.0 / 60.0), roundi(there * 1000.0 / 60.0), roundi(wrong)])


func _run() -> void:
	world = Node2D.new()
	root.add_child(world)
	print("-- a stick pushed all the way at once")
	for c: Array in [["standing, the way he looks", Vector2.RIGHT, Vector2.RIGHT], ["standing, 90 degrees aside", Vector2.RIGHT, Vector2.UP], ["standing, behind him", Vector2.RIGHT, Vector2.LEFT]]:
		await _anew(c[1])
		_stick(c[2])
		await _watch(c[0], c[2])
	for c: Array in [["running, 90 degrees aside", Vector2.RIGHT, Vector2.DOWN], ["running, 120 degrees aside", Vector2.RIGHT, Vector2.from_angle(deg_to_rad(120))], ["running, straight back", Vector2.RIGHT, Vector2.LEFT], ["running up, straight back", Vector2.UP, Vector2.DOWN]]:
		await _anew(c[1])
		_stick(c[1])
		await _wait(40)
		_stick(c[2])
		await _watch(c[0], c[2])
	print("-- after a blow: the stick is pushed as the blade has just come through")
	for k in 5:
		await _anew()
		lofi._combo_next = k
		lofi._combo_grace = 1.0
		Input.action_press("attack")
		await physics_frame
		Input.action_release("attack")
		var last := float(lofi._moves[k]["hits"][-1][1]) + 1.0
		for i in 120:
			if lofi.state == Lofi.State.ATTACK and lofi._attack_time * 30.0 >= last and lofi._slam_hidden <= 0.0:
				break
			await physics_frame
		_stick(Vector2.LEFT)
		await _watch("blow %d, away from it" % (k + 1), Vector2.LEFT)
	print("-- a thumb on glass: it lands, then slides 300 px a second (of 720 up the screen)")
	touch = TouchControls.new()
	root.add_child(touch)
	await _wait(2)
	touch.mobile = true
	var s := root.get_viewport().get_visible_rect().size
	for c: Array in [["lands in the ring, slides right", Vector2(200, s.y - 200), Vector2.RIGHT], ["lands in the ring, slides left", Vector2(200, s.y - 200), Vector2.LEFT],
			["lands near the left edge, slides right", Vector2(50, s.y - 200), Vector2.RIGHT], ["lands in the lower corner, slides right", Vector2(60, s.y - 45), Vector2.RIGHT], ["lands in the lower corner, slides up", Vector2(60, s.y - 45), Vector2.UP]]:
		await _anew(c[2])
		touch._release_everything()
		var t := InputEventScreenTouch.new()
		t.index = 0
		t.position = c[1]
		t.pressed = true
		touch._input(t)
		await _watch(c[0], c[2], func(i: int) -> void:
			var d := InputEventScreenDrag.new()
			d.index = 0
			d.position = (c[1] as Vector2) + (c[2] as Vector2) * minf((i + 1) * 5.0, 120.0)
			touch._input(d))
		touch._release_everything()
	print("-- taps on the attack button while the stick is pushed right: which way does the blow go?")
	var b: Array = touch.buttons()["attack"]
	var wrong := 0
	var all := 0
	for ring: float in [0.0, 20.0, 35.0, 50.0, 70.0]:
		var ways := []
		for k in (1 if ring == 0.0 else 8):
			await _anew()
			_stick(Vector2.RIGHT)
			await _wait(20)
			var t := InputEventScreenTouch.new()
			t.index = 1
			t.position = (b[0] as Vector2) + Vector2.from_angle(k * TAU / 8.0) * ring
			t.pressed = true
			touch._input(t)
			await _wait(3)
			ways.append(roundi(rad_to_deg(lofi.aim.angle())))
			all += 1
			wrong += int(absf(lofi.aim.angle_to(Vector2.RIGHT)) > deg_to_rad(30.0))
			t = t.duplicate()
			t.pressed = false
			touch._input(t)
		print("  %2d px off its middle: %s" % [ring, ways])
	print("  %d of %d taps sent the blow more than 30 degrees aside" % [wrong, all])
	print("-- the stick is flicked back and let go while the blow before still goes on: does the next one go there?")
	for held: int in [4, 8, 12]:
		await _anew()
		Input.action_press("attack")
		await physics_frame
		Input.action_release("attack")
		await _wait(8)
		_stick(Vector2.LEFT)
		Input.action_press("attack")
		await _wait(2)
		Input.action_release("attack")
		await _wait(held - 2)
		_stick(Vector2.ZERO)
		for i in 60:
			await physics_frame
			if lofi.combo_index == 1:
				break
		await _wait(1)
		print("  pushed for %d ms: the next blow goes %s" % [roundi(held * 1000.0 / 60.0), "there" if lofi.aim.x < -0.5 else "THE OLD WAY (%d degrees)" % roundi(rad_to_deg(lofi.aim.angle()))])
	quit()
