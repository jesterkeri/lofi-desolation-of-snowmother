extends SceneTree
## Builds scenes/levels/VillageSquare.tscn from ChatGPT's paint-over of the village grey-box. Hades method: the painting is the room. Data from
## tools/art/cut_village_b.py (data/levels/village_b.json): the ground image, one walkable outline (arena, stairs, camp ledge, the strip behind the hut,
## the bridge, the landing across the river), obstacles inside it, and the props Lofi can walk behind (hut, drying rack, log pile) as Y-sorted cut-outs
## with a SeeThrough each (his faint outline shows when they hide him). The previous village (tools/build_village.gd) is kept but no longer built.
##   godot --headless --path. --script res://tools/build_village_b.gd

const DATA := "res://data/levels/village_b.json"
## The training yard is part of the same map: its painting sits up and to the right of the village's, overlapping its top-right corner. No scene change.
const YARD := "res://data/levels/yard2.json"
## The camera's path from the village into the yard (world px), and the stretch of it (arc lengths on the smoothed path)
## over which the camera changes from one painting to the other: from the hut front, over the bridge, up the snow shelf,
## settled by the practice ring (room.gd splits it up for the window's shape; tests/probe_cam.gd checks the pace and
## that the view stays on the paintings for several window shapes).
const CAMERA_RAIL := [Vector2(1640, 1010), Vector2(1880, 1060), Vector2(2300, 890), Vector2(2440, 830), Vector2(2560, 720),
	Vector2(2672, 562), Vector2(2886, 496), Vector2(3018, 508), Vector2(3144, 476), Vector2(3304, 380), Vector2(3462, 124)]
const CAMERA_SPAN := Vector2(0, 2140)
## The village street joins the square on its right, under the yard. Its ground draws over the square's and yard's edges and fades into them (data
## "band").
const STREET := "res://data/levels/street.json"
const SHADE := "res://data/levels/shade.json"
## The painting below the square (21 Dec, ChatGPT; tools/art/cut_below.py): the empty corner under the square's painting,
## so the camera can follow Lofi on the square's lower snow instead of stopping at the painting's bottom edge.
const BELOW := "res://data/levels/below.json"
## The camera's path from the square's lower snow, across the corner, over the footbridge, to the street's common.
const STREET_RAIL := [Vector2(1650, 1880), Vector2(1900, 1878), Vector2(2150, 1870), Vector2(2350, 1880), Vector2(2680, 1903),
	Vector2(2870, 1900), Vector2(3085, 1918), Vector2(3340, 1873), Vector2(3520, 1880), Vector2(3920, 1868)]
## The stretch of it over which the camera changes paintings: across the square's lower snow, done before the snow ledge to the bridge. Below the square's
## painting only the street's is painted, so the camera can only drop to follow Lofi down there once it has slid right far enough to see none of the
## unpainted corner.
const STREET_SPAN := Vector2(0, 1050)
## How far from that path it still steers the camera (fully .. not at all): to the rocks between the square's lower
## snow and the terrace above it, so its edge lies off the floor right of x 1920 (where the camera leans toward the
## street, and would drop the lean there) and clear of the yard path's reach on the terrace (the two paths are only
## ~880 px apart there)
const STREET_REACH := Vector2(200, 420)
## Level 1's road joins the street on its right (23 Dec): three paintings over Astra's 3D (tools/art/road_from_3d.py, cut_road.py).
## Its pictures come and go with Lofi (scripts/world/outland.gd); its floor and the camera's ways over it are built in here.
const ROAD := "res://data/levels/road.json"
const STORY := "res://data/story/level1.json"
## The camera's ways from one painting to the next, along the trodden path: street to snowfield, snowfield to forest, forest to
## camp (the paintings overlap by 768 px; the view needs about 1300 px of path to change over at his pace).
const ROAD_RAILS := [
	[Vector2(4080, 1800), Vector2(4300, 1745), Vector2(4520, 1690), Vector2(4700, 1645), Vector2(4881, 1612), Vector2(4987, 1572), Vector2(5103, 1554),
		Vector2(5240, 1622), Vector2(5412, 1658), Vector2(5622, 1626), Vector2(5841, 1568), Vector2(6023, 1505)],
	[Vector2(6023, 1505), Vector2(6239, 1418), Vector2(6477, 1331), Vector2(6696, 1255), Vector2(6905, 1170), Vector2(7121, 1085), Vector2(7296, 1041),
		Vector2(7522, 989), Vector2(7765, 930), Vector2(7956, 905), Vector2(8118, 877)],
	[Vector2(8287, 794), Vector2(8451, 709), Vector2(8610, 617), Vector2(8773, 552), Vector2(8981, 487), Vector2(9203, 444), Vector2(9384, 377),
		Vector2(9526, 318), Vector2(9741, 272), Vector2(9935, 222), Vector2(10162, 160), Vector2(10384, 131), Vector2(10579, 126)],
]
const ROAD_REACH := Vector2(300, 1100)
## The open land behind the hunter's camp (23 Dec): the thaw with its lake and the valley of the rock spires, twelve paintings that make
## one picture (tools/art/open_from_3d.py, cut_open.py). The camera moves freely in it; the way in leads up from the camp.
## The village gate and the gully behind it (23 Dec): the story's way out, from the training yard's path up through the gate Ullr froze shut,
## and down to the snowfield (tools/art/cut_pass.py). Its pictures come later (pack "pass"), and so do the camera's ways there (Room.join).
const PASS := "res://data/levels/pass.json"
const PASS_ZONE := Rect2(3700, -2636, 3072, 3636)          ## the gate, the gully and the yard's right part: painted all over
const PASS_YARD := Rect2(1920, -960, 5376, 2048)           ## the yard with the gully and the snowfield's top beside it
const PASS_UP := [Vector2(3918, -214), Vector2(4250, -452), Vector2(4586, -784), Vector2(4749, -1450)]
const PASS_DOWN := [Vector2(5772, -232), Vector2(5850, 68), Vector2(5985, 455), Vector2(6032, 810), Vector2(6030, 1120)]
const OPEN := "res://data/levels/open.json"
const OPEN_RAIL := [Vector2(10579, 126), Vector2(12240, -720)]
## Who lives here and where: the elder by the fire,
## the mother and her sleepy child in front of the hut, the round one by the bench, and three who walk about: the
## hunter by the stairs, and the lanky kid with the toddler trailing after him on the snow where Lofi starts.
const VILLAGERS := [
	{"name": "Elder", "who": "elder", "idle": "staff", "view": "se", "at": Vector2(1365, 1462), "girth": 1.0},
	{"name": "Mother", "who": "mother", "idle": "relax", "view": "se", "at": Vector2(930, 1425), "girth": 1.0},
	{"name": "SleepyChild", "who": "child", "idle": "sit", "view": "s", "at": Vector2(1035, 1440), "girth": 0.75},
	# spread out over the whole village: the round one runs the carver's workshop in the street (VILLAGE_STREET_PLAN.md), the hunter walks the street's
	# common, the kids play on the square's lower snow down to the forest
	{"name": "RoundOne", "who": "round", "idle": "relax", "view": "se", "at": Vector2(3680, 2400), "girth": 1.7},
	{"name": "Hunter", "who": "hunter", "idle": "relax", "at": Vector2(3700, 1780), "girth": 1.15,
		"path": [Vector2(3700, 1780), Vector2(4050, 1720), Vector2(4320, 1880), Vector2(4000, 2020), Vector2(3750, 1960)]},
	# the same hunter once more, in the training yard for good (survival too): he is the one Lofi will spar with. He stands
	# beside the ring with his spear and keeps his eyes on Lofi
	{"name": "Trainer", "who": "hunter", "idle": "relax", "view": "se", "mirrored": true, "at": Vector2(3860, -230), "girth": 1.15,
		"turns": true, "notice": 900.0},
	{"name": "LankyKid", "who": "lanky", "idle": "relax", "at": Vector2(1620, 1750), "girth": 0.8, "pause": Vector2(1.5, 4.0),
		"path": [Vector2(1640, 1750), Vector2(1480, 2060), Vector2(900, 2030), Vector2(1000, 1745)]},
	{"name": "Toddler", "who": "toddler", "idle": "relax", "at": Vector2(1540, 1745), "girth": 0.7, "pace": 2.2, "follow": NodePath("../LankyKid")},
]


