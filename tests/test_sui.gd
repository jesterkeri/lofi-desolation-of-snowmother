extends SceneTree
## Tests of the leaderboard side of the game: what a run tells Sui against what the contract believes, the end-of-run card,
## sign-in and the boards, all with the stand-in (PretendSui). Run: tools as in run_tests.ps1, or
##   <godot console> --headless --fixed-fps 60 --path. --script res://tests/test_sui.gd
## -- --part=2/3 runs a third of them, so three side by side do them all; -- --only=yeti_faces just those with that in their name

var _passes := 0
var _failures := 0
var surv: Survival
var screens: ScoreScreens
var sui: PretendSui


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	sui = SuiLink.pretend()
	sui.delay = 0.05
	for who in [0xa11ce, 0x51054]:                 # (the first-time setup has its own test)
		sui.profiles["0x%064x" % who] = {"name": "Tester", "face": 2}
	SurvivalTips.file = "user://test_tips.json"
	FirstSteps.file = "user://test_first_steps_sui.json"    # (or a story finished on this computer opens survival here)
	for f: String in [SurvivalTips.file, FirstSteps.file]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	surv = load("res://scenes/survival/Survival.tscn").instantiate()
	root.add_child(surv)
	screens = surv.hud._over
	await _frames(3)
	var part := [1, 1]
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = [int(arg.get_slice("=", 1).get_slice("/", 0)), int(arg.get_slice("/", 1))]
		if arg.begins_with("--only="):
			only = arg.get_slice("=", 1)
	# (each group stands on its own; within one the order counts, and the last test of all leaves the run for good)
	var groups: Array[Array] = [
		[_test_clock, _test_run_result, _test_guest_signs_in_and_sends, _test_signed_in, _test_errors, _test_no_answer, _test_touch, _test_board_alone, _test_sign_in_from_menus, _test_wallet_app, _test_controller_sign_in, _test_game_goes_with_profile, _test_menu_steps, _test_profile, _test_yeti_faces, _test_yeti_pictures, _test_challenge, _test_hunt_ranking, _test_hunt_screens],
		[_test_rules, _test_sui_adds_up, _test_news_of_a_hunt, _test_tips, _test_outside_text],
		[_test_run_result, _test_first_wave, _test_mammoths, _test_yetis, _test_back_to_menu]]
	var all: Array[Callable] = []
	for g in groups.size():
		for test: Callable in groups[g]:
			if not all.has(test) and (part[1] == 1 or g % part[1] == part[0] - 1) and (only == "" or String(test.get_method()).contains(only)):
				all.append(test)
	for test in all:
		var from := Time.get_ticks_msec()
		await test.call()
		print("  (%s: %.1f s)" % [test.get_method(), (Time.get_ticks_msec() - from) / 1000.0])
	if FileAccess.file_exists(FirstSteps.file):
		DirAccess.remove_absolute(FirstSteps.file)
	print("\n%d passed, %d failed" % [_passes, _failures])
	quit(1 if _failures > 0 else 0)


## Every tenth wave: the mammoth, and from the thirtieth on two of them.
func _test_mammoths() -> void:
	print("The mammoth in survival")
	if screens.view != "":                            # (the card of an earlier test holds everything still)
		screens.close()
	_check([1, 9, 10, 11, 20, 29, 30, 40, 45].map(func(n: int) -> int: return Survival.mammoths(n)) == [0, 0, 1, 0, 1, 0, 2, 2, 0], "one in waves 10 and 20, two in every tenth from 30 on")
	var space := surv.lofi.get_world_2d().direct_space_state
	var close := []
	var round_ := CircleShape2D.new()
	round_.radius = 140.0                             # (its flanks and a hand's breadth: 125 floor px)
	for p in surv.ground:
		var q := PhysicsShapeQueryParameters2D.new()
		q.shape = round_
		q.transform = Transform2D(0.0, p)
		q.collision_mask = 1
		if not space.intersect_shape(q, 1).is_empty():
			close.append(p)
	_check(surv.ground.size() > 20 and close.is_empty(), "its ground in the canyon is clear of the rocks and of what lies about %s" % [close])
	var was := [surv.over, surv._in_break, surv._break_t, surv.run_time, surv.wave, surv.score, surv.kills, surv.cleared]
	var hp := surv.lofi.max_hp
	surv.over = false
	surv.lofi.max_hp = 100000
	surv.lofi.hp = 100000
	var lay := surv.lofi.state
	surv.lofi.state = Lofi.State.IDLE                 # (an earlier test has left him lying there)
	surv.wave = 9
	surv.score = 0
	surv.kills = 0
	surv._start_wave()
	_check(surv._to_spawn == ["mammoth", "wolf", "wolf", "wolf"], "wave 10 is the mammoth and three wolves, not the usual crowd")
	await _until(func() -> bool: return surv._giants.size() == 1)
	var one: Mammoth = surv._giants[0]
	await _frames(20)
	_check(surv.alive() == 1 and surv._pending == 0 and one.max_hp == Growth.foe_health("mammoth", surv.mammoth_hp, 10) and one.max_hp * 2 < Growth.foe_health("mammoth", 190, 10), "first it comes alone, with less health than in the story (%d)" % one.max_hp)
	_check(surv.hud.story.boss != "" and float(surv.room.get("wide")) < 1.0, "its health is shown and the camera sits further back")
	surv._to_spawn.clear()
	_beat(one)
	_check(surv.score == surv.mammoth_points and surv.kills == 1, "beating it gives %d points" % surv.score)
	await _until(func() -> bool: return surv._in_break)
	_check(surv.hud.story.boss == "" and surv.room.get("wide") == 1.0 and surv.room.get("guest") == Vector2.INF and get_nodes_in_group("ice_fall").all(func(n: Node) -> bool: return n.is_queued_for_deletion()), "then the bar, the ice and the camera are gone")
	# the two of them
	surv.wave = 29
	surv._start_wave()
	surv._to_spawn = ["mammoth", "mammoth"]
	await _until(func() -> bool: return surv._giants.size() == 2)
	var a: Mammoth = surv._giants[0]
	var b: Mammoth = surv._giants[1]
	_check(Mammoth._floor(a.global_position - b.global_position).length() > 900.0, "two come in, far from each other")
	var strikes := [Mammoth.S.TUSK, Mammoth.S.BRACE, Mammoth.S.CHARGE, Mammoth.S.TOSS, Mammoth.S.STOMP]
	var together := 0
	var nearest := INF
	var fought := {}
	for i in 60 * 25:
		await physics_frame
		together += 1 if a.state in strikes and b.state in strikes else 0
		nearest = minf(nearest, Mammoth._floor(a.global_position - b.global_position).length())
		for m: Mammoth in [a, b]:
			if m.state in strikes:
				fought[m] = true
	_check(together == 0 and fought.size() == 2, "they take turns: never both at once (%d steps, %d fought, Lofi %s)" % [together, fought.size(), Lofi.State.keys()[surv.lofi.state]])
	_check(nearest > 850.0, "and never walk through each other (%d)" % nearest)
	_beat(a)
	await _frames(5)
	_check(b.pair.may(b) and surv.alive() == 1, "when one has fallen the other fights on")
	_beat(b)
	await _until(func() -> bool: return surv._in_break)
	# their drawings come too late: an ordinary wave, and they come with the next one
	var live := Mammoth.live
	Mammoth.live = false
	surv.wave = 9
	surv._start_wave()
	var usual := surv._to_spawn.duplicate()
	Mammoth.live = true
	surv.wave = 10
	surv._start_wave()
	_check(not "mammoth" in usual and usual.size() > 4 and surv._to_spawn.count("mammoth") == 1, "without its drawings wave 10 is an ordinary one, and it comes in wave 11")
	Mammoth.live = live
	surv._to_spawn.clear()
	surv._leave_the_giants()
	surv.over = was[0]
	surv._in_break = true
	surv._break_t = was[2]
	surv.run_time = was[3]
	surv.wave = was[4]
	surv.score = was[5]
	surv.kills = was[6]
	surv.cleared = was[7]
	surv.lofi.max_hp = hp
	surv.lofi.hp = hp
	surv.lofi.state = lay
	surv.over = was[0]


## The shield yeti and the dagger yeti come too, and every run deals other ones.
func _test_yetis() -> void:
	print("All of Ullr's yetis in the waves")
	var waves: Array = JSON.parse_string(FileAccess.get_file_as_string(Survival.WAVES))
	var all := ["yeti", "shield", "dagger", "clubber", "spearman"]
	var off := []
	var first := true
	var bands := 0
	var hands := {}
	for n in range(1, 101):
		var who := Survival.who_comes(waves, n)
		var strong := who.x * 2 + who.y
		for k in 12:
			var out := Survival.deal(who, n, all)
			var left := strong - Survival.strength_of(out)
			if left < 0 or out.size() + left > 2 * n + 6 or out.any(func(y: String) -> bool: return n < int(Survival.FROM[y])) or n <= 3 and (out.size() != who.x or out.any(func(y: String) -> bool: return y != "yeti")):
				off.append([n, out, left])
			var people := out.filter(func(y: String) -> bool: return y in Encounter.HUMANS).size()
			if people > 0:
				bands += 1
				if people != out.size() or people < 2:
					off.append([n, out, "not a band"])
			first = first and (n != 5 or "dagger" in out) and (n != 7 or "shield" in out) and (n != 6 or people > 0)
			if n == 9:
				out.sort()
				hands[str(out)] = true
	_check(off.is_empty(), "each kind only from its wave on, and no wave stronger or larger than it may be %s" % [off.slice(0, 2)])
	_check(first, "in wave 5 a dagger yeti is there, in wave 6 the human hunters, in wave 7 a shield yeti")
	_check(bands > 330 and bands < 590, "later human hunters come in every second or third wave, at least two of them and never with Ullr's yetis (%d of 1128 waves)" % bands)
	_check(hands.size() >= 4, "the same wave brings others every time (wave 9: %d different ones in 12)" % hands.size())
	_check(Survival.deal(Vector2i(2, 6), 8, ["yeti"]).all(func(k: String) -> bool: return k == "yeti") and Survival.deal(Vector2i(2, 6), 8, []).is_empty(), "whose drawings are not here yet stays away, and no wave waits")
	var was := [surv.over, surv.wave, surv.score, surv.kills, surv.cleared, surv.run_time, surv.lofi.state, surv.lofi.hp, surv.lofi.max_hp]
	surv.over = false
	surv.lofi.state = Lofi.State.IDLE
	surv.lofi.max_hp = 100000
	surv.lofi.hp = 100000
	surv.wave = 12
	surv.score = 0
	surv._start_wave()
	surv._max_alive = 9
	surv._gap = 0.1
	surv._to_spawn.assign(["shield", "dagger", "yeti"])
	await _until(func() -> bool: return surv.alive() == 3)
	var by := {}
	for e in get_nodes_in_group("enemies"):
		by[e.get("who")] = e
	var plain := {"shield": YetiMob.make("shield"), "dagger": YetiMob.make("dagger")}
	_check(by.size() == 3 and by["yeti_shield"].shield == Growth.foe_health("shield", plain["shield"].shield, 13) and by["yeti_shield"].harder == Growth.blows("shield", 13) and by["yeti_dagger"].stab_damage == Growth.foe_blow("dagger", plain["dagger"].stab_damage, 13) and by["yeti_dagger"].cut_damage > plain["dagger"].cut_damage,
		"all three come in at the wave's own level: the shield thicker and every blow harder")
	for who: Node in plain.values():
		who.free()
	for e: YetiMob in by.values():
		e.set("broken", true)
		e.hp = 1
		e.take_hit(1, surv.lofi.global_position, Vector2.RIGHT)
	_check(surv.score == 200 + 250 + 300, "and give 200, 250 and 300 points (%d)" % surv.score)
	surv.score = 0
	surv._to_spawn.assign(["clubber", "spearman"])
	await _until(func() -> bool: return surv.alive() == 2)
	var band := get_nodes_in_group("enemies")
	var as_he_is := {"hunter_club": YetiMob.make("clubber"), "hunter_spear": YetiMob.make("spearman")}
	_check(band.size() == 2 and band.all(func(h: YetiMob) -> bool: return h.get("damage") == Growth.foe_blow(h.kind, as_he_is[h.who].damage, 13) and h.max_hp == Growth.foe_health(h.kind, as_he_is[h.who].max_hp, 13) and h.max_hp > as_he_is[h.who].max_hp), "a club and a spear hunter come in as well, tougher and harder by the wave")
	for h: Node in as_he_is.values():
		h.free()
	for h: YetiMob in band:
		h.hp = 1
		h.take_hit(1, surv.lofi.global_position, Vector2.RIGHT)
	_check(surv.score == 2 * surv.hunter_points, "and give 150 points each (%d)" % surv.score)
	await _until(func() -> bool: return surv._in_break)
	surv.over = was[0]
	surv._break_t = 60.0
	surv.wave = was[1]
	surv.score = was[2]
	surv.kills = was[3]
	surv.cleared = was[4]
	surv.run_time = was[5]
	surv.lofi.state = was[6]
	surv.lofi.hp = was[7]
	surv.lofi.max_hp = was[8]


