extends "res://tests/run_tests.gd"
## Lofi's tornado.
##   godot --headless --fixed-fps 60 --path. --script res://tests/tornado_test.gd [-- --only=giant]
## Everything here stands on the helpers of run_tests.gd, so these functions can be taken over there as they are.

const T_ELK := preload("res://scripts/enemies/elk.gd")


func _run() -> void:
	FirstSteps.live = false
	Shuffle.live = false
	FirstSteps.file = "user://test_first_steps_%d.json" % OS.get_process_id()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.get_slice("=", 1)
	for test: Callable in [_test_tornado_shop, _test_tornado_catches, _test_tornado_beaten, _test_tornado_walls, _test_tornado_cut_short, _test_tornado_giant, _test_tornado_survival,
			_test_abilities_grow, _test_tornado_roams, _test_tornado_lake, _test_tornado_fair_ice, _test_tornado_gate]:
		if only == "" or String(test.get_method()).contains(only):
			await test.call()
	print("\n%d passed, %d failed" % [_passes, _failures])
	quit(1 if _failures > 0 else 0)


func _press_tornado() -> void:
	Input.action_press("tornado")
	await _frames(3)
	Input.action_release("tornado")


func _the_tornado() -> Tornado:
	for n in get_nodes_in_group("tornado"):
		if not n.is_queued_for_deletion() and not (n as Tornado).over:
			return n
	return null


## He whirls and lands, and it is there.
func _until_it_stands() -> Tornado:
	for i in 90:
		if _the_tornado():
			return _the_tornado()
		await physics_frame
	return null


## Enemies that stand still until it comes for them.
func _foe_for_it(kind: String, at: Vector2, lofi: Lofi, hp := 40) -> Node2D:
	var e: Node2D = T_ELK.new() if kind == "elk" else (DireWolf.new() if kind == "wolf" else YetiMob.make(kind))
	e.set("max_hp", hp)
	if kind != "elk":
		e.set("target", lofi)
		e.set("run_speed", 1.0)
		e.set("walk_speed", 1.0)
	e.position = at
	_world.add_child(e)
	if kind == "elk":
		e.call("anger", lofi)
		e.set("charge_speed", 1.0)
		e.set("run_speed", 1.0)
	return e


func _in_it(e: Node2D) -> bool:
	return e.get_node_or_null("Whirled") != null


## What it costs, where he gets it, what shows it, and that it is saved.
func _test_tornado_shop() -> void:
	print("The tornado: 750 mork at the workshop")
	Vines.live = true
	Tornado.live = true
	var lofi := await _on_road(Vector2(5500, 1650))
	for e in _story().encounters:
		e.set_physics_process(false)
	await _press_tornado()
	_check(lofi.state != Lofi.State.TORNADO and not lofi.knows_tornado() and not TouchLayout.shown().has("tornado"), "before he has bought it the button does nothing")
	Progress.owned = {}
	Growth.learned = 749
	var shop := _world.find_child("Trade", true, false) as TalkSpot
	lofi.global_position = (shop.get_parent() as Node2D).global_position + Vector2(-110, 40)
	await _idle(3)
	shop.used.emit()
	await _idle(2)
	var page := PauseMenu.trading as TradePage
	var i: int = page.items().find_custom(func(r: Dictionary) -> bool: return r["name"] == "Tornado")
	_check(i == 1 and page.items()[0]["name"] == "Vines" and page.items()[i]["keys"] == ["~750 mork"] and page.items()[i]["off"], "the merchant sells it after the vines, for 750 mork; with 749 he can't buy it")
	page.focus = i
	page.activate()
	page.activate()
	_check(not Progress.owned.has("tornado") and Growth.learned == 749, "and pressing changes nothing")
	Growth.learned = 750
	_check(not page.items()[i]["off"], "with 750 he can")
	page.activate()
	_check(not Progress.owned.has("tornado") and str(page.items()[i]["name"]).begins_with("Buy?"), "it asks once")
	page.activate()
	_check(Progress.owned.has("tornado") and not Progress.owned.has("vine") and Growth.learned == 0 and page.items()[i]["keys"] == ["~Yours"], "then it is his, and all his mork is gone")
	_check(str(page.items()[i]["text"]).contains("Press"), "and the page says which button it is on")
	page.back()
	await _idle(2)
	Progress.reset()
	_check(not lofi.knows_tornado() and Progress.restore() and Progress.owned.has("tornado") and lofi.knows_tornado(), "it is saved")
	_check([InputDevice.key_name("tornado"), InputMap.action_get_events("tornado").size()] == ["T", 2], "T on the keyboard, and a button on the controller")
	var on: Array = PauseMenu.controls_list().map(func(r: Dictionary) -> String: return r["name"])
	_check(TouchLayout.shown().has("tornado") and on.has("Tornado") and not on.has("Vines"), "the phone gets its button, and the controls page names it (%s)" % [on])
	Progress.owned["vine"] = true
	on = PauseMenu.controls_list().map(func(r: Dictionary) -> String: return r["name"])
	_check(on.find("Tornado") == on.find("Vines") + 1, "right after the vines, once he has both")
	TouchLayout.forget()
	var screens := [Vector2(1558, 720), Vector2(1280, 720)]
	var close := []
	for s: Vector2 in screens:
		var names := TouchLayout.NAMES.filter(func(n: String) -> bool: return n != "move")
		for a: String in names:
			for b: String in names:
				if a < b and TouchLayout.centre(a, s).distance_to(TouchLayout.centre(b, s)) < TouchLayout.radius(a) + TouchLayout.radius(b) + 8.0:
					close.append([a, b])
			if TouchLayout.centre(a, s).y - TouchLayout.radius(a) < 200.0:       # (the small map and its two plates)
				close.append([a, "the map"])
	_check(close.is_empty(), "no two buttons of a phone touch each other, nor the small map (%s)" % [close])
	Tornado.live = false
	_check(not TouchLayout.shown().has("tornado") and not lofi.knows_tornado(), "switched off, none of it shows")
	Tornado.live = true
	Progress.forget()


