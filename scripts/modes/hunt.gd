class_name Hunt
extends Node
## The hunt, a second kind of survival. They pick up his trail somewhere out in Level 1's land, and from then on party after party comes after him, more
## of them and stronger the longer it lasts. He may run wherever he likes; the village has barred its street and its gate is frozen. What counts is how
## long he holds out.
##   They begin at level 1 for everybody and climb, so how far he gets is a matter of his own level. The fires out there are cold. Each one gives him health
##     and full flasks once, and never again. It comes in waves, one every WAVE seconds, and whoever is in a wave has its number for a level, as in the canyon
##     (Survival). From the fifteenth on mammoths come as well: mammoth_herd.gd. The land, its fires, its names, the weather and the map are the story's
##     (Story.hunting leaves out everybody who lives there). Nothing of it touches his save (Progress.locked); his level and what he has bought count, as in
##     survival.

signal over_now(run: Dictionary)

const PAGE := preload("res://scripts/ui/hunt_page.gd")
const HERD := preload("res://scripts/enemies/mammoth_herd.gd")
const BEST := "user://hunt.json"
const STARTS := [Vector2(5900, 1560), Vector2(9500, 640), Vector2(11100, 330), Vector2(15400, 640), Vector2(14000, -2010), Vector2(17200, -1500)]
const GRACE := 5.0                                ## seconds before the first of them
const WAVE := 25.0                                ## seconds until the next wave, one level stronger (30 until 25 Dec, midday)
const FIRE_HEALS := 0.4
const LOST := 2700.0                              ## px: whoever is further behind has lost him; somebody else picks up the trail nearer by
## A party: from which wave on it may come, who is in it, what he hears of it.
const PARTIES := [
	[1, ["wolf", "wolf"]], [1, ["yeti"]], [1, ["clubber", "spearman"]], [2, ["wolf", "wolf", "wolf"]], [2, ["dagger"]], [3, ["yeti", "wolf"]],
	[3, ["shield"]], [4, ["spearman", "spearman", "clubber"]], [4, ["yeti", "yeti"]], [5, ["dagger", "wolf", "wolf"]], [5, ["shield", "yeti"]],
	[6, ["clubber", "clubber", "spearman"]], [7, ["wolf", "wolf", "wolf", "wolf"]], [8, ["yeti", "dagger", "yeti"]], [9, ["spearman", "spearman", "clubber", "clubber"]],
	[10, ["shield", "dagger", "yeti"]], [12, ["yeti", "yeti", "shield", "wolf"]], [13, ["wolf", "wolf", "wolf", "wolf", "wolf"]], [14, ["dagger", "dagger", "yeti"]],
]
const GIANTS_FROM := 15                           ## the wave that brings the first mammoth ...
const GIANTS_MORE := 2                            ## ... and every so many waves there is one more of them ...
const GIANTS_MOST := 4                            ## ... up to so many at once
const GIANTS_AGAIN := 14.0                        ## seconds between two of them
const GIANT_HP := 60                              ## at level 1, and its blows against the story's: as in the canyon
const GIANT_BLOWS := 0.7
const GIANT_FAR := 3600.0                         ## floor px: one that has lost him comes back into the hunt nearer by
const OUT_OF_REACH := 620.0                       ## floor px: whoever is further than this from ground where one of them can stand is safe from all but the falling ice
const PULL_BACK := 0.8                            ## the camera sits further back while one of them is near
const WORDS := {"wolf": "Wolves have your scent", "clubber": "The cowards are coming", "spearman": "The cowards are coming", "yeti": "Ullr's followers have found you", "dagger": "Ullr's followers have found you", "shield": "Ullr's followers have found you"}
const CALLS := {"wolf": "wolf_howl", "clubber": "talk_deep", "spearman": "talk_deep", "yeti": "yeti_roar", "dagger": "yeti_roar", "shield": "yeti_roar"}

static var from_wave := 1                         ## localhost/?wave=15: it begins there (Boot)
static var blind := false                         ## tests without the mammoth's drawings
static var _last_start := -1

var t := 0.0                                      ## seconds he has held out
var kills := 0
var over := false
var room: Room
var story: Story
var lofi: Lofi
var _on := false                                  ## it has begun
var _gap := GRACE
var _line: Array = []                             ## who is still to come: [kind, spot]
var _line_t := 0.0
var _way_t := 0.0
var _was: Array = []                              ## the last party
var _behind := {}                                 ## enemy id -> seconds it has been too far away
var _shown := -1
var herd: RefCounted                              ## the mammoths that are after him
var _giant_t := 0.0                               ## seconds until the next one may come
var _giants_near := 0                             ## how many of them are about him and can get at him
var _asked := false                               ## their drawings are on the way
var news: RunNews                                 ## tells Sui wave by wave what happens; null = this one doesn't count (it was begun further on)


