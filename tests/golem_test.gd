extends "res://tests/run_tests.gd"
## Lofi's stone golem. His drawings are still being made: everything here goes without them (Golem.blind).
##   godot --headless --fixed-fps 60 --path. --script res://tests/golem_test.gd [-- --only=eyes]


func _run() -> void:
	FirstSteps.live = false
	Shuffle.live = false
	FirstSteps.file = "user://test_first_steps_%d.json" % OS.get_process_id()
	Golem.live = true
	Golem.blind = true
	seed(1)
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.get_slice("=", 1)
	for test: Callable in [_test_golem_shop, _test_golem_comes, _test_golem_eyes, _test_golem_fights, _test_golem_great, _test_golem_road, _test_golem_heals, _test_golem_leaves, _test_golem_falls, _test_golem_follows, _test_golem_mammoth, _test_golem_story,
			_test_golem_survival, _test_golem_first, _test_golem_off]:
		if only == "" or String(test.get_method()).contains(only):
			await test.call()
	print("\n%d passed, %d failed" % [_passes, _failures])
	quit(1 if _failures > 0 else 0)


func _press_golem() -> void:
	Input.action_press("golem")
	await _frames(3)
	Input.action_release("golem")


## He plants his sword, and there somebody stands.
func _until_he_stands(at_most := 300) -> Golem:
	for i in at_most:
		var g := Golem.one(self)
		if g and g.up():
			return g
		await physics_frame
	return null


func _with_golem(level := 1) -> Array:
	var lofi := await _setup()
	lofi.mouse_enabled = false
	Growth.reset()
	Growth.level = level
	lofi.max_hp = Growth.lofi_health(lofi.tuning.max_hp)
	lofi.hp = lofi.max_hp
	Progress.owned = {"golem": true}
	Golem._did = ""
	lofi._set_aim(Vector2.RIGHT, true)
	await _press_golem()
	var g := await _until_he_stands()
	while g and g.doing == Golem.D.ROAR:
		await physics_frame
	return [lofi, g]


func _foe(kind: String, at: Vector2, lofi: Lofi, hp := 400, still := false) -> Node2D:
	var e: Node2D = DireWolf.new() if kind == "wolf" else YetiMob.make(kind)
	e.set("max_hp", hp)
	e.set("target", lofi)
	if still:
		e.set("run_speed", 1.0)
		e.set("walk_speed", 1.0)
		e.set("cooldown", Vector2(99, 99))
	e.position = at
	_world.add_child(e)
	if still:
		e.set("_cool", 99.0)
	return e


func _test_golem_shop() -> void:
	print("The golem: 1,800 mork at the workshop")
	var lofi := await _on_road(Vector2(5500, 1650))
	for e in _story().encounters:
		e.set_physics_process(false)
	await _press_golem()
	await _frames(30)
	_check(lofi.state != Lofi.State.VINE and not lofi.knows_golem() and Golem.one(self) == null and not TouchLayout.shown().has("golem"), "before he has bought it the button does nothing")
	Progress.owned = {}
	Growth.learned = 1799
	var shop := _world.find_child("Trade", true, false) as TalkSpot
	lofi.global_position = (shop.get_parent() as Node2D).global_position + Vector2(-110, 40)
	await _idle(3)
	shop.used.emit()
	await _idle(2)
	var page := PauseMenu.trading as TradePage
	var i: int = page.items().find_custom(func(r: Dictionary) -> bool: return r["name"] == "Hrungnir, the stone golem")
	_check(i == 2 and page.items()[i]["keys"] == ["~1800 mork"] and page.items()[i]["off"], "the merchant sells it after the tornado, for 1,800 mork (the director, 30 Dec: \"make it 1800\"); with 1,799 he can't buy it")
	Growth.learned = 1800
	page.focus = i
	page.activate()
	_check(not Progress.owned.has("golem"), "it asks once")
	page.activate()
	_check(Progress.owned.has("golem") and Growth.learned == 0 and str(page.items()[i]["text"]).contains("Press"), "then it is his, all his mork is gone, and the page says which button it is on")
	page.back()
	await _idle(2)
	Progress.reset()
	_check(not lofi.knows_golem() and Progress.restore() and lofi.knows_golem(), "it is saved")
	_check([InputDevice.key_name("golem"), InputMap.action_get_events("golem").size()] == ["G", 2], "G on the keyboard, and a button on the controller")
	var said := []
	lofi.turned_down.connect(func(why: String) -> void: said.append(why))
	await _press_golem()
	await _frames(40)
	_check(Golem.one(self) == null and said.size() == 1, "in the village he won't come, and Lofi hears it (%s)" % [said])
	for own: Array in [["golem"], ["vine", "golem"], ["tornado", "golem"], ["vine", "tornado", "golem"]]:
		Progress.owned = {}
		for id: String in own:
			Progress.owned[id] = true
		var on: Array = PauseMenu.controls_list().map(func(r: Dictionary) -> String: return r["name"])
		var abilities := on.filter(func(n: String) -> bool: return n in ["Vines", "Tornado", "Hrungnir"])
		_check(abilities.size() == own.size() and abilities[-1] == "Hrungnir" and on.find("Hrungnir") - on.find(abilities[0]) == own.size() - 1, "the controls page names him after the others (%s)" % [abilities])
	TouchLayout.forget()
	var close := []
	for s: Vector2 in [Vector2(1558, 720), Vector2(1280, 720)]:
		var names := TouchLayout.NAMES.filter(func(n: String) -> bool: return n != "move")
		for a: String in names:
			for b: String in names:
				if a < b and TouchLayout.centre(a, s).distance_to(TouchLayout.centre(b, s)) < TouchLayout.radius(a) + TouchLayout.radius(b) + 8.0:
					close.append([a, b])
			if TouchLayout.centre(a, s).y - TouchLayout.radius(a) < 200.0:
				close.append([a, "the map"])
	_check(close.is_empty() and TouchLayout.shown().has("golem"), "a phone has its button, and no two of them touch each other, nor the small map (%s)" % [close])
	Progress.forget()