## Whom it carries, what that does to them, and that everybody is on his feet again afterwards.
func _test_tornado_catches() -> void:
	print("The tornado: small ones are kept in it")
	var lofi := await _setup()
	lofi.mouse_enabled = false
	Growth.reset()
	Progress.owned = {"tornado": true}
	lofi._set_aim(Vector2.RIGHT, true)
	var them := {"wolf": _foe_for_it("wolf", Vector2(330, 20), lofi), "yeti": _foe_for_it("yeti", Vector2(260, -70), lofi), "shield": _foe_for_it("shield", Vector2(390, 60), lofi, 30),
		"spearman": _foe_for_it("spearman", Vector2(430, -50), lofi), "dagger": _foe_for_it("dagger", Vector2(300, 90), lofi), "elk": _foe_for_it("elk", Vector2(470, 30), lofi)}
	var far := _foe_for_it("wolf", Vector2(-1500, 0), lofi)
	var life := {}
	for k: String in them:
		life[k] = HitNumber.life(them[k])
	await _frames(2)
	await _press_tornado()
	_check(lofi.state == Lofi.State.TORNADO and lofi.tornado_ready() < 0.05, "one press, and he whirls")
	await _frames(20)
	_check(lofi.invincible and _the_tornado() == null, "nothing can hit him in the air, and it isn't there before he lands")
	var it := await _until_it_stands()
	_check(it != null and it.global_position.x > 250.0 and absf(it.global_position.y) < 90.0, "it rises in front of him, where the one he means stands")
	for i in 60:
		if lofi.state != Lofi.State.TORNADO:
			break
		await physics_frame
	_check(lofi.state != Lofi.State.TORNADO and not lofi.invincible, "and he is free again soon")
	await _frames(50)
	_check(them.values().all(_in_it) and not _in_it(far), "it has all of them: wolf, yetis, a coward and even the elk; not the one that is far away (%s)" % [them.keys().filter(func(k: String) -> bool: return not _in_it(them[k]))])
	_check(them["wolf"].state == DireWolf.S.HELD and them["yeti"].state == YetiMob.S.HELD and them["elk"].state == T_ELK.S.WHIRLED, "helpless, all of them")
	_check(them["wolf"].view.flies > 60.0 and them["yeti"].view.flies > 60.0 and them["wolf"].view._shade.position.y >= 0.0, "off their feet, their shadows on the ground")
	var full := lofi.hp
	var turned := 0.0
	var was: float = (them["wolf"].global_position - it.global_position).angle()
	var furthest := 0.0
	for i in 60 * 4:
		await physics_frame
		if is_instance_valid(it) and not it.over:
			var now: float = (them["wolf"].global_position - it.global_position).angle()
			turned += angle_difference(was, now)
			was = now
			for e: Node2D in them.values():
				furthest = maxf(furthest, it._off(e.global_position))
	_check(absf(turned) > TAU * 3.5 and furthest < 290.0, "it carries them round and round (%.1f times), close to it (%d px at most)" % [absf(turned) / TAU, furthest])
	_check(lofi.hp == full, "and nobody in there can strike him")
	await _frames(200)
	_check(_the_tornado() == null and get_nodes_in_group("tornado").is_empty() and not them.values().any(_in_it), "after %d seconds it is gone and has let go of everybody" % roundi(Tornado.lasts()))
	var took := {}
	for k: String in them:
		took[k] = life[k] - HitNumber.life(them[k])
	_check(took.values().all(func(n: int) -> bool: return n >= 8 and n <= 10), "each has taken far more than from the vines, who take 2, but only half of what it was: %s" % [took])
	_check(["wolf", "yeti", "shield", "spearman", "dagger"].all(func(k: String) -> bool: return them[k].collision_layer == 4 and them[k].view.flies == 0.0 and them[k].view._body.position == Vector2.ZERO and them[k].view._body.rotation == 0.0), "they stand on their own feet, solid again")
	_check(them["wolf"].state != DireWolf.S.HELD and them["yeti"].state != YetiMob.S.HELD and them["elk"].state != T_ELK.S.WHIRLED, "and they can move again")
	_check(far.hp == 40, "the one far away has nothing")
	await _press_tornado()
	_check(lofi.state != Lofi.State.TORNADO and lofi.tornado_ready() < 0.5 and is_equal_approx(lofi.tornado_wait(), 40.0) and is_equal_approx(lofi.vines_wait(), 10.0), "he has to wait 40 seconds for the next one, for the vines 10")
	lofi._tornado_wait = 0.0
	await _frames(2)
	await _press_tornado()
	_check(lofi.state == Lofi.State.TORNADO, "then he can do it again")
	await _until_it_stands()
	Progress.owned = {}