func _ready() -> void:
	t = (from_wave - 1) * WAVE
	herd = HERD.new()
	Progress.locked = true
	Progress.reset()
	Progress.bring_along()
	if from_wave == 1:
		news = RunNews.new("hunt")                # (only now: Sui is told the level he plays with)
	Story.hunting = true
	for p: String in ["wolves", "yeti", "yeti_dagger", "yeti_shield", "hunters"]:
		if LateArt.PACKS.has(p):
			LateArt.want(p)
	for k: String in Encounter.PACKS:
		if LateArt.PACKS.has(Encounter.PACKS[k]):
			LateArt.when(Encounter.PACKS[k], func() -> void: BeastView.warm_slowly(Encounter.drawn_as(k), get_tree()))
	room = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	lofi = room.find_child("Lofi", true, false) as Lofi
	var i := randi() % STARTS.size()
	_last_start = i if i != _last_start else (i + 1) % STARTS.size()
	lofi.position = STARTS[_last_start] if not OS.has_feature("web") or LateArt.has("open") else STARTS[0]
	add_child(room)
	DayNight.hour = 15.5                          # the night falls while they are after him
	lofi.died.connect(_on_died)
	await get_tree().process_frame
	await get_tree().process_frame
	story = room.get_node("Story") as Story
	Seen.all()
	lofi.hp = lofi.max_hp
	for f: SaveFire in story.fires.values():
		f.kindled.connect(_on_fire)
		f.may_light = _needs_a_fire
	_bar_the_village()
	if room.hud:
		room.hud.show_points = false
		room.hud.set_objective("They are looking for your trail")
	while is_inside_tree() and not (LateArt.has("road") and _here("wolf")):       # (the browser may still be fetching them)
		await get_tree().create_timer(0.3).timeout
	_on = true
	if room.hud:
		room.hud.pickup("Three cold fires are out there. Each burns only once")
	PlayCount.run_started()


func _exit_tree() -> void:
	Progress.locked = false
	Story.hunting = false


# --- the village keeps out of it ----------------------------------------------------------------------------------------------

## The street's end is barred with stakes; behind it nobody could follow him.
func _bar_the_village() -> void:
	var wall := StaticBody2D.new()
	wall.name = "Barred"
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionPolygon2D.new()
	shape.polygon = PackedVector2Array([Vector2(5040, 1340), Vector2(5085, 1340), Vector2(5150, 1600), Vector2(5110, 2420), Vector2(5060, 2420), Vector2(5100, 1600)])
	wall.add_child(shape)
	var gap := CollisionPolygon2D.new()                            # and the gap between the camp's tent and its fire: he is thin enough for it, those who hunt him are not
	gap.polygon = PackedVector2Array([Vector2(11204, 322), Vector2(11292, 316), Vector2(11300, 366), Vector2(11226, 372)])
	wall.add_child(gap)
	story.world.add_child(wall)
	LateArt.when("open", func() -> void:
		var tex: Texture2D = load("res://art/world/open/props/open_hide_tent_stakes_2_a.png")
		for by: Vector2 in [Vector2(4972, 1472), Vector2(5004, 1504)]:       # two rows of them, right where the low walls end
			var foot := Node2D.new()
			foot.position = by + Vector2(0, tex.get_height() - 6.0)
			var pic := Sprite2D.new()
			pic.texture = tex
			pic.centered = false
			pic.position = Vector2(0, 6.0 - tex.get_height())
			foot.add_child(pic)
			story.world.add_child(foot))


# --- the hunt -----------------------------------------------------------------------------------------------------------------

func alive() -> Array:
	return get_tree().get_nodes_in_group("enemies")


## He has beaten somebody.
func _one_more(kind: String, by_slam: bool) -> void:
	kills += 1
	if news and not over:
		news.fell(kind, by_slam)


## Sui hears of every wave as soon as its time is up.
func _tell_waves() -> void:
	while news and news.waves < wave() - 1:
		news.wave_over(t)


## Which wave is it? Everybody in it is as strong as its number says.
func wave() -> int:
	return 1 + floori(t / WAVE)