func _beat(m: Mammoth) -> void:
	m.hp = 1
	if m.state in [Mammoth.S.WAIT, Mammoth.S.ACT]:
		m._go(Mammoth.S.STALK)
	m.take_hit(1, m.global_position + Vector2(0, 200), Vector2.UP)


## On a first visit the enemies' drawings are still on their way when survival starts.
func _test_first_wave() -> void:
	print("The first wave while drawings are still coming")
	var wolves: bool = surv._wolves_in
	var yetis: bool = surv._yetis_in
	surv._wolves_in = false
	surv._yetis_in = false
	_check(not surv._all_in(1), "without the wolves it waits")
	surv._wolves_in = true
	_check(surv._all_in(1) and surv._all_in(2) and not surv._all_in(3), "two waves of wolves don't wait for the yetis, the third does")
	surv._yetis_in = true
	_check(surv._all_in(3) and surv._all_in(99), "and with both every wave may come")
	var was := [surv.over, surv._in_break, surv._break_t, surv.run_time, surv._waited]
	surv._wolves_in = false
	surv.over = false
	surv._in_break = true
	surv._break_t = surv.wave_break
	surv.run_time = 0.0
	for k in 50:
		surv._physics_process(0.1)
	_check(is_equal_approx(surv._break_t, 0.3) and is_equal_approx(surv.run_time, surv.wave_break - 0.3), "a wait uses up the break and counts as play that long, no longer (%.2f s)" % surv.run_time)
	surv.over = was[0]
	surv._in_break = was[1]
	surv._break_t = was[2]
	surv.run_time = was[3]
	surv._waited = was[4]
	surv._wolves_in = wolves
	surv._yetis_in = yetis


func _test_back_to_menu() -> void:
	print("From the card back to the main menu")
	current_scene = surv
	await _card()
	screens.focus = _names().find("Main menu")
	screens.activate()
	_check(TitleScreen.is_open(self) and screens.view == "", "the card closes and the menu comes up")
	await _until(func() -> bool: return not is_instance_valid(surv) and current_scene != null)
	_check(not is_instance_valid(surv), "the run is gone")
	await _until(func() -> bool: return paused)
	_check(paused and TitleScreen.is_open(self), "the menu waits over the village")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_failures += 1
	print("  %s  %s" % ["PASS" if cond else "FAIL", label])


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(what: Callable, most := 600) -> void:
	for i in most:
		if what.call():
			return
		await process_frame


