class_name Survival
extends Node
## Survival mode: it feeds the leaderboard. Waves of dire wolves, Ullr's yetis, human hunters and now and then a mammoth, until Lofi falls; score for
## every one of them (more for a slam kill) and for every wave cleared; a little health back between waves. The waves come from data/survival_waves.json;
## past the end of the table every wave brings more than the last. Everyone in it has the wave's own number for a level (Growth: health, defence, blows
## and poise, and all of it counts for more when that is above Lofi's own), and from the fourth on they run a little faster too. It is played in the Bone
## Canyon, where Lofi has fought the mammoth: a level of its own with only that canyon in it, so the village doesn't have to be loaded for it.

signal wave_started(n: int)
signal game_over(score: int, wave: int, kills: int)

const WAVES := "res://data/survival_waves.json"
const FLOW := preload("res://scripts/fx/points_flow.gd")
const PAIR := preload("res://scripts/enemies/mammoth_pair.gd")
const ARENA := "res://scenes/levels/BoneCanyon.tscn"

@export var start := Vector2(22720, -4960)        ## where Lofi stands (world px): open ground before the bones, so one sees at once where this is
@export var comes_from := Vector2(900, 1800)      ## floor px from Lofi, at least and at most, where the others come in: just outside his picture
@export var wave_break := 2.4                     ## seconds between waves
@export var heal_per_wave := 15                   ## in percent of his health
@export var wolf_points := 100
@export var hunter_points := 150                  ## the human ones
@export var yeti_points := 200
@export var dagger_points := 250
@export var shield_points := 300
@export var slam_bonus := 50
@export var mammoth_points := 1000                ## (Sui adds the points up as well, so these stand in move/sources/runs.move too: tests/test_sui.gd compares them)
@export var wave_points := 250                    ## times the wave number

var score := 0
var wave := 0
var kills := 0
var cleared := 0                                  ## waves cleared: what the leaderboard counts
var run_time := 0.0                               ## seconds of play, from the first wait (not while the drawings load)
var news: RunNews                                 ## tells Sui wave by wave what happens; null = this one doesn't count (localhost/?wave=6)
var over := false
var lofi: Lofi
var world: Node2D
var room: Room
var land: Outland                                 ## the canyon's pictures
var lit := false                                  ## they are up: he sees where he is, and it can begin
var walls := PackedVector2Array()                 ## the foot of its rocks, all the way round
var ground := PackedVector2Array()                ## where the middle of a mammoth may go: far enough from the rocks and stones that it can turn round
var hud: GameHud
var _waves: Array = []
var _to_spawn: Array[String] = []                 ## who is still to come in this wave: "wolf", "yeti" (with his tusks), "dagger", "shield", "clubber", "spearman" or "mammoth"
var _pending := 0                                 ## wolves announced (smoke) but not in yet
var _gap := 1.0
var _gap_t := 0.0
var _max_alive := 3
var _speed_scale := 1.0
var _break_t := 0.0
var _in_break := true
var _wolves_in := false                           ## their drawings are loaded
var _yetis_in := false
var _waited := 0.0                                ## seconds since the last word about it
var _giants: Array = []                           ## this wave's mammoths
var _corners: Array[Vector2] = []                 ## where they came in
var _giants_hp := 1                               ## what they had together
var _owed := 0                                    ## mammoths whose drawings were not here in time: they come with the next wave
var _asked := false
var _wanted := {}                                 ## the newer yetis and the hunters whose drawings have been asked for
var _lean := Vector2.ZERO

static var from_wave := 1                         ## localhost/?wave=6: it begins there, for looking at a later wave


