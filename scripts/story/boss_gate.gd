class_name BossGate
extends Node2D
## The way into the boss's own place: a dark cleft between the rocks at the end of the trail. One press ("Go in"), the picture goes dark, and he stands in
## a closed canyon far away from the map, and the fight begins (BossFight). There is no way out of it before one of them has fallen; afterwards the same
## cleft leads back. Built by Story from "boss" in data/story/level1.json: "land" (the arena's own data, like data/levels/pass.json), "gate" (at: the
## cleft in the open land, back: where he stands when he comes out again, in: where he stands inside, way: which way he looks there).

signal gone_in                                  ## the picture is dark, and he stands inside

const FETCH := 9000.0                           ## from here on the arena's pictures are fetched, like the boss's own (BossFight)
const PACK := "arena"

var story: Story
var boss: BossFight
var data := ""
var inside := Vector2.ZERO
var back := Vector2.ZERO
var way := Vector2.RIGHT
var land: Outland
var spot: TalkSpot
var out: TalkSpot
var box := Rect2()
var walls := PackedVector2Array()               ## the foot of its rocks, all the way round
var stones: Array[PackedVector2Array] = []      ## what lies about in there and is solid
var way_out := PackedVector2Array()             ## from its floor out through the cleft (the hunters run that way)
var map := ""                                   ## the ink map of the canyon
var _map_was := []


static func make(of: Story, d: Dictionary, whose: BossFight) -> BossGate:
	var c: Dictionary = d["gate"]
	var g := BossGate.new()
	g.name = "BossGate"
	g.story = of
	g.boss = whose
	whose.gate = g
	g.data = d["land"]
	g.map = d.get("map", "")
	g.position = Vector2(c["at"][0], c["at"][1])
	g.back = Vector2(c["back"][0], c["back"][1])
	g.inside = Vector2(c["in"][0], c["in"][1])
	g.way = Vector2(c["way"][0], c["way"][1])
	return g


func _ready() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data))
	box = Rect2(d["box"][0], d["box"][1], d["box"][2] - d["box"][0], d["box"][3] - d["box"][1])
	land = Outland.new()                          # its pictures come when he is let in, and go when he has left
	land.name = "Arena"
	land.data_path = data
	land.pack = PACK
	land.zone = box
	land.z_index = -7
	story.room.add_child.call_deferred(land)
	walls = _points(d["walk"])
	for h: Array in d.get("holes", []):
		stones.append(_points(h))
	story.world.add_child.call_deferred(solid(walls, stones))
	spot = _spot(Vector2.ZERO, "Go in", Vector2(0, -150))
	spot.used.connect(enter)
	out = _spot(inside - position, "Go back", Vector2(0, -210))
	out.used.connect(leave)
	way_out = _points((d.get("places", {}) as Dictionary).get("cleft", []))
	way_out.reverse()
	LateArt.when(PACK, func() -> void: _way_in(d.get("way_in", {})))


## The dark cleft itself, over the snow slide at the end of the painted trail, with the shade of its two pillars.
func _way_in(w: Dictionary) -> void:
	if w.is_empty() or not is_inside_tree():
		return
	var s := Sprite2D.new()
	s.name = "WayIn"
	s.texture = load(w["texture"])
	s.centered = false
	s.position = Vector2(w["at"][0], w["at"][1]) - position
	s.z_as_relative = false
	s.z_index = -3                                    # on the open land's ground, under the shade and everybody
	add_child(s)
	var q := CastShadow.new()
	q.name = "WayInShade"
	q.fixed = true
	q.texture = load(w["shade"]["texture"])
	q.position = Vector2(w["shade"]["at"][0], w["shade"]["at"][1]) - position
	q.scale = Vector2.ONE * float(w["shade"]["scale"])
	q.z_as_relative = false
	q.z_index = -2
	add_child(q)