## Whoever is beaten in it comes down and lies there; whoever is taken away meanwhile does no harm.
func _test_tornado_beaten() -> void:
	print("The tornado: beaten in it")
	var lofi := await _setup()
	Progress.owned = {"tornado": true}
	lofi._set_aim(Vector2.RIGHT, true)
	var wolf := _foe_for_it("wolf", Vector2(300, 0), lofi, 2) as DireWolf
	wolf.stays = true
	var coward := _foe_for_it("clubber", Vector2(330, 60), lofi, 2) as YetiMob
	coward.stays = true
	var gone := _foe_for_it("wolf", Vector2(280, -60), lofi)
	var fox: Node2D = load("res://scripts/world/fox.gd").new()
	fox.position = Vector2(350, -40)
	_world.add_child(fox)
	var fell := []
	wolf.died.connect(func(_w: DireWolf, _slam: bool) -> void: fell.append("wolf"))
	coward.died.connect(func(_w: YetiMob, _slam: bool) -> void: fell.append("coward"))
	fox.died.connect(func(_w: Node2D, _slam: bool) -> void: fell.append("fox"))
	await _press_tornado()
	var it := await _until_it_stands()
	await _frames(30)
	_check(_in_it(gone), "three of them and a fox are in it")
	gone.queue_free()                                  # (as when the level takes one away)
	await _frames(150)
	_check(fell.size() == 3 and fell.has("fox"), "its blows beat them in there (%s)" % [fell])
	await _frames(60)
	_check(not _in_it(wolf) and wolf.view.flies == 0.0 and wolf.view._body.rotation == 0.0 and not _in_it(coward) and coward.view.flies == 0.0, "it throws them out, and they come down")
	_check(wolf.collision_layer == 0 and not wolf.is_in_group("enemies"), "nobody stumbles over them")
	_check(is_instance_valid(it) and not it.over, "and it goes on")
	var lay := wolf.global_position
	await _frames(200)
	_check(is_instance_valid(wolf) and wolf.global_position == lay and not wolf.is_physics_processing(), "there they lie")
	Progress.owned = {}


## Nobody is thrown through a wall, and it doesn't reach through one.
func _test_tornado_walls() -> void:
	print("The tornado: walls")
	var most := -INF
	var inside := true
	var behind_free := true
	for luck in 4:
		seed(40 + luck)
		var lofi := await _setup(300.0)                # a wall from 280 to 320
		Progress.owned = {"tornado": true}
		lofi._set_aim(Vector2.RIGHT, true)
		var them := [_foe_for_it("wolf", Vector2(190, -60), lofi), _foe_for_it("yeti", Vector2(170, 80), lofi), _foe_for_it("clubber", Vector2(90, 160), lofi, 9), _foe_for_it("elk", Vector2(60, -220), lofi)]
		var behind := _foe_for_it("wolf", Vector2(390, 10), lofi)
		await _press_tornado()
		var it := await _until_it_stands()
		inside = inside and it != null and it.global_position.x < 262.0
		for i in 60 * 8:
			await physics_frame
			if is_instance_valid(it):
				most = maxf(most, it.global_position.x)
			for e in them:
				if is_instance_valid(e) and _in_it(e):       # (down again they jostle each other, close to the wall)
					most = maxf(most, e.global_position.x)
			behind_free = behind_free and not _in_it(behind)
		inside = inside and them.all(func(e: Variant) -> bool: return not is_instance_valid(e) or not _in_it(e) and e.global_position.x < 262.0)
	_check(inside and most < 262.0, "it stays on this side of a wall with everybody in it (x %d at most, the wall begins at 280)" % most)
	_check(behind_free, "and it doesn't take anybody from behind the wall")
	Progress.owned = {}