func _test_golem_comes() -> void:
	print("The golem: Lofi calls him")
	var lofi := await _setup()
	lofi.mouse_enabled = false
	Growth.reset()
	Progress.owned = {"golem": true}
	lofi._set_aim(Vector2.RIGHT, true)
	var waited := lofi._vine_wait
	await _press_golem()
	_check(lofi.state == Lofi.State.VINE, "he plants his sword, as for the vines")
	for i in 90:
		if Golem.one(self):
			break
		await physics_frame
	var g := Golem.one(self)
	_check(g != null and not g.up() and int(g.state) == Lofi.State.DEAD, "somebody climbs out of the ground, and until he stands nobody can go for him")
	_check(get_nodes_in_group("enemies").is_empty() and _world.find_children("*", "Vines", false, false).is_empty() and lofi._vine_wait == waited, "no vines come, and he hasn't used them up")
	var t := 0
	while g and not g.up() and t < 400:
		t += 1
		await physics_frame
	var off := Golem._floor(g.global_position - lofi.global_position).length()
	_check(g.up() and t < 180 and off > 180.0 and off < 260.0, "after %.1f seconds he stands before him, %d px away" % [t / 60.0, off])
	_check(g.hp == 350 and g.max_hp == 350, "with three and a half times Lofi's health (%d)" % g.hp)
	var roars := 0
	while g.doing == Golem.D.ROAR and roars < 200:
		roars += 1
		await physics_frame
	_check(roars > 60 and g.doing == Golem.D.STAND, "he roars before he does anything else (%.1f seconds), and enemies may come for him already" % (roars / 60.0))
	await _frames(40)
	_check(not lofi.can_call_golem() and lofi.golem_ready() == 1.0, "there is only ever one of him")
	_check(g.get_collision_exceptions().has(lofi) and g.collision_layer == 4, "Lofi walks through him, his enemies don't")
	for l: Array in [[1, 60.0], [15, 52.8], [30, 45.0]]:
		_check(absf(lofi.golem_wait(l[0]) - float(l[1])) < 0.1, "at level %d the next one takes %.1f seconds" % [l[0], lofi.golem_wait(l[0])])
	Progress.owned = {}


func _test_golem_eyes() -> void:
	print("The golem: enemies would rather have him")
	var it := await _with_golem()
	var lofi: Lofi = it[0]
	var g: Golem = it[1]
	lofi.invincible = true
	g.set_physics_process(false)                     # (he only stands there, and looks)
	var them := [_foe("wolf", Vector2(700, 100), lofi), _foe("wolf", Vector2(650, -200), lofi), _foe("yeti", Vector2(560, 260), lofi), _foe("shield", Vector2(-420, 160), lofi), _foe("dagger", Vector2(300, 420), lofi)]
	await _frames(40)
	g._draw_eyes()
	var on_him := them.filter(func(e: Node2D) -> bool: return e.get("target") == g).size()
	_check(on_him >= 4, "%d of five go for him" % on_him)
	_check(them.all(func(e: Node2D) -> bool: return Golem.hunts(e, lofi)), "and all of them still count as hunting Lofi")
	var far := _foe("wolf", Vector2(-1900, 0), lofi)
	var close := _foe("yeti", lofi.global_position + Vector2(-60, 0), lofi)
	g.global_position = Vector2(620, 0)
	await _frames(40)
	g._draw_eyes()
	_check(far.get("target") == lofi and close.get("target") == lofi, "somebody far away from him, or right before Lofi's nose, goes for Lofi")
	# Lofi hammers at one of them
	var one: Node2D = them[0]
	_check(one.get("target") == g, "this one is after the golem")
	for i in 10:
		g._on_lofi_hit(one)
	one.set("state", DireWolf.S.CHASE)
	g._draw_eyes()
	_check(one.get("target") == lofi, "until Lofi has hammered at it for a while: then it turns round to him")
	for i in 40:
		g._calm_down(0.2)
	one.set("state", DireWolf.S.CHASE)
	g._draw_eyes()
	_check(one.get("target") == g, "a few seconds later it is after the golem again")
	one.set("state", DireWolf.S.LUNGE)
	g._mad[one.get_instance_id()] = true
	g._draw_eyes()
	_check(one.get("target") == g, "nobody changes his mind in the middle of a leap")
	var asleep := _foe("wolf", Vector2(700, -60), lofi)
	asleep.set("target", null)
	await _frames(40)
	g._draw_eyes()
	_check(asleep.get("target") == null, "whoever hasn't noticed them yet is left alone")
	g.fall()
	_check(them.all(func(e: Node2D) -> bool: return e.get("target") == lofi), "and when he falls they are all after Lofi")
	Progress.owned = {}


