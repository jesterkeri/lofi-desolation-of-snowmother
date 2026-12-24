class_name Hunt
extends Node
## The hunt, a second kind of survival. They pick up his trail somewhere out in Level 1's land, and from then on party after party comes after him, more
## of them and stronger the longer it lasts. He may run wherever he likes; the village has barred its street and its gate is frozen. What counts is how
## long he holds out.
##   The fires out there are cold. Each one he lights gives him health and full flasks, once in a while: a reason to know the way.
## The land, its fires, its names, the weather and the map are the story's (Story.hunting leaves out everybody who lives there). Nothing of it touches his
## save (Progress.locked); his level and what he has bought count, as in survival.

signal over_now(run: Dictionary)

const PAGE := preload("res://scripts/ui/hunt_page.gd")
const BEST := "user://hunt.json"
const STARTS := [Vector2(5900, 1560), Vector2(9500, 640), Vector2(11100, 330), Vector2(15400, 640), Vector2(14000, -2010), Vector2(17200, -1500)]
const GRACE := 5.0                                ## seconds before the first of them
const STRONGER := 45.0                            ## seconds until they are one level stronger
const FIRE_AGAIN := 150.0                         ## seconds until a fire that he has lit is cold again
const FIRE_HEALS := 0.4
const LOST := 2700.0                              ## px: whoever is further behind has lost him; somebody else picks up the trail nearer by
## A party: from which second on it may come, who is in it, what he hears of it.
const PARTIES := [
	[0, ["wolf", "wolf"]], [0, ["yeti"]], [15, ["clubber", "spearman"]], [25, ["wolf", "wolf", "wolf"]], [40, ["dagger"]], [55, ["yeti", "wolf"]],
	[70, ["shield"]], [80, ["spearman", "spearman", "clubber"]], [100, ["yeti", "yeti"]], [120, ["dagger", "wolf", "wolf"]], [140, ["shield", "yeti"]],
	[160, ["clubber", "clubber", "spearman"]], [190, ["wolf", "wolf", "wolf", "wolf"]], [220, ["yeti", "dagger", "yeti"]], [250, ["spearman", "spearman", "clubber", "clubber"]],
	[280, ["shield", "dagger", "yeti"]], [330, ["yeti", "yeti", "shield", "wolf"]], [380, ["wolf", "wolf", "wolf", "wolf", "wolf"]],
]
const WORDS := {"wolf": "Wolves have your scent", "clubber": "The cowards are coming", "spearman": "The cowards are coming", "yeti": "Ullr's followers have found you", "dagger": "Ullr's followers have found you", "shield": "Ullr's followers have found you"}
const CALLS := {"wolf": "wolf_howl", "clubber": "talk_deep", "spearman": "talk_deep", "yeti": "yeti_roar", "dagger": "yeti_roar", "shield": "yeti_roar"}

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
var _fires := {}                                  ## fire -> second when he lit it
var _behind := {}                                 ## enemy id -> seconds it has been too far away
var _shown := -1


func _ready() -> void:
	Progress.locked = true
	Progress.reset()
	Progress.bring_along()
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
	_bar_the_village()
	if room.hud:
		room.hud.show_points = false
		room.hud.set_objective("They are looking for your trail")
	while is_inside_tree() and not (LateArt.has("road") and _here("wolf")):       # (the browser may still be fetching them)
		await get_tree().create_timer(0.3).timeout
	_on = true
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


## So many after him at once, at most.
static func most(seconds: float) -> int:
	return clampi(3 + floori(seconds / 55.0), 3, 8)


func foe() -> int:
	return Growth.level + floori(t / STRONGER)


static func _here(kind: String) -> bool:
	return Encounter.PACKS.has(kind) and LateArt.PACKS.has(Encounter.PACKS[kind]) and LateArt.has(Encounter.PACKS[kind]) and BeastView.at_hand(Encounter.drawn_as(kind))


func _physics_process(delta: float) -> void:
	if not _on or over or lofi == null or lofi.state == Lofi.State.DEAD:
		return
	t += delta
	if room.hud and int(t) != _shown:
		_shown = int(t)
		room.hud.set_objective("Hunted for %s" % clock(t))
	_gap -= delta
	if _gap <= 0.0 and _line.is_empty() and alive().size() < most(t):
		_send()
	_line_t -= delta
	if not _line.is_empty() and _line_t <= 0.0:
		var next: Array = _line.pop_front()
		_put(next[0], next[1])
		_line_t = 0.35
	for f: SaveFire in _fires.keys():
		if t - float(_fires[f]) > FIRE_AGAIN:
			_fires.erase(f)
			f.go_out()
	_way_t -= delta
	if _way_t <= 0.0:
		_way_t = 0.25
		_look_after_them()


## The next party: any that may come by now, rather one of the harder ones, and never the same as the last.
func _send() -> void:
	var can := PARTIES.filter(func(p: Array) -> bool: return t >= float(p[0]) and p[1] != _was and (p[1] as Array).all(func(k: String) -> bool: return _here(k)))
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
	_gap = lerpf(15.0, 7.0, clampf(t / 300.0, 0.0, 1.0)) + 1.5 * who.size()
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
	e.connect("died", func(who: Node2D, _by_slam: bool) -> void:
		kills += 1
		Story.FLOW.send(story.world, who.global_position, 10, lofi, false))
	story.world.add_child(e)


## Round the rocks, not against them; and whoever has lost him is out of the game (the next ones find him sooner).
func _look_after_them() -> void:
	var all := alive().filter(func(e: Node) -> bool: return e is Node2D and int(e.get("hp")) > 0)
	Ways.show(all, lofi)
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


## Is one of them close? (For the music.)
func close_by() -> bool:
	return lofi != null and is_instance_valid(lofi) and alive().any(func(e: Node) -> bool: return e is Node2D and (e as Node2D).global_position.distance_to(lofi.global_position) < 1500.0)


## A fire he has lit: health and full flasks, and after a while it is cold again.
func _on_fire(f: SaveFire) -> void:
	_fires[f] = t
	lofi.heal(ceili(lofi.max_hp * FIRE_HEALS))
	lofi.fill_flasks()
	lofi.aura.rest()
	Sound.play("heal")
	if room.hud:
		room.hud.pickup("The fire warms you. Your flasks are full")


# --- the end --------------------------------------------------------------------------------------------------------------------

static func clock(seconds: float) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func result() -> Dictionary:
	return {"time_ms": roundi(t * 1000.0), "kills": kills, "level": Growth.level}


static func best() -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(BEST)) if FileAccess.file_exists(BEST) else null
	return d if d is Dictionary else {}


func _on_died() -> void:
	if over:
		return
	over = true
	var run := result()
	var before := int(best().get("time_ms", 0))
	run["best_ms"] = maxi(before, run["time_ms"])
	run["record"] = int(run["time_ms"]) > before
	if run["record"]:
		var f := FileAccess.open(BEST, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify({"time_ms": run["time_ms"], "kills": run["kills"], "level": run["level"]}))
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