func _ready() -> void:
	Progress.bring_along()                                # his level and what he has bought in the story
	Golem.way = _lead
	tree_exited.connect(func() -> void:
		if Golem.way.get_object() == self:
			Golem.way = Callable())
	if from_wave == 1:
		news = RunNews.new("canyon")                      # (first of all: Sui should know the run by the time the first wolf comes)
	LateArt.want("arena")                                 # before everything else the page still fetches: the canyon, and those who come first
	LateArt.want("wolves")
	LateArt.want("yeti")
	LateArt.when("wolves", func() -> void:
		await BeastView.warm_slowly("dire_wolf", get_tree())
		_wolves_in = true)
	LateArt.when("yeti", func() -> void:
		await BeastView.warm_slowly("yeti_club", get_tree())
		_yetis_in = true)
	room = load(ARENA).instantiate()
	lofi = room.find_child("Lofi", true, false) as Lofi
	lofi.position = start
	world = lofi.get_parent() as Node2D
	land = room.get_node("Canyon") as Outland
	_put_up_the_rocks()
	add_child(room)
	DayNight.hour = DayNight.START                        # every run begins at the same hour
	DayNight.put_into(room, lofi)
	FoeTags.put_into(room, lofi)
	lofi.max_hp = Growth.lofi_health(lofi.tuning.max_hp)
	lofi.hp = lofi.max_hp
	lofi.died.connect(_on_lofi_died)
	_waves = JSON.parse_string(FileAccess.get_file_as_string(WAVES))
	hud = GameHud.new()
	hud.story = room.hud                                  # it shows health, wave and score
	add_child(hud)
	hud.bind(lofi)
	hud.retry.connect(restart)
	hud.show_survival(0, 0)
	_in_break = true
	_break_t = 1.2
	if from_wave > 1:
		wave = from_wave - 1
		_fetch_the_yetis()
		_fetch_the_mammoth()


## What is solid in here, the same as when he fought the mammoth: the foot of the rocks all the way round (the cleft he came through then is shut), and what lies about.
func _put_up_the_rocks() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(land.data_path))
	walls = BossGate._points(d["walk"])
	var stones: Array[PackedVector2Array] = []
	for h: Array in d["holes"]:
		stones.append(BossGate._points(h))
	world.add_child(BossGate.solid(walls, stones))
	ground = Mammoth.inwards(walls, stones)


var _dark_t := 0.0

## A dark sheet lies over the canyon until its pictures are up, so nobody ever sees an empty floor; then it lifts. (In the browser they may still be on their way. What
## can't be had at all doesn't hold up the run.)
func _process(delta: float) -> void:
	_dark_t += delta
	var sheet := room.get_node("Dark/Sheet") as CanvasItem
	if not lit:
		lofi.resting = not land.ready_to_load and not LateArt.lost(land.pack)
		for i in 4:
			land._put_up()
		lit = _dark_t > 0.5 and (land.all_up() or LateArt.lost(land.pack))
		if lit:
			_look_at_the_ground()
		return
	sheet.modulate.a = move_toward(sheet.modulate.a, 0.0, delta / 0.9)
	if sheet.modulate.a == 0.0:
		sheet.visible = false
		set_process(false)


func _physics_process(delta: float) -> void:
	if over:
		return
	if lit:
		_show_the_way(delta)
	if _in_break:
		if not lit or not _all_in(wave + 1):          # the web build is still fetching them: the wave waits
			_waited += delta
			var rest := maxf(minf(delta, _break_t - 0.3), 0.0) if lit else 0.0    # this wait is the break, so it counts as play like any other
			_break_t -= rest
			run_time += rest
			if _waited > 1.5 and (lit or not land.ready_to_load):
				_waited = -5.0
				hud.banner("They are on their way" if lit else "The canyon is still loading")
			return
		run_time += delta
		_break_t -= delta
		if _break_t <= 0.0:
			_start_wave()
		return
	run_time += delta
	_look_at_the_giants(delta)
	if not _to_spawn.is_empty():
		_gap_t -= delta
		if _gap_t <= 0.0 and alive() + _pending < _max_alive:
			var kind: String = _to_spawn.pop_front()
			_announce(kind)
			_gap_t = _gap
			if kind == "mammoth":                             # the two come together, the wolves when the fight is under way
				_gap_t = 0.3 if "mammoth" in _to_spawn else wolves_later
	elif alive() == 0 and _pending == 0:
		_wave_cleared()