func _test_golem_fights() -> void:
	print("The golem: his four blows")
	var it := await _with_golem()
	var lofi: Lofi = it[0]
	var g: Golem = it[1]
	lofi.invincible = true
	g._great = 999.0
	var foes := [_foe("yeti", Vector2(520, 0), lofi, 900, true), _foe("wolf", Vector2(560, 70), lofi, 900, true)]
	var moves := []
	var worth := 0
	var was := 99.0
	for i in 60 * 24:
		await physics_frame
		g.hp = g.max_hp
		if g.doing == Golem.D.BLOW:
			if g._clip < was:
				moves.append(g._move)
			was = g._clip
		else:
			was = 99.0
	for e in foes:
		worth += int(e.get("max_hp")) - int(e.get("hp"))
	_check(moves.slice(0, 4) == ["blow_1", "blow_2", "blow_3", "blow_4"] and moves.size() >= 12, "one after the other, the slam last, and from the beginning again (%s)" % [moves.slice(0, 6)])
	_check(g.struck > moves.size(), "they meet whoever stands there, more than one at a time (%d blows met %d times)" % [moves.size(), g.struck])
	var each := 24.0 / moves.size()
	_check(each > 0.9 and each < 1.7, "one of them takes %.2f seconds" % each)
	# what they are worth: one and a half of Lofi's light blow, the slam three times that
	var dummy := await _with_golem()
	g = dummy[1]
	lofi = dummy[0]
	lofi.invincible = true
	var mob := _foe("yeti", g.global_position + Vector2(190, 0), lofi, 4000, true)
	g.set_physics_process(false)
	await _frames(40)
	mob.global_position = g.global_position + Vector2(190, 0)
	var took := []
	for i in 40:
		g._yaw = 0.0
		g._move = "blow_%d" % (i % 4 + 1)
		g._had = {}
		var before := int(mob.get("hp"))
		g._strike_all(g._in_blow, float(Golem.MOVES[g._move]["worth"]), 1.0)
		took.append(before - int(mob.get("hp")))
	var sum := 0
	for n: int in took:
		sum += n
	_check(absf(sum - 40 * 1.5 * (1.0 + 1.0 + 1.0 + 3.0) / 4.0) <= 1.0, "together they are worth one and a half times Lofi's, the slam three times that (%s ...)" % [took.slice(0, 8)])
	_check(took[3] >= 4, "his slam knocks them down")
	mob.global_position = g.global_position + Vector2(-260, 0)
	_check(["blow_1", "blow_2", "blow_4"].all(func(m: String) -> bool:
		g._move = m
		return not g._in_blow(g._to(mob))), "nobody behind his back is hit")
	# nobody left in the middle of the four: back to standing, and the next time from the first blow on (every blow begins as the last one ended)
	g.set_physics_process(true)
	mob.global_position = g.global_position + Vector2(200, 0)
	g._stand()
	g._rest = 0.0
	g._combo = 0
	var saw: Array[String] = []
	for i in 60 * 9:
		await physics_frame
		if g.doing == Golem.D.BLOW and (saw.is_empty() or saw[-1] != g._move):
			saw.append(g._move)
			if saw == ["blow_1", "blow_2"]:
				mob.global_position = g.global_position + Vector2(620, 0)
			elif saw.size() == 3:
				mob.global_position = g.global_position + Vector2(200, 0)
	_check(saw.slice(0, 4) == ["blow_1", "blow_2", "back_2", "blow_1"], "whoever gets away in the middle of it: he goes back to standing and begins again with the first (%s)" % [saw.slice(0, 5)])
	# something solid between them, and somebody near enough to bite him over it (30 Dec, a film: he stood beside the ring of a fire for half a minute and let a wolf bite him)
	it = await _with_golem()
	lofi = it[0]
	g = it[1]
	lofi.invincible = true
	g._great = 999.0
	var ring := StaticBody2D.new()
	ring.collision_layer = 1
	var c := CollisionShape2D.new()
	c.shape = RectangleShape2D.new()
	(c.shape as RectangleShape2D).size = Vector2(70, 260)
	ring.add_child(c)
	ring.position = g.global_position + Vector2(105, 0)
	_world.add_child(ring)
	var wolf := _foe("wolf", ring.position + Vector2(100, 0), lofi, 900, true)
	var over := 0
	while over < 240 and int(wolf.get("hp")) == 900:
		over += 1
		await physics_frame
	_check(over < 240 and g.global_position.x < ring.position.x, "over the ring of a fire he reaches whoever is near (after %.1f seconds)" % (over / 60.0))
	_check(not g._sees(_foe("wolf", g.global_position + Vector2(420, 0), lofi, 900, true)), "but nobody far behind it")
	Progress.owned = {}