func _action(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	root.push_input(e, true)


func _names() -> Array:
	return screens.rows().map(func(r: Dictionary) -> String: return r["name"])


## The card as it is after a fall, past the moment in which presses don't count.
func _card(score := 1500) -> void:
	sui.ran("canyon", {"score": score, "wave": 3, "kills": 5, "ms": 65_000})
	screens.show_run({"score": score, "wave": 3, "waves": 2, "kills": 5, "time_ms": 65_000})
	await _frames(50)


# --- The run ---------------------------------------------------------------------------------------------------------

func _test_clock() -> void:
	print("The run's clock")
	await _until(func() -> bool: return surv.run_time > 0.0)   # (the drawings are in)
	var before := surv.run_time
	for i in 30:
		await physics_frame
	_check(absf(surv.run_time - before - 0.5) < 0.04, "counts play time from the first wait (%.2f s in half a second)" % (surv.run_time - before))


## What move/sources/runs.move believes: the numbers in its `create_hall`.
func _rules() -> Dictionary:
	var src := FileAccess.get_file_as_string("res://move/sources/runs.move")
	src = src.substr(src.find("public fun create_hall("))
	src = src.left(src.find("opened: 0"))
	var out := {}
	for m in RegEx.create_from_string("(\\w+): ([\\d_]+|vector\\[[\\d_, ]+\\]),").search_all(src):
		var text := m.get_string(2).replace("_", "")
		out[m.get_string(1)] = JSON.parse_string(text.trim_prefix("vector")).map(func(n: float) -> int: return int(n)) if text.begins_with("vector") else int(text)
	return out


## Sui adds up the points itself and refuses what can't be. So it has to know the same game as this one. Whoever changes the waves or the points changes the rules on Sui as well:
## `runs::set_rules` (web/README.md).
func _test_rules() -> void:
	print("What Sui believes against today's waves and points")
	var rules := _rules()
	var worth := RunNews.KINDS.map(func(k: String) -> int: return surv.worth(k))
	_check(rules["points"] == worth and rules["points"] == PretendSui.POINTS and rules["slam_points"] == surv.slam_bonus and rules["slam_points"] == PretendSui.SLAM and rules["wave_points"] == surv.wave_points and rules["wave_points"] == PretendSui.WAVE,
		"every enemy, a slam and a wave are worth the same there (%s)" % [worth])
	_check(rules["strength"] == RunNews.KINDS.map(func(k: String) -> int: return int(Survival.STRENGTH.get(k, 0))), "and count for as much when a wave is made up")
	var strength_of := func(n: int) -> int:
		var written: Array = rules["wave_strength"]
		return written[n - 1] if n <= written.size() else written.back() + (n - written.size()) * int(rules["more_strength"])
	var bad := []
	var tight := 0
	var tightest := INF
	var ms := 1200.0                                     # the first wait
	var giants := 0
	for n in range(1, 101):
		var who := Survival.who_comes(surv._waves, n)
		if who.x * 2 + who.y > int(strength_of.call(n)):
			bad.append([n, who])
		tight += int(who.x * 2 + who.y == int(strength_of.call(n)))
		surv.wave = n - 1
		surv._start_wave()
		var came := surv._to_spawn.duplicate()
		giants += came.count("mammoth")
		@warning_ignore("integer_division")
		if giants > n / 10 * int(rules["mammoths"]) or came.reduce(func(sum: int, k: String) -> int: return sum + int(Survival.STRENGTH.get(k, 0)), 0) > int(strength_of.call(n)):
			bad.append([n, came])
		# he beats each of them the moment it is there
		var fastest := ms + 300.0 + 500.0 + (came.size() - 1) * surv._gap * 1000.0
		tightest = minf(tightest, fastest / (int(rules["least_wave_ms"]) + (came.size() - 1) * int(rules["least_enemy_ms"])))
		ms = surv.wave_break * 1000.0
	_check(bad.is_empty() and tight > 50, "no wave is stronger than Sui takes it to be, and most are just as strong %s" % [bad.slice(0, 3)])
	_check(tightest > 1.25, "whoever is as fast as one can be is still believed (%.2f times the least time)" % tightest)
	_check(int(Hunt.WAVE * 1000.0) == rules["hunt_wave_ms"], "a wave of the hunt lasts as long there")
	var most: int = Hunt.PARTIES.map(func(p: Array) -> int: return p[1].size()).max()
	var often := 25.0 / ((5.5 + 1.2 * 2) / 2.0)          # (the shortest wait, and it goes by twice as fast when he hides from the mammoths)
	_check(rules["hunt_most"] > ceili(often) * most + 10, "and no more can fall in one than Sui takes (%d at the very most)" % (ceili(often) * most + 10))
	var src := FileAccess.get_file_as_string("res://move/sources/runs.move")
	_check(src.contains("const TOP_LEVEL: u8 = %d;" % Growth.TOP) and src.contains("const PLACES: u64 = %d;" % SuiLink.PLACES) and src.contains("const MAMMOTH: u64 = %d;" % RunNews.KINDS.find("mammoth")), "levels, places and the mammoth's number are the same")
	surv.wave = 0
	surv._to_spawn.clear()
	surv._in_break = true
	surv._break_t = 60.0


## A whole run, wave after wave, told as it is played: what Sui has added up in the end is what the game shows.
func _test_sui_adds_up() -> void:
	print("Sui adds up the same")
	var was := [surv.score, surv.kills, surv.cleared, surv.run_time, surv.over, surv.news]
	surv.score = 0
	surv.kills = 0
	surv.cleared = 0
	surv.over = false
	surv.news = RunNews.new("canyon")
	_check(sui.run["mode"] == "canyon" and sui.run["level"] == Growth.level and SuiLink.run_state() == {"number": sui.opened, "id": "0x%064x" % sui.opened, "waves": 0, "told": 0, "closed": false, "lost": ""}, "a run begins: Sui opens one, with Lofi's level")
	var slams := 0
	var wrong := []
	for n in range(1, 23):
		surv.wave = n - 1
		surv._start_wave()
		surv.run_time = n * 20.0
		for kind: String in surv._to_spawn.duplicate():
			var slam := randf() < 0.3
			slams += int(slam)
			surv._on_kill(kind, slam)
		surv._to_spawn.clear()
		surv._wave_cleared()
		if sui.run["score"] != surv.score or sui.run["kills"] != surv.kills or sui.run["wave"] != n or sui.run["ms"] != n * 20_000:
			wrong.append([n, sui.run, surv.result()])
	_check(wrong.is_empty() and surv.score > 50_000 and slams > 20, "after every wave it has the same points, enemies and time (%s points in 22 waves) %s" % [ScoreScreens.commas(surv.score), wrong.slice(0, 1)])
	surv.wave = 23
	surv._on_kill("wolf", false)
	surv._on_kill("shield", true)
	surv.run_time = 451.234
	surv.lofi.state = Lofi.State.IDLE
	surv._on_lofi_died()
	var r := surv.result()
	_check(sui.run["closed"] and sui.run["score"] == r["score"] and sui.run["kills"] == r["kills"] and sui.run["ms"] == r["time_ms"] and sui.run["wave"] == 23, "and he falls in the middle of the next: what he had beaten in it counts, the wave doesn't")
	surv.news.fell("wolf")
	surv.news.wave_over(500.0)
	_check(sui.run["wave"] == 23 and sui.run["score"] == r["score"], "after that nothing more is told")
	Engine.time_scale = 1.0
	await _until(surv.hud.is_game_over_showing)
	_check(screens.number == sui.opened and screens.lost == "", "his card knows the run's number on Sui (%d)" % screens.number)
	screens.close()
	surv.score = was[0]
	surv.kills = was[1]
	surv.cleared = was[2]
	surv.run_time = was[3]
	surv.over = was[4]
	surv.news = was[5]
	surv.wave = 0
	surv._in_break = true
	surv._break_t = 60.0


## The hunt tells its waves by the clock.
func _test_news_of_a_hunt() -> void:
	print("What a hunt tells Sui")
	var h := Hunt.new()                                    # (only its clock and its counting: it never enters the tree)
	h.news = RunNews.new("hunt")
	for step: Array in [[10.0, "wolf", false], [24.9, "yeti", true], [25.01, "", false], [40.0, "mammoth", false], [76.0, "clubber", false]]:
		h.t = step[0]
		h._tell_waves()
		if step[1] != "":
			h._one_more(step[1], step[2])
	_check(sui.run["wave"] == 3 and sui.run["ms"] == 76_000 and sui.run["kills"] == 3 and h.kills == 4, "every 25 seconds a wave, and whoever fell in it (%s)" % [sui.run])
	h.t = 80.5
	h._tell_waves()
	h.news.run_over(h.t)
	_check(sui.run["closed"] and sui.run["wave"] == 4 and sui.run["ms"] == 80_500 and sui.run["kills"] == 4 and sui.run["score"] == 0, "and the end. Time counts there, so it has no points")
	h.free()


func _test_run_result() -> void:
	print("What a run sends")
	surv.score = 0
	surv.kills = 0
	surv.wave = 2
	surv.cleared = 0
	surv._wave_cleared()
	surv._break_t = 60.0
	surv._on_kill("yeti", true)
	surv.run_time = 12.3456
	var r := surv.result()
	_check(r["waves"] == 1 and r["wave"] == 2 and r["kills"] == 1 and r["score"] == 750 and r["time_ms"] == 12346, "score, waves CLEARED, kills and time (%s)" % r)
	surv.lofi._invuln = 0.0
	surv.lofi.invincible = false
	surv.lofi.take_hit(999, surv.lofi.global_position + Vector2(100, 0), Vector2.LEFT)
	surv._on_kill("yeti", false)
	_check(surv.result()["score"] == 750, "a kill after he fell doesn't count")
	Engine.time_scale = 1.0
	await _until(surv.hud.is_game_over_showing)
	_check(screens.view == "over" and paused, "his fall opens the card and stops the game")
	_action("attack")
	_check(screens.view == "over", "a swing he was still making doesn't skip the card")


# --- The screens --------------------------------------------------------------------------------------------------------

func _test_guest_signs_in_and_sends() -> void:
	print("A guest")
	await _card(9100)
	_check(_names() == ["Try again", "Sign in to put this score on the leaderboard", "See the leaderboard", "See the proof on Sui", "Main menu"], "is offered to sign in, never to send")
	sui.proof_shown.clear()
	screens.focus = 3
	screens._t = 1.0
	_action("ui_accept")
	_check(sui.proof_shown == ["0x%064x" % sui.opened] and screens.view == "over", "and can look at the proof of the very run they have just had, without an account")
	screens.focus = 0
	_action("ui_down")
	_action("ui_accept")
	_check(screens.view == "sign_in" and _names() == ["Google", "Slush"], "sees Google and his wallets")
	_action("ui_cancel")
	_check(screens.view == "over", "can go back")
	screens.focus = 1
	await _frames(50)
	_action("ui_accept")
	_action("ui_accept")
	_check(screens.busy != "", "chose Google: the card says it is waiting")
	await _until(func() -> bool: return screens.rank >= 0)
	_check(screens.view == "over" and screens.rank == 6 and int(screens.run["score"]) == 9100, "signing in keeps the score and sends it: number %d" % screens.rank)
	_check(not _names().has("Put it on the leaderboard"), "a run is sent once")
	var pop := RankPop.showing()
	_check(pop != null and pop.place == 6 and pop.what == "Tester, 9,100 points", "and a sign springs up: his place, his name, his points (%s)" % (pop.what if pop else "none"))
	await _frames(60)
	_check(RankPop.showing() == pop and pop._t > RankPop.COMES, "it stays for a while")
	screens.focus = _names().find("See the leaderboard")
	_action("ui_accept")
	_check(screens.view == "board" and pop._t >= RankPop.COMES + RankPop.STAYS, "takes no key away from the card, and makes way when he goes on")
	await _frames(40)
	_check(RankPop.showing() == null, "then it is gone")
	_action("ui_cancel")


func _test_signed_in() -> void:
	print("A signed-in player")
	await _card(5000)
	_check(_names()[1] == "Put it on the leaderboard", "sends straight from the card")
	screens.focus = 1
	_action("attack")
	_action("attack")
	await _until(func() -> bool: return screens.rank >= 0)
	_check(screens.rank == 6 and not screens.best and sui.signed.size() == 1, "a run below his best leaves the board alone: he reads where his best one is, and nothing is signed for it")
	_check(RankPop.showing() == null, "and no sign springs up for that")
	screens.focus = _names().find("See the leaderboard")
	_action("ui_accept")
	await _until(func() -> bool: return screens.board_state == "ready")
	var mine := screens.entries.filter(func(e: Dictionary) -> bool: return e["you"])
	_check(mine.size() == 1 and mine[0]["score"] == 9100 and mine[0]["rank"] == 6, "finds himself on the board, once")
	_action("ui_cancel")
	_check(screens.view == "over", "and comes back to the card")
	await _card(0)
	_check(not _names().has("Put it on the leaderboard"), "a run with no points has nothing to send")


func _test_errors() -> void:
	print("When something goes wrong")
	await _card(9900)
	for code in ["cancelled", "popup_blocked", "not_signed_in", "offline", "slow_down", "daily_limit", "game_daily_limit", "month_full", "run_refused", "expired", "something_new"]:
		sui.fail = code
		screens.focus = 1
		_action("ui_accept")
		await _until(func() -> bool: return screens.busy == "")
		_check(screens.note == SuiLink.words(code) and screens.rank == -1 and _names()[1] == "Put it on the leaderboard",
			"%s: \"%s\"" % [code, screens.note])
	_check(SuiLink.words("something_new") != SuiLink.words("offline"), "each has its own words")
	sui.fail = "offline"                                    # there was no connection when it began
	sui.ran("canyon", {"score": 9900, "wave": 3})
	screens.show_run({"score": 9900, "wave": 3, "waves": 2, "kills": 5, "time_ms": 65_000})
	_check(not _names().any(func(n: String) -> bool: return n.contains("leaderboard") and n != "See the leaderboard") and screens.lost == "no_ticket" and screens.number == 0 and SuiLink.words("no_ticket").contains("no connection when this run began"),
		"a run that Sui never heard of can't be ranked: nothing offers it, and he reads why")
	await _card(9900)
	var touched := TouchControls.active
	TouchControls.active = true
	_check(SuiLink.words("popup_blocked").contains("Safari or Chrome itself"), "a phone's app that opens no window: he is told where it works")
	TouchControls.active = touched
	var again := [false]
	screens.retry.connect(func() -> void: again[0] = true, CONNECT_ONE_SHOT)
	for c in screens.retry.get_connections():
		if c["callable"].get_object() == surv.hud:
			screens.retry.disconnect(c["callable"])         # (restarting would take this scene away)
	screens.focus = 0
	_action("ui_accept")
	_check(again[0] and not paused and screens.view == "", "\"Try again\" always works")


func _test_no_answer() -> void:
	print("With the network gone")
	await _card(9950)
	sui.silent = true
	screens.focus = 1
	_action("ui_accept")
	_check(screens.busy != "" and _names()[0] == "Try again", "sending waits")
	screens.focus = 2
	_action("ui_accept")
	_check(screens.view == "board", "the rest of the card still works")
	_action("ui_cancel")
	screens.focus = 0
	await _frames(50)
	_action("ui_accept")
	_check(screens.view == "", "and he can play again meanwhile")
	var late := await SuiLink._ask(0.2, func(_r: SuiLink.Reply) -> void: pass)
	_check(late == {"ok": false, "error": "no_answer"}, "a question nobody answers ends by itself")
	sui.silent = false


func _test_touch() -> void:
	print("Fingers and the mouse")
	await _card(9960)
	screens._hits = [{"r": Rect2(100, 100, 200, 40), "do": "row:1"}, {"r": Rect2(100, 200, 200, 40), "do": "row:0"}] as Array[Dictionary]
	var touch := func(at: Vector2, down: bool) -> void:
		var e := InputEventScreenTouch.new()
		e.position = at
		e.pressed = down
		screens._unhandled_input(e)
	touch.call(Vector2(150, 120), true)
	_check(screens.busy == "", "nothing happens while the finger is down (phones refuse the Google window then)")
	touch.call(Vector2(150, 220), false)
	_check(screens.busy == "" and screens.view == "over", "sliding off the row cancels")
	touch.call(Vector2(150, 120), true)
	touch.call(Vector2(150, 120), false)
	_check(screens.busy != "", "letting go on the row does it")
	await _until(func() -> bool: return screens.busy == "")
	screens.close()


func _test_board_alone() -> void:
	print("The board from a menu")
	sui.proof_shown.clear()
	await SuiLink.sign_out()
	_check(SuiLink.address() == "", "signed out")
	SuiLink.played = ""                                     # (as on a page that has just been opened)
	var b := ScoreScreens.open_board(self)
	_check(b.view == "board" and paused, "opens on its own, for guests")
	await _until(func() -> bool: return b.board_state == "ready" and not b._choosing)
	_check(b.which == "canyon" and b.hunts_state == "ready", "on the canyon, if there is somebody on both")
	_check(b.entries.size() == 13 and b.entries.all(func(e: Dictionary) -> bool: return not e["you"]), "a guest reads every row")
	_check(b.rows().map(func(row: Dictionary) -> String: return row["name"]) == ["Sign in to take part", "See the proof on Sui"], "and can sign in, or look at the proof")
	_action("ui_down")
	_action("ui_accept")
	_check(sui.proof_shown.is_empty(), "not with a press he was still making")
	b._t = 1.0
	_action("ui_accept")
	_check(sui.proof_shown == ["canyon"] and b.view == "board", "which opens beside the game")
	_action("ui_right")
	b._t = 1.0
	b.focus = 1
	var a := InputEventJoypadButton.new()
	a.button_index = JOY_BUTTON_A
	a.pressed = true
	root.push_input(a, true)
	_check(sui.proof_shown.size() == 1 and b.note == ScoreScreens.NEEDS_CLICK_PROOF, "a controller's button can't open a page, so the game says what to do")
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = Vector2(640, 300)
		click.pressed = down
		root.push_input(click, true)
	_check(sui.proof_shown == ["canyon", "hunt"], "then a click anywhere does it, for the tab that is open")
	b.back()
	await _frames(3)
	_check(not is_instance_valid(b) and not paused, "Back closes it and the game goes on")
	# which of the two? (once somebody was number 1 of the hunt and saw an empty canyon)
	var all := sui.entries.duplicate()
	var hunts := sui.hunts.duplicate()
	var opens := func(press := "") -> String:
		var x := ScoreScreens.open_board(self)
		if press != "":
			x._turn_to(press)
		await _until(func() -> bool: return not x._choosing and "ready" in [x.board_state, x.hunts_state])
		await _frames(20)
		var on := x.which
		x.back()
		await _frames(3)
		return on
	sui.entries.clear()
	_check(await opens.call() == "hunt", "nobody on the canyon's yet: it opens on the hunt's")
	_check(await opens.call("canyon") == "canyon", "but whoever turns to a tab himself stays there")
	sui.hunts.clear()
	_check(await opens.call() == "canyon", "nobody on either: the canyon's")
	sui.entries.assign(all)
	sui.hunts.assign(hunts)
	await SuiLink.sign_in("google")
	sui.entries.assign(all.filter(func(e: Dictionary) -> bool: return e["address"] != sui.address))
	sui.hunts.clear()
	sui.ran("hunt", {"wave": 4, "kills": 3, "ms": 90_000})
	await SuiLink.rank_run(true)
	SuiLink.played = ""
	_check(await opens.call() == "hunt", "he stands on the hunt's only: there it opens")
	sui.entries.assign(all)
	SuiLink.played = "canyon"
	_check(await opens.call() == "canyon", "and after a run on the kind he has just played")
	sui.hunts.assign(hunts)
	SuiLink.played = ""
	await SuiLink.sign_out()


## Sign-in with no run to send, and Back finding its way home through every screen.
func _test_sign_in_from_menus() -> void:
	print("Signing in from a menu")
	_check(ScoreScreens.account_word() == "Sign in", "a guest's menu entry says Sign in")
	var a := ScoreScreens.open_sign_in(self)
	_check(a.view == "sign_in" and a.rows().size() == 2, "opens the list of wallets")
	a.activate()
	await _until(func() -> bool: return SuiLink.address() != "" and a.busy == "")
	var pick := func(what: String) -> void:
		a.focus = a.rows().find_custom(func(r: Dictionary) -> bool: return r["do"] == what)
		a.activate()
	_check(a.view == "profile" and a.draft_name == "Tester" and a.rows().any(func(r: Dictionary) -> bool: return r["do"] == "sign_out"),
		"then shows his profile, with nothing sent")
	_check(ScoreScreens.account_word() == "Profile", "and the menu entry says so")
	pick.call("board")
	_check(a.view == "board", "the board opens from there")
	sui.proof_shown.clear()
	a.activate()
	await _until(func() -> bool: return a.board_state == "ready")
	_check(a.rows().size() == 1 and sui.proof_shown.is_empty() and SuiLink.address() != "", "a habitual Enter on the board doesn't sign him out, and opens nothing")
	a.back()
	pick.call("sign_out")
	await _until(func() -> bool: return SuiLink.address() == "" and a.view == "sign_in")
	_check(a.view == "sign_in" and a.rows().size() == 2, "Sign out brings the list of wallets back")
	a.show_board()
	await _until(func() -> bool: return a.board_state == "ready")
	_check(a.rows()[0]["name"] == "Sign in to take part", "a guest's board offers to sign in")
	a.activate()
	_check(a.view == "sign_in", "which opens the list")
	a.activate()
	await _until(func() -> bool: return a.view == "board" and a.board_state == "ready")
	_check(a.entries.any(func(e: Dictionary) -> bool: return e["you"]), "and comes back to the board with his own row marked")
	a.back()
	_check(a.view == "sign_in", "Back goes one step at a time")
	a.back()
	await _frames(3)
	_check(not is_instance_valid(a) and not paused, "Back leads out again")
	await SuiLink.sign_out()
	await _card(9970)
	screens.show_board()
	screens._ask_sign_in(false)
	screens.back()
	screens.back()
	_check(screens.view == "over" and int(screens.run["score"]) == 9970, "from the card to the board to the list, Back still finds the card")
	screens.close()


## The page's copies of the saved game (tools/web/index.save.js), as far as these screens ask about them.
class PretendCopies extends RefCounted:
	var owner := ""
	var state := ""
	func play() -> void:
		pass
	func mine() -> String:
		return "yes"
	func server() -> String:
		return "yes"
	func whose() -> String:
		return owner
	func look() -> String:
		return state


## His saved game goes with the profile.
func _test_game_goes_with_profile() -> void:
	print("The saved game goes with the profile")
	var google := "0x%064x" % 0xa11ce
	var slush := "0x%064x" % 0x51054
	SuiLink.me = {}
	sui.address = ""
	sui.kept = 0
	var a := ScoreScreens.open_sign_in(self)
	a._sign_in("google", true)
	await _until(func() -> bool: return a.view == "profile" and a.busy == "")
	_check(sui.kept == 0 and a._about_game() == "", "where the page keeps no games, nothing is said about them")
	a.close()
	await _frames(2)
	var copies := PretendCopies.new()
	SaveLink.pretend = copies
	SuiLink.me = {}
	sui.address = ""
	a = ScoreScreens.open_sign_in(self)
	a._sign_in("google", true)
	await _until(func() -> bool: return a.busy.begins_with("Looking for your game"))
	_check(sui.kept == 0, "signed in with Google: it looks for his game by itself")
	await _until(func() -> bool: return a.view == "profile" and a.busy == "")
	_check(sui.kept == 1 and a._about_game().contains("only saved on this device") and a.rows().any(func(r: Dictionary) -> bool: return r["do"] == "keep"), "did that not work, his profile says so and offers it again")
	a.focus = a.rows().find_custom(func(r: Dictionary) -> bool: return r["do"] == "keep")
	a.activate()
	copies.owner = google
	await _until(func() -> bool: return a.busy == "")
	_check(sui.kept == 2 and a._about_game().begins_with("Your game is saved with this profile") and not a.rows().any(func(r: Dictionary) -> bool: return r["do"] == "keep"), "now it goes with the profile")
	copies.state = "take"
	_check(a._about_game().contains("choose Continue"), "a game from another device: he hears where it is")
	copies.state = "ask"
	_check(a._about_game().contains("two games"), "or that he has to choose")
	copies.state = ""
	a.close()
	await _frames(2)
	# a wallet
	SuiLink.me = {}
	sui.address = ""
	copies.owner = ""
	sui.kept = 0
	a = ScoreScreens.open_sign_in(self)
	a._sign_in("slush", false)
	await _until(func() -> bool: return a.busy.begins_with("Your wallet asks you to sign"))
	_check(a.busy.contains("your game goes with this profile"), "a wallet asks him, and the game says why")
	await _until(func() -> bool: return a.busy == "")
	_check(sui.kept == 1 and SuiLink.address() == slush, "once")
	a.close()
	await _frames(2)
	SuiLink.me = {}
	sui.address = ""
	sui.kept = 0
	sui.ran("canyon", {"score": 900, "wave": 3, "kills": 9, "ms": 60_000})
	screens.show_run({"score": 900, "waves": 2, "wave": 3, "kills": 9, "time_ms": 60000})
	screens._ask_sign_in(true)
	screens._sign_in("slush", false)
	await _until(func() -> bool: return screens.view == "over" and screens.busy == "")
	_check(sui.kept == 0 and screens.rank >= 0, "but not in the middle of sending a score")
	screens.close()
	SaveLink.pretend = null
	SuiLink.me = {}
	sui.address = ""
	await _frames(2)


## A phone's browser has no wallet: the list says how the game gets into the wallet's app.
func _test_wallet_app() -> void:
	print("The wallet is an app of its own on phones")
	await SuiLink.sign_out()
	var all := sui.wallets.duplicate()
	var names := func(a: ScoreScreens) -> Array: return a.rows().map(func(r: Dictionary) -> String: return r["name"])
	sui.phone = true
	var a := ScoreScreens.open_sign_in(self)
	_check(names.call(a) == ["Google", "Slush"], "inside the wallet's own browser it is there as on a computer")
	a.close()
	sui.wallets = [all[0]]
	a = ScoreScreens.open_sign_in(self)
	_check(names.call(a) == ["Google", "Sui wallet"], "in the phone's own browser the list ends with a way to it")
	await _frames(2)
	sui.shown_the_way = 0
	_click_on(a, "row:1")
	_check(sui.shown_the_way == 1 and a.view == "sign_in" and a.busy == "" and SuiLink.address() == "", "which the page explains, and nobody is signed in by it")
	a.focus = 0
	a.activate()
	await _until(func() -> bool: return SuiLink.address() != "" and a.busy == "")
	_check(SuiLink.address() != "", "Google works beside it as before")
	await SuiLink.sign_out()
	a.close()
	sui.phone = false
	a = ScoreScreens.open_sign_in(self)
	_check(names.call(a) == ["Google"], "a computer without a wallet doesn't offer an app")
	a.close()
	sui.wallets = all


func _test_controller_sign_in() -> void:
	print("Signing in with a controller")
	await SuiLink.sign_out()
	var press := func(pressed: bool) -> void:
		var e := InputEventJoypadButton.new()
		e.button_index = JOY_BUTTON_A
		e.pressed = pressed
		root.push_input(e, true)
	var click := func(at: Vector2) -> void:
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.position = at
			e.pressed = down
			root.push_input(e, true)
	var a := ScoreScreens.open_sign_in(self)
	await _frames(3)
	press.call(true)
	press.call(false)
	_check(a.busy == "" and a.note == ScoreScreens.NEEDS_CLICK, "a button can't open Google, so the game says what to do")
	click.call(Vector2(900, 600))
	_check(a.busy != "" and a.note == "", "then a click anywhere opens it")
	await _until(func() -> bool: return a.busy == "")
	_check(SuiLink.address() != "", "and he is signed in")
	await SuiLink.sign_out()
	a._go("sign_in")
	press.call(true)
	_action("ui_accept")
	await _until(func() -> bool: return a.busy == "")
	_check(SuiLink.address() != "", "Enter works too")
	await SuiLink.sign_out()
	a._go("sign_in")
	click.call(Vector2(900, 600))
	_check(a.busy == "", "without a controller press before it, a click beside the list does nothing")
	a.focus = 1
	press.call(true)
	_check(a.busy != "", "other wallets open as before")
	await _until(func() -> bool: return a.busy == "")
	a.close()
	await SuiLink.sign_out()


func _key(code: Key, letter := "") -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.unicode = letter.unicode_at(0) if letter != "" else 0
	e.pressed = true
	root.push_input(e, true)


func _test_profile() -> void:
	print("The player's profile")
	await SuiLink.sign_out()
	sui.profiles = {}
	await _card(8000)
	var row := func(what: String) -> void:
		screens.focus = screens.rows().find_custom(func(r: Dictionary) -> bool: return r["do"] == what)
		_check(screens.focus >= 0, "(there is a row for %s)" % what)
		screens.activate()
	row.call("sign_in")
	screens.activate()
	await _until(func() -> bool: return screens.view == "profile")
	_check(screens.view == "profile" and screens._setup and screens.draft_name.length() >= 3, "the first sign-in leads to the setup, with a made-up name (%s)" % screens.draft_name)
	var first := screens.draft_name
	row.call("other_name")
	_check(screens.draft_name != first and screens.draft_name.length() <= SuiLink.NAME_MAX, "another made-up name (%s)" % screens.draft_name)
	row.call("name")
	_check(screens.typing, "the name can be typed")
	for i in 20:
		_key(KEY_BACKSPACE)
	for c in "  Wadé  J<\n7":
		_key(KEY_W if c == "W" else KEY_A, c)
	_check(screens.draft_name == "Wadé J7" and screens.view == "profile", "letters that move or strike are letters here, odd signs stay out (%s)" % screens.draft_name)
	for c in "abcdefghijklmnop":
		_key(KEY_A, c)
	_check(screens.draft_name.length() == SuiLink.NAME_MAX, "16 letters at most")
	for i in 20:
		_key(KEY_BACKSPACE)
	for c in "Wa":
		_key(KEY_A, c)
	_key(KEY_ENTER)
	_check(not screens.typing, "Enter ends it")
	row.call("save")
	_check(screens.note == SuiLink.words("bad_name") and screens.busy == "", "two letters are too few")
	screens.draft_name = "Snow Tusk"
	screens.focus = 2
	screens.draft_face = 6
	_action("ui_accept")
	_action("ui_right")
	_check(screens.picking and screens.draft_face == 7 and screens.view == "profile", "a press on the line leads into the pictures")
	_action("pause")
	_check(not screens.picking and screens.draft_face == 7 and screens.view == "profile" and screens.focus == 2, "and Back leads out again, with the new one")
	screens._hits = [{"r": Rect2(700, 300, 70, 70), "do": "face:14"}] as Array[Dictionary]
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = Vector2(730, 330)
		e.pressed = down
		root.push_input(e, true)
	_check(screens.draft_face == 14, "a click picks one")
	row.call("save")
	await _until(func() -> bool: return screens.view == "over" and screens.rank >= 0)
	_check(screens.rank >= 0 and SuiLink.me["name"] == "Snow Tusk", "saving goes back to the card and sends the score he signed in for")
	screens.show_board()
	await _until(func() -> bool: return screens.board_state == "ready")
	var mine := screens.entries.filter(func(e: Dictionary) -> bool: return e["you"])
	_check(screens.entries[0]["wave"] == sui.entries[0]["wave"], "with the wave each one fell in")
	_check(mine.size() == 1 and mine[0]["name"] == "Snow Tusk" and mine[0]["face"] == 14, "the board shows his name and picture")
	_check(screens.entries.all(func(e: Dictionary) -> bool: return e["face"] >= 0 and e["face"] < SuiLink.FACES), "and everyone else has a picture too")
	screens.close()

	var a := ScoreScreens.open_sign_in(self)
	_check(a.view == "profile" and not a._setup and not a.rows().any(func(r: Dictionary) -> bool: return r["do"] == "save"), "later the menu opens the profile, with nothing to save")
	a._next_face(1)
	_check(a.rows().any(func(r: Dictionary) -> bool: return r["do"] == "save"), "until something is changed")
	await _until(func() -> bool: return a.board_state == "ready")
	sui.fail = "name_refused"
	a._save_profile()
	await _until(func() -> bool: return a.busy == "")
	_check(a.note == SuiLink.words("name_refused") and SuiLink.me["face"] == 14, "a refusal is said, and nothing changes")
	a._save_profile()
	await _until(func() -> bool: return a.busy == "")
	_check(SuiLink.me["face"] == 0 and a.view == "profile", "the second try works")
	a.close()

	await SuiLink.sign_out()
	_check(SuiLink.me.is_empty(), "signing out forgets him")
	sui.profiles = {}
	await _card(8100)
	screens._ask_sign_in(true)
	screens.activate()
	await _until(func() -> bool: return screens.view == "profile")
	row.call("skip")
	await _until(func() -> bool: return screens.rank >= 0)
	_check(screens.rank >= 0 and _names().has("Choose your name and picture"), "\"Not now\" sends the score too, and the card still offers it")
	screens.close()
	await SuiLink.sign_out()
	await _card(8200)
	sui.silent = true
	screens._ask_sign_in(true)
	screens.back()
	sui.silent = false
	screens.close()
	InputDevice.reset()
	sui.typed = "Ọlá\n<b>x"
	_check(SuiLink.name_letter("Ọ") and SuiLink.name_letter("ñ") and not SuiLink.name_letter("<") and not SuiLink.name_letter("你"), "Yoruba's letters are letters")


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.pressed = down
		root.push_input(e, true)


func _stick(at: Vector2) -> void:
	for half: Array in [[JOY_AXIS_LEFT_X, at.x], [JOY_AXIS_LEFT_Y, at.y]]:
		var e := InputEventJoypadMotion.new()
		e.axis = half[0]
		e.axis_value = half[1]
		Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame


## One push of a real stick: it comes in pieces, a little crooked, and is never quite still.
func _push(way: Vector2) -> void:
	for far: float in [0.15, 0.31, 0.64, 0.93, 1.0, 0.97, 1.0, 0.98, 0.7, 0.44, 0.61, 0.2, 0.0]:
		await _stick(way * far + way.orthogonal() * far * 0.3)


## One push of the stick is one step in every menu. (Before, each little change of it was one.)
func _test_menu_steps() -> void:
	print("Menus with a stick")
	await SuiLink.sign_out()
	await SuiLink.sign_in("slush")
	await SuiLink.profile()
	var a := ScoreScreens.open_sign_in(self)
	await _frames(4)
	var ways := []
	for i in 2:
		await _push(Vector2.DOWN)
		ways.append(a.focus)
	_check(ways == [1, 2] and a.rows()[2]["do"] == "face", "one push down is one line, however unsteady the stick is (%s)" % [ways])
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_A
	button.pressed = true
	root.push_input(button, true)
	a.draft_face = 6
	ways.clear()
	for way: Vector2 in [Vector2.DOWN, Vector2.RIGHT, Vector2.UP, Vector2.UP, Vector2.LEFT]:
		await _push(way)
		ways.append(a.draft_face)
	_check(a.picking and ways == [11, 12, 7, 2, 1] and a.focus == 2, "A on the picture: now the stick goes through the pictures, up and down too, and the list stays where it is (%s)" % [ways])
	button = InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_B
	button.pressed = true
	root.push_input(button, true)
	await _push(Vector2.DOWN)
	_check(not a.picking and a.view == "profile" and a.draft_face == 1 and a.focus == 3, "B leads back to the list, and down is the next line there")
	# held down
	a.focus = 0
	var n := a.rows().size()
	for i in 24:
		await _stick(Vector2.DOWN)
	var first := a.focus
	for i in 90:
		await _stick(Vector2(0.0, 0.96 if i % 2 else 1.0))
	_check(first == 1 and a.focus == n - 1, "held down it waits a moment and then runs on, and stops at the end (%d, then %d of %d)" % [first, a.focus, n])
	await _stick(Vector2.ZERO)
	await _push(Vector2.DOWN)
	_check(a.focus == 0, "a new push from the last line leads to the first")
	# he was running when he opened it
	a.close()
	await _frames(4)
	for i in 5:
		await _stick(Vector2.DOWN)
	a = ScoreScreens.open_sign_in(self)
	for i in 60:
		await _stick(Vector2.DOWN)
	_check(a.focus == 0, "a stick that was already held when the menu opened doesn't count until it is let go")
	await _stick(Vector2.ZERO)
	await _push(Vector2.DOWN)
	_check(a.focus == 1, "and then it does")
	a.show_board()
	await _frames(20)
	ways.clear()
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT]:
		await _push(way)
		ways.append(a.which)
	for i in 80:
		await _stick(Vector2.RIGHT)
	ways.append(a.which)
	await _stick(Vector2.ZERO)
	_check(ways == ["hunt", "canyon", "hunt"], "on the leaderboard a push turns to the other tab once, also when it is held (%s)" % [ways])
	a.close()
	await _frames(4)
	# the game menu
	PauseMenu.live = true
	PauseMenu.open(self, "settings")
	await _frames(4)
	var menu := PauseMenu._instance
	var from := menu.focus
	await _push(Vector2.DOWN)
	var one := menu.focus
	await _push(Vector2.UP)
	_check(menu.shown and one == from + 1 and menu.focus == from, "the game menu does the same (%d, %d, %d)" % [from, one, menu.focus])
	menu.close()
	await _frames(4)
	await SuiLink.sign_out()