## Are the drawings of everyone in this wave loaded? The first two waves are wolves only, so nobody waits for the yetis there.
func _all_in(n: int) -> bool:
	var def: Dictionary = _waves[mini(n, _waves.size()) - 1]
	if from_wave > 1 and n == from_wave:              # (?wave=6: whoever may come in this one has to be here first)
		var here := _yetis_here()
		if FROM.keys().any(func(k: String) -> bool: return n >= int(FROM[k]) and not k in here) or mammoths(n) > 0 and not _mammoth_here():
			return false
	return _wolves_in and (_yetis_in or int(def.get("yetis", 0)) == 0) and LateArt.has("attacks")


const MOST_AT_ONCE := 9
const LEARN := 3                                  ## so many waves are as they come


## How many yetis (x) and wolves (y) this wave brings. (Sui knows it too, and refuses more: `wave_strength` in move/sources/runs.move. tests/test_sui.gd compares them.)
static func who_comes(waves: Array, n: int) -> Vector2i:
	var def: Dictionary = waves[mini(n, waves.size()) - 1]
	var past := maxi(n - waves.size(), 0)
	@warning_ignore("integer_division")
	return Vector2i(int(def.get("yetis", 0)) + past / 2, int(def.get("wolves", 0)) + past)


## Every tenth wave brings the wounded mammoth, from the thirtieth on two of them.
static func mammoths(n: int) -> int:
	return 0 if n < 10 or n % 10 != 0 else (1 if n < 30 else 2)


## Who comes with it, later: a few wolves, so that the wave is about the mammoth.
static func beside_it(n: int) -> int:
	@warning_ignore("integer_division")
	return mini(2 + n / 10, 6)


## How much each of them counts for when a wave is made up, against a wolf.
const STRENGTH := {"wolf": 1, "yeti": 2, "dagger": 2, "shield": 3, "clubber": 2, "spearman": 2}
const FROM := {"yeti": 3, "dagger": 5, "clubber": 6, "spearman": 6, "shield": 7}      ## the wave in which each kind comes for the first time
const BAND := 0.4                                 ## from then on, how often a band of human hunters comes instead of Ullr's yetis (never both: they are enemies)


static func strength_of(who: Array) -> int:
	return who.reduce(func(sum: int, k: String) -> int: return sum + int(STRENGTH[k]), 0)


## Which yetis or human hunters come in this wave: every run others, and never
## stronger than the wave is written, because wolves make up the rest. The first three waves are as they are written. In the wave
## where a kind comes for the first time, one of them is there.
static func deal(who: Vector2i, n: int, here: Array) -> Array[String]:
	var out: Array[String] = []
	if n <= LEARN:
		for k in who.x:
			out.append("yeti")
		return out
	var all := who.x * int(STRENGTH["yeti"]) + who.y
	var kinds := here.filter(func(k: String) -> bool: return n >= int(FROM[k]))
	var band := kinds.filter(func(k: String) -> bool: return k in Encounter.HUMANS)
	if not band.is_empty() and (n == int(FROM["clubber"]) or not FROM.values().has(n) and randf() < BAND):
		band.shuffle()
		@warning_ignore("integer_division")
		for i in clampi(who.x + randi_range(0, 1), 2, all / int(STRENGTH["clubber"])):
			out.append(band[i % band.size()])
		return out
	kinds = kinds.filter(func(k: String) -> bool: return not k in Encounter.HUMANS)
	if kinds.is_empty():
		return out
	var many := maxi(who.x + randi_range(-1, 1), 0 if n < 5 else 1)
	for k: String in kinds:
		if n == int(FROM[k]) and all >= int(STRENGTH[k]):
			out.append(k)
	while out.size() < many:
		var fits := kinds.filter(func(k: String) -> bool: return strength_of(out) + int(STRENGTH[k]) <= all)
		if fits.is_empty():
			break
		out.append(fits.pick_random())
	out.shuffle()
	return out


## The level that stands over their heads: the wave's own number. His level from the story is what carries him further.
static func foe_level(n: int) -> int:
	return maxi(n, 1)


## How fast they run: a sprint still gets him away from them.
static func faster(n: int) -> float:
	return minf(1.0 + 0.012 * maxi(n - LEARN, 0), 1.1)