func _test_golem_great() -> void:
	print("The golem: the beam and the road of spikes")
	var it := await _with_golem()
	var lofi: Lofi = it[0]
	var g: Golem = it[1]
	lofi.invincible = true
	var foes := [_foe("yeti", Vector2(560, 0), lofi, 900, true), _foe("wolf", Vector2(700, 40), lofi, 900, true), _foe("wolf", Vector2(820, -20), lofi, 900, true)]
	var began := {}
	var order := []
	var between := []
	var last := ""
	var t := 0
	Golem.tally.clear()
	for i in 60 * 60:
		await physics_frame
		t += 1
		g.hp = g.max_hp
		if lofi.global_position.distance_to(g.global_position) > 500.0:      # (his blows drive these three away, and nobody of them walks: Lofi goes along, as a player does)
			lofi.global_position = g.global_position - Vector2(230, 0)
		if g.doing == Golem.D.BLOW and g._move in Golem.GREAT and (last != g._move):
			if not began.has(g._move):
				began[g._move] = []
			began[g._move].append(t / 60.0)
			order.append(g._move)
			between.append(range(1, 5).reduce(func(n: int, k: int) -> int: return n + int(Golem.tally.get("blow_%d" % k, 0)), 0))
			var line := 0
			for e: Node2D in foes:                    # in a row before him
				e.global_position = g.global_position + Golem._screen(g._to(foes[0]).normalized()) * (220.0 + 200.0 * line)
				line += 1
		last = g._move if g.doing == Golem.D.BLOW else ""
	var all: Array = began.get("beam", []) + began.get("great_slam", [])
	all.sort()
	var gaps := range(1, all.size()).map(func(k: int) -> float: return all[k] - all[k - 1])
	_check(began.size() == 2 and all.size() >= 3 and gaps.all(func(s: float) -> bool: return s >= Golem.GREAT_EVERY), "both of them come, at least twelve seconds apart (%s)" % [gaps.map(func(s: float) -> String: return "%.1f" % s)])
	_check(range(1, order.size()).all(func(k: int) -> bool: return order[k] != order[k - 1]), "by turns (%s)" % [order])
	var hurt := foes.map(func(e: Node2D) -> int: return int(e.get("hp")))
	_check(range(1, between.size()).all(func(k: int) -> bool: return between[k] - between[k - 1] >= Golem.PLAIN), "and always with four of his own blows or more in between (after %s of them)" % [between])
	Golem.GREAT_EVERY = 1.0                                        # (however short the wait: with &great=3 he had stopped using his fists)
	Golem.tally.clear()
	for i in 60 * 25:
		await physics_frame
		g.hp = g.max_hp
		if g.doing == Golem.D.BLOW and g._move in Golem.GREAT and g._clip < 0.05:
			var line := 0
			for e: Node2D in foes:
				e.set("hp", 900)
				e.global_position = g.global_position + Golem._screen(g._to(foes[0]).normalized()) * (220.0 + 200.0 * line)
				line += 1
	Golem.GREAT_EVERY = 12.0
	var plain: int = range(1, 5).reduce(func(n: int, k: int) -> int: return n + int(Golem.tally.get("blow_%d" % k, 0)), 0)
	var beams := int(Golem.tally.get("beam", 0))
	var slams := int(Golem.tally.get("great_slam", 0))
	_check(beams + slams >= 2 and absi(beams - slams) <= 1 and plain >= 4 * (beams + slams - 1), "also when he hardly has to wait (%d blows, %d beams, %d slams)" % [plain, beams, slams])
	_check(hurt.all(func(n: int) -> bool: return n < 880), "all three in a row are hurt (%s left of 900)" % [hurt])
	# reach
	g.set_physics_process(false)
	g._yaw = 0.0
	g._far = Golem.BEAM_LONG
	_check(g._in_beam(Vector2(1460, 0)) and not g._in_beam(Vector2(1580, 0)) and not g._in_beam(Vector2(300, 110)) and not g._in_beam(Vector2(-60, 0)), "the beam goes straight ahead, eight metres far")
	g._fists = g.global_position + Vector2(166, 0)
	g._way = Vector2.RIGHT
	_check(g._in_road(Vector2(700, 280), 9.0) and not g._in_road(Vector2(700, 460), 9.0) and not g._in_road(Vector2(420, 280), 9.0) and not g._in_road(Vector2(-160, 0), 9.0), "the road gets wide, up to nearly two metres to each side")
	_check(g._in_road(Vector2(1200, 0), 9.0) and not g._in_road(Vector2(1200, 0), 3.0) and g._in_road(Vector2(330, 0), 0.0) and not g._in_road(Vector2(1500, 0), 9.0), "and more than six metres long, the far end comes last")
	# among trees there is no room for the road: he goes on with his fists, and only after a long time it is the beam's turn once more
	g.prey = foes[0]
	foes[0].global_position = g.global_position + Vector2(400, 0)
	foes[1].global_position = g.global_position + Vector2(480, 40)
	foes[2].global_position = g.global_position + Vector2(520, -30)
	await _frames(2)
	g._great = 0.0
	g._combo = 0
	g._did = "beam"
	g._plain = 3
	var too_soon: String = g._next(Vector2(400, 0))
	g._plain = 4
	var free_way: String = g._next(Vector2(400, 0))
	var tree := StaticBody2D.new()
	tree.collision_layer = 1
	var trunk := CollisionShape2D.new()
	trunk.shape = CircleShape2D.new()
	(trunk.shape as CircleShape2D).radius = 50.0
	tree.add_child(trunk)
	tree.position = g.global_position + Vector2(800, 0)
	_world.add_child(tree)
	await _frames(2)
	var blocked: String = g._next(Vector2(400, 0))
	g._great = -36.1
	_check(too_soon == "blow_1" and free_way == "great_slam" and blocked == "blow_1" and g._next(Vector2(400, 0)) == "beam", "with a tree in the way of the road he goes on with his fists, and burns the beam again only after a long time")
	g._great = 0.0
	g._did = "great_slam"
	tree.free()
	# a single wolf is not worth it
	for e: Node2D in foes:
		e.free()
	var alone := _foe("wolf", g.global_position + Vector2(300, 0), lofi, 900, true)
	await _frames(40)
	g.prey = alone
	var at_once := g._worth_it(g._to(alone))
	g._great = -3.1
	_check(not at_once and g._worth_it(g._to(alone)), "for one wolf alone he does neither, unless it has been his turn for a while")
	g._great = 0.0
	# the beam goes to where they are
	var second := _foe("wolf", g.global_position + Vector2(1200, 40), lofi, 900, true)
	await _frames(60)                                              # (it fades in first)
	var put := func(one: Vector2, other: Vector2, runs := 0.0) -> void:
		alone.global_position = g.global_position + one
		second.global_position = g.global_position + other
		alone.set("velocity", -one.normalized() * runs)
		second.set("velocity", -other.normalized() * runs)
		for e: Node2D in [alone, second]:
			e.set("run_speed", maxf(runs, 1.0))
	for e: Node2D in [alone, second]:
		e.set_physics_process(false)
	g._yaw = 0.0
	g.prey = alone
	put.call(Vector2(300, 0), Vector2(420, 10))
	var close: float = g._how_far()
	put.call(Vector2(900, 0), Vector2(1250, 20))
	var far: float = g._how_far()
	_check(close > 400.0 and close < 480.0 and far > 1230.0 and far < 1310.0, "near ones: it is short, far ones: it is long (%d and %d px)" % [close, far])
	put.call(Vector2(1000, 0), Vector2(200, 480))
	_check(g._from_afar() == Vector2.ZERO, "from afar not for a single one ...")
	put.call(Vector2(1000, 0), Vector2(1250, 20))
	_check(g._from_afar().x > 900.0, "... but for two in one line")
	put.call(Vector2(900, 0), Vector2(1000, 20), 540.0)
	var early := g._from_afar()
	alone.set("velocity", Vector2.ZERO)
	second.set("velocity", Vector2.ZERO)
	_check(early == Vector2.ZERO and g._from_afar() == Vector2.ZERO, "if they run they will be here before it fires, also if they haven't begun to run yet: his fists wait for them")
	put.call(Vector2(1300, 0), Vector2(1450, 20), 540.0)
	var faint: Array[bool] = []
	for a: float in [1.0, 0.3]:                                    # (whoever comes in fades in; when it fires he will be there)
		alone.look.modulate.a = a
		faint.append(g._from_afar().x > 1200.0)
	alone.look.modulate.a = 1.0
	_check(faint == [true, true], "from further away it still catches them on their way, also those who have only just come in")
	put.call(Vector2(1000, 0), Vector2(250, 0))
	_check(g._from_afar() == Vector2.ZERO, "and not while somebody stands before him")
	put.call(Vector2(0, -240), Vector2(700, 0))
	var third := _foe("yeti", g.global_position + Vector2(900, 10), lofi, 900, true)
	await _frames(60)
	third.set_physics_process(false)
	third.global_position = g.global_position + Vector2(900, 10)
	_check(g._line_up(0.0)[0] in [second, third] and g._line_up(0.0)[1] == 2, "he turns to where most of them stand")
	# the whole of it, by himself: he doesn't walk up to them
	alone.set("hp", 0)
	for e: Node2D in [second, third]:
		e.set("hp", 900)
	second.global_position = g.global_position + Vector2(1000, 0)
	third.global_position = g.global_position + Vector2(1150, 15)
	lofi.global_position = g.global_position + Vector2(-230, 0)
	var stood := g.global_position
	g._great = 0.0
	g._plain = 4
	g._did = "great_slam"
	g._stand()
	g.set_physics_process(true)
	for i in 60 * 5:
		await physics_frame
	_check(int(second.get("hp")) < 900 and int(third.get("hp")) < 900 and g._did == "beam" and g.global_position.distance_to(stood) < 60.0, "six metres off they are hit, and he stays where he is (%d and %d left of 900)" % [second.get("hp"), third.get("hp")])
	Progress.owned = {}