## Lofi falls, or the level is left, while it stands: nobody stays up there.
func _test_tornado_cut_short() -> void:
	print("The tornado: cut short")
	var lofi := await _setup()
	Progress.owned = {"tornado": true}
	lofi._set_aim(Vector2.RIGHT, true)
	var them := [_foe_for_it("wolf", Vector2(300, 20), lofi), _foe_for_it("yeti", Vector2(260, -60), lofi)]
	await _press_tornado()
	var it := await _until_it_stands()
	await _frames(60)
	_check(them.all(_in_it), "both are in it")
	lofi.invincible = false
	lofi._invuln = 0.0
	lofi.take_hit(99999, Vector2(-100, 0), Vector2.RIGHT)
	Engine.time_scale = 1.0
	await _frames(70)
	Engine.time_scale = 1.0
	_check(lofi.state == Lofi.State.DEAD and _the_tornado() == null and not is_instance_valid(it), "Lofi falls: it is over")
	_check(them.all(func(e: Node2D) -> bool: return not _in_it(e) and e.get("view").flies == 0.0 and e.get("collision_layer") == 4), "and both stand on the ground")
	await _frames(40)
	_check(them[0].state != DireWolf.S.HELD and them[1].state != YetiMob.S.HELD, "free")
	# the tornado itself taken away, in the middle of it
	lofi = await _setup()
	lofi._set_aim(Vector2.RIGHT, true)
	var wolf := _foe_for_it("wolf", Vector2(300, 20), lofi) as DireWolf
	await _press_tornado()
	it = await _until_it_stands()
	await _frames(60)
	it.queue_free()
	await _frames(60)
	_check(not _in_it(wolf) and wolf.view.flies == 0.0 and wolf.collision_layer == 4 and wolf.state != DireWolf.S.HELD, "taken away in the middle of it, it leaves nobody in the air")
	# the level is left
	lofi._tornado_wait = 0.0
	wolf.global_position = lofi.global_position + Vector2(280, 0)
	lofi._set_aim(Vector2.RIGHT, true)
	await _press_tornado()
	await _until_it_stands()
	await _frames(40)
	lofi = await _setup()
	await _frames(30)
	_check(get_nodes_in_group("tornado").is_empty() and get_nodes_in_group("own_light").is_empty() and lofi.state != Lofi.State.TORNADO, "the level is left: nothing of it comes along")
	Progress.owned = {}


## The mammoth: it runs after it and hurts it, but it holds nobody that big.
func _test_tornado_giant() -> void:
	print("The tornado: the mammoth")
	Growth.reset()
	var walks := []
	var took := []
	var due := []
	var with_it := 0
	var steps := 0
	var caught := false
	for run in 4:                                      # without it, then at level 1, 10 and 15
		var lofi := await _setup()
		Growth.level = [1, 1, 10, 15][run]
		Progress.owned = {"tornado": true}
		var m := Mammoth.new()
		m.target = lofi
		m.position = Vector2(620, 0)
		_world.add_child(m)
		m.face(Vector2.RIGHT)
		m.begin(true)
		lofi._set_aim(Vector2.RIGHT, true)
		var it: Tornado = null
		if run > 0:
			await _press_tornado()
			it = await _until_it_stands()
		else:
			await _frames(43)
		m.position = Vector2(620, 0)
		m.velocity = Vector2.ZERO
		m.face(Vector2.RIGHT)
		lofi.global_position = Vector2(3400, 0)          # (it walks after him, and never gets there)
		var way := 0.0
		var last := m.global_position
		for i in 60 * 6 + 10:
			m._cool = 99.0
			await physics_frame
			way += m.global_position.distance_to(last)
			last = m.global_position
			if is_instance_valid(it) and not it.over and it._t > 0.8:
				steps += 1
				with_it += int(it._off(m.near_point(it.global_position)) <= Tornado.TOUCHES)
			caught = caught or _in_it(m) or m.state != Mammoth.S.STALK
		walks.append(way)
		if run > 0:
			took.append(m.max_hp - m.hp)
			due.append(m.max_hp * Tornado.tears(Growth.level))
	_check(walks[0] > 1000.0 and walks.all(func(w: float) -> bool: return absf(w - walks[0]) < walks[0] * 0.02), "it neither holds the mammoth nor slows it down: %s px in six seconds, with it or without" % [walks.map(func(w: float) -> int: return roundi(w))])
	_check(not caught and with_it > steps * 0.95, "it stays right beside it, all the way (%d%% of the time)" % roundi(100.0 * with_it / maxi(steps, 1)))
	_check(range(3).all(func(i: int) -> bool: return took[i] <= due[i] + 1.0 and took[i] >= due[i] * 0.75 - 1.0), "and tears at it: %s of 190 at level 1, 10 and 15, at most %s" % [took, due.map(func(d: float) -> int: return roundi(d))])
	_check([1, 10, 15, 30].all(func(l: int) -> bool: return Tornado.tears(l) > Vines.bleeds(l) and Tornado.tears(l) <= Vines.bleeds(l) * 2.01) and Tornado.tears(30) <= 0.12, "somewhat more than the vines, never more than twice as much: %s" % [[1, 10, 15, 30].map(func(l: int) -> float: return snappedf(Tornado.tears(l), 0.001))])
	# a charge: it falls behind and comes up again
	var lofi := await _setup()
	Growth.level = 10
	var m := Mammoth.new()
	m.target = lofi
	m.position = Vector2(600, 0)
	_world.add_child(m)
	m.begin(true)
	m._cool = 99.0
	lofi._set_aim(Vector2.RIGHT, true)
	await _press_tornado()
	var it := await _until_it_stands()
	lofi.global_position = Vector2(-900, 0)
	lofi.invincible = true
	m.face(Vector2.LEFT)
	m._begin("run")
	var charged := false
	var behind := 0.0
	for i in 60 * 5:
		await physics_frame
		m._cool = 99.0
		lofi.invincible = true
		charged = charged or m.state == Mammoth.S.CHARGE
		if is_instance_valid(it) and not it.over:
			behind = maxf(behind, it._off(m.near_point(it.global_position)))
	_check(charged and behind > 250.0 and is_instance_valid(it) and it._off(m.near_point(it.global_position)) < Tornado.TOUCHES, "it charges: the tornado falls %d px behind, and has it again when it stands" % behind)
	# with it come wolves: they are taken along
	Progress.owned = {}
	Growth.reset()