## How sure of themselves they are: careful in the first waves; from the fifth on it is the usual fight, later they wait less and come together.
static func bolder(n: int) -> float:
	return Growth.nerve(1.0 + (n - 1) / 2.2)


func alive() -> int:
	return get_tree().get_nodes_in_group("enemies").size()


func _start_wave() -> void:
	wave += 1
	var def: Dictionary = _waves[mini(wave, _waves.size()) - 1]
	var who := who_comes(_waves, wave)
	_to_spawn.clear()
	_fetch_the_mammoth()
	_fetch_the_yetis()
	_owed = maxi(_owed, mammoths(wave))
	var giants := _owed if _owed > 0 and _mammoth_here() else 0
	if giants > 0:
		_owed = 0
		who = Vector2i(0, beside_it(wave))
	for k in giants:
		_to_spawn.append("mammoth")
	var yetis: Array[String] = []
	if giants == 0:
		yetis = deal(who, wave, _yetis_here())
		who.y = who.x * int(STRENGTH["yeti"]) + who.y - strength_of(yetis)
	_to_spawn.append_array(yetis)                    # they lead the wave in
	for k in who.y:
		_to_spawn.insert(0 if k % 3 == 2 and giants == 0 else _to_spawn.size(), "wolf")
	_gap = float(def["gap"])
	@warning_ignore("integer_division")
	_max_alive = mini(int(def["max_alive"]) + maxi(wave - _waves.size(), 0) / 3, MOST_AT_ONCE)
	if giants > 0:
		_max_alive = giants + 2
	_speed_scale = faster(wave)
	_gap_t = 0.3
	_in_break = false
	hud.show_survival(score, wave)
	var band := yetis.any(func(k: String) -> bool: return k in Encounter.HUMANS)
	hud.banner((("Wave %d: the cowards" if band else "Wave %d") if giants == 0 else ("Wave %d: the mammoth" if giants == 1 else "Wave %d: two mammoths")) % wave)
	Sound.play("wave")
	if band:
		_after(0.8, func() -> void: Sound.play("talk_deep", 0.7))
	if "wolf" in _to_spawn and wave % 3 == 1:              # they answer from beyond the rocks
		_after(1.1, func() -> void: Sound.play("wolf_howl", 0.55))
	wave_started.emit(wave)
	if wave == 1:
		PlayCount.run_started()
		hud.tips.start()


## The drawings of the two newer yetis and of the hunters, two waves before they first come.
func _fetch_the_yetis() -> void:
	for k: String in ["dagger", "clubber", "spearman", "shield"]:
		if wave < int(FROM[k]) - 2 or _wanted.has(k):
			continue
		_wanted[k] = true
		var drawings := Encounter.drawn_as(k)
		LateArt.want(Encounter.PACKS[k])
		LateArt.when(Encounter.PACKS[k], func() -> void: BeastView.warm_slowly(drawings, get_tree()))


## Which of them are ready. Whoever is not simply doesn't come yet: no wave waits for him.
func _yetis_here() -> Array:
	return FROM.keys().filter(func(k: String) -> bool:
		if k == "yeti":
			return _yetis_in
		return LateArt.has(Encounter.PACKS[k]) and BeastView.at_hand(Encounter.drawn_as(k)))


## Its drawings are the biggest file of all: nobody fetches them who doesn't get near it.
func _fetch_the_mammoth() -> void:
	if _asked or wave % 10 < 6 and mammoths(wave) == 0 or not Mammoth.live:
		return
	_asked = true
	LateArt.want(Mammoth.WHO)
	LateArt.when(Mammoth.WHO, func() -> void: BeastView.warm_slowly(Mammoth.WHO, get_tree()))


func _mammoth_here() -> bool:
	return Mammoth.live and LateArt.has(Mammoth.WHO) and BeastView.at_hand(Mammoth.WHO) and (Mammoth.drawn() or blind)


static var blind := false                         ## tests without the drawings