func foe() -> int:
	return wave()


## So many after him at once in this wave, at most (the mammoths not counted).
static func most(n: int) -> int:
	@warning_ignore("integer_division")
	return clampi(3 + n / 2, 3, 8)


## So many mammoths.
static func giants(n: int) -> int:
	@warning_ignore("integer_division")
	return 0 if n < GIANTS_FROM else mini(1 + (n - GIANTS_FROM) / GIANTS_MORE, GIANTS_MOST)


func the_giants() -> Array:
	return herd.all.filter(func(m: Variant) -> bool: return is_instance_valid(m) and m.state != Mammoth.S.DEAD)


## The fires he can still light.
func cold() -> Array:
	return story.fires.values().filter(func(f: SaveFire) -> bool: return not f.painted and not f.spent)


func fires_left() -> String:
	var n := cold().size()
	return "No fires left" if n == 0 else ("One fire left" if n == 1 else "%d fires left" % n)


static func _here(kind: String) -> bool:
	return Encounter.PACKS.has(kind) and LateArt.PACKS.has(Encounter.PACKS[kind]) and LateArt.has(Encounter.PACKS[kind]) and BeastView.at_hand(Encounter.drawn_as(kind))


func _physics_process(delta: float) -> void:
	if not _on or over or lofi == null or lofi.state == Lofi.State.DEAD:
		return
	t += delta
	_tell_waves()
	if room.hud and int(t) != _shown:
		_shown = int(t)
		room.hud.set_objective("Wave %d   %s   %s" % [wave(), clock(t), fires_left()])
	# Each mammoth about him is worth one of the others. Where none of them can get at him (the forest is too narrow for them) the others come in greater numbers, and sooner
	var hides := wave() >= GIANTS_FROM and _giants_near == 0
	_gap -= delta * (2.0 if hides else 1.0)
	if _gap <= 0.0 and _line.is_empty() and alive().size() - the_giants().size() < most(wave()) - mini(_giants_near, 3) + (2 if hides else 0):
		_send()
	_line_t -= delta
	if not _line.is_empty() and _line_t <= 0.0:
		var next: Array = _line.pop_front()
		_put(next[0], next[1])
		_line_t = 0.35
	_way_t -= delta
	if _way_t <= 0.0:
		_way_t = 0.25
		_look_after_them()
		_look_after_the_giants(0.25)


## The next party: any that may come by now, rather one of the harder ones, and never the same as the last.
func _send() -> void:
	var can := PARTIES.filter(func(p: Array) -> bool: return wave() >= int(p[0]) and p[1] != _was and (p[1] as Array).all(func(k: String) -> bool: return _here(k)))
	if can.is_empty():
		_gap = 1.0
		return
	var at := spot()
	if not at.is_finite():                                          # nobody could get to him from anywhere out of his sight: they try again in a moment
		_gap = 1.5
		return
	can = can.slice(maxi(can.size() - 7, 0))
	var who: Array = can.pick_random()[1]
	_was = who
	_gap = lerpf(13.0, 5.5, clampf(wave() / 12.0, 0.0, 1.0)) + 1.2 * who.size()
	var ground := Ways.open_round(at, 260.0)                        # each on open ground: whoever began in a gap between two rocks stayed there
	ground.shuffle()
	var taken: Array[Vector2] = [at]
	for p in ground:
		if taken.size() < who.size() and taken.all(func(o: Vector2) -> bool: return o.distance_to(p) > 90.0):
			taken.append(p)
	for i in who.size():
		_line.append([who[i], taken[mini(i, taken.size() - 1)]])
	_line_t = 0.0
	if room.hud:
		room.hud.pickup(WORDS[who[0]])
	Sound.play(CALLS[who[0]], 0.7)


## Somewhere out of his sight, on ground that leads to him: rather open ground, neither too near nor too far, and where he is running to. It looks at every spot
## of the net: tries at random found none where the forest is narrow, and then they began inside the rocks. Vector2.INF = there is none.
func spot() -> Vector2:
	var here := lofi.global_position
	var ahead := lofi.velocity.normalized() if lofi.velocity.length() > 100.0 else Vector2.ZERO
	var best: Array[Vector2] = []
	var most_good := -1
	for p in Ways.round_about(here, 9, 58):
		var to := p - here
		if absf(to.x) < 1130.0 and absf(to.y) < 720.0 or Encounter.VILLAGE.has_point(p) or p.x < 5180.0 and p.y > 900.0:
			continue
		var far := (to / Vector2(1.0, 0.66)).length()
		var good := (3 if far > 1300.0 and far < 1800.0 else 2 if far < 2300.0 else 0) + (1 if ahead != Vector2.ZERO and to.normalized().dot(ahead) > 0.2 else 0)
		if good + 4 < most_good:
			continue
		good += 4 if Ways.roomy(p) else 0
		if good > most_good:
			most_good = good
			best.clear()
		if good == most_good:
			best.append(p)
	return best.pick_random() if best else Vector2.INF