## Bought in the story it is his in survival, and the wave ends as it should.
func _test_tornado_survival() -> void:
	print("The tornado: in survival")
	_release_all()
	Engine.time_scale = 1.0
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	Progress.file = "user://test_progress_%d.json" % OS.get_process_id()
	Progress.reset()
	Progress.owned = {"tornado": true}
	Growth.level = 5
	Progress.save()
	Progress.reset()
	var surv: Survival = load("res://scenes/survival/Survival.tscn").instantiate()
	surv.wolf_points = 100
	_world.add_child(surv)
	await _frames(3)
	var lofi := surv.lofi
	lofi.mouse_enabled = false
	_check(lofi.knows_tornado() and TouchLayout.shown().has("tornado"), "what he has bought in the story he has here too")
	var tc := TouchControls.instance()
	_check(tc == null or tc.buttons().has("tornado"), "and the phone has its button here as well")
	for i in 900:
		await physics_frame
		if surv.alive() >= 1 and surv._pending == 0:
			break
	var wolf := get_nodes_in_group("enemies")[0] as Node2D
	lofi.invincible = true
	lofi._set_aim(wolf.global_position - lofi.global_position, true)
	var begun := surv.wave
	await _press_tornado()
	await _until_it_stands()
	var seen := false
	var off_ground := 0
	var rocks := (surv.world.get_node("ArenaWalls").get_child(0) as CollisionPolygon2D).polygon
	for i in 60 * 7:
		await physics_frame
		lofi.hp = lofi.max_hp
		for e: Node2D in get_nodes_in_group("enemies"):
			seen = seen or _in_it(e)
			off_ground += int(not Geometry2D.is_point_in_polygon(e.global_position, rocks))
	_check(seen and surv.kills >= 1 and surv.score >= 100, "it catches them here, and they count (%d beaten, %d points)" % [surv.kills, surv.score])
	for i in 60 * 20:
		if surv.cleared >= 1:
			break
		lofi.hp = lofi.max_hp
		await physics_frame
	_check(surv.cleared >= 1 or surv.wave > begun, "and the wave ends")
	_check(off_ground == 0, "nobody was carried out of the canyon")
	Progress.forget()
	Growth.reset()