## What the row "Picture" of a profile says, whether there is something to save, and what can be clicked there.
func _picture(a: ScoreScreens) -> String:
	return a.rows().filter(func(r: Dictionary) -> bool: return r["do"] == "face")[0]["value"]


func _saves(a: ScoreScreens) -> bool:
	return a.rows().any(func(r: Dictionary) -> bool: return r["do"] == "save")


func _hits(a: ScoreScreens, what: String) -> Array:
	return a._hits.filter(func(h: Dictionary) -> bool: return str(h["do"]).begins_with(what))


func _click_on(a: ScoreScreens, what: String) -> void:
	_click((_hits(a, what)[0]["r"] as Rect2).get_center())


## Whoever holds a Mystic Yeti (one of Lofi's NFTs) can take it as their picture.
func _test_yeti_faces() -> void:
	print("Mystic Yetis as pictures")
	await SuiLink.sign_out()
	var google := "0x%064x" % 0xa11ce
	var slush := "0x%064x" % 0x51054
	var before := sui.entries.duplicate()
	var key := func(n: int) -> String: return PretendSui.key_of(n)
	var held := func(numbers: Array, frozen := 0) -> Dictionary:
		return {"yetis": numbers.map(func(n: int) -> Dictionary: return {"n": n, "key": PretendSui.key_of(n)}), "frozen": frozen, "more": 0}
	for who: String in [google, slush]:
		sui.profiles[who] = {"name": "Tester", "face": 2}
	sui.in_wallet = {slush: held.call([1418, 77, 3333])}
	await SuiLink.sign_in("slush")
	await SuiLink.profile()
	var a := ScoreScreens.open_sign_in(self)
	await _frames(1)
	_check(a.yetis_state == "loading" and a.busy == "" and a.yetis.is_empty() and _hits(a, "face:").size() == 15 and a._about_yetis() == "", "nothing waits for the yetis: the profile is there at once, with our fifteen pictures")
	await _until(func() -> bool: return a.yetis_state == "ready")
	_check(a.yetis == [key.call(1418), key.call(77), key.call(3333)] and _picture(a) == "Elder" and not _saves(a), "then theirs join them, and what they had chosen stays chosen")
	await _frames(2)
	_check(_hits(a, "yeti:").size() == 3 and _hits(a, "yetis:").is_empty() and _hits(a, "face:").size() == 15, "in a row of their own under ours")
	var lowest: float = a._hits.map(func(h: Dictionary) -> float: return (h["r"] as Rect2).end.y if str(h["do"]).begins_with("yeti:") else 0.0).max()
	_check(lowest < root.get_visible_rect().size.y - 130.0, "with room for two lines above the hints at the bottom (%.0f of %.0f)" % [lowest, root.get_visible_rect().size.y])
	a.focus = a.rows().find_custom(func(r: Dictionary) -> bool: return r["do"] == "face")
	a.draft_face = 11
	_action("ui_accept")
	var seen := []
	for step: String in ["up", "right", "down", "down", "right", "right", "left", "up", "left", "left"]:
		_action("ui_" + step)
		seen.append(_picture(a))
	_check(seen == ["Big one", "Hide-scraper", "Shaman", "Mystic Yeti #3333", "Mystic Yeti #3333", "Mystic Yeti #3333", "Mystic Yeti #77", "Frost-touched", "Scout", "Scout"],
		"in the pictures it goes up, down, left and right as they lie there, down to theirs, and stops at the edges (%s)" % [seen])
	_action("ui_accept")
	_check(not a.picking and a.rows()[a.focus]["do"] == "face" and _picture(a) == "Scout", "A takes the one he stands on and leads back to the list")
	_action("ui_down")
	_check(a.focus > 0 and a.rows()[a.focus]["do"] == "save" and _picture(a) == "Scout", "and there down is the next line again")
	a.focus = a.rows().find_custom(func(r: Dictionary) -> bool: return r["do"] == "face")
	_action("ui_right")
	_action("ui_down")
	_check(a.picking and _picture(a) == "Mystic Yeti #1418" and a.draft_face == 10, "right leads in as well")
	_action("pause")
	_check(not a.picking and a.view == "profile" and _picture(a) == "Mystic Yeti #1418" and a.draft_face == 10, "Back leads out and keeps it")
	_click_on(a, "yeti:" + key.call(1418))
	_check(a.draft_yeti == key.call(1418) and _saves(a), "a click picks one")
	_click_on(a, "face:4")
	_check(a.draft_yeti == "" and a.draft_face == 4 and _picture(a) == "Lanky", "a click on one of ours takes ours again")
	_click_on(a, "yeti:" + key.call(1418))
	sui.fail = "not_your_yeti"
	a._save_profile()
	await _until(func() -> bool: return a.busy == "")
	_check(a.note == SuiLink.words("not_your_yeti") and SuiLink.me["yeti"] == "", "one that they have sold in the meantime is refused, and they read why")
	a._save_profile()
	await _until(func() -> bool: return a.busy == "")
	_check(sui.profiles[slush] == {"name": "Tester", "face": 4, "yeti": key.call(1418)} and SuiLink.me["yeti"] == key.call(1418) and SuiLink.me["face"] == 4 and not _saves(a), "saved: the yeti, and our picture for where it can't be shown")
	sui.ran("canyon", {"score": 9_999, "wave": 8, "kills": 40, "ms": 400_000})
	await SuiLink.rank_run(true)
	sui.ran("hunt", {"wave": 13, "kills": 31, "ms": 310_000})
	await SuiLink.rank_run(true)
	var mine: Array = (await SuiLink.board())["data"]["entries"].filter(func(e: Dictionary) -> bool: return e["you"])
	var hunt: Dictionary = (await SuiLink.board("hunt"))["data"]["you"]
	_check(mine.size() == 1 and mine[0]["yeti"] == key.call(1418) and mine[0]["face"] == 4 and hunt["yeti"] == key.call(1418), "both leaderboards know it")
	for tab: String in ["canyon", "hunt"]:
		var b := ScoreScreens.open_board(self, tab)
		await _until(func() -> bool: return (b.hunts_state if tab == "hunt" else b.board_state) == "ready")
		await _frames(2)
		_check(YetiFaces._have.has(key.call(1418)), "and the page of the %s asks for its picture" % tab)
		YetiFaces._have.clear()
		b.close()
	a.close()
	await SuiLink.sign_out()
	_check(SuiLink._yetis.is_empty() and SuiLink.me.is_empty(), "signing out forgets them")
	# many of them
	sui.in_wallet[slush] = held.call(range(101, 113))
	await SuiLink.sign_in("slush")
	await SuiLink.profile()
	a = ScoreScreens.open_sign_in(self)
	_check(a.yetis == [key.call(1418)] and _picture(a) == "Mystic Yeti #1418", "the next time their yeti is chosen from the start")
	await _until(func() -> bool: return a.yetis_state == "ready")
	await _frames(2)
	_check(a.yetis.size() == 13 and a.yetis[0] == key.call(1418) and _picture(a) == "Mystic Yeti #1418" and not _saves(a), "one that isn't in the wallet any more stays until they choose another (the server lets go of it by itself)")
	_check(_hits(a, "yeti:").size() == 5 and _hits(a, "yetis:").size() == 1, "of many, five show")
	_click_on(a, "yetis:5")
	await _frames(2)
	_check(a._yetis_from == 5 and _hits(a, "yeti:").size() == 5 and _hits(a, "yetis:").size() == 2, "an arrow turns to the next five")
	_click_on(a, "yetis:10")
	await _frames(2)
	_check(a._yetis_from == 10 and _hits(a, "yeti:").size() == 3 and _hits(a, "yetis:").size() == 1, "and to the last three")
	a.focus = a.rows().find_custom(func(r: Dictionary) -> bool: return r["do"] == "face")
	_action("ui_accept")
	_check(a._yetis_from == 0, "going in turns back to the one they have")
	for i in 6:
		_action("ui_right")
	_check(_picture(a) == "Mystic Yeti #106" and a._yetis_from == 5, "right from the fifth come the next five (%s)" % _picture(a))
	for i in 20:
		_action("ui_right")
	_check(_picture(a) == "Mystic Yeti #112" and a._yetis_from == 10, "up to the last one (%s)" % _picture(a))
	_action("ui_up")
	_check(_picture(a) == "Shaman" and a.draft_yeti == "", "and up to ours, in the same column")
	_action("ui_down")
	_check(_picture(a) == "Mystic Yeti #112", "and down again to the same five")
	_action("ui_accept")
	_check(a.draft_face == 4, "our own picture under it is the one they had before (%d)" % a.draft_face)
	a.close()
	# nobody's
	var about := func(who: String) -> String:
		await SuiLink.sign_out()
		await SuiLink.sign_in(who)
		var fail := sui.fail
		sui.fail = ""
		await SuiLink.profile()
		sui.fail = fail
		var b := ScoreScreens.open_sign_in(self)
		await _until(func() -> bool: return b.yetis_state != "loading")
		await _frames(2)
		var said := b._about_yetis()
		_check(b.yetis.is_empty() and b.busy == "" and b.note == "" and _hits(b, "face:").size() == 15, "(everything else is as always)")
		b.close()
		return said
	sui.profiles[slush] = {"name": "Tester", "face": 2}
	sui.in_wallet = {slush: held.call([], 2)}
	_check((await about.call("google")).contains("Sign in with the wallet that holds it"), "with Google there are none, and they read how it works")
	_check((await about.call("slush")).begins_with("Your Mystic Yetis are still frozen"), "frozen ones have to wait until they are revealed")
	sui.in_wallet = {slush: held.call([], 1)}
	_check((await about.call("slush")).begins_with("Your Mystic Yeti is still frozen"), "and so does a single one")
	SuiLink._yetis = {}
	sui.in_wallet = {}
	_check((await about.call("slush")).contains("Do you hold a Mystic Yeti?"), "a wallet without any reads the same as with Google")
	await SuiLink.sign_out()
	await SuiLink.sign_in("slush")
	await SuiLink.profile()
	sui.fail = "yeti_unknown"
	a = ScoreScreens.open_sign_in(self)
	await _until(func() -> bool: return a.yetis_state != "loading")
	_check(a._about_yetis() == SuiLink.words("yeti_unknown") and a.busy == "" and a.note == "" and SuiLink._yetis.is_empty(), "Sui doesn't answer: it says so, the rest works, and the next time it asks again")
	a.close()
	# the first time
	await SuiLink.sign_out()
	sui.profiles.erase(slush)
	sui.in_wallet = {slush: held.call([758])}
	a = ScoreScreens.open_sign_in(self)
	a.focus = 1
	a.activate()
	await _until(func() -> bool: return a.view == "profile" and a.yetis_state == "ready")
	await _frames(2)
	_check(a._setup and a.yetis == [key.call(758)] and _hits(a, "yeti:").size() == 1, "the very first sign-in shows theirs as well")
	_click_on(a, "yeti:")
	a.focus = a.rows().find_custom(func(r: Dictionary) -> bool: return r["do"] == "save")
	a.activate()
	await _until(func() -> bool: return a.busy == "" and not a._setup)
	_check(sui.profiles[slush].get("yeti") == key.call(758) and a.draft_yeti == key.call(758), "and it is their picture from the start")
	a.close()
	await SuiLink.sign_out()
	sui.in_wallet = {}
	sui.profiles[slush] = {"name": "Tester", "face": 2}
	sui.entries.assign(before)
	sui.hunts = sui.hunts.filter(func(h: Dictionary) -> bool: return h["address"] != slush)
	await _frames(2)