func _spot(at: Vector2, word: String, over: Vector2) -> TalkSpot:
	var s := TalkSpot.new()
	s.position = at
	s.radius = 170.0
	s.prompt_offset = over
	s.word = word
	add_child(s)
	return s


## What is solid in the canyon: the foot of its rocks, all the way round, and what lies about in there. (Survival is played in the same one.)
static func solid(foot: PackedVector2Array, lying: Array[PackedVector2Array]) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = "ArenaWalls"
	body.collision_layer = 1
	body.collision_mask = 0
	var rim := CollisionPolygon2D.new()
	rim.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	rim.polygon = foot
	body.add_child(rim)
	for s in lying:
		var stone := CollisionPolygon2D.new()
		stone.polygon = s
		body.add_child(stone)
	return body


static func _points(a: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q: Array in a:
		p.append(Vector2(q[0], q[1]))
	return p


func here(at: Vector2) -> bool:
	return box.has_point(at)


var _stood := 0.0                               ## seconds he has stood here while only the hunters were missing

func _physics_process(delta: float) -> void:
	if not is_instance_valid(story.lofi):
		return
	if spot.near and not boss.blind and boss.drawings() and not boss.hunters_here():
		_stood += delta
	var near := story.lofi.global_position.distance_to(global_position) < FETCH
	if near and not boss.beaten():
		LateArt.want(PACK)
	out.radius = -1.0 if boss.fighting or boss.scene or story.busy else 170.0           # no way out of a fight


## May he? The pictures of the canyon and of the boss have to be there, and the first time those of the hunters as well (24 Dec: in the browser he
## was in before they were unpacked, and the mammoth stood there alone).
func ready_for_him() -> bool:
	return land.ready_to_load and (boss.blind or boss.beaten() or boss.drawings() and (Progress.met.has(boss.id) or boss.hunters_here() or _stood > 30.0))      # (half a minute is enough: then the mammoth fights alone)


func enter() -> void:
	var lofi := story.lofi
	if story.busy or lofi.state == Lofi.State.DEAD:
		return
	if not ready_for_him():
		if story.room.hud:
			story.room.hud.pickup("The way ahead is still loading")
		return
	if story.can_save():
		story.save_here()                               # if the game is closed in there, he goes on out here
	await _through(inside, way, func() -> void:
		for e in story.encounters:                    # whoever hunted him stays outside
			e.calm()
		boss.let_in()
		gone_in.emit())


func leave() -> void:
	if story.busy or boss.fighting or boss.scene:
		return
	await _through(back, back - position, func() -> void: boss.calm())


func _through(to: Vector2, look: Vector2, behind_the_dark: Callable) -> void:
	var lofi := story.lofi
	story.busy = true
	lofi.resting = true
	var dark := story._curtain()
	Sound.play("vanish", 0.5)
	await story._fade(dark, 1.0, 0.5)
	lofi.velocity = Vector2.ZERO
	lofi.global_position = to
	lofi.face_toward(look)
	_show_map(here(to))
	behind_the_dark.call()
	var t := 0.0                                         # the canyon comes in behind the dark, all of it: the camera looks further than he does
	while t < 0.7 or here(to) and not land.all_up() and t < 8.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		for i in 4:
			land._put_up()
	lofi.resting = false
	story.busy = false
	await story._fade(dark, 0.0, 0.9)
	dark.queue_free()


## The canyon has a map of its own.
func _show_map(inside_now: bool) -> void:
	var hud := story.room.hud
	if hud == null or map == "" or not ResourceLoader.exists(map):
		return
	if inside_now and _map_was.is_empty():
		_map_was = [hud.map_texture, hud.map_rect, hud.map_marks]
		hud.set_map(load(map), box)
	elif not inside_now and not _map_was.is_empty():
		hud.set_map(_map_was[0], _map_was[1], _map_was[2])
		_map_was = []


## He fell in there, or was taken away: outside the usual map is right again.
func gone() -> void:
	_show_map(false)