##: vines and tornado at level 1, 10 and 30, and what that is in the game.
func _test_abilities_grow() -> void:
	print("Vines and tornado grow with his level")
	var lofi := await _setup()
	Growth.reset()
	var at := func(level: int) -> Array:
		Growth.level = level
		return [snappedf(Vines.holds(), 0.01), Vines.blows(), roundi(Vines.wide()), snappedf(lofi.vines_wait(), 0.01),
			snappedf(Tornado.lasts(), 0.01), roundi(Tornado.catches()), Tornado.blows(), snappedf(lofi.tornado_wait(), 0.01)]
	var one: Array = at.call(1)
	var ten: Array = at.call(10)
	var top: Array = at.call(30)
	_check(one == [3.0, 2, 290, 10.0, 6.0, 300, 10, 40.0], "level 1: vines hold 3 s and come every 10, the tornado stands 6 s and comes every 40 (%s)" % [one])
	_check(ten == [3.62, 2, 317, 7.83, 6.93, 328, 13, 31.93], "level 10: longer, further, sooner (%s)" % [ten])
	_check(top == [5.0, 2, 377, 3.0, 9.0, 390, 19, 14.0], "level 30: 5 s every 3, and 9 s every 14 (%s)" % [top])
	_check(at.call(60) == top, "and never less than those 3 and 14 seconds")
	var left := {}
	for kind: String in ["yeti", "shield", "clubber", "wolf"]:
		var start: int = {"yeti": 8, "shield": 7, "clubber": 5, "wolf": 5}[kind]
		for his: int in [5, 10, 15, 22, 28]:
			Growth.level = his
			left["%s %d" % [kind, his]] = snappedf(float(Tornado.blows(his)) / Growth.foe_health(kind, start, his + 2), 0.01)
	_check(left.keys().all(func(k: String) -> bool: return not k.begins_with("yeti") or float(left[k]) < 1.0), "no yeti with his tusks two levels above him falls to one tornado alone (share of their health: %s)" % [left])
	var worse := []
	for level in range(2, Growth.TOP + 1):
		var was: Array = at.call(level - 1)
		var now: Array = at.call(level)
		if now[0] <= was[0] or now[1] < was[1] or now[2] <= was[2] or now[3] >= was[3] or now[4] <= was[4] or now[5] <= was[5] or now[6] < was[6] or now[7] >= was[7] or Tornado.tears(level) < Tornado.tears(level - 1) or Vines.bleeds(level) < Vines.bleeds(level - 1):
			worse.append(level)
	_check(worse.is_empty(), "every single level makes both better (not: %s)" % [worse])
	_check(range(1, 31).all(func(level: int) -> bool: return Tornado.tears(level) >= Vines.bleeds(level) * 1.45) and is_equal_approx(Vines.bleeds(30), 0.08), "the tornado always takes more from a giant than the vines, who take 8 percent at most")
	# in the game: vines at level 1 and at the top
	Progress.owned = {"vine": true, "tornado": true}
	var held := []
	var hurt := []
	var far_ones := []
	for level: int in [1, 30]:
		lofi = await _setup()
		Growth.level = level
		lofi._set_aim(Vector2.RIGHT, true)
		var near := _foe_for_it("wolf", Vector2(260, 0), lofi) as DireWolf
		var far := _foe_for_it("wolf", Vector2(570, 0), lofi) as DireWolf
		var v := Vines.burst(lofi)
		await _frames(35)
		far_ones.append(v.reached.has(far))
		var n := 35
		while near.state == DireWolf.S.HELD and n < 500:
			await physics_frame
			n += 1
		held.append(snappedf(n / 60.0, 0.1))
		hurt.append(40 - near.hp)
		await _frames(70)
	_check(absf(held[0] - 3.0) < 0.35 and absf(held[1] - 5.0) < 0.35 and hurt == [2, 2], "the vines hold a wolf that long, with two blows (%s s, %s)" % [held, hurt])
	_check(far_ones == [false, true], "and reach one at the top level that they don't reach at the first")
	# never two, should the next one ever be ready before the last one is gone (it was, at the top level, until 25 Dec, midday)
	lofi = await _setup()
	Growth.level = 30
	lofi._set_aim(Vector2.RIGHT, true)
	await _press_tornado()
	var first := await _until_it_stands()
	await _frames(60 * 7 + 20)
	_check(is_instance_valid(first) and not first.over and lofi.tornado_ready() < 0.7, "at the top level the next one is ready some seconds after the last one is gone")
	lofi._tornado_wait = 0.0
	await _press_tornado()
	var most := 0
	var second: Tornado = null
	for i in 80:
		await physics_frame
		var stands := get_nodes_in_group("tornado").filter(func(t: Node) -> bool: return not (t as Tornado).over)
		most = maxi(most, stands.size())
		if stands.size() == 1 and (not is_instance_valid(first) or stands[0] != first):
			second = stands[0]
	_check(most == 1 and second != null, "the old one goes as the new one rises: never two")
	# what the pages say
	Growth.level = 1
	Growth.learned = 100
	var page := PauseMenu.new()
	root.add_child(page)
	var rows: Array = page._lofi_rows().filter(func(r: Dictionary) -> bool: return r["name"] in ["Vines", "Tornado"])
	_check(rows.size() == 2 and rows[0]["keys"] == ["~2 x 10"] and rows[1]["keys"] == ["~10 x 10"] and str(rows[0]["text"]).contains("for 3 seconds") and str(rows[0]["text"]).contains("after 10 seconds") and str(rows[1]["text"]).contains("for 6 seconds") and str(rows[1]["text"]).contains("after 40 seconds"),
		"Lofi's page shows today's numbers (%s)" % [rows.map(func(r: Dictionary) -> String: return "%s: %s" % [r["keys"], r["text"]])])
	page.queue_free()
	await _on_road(Vector2(5500, 1650))
	Growth.level = 1
	Growth.learned = 100
	Progress.owned = {"vine": true, "tornado": true}
	var fire: SaveFire = _story().fires.values()[0]
	var sits := FirePage.sit(_story(), fire)
	var up: String = sits.items()[1]["text"]
	_check(up.contains("Vines hold 3.1 seconds, ready after 9.8.") and up.contains("The tornado lasts 6.1 seconds, ready after 39.1."), "and the fire says what the next level brings (%s)" % up)
	Progress.owned = {}
	_check(not str(sits.items()[1]["text"]).contains("ornado") and not str(sits.items()[1]["text"]).contains("ines hold"), "but nothing about what he hasn't bought")
	sits.close()
	Growth.reset()
	Progress.forget()