func _test_yeti_pictures() -> void:
	print("Pictures of Mystic Yetis")
	var good := PretendSui.key_of(1418)
	var none := PretendSui.key_of(77)
	var text := PretendSui.key_of(78)
	var wide := PretendSui.key_of(79)
	var webp := func(w: int, h: int) -> String:
		var i := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for n in w * h:
			i.set_pixel(n % w, n / w, Color(randf(), randf(), randf()))
		return Marshalls.raw_to_base64(i.save_webp_to_buffer())
	YetiFaces._have.clear()
	sui.asked.clear()
	sui.pictures = {good: webp.call(64, 64), text: Marshalls.raw_to_base64("this is no picture, it is only a long line of text".to_utf8_buffer()), wide: webp.call(64, 32)}
	_check(YetiFaces.of("") == null and sui.asked.is_empty(), "nobody's yeti is nothing to ask for")
	var at_once := YetiFaces.of(good)
	for i in 5:
		YetiFaces.of(good)
	await _until(func() -> bool: return YetiFaces.of(good) != null)
	_check(at_once == null and YetiFaces.of(good) != null and YetiFaces.of(good).get_width() == 64 and sui.asked == [good], "a picture is asked for once; until it is there the other face stands in")
	for k: String in [none, text, wide]:
		YetiFaces.of(k)
	await _frames(20)
	_check([none, text, wide].all(func(k: String) -> bool: return YetiFaces.of(k) == null) and sui.asked.size() == 4, "one that doesn't come, or is no picture, stays away, and nobody asks again and again")
	for n in range(200, 200 + YetiFaces.MOST):
		YetiFaces.of(PretendSui.key_of(n))
	_check(YetiFaces._have.size() <= YetiFaces.MOST, "never more than %d are kept" % YetiFaces.MOST)
	await _frames(20)
	YetiFaces._have.clear()
	sui.pictures = {}
	var fine := "1418-0a1b2c3d4e5f6071"
	var odd := ["1418", "1418-", "1418-0a1b2c3d4e5f607", "1418-0a1b2c3d4e5f6071x", "0-0a1b2c3d4e5f6071", "5556-0a1b2c3d4e5f6071", "01418-0a1b2c3d4e5f6071", "-5-0a1b2c3d4e5f6071", "1418-0a1b2c3d4e5f60zz", "1418-+a1b2c3d4e5f6071",
		"<b>-0a1b2c3d4e5f6071", "1418-0a1b2c3d4e5f6071".repeat(3), 1418, 1418.0, null, {}, []]
	var through := odd.filter(func(k: Variant) -> bool: return SuiLink._yeti(k) != "")
	_check(through.is_empty() and SuiLink._yeti(fine) == fine and SuiLink._yeti("5555-0a1b2c3d4e5f6071") != "" and SuiLink.yeti_number(fine) == 1418, "keys from outside are looked at closely (%s)" % [through])