@export var mammoth_hp := 60                      ## at level 1 (the story's has 190)
@export var mammoth_blows := 0.7                  ## its blows against the story's
@export var wolves_later := 9.0                   ## seconds before the first wolf joins it
const PULL_BACK := [0.8, 0.68]                    ## the camera sits further back meanwhile, or it (or the two) wouldn't fit into the picture
const LEAN := 0.3                                 ## and leans towards the one that fights, by this share of the way ...
const LEAN_MOST := Vector2(260, 200)              ## ... never further than this (px)


func _bring_the_mammoth(at: Vector2) -> void:
	var m := Mammoth.new()
	m.max_hp = mammoth_hp
	m.strengthen(foe_level(wave), mammoth_blows)
	m.nerve = bolder(wave)
	FoeTags.mark(m, foe_level(wave))
	m.target = lofi
	m.ring = ground
	m.home = at
	m.position = at
	if _giants.is_empty():
		_giants_hp = 0
	_giants.append(m)
	_giants_hp += m.max_hp
	world.add_child(m)
	m.face(lofi.global_position - at)
	if _giants.size() > 1:
		if _giants.size() == 2:
			var pair := PAIR.new()
			pair.join(_giants[0])
		_giants[0].pair.join(m)
	m.died.connect(func(who: Mammoth, by_slam: bool) -> void:
		_on_kill("mammoth", by_slam)
		FLOW.send(world, who.global_position, 200, lofi, false)
		_gap_t = minf(_gap_t, 1.5)
		_after(4.2, func() -> void:
			var gone := who.create_tween()
			gone.tween_property(who, "modulate:a", 0.0, 0.8)
			gone.tween_callback(who.queue_free)))
	m.begin()


## A spot of its ground far from Lofi (and from the first one), not always the same.
func _far_corner() -> Vector2:
	var best := ground[0]
	var most := -INF
	for p in ground:
		var good := minf(Mammoth._floor(p - lofi.global_position).length(), 1200.0) + randf() * 200.0
		for other in _corners:
			good += 1.5 * minf(Mammoth._floor(p - other).length(), 1200.0)
		if good > most:
			most = good
			best = p
	return best


## Their health at the top, together, and the camera a little towards the one that fights.
func _look_at_the_giants(delta: float) -> void:
	if _giants.is_empty():
		return
	var up := _giants.filter(func(m: Variant) -> bool: return is_instance_valid(m) and m.state != Mammoth.S.DEAD)
	var left := 0
	for m: Mammoth in up:
		left += m.hp
	if hud.story:
		hud.story.boss = "The Mammoth" if _giants.size() == 1 else "Two Mammoths"
		hud.story.boss_health = float(left) / maxi(_giants_hp, 1)
	room.set("wide", PULL_BACK[mini(_giants.size(), 2) - 1])
	var to := Vector2.ZERO
	if not up.is_empty():
		var one: Mammoth = up[0]
		if up.size() > 1 and is_instance_valid(one.pair.whose):
			one = one.pair.whose
		to = ((one.global_position + Vector2(0, -260) - lofi.global_position) * LEAN).clamp(-LEAN_MOST, LEAN_MOST)
	_lean = _lean.lerp(to, 1.0 - exp(-delta * 2.0))
	room.set("guest", lofi.global_position + _lean)


## The wave is over, or Lofi has fallen: the bar, the ice and the camera go back to how they were.
func _leave_the_giants() -> void:
	if _giants.is_empty():
		return
	_giants.clear()
	_corners.clear()
	_lean = Vector2.ZERO
	room.set("guest", Vector2.INF)
	room.set("wide", 1.0)
	if hud.story:
		hud.story.boss = ""
	for piece in get_tree().get_nodes_in_group("ice_fall"):
		piece.queue_free()
	_asked = false
	_after(6.0, func() -> void:                       # they take a lot of memory
		if _giants.is_empty() and not _asked:
			BeastView.forget(Mammoth.WHO))


func _wave_cleared() -> void:
	_leave_the_giants()
	cleared += 1
	score += wave_points * wave
	if news:
		news.wave_over(run_time)
	if lofi.hp < lofi.max_hp:
		lofi.aura.burst()                              # the healing light (heal_aura.gd)
	lofi.heal(ceili(lofi.max_hp * heal_per_wave / 100.0))
	hud.show_survival(score, wave)
	hud.banner("Wave %d cleared" % wave, GameHud.GREEN)
	Sound.play("wave_clear")
	_in_break = true
	_break_t = wave_break