func _put(kind: String, at: Vector2) -> void:
	var e := Encounter.enemy(kind, foe())
	e.position = at
	e.set("target", lofi)
	if kind == "wolf":
		e.set("coat", randi_range(-1, 1))
	e.connect("died", func(who: Node2D, by_slam: bool) -> void:
		_one_more(kind, by_slam)
		Story.FLOW.send(story.world, who.global_position, 10, lofi, false))
	story.world.add_child(e)


## Round the rocks, not against them; and whoever has lost him is out of the game (the next ones find him sooner).
func _look_after_them() -> void:
	var all := alive().filter(func(e: Node) -> bool: return e is Node2D and not e is Mammoth and int(e.get("hp")) > 0)
	Ways.after(all, lofi)
	for e: Node2D in all:
		var id := e.get_instance_id()
		if e.global_position.distance_to(lofi.global_position) > LOST:
			_behind[id] = float(_behind.get(id, 0.0)) + 0.25
			if _behind[id] > 3.0:
				_behind.erase(id)
				e.queue_free()
				_gap = minf(_gap, 2.0)
		else:
			_behind.erase(id)


# --- the mammoths ---------------------------------------------------------------------------------------------------------------

func _giants_here() -> bool:
	return Mammoth.live and LateArt.has(Mammoth.WHO) and BeastView.at_hand(Mammoth.WHO) and (Mammoth.drawn() or blind)


## Their drawings are the biggest file of all, so only who gets that far fetches them; and where they have room is worked out before the first one comes.
func _fetch_the_giants() -> void:
	_asked = true
	Ways.fields()
	LateArt.want(Mammoth.WHO)
	LateArt.when(Mammoth.WHO, func() -> void: BeastView.warm_slowly(Mammoth.WHO, get_tree()))


func _look_after_the_giants(delta: float) -> void:
	if not _asked and wave() >= GIANTS_FROM - 6 and Mammoth.live:
		_fetch_the_giants()
	_giant_t -= delta
	var up := the_giants()
	var about := 0
	for m: Mammoth in up:
		var far := m._to().length()
		about += int(far < 2000.0)
		# He has got away from it, or out of the land where it can walk: it picks up his trail again nearer by, as hurt as it is
		var id := m.get_instance_id()
		var lost: bool = far > GIANT_FAR or far > 1500.0 and (Ways.field_at(m.global_position) != _his_field() or herd.left(m, lofi.global_position) > 20000.0)
		_behind[id] = float(_behind.get(id, 0.0)) + delta if lost else 0.0
		if _behind[id] > 2.5 and m.state == Mammoth.S.STALK:
			_behind[id] = 0.0
			var there := giant_spot()
			if there.is_finite():
				m.global_position = there
				m.face(lofi.global_position - there)
	# (One that waits at the edge of the forest while he is in there doesn't keep the others away.)
	var edge := Ways.room_near(lofi.global_position) if about > 0 else Vector2.INF
	_giants_near = about if edge.is_finite() and Mammoth._floor(edge - lofi.global_position).length() < OUT_OF_REACH else 0
	if about > 0:
		room.set("wide", PULL_BACK)
	elif is_equal_approx(room.wide, PULL_BACK):
		room.set("wide", 1.0)
	if up.size() < giants(wave()) and _giant_t <= 0.0 and _giants_here():
		var at := giant_spot()
		_giant_t = GIANTS_AGAIN if at.is_finite() else 2.0
		if at.is_finite():
			_bring_a_giant(at, up.size())


## The stretch of land with room for a mammoth that he is in, or nearest to.
func _his_field() -> int:
	var at := Ways.room_near(lofi.global_position)
	return Ways.field_at(at) if at.is_finite() else 0


