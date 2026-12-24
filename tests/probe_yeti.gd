extends SceneTree
## Watches the club yeti fight a Lofi who stands still, then one who hits back.
## godot --headless --path. --fixed-fps 60 -s tests/probe_yeti.gd -- <yetis> <seconds>
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 1
	var secs := float(a[1]) if a.size() > 1 else 30.0
	seed(3)
	var world := Node2D.new()
	root.add_child(world)
	var lofi: Lofi = load("res://scenes/player/Lofi.tscn").instantiate()
	world.add_child(lofi)
	lofi.mouse_enabled = false
	var mobs: Array[YetiMob] = []
	for k in n:
		var y := YetiMob.new()
		y.position = Vector2(560 + 120 * k, 80 - 90 * k)
		y.target = lofi
		world.add_child(y)
		mobs.append(y)
	var was := {}
	var hits := 0
	var hp := lofi.hp
	var most := 0
	var tally := {}
	for i in int(secs * 60):
		await physics_frame
		var busy := 0
		for y in mobs:
			if not is_instance_valid(y):
				continue
			if y.state != was.get(y, -1):
				tally[YetiMob.S.keys()[y.state]] = int(tally.get(YetiMob.S.keys()[y.state], 0)) + 1
				if y.state == YetiMob.S.SWING or y.state == YetiMob.S.SMASH:
					print("%5.1f yeti %d %s from %d px" % [i / 60.0, mobs.find(y), YetiMob.S.keys()[y.state], YetiMob._floor(y.global_position - lofi.global_position).length()])
				was[y] = y.state
			busy += 1 if y.state == YetiMob.S.SWING or y.state == YetiMob.S.SMASH else 0
		most = maxi(most, busy)
		if lofi.hp < hp:
			hits += 1
			print("%5.1f   Lofi hit for %d" % [i / 60.0, hp - lofi.hp])
			lofi.hp = 100
			hp = 100
		if i % 120 == 0:
			var s := ""
			for y in mobs:
				if is_instance_valid(y):
					s += " %s %s %dpx v%d;" % [YetiMob.S.keys()[y.state], y.view.move, YetiMob._floor(y.global_position - lofi.global_position).length(), YetiMob._floor(y.velocity).length()]
			print("%5.1f %s" % [i / 60.0, s])
	print("blows landed on a standing Lofi: ", hits, "  most attacking at once: ", most, "  ", tally)
	quit()
