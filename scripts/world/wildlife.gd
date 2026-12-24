extends Node2D
## The animals that simply live in the open land: who and where is in data/story/wildlife.json. They are no enemies: nothing counts them, no fire and no
## save waits for them, and in the hunt and in survival there are none. Each kind is there as soon as its drawings are in the build (LateArt "elk", "fox",
## "raven"), and not before.
##   const WILDLIFE := preload("res://scripts/world/wildlife.gd")
##   WILDLIFE.put_into(story) the story does this once, when it begins
##   get_tree().call_group("wildlife", "again") he has rested or travelled: everyone is back, whole and calm

const FILE := "res://data/story/wildlife.json"
const ELK := preload("res://scripts/enemies/elk.gd")
const FOX := preload("res://scripts/world/fox.gd")
const RAVEN := preload("res://scripts/world/raven.gd")
const FLOW := preload("res://scripts/fx/points_flow.gd")
const WHO := {"elk": "giant_elk", "fox": "arctic_fox", "raven": "raven"}      ## kind -> its drawings (the kind is also the name of its file: LateArt)
const APPEAR := 1900.0                         ## px from Lofi when they are put there, well out of his sight (as Encounter)
const GONE := 2400.0                           ## ... and taken away again
const FETCH := 5200.0                          ## so far away their drawings begin to come
const LOOK_EVERY := 0.25

static var live := true

var lofi: Lofi
var world: Node2D
var blind := false                             ## (tests: they come without drawings)
var herds: Array[Dictionary] = []              ## {"at": [Vector2], "level", "roam", "here": {index: elk}, "fallen": {index: body}}
var packs: Array[Dictionary] = []              ## the foxes: {"at": [Vector2], "roam", "here": {index: fox}}
var sky: Array[Rect2] = []                     ## where ravens fly
var ravens: Array[Node2D] = []
var _every := Vector2(25, 60)
var _most := 2
var _lands := 0.5
var _next := 6.0                               ## seconds until the next raven
var _asked := {}
var _look_t := 0.0


## Puts them into the story. null = there are none here.
static func put_into(story: Story) -> Node2D:
	if not live or story == null or Story.hunting or not FileAccess.file_exists(FILE):
		return null
	var w = new()
	w.name = "Wildlife"
	w.setup(story.world, story.lofi, JSON.parse_string(FileAccess.get_file_as_string(FILE)))
	story.add_child(w)
	return w


func setup(its_world: Node2D, his: Lofi, d: Dictionary) -> void:
	world = its_world
	lofi = his
	for h: Dictionary in d.get("elks", []):
		herds.append({"at": _points(h["at"]), "level": int(h.get("level", 1)), "roam": float(h.get("roam", 260.0)), "here": {}, "fallen": {}})
	for f: Dictionary in d.get("foxes", []):
		packs.append({"at": _points(f["at"]), "roam": float(f.get("roam", 900.0)), "here": {}})
	var r: Dictionary = d.get("ravens", {})
	for o: Array in r.get("over", []):
		sky.append(Rect2(o[0], o[1], o[2], o[3]))
	if r.has("every"):
		_every = Vector2(r["every"][0], r["every"][1])
	_most = int(r.get("most", 2))
	_lands = float(r.get("lands", 0.5))
	_next = randf_range(4.0, 12.0)


static func _points(a: Array) -> Array:
	return a.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]))


func _ready() -> void:
	add_to_group("wildlife")


## Everyone is back at his place, whole and calm (after a rest, or when he has travelled).
func again() -> void:
	for h in herds:
		for e: Variant in (h["here"] as Dictionary).values() + (h["fallen"] as Dictionary).values():
			if is_instance_valid(e):
				e.queue_free()
		h["here"] = {}
		h["fallen"] = {}
	for f in packs:
		_send_home(f)
	for r: Variant in ravens:
		if is_instance_valid(r):
			r.queue_free()
	ravens = []


## Is one of them after him just now? (Nothing waits for that: no fire, no save. The music might want to know.)
func angry() -> bool:
	for h in herds:
		for e: Variant in (h["here"] as Dictionary).values():
			if is_instance_valid(e) and e.angry():
				return true
	return false


func _physics_process(delta: float) -> void:
	if lofi == null or not is_instance_valid(lofi) or world == null:
		return
	_next -= delta
	_look_t -= delta
	if _look_t > 0.0:
		return
	_look_t = LOOK_EVERY
	var after: Array = []
	for h in herds:
		_look_at_herd(h)
		for e: Variant in (h["here"] as Dictionary).values():
			if is_instance_valid(e) and e.angry():
				after.append(e)
	if not after.is_empty():                   # round the rocks, not against them
		Ways.show(after, lofi)
	for f in packs:
		_look_at_foxes(f)
	_look_at_sky()


## Are the drawings of this kind there? He is on his way: they are sent for, and unpacked page by page.
func _ready_to_come(kind: String, far: float) -> bool:
	if blind:
		return true
	if far < FETCH and not _asked.has(kind):
		_asked[kind] = true
		LateArt.want(kind)
		if OS.has_feature("web"):
			LateArt.when(kind, func() -> void: BeastView.warm_slowly(WHO[kind], get_tree()))
	return LateArt.has(kind) and BeastView.at_hand(WHO[kind])