func _test_challenge() -> void:
	print("A friend's score to beat")
	await SuiLink.sign_out()
	_check(ScoreScreens.open_challenge(self) == null, "without a challenge nothing opens")
	Challenge.pretend = {"target": {"score": 1200.0, "name": "Snow <b>Tusk\n", "face": 5.0}, "answer": "copied"}
	var t := Challenge.target()
	_check(t["score"] == 1200 and t["name"] == "Snow bTusk" and t["face"] == 5, "the name is cleaned up again (%s)" % t["name"])
	var finished := Progress.finished()
	var ways := func(it: ScoreScreens) -> Array: return it.rows().map(func(r: Dictionary) -> String: return r["do"])
	var a := ScoreScreens.open_challenge(self)
	_check(not finished and a != null and a.view == "challenge" and ways.call(a) == ["leave"], "before he has finished the story there is no way in: survival is still shut")
	Progress.open_to_all = true
	_check(ways.call(a) == ["take", "leave"], "it opens once, with a way in and a way out")
	a.focus = 1
	a.activate()
	await _frames(2)
	_check(not is_instance_valid(a) and ScoreScreens.open_challenge(self) == null, "and not a second time")
	ScoreScreens._challenge_shown = false
	var title := TitleScreen.open(self)
	a = ScoreScreens.open_challenge(self)
	Sound.listening = true
	Sound.heard.clear()
	_key(KEY_DOWN)
	_key(KEY_UP)
	_check(a.focus == 0 and Sound.heard == ["ui_move", "ui_move"], "the score screens have the menu's sounds")
	_key(KEY_ENTER)
	_check(title.leaving and Sound.heard.back() == "ui_choose", "\"Take it\" starts survival from the main menu")
	Sound.listening = false
	title.queue_free()                                 # (before it changes the scene)
	await _frames(2)
	surv.hud.show_survival(600, 2)
	_check((surv.room.get("hud") as StoryHud).objective.ends_with("Beat 1,200"), "the run shows what to beat")
	surv.hud.show_survival(1200, 2)
	_check(not surv.hud._beaten, "as many points are not more points")
	surv.hud.show_survival(1300, 3)
	await _until(func() -> bool: return surv.hud._banner.text.begins_with("You beat"))
	_check(surv.hud._banner.text == "You beat Snow bTusk!" and not (surv.room.get("hud") as StoryHud).objective.contains("Beat"), "and says when it is done")
	await _card(1500)
	var at := _names().find("Challenge a friend")
	_check(at > 0, "the card offers to challenge a friend, to guests too")
	screens.focus = at
	screens.activate()
	await _frames(2)
	_check(screens.note.begins_with("Copied"), "the link is copied")
	screens.activate(true)
	_check(screens.note == ScoreScreens.NEEDS_CLICK_LINK and screens._at_click.is_valid(), "a controller is asked for a click or Enter first")
	screens._at_click.call()
	await _frames(2)
	_check(screens.note.begins_with("Copied") and not screens._at_click.is_valid(), "which then copies it")
	await _card(0)
	_check(not _names().has("Challenge a friend"), "a run with no points is no challenge")
	Challenge.pretend = {"target": {"score": -5.0}}
	_check(Challenge.target().is_empty(), "a senseless number is no challenge")
	_check([50, 1, 0, -1].map(func(n: int) -> String: return ScoreScreens.versus(n, "Ada's 50")) == ["50 points short of Ada's 50", "1 point short of Ada's 50", "Level with Ada's 50", "You beat Ada's 50!"],
		"the end card counts the missing points right")
	Challenge.pretend = {}
	Progress.open_to_all = false
	screens.close()


