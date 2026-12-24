class_name Outland
extends Node2D
## The land past the village, in painted tiles (data/levels/road.json from tools/art/cut_road.py). A tile is loaded when Lofi
## comes near it and let go when he is far away, so the world can grow without filling a phone's memory. What must always be
## there is part of the level itself: the floor's walls and the camera's ways (tools/build_village_b.gd).
## Put it in a level beside the y-sorted World.

const NEAR := 1750.0                     ## px between Lofi and a tile when it is loaded (his view reaches about 1050, a sprint covers 600 in a second)
const FAR := 3200.0                      ## ... and let go
const PER_LOOK := 0.12                   ## seconds between two looks; at most one tile is begun per look
const A_FRAME := 4000                    ## microseconds of a frame that go into new pictures; one part of the ground or one piece at least
const JUMP := 900.0                      ## px between two looks: he did not run there, he was put there (a game that goes on, a rest)
const SEES := Vector2(1450, 950)         ## ... and then everything that near across and down comes at once, behind the curtain
const PART := 512.0                      ## a ground painting comes in parts of about this size ...
const RIM := 4.0                         ## ... each with this much of its neighbours round it (both as in tools/art/split_grounds.py)

@export_file("*.json") var data_path := ""
@export var pack := ""                   ## the web file its pictures come in (LateArt); empty = always there
@export var world_path := NodePath("../World")

## The lines where this land begins (two points each): solid until its pictures are here, so nobody walks out into nothing.
@export var gate := PackedVector2Array()
## What the camera learns once the pictures are here (Room.join): the painting's own stretch, an old one it makes wider, and the ways
## between them (-1 = this land's own, -2 = the wider old one).
@export var zone := Rect2()
@export var widens := -1
@export var widened := Rect2()
@export var rails: Array[PackedVector2Array] = []
@export var rail_zones: Array[Vector2i] = []
@export var rail_reaches: Array[Vector2] = []

signal tile_loaded(tile: String)
signal broke(what: String)                       ## one of its breakable things has been smashed

var gone := {}                           ## breakable things that are gone: name -> true (Story keeps the ones that stay gone)

var tiles: Array[Dictionary] = []        ## {name, rect, ground (JSON), props (JSON), holder, loaded}
var ready_to_load := false
var _wait := 0.0
var _coming: Array[Array] = []           ## what is still to be put up: [the node it goes into, who makes it, from what, where, how far off]
var _seen := Vector2.INF                 ## where he was at the last look
var _world: Node2D
var _bar: StaticBody2D
var _told := 0.0


func _ready() -> void:
	add_to_group("outland")
	_world = get_node(world_path) as Node2D
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data_path))
	for g: Dictionary in d["grounds"]:
		var holder := Node2D.new()                    # empty until he is near; its place among the others is its drawing order
		holder.name = String(g["name"]).to_pascal_case()
		add_child(holder)
		var rect := Rect2(g["at"][0], g["at"][1], g["size"][0], g["size"][1])
		tiles.append({"name": g["name"], "rect": rect, "ground": g, "props": [], "breakables": [], "holder": holder, "standing": null, "loaded": false})
	for p: Dictionary in d["props"]:                  # each piece belongs to the last tile that holds its foot (the one on top there)
		var foot := Vector2(float(p["top_left"][0]) + 40.0, float(p["sort_y"]))
		var home := tiles[0]
		for t in tiles:
			if (t["rect"] as Rect2).has_point(foot):
				home = t
		(home["props"] as Array).append(p)
	for p: Dictionary in d.get("breakables", []):
		var foot := Vector2(float(p["crop"][0]) + float(p["crop"][2]) * 0.5, float(p["sort_y"]))
		var home := tiles[0]
		for t in tiles:
			if (t["rect"] as Rect2).has_point(foot):
				home = t
		(home["breakables"] as Array).append(p)
	if d.has("shade"):
		_when_in(func() -> void: _add_shade(d["shade"]))
	_when_in(func() -> void:
		ready_to_load = true
		var room := get_parent() as Room
		if room and zone.has_area():
			room.join(self)
		if _bar:
			_bar.queue_free()
			_bar = null)
	if not ready_to_load and gate.size() >= 2:
		_bar = StaticBody2D.new()
		_bar.collision_layer = 1
		_bar.collision_mask = 0
		for i in range(0, gate.size() - 1, 2):
			var shape := CollisionShape2D.new()
			var line := SegmentShape2D.new()
			line.a = gate[i]
			line.b = gate[i + 1]
			shape.shape = line
			_bar.add_child(shape)
		add_child(_bar)


func _when_in(what: Callable) -> void:
	if pack == "":
		what.call()
	else:
		LateArt.when(pack, what)


