extends SceneTree
## Builds scenes/levels/TrainingYard.tscn: Astra's 3D blockout, painted over by ChatGPT, cut by
## tools/art/cut_training_yard.py (data/levels/training_yard.json). Same method as the village: the painting is the room,
## props Lofi can be behind are Y-sorted cut-outs with a SeeThrough each. New here: every outline and
## footprint comes from the 3D (no hand tracing), the rack, the straw and the old dummy break (Breakable), and the
## bridge leads back to the village (LevelExit).
##   godot --headless --path. --script res://tools/build_training_yard.gd

const DATA := "res://data/levels/training_yard.json"
## Where Lofi arrives from the village: on the bridge's upper end, walking up into the yard (painting px x 2)
const FROM_VILLAGE := Vector2(600, 1632)


func _initialize() -> void:
	_save(_build(), "res://scenes/levels/TrainingYard.tscn")
	quit()


func _pts(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in a:
		out.append(Vector2(p[0], p[1]))
	return out


func _build() -> Node2D:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var size := Vector2(d["size"][0], d["size"][1])
	var fx: Dictionary = d.get("fx", {})
	var root := Node2D.new()
	root.name = "TrainingYard"
	root.set_script(load("res://scripts/levels/room.gd"))
	root.set("room_width", size.x)
	root.set("room_height", size.y)
	root.set("margin", 0)
	root.set("top_extra", 0)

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
	pm.set_shader_parameter("snow_mask", load(fx["snow_mask"]))   # prints press into snow, not the bridge's planks
	plate.material = pm
	ground.add_child(plate)
	var snow: Node2D = load("res://scripts/world/snow_trail.gd").new()
	snow.name = "SnowTrail"
	snow.set("area", size)
	snow.set("ground_path", NodePath("../Ground/Plate"))
	snow.set("surface_mask", load(fx["snow_mask"]))
	root.add_child(snow)

	var world := Node2D.new()
	world.name = "World"
	world.y_sort_enabled = true
	root.add_child(world)
	var walls := StaticBody2D.new()
	walls.name = "Walls"
	walls.collision_layer = 1
	walls.collision_mask = 0
	var outline := CollisionPolygon2D.new()
	outline.name = "WalkOutline"
	outline.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	outline.polygon = _pts(d["walk"])
	walls.add_child(outline)
	for k in d["holes"]:                          # stumps, fence posts, tree trunks, the banner pole: from the 3D
		var h := CollisionPolygon2D.new()
		h.name = String(k).to_pascal_case()
		h.polygon = _pts(d["holes"][k])
		walls.add_child(h)
	world.add_child(walls)

	var noise: Texture2D = load("res://art/fx/noise_tile.png")
	for p in d["props"]:
		var node := _prop_node(p["name"], load(p["texture"]), Vector2(p["top_left"][0], p["top_left"][1]), p["sort_y"])
		if p.has("sway"):  # a few firs lean in the wind
			(node.get_node("Sprite") as Sprite2D).material = _sway(p["sway"], noise)
		world.add_child(node)
	for sw in fx.get("sway", []):                 # the banner's cloth
		var node := _prop_node(sw["name"], load(sw["texture"]), Vector2(sw["top_left"][0], sw["top_left"][1]), sw["sort_y"])
		(node.get_node("Sprite") as Sprite2D).material = _sway(sw, noise)
		world.add_child(node)

	for b in d["breakables"]:
		world.add_child(_breakable(b))

	var dummy: Node2D = load("res://scenes/props/StrawDummy.tscn").instantiate()
	dummy.name = "StrawDummy"
	dummy.position = Vector2(d["marks"]["dummy"][0], d["marks"]["dummy"][1])
	world.add_child(dummy)

	_add_water(d, ground, noise)

	var lofi: Node2D = load("res://scenes/player/Lofi.tscn").instantiate()
	lofi.name = "Lofi"
	lofi.position = FROM_VILLAGE
	world.add_child(lofi)

	var arrive := Marker2D.new()                 # arriving from the village, over the bridge
	arrive.name = "FromVillage"
	arrive.position = FROM_VILLAGE
	arrive.set_meta("face", Vector2(1.0, -0.5))
	root.add_child(arrive)
	root.add_child(_exit("ToVillage", d["exits"]["to_village"], "res://scenes/levels/VillageSquare.tscn", "FromYard"))
	root.add_child(_exit("ToGate", d["exits"]["to_gate"], "res://scenes/levels/VillageGate.tscn", "FromYard"))   # not built yet

	_frame_weather_hud(root)
	return root


func _prop_node(nm: String, tex: Texture2D, tl: Vector2, sort_y: float) -> Node2D:
	var node := Node2D.new()
	node.name = nm.to_pascal_case()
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
	return node


func _sway(sw: Dictionary, noise: Texture2D) -> ShaderMaterial:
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
	return m


## A prop that breaks: the cut-out on a pivot at its base (it shakes there), solid on its footprint, hittable.
func _breakable(b: Dictionary) -> Node2D:
	var node: Node2D = load("res://scripts/world/breakable.gd").new()
	node.name = String(b["name"]).to_pascal_case()
	var tex: Texture2D = load(b["texture"])
	var tl := Vector2(b["top_left"][0], b["top_left"][1])
	node.position = Vector2(tl.x + tex.get_width() / 2.0, b["sort_y"])
	node.set("hp", int(b["hp"]))
	node.set("kind", b["kind"])
	if b.has("anim"):                          # the 3D break, rendered from the game camera
		var a: Dictionary = b["anim"]
		var texs: Array[Texture2D] = []
		for f in a["frames"]:
			texs.append(load(f))
		node.set("frames", texs)
		node.set("crack_frames", int(a["crack_frames"]))
		node.set("fps", float(a["fps"]))
		var anim := Sprite2D.new()
		anim.name = "Anim"
		anim.centered = false
		anim.texture = texs[0]
		anim.position = Vector2(a["top_left"][0], a["top_left"][1]) - node.position
		anim.visible = false
		node.add_child(anim)
	var pivot := Node2D.new()
	pivot.name = "Pivot"
	node.add_child(pivot)
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = tex
	spr.centered = false
	spr.position = tl - node.position
	pivot.add_child(spr)
	var see := SeeThrough.new()
	see.name = "SeeThrough"
	pivot.add_child(see)
	var body := StaticBody2D.new()
	body.name = "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	var foot := CollisionPolygon2D.new()
	foot.name = "Footprint"
	foot.polygon = _local(b["footprint"], node.position)
	body.add_child(foot)
	node.add_child(body)
	var hurt := Area2D.new()
	hurt.name = "Hurtbox"
	hurt.collision_layer = 64                  # what Lofi's sword looks for (like the dummy)
	hurt.collision_mask = 0
	var hs := CollisionPolygon2D.new()
	hs.name = "Shape"
	hs.polygon = _local(b["hurtbox"], node.position)
	hurt.add_child(hs)
	node.add_child(hurt)
	return node


func _local(a: Array, origin: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in a:
		out.append(Vector2(p[0], p[1]) - origin)
	return out


func _exit(nm: String, poly: Array, target: String, arrive_at: String) -> Area2D:
	var a: Area2D = load("res://scripts/levels/level_exit.gd").new()
	a.name = nm
	a.set("target", target)
	a.set("arrive_at", arrive_at)
	var cp := CollisionPolygon2D.new()
	cp.name = "Shape"
	cp.polygon = _pts(poly)
	a.add_child(cp)
	return a


## The river: the painting's own water drifting, and mist off the drop at the bottom edge.
func _add_water(d: Dictionary, ground: Node2D, noise: Texture2D) -> void:
	var w: Dictionary = d["fx"]["water"]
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
	var mist := CPUParticles2D.new()
	mist.name = "FallMist"
	mist.texture = load("res://art/fx/smoke/puff_1.png")
	mist.amount = 8
	mist.lifetime = 2.4
	mist.preprocess = 2.4
	mist.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	mist.emission_sphere_radius = 40.0
	mist.direction = Vector2(0.3, -1.0)
	mist.spread = 50.0
	mist.initial_velocity_min = 10.0
	mist.initial_velocity_max = 22.0
	mist.gravity = Vector2(4, -5)
	mist.scale_amount_min = 0.22
	mist.scale_amount_max = 0.55
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.92, 0.96, 1.0, 0.0))
	ramp.set_color(1, Color(0.92, 0.96, 1.0, 0.0))
	ramp.add_point(0.15, Color(0.92, 0.96, 1.0, 0.26))
	mist.color_ramp = ramp
	mist.position = Vector2(d["fx"]["fall_center"][0], d["fx"]["fall_center"][1])
	ground.add_child(mist)


func _frame_weather_hud(root: Node2D) -> void:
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
	var weather := CanvasLayer.new()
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
	var help := Label.new()
	help.name = "Controls"
	help.text = "Move: WASD / left stick / hold left mouse    Aim swings: mouse / right stick    Attack: J / X / right mouse    Flash step: Space / K / A    Sprint: Shift / L3    F2: next level"
	help.add_to_group("keyboard_hint", true)   # hidden on phones (TouchControls)
	help.position = Vector2(24, 16)
	help.add_theme_color_override("font_color", Color("e9eef5"))
	hud.add_child(help)
	root.add_child(hud)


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