## The next one comes. Outside his picture it is there at once and runs, since nobody sees it begin: so it is with him as soon as it was in the yard, where they came in close by.
func _announce(kind: String) -> void:
	_pending += 1
	if kind == "mammoth":
		var there := _far_corner()
		_corners.append(there)
		for k in 7:                                    # a whole cloud of snow, as big as it is
			var p := there + Vector2.from_angle(TAU * k / 7.0) * Vector2(250, 110)
			Fx.smoke_poof(world, p + Vector2(0, -90), 3.2, false)
			Fx.dust(world, p, Vector2.ZERO, 6, 3.0, 0.8)
		Sound.play("slam", 0.7)
		_after(0.5, func() -> void:
			_pending -= 1
			if not over:
				_bring_the_mammoth(there))
		return
	var at := _spawn_point()
	if not _picture().has_point(at):
		_bring(kind, at, true)
		return
	Fx.smoke_poof(world, at + Vector2(0, -30), 1.3, false)      # a puff of snow first
	Fx.dust(world, at, Vector2.ZERO, 8, 2.0, 0.6)
	_after(0.5, _bring.bind(kind, at, false))


func _bring(kind: String, at: Vector2, runs: bool) -> void:
	_pending -= 1
	if over:
		return
	var e := Encounter.enemy(kind, foe_level(wave))
	e.set("nerve", bolder(wave))
	e.set("target", lofi)
	e.position = at
	if e is YetiMob:
		e.run_speed = maxf(e.run_speed, minf(e.run_speed * _speed_scale, 600.0))      # (a sprint is 611)
	else:
		e.run_speed *= _speed_scale
		e.coat = randi_range(-1, 1)                    # brown, grey or white
	e.connect("died", func(who: Node2D, by_slam: bool) -> void:
		_on_kill(kind, by_slam)
		FLOW.send(world, who.global_position, int(Growth.WORTH[kind]), lofi, false))      # (green lights fly to him: points_flow.gd)
	world.add_child(e)
	e.set("_t", 1.0 if runs else 0.0)                  # (else it only appears during its first half second)


const APART := 48.0
var _spots := {}                                  ## where an enemy can walk (Ground.reach)
var _sides: Array[float] = []                     ## from where the last two came: directions on the floor, seen from him


## Where the next one comes in: in every direction the first spot outside his picture is looked up, and one of them taken that lies on another side than the last two did. It is with
## him in about two seconds from there. Only spots an enemy can walk to him from: until 23 Dec one could come in behind the yard's fence, and the wave never ended.
func _spawn_point() -> Vector2:
	_look_at_the_ground()
	var him := lofi.global_position
	var seen := _picture()
	var best := start
	var most := -INF
	for k in 24:
		var side := TAU * (k + randf()) / 24.0
		var p := Vector2.INF
		var far := comes_from.x
		while far < comes_from.y:
			var q := (him + Vector2.from_angle(side) * Vector2(1.0, 0.5) * far).snapped(Vector2(APART, APART))
			if _spots.has(q):
				p = q
				if not seen.has_point(q):
					break
			far += 40.0
		if not p.is_finite():
			continue
		var good := randf() - far / 800.0
		if seen.has_point(p):                          # (the window is so big that nothing of the canyon lies outside it there)
			good -= 6.0
		for i in _sides.size():
			good += minf(absf(angle_difference(side, _sides[-1 - i])), 1.2) * (1.5 - 0.6 * i)
		if good > most and not Ground.clear_way(lofi.get_world_2d().direct_space_state, p, him, 26.0):      # rather from where it can run straight at him
			good -= 3.0
		if good > most:
			most = good
			best = p
	_sides.append(((best - him) * Vector2(1.0, 2.0)).angle())
	_sides = _sides.slice(-2)
	return best