func _process(delta: float) -> void:
	_put_up()
	_wait -= delta
	_told -= delta
	if _wait > 0.0:
		return
	_wait = PER_LOOK
	var lofi := get_tree().get_first_node_in_group("player") as Node2D
	if not ready_to_load:
		if _bar and lofi and _told <= 0.0 and range(0, gate.size() - 1, 2).any(func(i: int) -> bool: return Geometry2D.get_closest_point_to_segment(lofi.global_position, gate[i], gate[i + 1]).distance_to(lofi.global_position) < 90.0):
			var room := get_parent() as Room
			if room and room.hud:
				room.hud.pickup("The way ahead is still loading")
			_told = 4.0
		return
	if lofi:
		var at := lofi.global_position
		if _seen.is_finite() and _seen.distance_to(at) < JUMP:
			look(at)
		else:
			while not look(at):
				pass
			var later: Array[Array] = []
			for c in _coming:
				if (c[3] as Rect2).grow_individual(SEES.x, SEES.y, SEES.x, SEES.y).has_point(at):
					_make(c)
				else:
					later.append(c)
			_coming = later
		_seen = at


## Loads the nearest tile that is missing and lets go of the far ones. True if everything near is there.
func look(at: Vector2, all := false) -> bool:
	var next: Dictionary = {}
	var best := NEAR
	for t in tiles:
		var d := distance(t["rect"], at)
		if t["loaded"] and d > FAR:
			_let_go(t)
		elif not t["loaded"] and d < best:
			next = t
			best = d
	if next.is_empty():
		return true
	_load(next, at)
	if all:
		_put_up(true)
	return look(at, true) if all else false


## A frame's share of the tiles that came last (a whole painting at once stood the game still for a third of a second).
func _put_up(all := false) -> void:
	if not all and Gently.busy():
		return                                                    # this frame unpacks somebody's drawings already
	var began := Time.get_ticks_usec()
	while not _coming.is_empty() and (all or Time.get_ticks_usec() - began < A_FRAME):
		_make(_coming.pop_front())


## Is everything of it there, every part and every stone?
func all_up() -> bool:
	return ready_to_load and _coming.is_empty() and tiles.all(func(t: Dictionary) -> bool: return t["loaded"])


func _make(c: Array) -> void:
	if is_instance_valid(c[0]) and not (c[0] as Node).is_queued_for_deletion():
		(c[0] as Node2D).add_child((c[1] as Callable).call(c[2]))


static func distance(r: Rect2, p: Vector2) -> float:
	return p.distance_to(p.clamp(r.position, r.end))


func _load(t: Dictionary, at: Vector2) -> void:
	t["loaded"] = true
	var g: Dictionary = t["ground"]
	var rect: Rect2 = t["rect"]
	var holder: Node2D = t["holder"]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/snow_plate.gdshader")
	m.set_shader_parameter("in_parts", true)
	var plate := Node2D.new()                                     # the painting, in its parts; they share its material
	plate.name = "Plate"
	plate.material = m
	plate.position = rect.position
	holder.add_child(plate)
	for p: Array in parts_of(g["texture"], rect.size):
		_coming.append([plate, _part, p, Rect2(rect.position + (p[1] as Rect2).position, (p[1] as Rect2).size), 0.0])
	var fine := String(g["texture"]).get_base_dir() + "/parts/%s_snow.png" % g["name"]
	var mask: Texture2D = null
	var snow: Image = null
	if g.has("snow_mask"):
		if ResourceLoader.exists(fine):
			snow = load(fine) as Image
			mask = ImageTexture.create_from_image(snow)
		else:
			mask = load(g["snow_mask"])
		m.set_shader_parameter("snow_mask", mask)
	var trail := SnowTrail.new()                                  # footprints, at half detail: a quarter of the memory
	trail.name = "SnowTrail"
	trail.position = rect.position
	trail.area = rect.size
	trail.texel = 2.0
	trail.surface_mask = mask
	trail._surface = snow
	trail.ground_path = NodePath("../Plate")
	holder.add_child(trail)
	var standing := Node2D.new()
	standing.name = holder.name + "Props"
	standing.y_sort_enabled = true
	for p: Dictionary in t["breakables"]:
		if not gone.has(p["name"]):
			_coming.append([standing, _breakable, p, Rect2(p["crop"][0], p["crop"][1], p["crop"][2], p["crop"][3]), 0.0])
	for p: Dictionary in t["props"]:
		_coming.append([standing, _prop, p, Rect2(p["top_left"][0], p["top_left"][1], 60.0, maxf(float(p["sort_y"]) - float(p["top_left"][1]), 1.0)), 0.0])
	_world.add_child(standing)
	for c in _coming:                                             # the nearest first; what stands somewhere after the ground there
		c[4] = distance(c[3], at) + (120.0 if c[0] is Node2D and (c[0] as Node2D).y_sort_enabled else 0.0) if is_instance_valid(c[0]) else 0.0
	_coming.sort_custom(func(a: Array, b: Array) -> bool: return a[4] < b[4])
	t["standing"] = standing
	tile_loaded.emit(t["name"])