class Undrawn extends BeastView:
	func has(_m: String) -> bool:
		return false


## The road of spikes itself (golem_road.gd), with its pictures.
func _test_golem_road() -> void:
	print("The golem: the road of spikes, stone by stone")
	var lofi := await _setup()
	lofi.mouse_enabled = false
	lofi.global_position = Vector2(560, -150)
	var before := _world.get_child_count()
	var r: Node2D = Golem.ROAD.begin(_world)
	_check(r != null and not r.visible, "his leap begins: it is made ready, and nobody sees it")
	await _idle(6)
	_check(r.rocks.size() >= 60 and r.rocks.size() < 154, "a few rocks in every frame (%d after six)" % r.rocks.size())
	# something solid stands to the right of its way
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	var shape := CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	(shape.shape as CircleShape2D).radius = 60.0
	wall.add_child(shape)
	wall.position = Vector2(520, 150)
	_world.add_child(wall)
	await _frames(2)
	r.aim(Vector2.ZERO, Vector2.RIGHT)
	await _idle(6)
	var here: Array = r.rocks.filter(func(q: Array) -> bool: return (q[0] as Node2D).visible)
	_check(r.rocks.size() == 154 and here.size() > 90 and here.size() < 150, "154 rocks, and none of them behind the wall (%d stand)" % here.size())
	_check(here.all(func(q: Array) -> bool: return float(q[1][2]) <= r._free_at(q[1][1], q[1][2])) and r.lanes[0] == 99.0 and r.lanes[4] < 4.0, "on his left, where nothing stands, it goes to its end (free: %s)" % [r.lanes.map(func(f: float) -> float: return snappedf(f, 0.1))])
	var far: Array = here.map(func(q: Array) -> float: return (q[0] as Node2D).position.x)
	_check(float(far.max()) > 900.0 and float(far.min()) > 0.0, "more than six metres to its last point (%d px)" % int(far.max()))
	_check(not r.is_open() and not r.visible, "as long as his fists are in the air nothing happens")
	r.burst()
	await _idle(24)
	_check(r.is_open() and r.visible and r.now > 7.0, "then it tears open in a third of a second")
	var seen: int = r._lines.filter(func(l: Node) -> bool: return (l as CanvasItem).visible).size()
	_check(seen >= 1, "Lofi stands behind a rock: his outline shows (%d lines)" % seen)
	lofi.global_position = Vector2(560, 700)
	await _idle(3)
	_check(r._lines.all(func(l: Node) -> bool: return not (l as CanvasItem).visible), "in front of it there is none")
	await _idle(60 * 2)
	_check(r._to_break.is_empty() and r.rocks.filter(func(q: Array) -> bool: return (q[0] as Node).get_children().any(func(c: Node) -> bool: return c.name != "Outline")).size() > 30, "while it stands the pieces are made that it breaks into")
	await _idle(60 * 2)
	_check(not is_instance_valid(r) and _world.get_child_count() <= before + 1, "after four seconds nothing of it is left")
	# he falls in the middle of his leap
	var it := await _with_golem()
	var g: Golem = it[1]
	g.view = Undrawn.new()                                       # (only so that he believes he is drawn)
	g._begin("great_slam", Vector2(400, 0))
	var his: Node2D = g.road
	g.view.free()
	g.view = null
	await _frames(20)
	var was := is_instance_valid(his) and g.doing == Golem.D.BLOW
	g.fall()
	await _idle(3)
	_check(was and not is_instance_valid(his), "when he falls in the middle of his leap no road comes")
	Progress.owned = {}


func _test_golem_heals() -> void:
	print("The golem: he recovers when nobody fights them")
	var it := await _with_golem()
	var lofi: Lofi = it[0]
	var g: Golem = it[1]
	g.take_hit(200, g.global_position, Vector2.RIGHT)
	_check(g.hp == g.max_hp - 140 and g.calm == 0.0, "he is hurt (%d of %d)" % [g.hp, g.max_hp])
	lofi.hp = 40
	lofi.calm = 0.0
	await _frames(60 * 3 + 40)
	_check(g.hp == g.max_hp - 140 and lofi.hp == 40, "for four seconds nothing happens")
	await _frames(60 * 5 + 20)
	var share := float(g.hp - (g.max_hp - 140)) / g.max_hp
	_check(absf(share - 0.10) < 0.012 and absf(share - float(lofi.hp - 40) / lofi.max_hp) < 0.012, "then two hundredths of his health a second, just like Lofi (%.3f in five seconds)" % share)
	_check(g.aura._pool_is > 0.3 and g.aura.visible, "in the same green light")
	# somebody is after them
	var foe := _foe("wolf", Vector2(1100, 0), lofi, 900, true)
	await _frames(30)
	var had := g.hp
	await _frames(60 * 5)
	_check(g.hp <= had, "with somebody after them he doesn't recover")
	# whom he beats gives him nothing; Lofi gets his share, as always
	g.set_physics_process(false)
	had = g.hp
	var his := lofi.hp
	foe.call("take_hit", 5000, g.global_position, Vector2.RIGHT)
	await _frames(80)
	_check(g.hp == had and lofi.hp > his, "whoever is beaten gives him nothing, only Lofi")
	g.set_physics_process(true)
	await _frames(60 * 40)
	_check(g.hp == g.max_hp, "in the end he is whole, and no more than that")
	Progress.owned = {}


