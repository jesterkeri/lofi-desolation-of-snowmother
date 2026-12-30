extends RefCounted
## The hands of a robot that plays like a person and can fall (tests/soak_trail.gd, tests/soak_waves.gd): it runs at whoever is nearest, strikes, rolls out of the way
## of the blows it sees coming in time (skill = how often), and drinks when it is hurt. What he owns it uses: the vines on two, the tornado on three or on a mammoth.

const MOVES := ["move_left", "move_right", "move_up", "move_down"]
const TAPS := ["attack", "roll", "flask", "vine", "tornado", "golem"]

var lofi: Lofi
var skill := 0.7
var mine: Array = []                        ## whom it goes for; everybody else only when they are after it (empty: everybody)
var _tapped := {}
var _sees := {}


func _init(who: Lofi, how_good: float) -> void:
	lofi = who
	skill = how_good
	if "--no-aim" in OS.get_cmdline_user_args():      # without the soft aim (soft_target.gd), to see what it is worth
		lofi.tuning.target_range = 0.0


func steer(v: Vector2) -> void:
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for j in 4:
		if parts[j] > 0.12:
			Input.action_press(MOVES[j], parts[j])
		elif Input.is_action_pressed(MOVES[j]):
			Input.action_release(MOVES[j])


func let_go() -> void:
	for a: String in MOVES + TAPS:
		if Input.is_action_pressed(a):
			Input.action_release(a)


func tap(a: String) -> void:
	if Engine.get_physics_frames() - int(_tapped.get(a, -99)) < 9:
		return
	_tapped[a] = Engine.get_physics_frames()
	Input.action_press(a)


func _notice(e: Node, what: String) -> bool:
	var key := "%d %s %d" % [e.get_instance_id(), what, int(Engine.get_physics_frames() / 80.0)]
	if not _sees.has(key):
		_sees[key] = randf() < skill
	return _sees[key]


## Is its blow about to land? (Whoever rolls as soon as an enemy draws back is too early: they follow him until just before it.)
func _due(e: Node2D) -> bool:
	if e is DireWolf:
		return e.state == DireWolf.S.WINDUP and e._crouch - e._t < 0.12 or e.state == DireWolf.S.LUNGE and e._t < 0.08
	if e is YetiMob and e.state in [YetiMob.S.SWING, YetiMob.S.SMASH]:
		var st: Vector2 = e.call("_strike")
		return float(e.get("_clip")) > st.x - 0.17 and float(e.get("_clip")) < st.y
	return false


## One frame of play. toward = where it goes when nobody is near.
func play(toward: Vector2) -> void:
	for a: String in TAPS:
		if Input.is_action_pressed(a) and Engine.get_physics_frames() - int(_tapped.get(a, -99)) >= 3:
			Input.action_release(a)
	if DialogueBox.active:                                    # a talk: on with it
		tap("attack")
		return
	if lofi.state in [Lofi.State.ROLL, Lofi.State.FLASH_STEP, Lofi.State.TORNADO]:
		return
	var here := lofi.global_position
	var foes: Array = lofi.get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return e is Node2D and int(e.get("hp")) > 0 and (e as Node2D).global_position.distance_to(here) < 1200.0 and (mine.is_empty() or e in mine or e.get("target") == lofi))
	foes.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.distance_to(here) < b.global_position.distance_to(here))
	var near: float = foes[0].global_position.distance_to(here) if foes else INF
	for e: Node2D in foes.slice(0, 4):
		if e.global_position.distance_to(here) < 330.0 and _due(e) and _notice(e, str(e.get("state"))) and lofi.can_roll() and lofi._roll_cooldown <= 0.0:
			steer((here - e.global_position).orthogonal().normalized() * (1.0 if e.get_instance_id() % 2 else -1.0))
			tap("roll")
			return
	if lofi.flasks > 0 and lofi.hp < lofi.max_hp * 0.42 and (near > 380.0 or lofi.hp < lofi.max_hp * 0.22):
		tap("flask")                                               # (and on it goes: he can run and turn while he drinks)
	if near < 900.0 and calls():
		return
	var giants := foes.filter(func(e: Node2D) -> bool: return e is Mammoth)
	if not giants.is_empty():
		var small := foes.filter(func(e: Node2D) -> bool: return not e is Mammoth and e.global_position.distance_to(here) < 230.0)
		if small.is_empty() or giants[0].state in [Mammoth.S.CHARGE, Mammoth.S.TOSS] and giants[0].global_position.distance_to(here) < 700.0:
			_against(giants[0])
			return
		foes = small
		near = foes[0].global_position.distance_to(here)
	if near < 420.0:
		var to: Vector2 = foes[0].global_position - here
		if foes.size() > 2 and lofi.knows_tornado() and lofi.tornado_ready() >= 1.0:
			steer(to.normalized())
			tap("tornado")
			return
		steer(Vector2(to.x, to.y * 1.5).normalized() * (0.5 if near < 90.0 else 1.0))
		if near < 210.0:
			tap("vine" if lofi.knows_vines() and lofi.vines_ready() >= 1.0 and foes.size() > 1 else "attack")
		return
	var goal: Vector2 = foes[0].global_position if foes else toward
	steer((goal - here).normalized() if here.distance_to(goal) > 120.0 else Vector2.ZERO)


## --golem: he has bought him, whether he is switched on yet or not, with his drawings or without.
static func has_golem() -> void:
	if "--golem" in OS.get_cmdline_user_args():
		Golem.live = true
		Golem.blind = true
		Progress.owned["golem"] = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--temper="):
				Golem.ANGRY = float(a.get_slice("=", 1))
			if a.begins_with("--keen="):
				Golem.KEEN = float(a.get_slice("=", 1))