## The parts of a painting: [picture, where it lies in the painting]. Without the parts (tools/art/split_grounds.py makes them, they
## are not kept in git) it is the whole picture.
static func parts_of(picture: String, size: Vector2) -> Array:
	var name_of := picture.get_base_dir() + "/parts/" + picture.get_file().get_basename() + "_%d_%d.png"
	if not ResourceLoader.exists(name_of % [0, 0]):
		return [[picture, Rect2(Vector2.ZERO, size)]]
	var many := Vector2i(maxi(roundi(size.x / PART), 1), maxi(roundi(size.y / PART), 1))
	var out := []
	for c in many.x:
		for r in many.y:
			var spot := Vector2(c, r) * PART
			out.append([name_of % [c, r], Rect2(spot, Vector2(size.x if c == many.x - 1 else spot.x + PART, size.y if r == many.y - 1 else spot.y + PART) - spot)])
	return out


func _part(p: Array) -> Sprite2D:
	var spr := Sprite2D.new()
	var spot: Rect2 = p[1]
	spr.texture = load(p[0])
	spr.centered = false
	spr.position = spot.position
	spr.use_parent_material = true
	if "/parts/" in String(p[0]):
		spr.region_enabled = true
		spr.region_rect = Rect2(Vector2(RIM, RIM), spot.size)
	return spr


func _let_go(t: Dictionary) -> void:
	t["loaded"] = false
	for c in (t["holder"] as Node2D).get_children():
		c.queue_free()
	if is_instance_valid(t["standing"]):
		(t["standing"] as Node2D).queue_free()
	t["standing"] = null


## Something Lofi can walk behind, cut out of the painting; sorted at its foot.
func _prop(p: Dictionary) -> Node2D:
	var tex: Texture2D = load(p["texture"])
	var tl := Vector2(p["top_left"][0], p["top_left"][1])
	var node := Node2D.new()
	node.name = String(p["name"]).to_pascal_case()
	node.position = Vector2(tl.x + tex.get_width() / 2.0, float(p["sort_y"]))
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = tex
	spr.centered = false
	spr.position = tl - node.position
	node.add_child(spr)
	if String(p.get("kind", "")) in ["bush", "thin"]:             # twigs: he shows between them anyway
		return node
	var see := SeeThrough.new()
	see.name = "SeeThrough"
	node.add_child(see)
	return node


## Every breakable thing stands again, except what stays gone for good (a rest, a new game, a game that goes on).
func again(but: Dictionary) -> void:
	gone = but.duplicate()
	for t in tiles:
		if not t["loaded"] or not is_instance_valid(t["standing"]):
			continue
		for c in (t["standing"] as Node2D).get_children():
			if c is Breakable:
				(t["standing"] as Node2D).remove_child(c)
				c.queue_free()
		for p: Dictionary in t["breakables"]:
			if not gone.has(p["name"]):
				(t["standing"] as Node2D).add_child(_breakable(p))


## Something that breaks under his blows and is gone then (ice). Made like the yard's (tools/build_village_b.gd), with one picture.
func _breakable(b: Dictionary) -> Breakable:
	var node := Breakable.new()
	node.name = String(b["name"]).to_pascal_case()
	var tl := Vector2(b["crop"][0], b["crop"][1])
	node.position = Vector2(tl.x + float(b["crop"][2]) / 2.0, float(b["sort_y"]))
	node.hp = int(b["hp"])
	node.kind = b["kind"]
	var tex: Texture2D = load((b["frames"] as Array)[0])
	var pivot := Node2D.new()
	pivot.name = "Pivot"
	node.add_child(pivot)
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = tex
	spr.centered = false
	spr.position = tl - node.position
	spr.scale = Vector2(b["crop"][2], b["crop"][3]) / tex.get_size()
	pivot.add_child(spr)
	var see := SeeThrough.new()
	see.name = "SeeThrough"
	pivot.add_child(see)
	var body := StaticBody2D.new()
	body.name = "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	var hurt := Area2D.new()
	hurt.name = "Hurtbox"
	hurt.collision_layer = 64
	hurt.collision_mask = 0
	for pair: Array in [[body, b["footprint"]], [hurt, b["hurtbox"]]]:
		var shape := CollisionPolygon2D.new()
		shape.name = "Shape"
		shape.polygon = PackedVector2Array((pair[1] as Array).map(func(q: Array) -> Vector2: return Vector2(q[0], q[1]) - node.position))
		(pair[0] as Node).add_child(shape)
		node.add_child(pair[0])
	if b.get("shade") is Dictionary:
		var c := CastShadow.new()
		c.name = "Shade"
		c.fixed = true
		c.texture = load(b["shade"]["texture"])
		c.position = Vector2(b["shade"]["at"][0], b["shade"]["at"][1]) - node.position
		c.scale = Vector2.ONE * float(b["shade"]["scale"])
		node.add_child(c)
	node.broken.connect(func() -> void:
		gone[b["name"]] = true
		broke.emit(b["name"]))
	return node


func _add_shade(s: Dictionary) -> void:
	var shade := WorldShade.new()
	shade.name = "Shade"
	shade.z_as_relative = false
	shade.z_index = -2                                          # over the ground and the prints, under everyone's own shadow
	shade.texture = load(s["texture"])
	shade.rect = Rect2(s["rect"][0], s["rect"][1], s["rect"][2], s["rect"][3])
	add_child(shade)