## With nobody to go after it runs on, off the walls, and stays near him: it never just stands there.
func _test_tornado_roams() -> void:
	print("The tornado: nobody there")
	var lofi := await _setup(620.0)
	Growth.reset()
	Progress.owned = {"tornado": true}
	lofi._set_aim(Vector2.RIGHT, true)
	await _press_tornado()
	var it := await _until_it_stands()
	await _frames(20)
	var way := 0.0
	var stood := 0
	var furthest := 0.0
	var most := -INF
	var was := it.global_position
	for i in 60 * 5:
		await physics_frame
		var d := it.global_position - was
		d.y /= 0.5
		way += d.length()
		stood += int(d.length() < 0.5)
		was = it.global_position
		most = maxf(most, was.x)
		furthest = maxf(furthest, it._off(lofi.global_position))
	_check(way > 700.0 and stood < 25, "it keeps running (%d px in five seconds, still for %d of 300 steps)" % [way, stood])
	_check(most < 582.0 and furthest < 900.0, "never through a wall, never far from him (x %d, wall at 600; %d px at most)" % [most, furthest])
	Progress.owned = {}


## A place by the frozen lake, with its pictures there.
func _by_the_lake(at: Vector2) -> IcePatch:
	var lofi := await _on_road(at)
	for e in _story().encounters:
		e.set_physics_process(false)
	lofi.mouse_enabled = false
	Growth.reset()
	Progress.owned = {"tornado": true}
	var lake := _world.find_child("IceLake", true, false) as IcePatch
	for i in 600:
		if lake.sheet != null:
			break
		await process_frame
	return lake


##.
func _test_tornado_lake() -> void:
	print("The tornado: the frozen lake")
	var lake := await _by_the_lake(Vector2(14150, 1400))
	var lofi := get_first_node_in_group("player") as Lofi
	_check(lake != null and lake.sheet != null and lake.gone.is_empty(), "the lake is whole")
	var them := []
	for p: Vector2 in [Vector2(14290, 1130), Vector2(14400, 1080), Vector2(14250, 1060)]:
		var w := DireWolf.new()
		w.max_hp = 200
		w.target = lofi
		w.run_speed = 1.0
		w.position = p
		lofi.get_parent().add_child(w)
		them.append(w)
	lofi._set_aim(Vector2(0.45, -1).normalized(), true)
	await _press_tornado()
	var it := await _until_it_stands()
	var drowned_in_the_air := false
	var over_water := 0
	var sorts := [0]
	lake.fell_in.connect(func(w: Node2D) -> void: sorts[0] += int(w in them))
	for i in 60 * 5:
		await physics_frame
		if is_instance_valid(it) and not it.over:
			over_water += int(lake.is_water(it.global_position))
			drowned_in_the_air = drowned_in_the_air or them.any(func(w: Variant) -> bool: return not is_instance_valid(w) or int(w.hp) <= 0)
	_check(them.all(_in_it), "it has the three wolves that stood on the ice")
	_check(lake.gone.size() >= 3 and lake.gone.size() < lake.sheet.slabs.size() - 8, "the ice breaks where it passes, not all of it (%d of %d pieces)" % [lake.gone.size(), lake.sheet.slabs.size()])
	_check(over_water > 25 and not drowned_in_the_air and sorts[0] == 0, "open water doesn't stop it, and whom it carries is in the air (%d steps over water)" % over_water)
	it._t = 3.6                                        # everything breaks now, and it ends in the middle of the lake
	it.global_position = lake.box.get_center()
	lake.sheet.slam(lake.box.get_center())
	for i in 60 * 2 + 20:
		await physics_frame
		if is_instance_valid(it) and not it.over:
			it.global_position = lake.box.get_center()
			drowned_in_the_air = drowned_in_the_air or sorts[0] > 0
	_check(is_instance_valid(it) and not it.over and lake.gone.size() == lake.sheet.slabs.size() and not drowned_in_the_air, "all of the lake is open, and they still fly")
	await _frames(100)
	_check(sorts[0] == 3 and them.all(func(w: Variant) -> bool: return not is_instance_valid(w) or int(w.hp) <= 0), "then it drops them, and all three go in (%d)" % sorts[0])
	_check(get_nodes_in_group("enemies").all(func(e: Node) -> bool: return e.get_node_or_null("Whirled") == null), "nobody stays up there")
	_story().things_again()
	await _frames(3)
	_check(lake.gone.is_empty() and lake._walls.get_child_count() == 0, "after a rest it is frozen over")
	Progress.owned = {}
	Progress.forget()