## Out of his sight, on ground where it can turn round and from which it finds its way to him: one of the nearer places. INF = there is none just now.
## (Where the ice of the lake is broken the land may have come apart: so it is asked whether there is a way.)
func giant_spot() -> Vector2:
	var here := lofi.global_position
	var good := []
	var least := INF
	for p in Ways.wide_spots(_his_field()):
		var to := p - here
		if absf(to.x) < 1350.0 and absf(to.y) < 980.0 or Encounter.VILLAGE.has_point(p) or the_giants().any(func(m: Mammoth) -> bool: return Mammoth._floor(m.global_position - p).length() < 1300.0):
			continue
		var far := Mammoth._floor(to).length()
		good.append([far, p])
		least = minf(least, far)
	good = good.filter(func(g: Array) -> bool: return float(g[0]) < least + 500.0)
	good.shuffle()
	var him := Ways.room_near(here)
	for g: Array in good.slice(0, 6):
		if not Ways.big_way(g[1], him).is_empty():
			return g[1]
	return Vector2.INF


func _bring_a_giant(at: Vector2, others: int) -> void:
	var m := Mammoth.new()
	m.max_hp = GIANT_HP
	m.strengthen(foe(), GIANT_BLOWS)
	FoeTags.mark(m, foe())
	m.target = lofi
	m.position = at
	herd.join(m)
	story.world.add_child(m)
	m.face(lofi.global_position - at)
	m.begin(true)
	m.died.connect(func(who: Mammoth, by_slam: bool) -> void:
		_one_more("mammoth", by_slam)
		herd.leave(who)
		_behind.erase(who.get_instance_id())
		_giant_t = maxf(_giant_t, GIANTS_AGAIN)
		Story.FLOW.send(story.world, who.global_position, 60, lofi, false)
		get_tree().create_timer(4.2, false).timeout.connect(func() -> void:
			if is_instance_valid(who) and not who.has_meta("in_water"):      # (else the lake takes it: IcePatch)
				var gone := who.create_tween()
				gone.tween_property(who, "modulate:a", 0.0, 0.8)
				gone.tween_callback(who.queue_free)))
	if room.hud:
		room.hud.pickup("A mammoth has your scent" if others == 0 else "Another mammoth is coming")
	Sound.play("yeti_roar", 1.0, 0.5)
	lofi._shake(1.6)


## Is one of them close? (For the music.)
func close_by() -> bool:
	return lofi != null and is_instance_valid(lofi) and alive().any(func(e: Node) -> bool: return e is Node2D and (e as Node2D).global_position.distance_to(lofi.global_position) < 1500.0)


## Each fire burns only once, so a press doesn't waste it on somebody who has everything already.
func _needs_a_fire() -> bool:
	if lofi.hp < lofi.max_hp or lofi.flasks < Lofi.flasks_full or lofi.is_poisoned():
		return true
	if room.hud:
		room.hud.pickup("You are unhurt and your flasks are full. Keep this fire for later")
	return false


## A fire he has lit: health and full flasks, this once.
func _on_fire(f: SaveFire) -> void:
	f.spend()
	_shown = -1
	lofi.heal(ceili(lofi.max_hp * FIRE_HEALS))
	lofi.fill_flasks()
	lofi.aura.rest()
	Sound.play("heal")
	if room.hud:
		room.hud.pickup("Your flasks are full. This fire won't burn again")


# --- the end --------------------------------------------------------------------------------------------------------------------

static func clock(seconds: float) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func result() -> Dictionary:
	return {"time_ms": roundi(t * 1000.0), "kills": kills, "level": Growth.level, "wave": wave()}


static func best() -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(BEST)) if FileAccess.file_exists(BEST) else null
	return d if d is Dictionary else {}


func _on_died() -> void:
	if over:
		return
	over = true
	_tell_waves()
	if news:
		news.run_over(t)
	var run := result()
	var before := int(best().get("time_ms", 0))
	run["best_ms"] = maxi(before, run["time_ms"])
	run["record"] = int(run["time_ms"]) > before
	if run["record"]:
		var f := FileAccess.open(BEST, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify({"time_ms": run["time_ms"], "kills": run["kills"], "level": run["level"], "wave": run["wave"]}))
			f.close()
			SaveLink.hand_over()
	over_now.emit(run)
	var id := get_instance_id()
	await get_tree().create_timer(1.1).timeout
	Sound.play("you_died")
	await get_tree().create_timer(0.8).timeout
	if is_instance_id_valid(id) and is_inside_tree():
		PAGE.show_run(self, run)


func restart() -> void:
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()