var _rests := "--rests" in OS.get_cmdline_user_args()
var sent := 0                    ## how often he has sent his golem away
var golems := []                 ## each of his golems: how long it has lived (seconds), how often its blows have met somebody, the share of its time in a blow, near Lofi (600 floor px), with somebody after it
var _last_golem := 0

## Call it every step.
func watch_golem() -> void:
	var g := Golem.one(lofi.get_tree())
	if g == null or not g.up():
		return
	if g.get_instance_id() != _last_golem:
		_last_golem = g.get_instance_id()
		golems.append([0.0, 0, 0.0, 0.0, 0.0])
	golems[-1][0] += 1.0 / 60.0
	golems[-1][1] = g.struck
	golems[-1][2] += float(g.doing == Golem.D.BLOW) / 60.0
	golems[-1][3] += float(Golem._floor(g.global_position - lofi.global_position).length() < 600.0) / 60.0
	golems[-1][4] += float(lofi.get_tree().get_nodes_in_group("enemies").any(func(e: Node) -> bool: return e.get("target") == g)) / 60.0


func about_golems() -> String:
	return "" if golems.is_empty() else " | golems: " + ", ".join(golems.map(func(g: Array) -> String: return "%d s, %d hits, striking %d%%, near him %d%%, hunted %d%%" % [g[0], g[1], 100.0 * g[2] / g[0], 100.0 * g[3] / g[0], 100.0 * g[4] / g[0]])) + " | sent away %d times | his attacks %s" % [sent, Golem.tally]


## Calls the golem as soon as that can be done. --rests: and sends him away before he falls, as a good player would, and has him back when he has recovered.
func calls() -> bool:
	if not lofi.knows_golem() or lofi.state in [Lofi.State.ROLL, Lofi.State.VINE]:
		return false
	var g := Golem.one(lofi.get_tree())
	if g:
		if _rests and g.up() and not g._leaves and g.hp < g.max_hp * 0.2:
			tap("golem")
			sent += 1
			return true
		return false
	if lofi.golem_ready() < 1.0 or _rests and lofi.golem_life < 0.8:
		return false
	tap("golem")
	return true


## The mammoth: at its side, where the spears are; away from the tusks, the stomp and its way when it charges (as tests/probe_boss.gd does it).
func _against(m: Mammoth) -> void:
	var to := Mammoth._floor(m.global_position - lofi.global_position)
	var d := Mammoth._floor(m.near_point(lofi.global_position) - lofi.global_position)
	var front := m._floor_dir()
	var side := front.orthogonal() * (1.0 if front.orthogonal().dot(-to) >= 0.0 else -1.0)
	if lofi.knows_tornado() and lofi.tornado_ready() >= 1.0 and to.length() < 900.0 and m.state in [Mammoth.S.OPEN, Mammoth.S.FLINCH, Mammoth.S.STALK, Mammoth.S.SKID]:
		steer(Mammoth._screen(to.normalized()).normalized())
		tap("tornado")
		return
	for ice: Node in lofi.get_tree().get_nodes_in_group("ice_fall"):
		if ice is IceFall and not (ice as IceFall).landed and (ice as IceFall)._t > 0.25:
			var off := Mammoth._floor(lofi.global_position - (ice as IceFall).global_position)
			if off.length() < IceFall.WIDE + 30.0 and _notice(ice, "ice"):
				steer(Mammoth._screen(off.normalized() if off.length() > 1.0 else side).normalized())
				return
	match m.state:
		Mammoth.S.TUSK:
			if m._clip < m._strike("tusk").y and to.length() < Mammoth.TUSKS + 90.0 and to.length() > Mammoth.NEAR_TUSKS and not m.at_the_spears(lofi.global_position) and _notice(m, "tusk"):
				steer(Mammoth._screen(side * 0.9 - to.normalized() * 0.5).normalized())
				if m._clip > m._strike("tusk").x - 0.1 and lofi.can_roll():
					tap("roll")
				return
		Mammoth.S.BRACE:
			steer(Mammoth._screen(side).normalized())
			return
		Mammoth.S.CHARGE, Mammoth.S.TOSS:
			if -to.dot(m._dir) > 0.0 and to.length() < Mammoth.TUSKS + 420.0 and _notice(m, "charge"):
				steer(Mammoth._screen(side).normalized())
				if to.length() < Mammoth.TUSKS + (70.0 if m.state == Mammoth.S.CHARGE else -40.0) and lofi.can_roll():
					tap("roll")
				return
		Mammoth.S.STOMP:
			var feet := to + front * Mammoth.LONG * 0.8
			if not m._landed and feet.length() < m.stomp_reach + 40.0 and _notice(m, "stomp"):
				steer(Mammoth._screen(-feet.normalized()).normalized())
				if m._clip > m._strike("stomp").x - 0.3 and lofi.can_roll():
					tap("roll")
				return
	if m.state in [Mammoth.S.OPEN, Mammoth.S.FLINCH, Mammoth.S.STALK, Mammoth.S.SKID, Mammoth.S.ROAR] or m.at_the_spears(lofi.global_position):
		var goal := m.global_position + Mammoth._screen(side * (Mammoth.WIDE + 95.0) - front * 60.0)
		if d.length() < 125.0 and m.at_the_spears(lofi.global_position):
			steer(Mammoth._screen(d.normalized()).normalized() * 0.4)
			tap("attack")
		else:
			steer(Mammoth._screen(Mammoth._floor(goal - lofi.global_position).normalized()).normalized())
	else:
		steer(Vector2.ZERO)