func _test_golem_leaves() -> void:
	print("The golem: Lofi sends him away, and he rests")
	var it := await _with_golem()
	var lofi: Lofi = it[0]
	var g: Golem = it[1]
	lofi.invincible = true
	g._great = 999.0
	var foe := _foe("wolf", Vector2(560, 0), lofi, 4000, true)
	var t := 0
	while (g.doing != Golem.D.BLOW or g._clip < 0.4) and t < 400:
		t += 1
		await physics_frame
	g.hp = 100
	await _press_golem()
	_check(g._leaves and g.doing == Golem.D.BLOW and lofi.state != Lofi.State.VINE, "the same button: he ends the blow he is in, and Lofi can go on with whatever he does")
	t = 0
	while Golem.one(self) != null and t < 400:
		t += 1
		await physics_frame
	_check(t < 210 and Golem.one(self) == null and foe.get("target") == lofi, "then he goes into the ground (after %.1f seconds), and they are after Lofi" % (t / 60.0))
	var had := lofi.golem_life
	_check(absf(had - 100.0 / 350.0) < 0.05 and lofi.golem_ready() < 0.1 and not lofi.can_call_golem() and lofi.golem_about(), "he keeps the health he had (%.2f of it)" % had)
	await _frames(186)
	_check(lofi.golem_ready() == 1.0 and lofi.can_call_golem(), "after three seconds he can be called again")
	var each := (lofi.golem_life - had) / 3.1
	_check(absf(each - Golem.RESTS) < 0.004 and Golem.RESTS >= 2.0 * float(lofi.tuning.calm_heal), "in the ground he recovers twice as fast as beside Lofi, also while Lofi fights (%.3f of it a second)" % each)
	var share := lofi.golem_life
	await _press_golem()
	t = 0
	while (Golem.one(self) == null or not Golem.one(self).up()) and t < 400:
		t += 1
		await physics_frame
	g = Golem.one(self)
	_check(g != null and g.doing != Golem.D.ROAR and t < 160 and g.hp > 350.0 * share and g.hp < 350.0 * (share + 0.12), "he comes back quicker and without a roar (%.1f seconds), with %d of 350" % [t / 60.0, g.hp if g else 0])
	await _press_golem()
	await _frames(60 * 3)
	_check(Golem.one(self) == null, "away again")
	await _frames(60 * 25)
	_check(lofi.golem_life == 1.0 and not lofi.golem_about(), "in the end he is whole, and no more than that")
	lofi.golem_life = 0.3
	Golem.with_him(lofi, true)
	_check(lofi.golem_life == 1.0 and lofi.golem_ready() == 1.0, "a rest at a fire makes him whole there, too")
	# whoever falls has to be waited for as before, and the next one is whole and roars
	await _press_golem()
	g = await _until_he_stands()
	_check(g.doing == Golem.D.STAND and g.hp == g.max_hp, "(he had only rested)")
	g.fall()
	_check(lofi.golem_ready() < 0.05 and lofi._golem_wait > 58.0 and lofi.golem_life == 1.0, "but when he falls it takes a minute")
	Progress.owned = {}


func _test_golem_falls() -> void:
	print("The golem: what gets through to him, and his end")
	var it := await _with_golem(15)
	var lofi: Lofi = it[0]
	var g: Golem = it[1]
	_check(g.max_hp == roundi(lofi.max_hp * 3.5) and lofi.max_hp == 268, "at level 15 he has %d, Lofi %d" % [g.max_hp, lofi.max_hp])
	for i in 100:
		g.take_hit(3, g.global_position + Vector2(50, 0), Vector2.LEFT)
	_check(g.max_hp - g.hp == 210, "seven tenths of every blow get through his stone (%d of 300)" % (g.max_hp - g.hp))
	# a real yeti and real wolves get him down; meanwhile Lofi doesn't heal, and nobody forgets him
	Growth.level = 1
	var wolves := [_foe("wolf", Vector2(620, 0), lofi, 4000), _foe("wolf", Vector2(500, 200), lofi, 4000), _foe("yeti", Vector2(420, -180), lofi, 4000)]
	lofi.hp = 100
	lofi.invincible = true
	var before := g.hp
	await _frames(60 * 9)
	_check(before - g.hp > 20, "they do hurt him (%d in nine seconds)" % (before - g.hp))
	_check(lofi.hp == 100, "Lofi gets no health back while they fight his golem")
	var knows := [false]
	g.fell.connect(func() -> void: knows[0] = true)
	g.hp = 1
	g._sore = 0.0
	g.take_hit(5, g.global_position, Vector2.RIGHT)
	_check(knows[0] and not g.up() and Golem.one(self) == null and int(g.state) == Lofi.State.DEAD, "he falls apart")
	await _frames(30)
	_check(wolves.all(func(e: Node2D) -> bool: return e.get("target") == lofi), "and they are after Lofi")
	_check(lofi._golem_wait > 58.0 and lofi.golem_ready() < 0.05, "the next one takes a minute (%.1f)" % lofi._golem_wait)
	await _press_golem()
	await _frames(60)
	_check(Golem.one(self) == null, "until then the button does nothing")
	await _frames(60 * 6)
	_check(not is_instance_valid(g), "his stones are gone after a while")
	lofi._golem_wait = 0.0
	for e: Node2D in wolves:
		e.free()
	lofi.invincible = false
	await _press_golem()
	var next := await _until_he_stands()
	_check(next != null, "then he can call the next one")
	lofi.hp = 1
	lofi._invuln = 0.0
	lofi.take_hit(50, Vector2.ZERO, Vector2.LEFT)
	await _frames(4)
	_check(next.doing == Golem.D.FALL, "when Lofi falls, he falls with him")
	Engine.time_scale = 1.0
	Progress.owned = {}


func _test_golem_follows() -> void:
	print("The golem: with Lofi")
	var it := await _with_golem()
	var lofi: Lofi = it[0]
	var g: Golem = it[1]
	Input.action_press("move_left")
	var most := 0.0
	for i in 60 * 6:
		await physics_frame
		most = maxf(most, Golem._floor(g.global_position - lofi.global_position).length())
	Input.action_release("move_left")
	_check(most < 1000.0 and g.doing == Golem.D.STAND, "he keeps up with him when he runs (never more than %d px behind)" % most)
	await _frames(120)
	var off := Golem._floor(g.global_position - lofi.global_position).length()
	var at := g.global_position
	await _frames(60)
	_check(off < Golem.FOLLOWS and off > 90.0 and g.global_position.distance_to(at) < 4.0, "and then stands near him, %d px away" % off)
	lofi.global_position += Vector2(4000, 0)
	var t := 0
	while t < 400 and (g.global_position.distance_to(lofi.global_position) > 400.0 or not g.up()):
		t += 1
		await physics_frame
	_check(t < 300 and g.up(), "left far behind, he goes into the ground and is beside him again after %.1f seconds" % (t / 60.0))
	var hurt := g.max_hp - 40
	g.hp = hurt
	lofi.global_position += Vector2(4000, 0)
	await _frames(240)
	_check(g.hp == hurt, "that doesn't heal him")
	Progress.owned = {}
	# a wall between them
	lofi = await _setup(400.0)
	lofi.mouse_enabled = false
	Growth.reset()
	Progress.owned = {"golem": true}
	lofi.global_position = Vector2(330, 0)
	lofi._set_aim(Vector2.RIGHT, true)
	await _press_golem()
	g = await _until_he_stands()
	_check(g.global_position.x < 380.0, "he never comes up behind a wall (%s)" % g.global_position.round())
	Progress.owned = {}