func _nearest(at: Array) -> float:
	var best := INF
	for p: Vector2 in at:
		best = minf(best, p.distance_to(lofi.global_position))
	return best


# --- the elks ------------------------------------------------------------------------------------------------------------

func _look_at_herd(h: Dictionary) -> void:
	var far := _nearest(h["at"])
	var here: Dictionary = h["here"]
	if here.is_empty():
		if _ready_to_come("elk", far) and far < APPEAR and (h["fallen"] as Dictionary).size() < (h["at"] as Array).size():
			for i in (h["at"] as Array).size():
				if not (h["fallen"] as Dictionary).has(i):
					here[i] = _elk(h, i)
			for e: Node2D in here.values():
				e.herd = here.values()
		return
	var nearest := far
	for i: int in here.keys():
		if not is_instance_valid(here[i]):     # (the lake has taken it)
			here.erase(i)
		else:
			nearest = minf(nearest, (here[i] as Node2D).global_position.distance_to(lofi.global_position))
	if nearest > GONE:
		for e: Node2D in here.values():
			e.queue_free()
		h["here"] = {}


func _elk(h: Dictionary, i: int) -> Node2D:
	var e := ELK.new()
	e.name = "Elk"
	var level := int(h["level"])
	e.strengthen(Growth.foe_level(level), Growth.ahead(level))
	e.position = h["at"][i]
	e.home = e.position
	e.roam = h["roam"]
	e.netted = not blind
	e.angered.connect(func(who: Node2D) -> void:
		for o: Variant in (h["here"] as Dictionary).values():      # the others run
			if is_instance_valid(o) and o != who:
				o.flee(lofi.global_position))
	e.died.connect(func(who: Node2D, _by_slam: bool) -> void:
		(h["here"] as Dictionary).erase(i)
		(h["fallen"] as Dictionary)[i] = who
		Growth.learn("elk")
		FLOW.send(world, who.global_position, int(Growth.WORTH.get("elk", 10)), lofi))
	world.add_child(e)
	return e


# --- the foxes -----------------------------------------------------------------------------------------------------------

func _look_at_foxes(f: Dictionary) -> void:
	var far := _nearest(f["at"])
	var here: Dictionary = f["here"]
	if here.is_empty():
		if _ready_to_come("fox", far) and far < APPEAR:
			var ice: Array[PackedVector2Array] = []
			for lake in get_tree().get_nodes_in_group("ice"):
				if lake.get("ice") is PackedVector2Array and not (lake.get("ice") as PackedVector2Array).is_empty():
					ice.append(lake.get("ice"))
			for i in (f["at"] as Array).size():
				var x := FOX.new()
				x.name = "Fox"
				x.position = f["at"][i]
				x.home = x.position
				x.roam = f["roam"]
				x.ice = ice
				x.netted = not blind
				world.add_child(x)
				here[i] = x
		return
	for x: Node2D in here.values():
		far = minf(far, x.global_position.distance_to(lofi.global_position))
	if far > GONE:
		_send_home(f)


func _send_home(f: Dictionary) -> void:
	for x: Variant in (f["here"] as Dictionary).values():
		if is_instance_valid(x):
			x.queue_free()
	f["here"] = {}


# --- the ravens ----------------------------------------------------------------------------------------------------------

func _look_at_sky() -> void:
	ravens = ravens.filter(func(r: Variant) -> bool: return is_instance_valid(r))
	var at := lofi.global_position
	var far := INF
	for s in sky:
		far = minf(far, at.distance_to(at.clamp(s.position, s.end)))
	if not _ready_to_come("raven", far) or far > 0.0 or _next > 0.0:
		return
	_next = randf_range(_every.x, _every.y)
	if ravens.size() < _most:
		send_raven(_landing() if randf() < _lands else Vector2.INF)


## One comes in from outside the picture, passes over him, and is gone on the other side; or it comes down at `land`.
func send_raven(land := Vector2.INF) -> Node2D:
	var r := RAVEN.new()
	r.name = "Raven"
	r.over = randf_range(3.1, 4.0)
	var way := Vector2.from_angle(randf_range(-0.45, 0.45) + (PI if randf() < 0.5 else 0.0))
	var up := r.over * BeastView.PX_PER_M * 0.866
	# it is drawn that high above the spot it flies over: that spot passes below him, and the bird through his picture
	var by := (land if land.is_finite() else lofi.global_position + Vector2(randf_range(-260, 260), up * randf_range(0.45, 0.95)))
	r.position = by - Vector2(way.x, way.y * 0.5).normalized() * 1500.0
	r.land = land
	r.sits = randf_range(9.0, 22.0)
	r.off(way)
	world.add_child(r)
	ravens.append(r)
	return r


## A free spot in his picture where one could come down.
func _landing() -> Vector2:
	for k in 12:
		var p := lofi.global_position + Vector2.from_angle(randf() * TAU) * Vector2(1.0, 0.6) * randf_range(520.0, 760.0)
		var there := Ways.free_near(p) if not blind else p
		if there.is_finite() and (blind or Ways.roomy(there)):
			return there
	return Vector2.INF
