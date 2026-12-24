extends SceneTree
## Builds scenes/levels/VillageSquare.tscn: the opening village square, from the approved painting
## (art_sources/art_reference/world/village_concept_chatgpt_v4.webp).
## the director 5 Dec.
## Step 1 = terrain only: the painting's snow as a quiet floor, a trodden trail, meltwater puddles, and a raised
## snowbank round the clearing (the room's wall: full cover, inked, with a soft shadow on the floor inside it).
## Assets (boulder, huts, fire, pines, rocks) are added one by one after this.
##   godot --headless --path. --script res://tools/build_village.gd

const PLATE := "res://art/world/village/ground_plate_baked.png"   ## ChatGPT's empty ground (extended, calmed) with each 3D asset's ground band and shadow baked in (tools/art/bake_village_ground.py)
const PLATE_SCALE := 1280.0 / 1672.0   ## the painting is 1672 px for one 1280 px game screen
const W := 2306.0 * PLATE_SCALE        ## room = the plate (about 1.4 x 1.4 screens)
const H := 1298.0 * PLATE_SCALE
const CENTRE := Vector2(W / 2.0, H / 2.0 + 10.0)
const RX := W * 0.43                   ## the clearing's half-size
const RY := H * 0.39
const INK := Color(0.118, 0.133, 0.18)          # the world ink (bold, like the Grok concept)
const LIP := Color(0.90, 0.93, 0.97)
const PLATE_OFFSET := Vector2(314, 166)   ## where the painting sits inside the plate (painting px)
## Assets cut from the painting (tools/art/cut_village_asset.py), added one by one. All in painting px:
## top_left of the cut-out, base = the Y-sort point (middle of its footprint on the ground), foot = footprint radii.
const ASSETS := [
	# built in 3D from its one painted view (art_3d/world/asset3d.py): the painting projected on a 3D form, lit by the
	# scene's sun; its ground band and cast shadow are baked into the plate. crop = where the render sits (plate px).
	{"name": "Boulder", "obj": "res://art/world/village/boulder_obj.png", "crop": Vector2(440, 52), "base": Vector2(705, 478), "foot": Vector2(292, 72)},
]
const TILE_PX := Vector2(283, 191)              # the snow tile (370 x 250 painting px) at the game's scale (0.766)
const SNOW_TEX := "res://art/world/village/snow_tile.png"
const BANK_TEX := "res://art/world/village/bank_tile.png"
const TRAIL_TEX := "res://art/world/village/trail_strip.png"


func _initialize() -> void:
	_save(_build(), "res://scenes/levels/VillageSquare.tscn")
	quit()


func _build() -> Node2D:
	var root := Node2D.new()
	root.name = "VillageSquare"
	root.set_script(load("res://scripts/levels/room.gd"))
	root.set("room_width", W)
	root.set("room_height", H)
	root.set("margin", 0)
	root.set("top_extra", 0)

	var ground := Node2D.new()
	ground.name = "Ground"
	ground.z_index = -10
	root.add_child(ground)

	var bounds := _boundary()
	var plate := Sprite2D.new()
	plate.name = "Plate"
	plate.texture = load(PLATE)
	plate.centered = false
	plate.scale = Vector2(PLATE_SCALE, PLATE_SCALE)
	var pm := ShaderMaterial.new()
	pm.shader = load("res://scripts/fx/snow_plate.gdshader")
	plate.material = pm                     # pressed by the snow simulation below
	ground.add_child(plate)
	var snow: Node2D = load("res://scripts/world/snow_trail.gd").new()
	snow.name = "SnowTrail"
	snow.set("area", Vector2(W, H))
	snow.set("ground_path", NodePath("../Ground/Plate"))
	root.add_child(snow)
	# the clearing's edge: only a faint cold shadow for now; the edge itself will be the assets placed along it
	# (pines, rocks, drifts), the way Hades walls a room with art pieces, not a drawn line
	ground.add_child(_edge_shadow(bounds, 80.0))

	var world := Node2D.new()
	world.name = "World"
	world.y_sort_enabled = true
	root.add_child(world)
	var walls := StaticBody2D.new()
	walls.name = "Bounds"
	walls.collision_layer = 1
	walls.collision_mask = 0
	var shape := CollisionPolygon2D.new()
	shape.name = "CollisionPolygon2D"
	shape.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	shape.polygon = _offset(bounds, -6.0)
	walls.add_child(shape)
	world.add_child(walls)

	# the assets: built by tools/art/village_assets.py (cut from the painting, built in 3D, ground + shadow baked)
	var recs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/village_assets.json"))
	for r in recs:
		var nm: String = r["name"]
		_add_asset({"name": nm.capitalize().replace(" ", ""), "obj": "res://art/world/village/%s_obj.png" % nm,
			"crop": Vector2(r["crop"][0], r["crop"][1]), "base": Vector2(r["base"][0], r["base"][1]),
			"foot": Vector2(r["foot"][0], r["foot"][1])}, ground, world)

	var lofi: Node2D = load("res://scenes/player/Lofi.tscn").instantiate()
	lofi.name = "Lofi"
	lofi.position = CENTRE + Vector2(0, RY * 0.7)
	world.add_child(lofi)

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

	var hud := CanvasLayer.new()
	hud.name = "Hud"
	hud.layer = 5
	var help := Label.new()
	help.name = "Controls"
	help.text = "Move: WASD / stick / hold left mouse    Sprint: hold Shift (L3)    Attack: J / X / right mouse    Flash step: Space / K / A    F2: test room"
	help.position = Vector2(24, 16)
	help.add_theme_color_override("font_color", Color("e9eef5"))
	hud.add_child(help)
	root.add_child(hud)
	return root