func _test_golem_mammoth() -> void:
	print("The golem: the mammoth")
	var it := await _with_golem(15)
	var lofi: Lofi = it[0]
	var g: Golem = it[1]
	lofi.global_position = Vector2(-300, 60)
	var m := Mammoth.new()
	m.target = lofi
	m.position = Vector2(1100, 0)
	_world.add_child(m)
	m.begin(true)
	m._cool = 0.6
	await _frames(20)
	_check(m.target == g, "it goes for him")
	var life := m.hp
	var his := g.hp
	var saw := {}
	var lost := 0
	var down := -1.0
	lofi.invincible = true
	for i in 60 * 30:
		var before := g.hp
		await physics_frame
		lofi.hp = lofi.max_hp
		lost += maxi(before - g.hp, 0)
		g.hp = maxi(g.hp, 300)
		saw[m.state] = true
		if down < 0.0 and m.hp <= 0:
			down = i / 60.0
	_check(life - m.hp >= 10, "he hurts it (%d of %d in half a minute)" % [life - m.hp, life])
	_check(lost >= 10, "and it hurts him (%d of %d; it was down after %.0f s)" % [lost, his, down])
	_check(saw.size() >= 4, "it does all it can do")
	# a charge that is meant for the golem meets Lofi, too, if he stands in the way
	for v in [0, 1]:
		it = await _with_golem(15)
		lofi = it[0]
		g = it[1]
		g.set_physics_process(false)
		g.global_position = Vector2(200, 0)
		m = Mammoth.new()
		m.target = g
		m.position = Vector2(1900, 0)
		_world.add_child(m)
		m.begin(true)
		m.face(Vector2.LEFT)
		lofi.global_position = Vector2(-60, 0) if v == 0 else Vector2(-60, 900)       # (behind him: the blow that meets Lofi stops the mammoth, because the picture stands still for a moment)
		lofi.hp = lofi.max_hp
		g.hp = g.max_hp
		m._begin("run")
		for i in 60 * 5:
			await physics_frame
			if m.state == Mammoth.S.SKID:
				break
		_check((lofi.hp < lofi.max_hp) == (v == 0) and g.hp < g.max_hp, ["Lofi stands in the way of a charge at his golem: it hits both of them", "Lofi stands aside: only the golem is hit"][v])
	# falling ice
	it = await _with_golem(15)
	lofi = it[0]
	g = it[1]
	g.set_physics_process(false)
	IceFall.drop(_world, g.global_position, 0.0, 0.3, lofi, 10)
	await _frames(40)
	_check(g.max_hp - g.hp == 7 and lofi.hp == lofi.max_hp, "a piece of ice that comes down on him hurts him, not Lofi")
	Progress.owned = {}


func _test_golem_story() -> void:
	print("The golem: fires, travel, the village")
	var lofi := await _on_road(Vector2(9000, 1200))
	var story := _story()
	for e in story.encounters:
		e._leave()
		e.set_physics_process(false)
	Growth.reset()
	Progress.owned = {"golem": true}
	await _frames(2)
	await _press_golem()
	var g := await _until_he_stands()
	_check(g != null, "on the road he comes")
	if g == null:
		return
	# no slam on a lake
	var lakes := get_nodes_in_group("ice").filter(func(i: Node) -> bool: return i is IcePatch and (i as IcePatch).ice.size() > 2)
	var road: GDScript = Golem.ROAD
	var shut := lakes.filter(func(i: IcePatch) -> bool: return road.on_lake(self, i.box.get_center()) and range(8).all(func(k: int) -> bool: return not road.has_room(_world, i.box.get_center(), Vector2.from_angle(TAU * k / 8.0))))
	_check(lakes.size() >= 2 and shut.size() == lakes.size(), "on none of the %d lakes he lets the ground tear open" % lakes.size())
	var big: IcePatch = lakes.reduce(func(a: IcePatch, b: IcePatch) -> IcePatch: return a if a.box.get_area() > b.box.get_area() else b)
	var bank := Vector2(big.box.position.x - 320.0, big.box.get_center().y)
	var there_: Array = road.look(_world, bank, Vector2.RIGHT, 186.0 * road.SIZE)
	_check(not road.on_lake(self, bank) and float(there_[2]) < 4.0 and not road.has_room(_world, bank, Vector2.RIGHT), "and from the bank it only goes as far as the ice (%.1f m)" % (float(there_[2]) * road.SIZE))
	_check(is_equal_approx(story.room.company, Golem.COMPANY), "and the camera sits a little further back")
	var wolf := _foe("wolf", g.global_position + Vector2(500, 0), lofi, 4000, true)
	var there: Encounter = story.encounters[0]
	there.living = [wolf] as Array[Node2D]
	there.awake = true
	wolf.set("target", g)
	wolf.global_position = lofi.global_position + Vector2(300, 0)
	_check(story.hunted() and not story.can_save(), "as long as somebody fights him Lofi can't rest or save")
	there.awake = false
	there.living = [] as Array[Node2D]
	wolf.free()
	g.hp = 40
	Growth.level = 2
	story.grow()
	_check(g.max_hp == Golem.health(lofi.max_hp) and g.hp == 40 + g.max_hp - 350, "he grows with Lofi and keeps his wounds (%d of %d)" % [g.hp, g.max_hp])
	var fire: SaveFire = story.fires.values().filter(func(f: SaveFire) -> bool: return not Encounter.VILLAGE.has_point(f.stand))[0]
	await story.rest(fire)
	await _frames(4)
	_check(g.hp == g.max_hp and g.global_position.distance_to(lofi.global_position) < 420.0 and g.up(), "a rest makes him whole, and he stands with him at the fire")
	g.hp = 50
	await story._travel(lofi.global_position + Vector2(2600, 0), lofi.global_position, "There")
	_check(g.hp == 50 and g.global_position.distance_to(lofi.global_position) < 420.0, "he travels with him, as hurt as he is")
	# into the village
	var at := g.global_position
	lofi.global_position = Vector2(4300, 2300)
	await _frames(200)
	_check(g.up() and g.global_position.distance_to(at) < 700.0 and not Encounter.VILLAGE.has_point(g.global_position), "he stays outside the village")
	lofi.global_position = Vector2(9000, 1200)
	await _frames(400)
	_check(g.global_position.distance_to(lofi.global_position) < 700.0, "and is with him again when he comes out")
	g.fall()
	_check(is_equal_approx(story.room.company, 1.0), "when he has fallen the camera comes back")
	_check(lofi._golem_wait > 30.0, "Lofi has to wait")
	await story.rest(fire)
	_check(lofi._golem_wait == 0.0, "but not after a rest")
	Progress.forget()
	Growth.reset()