var _prop_shades := {}                          ## the breakable props' own shade (shade.json)

func _initialize() -> void:
	_save(_build(), "res://scenes/levels/VillageSquare.tscn")
	quit()


func _pts(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in a:
		out.append(Vector2(p[0], p[1]))
	return out


func _build() -> Node2D:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var size := Vector2(d["size"][0], d["size"][1])
	var root := Node2D.new()
	root.name = "VillageSquare"
	root.set_script(load("res://scripts/levels/room.gd"))
	# The HUD, from the director's kit and designs (live since 18 Dec: "Yes, make it live"; HUD_DESIGN.md): area name, a first
	# objective (a stand-in until the story's quests exist), the minimap (a stand-in made of the two paintings until the
	# ink map painting exists; it covers the village and the yard) with the chief's fire marked.
	root.set("hud_area", "Snowmother Village")
	root.set("hud_objective", "Explore the village")
	root.set("hud_map", "res://art/ui/hud/map_village.webp")
	root.set("hud_map_rect", Rect2(0, -4972, 18816, 7788))    # the village, the yard, the street, Level 1's road and the open land (make_map_standin.py)
	root.set("hud_fires", PackedVector2Array([Vector2(d["fx"]["fire"][0], d["fx"]["fire"][1])]))
	root.set("room_width", size.x)
	root.set("room_height", size.y)
	root.set("margin", 0)
	root.set("top_extra", 0)

	var y: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(YARD)) if FileAccess.file_exists(YARD) else {}
	var yoff := Vector2(y["offset"][0], y["offset"][1]) if not y.is_empty() else Vector2.ZERO
	if not y.is_empty():
		var yg := Node2D.new()
		yg.name = "YardGround"
		yg.z_index = -11
		root.add_child(yg)
		var yp := Sprite2D.new()
		yp.name = "Plate"
		yp.texture = load(y["ground"])
		yp.centered = false
		yp.position = yoff
		var ym := ShaderMaterial.new()
		ym.shader = load("res://scripts/fx/snow_plate.gdshader")
		ym.set_shader_parameter("snow_mask", load(y["fx"]["snow_mask"]))
		yp.material = ym
		yg.add_child(yp)

	var st: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(STREET)) if FileAccess.file_exists(STREET) else {}
	var soff := Vector2(st["offset"][0], st["offset"][1]) if not st.is_empty() else Vector2.ZERO
	if not st.is_empty():
		var sg := Node2D.new()
		sg.name = "StreetGround"
		sg.z_index = -9                           # over the square's and the yard's edges, fading into them
		root.add_child(sg)
		var sp := Sprite2D.new()
		sp.name = "Plate"
		sp.texture = load(st["ground"])
		sp.centered = false
		sp.position = soff
		var sm2 := ShaderMaterial.new()
		sm2.shader = load("res://scripts/fx/snow_plate.gdshader")
		sm2.set_shader_parameter("snow_mask", load(st["fx"]["snow_mask"]))
		sp.material = sm2
		sg.add_child(sp)
		var sw: Dictionary = st["fx"].get("water", {}) if st["fx"].get("water") != null else {}
		if not sw.is_empty():                       # the street's river flows on from the square's
			var sriver := Sprite2D.new()
			sriver.name = "StreetRiver"
			sriver.texture = load(sw["base"])
			sriver.centered = false
			sriver.position = soff + Vector2(sw["top_left"][0], sw["top_left"][1])
			var swm := ShaderMaterial.new()
			swm.shader = load("res://scripts/fx/water_flow.gdshader")
			swm.set_shader_parameter("mask_tex", load(sw["mask"]))
			swm.set_shader_parameter("noise_tex", load("res://art/fx/noise_tile.png"))
			swm.set_shader_parameter("flow", Vector2(sw["flow"][0], sw["flow"][1]))
			swm.set_shader_parameter("fall_dir", Vector2(sw["flow"][0], sw["flow"][1]))
			swm.set_shader_parameter("fall_uv", Vector4(0, 0, 0, 0))     # no waterfall in the street
			sriver.material = swm
			sg.add_child(sriver)

	var bl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BELOW)) if FileAccess.file_exists(BELOW) else {}
	if not bl.is_empty():
		var bg := Node2D.new()
		bg.name = "BelowGround"
		bg.z_index = -8                           # over the square's bottom edge and the street's left edge, fading in
		root.add_child(bg)
		var bp := Sprite2D.new()
		bp.name = "Plate"
		bp.texture = load(bl["ground"])
		bp.centered = false
		bp.position = Vector2(bl["top_left"][0], bl["top_left"][1])
		var bm := ShaderMaterial.new()
		bm.shader = load("res://scripts/fx/snow_plate.gdshader")
		bp.material = bm                          # footprints, from its own snow trail (below)
		bg.add_child(bp)

	var ground := Node2D.new()
	ground.name = "Ground"
	ground.z_index = -10
	root.add_child(ground)
	var plate := Sprite2D.new()
	plate.name = "Plate"
	plate.texture = load(d["ground"])
	plate.centered = false
	var pm := ShaderMaterial.new()
	pm.shader = load("res://scripts/fx/snow_plate.gdshader")
	plate.material = pm                     # footprints pressed into it by the snow simulation
	if d.get("fx", {}).has("snow_mask"):      # prints only in snow, not on the stone stairs or the bridge
		pm.set_shader_parameter("snow_mask", load(d["fx"]["snow_mask"]))
	ground.add_child(plate)
	var snow: Node2D = load("res://scripts/world/snow_trail.gd").new()
	snow.name = "SnowTrail"
	snow.set("area", size)
	snow.set("ground_path", NodePath("../Ground/Plate"))
	if d.get("fx", {}).has("snow_mask"):
		snow.set("surface_mask", load(d["fx"]["snow_mask"]))
	root.add_child(snow)
	if not y.is_empty():
		var ys: Node2D = load("res://scripts/world/snow_trail.gd").new()
		ys.name = "YardSnowTrail"
		ys.position = yoff
		ys.set("area", Vector2(y["size"][0], y["size"][1]))
		ys.set("ground_path", NodePath("../YardGround/Plate"))
		ys.set("surface_mask", load(y["fx"]["snow_mask"]))
		root.add_child(ys)
	if not st.is_empty():
		var ss: Node2D = load("res://scripts/world/snow_trail.gd").new()
		ss.name = "StreetSnowTrail"
		ss.position = soff
		ss.set("area", Vector2(st["size"][0], st["size"][1]))
		ss.set("ground_path", NodePath("../StreetGround/Plate"))
		ss.set("surface_mask", load(st["fx"]["snow_mask"]))
		root.add_child(ss)
	if not bl.is_empty():                         # prints in the snow on the strip down to the forest below the square
		var bs: Node2D = load("res://scripts/world/snow_trail.gd").new()
		bs.name = "BelowSnowTrail"
		bs.position = Vector2(bl["top_left"][0], bl["top_left"][1])
		bs.set("area", Vector2(bl["size"][0], bl["size"][1]))
		bs.set("ground_path", NodePath("../BelowGround/Plate"))
		root.add_child(bs)

	# the shade of everything that stands in the village, the yard and the street (tools/art/pack_cast_shadows.py)
	var sj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHADE)) if FileAccess.file_exists(SHADE) else {}
	if not sj.is_empty():
		var shade: Sprite2D = load("res://scripts/world/world_shade.gd").new()
		shade.name = "WorldShade"
		shade.z_index = -2                        # over the ground and the prints, under everyone's own shadow
		shade.texture = load(sj["village"]["texture"])
		var sr: Array = sj["village"]["rect"]
		shade.set("rect", Rect2(sr[0], sr[1], sr[2], sr[3]))
		root.add_child(shade)
	_prop_shades = sj.get("breakables", {})

	var world := Node2D.new()
	world.name = "World"
	world.y_sort_enabled = true
	root.add_child(world)
	# the walkable outline is the wall: ledge faces, the gorge, slopes, the lean-to, the painting's edge
	var walls := StaticBody2D.new()
	walls.name = "Walls"
	walls.collision_layer = 1
	walls.collision_mask = 0
	var outline := CollisionPolygon2D.new()
	outline.name = "WalkOutline"
	outline.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	outline.polygon = _pts(d["walk"])
	walls.add_child(outline)
	if not y.is_empty():
		var merged := _merge_walk(_pts(d["walk"]), y, yoff)
		outline.polygon = merged[0]
		for i in range(1, merged.size()):         # islands left inside the merged floor are solid
			var island := CollisionPolygon2D.new()
			island.name = "WalkIsland%d" % i
			island.polygon = merged[i]
			walls.add_child(island)
		for k in y["holes"]:                      # the yard's fence posts, stumps, tree trunks, banner pole (from the 3D)
			var yh := CollisionPolygon2D.new()
			yh.name = String(k).to_pascal_case()
			yh.polygon = _shift(_pts(y["holes"][k]), yoff)
			walls.add_child(yh)
	if bl.get("walk") != null and (bl["walk"] as Array).size() > 2:   # the strip down to the forest below the square
		var bres: Array = Geometry2D.merge_polygons(outline.polygon, _pts(bl["walk"]))
		var bbest := 0
		for i in bres.size():
			if absf(_area(bres[i])) > absf(_area(bres[bbest])):
				bbest = i
		outline.polygon = bres[bbest]
	if not st.is_empty():                         # the street's floor joins the square's across its lower-right corner
		var res: Array = Geometry2D.merge_polygons(outline.polygon, _shift(_pts(st["walk"]), soff))
		var best := 0
		for i in res.size():
			if absf(_area(res[i])) > absf(_area(res[best])):
				best = i
		outline.polygon = res[best]
		for i in res.size():
			if i != best and Geometry2D.is_point_in_polygon(res[i][0], res[best]):
				var si := CollisionPolygon2D.new()
				si.name = "StreetIsland%d" % i
				si.polygon = res[i]
				walls.add_child(si)
		for k in st["holes"]:                     # the street's huts, walls, workshop, rack, trees, stones (from the 3D)
			var past := true                          # wholly past the street's picture: the road's own floor has that now
			for q in _shift(_pts(st["holes"][k]), soff):
				past = past and q.x > soff.x + float(st["size"][0]) - 40.0
			if past and FileAccess.file_exists(ROAD):
				continue
			var sh2 := CollisionPolygon2D.new()
			sh2.name = String(k).to_pascal_case()
			sh2.polygon = _shift(_pts(st["holes"][k]), soff)
			walls.add_child(sh2)
	var rd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROAD)) if FileAccess.file_exists(ROAD) else {}
	if not rd.is_empty():                         # the road's floor joins the street's between its two low walls
		var rres: Array = Geometry2D.merge_polygons(outline.polygon, _pts(rd["walk"]))
		var rbest := 0
		for i in rres.size():
			if absf(_area(rres[i])) > absf(_area(rres[rbest])):
				rbest = i
		assert(Geometry2D.is_point_in_polygon(Vector2(6023, 1505), rres[rbest]) and Geometry2D.is_point_in_polygon(Vector2(d["spawn"][0], d["spawn"][1]), rres[rbest]))
		outline.polygon = rres[rbest]
		for i in rres.size():
			if i != rbest and Geometry2D.is_point_in_polygon(rres[i][0], rres[rbest]):
				var ri := CollisionPolygon2D.new()
				ri.name = "RoadIsland%d" % i
				ri.polygon = rres[i]
				walls.add_child(ri)
		for i in (rd["holes"] as Array).size():       # rocks, bones, the fire ring, bushes
			var rh := CollisionPolygon2D.new()
			rh.name = "RoadHole%d" % i
			rh.polygon = _pts(rd["holes"][i])
			walls.add_child(rh)
		var land := Outland.new()
		land.name = "Road"
		land.z_index = -7                         # over the street's edge, fading into it
		land.data_path = ROAD
		land.pack = "road"
		land.gate = PackedVector2Array([Vector2(4986, 1480), Vector2(4986, 1760)])
		root.add_child(land)
	var pa: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PASS)) if FileAccess.file_exists(PASS) else {}
	if not pa.is_empty():                         # the gate's floor joins the yard's above and the snowfield's below: a round way
		var pres: Array = Geometry2D.merge_polygons(outline.polygon, _pts(pa["walk"]))
		var pbest := 0
		for i in pres.size():
			if absf(_area(pres[i])) > absf(_area(pres[pbest])):
				pbest = i
		assert(Geometry2D.is_point_in_polygon(Vector2(5850, -700), pres[pbest]) and Geometry2D.is_point_in_polygon(Vector2(d["spawn"][0], d["spawn"][1]), pres[pbest]))
		outline.polygon = pres[pbest]
		for i in pres.size():
			if i != pbest and Geometry2D.is_point_in_polygon(pres[i][0], pres[pbest]):
				var pi := CollisionPolygon2D.new()
				pi.name = "PassIsland%d" % i
				pi.polygon = pres[i]
				walls.add_child(pi)
		for i in (pa["holes"] as Array).size():
			var ph := CollisionPolygon2D.new()
			ph.name = "PassHole%d" % i
			ph.polygon = _pts(pa["holes"][i])
			walls.add_child(ph)
		var up := Outland.new()
		up.name = "VillageGate"
		up.z_index = -5                           # over the yard's and the snowfield's edges, fading into them
		up.data_path = PASS
		up.pack = "pass"
		up.gate = PackedVector2Array([Vector2(4180, -700), Vector2(4760, -700), Vector2(5660, 900), Vector2(6200, 900)])
		up.zone = PASS_ZONE
		up.widens = 1                             # (the yard)
		up.widened = PASS_YARD
		var ways: Array[PackedVector2Array] = [_chaikin(PASS_UP, 3), _chaikin(PASS_DOWN, 3)]
		var between: Array[Vector2i] = [Vector2i(-2, -1), Vector2i(-1, 3)]         # yard to gate, gully to snowfield
		var far: Array[Vector2] = [Vector2(260, 700), Vector2(420, 860)]
		up.rails = ways
		up.rail_zones = between
		up.rail_reaches = far
		root.add_child(up)
	var op: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OPEN)) if FileAccess.file_exists(OPEN) else {}
	if not op.is_empty():                         # the open land's floor joins the camp's where the path climbs out of it
		var ores: Array = Geometry2D.merge_polygons(outline.polygon, _pts(op["walk"]))
		var obest := 0
		for i in ores.size():
			if absf(_area(ores[i])) > absf(_area(ores[obest])):
				obest = i
		assert(Geometry2D.is_point_in_polygon(Vector2(d["spawn"][0], d["spawn"][1]), ores[obest]) and Geometry2D.is_point_in_polygon(Vector2(13729, -2443), ores[obest]))
		outline.polygon = ores[obest]
		for i in ores.size():
			if i != obest and Geometry2D.is_point_in_polygon(ores[i][0], ores[obest]):
				var oi := CollisionPolygon2D.new()
				oi.name = "OpenIsland%d" % i
				oi.polygon = ores[i]
				walls.add_child(oi)
		for i in (op["holes"] as Array).size():       # spires, boulders, bones, logs, trunks
			var oh := CollisionPolygon2D.new()
			oh.name = "OpenHole%d" % i
			oh.polygon = _pts(op["holes"][i])
			walls.add_child(oh)
		var wide := Outland.new()
		wide.name = "OpenLand"
		wide.z_index = -6                         # its left edge fades into the camp's picture
		wide.data_path = OPEN
		wide.pack = "open"
		wide.gate = PackedVector2Array([Vector2(11560, -640), Vector2(11560, -120)])
		root.add_child(wide)
	for frozen: Array in [["IceLake", "res://data/levels/lake.json", "open"], ["IcePond", "res://data/levels/pond.json", "road"]]:
		var ice := IcePatch.new()                 # breaks under his blow and takes whoever stands on it
		ice.name = frozen[0]
		ice.data_path = frozen[1]
		ice.pack = frozen[2]
		root.add_child(ice)
	for wl in d.get("walls", []):           # extra walls inside it: the stairs' right side
		var seg := CollisionShape2D.new()
		var sh := SegmentShape2D.new()
		sh.a = Vector2(wl[0][0], wl[0][1])
		sh.b = Vector2(wl[1][0], wl[1][1])
		seg.shape = sh
		seg.name = "StairWall"
		walls.add_child(seg)
	for k in d["holes"]:                    # obstacles inside it: fire pit, log pile, the rack
		var h := CollisionPolygon2D.new()
		h.name = String(k).capitalize().replace(" ", "")
		h.polygon = _pts(d["holes"][k])
		walls.add_child(h)
	world.add_child(walls)

	for p in d["props"]:                     # the props Lofi can walk behind, cut from the same painting
		var node := Node2D.new()
		node.name = String(p["name"]).capitalize().replace(" ", "")
		var tl := Vector2(p["top_left"][0], p["top_left"][1])
		var sort_y: float = p["sort_y"]
		var tex: Texture2D = load(p["texture"])
		node.position = Vector2(tl.x + tex.get_width() / 2.0, sort_y)   # Y-sort point = its front base line
		var spr := Sprite2D.new()
		spr.name = "Sprite"
		spr.texture = tex
		spr.centered = false
		spr.position = tl - node.position
		node.add_child(spr)
		var see := SeeThrough.new()
		see.name = "SeeThrough"
		node.add_child(see)
		world.add_child(node)

	_add_life(d, ground, world)
	if not y.is_empty():
		_add_yard(y, yoff, world)
		var square := Rect2(Vector2.ZERO, size)
		if not bl.is_empty():                       # painted on below: the square's frame reaches down over it
			square.size.y = float(bl["covers"][3])
			_add_yard(bl, Vector2.ZERO, world)      # its trees that stand up near the floor, sorted at their trunks
		var zones: Array[Rect2] = [square, Rect2(yoff, Vector2(y["size"][0], y["size"][1]))]
		# the camera's path from the village to the yard: from the hut front over the bridge and up the snow shelf
		# (the walk corridor with its zigzag taken out, smoothed); see room.gd for how the camera glides along it
		var rails: Array[PackedVector2Array] = [_chaikin(CAMERA_RAIL, 3)]
		var links: Array[Vector2i] = [Vector2i(0, 1)]
		var spans: Array[Vector2] = [CAMERA_SPAN]
		if not st.is_empty():
			_add_yard(st, soff, world)                  # the street's cut-outs, the same way as the yard's
			var rs: Dictionary = st.get("rune_stone", {}) if st.get("rune_stone") != null else {}
			var rnode := world.get_node_or_null(NodePath(String(rs.get("prop", "")).to_pascal_case())) as Node2D
			if rnode:                                    # the teleport waypoint: wakes and lights up, rays draw players in
				rnode.set_script(load("res://scripts/world/rune_stone.gd"))
				rnode.set("mask", load(rs["mask"]))
				rnode.set("bloom_tex", load(rs["bloom"]))
				rnode.set("bloom_pad", float(rs["bloom_pad"]))
			zones.append(Rect2(soff, Vector2(st["size"][0], st["size"][1])))
			var srail := _chaikin(STREET_RAIL, 3)
			var slen := 0.0
			for k in srail.size() - 1:
				slen += srail[k].distance_to(srail[k + 1])
			rails.append(srail)
			links.append(Vector2i(0, 2))
			spans.append(Vector2(STREET_SPAN.x, minf(STREET_SPAN.y, slen)))
			if not rd.is_empty():
				var from := zones.size() - 1              # the street
				for g: Dictionary in rd["grounds"]:
					zones.append(Rect2(g["at"][0], g["at"][1], g["size"][0], g["size"][1]))
				for i in ROAD_RAILS.size():
					var rr := _chaikin(ROAD_RAILS[i], 3)
					var rlen := 0.0
					for k in rr.size() - 1:
						rlen += rr[k].distance_to(rr[k + 1])
					rails.append(rr)
					links.append(Vector2i(from + i, from + i + 1))
					spans.append(Vector2(0, rlen))
				if not op.is_empty():
					var b: Array = op["zones"]["open_land"]
					zones.append(Rect2(b[0], b[1], b[2], b[3]))
					var orail := _chaikin(OPEN_RAIL, 3)
					var olen := 0.0
					for k in orail.size() - 1:
						olen += orail[k].distance_to(orail[k + 1])
					rails.append(orail)
					links.append(Vector2i(zones.size() - 2, zones.size() - 1))
					spans.append(Vector2(0, olen))
		root.set("zones", zones)                    # typed, or the scene drops it
		root.set("link_rails", rails)
		root.set("link_zones", links)
		root.set("link_spans", spans)
		if not st.is_empty():                       # the street's path steers the camera only near the lower snow, so its
			var reaches: Array[Vector2] = [Vector2(200, 480), STREET_REACH]   # reach stays clear of the yard path's
			for i in links.size() - 2:                  # the road's ways steer the camera as far as the floor goes beside them
				reaches.append(ROAD_REACH)
			root.set("link_reaches", reaches)

	var lofi: Node2D = load("res://scenes/player/Lofi.tscn").instantiate()
	lofi.name = "Lofi"
	lofi.position = Vector2(d["spawn"][0], d["spawn"][1])
	world.add_child(lofi)

	for v in VILLAGERS:
		if not FileAccess.file_exists("res://art/characters/villagers/%s.json" % v["who"]):
			continue                              # not rendered yet
		var one: Node2D = load("res://scripts/world/villager.gd").new()
		one.name = v["name"]
		one.position = v["at"]
		for k in v:
			if k == "path":
				one.set("path", PackedVector2Array(v["path"]))
			elif k != "name" and k != "at":
				one.set(k, v[k])
		world.add_child(one)

	if not y.is_empty() and pa.is_empty():       # the gate path out of the yard (while the gate isn't there)
		var gate: Area2D = load("res://scripts/levels/level_exit.gd").new()
		gate.name = "ToGate"
		gate.set("target", "res://scenes/levels/VillageGate.tscn")
		var gs := CollisionPolygon2D.new()
		gs.name = "Shape"
		gs.polygon = _shift(_pts(y["exits"]["to_gate"]), yoff)
		gate.add_child(gs)
		root.add_child(gate)

	if not rd.is_empty() and FileAccess.file_exists(STORY):
		var story := Story.new()                  # wolves in the pass, the fires, the hunter, what happens when he falls
		story.name = "Story"
		story.data_path = STORY
		root.add_child(story)

	var frame := CanvasLayer.new()
	frame.name = "Frame"
	frame.layer = 4
	var vig := ColorRect.new()
	vig.name = "Vignette"
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = load("res://scripts/fx/vignette.gdshader")
	vig.material = vm
	frame.add_child(vig)
	root.add_child(frame)

	var weather := CanvasLayer.new()          # falling snow, under the vignette, over the world
	weather.name = "Weather"
	weather.layer = 3
	var snowfall := ColorRect.new()
	snowfall.name = "Snowfall"
	snowfall.set_anchors_preset(Control.PRESET_FULL_RECT)
	snowfall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load("res://scripts/fx/snowfall.gdshader")
	snowfall.material = sm
	snowfall.set_script(load("res://scripts/fx/snowfall.gd"))
	weather.add_child(snowfall)
	root.add_child(weather)

	var hud := CanvasLayer.new()
	hud.name = "Hud"
	hud.layer = 5
	# no help line on the game screen: the controls are in the menu's Controls tab
	root.add_child(hud)
	return root