## The hunt has a ranking of its own, on our server. Its rules are tested in web/tests/hunt.test.js, and the page in page_hunt.test.js. This is the game's
## side: what it asks, what it believes, and what the player reads.
func _test_hunt_ranking() -> void:
	print("Ranking a run")
	await SuiLink.sign_out()
	var google := "0x%064x" % 0xa11ce
	sui.profiles = {google: {"name": "Tester", "face": 2}}
	sui.fail = "offline"
	SuiLink.run_begins("hunt", 7)
	var none := await SuiLink.rank_run()
	_check(SuiLink.run_state()["lost"] == "no_ticket" and none == {"ok": false, "error": "no_ticket"} and SuiLink.words("no_ticket").contains("no connection when this run began"), "without a connection at the beginning it has no place, and says why")
	sui.ran("hunt", {"wave": 13, "kills": 31, "ms": 300_000})
	_check(SuiLink.run_state() == {"number": sui.opened, "id": "0x%064x" % sui.opened, "waves": 13, "told": 13, "closed": true, "lost": ""}, "with one, Sui knows all of it")
	_check(await SuiLink.rank_run() == {"ok": false, "error": "sign_in"}, "a guest has to sign in first")
	await SuiLink.sign_in("google")
	var first := await SuiLink.rank_run()
	_check(first == {"ok": true, "data": {"rank": 5, "best": true}}, "then the hunt they have just had gets its place (%s)" % [first])
	sui.ran("hunt", {"wave": 9, "kills": 12, "ms": 200_000})
	sui.signed.clear()
	_check(await SuiLink.rank_run() == {"ok": true, "data": {"rank": 5, "best": false}} and sui.signed.is_empty(), "a shorter one is not their best: they stay where they are, and nothing is signed for it")
	var all: Dictionary = (await SuiLink.board("hunt"))["data"]
	var mine: Array = all["entries"].filter(func(e: Dictionary) -> bool: return e["you"])
	_check(mine.size() == 1 and mine[0] == all["you"] and mine[0] == {"rank": 5, "name": "Tester", "short": "0x0000...11ce", "address": google, "face": 2, "yeti": "", "you": true, "score": 0, "wave": 13, "kills": 31, "ms": 300_000, "level": 7, "run": google},
		"the leaderboard says who, how long, up to which wave, how many and with which level (%s)" % [mine[0]])
	_check(all["entries"].all(func(e: Dictionary) -> bool: return e["face"] >= 0 and e["face"] < SuiLink.FACES), "and everyone has a picture")
	for i in 30:
		sui.hunts.push_front({"address": "0x%064x" % (0xcafe00 + i), "score": 0, "wave": 21, "kills": 60, "ms": 500_000 + i * 1000, "level": 15})
	all = (await SuiLink.board("hunt"))["data"]
	_check(all["entries"].size() == SuiLink.ON_BOARD and all["you"]["rank"] == 35 and all["entries"].all(func(e: Dictionary) -> bool: return not e["you"]), "twenty are shown, and further down they still find themselves (number %d)" % all["you"]["rank"])
	await SuiLink.sign_out()
	_check((await SuiLink.board("hunt"))["data"]["you"] == {}, "a guest reads it too, and has no row")
	# a wallet
	await SuiLink.sign_in("slush")
	sui.ran("hunt", {"wave": 9, "kills": 12, "ms": 200_000})
	_check(await SuiLink.rank_run() == {"ok": false, "error": "prove"} and SuiLink.words("prove").contains("has to sign"), "a wallet has to sign: it is not opened before they press, and they hear why")
	_check(await SuiLink.rank_run(true) == {"ok": true, "data": {"rank": 40, "best": true}}, "then it goes through, behind whoever has held out just as long")
	await SuiLink.sign_out()
	# what comes from outside
	var odd := SuiLink._rows({"entries": [{"rank": -4.0, "address": "0x1\n" + "a".repeat(200), "short": "0xab...cdef", "name": "a\nb\u202Ec" + "x".repeat(99), "face": 99.0, "ms": -5.0, "wave": 0.0, "kills": "many", "level": 77.0, "you": "yes"},
		"nonsense", {"rank": 900.0}, {}] + range(40).map(func(_i: int) -> Dictionary: return {"rank": 1.0}), "you": "me"})
	var e: Dictionary = odd["entries"][0]
	_check(odd["entries"].size() == 19 and odd["you"] == {} and e["rank"] == 1 and e["address"].length() == 65 and e["name"].length() == 14 and e["face"] == SuiLink._face(-1, "cdef") and not e["you"], "whatever comes from outside is cut to what can be shown (%d rows, %s)" % [odd["entries"].size(), e["name"]])
	_check([e["ms"], e["wave"], e["kills"], e["level"], odd["entries"][1]["rank"], odd["entries"][18]["rank"]] == [0, 1, 0, Growth.TOP, 2, 19], "and numbers stay in their bounds")
	_check(SuiLink._rows({"entries": []}) == {"entries": [], "you": {}}, "nothing at all is an empty leaderboard")
	var told := {}
	for code in ["sign_in", "prove", "no_ticket", "old_ticket", "run_refused", "daily_limit", "slow_down", "offline", "not_signed_in", "month_full", "no_answer"]:
		sui.fail = code
		var a := await SuiLink.board("hunt")
		told[SuiLink.words(a["error"])] = code
	_check(told.size() == 11 and not told.has(SuiLink.words("something_new")), "each thing that can go wrong has words of its own")
	sui.hunts = sui.hunts.filter(func(h: Dictionary) -> bool: return not (h["address"] in [google, "0x%064x" % 0x51054] or str(h["address"]).contains("cafe")))