## Painting px -> game px (the painting sits inside the plate, which is scaled to the game).
func _g(p: Vector2) -> Vector2:
	return (p + PLATE_OFFSET) * PLATE_SCALE


## One asset: the cut-out as a Y-sorted sprite whose origin is its base, a collision footprint on the ground,
## and a soft contact shadow under it on the snow (in the ground layer, under everything that walks).
func _add_asset(a: Dictionary, ground: Node2D, world: Node2D) -> void:
	var base := _g(a["base"])
	var node := StaticBody2D.new()
	node.name = a["name"]
	node.position = base
	node.collision_layer = 1
	node.collision_mask = 0
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = load(a["obj"])
	spr.centered = false
	spr.scale = Vector2(PLATE_SCALE, PLATE_SCALE)
	spr.position = a["crop"] * PLATE_SCALE - base
	node.add_child(spr)
	var see := SeeThrough.new()                # Lofi shows as a faint outline when he walks behind it
	see.name = "SeeThrough"
	node.add_child(see)
	var r: Vector2 = a["foot"] * PLATE_SCALE
	var foot := PackedVector2Array()
	for i in 24:
		var t := TAU * i / 24.0
		foot.append(Vector2(cos(t) * r.x, sin(t) * r.y))
	var shape := CollisionPolygon2D.new()
	shape.name = "Footprint"
	shape.polygon = foot
	node.add_child(shape)
	world.add_child(node)
	# (its shadow and the ground round it are baked into the plate)


## The clearing's edge: a wobbly oval, wider than tall (the camera looks down at the floor).
func _boundary() -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 64
	for i in n:
		var a := TAU * i / n
		var k := 1.0 + 0.06 * sin(3.0 * a + 1.0) + 0.04 * sin(5.0 * a + 2.3) + 0.025 * sin(9.0 * a + 0.7)
		pts.append(CENTRE + Vector2(cos(a) * RX, sin(a) * RY) * k)
	return pts


## Moves every point of a closed outline away from (d > 0) or toward (d < 0) the room's centre.
func _offset(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		var dir := (p - CENTRE)
		dir = Vector2(dir.x / RX, dir.y / RY).normalized()
		out.append(p + Vector2(dir.x, dir.y * 0.6).normalized() * d)
	return out


func _snow_material(tex: String, brightness: float, shade: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/snow_ground.gdshader")
	m.set_shader_parameter("snow", load(tex))
	m.set_shader_parameter("variation", _noise(0.006, 11))
	m.set_shader_parameter("tile_px", TILE_PX)
	m.set_shader_parameter("brightness", brightness)
	m.set_shader_parameter("shade_amt", shade)
	return m


func _noise(freq: float, seed_value: int) -> NoiseTexture2D:
	var fn := FastNoiseLite.new()
	fn.seed = seed_value
	fn.frequency = freq
	fn.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = fn
	return t


## A soft band of cold shadow on the floor just inside the bank (vertex colours fade it to nothing).
func _edge_shadow(bounds: PackedVector2Array, width: float) -> Polygon2D:
	var inner := _offset(bounds, -width)
	var pts := PackedVector2Array()
	pts.append_array(bounds)
	pts.append_array(inner)
	var n := bounds.size()
	var cols := PackedColorArray()
	for i in n:
		cols.append(Color(0.24, 0.31, 0.48, 0.28))
	for i in n:
		cols.append(Color(0.30, 0.38, 0.56, 0.0))
	var polys := []
	for i in n:
		var j := (i + 1) % n
		polys.append(PackedInt32Array([i, j, n + j, n + i]))
	var p := Polygon2D.new()
	p.name = "BankShadow"
	p.polygon = pts
	p.vertex_colors = cols
	p.polygons = polys
	return p


func _puddle(pname: String, c: Vector2, r: Vector2, seed_value: int) -> Node2D:
	var node := Node2D.new()
	node.name = pname
	var pts := PackedVector2Array()
	var n := 22
	for i in n:
		var a := TAU * i / n
		var k := 1.0 + 0.14 * sin(2.0 * a + seed_value) + 0.08 * sin(5.0 * a + seed_value * 1.7)
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y) * k)
	var wet := Polygon2D.new()
	wet.name = "WetSnow"
	var halo := PackedVector2Array()
	for p in pts:
		halo.append(c + (p - c) * 1.28)
	wet.polygon = halo
	wet.color = Color(0.45, 0.53, 0.68, 0.32)
	node.add_child(wet)
	var water := Polygon2D.new()
	water.name = "Water"
	water.polygon = pts
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/meltwater.gdshader")
	m.set_shader_parameter("noise", _noise(0.02, seed_value + 30))
	water.material = m
	node.add_child(water)
	var lip := Line2D.new()
	lip.name = "Lip"
	lip.points = pts
	lip.closed = true
	lip.width = 4.0
	lip.default_color = LIP
	node.add_child(lip)
	var ink := Line2D.new()
	ink.name = "Ink"
	var inset := PackedVector2Array()
	for p in pts:
		inset.append(c + (p - c) * 0.985)
	ink.points = inset
	ink.closed = true
	ink.width = 2.5
	ink.default_color = INK
	node.add_child(ink)
	return node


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