## Life on top of the still painting: the river
## drifting with flat foam, the waterfall's mist, the fire's flame, glow, embers and smoke, the doorway's glow, and the
## banner and rack hides moving in the wind. All stepped at 12 drawings a second like hand animation.
func _add_life(d: Dictionary, ground: Node2D, world: Node2D) -> void:
	var fx: Dictionary = d.get("fx", {})
	if fx.is_empty():
		return
	var noise: Texture2D = load("res://art/fx/noise_tile.png")
	var glow: Texture2D = load("res://art/fx/glow_soft.png")
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	# the river: the painting's own water, drifting
	var w: Dictionary = fx["water"]
	var river := Sprite2D.new()
	river.name = "River"
	river.texture = load(w["base"])
	river.centered = false
	river.position = Vector2(w["top_left"][0], w["top_left"][1])
	var wm := ShaderMaterial.new()
	wm.shader = load("res://scripts/fx/water_flow.gdshader")
	wm.set_shader_parameter("mask_tex", load(w["mask"]))
	wm.set_shader_parameter("noise_tex", noise)
	wm.set_shader_parameter("flow", Vector2(w["flow"][0], w["flow"][1]))
	wm.set_shader_parameter("fall_dir", Vector2(w["fall_dir"][0], w["fall_dir"][1]))
	var fu: Array = w["fall_uv"]
	wm.set_shader_parameter("fall_uv", Vector4(fu[0], fu[1], fu[2], fu[3]))
	river.material = wm
	ground.add_child(river)
	# mist off the waterfall step
	var mist := _particles("FallMist", load("res://art/fx/smoke/puff_1.png"), 9, 2.4, Vector2(0.4, -1.0), 50.0,
		Vector2(10, 22), Vector2(4, -5), Vector2(0.22, 0.55), Color(0.92, 0.96, 1.0, 0.28), 26.0)
	mist.position = Vector2(fx["fall_center"][0], fx["fall_center"][1])
	ground.add_child(mist)
	# the fire: warm light on the ground and in the doorway (in the ground layer, under everyone)
	var fire := Vector2(fx["fire"][0], fx["fire"][1])
	var fglow := Sprite2D.new()
	fglow.name = "FireGlow"
	fglow.texture = glow
	fglow.material = add
	fglow.modulate = Color(0.95, 0.62, 0.30, 0.35)
	fglow.position = fire + Vector2(0, 6)
	fglow.scale = Vector2(1.7, 0.85)
	fglow.set_script(load("res://scripts/fx/flicker.gd"))
	ground.add_child(fglow)
	var dglow := Sprite2D.new()
	dglow.name = "DoorGlow"
	dglow.texture = glow
	dglow.material = add
	dglow.modulate = Color(0.95, 0.60, 0.28, 0.28)
	dglow.position = Vector2(fx["door"][0], fx["door"][1])
	dglow.scale = Vector2(0.75, 0.9)
	dglow.set_script(load("res://scripts/fx/flicker.gd"))
	dglow.set("base_alpha", 0.26)
	ground.add_child(dglow)
	# the flame, embers and smoke (Y-sorted with the camp)
	var camp_fire := Node2D.new()
	camp_fire.name = "CampFire"
	camp_fire.position = fire
	var flame := ColorRect.new()
	flame.name = "Flame"
	flame.size = Vector2(54, 74)
	flame.position = Vector2(-27, -70)
	flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new()
	fm.shader = load("res://scripts/fx/flame.gdshader")
	fm.set_shader_parameter("noise_tex", noise)
	flame.material = fm
	camp_fire.add_child(flame)
	var embers := _particles("Embers", glow, 12, 1.4, Vector2(0.15, -1.0), 22.0, Vector2(40, 80), Vector2(10, -14),
		Vector2(0.025, 0.05), Color(1.0, 0.62, 0.25, 0.95), 10.0)
	embers.material = add
	embers.position = Vector2(0, -24)
	camp_fire.add_child(embers)
	var smoke := _particles("Smoke", load("res://art/fx/smoke/puff_2.png"), 6, 4.5, Vector2(0.25, -1.0), 14.0,
		Vector2(18, 30), Vector2(6, -3), Vector2(0.35, 1.1), Color(0.55, 0.58, 0.64, 0.22), 8.0)
	smoke.position = Vector2(0, -60)
	smoke.z_index = 40                       # the smoke drifts up over the hut's roof
	camp_fire.add_child(smoke)
	world.add_child(camp_fire)
	# wind in the cloth: the banner (a separate cut, on top of the hut) and the hides on the rack
	if fx.has("banner"):                     # the banner hangs in front of the hut wall: its own Y-sorted node
		var b: Dictionary = fx["banner"]
		var holder := Node2D.new()
		holder.name = "Banner"
		var btex: Texture2D = load(b["texture"])
		holder.position = Vector2(b["top_left"][0] + btex.get_width() / 2.0, b["sort_y"])
		var ban := Sprite2D.new()
		ban.name = "Sprite"
		ban.texture = btex
		ban.centered = false
		ban.position = Vector2(b["top_left"][0], b["top_left"][1]) - holder.position
		var bm := ShaderMaterial.new()
		bm.shader = load("res://scripts/fx/sway.gdshader")
		bm.set_shader_parameter("noise_tex", noise)
		bm.set_shader_parameter("hang_y", Vector2(0.08, 0.08))
		bm.set_shader_parameter("drop", 0.85)
		bm.set_shader_parameter("amp", 0.022)
		ban.material = bm
		holder.add_child(ban)
		world.add_child(holder)
	var rack := world.get_node_or_null("Rack") as Node2D
	if rack and fx.has("rack_hides"):
		var spr := rack.get_node("Sprite") as Sprite2D
		var tl := rack.position + spr.position
		var sz := Vector2(spr.texture.get_size())
		var rh: Array = fx["rack_hides"]
		var rm := ShaderMaterial.new()
		rm.shader = load("res://scripts/fx/sway.gdshader")
		rm.set_shader_parameter("noise_tex", noise)
		rm.set_shader_parameter("x_range", Vector2((rh[0] - tl.x) / sz.x, (rh[1] - tl.x) / sz.x))
		rm.set_shader_parameter("hang_y", Vector2((rh[2] - tl.y) / sz.y + 0.06, (rh[3] - tl.y) / sz.y + 0.06))
		rm.set_shader_parameter("drop", 0.4)
		rm.set_shader_parameter("amp", 0.012)
		spr.material = rm
	# trees and the lean-to's hide eave in the same wind: trees bend late and slowly from a fixed trunk, the eave flutters
	for sw in fx.get("sway", []):
		var s := Sprite2D.new()
		s.name = String(sw["name"]).capitalize().replace(" ", "")
		s.texture = load(sw["texture"])
		s.centered = false
		var tl2 := Vector2(sw["top_left"][0], sw["top_left"][1])
		var m2 := ShaderMaterial.new()
		m2.shader = load("res://scripts/fx/sway.gdshader")
		m2.set_shader_parameter("noise_tex", noise)
		m2.set_shader_parameter("x_range", Vector2(sw["x_range"][0], sw["x_range"][1]))
		m2.set_shader_parameter("hang_y", Vector2(sw["hang_y"][0], sw["hang_y"][1]))
		m2.set_shader_parameter("drop", sw["drop"])
		m2.set_shader_parameter("amp", sw["amp"])
		m2.set_shader_parameter("grow_up", sw["grow_up"])
		m2.set_shader_parameter("lag", sw["lag"])
		m2.set_shader_parameter("flutter", sw["flutter"])
		s.material = m2
		if sw["layer"] == "world":                 # in front of the landing: Y-sorted so it can hide Lofi there
			var holder := Node2D.new()
			holder.name = s.name
			holder.position = Vector2(tl2.x + s.texture.get_width() / 2.0, sw["sort_y"])
			s.name = "Sprite"
			s.position = tl2 - holder.position
			holder.add_child(s)
			world.add_child(holder)
		else:
			s.position = tl2
			ground.add_child(s)