## What the player sees of it: the hunt's own page at the end, and its tab on the leaderboard.
func _test_hunt_screens() -> void:
	print("The hunt's page and its tab")
	await SuiLink.sign_out()
	Hunt.from_wave = 1
	var google := "0x%064x" % 0xa11ce
	sui.profiles = {google: {"name": "Tester", "face": 2}}
	var over := Node.new()                                  # (stands for the hunt that is over)
	root.add_child(over)
	var run := {"time_ms": 300_000, "kills": 31, "level": 7, "wave": 13, "best_ms": 300_000, "record": true}
	var names := func(p: HuntPage) -> Array: return p.items().map(func(r: Dictionary) -> String: return r["name"])
	var other := func() -> ScoreScreens:
		var all := root.get_children().filter(func(n: Node) -> bool: return n is ScoreScreens and n != screens and not n.is_queued_for_deletion())
		return all.back() if all else null
	var choose := func(p: HuntPage, what: String) -> void:
		p.focus = p.items().find_custom(func(r: Dictionary) -> bool: return r["do"] == what)
		p.activate()
	var ran := func(ms: int) -> void: sui.ran("hunt", {"wave": 1 + floori(ms / 25_000.0), "kills": 31, "ms": ms})
	# a guest
	ran.call(300_000)
	var page := HuntPage.show_run(over, run)
	await _frames(20)
	_check(names.call(page) == ["Once more", "Put it on the leaderboard", "See the leaderboard", "See the proof on Sui", "Main menu"] and page.place == -1 and page.about()[0] == "", "a guest can play on, or put it on the leaderboard: nothing is sent for them")
	_check(page.items()[1]["text"].begins_with("Sign in once") and page.number == sui.opened, "and reads that they sign in for it, and the run's number on Sui")
	var this := "0x%064x" % sui.opened
	sui.proof_shown.clear()
	choose.call(page, "proof")
	_check(sui.proof_shown == [this] and other.call() == null and page.visible, "with a key or the mouse the proof of this very hunt opens at once")
	for by: String in ["touch", "pad"]:
		TouchControls.active = by == "touch"
		InputDevice.family = "pad" if by == "pad" else "kbm"
		sui.proof_shown.clear()
		choose.call(page, "proof")
		await _frames(2)
		var board: ScoreScreens = other.call()
		_check(board != null and sui.proof_shown.is_empty() and board.note == (ScoreScreens.NEEDS_CLICK_PROOF if by == "pad" else ""), "%s: browsers don't open a page for that press%s" % [by, ", so it asks for a click" if by == "pad" else ""])
		for down: bool in ([true, false] if by == "pad" else [false]):
			var ev: InputEvent = InputEventMouseButton.new() if by == "pad" else InputEventScreenTouch.new()
			if ev is InputEventMouseButton:
				ev.button_index = MOUSE_BUTTON_LEFT
			ev.position = Vector2(640, 300)
			ev.pressed = down
			root.push_input(ev, true)
		_check(sui.proof_shown == [this], "%s: %s it does" % [by, "with the click" if by == "pad" else "when the finger is lifted"])
		for down: bool in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.position = Vector2(640, 300)
			ev.pressed = down
			root.push_input(ev, true)
		_check(sui.proof_shown.size() == 1, "%s: and only once" % by)
		board._t = 1.0
		board.activate()
		_check(sui.proof_shown == [this, this], "%s: its own line there leads to this hunt too" % by)
		board.back()
		await _frames(3)
		_check(page.visible and paused and other.call() == null, "%s: Back leads to the hunt's page again" % by)
	TouchControls.active = false
	InputDevice.reset()
	page.focus = 1
	choose.call(page, "sign_in")
	await _frames(3)
	var s: ScoreScreens = other.call()
	_check(s != null and s.view == "sign_in" and not page.visible, "the sign-in list lies over the page")
	s.back()
	await _frames(3)
	_check(page.visible and paused and page.place == -1 and not page.sending and other.call() == null, "backed out of it: the page is there again, and nothing has happened")
	choose.call(page, "sign_in")
	await _frames(3)
	s = other.call()
	s.focus = 0
	s.activate()                                            # Google
	await _until(func() -> bool: return page.place > 0)
	_check(page.place == 5 and page.best and page.visible and paused and other.call() == null, "signed in: it closes by itself, and the hunt they have just had is on its way (number %d)" % page.place)
	var pop := RankPop.showing()
	_check(pop != null and pop.place == 5 and pop.what.ends_with(", 5:00"), "a sign springs up here too (%s)" % (pop.what if pop else "none"))
	_check(page.about() == ["Number 5 on the leaderboard", PauseMenu.GOLD] and names.call(page) == ["Once more", "See the leaderboard", "See the proof on Sui", "Main menu"], "the page says which place they took, and doesn't ask again")
	# the board, on the hunt's tab
	choose.call(page, "board")
	await _frames(30)
	s = other.call()
	_check(s.view == "board" and s.which == "hunt" and s.hunts_state == "ready" and s.hunts.size() == 13 and s.board_state == "" and s.rows().size() == 1, "from there the leaderboard opens on the hunt")
	var key := func(event: InputEvent) -> void:
		root.push_input(event, true)
	var rb := InputEventJoypadButton.new()
	rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	rb.pressed = true
	key.call(rb)
	await _frames(30)
	_check(s.which == "canyon" and s.board_state == "ready" and not s.entries.is_empty(), "RB: the canyon's scores")
	s.hunts[0]["name"] = "still here"
	_action("ui_left")
	await _frames(2)
	_check(s.which == "hunt" and s.hunts_state == "ready" and s.hunts[0]["name"] == "still here", "and back with the arrow, without fetching it anew")
	var q := InputEventKey.new()
	q.physical_keycode = KEY_Q
	q.pressed = true
	key.call(q)
	await _frames(2)
	_check(s.which == "canyon", "Q does it, too")
	var tab: Dictionary = s._hits.filter(func(h: Dictionary) -> bool: return h["do"] == "tab:hunt")[0] if s._hits.any(func(h: Dictionary) -> bool: return h["do"] == "tab:hunt") else {}
	if tab:
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			click.position = (tab["r"] as Rect2).get_center()
			key.call(click)
		await _frames(2)
	_check(not tab.is_empty() and s.which == "hunt", "and a click on its name")
	s.back()
	await _frames(3)
	_check(page.visible and paused and page.place == 5, "back from the board: the page is still there")
	page.close()
	await _frames(2)
	# the next one, shorter
	ran.call(200_000)
	page = HuntPage.show_run(over, run.merged({"time_ms": 200_000, "wave": 9, "record": false}, true))
	page.focus = 3
	_check(page.sending and page.about()[0].begins_with("Sending it") and names.call(page) == ["Once more", "See the leaderboard", "See the proof on Sui", "Main menu"], "who is signed in has nothing to do: it is on its way at once")
	await _until(func() -> bool: return page.place > 0)
	_check(RankPop.showing() == null or RankPop.showing()._t > RankPop.COMES + RankPop.STAYS, "no sign for a shorter one")
	_check(page.about()[0] == "Your best hunt is number 5 on the leaderboard" and page.items()[page.focus]["do"] == "leave", "a shorter one changes nothing there, and the chosen row stays the chosen one")
	page.close()
	await _frames(2)
	# a bad connection
	ran.call(250_000)
	sui.fail = "offline"
	page = HuntPage.show_run(over, run)
	await _until(func() -> bool: return page.error != "")
	_check(page.about()[0] == SuiLink.words("offline") and names.call(page)[1] == "Put it on the leaderboard" and page.items()[1]["tag"]["text"] == "Try again", "no connection: it says so and can be sent once more")
	choose.call(page, "send")
	await _until(func() -> bool: return page.place > 0)
	_check(page.place == 5, "and then it goes")
	page.close()
	sui.fail = "offline"
	ran.call(300_000)
	page = HuntPage.show_run(over, run)
	await _until(func() -> bool: return page.error != "")
	_check(page.error == "no_ticket" and page.number == 0 and names.call(page) == ["Once more", "See the leaderboard", "Main menu"] and page.about()[0].contains("The next one can"), "a hunt that began without a connection can't: it says why, and offers nothing that wouldn't help")
	page.close()
	await _frames(2)
	# a wallet
	await SuiLink.sign_out()
	await SuiLink.sign_in("slush")
	ran.call(300_000)
	page = HuntPage.show_run(over, run)
	await _until(func() -> bool: return page.error != "")
	_check(page.error == "prove" and page.items()[1]["do"] == "send" and page.items()[1]["tag"]["text"] == "Go on", "a wallet is not opened behind their back: they press for it")
	choose.call(page, "send")
	await _until(func() -> bool: return page.place > 0)
	_check(page.place > 0 and page.about()[1] == PauseMenu.GOLD, "then it is on the leaderboard")
	page.close()
	await _frames(2)
	# somebody who has never been here: a name first, then the hunt
	await SuiLink.sign_out()
	sui.profiles = {}
	ran.call(310_000)
	page = HuntPage.show_run(over, run)
	choose.call(page, "sign_in")
	await _frames(3)
	s = other.call()
	s.focus = 0
	s.activate()
	await _until(func() -> bool: return s.view == "profile")
	_check(s._setup and not page.visible and page.place == -1, "the first time they choose a name and a picture")
	s.focus = s.rows().find_custom(func(r: Dictionary) -> bool: return r["do"] == "save")
	s.activate()
	await _until(func() -> bool: return page.place > 0)
	_check(page.visible and page.place > 0 and other.call() == null, "and then the hunt goes on its way")
	page.close()
	await _frames(2)
	# far down
	for i in 30:
		sui.hunts.push_front({"address": "0x%064x" % (0xcafe00 + i), "score": 0, "wave": 21, "ms": 500_000 + i * 1000, "kills": 60, "level": 15})
	s = ScoreScreens.open_board(self, "hunt")
	await _frames(30)
	_check(s.hunts.size() == 20 and s.own_hunt["rank"] == 35 and not s.hunts.any(func(e: Dictionary) -> bool: return e["you"]), "further down than the twenty the board still knows where they are (number %d)" % s.own_hunt["rank"])
	s.close()
	# one begun further on, to try something out
	Hunt.from_wave = 15
	page = HuntPage.show_run(over, run)
	_check(names.call(page) == ["Once more", "Main menu"] and not page.sending, "a hunt that was begun in a later wave has nothing to do with it")
	page.close()
	Hunt.from_wave = 1
	over.free()
	await SuiLink.sign_out()
	paused = false
	PauseMenu.trading = null
	sui.hunts = sui.hunts.filter(func(h: Dictionary) -> bool: return not (h["address"] in [google, "0x%064x" % 0x51054] or str(h["address"]).contains("cafe")))
	for who in [0xa11ce, 0x51054]:
		sui.profiles["0x%064x" % who] = {"name": "Tester", "face": 2}


func _test_tips() -> void:
	print("Tips in the first run")
	var tips := SurvivalTips.new()
	root.add_child(tips)
	tips.start()
	tips._process(1.7)
	_check(tips.tip == "attack", "first how to attack")
	for i in 3:
		tips._did("attack")
	tips._process(1.0)
	_check(tips.tip == "attack", "it stays long enough to read")
	tips._process(1.5)
	_check(tips.tip == "" and tips.seen.has("attack"), "and goes once he has done it")
	tips._did("flash")
	tips._process(1.3)
	_check(tips.tip == "roll", "then the roll")
	tips._process(0.5)
	tips.stop()
	_check(tips.tip == "" and tips._alpha == 0.0, "none stays behind the end card, which pauses the game")
	tips.start()
	tips._process(1.7)
	tips._process(SurvivalTips.SHOW + 0.1)
	tips._process(1.3)
	_check(tips.tip == "" and tips.seen.has("flash") and not tips._on, "what he found out alone is not explained")
	var again := SurvivalTips.new()
	root.add_child(again)
	again.start()
	again._process(1.7)
	_check(again.tip == "", "and the next run is left in peace")
	InputDevice.reset()
	_check(SurvivalTips.words("roll")[0] == "Space" and SurvivalTips.words("flash")[0] == "Q", "with the keys he plays with")
	var touch := TouchControls.active
	TouchControls.active = true
	_check(SurvivalTips.TIPS.all(func(row: Array) -> bool: return SurvivalTips.words(row[0]) == PackedStringArray(["", row[2]])), "and none on a phone, which has no keys")
	TouchControls.active = touch
	tips.queue_free()
	again.queue_free()
	DirAccess.remove_absolute(SurvivalTips.file)


func _test_outside_text() -> void:
	print("Text from outside")
	_check(SuiLink._plain("a\nb\u202Ec[url]" + "x".repeat(99), 24).length() <= 24, "names are cut short")
	_check(SuiLink._plain("a\nb\u202Ec", 24) == "abc", "and lose hidden characters")
	_check(SuiLink._whole("99") == 0 and SuiLink._whole(-5.0) == 0 and SuiLink._whole(7.0) == 7, "numbers must be numbers")
	var id := "0x" + "0b".repeat(32)
	_check(SuiLink._id(id) == id and ["", null, 7, id + "0", id.to_upper(), "0x" + "-1".repeat(32), "0x');alert(1);('" + "0".repeat(48)].all(func(v: Variant) -> bool: return SuiLink._id(v) == ""), "and an object's address is nothing but that")
	_check(ScoreScreens.commas(1234567) == "1,234,567" and ScoreScreens.commas(999) == "999", "big scores get commas")