## What he sees of the world, and a little round it: somebody who stands outside it shows at its edge at most.
func _picture() -> Rect2:
	var window := lofi.get_viewport()
	return (window.get_canvas_transform().affine_inverse() * window.get_visible_rect()).grow_individual(100.0, 0.0, 100.0, 70.0)


func _look_at_the_ground() -> void:
	if _spots.is_empty():
		_spots = Ground.reach(lofi.get_world_2d().direct_space_state, start, 40.0, APART)


## Four times a second: an enemy that can't walk straight at Lofi is shown the way round (its `detour`). They only know "towards him",
## so one could stand behind something for good, and the wave never ended (23 Dec).
var _way_t := 0.0


func _show_the_way(delta: float) -> void:
	_way_t -= delta
	if _way_t > 0.0:
		return
	_way_t = 0.25
	_look_at_the_ground()
	for who: Node2D in get_tree().get_nodes_in_group("enemies") + Golem.side(get_tree()):      # nobody stays outside, however he got there: from there he could never come in again
		if _beyond(who.global_position + Ground.FEET):
			who.global_position = Ground.nearest(_spots, who.global_position, APART)
	var steps := {}
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		_lead(e, Golem.whom(e, lofi), steps)


## Its way to whoever it is after (Lofi or his golem), and the golem's way to whoever he goes for. steps: what has been worked out already this time, goal by goal.
func _lead(e: Node2D, to: Node2D, steps := {}) -> void:
	_look_at_the_ground()
	var space := lofi.get_world_2d().direct_space_state
	if Ground.clear_way(space, e.global_position, to.global_position):
		e.set("detour", Vector2.INF)
		return
	var goal := Ground.nearest(_spots, to.global_position, APART)
	if not steps.has(goal):
		steps[goal] = Ground.steps_from(_spots, goal)
	var far: Dictionary = steps[goal]
	var at := Ground.nearest(_spots, e.global_position, APART)
	for k in 5:                                        # a few steps on, as far as it can walk there in one line
		var next := at
		for n: Vector2 in _spots.get(at, []):
			if int(far.get(n, 99999)) < int(far.get(next, 99999)):
				next = n
		if next == at or (k > 0 and not Ground.clear_way(space, e.global_position, next, 24.0, 4.0)):
			break
		at = next
	e.set("detour", at)


## Beyond the rocks? (Asked twice, a hair apart: on a few lines through the corners the engine's answer is wrong.)
func _beyond(p: Vector2) -> bool:
	return not Geometry2D.is_point_in_polygon(p, walls) and not Geometry2D.is_point_in_polygon(p + Vector2(0.7, 0.4), walls)


func worth(kind: String) -> int:
	return {"wolf": wolf_points, "yeti": yeti_points, "dagger": dagger_points, "shield": shield_points, "clubber": hunter_points, "spearman": hunter_points, "mammoth": mammoth_points}[kind]


func _on_kill(kind: String, by_slam: bool) -> void:
	if over:
		return                                        # the run ended when he fell
	kills += 1
	score += worth(kind) + (slam_bonus if by_slam else 0)
	if news:
		news.fell(kind, by_slam)
	hud.show_survival(score, wave)


func _on_lofi_died() -> void:
	over = true
	if news:
		news.run_over(run_time)
	if hud.story:
		hud.story.boss = ""
	game_over.emit(score, wave, kills)
	_after(1.1, func() -> void: Sound.play("you_died"))
	_after(1.6, func() -> void: hud.show_game_over(result()))


## The run in numbers, for the card. (Sui adds up its own, from what RunNews has told: tests/test_sui.gd checks that they are the same.)
func result() -> Dictionary:
	return {"score": score, "wave": wave, "waves": cleared, "kills": kills, "time_ms": roundi(run_time * 1000.0)}


func restart() -> void:
	Engine.time_scale = 1.0                       # in case a hit-stop or the fall's slow motion was cut short
	get_tree().reload_current_scene()


## Runs `then` after `seconds` on a timer that goes with this node (nothing fires into a freed scene).
func _after(seconds: float, then: Callable) -> void:
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = seconds
	add_child(t)
	t.timeout.connect(func() -> void:
		then.call()
		t.queue_free())
	t.start()