func _shift(pts: PackedVector2Array, off: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in pts:
		out.append(q + off)
	return out


## The village's walkable outline joined to the yard's: a corridor along the painted route from the bridge's far landing
## up the snow shelf (in the overlap the floor is the painting's, not the 3D's), then the yard's floor from the 3D.
## Returns the outer outline first, then any islands inside it.
## Rounds a path's corners (Chaikin): each pass cuts every corner at a quarter and three quarters.
func _chaikin(pts: Array, passes: int) -> PackedVector2Array:
	var p := PackedVector2Array(pts)
	for n in passes:
		var q := PackedVector2Array([p[0]])
		for i in p.size() - 1:
			q.append(p[i].lerp(p[i + 1], 0.25))
			q.append(p[i].lerp(p[i + 1], 0.75))
		q.append(p[p.size() - 1])
		p = q
	return p


func _merge_walk(village: PackedVector2Array, y: Dictionary, yoff: Vector2) -> Array:
	var acc := village
	var islands: Array = []
	var parts: Array = Geometry2D.offset_polyline(_pts(y["corridor"]), float(y["corridor_half_width"]),
		Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
	parts.append(_shift(_pts(y["walk"]), yoff))
	for part in parts:
		var res: Array = Geometry2D.merge_polygons(acc, part)
		var best := 0
		for i in res.size():
			if absf(_area(res[i])) > absf(_area(res[best])):
				best = i
		acc = res[best]
		for i in res.size():
			if i != best and Geometry2D.is_point_in_polygon(res[i][0], acc):
				islands.append(res[i])
	return [acc] + islands


func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


## The yard's cut-outs (fence, stumps, trees, the banner) in the same Y-sorted world as the village's.
func _add_yard(y: Dictionary, yoff: Vector2, world: Node2D) -> void:
	var noise: Texture2D = load("res://art/fx/noise_tile.png")
	var all: Array = y["props"].duplicate()
	for sw in y["fx"].get("sway", []):
		all.append(sw)
	for p in all:
		var tex: Texture2D = load(p["texture"])
		var tl := Vector2(p["top_left"][0], p["top_left"][1]) + yoff
		var node := Node2D.new()
		node.name = String(p["name"]).to_pascal_case()
		node.position = Vector2(tl.x + tex.get_width() / 2.0, float(p["sort_y"]) + yoff.y)
		var spr := Sprite2D.new()
		spr.name = "Sprite"
		spr.texture = tex
		spr.centered = false
		spr.position = tl - node.position
		var sw: Dictionary = p.get("sway", p if p.has("hang_y") else {})
		if not sw.is_empty():
			var m := ShaderMaterial.new()
			m.shader = load("res://scripts/fx/sway.gdshader")
			m.set_shader_parameter("noise_tex", noise)
			m.set_shader_parameter("x_range", Vector2(sw["x_range"][0], sw["x_range"][1]))
			m.set_shader_parameter("hang_y", Vector2(sw["hang_y"][0], sw["hang_y"][1]))
			m.set_shader_parameter("drop", sw["drop"])
			m.set_shader_parameter("amp", sw["amp"])
			m.set_shader_parameter("grow_up", sw["grow_up"])
			m.set_shader_parameter("lag", sw["lag"])
			m.set_shader_parameter("flutter", sw["flutter"])
			spr.material = m
		node.add_child(spr)
		var see := SeeThrough.new()
		see.name = "SeeThrough"
		node.add_child(see)
		world.add_child(node)
	for b in y.get("breakables", []):
		world.add_child(_yard_breakable(b, yoff))
	if y.get("dummy") != null:
		world.add_child(_yard_dummy(y["dummy"], yoff))


func _frames_of(entry: Dictionary) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	for f in entry["frames"]:
		out.append(load(f))
	return out


## Footprint (solid) and hurt box (layer 64, what Lofi's sword looks for) for a prop at `node`.
func _body_and_hurtbox(node: Node2D, entry: Dictionary, yoff: Vector2) -> void:
	var body := StaticBody2D.new()
	body.name = "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	var foot := CollisionPolygon2D.new()
	foot.name = "Footprint"
	foot.polygon = _shift(_pts(entry["footprint"]), yoff - node.position)
	body.add_child(foot)
	node.add_child(body)
	var hurt := Area2D.new()
	hurt.name = "Hurtbox"
	hurt.collision_layer = 64
	hurt.collision_mask = 0
	var hs := CollisionPolygon2D.new()
	hs.name = "Shape"
	hs.polygon = _shift(_pts(entry["hurtbox"]), yoff - node.position)
	hurt.add_child(hs)
	node.add_child(hurt)


## One of Astra's 3D break assets: frame 0 is the standing prop (no painted version, so the look never switches).
func _yard_breakable(b: Dictionary, yoff: Vector2) -> Node2D:
	var node: Node2D = load("res://scripts/world/breakable.gd").new()
	node.name = "Yard" + String(b["name"]).to_pascal_case()   # the village has its own "Rack"
	var crop: Array = b["crop"]
	var tl := Vector2(crop[0], crop[1]) + yoff
	node.position = Vector2(tl.x + crop[2] / 2.0, float(b["sort_y"]) + yoff.y)
	var texs := _frames_of(b)
	node.set("frames", texs)
	node.set("hp", int(b["hp"]))
	node.set("kind", b["kind"])
	node.set("fps", float(b["fps"]))
	node.set("crack_range", Vector2i(b["ranges"]["crack"][0], b["ranges"]["crack"][1]))
	node.set("break_range", Vector2i(b["ranges"]["break"][0], b["ranges"]["break"][1]))
	var anim := Sprite2D.new()
	anim.name = "Anim"
	anim.centered = false
	anim.texture = texs[0]
	anim.position = tl - node.position
	anim.visible = false
	node.add_child(anim)
	var pivot := Node2D.new()
	pivot.name = "Pivot"
	node.add_child(pivot)
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = texs[0]
	spr.centered = false
	spr.position = tl - node.position
	pivot.add_child(spr)
	var see := SeeThrough.new()
	see.name = "SeeThrough"
	pivot.add_child(see)
	_body_and_hurtbox(node, b, yoff)
	var key: String = {"rack": "equipment", "sheaves": "spare_sheaves", "wadding": "discarded_wadding", "effigy": "discarded_effigy"}.get(b["name"], "")
	if _prop_shades.has(key):                     # its own shade, gone when it breaks
		var ps: Dictionary = _prop_shades[key]
		var shade := CastShadow.new()
		shade.name = "Shade"
		shade.fixed = true
		shade.texture = load(ps["texture"])
		shade.position = Vector2(ps["at"][0], ps["at"][1]) - node.position
		shade.scale = Vector2.ONE * float(ps["scale"])
		node.add_child(shade)
	return node


## The training dummy in the ring (Astra's 3D model): wobbles when hit, topples on the slam, gets back up.
func _yard_dummy(d: Dictionary, yoff: Vector2) -> Node2D:
	var node: Node2D = load("res://scripts/props/training_dummy.gd").new()
	node.name = "TrainingDummy"
	var crop: Array = d["crop"]
	var tl := Vector2(crop[0], crop[1]) + yoff
	node.position = Vector2(tl.x + crop[2] / 2.0, float(d["sort_y"]) + yoff.y)
	var texs := _frames_of(d)
	node.set("frames", texs)
	node.set("fps", float(d["fps"]))
	var ranges := {}
	for k in d["ranges"]:
		ranges[k] = Vector2i(d["ranges"][k][0], d["ranges"][k][1])
	node.set("ranges", ranges)
	var anim := Sprite2D.new()
	anim.name = "Anim"
	anim.centered = false
	anim.texture = texs[0]
	anim.position = tl - node.position
	node.add_child(anim)
	var see := SeeThrough.new()
	see.name = "SeeThrough"
	see.set("sprite_path", NodePath("../Anim"))
	node.add_child(see)
	_body_and_hurtbox(node, d, yoff)
	return node


func _particles(nm: String, tex: Texture2D, amount: int, life: float, dir: Vector2, spread: float, vel: Vector2,
		grav: Vector2, scale_range: Vector2, col: Color, radius: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = nm
	p.texture = tex
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = vel.x
	p.initial_velocity_max = vel.y
	p.gravity = grav
	p.scale_amount_min = scale_range.x
	p.scale_amount_max = scale_range.y
	var curve := Curve.new()                 # grow a little, then fade (the colour ramp fades the alpha)
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(col.r, col.g, col.b, 0.0))
	ramp.set_color(1, Color(col.r, col.g, col.b, 0.0))
	ramp.add_point(0.15, col)
	ramp.add_point(0.6, Color(col.r, col.g, col.b, col.a * 0.7))
	p.color_ramp = ramp
	return p


func _save(root: Node, path: String) -> void:
	_set_owner_recursive(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		push_error("pack failed for %s: %s" % [path, err])
		return
	err = ResourceSaver.save(packed, path)
	print("saved %s (%s)" % [path, "ok" if err == OK else str(err)])
	root.free()


func _set_owner_recursive(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		if child.owner == null:
			child.owner = owner_node
			if child.scene_file_path == "":
				_set_owner_recursive(child, owner_node)