func _test_golem_survival() -> void:
	print("The golem: in the canyon")
	_release_all()
	Engine.time_scale = 1.0
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	Progress.file = "user://test_progress_%d.json" % OS.get_process_id()
	Progress.reset()
	Progress.owned = {"golem": true}
	Growth.level = 6
	Progress.save()
	Progress.reset()
	var surv: Survival = load("res://scenes/survival/Survival.tscn").instantiate()
	_world.add_child(surv)
	await _frames(3)
	var lofi := surv.lofi
	lofi.mouse_enabled = false
	_check(lofi.knows_golem(), "what he has bought in the story he has here too")
	for i in 600:
		await physics_frame
		if surv.lit and not lofi.resting:
			break
	await _press_golem()
	var g := await _until_he_stands()
	_check(g != null and surv.alive() == get_nodes_in_group("enemies").size(), "he comes, and doesn't count as one of the enemies")
	var out := 0
	var on_him := 0
	var all := 0
	lofi.invincible = true                             # Lofi does nothing at all: his golem fights
	for i in 60 * 75:
		await physics_frame
		lofi.hp = lofi.max_hp
		g.hp = g.max_hp
		for e: Node2D in get_nodes_in_group("enemies"):
			all += 1
			on_him += int(e.get("target") == g)
		out += int(surv._beyond(g.global_position))      # (it asks twice: the engine's own answer is wrong now and then, 30 Dec: once in 75 seconds, in the middle of the canyon)
	_check(surv.kills >= 5 and surv.cleared >= 1, "alone he beats %d of them in 75 seconds (%d waves)" % [surv.kills, surv.cleared])
	_check(on_him > all * 0.7, "most of the time they are after him (%d%%)" % roundi(100.0 * on_him / maxi(all, 1)))
	_check(out == 0, "he never leaves the canyon")
	_check(surv.score >= surv.kills * 100, "and what he beats counts (%d points)" % surv.score)
	Progress.forget()
	Growth.reset()


## In the browser his drawings are unpacked page by page while somebody plays. Those he climbs out and stands in come first and go past everybody who waits, else he could only be called after
## half a minute (30 Dec, 23:20: 45 seconds in Safari's engine).
func _test_golem_first() -> void:
	print("The golem: which of his drawings are unpacked first")
	var fox := BeastView._begin("arctic_fox")
	var his := {"data": {"pages": fox["data"]["pages"], "shadow_pages": fox["data"]["shadow_pages"], "first": [2, 1]}, "dir": fox["dir"], "pages": [], "shadow_pages": [], "first": false, "whole": false}
	(his["pages"] as Array).resize((his["data"]["pages"] as Array).size())
	(his["shadow_pages"] as Array).resize((his["data"]["shadow_pages"] as Array).size())
	var had := BeastView._line.duplicate()
	BeastView._cache["pretend"] = his
	BeastView._line.assign(["wolves", "yetis"])
	BeastView.warm_slowly("pretend", self)
	await process_frame
	_check(BeastView._line == ["wolves", "pretend!", "yetis"] and his["pages"][0] == null, "he is next after whoever is being unpacked just now (%s)" % [BeastView._line])
	BeastView._line.pop_front()
	await _frames(3)
	var there := (his["pages"] as Array).filter(func(t: Variant) -> bool: return t != null).size()
	_check(there == 2 and his["shadow_pages"][0] != null and his["first"] and not his["whole"] and BeastView._line == ["yetis", "pretend"], "his first pages are here and he can be called; the others wait for their turn (%s)" % [BeastView._line])
	_check(BeastView.share("pretend") == 1.0, "and the ring round his button is full")
	BeastView._line.assign(["yetis", "foxes", "pretend"])
	BeastView.hurry("pretend")
	_check(BeastView._line == ["yetis", "pretend", "foxes"], "once he is called the rest of them is next")
	BeastView._line.pop_front()
	await _frames(3)
	_check(his["whole"] and not (his["pages"] as Array).has(null) and BeastView._line == ["foxes"], "in the end all of them are there")
	BeastView._cache.erase("pretend")
	# somebody else is in the middle of it: he steps aside for those few pages, and goes on where he was
	var made := func(first: Array) -> Dictionary:
		var c := {"data": {"pages": fox["data"]["pages"], "shadow_pages": fox["data"]["shadow_pages"]}, "dir": fox["dir"], "pages": [], "shadow_pages": [], "first": false, "whole": false}
		if not first.is_empty():
			c["data"]["first"] = first
		(c["pages"] as Array).resize((c["data"]["pages"] as Array).size())
		(c["shadow_pages"] as Array).resize((c["data"]["shadow_pages"] as Array).size())
		return c
	BeastView._cache["pretend"] = made.call([2, 1])
	BeastView._cache["long"] = made.call([])
	BeastView._line.assign(["long", "pretend!"])
	BeastView._unpack(BeastView._cache["long"], [8, 1], self, "long")
	await process_frame
	_check(BeastView._line == ["pretend!", "long"] and BeastView._cache["long"]["pages"][0] == null, "whoever is in the middle of it steps aside for his first pages (%s)" % [BeastView._line])
	BeastView._line.pop_front()
	await _frames(3)
	_check(not (BeastView._cache["long"]["pages"] as Array).has(null), "and goes on afterwards")
	BeastView._cache.erase("pretend")
	BeastView._cache.erase("long")
	BeastView._line.assign(had)


func _test_golem_off() -> void:
	print("The golem: switched off")
	Golem.live = false
	var lofi := await _setup()
	Progress.owned = {"golem": true}
	await _press_golem()
	await _frames(60)
	_check(Golem.one(self) == null and not lofi.knows_golem() and not TouchLayout.shown().has("golem") and not PauseMenu.controls_list().any(func(r: Dictionary) -> bool: return r["name"] == "Hrungnir"), "nobody sees anything of him")
	Golem.live = true
	Progress.owned = {}