## His own tornado never works against him on the ice.
func _test_tornado_fair_ice() -> void:
	print("The tornado: Lofi on the ice himself")
	var lake := await _by_the_lake(Vector2(14150, 1400))
	var lofi := get_first_node_in_group("player") as Lofi
	var full := lofi.hp
	for i in 300:                                      # (his strikes come a little later)
		if lofi.knows_tornado():
			break
		await process_frame
	lofi.global_position = Vector2(15000, 900)
	var falls := [0]
	lake.fell_in.connect(func(w: Node2D) -> void: falls[0] += int(w == lofi))
	lofi._set_aim(Vector2.RIGHT, true)
	await _press_tornado()
	var it := await _until_it_stands()
	_check(it != null and not lofi.resting, "he makes one on the ice")
	# he runs from piece to piece the way anybody does; the tornado is held right beside him all the time
	var too_soon := []
	var broke := 0
	var stood := {}
	var last := -1
	Input.action_press("move_left")
	for i in 60 * 4:
		await physics_frame
		if not is_instance_valid(it) or it.over:
			break
		it.global_position = lofi.global_position + Vector2(250, 30)
		broke = maxi(broke, lake.gone.size())
		var on: int = lake._piece(lofi.global_position)
		if lofi.resting or on < 0:
			continue
		if on != last:
			last = on
			stood[on] = 0
		stood[on] += 1
		if lake.gone.has(on) and stood[on] < 55:
			too_soon.append([on, stood[on]])
	_release_all()
	_check(broke >= 3, "it breaks the ice right behind him (%d pieces)" % broke)
	_check(too_soon.is_empty(), "but no piece gives way under him before its second is over (%s)" % [too_soon])
	await _frames(200)
	_check(lofi.hp == full, "and it costs him no health, in the water or not (%d falls)" % falls[0])
	# standing still: the ice breaks under his own weight, as always
	lake.again()
	lofi.global_position = Vector2(14600, 900)
	lofi.resting = false
	await _frames(30)
	_check(lake.gone.is_empty() and falls[0] <= 1, "half a second on a piece holds")
	await _frames(400)
	_check(lofi.hp < full, "without a tornado a fall costs him as before (%d of %d)" % [lofi.hp, full])
	Progress.owned = {}
	Progress.forget()


## The crystals in the gully and the frozen gate: the gate only when his own blows could break it.
func _test_tornado_gate() -> void:
	print("The tornado: the frozen gate")
	for holds: bool in [false, true]:                     # (held back he is spoken to there, so that one last)
		var lofi := await _on_road(Vector2(4749, -1330))
		for e in _story().encounters:
			e.set_physics_process(false)
		lofi.mouse_enabled = false
		Growth.reset()
		Progress.owned = {"tornado": true}
		Progress.told = {"begun": true} if holds else {}
		var land := _world.get_child(0).get_node("VillageGate") as Outland
		var ice := (land.tiles[0]["standing"] as Node2D).get_node_or_null("GateIce") as Breakable
		lofi._set_aim(Vector2(0.05, -1).normalized(), true)
		for i in 300:                                  # (his strikes come a little later)
			if lofi.knows_tornado():
				break
			await process_frame
		await _press_tornado()
		_check(await _until_it_stands() != null, "it goes at the gate")
		await _frames(60 * 5)
		if holds:
			_check(ice != null and not ice.is_broken and VillagePath.holds(), "before the chief has spoken the gate stays shut, for the tornado too")
		else:
			_check(ice.is_broken and Progress.opened.has("gate_ice"), "later it breaks the gate's ice by itself")
			lofi._tornado_wait = 0.0
			lofi.global_position = Vector2(5900, -700)
			land.look(lofi.global_position, true)
			await _frames(5)
			var crystal: Breakable = null
			for t in land.tiles:
				if is_instance_valid(t["standing"]):
					for c in (t["standing"] as Node2D).get_children():
						if c is Breakable and c != ice and not (c as Breakable).is_broken:
							crystal = c
			lofi.global_position = crystal.global_position + Vector2(-240, 60)
			lofi._set_aim((crystal.global_position - lofi.global_position).normalized(), true)
			await _press_tornado()
			await _until_it_stands()
			await _frames(80)
			_check(not is_instance_valid(crystal) or crystal.is_broken, "and the crystals in the gully")
	Progress.owned = {}
	Progress.forget()
