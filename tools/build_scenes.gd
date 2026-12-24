extends SceneTree
## Builds the Milestone 1 scenes from code so they are always valid:
##   scenes/player/Lofi.tscn Lofi: 2 drawn views (SE, NE) from the ChatGPT parts sheets, cut-out rigs
##   scenes/props/StrawDummy.tscn training dummy
##   scenes/levels/TestRoom.tscn isometric test room (Hades-style view)
## Run: tools/build_scenes.ps1
##
## Isometric view: floor tiles are 128 x 64 diamonds, every object's origin is at its feet, the
## World node Y-sorts its children, and collisions use footprints on the floor.
## Lofi's art and joint layout live in art/characters/lofi/ (see tools/art/).

const HILT := Color("4a3b2a")
const SHADOW := Color(0.02, 0.03, 0.08, 0.45)
const ART_DIR := "res://art/characters/lofi/"
const ART_SCALE := 0.5  ## art textures are drawn at 2x their on-screen size
## Lofi from the 3D model (Tripo + Mixamo rig, rendered to sprite sheets in Blender) instead of the
## cut-out rig. Set to false to build the cut-out rig again.
const USE_3D := true


func _initialize() -> void:
	_save(_build_lofi(), "res://scenes/player/Lofi.tscn")
	_save(_build_dummy(), "res://scenes/props/StrawDummy.tscn")
	_save(_build_test_room(), "res://scenes/levels/TestRoom.tscn")
	quit()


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
		if child.scene_file_path.is_empty():
			_set_owner_recursive(child, owner_node)


# --- Shapes -----------------------------------------------------------------------------------

func _rect(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])


func _ellipse(cx: float, cy: float, rx: float, ry: float, steps := 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps:
		var a := TAU * i / steps
		pts.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
	return pts


func _poly(poly_name: String, points: PackedVector2Array, color: Color) -> Polygon2D:
	var p := Polygon2D.new()
	p.name = poly_name
	p.polygon = points
	p.color = color
	return p


func _joint(joint_name: String, pos: Vector2, rot := 0.0) -> Node2D:
	var n := Node2D.new()
	n.name = joint_name
	n.position = pos
	n.rotation = rot
	return n


func _area(area_name: String, layer: int, mask: int, size: Vector2, pos: Vector2) -> Area2D:
	var a := Area2D.new()
	a.name = area_name
	a.collision_layer = layer
	a.collision_mask = mask
	a.position = pos
	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	a.add_child(shape)
	return a


func _arc(r_in: float, r_out: float, a0: float, a1: float, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(a0, a1, float(i) / steps)
		pts.append(Vector2(cos(a), sin(a)) * r_out)
	for i in range(steps, -1, -1):
		var a := lerpf(a0, a1, float(i) / steps)
		pts.append(Vector2(cos(a), sin(a)) * r_in)
	return pts


# --- Lofi -------------------------------------------------------------------------------------

func _build_lofi() -> CharacterBody2D:
	var root := CharacterBody2D.new()
	root.name = "Lofi"
	root.set_script(load("res://scripts/player/lofi.gd"))
	root.set("tuning", load("res://data/tuning/player_tuning.tres"))
	root.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	root.collision_layer = 2     # player_body
	root.collision_mask = 1      # world

	var col := CollisionShape2D.new()  # footprint: a flat capsule at the feet
	col.name = "CollisionShape2D"
	var capsule := CapsuleShape2D.new()
	capsule.radius = 8.0     # 30 x 16 game px: his feet (8 Dec: the old 44 px could not pass between the hut and the rack)
	capsule.height = 30.0
	col.shape = capsule
	col.rotation = PI / 2.0
	col.position = Vector2(0, -4)
	root.add_child(col)

	root.add_child(_poly("Shadow", _ellipse(0, 0, 32, 13), SHADOW))
	var rig := Node2D.new()
	rig.name = "Rig"
	# 3D: one view per rendered facing listed in lofi3d.json (nine, every 22.5 degrees on screen from E
	# to S to N, and the eight between them for standing, running and sprinting). Cut-out: two drawn views (SE, NE). lofi.gd mirrors the rest.
	if USE_3D:
		for v in SpriteView.info()["views"]:
			if SpriteView.info()["views"][v].has("only"):
				continue                                 # the in-between directions join him when their sheets are in (lofi.gd)
			var view := SpriteView.make(v)
			view.visible = v == "e"
			rig.add_child(view)
	else:
		rig.add_child(_build_art_view("se", "SE", "A"))
		var back := _build_art_view("ne", "NE", "B")
		back.visible = false
		rig.add_child(back)
	root.add_child(rig)

	var hurtbox := _area("Hurtbox", 32, 0, Vector2(44, 40), Vector2(0, -20))  # player_hurtbox
	hurtbox.monitoring = false
	root.add_child(hurtbox)

	# Aim: holds the hitbox, moved by code onto the floor in the facing direction.
	# (The swing is drawn by the blade smear in cutout_view.gd, not by a shape on the floor.)
	var aim := _joint("Aim", Vector2(0, -20))
	var hitbox := _area("Hitbox", 8, 64, Vector2(96, 60), Vector2(60, 0))  # player_attack -> enemy_hurtbox
	hitbox.monitorable = false
	(hitbox.get_node("CollisionShape2D") as CollisionShape2D).disabled = true
	aim.add_child(hitbox)
	root.add_child(aim)

	var cam := Camera2D.new()
	cam.name = "Camera2D"
	cam.position = Vector2(0, -60)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.0
	root.add_child(cam)
	return root


## Steps <sprite>:frame through count frames from start, evenly over seconds; footstep calls at the contacts.
## With two sheets (two_sheets), the animation also shows its own sprite and hides the other one.
func _frame_anim(start: int, count: int, seconds: float, loop: bool, contacts: Array, sprite := "Body", two_sheets := false) -> Animation:
	var anim := Animation.new()
	anim.length = seconds
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var t := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t, sprite + ":frame")
	anim.value_track_set_update_mode(t, Animation.UPDATE_DISCRETE)
	for i in count:
		anim.track_insert_key(t, seconds * i / count, start + i)
	if two_sheets:
		for s in ["Body", "BodyAtk"]:
			var v := anim.add_track(Animation.TYPE_VALUE)
			anim.track_set_path(v, s + ":visible")
			anim.value_track_set_update_mode(v, Animation.UPDATE_DISCRETE)
			anim.track_insert_key(v, 0.0, s == sprite)
	if not contacts.is_empty():
		var m := anim.add_track(Animation.TYPE_METHOD)
		anim.track_set_path(m, ".")
		for c in contacts:
			anim.track_insert_key(m, seconds * float(c[0]) / count, {"method": "footstep", "args": [str(c[1])]})
	return anim


## One drawn view of Lofi, built from art/characters/lofi/rig.json and <view>/parts.json. view_key: "se" (front three-quarter, facing down-right) or "ne"
## (back three-quarter, facing up-right). sword_arm: "A" or "B", the arm holding the sword (the near arm in each view).
func _build_art_view(view_key: String, node_name: String, sword_arm: String) -> Node2D:
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART_DIR + "rig.json"))[view_key]
	var parts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART_DIR + view_key + "/parts.json"))
	var view := Node2D.new()
	view.name = node_name
	view.set_script(load("res://scripts/player/cutout_view.gd"))
	view.scale = Vector2(ART_SCALE, ART_SCALE)

	# Joints: build the tree, remembering each joint's path and rest pose.
	var joints_root := Node2D.new()
	joints_root.name = "Joints"
	view.add_child(joints_root)
	var jdefs: Dictionary = rig["joints"]
	var nodes := {}
	var paths := {}
	var rest := {}
	var pending: Array = jdefs.keys()
	while not pending.is_empty():
		for jname in pending.duplicate():
			var d: Array = jdefs[jname]
			var parent_name: String = d[0]
			if parent_name != "" and not nodes.has(parent_name):
				continue
			var pos := Vector2.ZERO
			if d[1] == null:
				var c: Array = parts[d[4]]["child"]
				pos = Vector2(c[0], c[1])
			else:
				pos = Vector2(d[1], d[2])
			var j := _joint(jname, pos, float(d[3]))
			if parent_name == "":
				joints_root.add_child(j)
				paths[jname] = jname
			else:
				(nodes[parent_name] as Node2D).add_child(j)
				paths[jname] = paths[parent_name] + "/" + jname
			nodes[jname] = j
			rest[jname] = [pos, float(d[3])]
			pending.erase(jname)

	# Sprites: flat, in draw order; the CutoutView script makes each follow its joint.
	var sprites := Node2D.new()
	sprites.name = "Sprites"
	view.add_child(sprites)
	var links := {}
	var scales := {}
	for entry in rig["sprites"]:
		var part: String = entry[0]
		var s := Sprite2D.new()
		s.name = part
		s.texture = load(ART_DIR + view_key + "/" + part + ".png")
		s.centered = false
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # drawn at half size: mipmaps keep it smooth
		var pv: Array = parts[part]["pivot"]
		s.offset = -Vector2(pv[0], pv[1])
		if part.begins_with("head_") or part == "greatsword_hand":
			s.visible = false  # blink and expression heads (CutoutView picks the face); sword shows once drawn
		sprites.add_child(s)
		links[part] = paths[entry[1]]
		if entry.size() > 2:
			scales[part] = Vector2(entry[2][0], entry[2][1])
	view.set("links", links)
	view.set("part_scales", scales)

	# Drawn frames (ChatGPT strips packed by tools/art/pack_frames.py): shown instead of the rig
	# for the moves that have them. The run is drawn; idle stays on the rig.
	var frames_node := Node2D.new()
	frames_node.name = "Frames"
	frames_node.visible = false
	view.add_child(frames_node)
	var frame_moves := {}
	for move in FRAME_MOVES:
		if not parts.has(move):
			continue
		var fp: Dictionary = parts[move]
		var fs := Sprite2D.new()
		fs.name = move
		fs.texture = load(ART_DIR + view_key + "/" + move + ".png")
		fs.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		fs.centered = false
		fs.hframes = int(fp["frames"])
		fs.offset = -Vector2(fp["anchor"][0], fp["anchor"][1])
		fs.visible = false
		frames_node.add_child(fs)
		frame_moves[move] = int(fp["frames"])

	var anim := AnimationPlayer.new()
	anim.name = "Anim"
	anim.add_animation_library("", _art_animations(paths, rest, sword_arm, sprites.has_node("head_blink"), frame_moves))
	view.add_child(anim)
	return view


## idle (with a blink), run, attack and flash_step for one art view. Every animation keys every
## joint's rotation and the pelvis position, so switching never leaves a limb stuck.
## Screen sign rules: a limb hanging down swings forward (towards +x, where Lofi faces) with a
## negative rotation; the torso leans forward with a positive one.
func _art_animations(paths: Dictionary, rest: Dictionary, sword: String, has_blink: bool, fm := {}) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var other := "B" if sword == "A" else "A"
	var SW := "Shoulder" + sword
	var SO := "Shoulder" + other
	var EW := "Elbow" + sword
	var EO := "Elbow" + other
	var p0: Vector2 = rest["Pelvis"][0]
	var r := func(j: String) -> float: return rest[j][1]

	var idle := {
		"Torso": [[0, 1.2, 2.4], [0.0, 0.02, 0.0]],
		SW: [[0, 1.2, 2.4], [r.call(SW), r.call(SW) + 0.04, r.call(SW)]],
		SO: [[0, 1.2, 2.4], [r.call(SO), r.call(SO) - 0.04, r.call(SO)]],
		"CapeRoot": [[0, 1.2, 2.4], [0.02, 0.06, 0.02]],
	}
	var idle_pelvis := [[0, 1.2, 2.4], [p0, p0 + Vector2(0, 2), p0]]
	var blink := [] if not has_blink else [["Sprites/head_blink:visible", [0.0, 1.9, 2.02], [false, true, false]]]
	_art_anim(lib, "idle", 2.4, true, paths, rest, idle, idle_pelvis, blink, {}, fm, "")

	# Run: keys come from art/characters/lofi/run_cycle.json (tuned with tools/art/preview_cycle.py),
	# added on top of each joint's rest rotation. Each track closes the loop on its first key.
	# Keys ending in "Sword" go to this view's sword arm and replace its normal swing.
	var cyc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART_DIR + "run_cycle.json"))
	var run_len: float = cyc["length"]
	var run := {}
	for pass_sword in [false, true]:
		for key in cyc:
			if key in ["_doc", "length", "Pelvis"] or str(key).ends_with("Sword") != pass_sword:
				continue
			var jname: String = str(key).replace("Sword", sword) if pass_sword else str(key)
			if not rest.has(jname):
				continue
			var times: Array = cyc[key][0].duplicate()
			var vals: Array = []
			for v in cyc[key][1]:
				vals.append(r.call(jname) + float(v))
			times.append(run_len)
			vals.append(vals[0])
			run[jname] = [times, vals]
	var pel_t: Array = cyc["Pelvis"][0].duplicate()
	var pel_v: Array = []
	for v in cyc["Pelvis"][1]:
		pel_v.append(p0 + Vector2(0, float(v)))
	pel_t.append(run_len)
	pel_v.append(pel_v[0])
	var run_props := {}
	for key in cyc:
		if not str(key).contains("@"):
			continue
		var times: Array = cyc[key][0].duplicate()
		var vals: Array = []
		for v in cyc[key][1]:
			vals.append(Vector2(float(v[0]), float(v[1])))
		times.append(run_len)
		vals.append(vals[0])
		run_props[key] = [times, vals]
	_art_anim(lib, "run", run_len, true, paths, rest, run, [pel_t, pel_v], [], run_props, fm, "run_frames")

	# Footsteps: the view's footstep() kicks up dust on each foot contact (leg A at 0, leg B half a cycle later).
	var run_anim := lib.get_animation("run")
	var steps := run_anim.add_track(Animation.TYPE_METHOD)
	run_anim.track_set_path(steps, ".")
	run_anim.track_insert_key(steps, 0.02, {"method": "footstep", "args": ["A"]})
	run_anim.track_insert_key(steps, run_len * 0.5 + 0.02, {"method": "footstep", "args": ["B"]})

	# Attack: an overhead chop with fighting-game timing: slow in, very fast strike, slow out.
	#   0.00 rest -> 0.07 wind-up (arm up and back, elbow cocked, blade behind the head)
	#   -> 0.10 hold (a tiny creep further back: the anticipation)
	#   -> 0.13 strike (most of the arc in two frames; the wrist leads, the blade lags; smear on)
	#   -> 0.20 follow-through (blade out in front and down, body leaning in) -> 0.32 back to rest.
	# The shoulder passes over the top (angles above PI), so rotation tracks use shortest-angle
	# interpolation (see _art_anim) and the last key returns exactly to the rest angle.
	var HW := "Hand" + sword
	var ta := [0, 0.07, 0.10, 0.13, 0.20, 0.32]
	var attack := {
		"Torso": [ta, [0.0, -0.15, -0.18, 0.25, 0.3, 0.05]],
		"Head": [ta, [0.0, 0.08, 0.1, -0.05, -0.1, 0.0]],
		SW: [ta, [r.call(SW), 2.75, 2.9, 5.0, 5.6, r.call(SW)]],
		EW: [ta, [r.call(EW), -0.7, -0.75, -0.2, -0.05, r.call(EW)]],
		HW: [ta, [r.call(HW), 0.7, 0.8, -0.3, -0.4, r.call(HW)]],
		SO: [ta, [r.call(SO), r.call(SO) - 0.6, r.call(SO) - 0.65, r.call(SO) + 0.3, r.call(SO) + 0.5, r.call(SO)]],
		EO: [ta, [r.call(EO), r.call(EO) - 0.5, r.call(EO) - 0.5, r.call(EO) - 0.3, r.call(EO) - 0.2, r.call(EO)]],
		"HipA": [ta, [r.call("HipA"), r.call("HipA") + 0.1, r.call("HipA") + 0.1, -0.4, -0.5, r.call("HipA")]],
		"KneeA": [ta, [r.call("KneeA"), 0.1, 0.1, 0.3, 0.35, r.call("KneeA")]],
		"HipB": [ta, [r.call("HipB"), r.call("HipB"), r.call("HipB"), 0.3, 0.4, r.call("HipB")]],
		"KneeB": [ta, [r.call("KneeB"), 0.1, 0.12, 0.35, 0.45, r.call("KneeB")]],
		"CapeRoot": [ta, [0.02, -0.05, -0.06, 0.12, 0.2, 0.05]],
		"FlapA": [ta, [r.call("FlapA"), r.call("FlapA"), r.call("FlapA"), r.call("FlapA") + 0.15, r.call("FlapA") + 0.2, r.call("FlapA")]],
		"FlapB": [ta, [r.call("FlapB"), r.call("FlapB"), r.call("FlapB"), r.call("FlapB") + 0.15, r.call("FlapB") + 0.2, r.call("FlapB")]],
	}
	_art_anim(lib, "attack", 0.32, false, paths, rest, attack, [ta, [p0, p0 + Vector2(0, -2), p0 + Vector2(0, -3), p0 + Vector2(0, 5), p0 + Vector2(0, 7), p0]], [], {}, fm, "")

	var flash := {
		"Torso": [[0, 0.14], [0.35, 0.35]],
		SW: [[0, 0.14], [1.0, 1.0]],
		SO: [[0, 0.14], [1.1, 1.1]],
		EO: [[0, 0.14], [-0.2, -0.2]],
		"HipA": [[0, 0.14], [-0.4, -0.4]],
		"KneeA": [[0, 0.14], [0.3, 0.3]],
		"HipB": [[0, 0.14], [0.7, 0.7]],
		"KneeB": [[0, 0.14], [0.6, 0.6]],
		"CapeRoot": [[0, 0.14], [0.2, 0.2]],  # the cloth physics flares it at dash speed
		"FlapA": [[0, 0.14], [0.15, 0.15]],
		"FlapB": [[0, 0.14], [0.15, 0.15]],
	}
	_art_anim(lib, "flash_step", 0.14, false, paths, rest, flash, [[0, 0.14], [p0 + Vector2(0, 6), p0 + Vector2(0, 6)]], [], {}, fm, "")
	return lib


## Moves that can be drawn frames instead of the rig (packed into <view>/<move>.png).
const FRAME_MOVES := ["run_frames"]


## A visibility switch held for the whole animation. Continuous update re-applies it every frame,
## so it also holds after a blend from another animation (a discrete key at 0 would be skipped).
func _switch_track(a: Animation, path: String, value: bool) -> void:
	var t := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t, path)
	a.value_track_set_update_mode(t, Animation.UPDATE_CONTINUOUS)
	a.track_insert_key(t, 0.0, value)


## Joint scale/position keys used by some animations (squash and stretch, the run's shoulder/hip
## twist, a steadier head). Every animation keys all of them, at rest unless it overrides them.
const PROP_KEYS := ["Pelvis@scale", "Torso@scale", "ShoulderA@offset", "ShoulderB@offset",
	"HipA@offset", "HipB@offset", "Head@offset"]


func _art_anim(lib: AnimationLibrary, anim_name: String, length: float, loop: bool, paths: Dictionary,
		rest: Dictionary, overrides: Dictionary, pelvis_keys: Array, extra_tracks := [], props := {},
		frame_moves := {}, play_frames := "") -> void:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for jname in paths:
		if jname == "Pelvis":
			continue
		var i := a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(i, "Joints/" + paths[jname] + ":rotation")
		a.track_set_interpolation_type(i, Animation.INTERPOLATION_LINEAR_ANGLE)  # shortest way round
		if overrides.has(jname):
			var keys: Array = overrides[jname]
			for k in keys[0].size():
				a.track_insert_key(i, keys[0][k], keys[1][k])
		else:
			a.track_insert_key(i, 0.0, rest[jname][1])
	var p := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(p, "Joints/Pelvis:position")
	for k in pelvis_keys[0].size():
		a.track_insert_key(p, pelvis_keys[0][k], pelvis_keys[1][k])
	for key in PROP_KEYS:
		var jname: String = key.split("@")[0]
		var is_scale: bool = key.ends_with("@scale")
		if not paths.has(jname):
			continue
		var t := a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(t, "Joints/" + paths[jname] + (":scale" if is_scale else ":position"))
		var base: Vector2 = Vector2.ONE if is_scale else rest[jname][0]
		if props.has(key):
			var keys: Array = props[key]
			for k in keys[0].size():
				a.track_insert_key(t, keys[0][k], (keys[1][k] as Vector2) if is_scale else base + (keys[1][k] as Vector2))
		else:
			a.track_insert_key(t, 0.0, base)
	# Drawn frames: every animation says whether the rig or a drawn move is showing.
	if not frame_moves.is_empty():
		var drawn := frame_moves.has(play_frames)
		_switch_track(a, "Sprites:visible", not drawn)
		_switch_track(a, "Frames:visible", drawn)
		for move in frame_moves:
			_switch_track(a, "Frames/" + move + ":visible", move == play_frames)
		if drawn:
			var ft := a.add_track(Animation.TYPE_VALUE)
			a.track_set_path(ft, "Frames/" + play_frames + ":frame")
			a.value_track_set_update_mode(ft, Animation.UPDATE_DISCRETE)
			var count: int = frame_moves[play_frames]
			for k in count:
				a.track_insert_key(ft, length * k / count, k)
	for t in extra_tracks:
		var e := a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(e, t[0])
		a.value_track_set_update_mode(e, Animation.UPDATE_DISCRETE)
		for k in t[1].size():
			a.track_insert_key(e, t[1][k], t[2][k])
	lib.add_animation(anim_name, a)


# --- Straw dummy ---------------------------------------------------------------------------------

func _build_dummy() -> Node2D:
	var root := Node2D.new()
	root.name = "StrawDummy"
	root.set_script(load("res://scripts/props/straw_dummy.gd"))
	root.add_child(_poly("Shadow", _ellipse(0, 0, 28, 11), SHADOW))
	var body := _joint("Body", Vector2.ZERO)
	body.add_child(_poly("Post", _rect(-4, -40, 8, 40), HILT))
	body.add_child(_poly("Straw", _rect(-20, -112, 40, 74), Color("d9b44a")))
	body.add_child(_poly("Arms", _rect(-38, -100, 76, 10), Color("c49c36")))
	body.add_child(_poly("Head", _ellipse(0, -128, 16, 16, 8), Color("e3c25f")))
	root.add_child(body)

	var hurtbox := _area("Hurtbox", 64, 0, Vector2(64, 44), Vector2(0, -20))  # enemy_hurtbox
	hurtbox.monitoring = false
	root.add_child(hurtbox)

	var solid := StaticBody2D.new()  # blocks movement at its footprint only
	solid.name = "Solid"
	solid.collision_layer = 1
	solid.collision_mask = 0
	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(30, 14)
	shape.shape = rect
	shape.position = Vector2(0, -4)
	solid.add_child(shape)
	root.add_child(solid)

	var label := Label.new()
	label.name = "Counter"
	label.text = "Hits: 0"
	label.position = Vector2(-40, -186)
	label.size = Vector2(80, 24)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color("e9eef5"))
	root.add_child(label)
	return root


# --- Isometric test room -----------------------------------------------------------------------

const TILE_W := 128.0
const TILE_H := 64.0
const N := 14                     # room is N x N tiles
const WALL_H := 200.0
const STONE_A := Color("3a4760")
const STONE_B := Color("34405a")
const SNOW_TILE := Color("8fa0b8")
const ICE_TILE := Color("5f86ad")
const WALL_LEFT := Color("232c40")   # NW wall face (in shade)
const WALL_RIGHT := Color("2e3a54")  # NE wall face (lit)
const WALL_TOP := Color("566480")
const DROP := Color("151b28")
const ROCK := Color("6f7d93")
const ROCK_DARK := Color("56637a")


func _iso(gx: float, gy: float) -> Vector2:
	return Vector2((gx - gy) * TILE_W / 2.0, (gx + gy) * TILE_H / 2.0)


func _build_test_room() -> Node2D:
	var root := Node2D.new()
	root.name = "TestRoom"
	root.set_script(load("res://scripts/levels/room.gd"))
	root.set("room_width", 0)  # no camera limits in this small room

	var ground := Node2D.new()
	ground.name = "Ground"
	ground.z_index = -10
	root.add_child(ground)

	# Back walls first (they are behind the floor's top edges), then the floor, then the front drop.
	var top := _iso(0, 0)
	var left := _iso(0, N)
	var right := _iso(N, 0)
	var bottom := _iso(N, N)
	var up := Vector2(0, -WALL_H)
	ground.add_child(_poly("WallNW", PackedVector2Array([left, top, top + up, left + up]), WALL_LEFT))
	ground.add_child(_poly("WallNE", PackedVector2Array([top, right, right + up, top + up]), WALL_RIGHT))
	ground.add_child(_poly("WallTopNW", PackedVector2Array([left + up, top + up, top + up + Vector2(0, -14), left + up + Vector2(0, -14)]), WALL_TOP))
	ground.add_child(_poly("WallTopNE", PackedVector2Array([top + up, right + up, right + up + Vector2(0, -14), top + up + Vector2(0, -14)]), WALL_TOP))
	for i in range(1, N, 3):  # stone courses on the walls
		var a := _iso(0, i)
		ground.add_child(_poly("SeamNW%d" % i, PackedVector2Array([a + up, a + up + Vector2(4, 2), a + Vector2(4, 2), a]), STONE_B))
		var b := _iso(i, 0)
		ground.add_child(_poly("SeamNE%d" % i, PackedVector2Array([b + up, b + up + Vector2(-4, 2), b + Vector2(-4, 2), b]), WALL_LEFT))

	var floor := Node2D.new()
	floor.name = "Floor"
	ground.add_child(floor)
	for gx in N:
		for gy in N:
			var color := STONE_A if (gx + gy) % 2 == 0 else STONE_B
			if (gx * 7 + gy * 3) % 11 == 0 or (gx > 9 and gy < 3):
				color = SNOW_TILE
			if gx >= 8 and gx <= 11 and gy >= 9 and gy <= 12:
				color = ICE_TILE
			var tile := PackedVector2Array([_iso(gx, gy), _iso(gx + 1, gy), _iso(gx + 1, gy + 1), _iso(gx, gy + 1)])
			var p := _poly("T%d_%d" % [gx, gy], tile, color)
			floor.add_child(p)
	# A carved circle in the middle of the room, like an arena floor.
	var mid := _iso(N / 2.0, N / 2.0)
	ground.add_child(_poly("Ring", _ellipse(mid.x, mid.y, 190, 95, 32), Color(0.32, 0.4, 0.56, 0.55)))
	ground.add_child(_poly("RingInner", _ellipse(mid.x, mid.y, 150, 75, 32), STONE_A))
	ground.add_child(_poly("DropSW", PackedVector2Array([left, bottom, bottom + Vector2(0, 70), left + Vector2(0, 70)]), DROP))
	ground.add_child(_poly("DropSE", PackedVector2Array([bottom, right, right + Vector2(0, 70), bottom + Vector2(0, 70)]), Color("1b2233")))

	var world := Node2D.new()
	world.name = "World"
	world.y_sort_enabled = true
	root.add_child(world)

	# Room edges: a solid strip just outside each edge of the diamond.
	var centre := _iso(N / 2.0, N / 2.0)
	for e in [["EdgeNW", left, top], ["EdgeNE", top, right], ["EdgeSE", right, bottom], ["EdgeSW", bottom, left]]:
		world.add_child(_edge(e[0], e[1], e[2], centre))

	for t in [Vector2(3, 3), Vector2(10.5, 2.5), Vector2(2.5, 10)]:
		world.add_child(_pillar("Pillar%d_%d" % [t.x, t.y], _iso(t.x, t.y)))
	for t in [Vector2(8, 4), Vector2(5, 9.5), Vector2(12, 7)]:
		world.add_child(_rock("Rock%d_%d" % [t.x, t.y], _iso(t.x, t.y)))
	world.add_child(_drift("Drift", _iso(4, 5.5)))

	var dummy: Node2D = load("res://scenes/props/StrawDummy.tscn").instantiate()
	dummy.position = _iso(8.5, 7.5)
	world.add_child(dummy)

	# talk test: walk up to the dummy and press E (the real speakers come with the village)
	var talk: Node2D = load("res://scripts/levels/talk_spot.gd").new()
	talk.name = "TalkSpot"
	talk.set("dialogue", "res://data/dialogue/test_dummy.json")
	talk.position = dummy.position
	world.add_child(talk)

	var lofi: Node2D = load("res://scenes/player/Lofi.tscn").instantiate()
	lofi.name = "Lofi"
	lofi.position = _iso(5.5, 7.0)
	world.add_child(lofi)

	var hud := CanvasLayer.new()
	hud.name = "Hud"
	# no help line on the game screen: the controls are in the menu's Controls tab
	root.add_child(hud)
	return root


func _edge(edge_name: String, a: Vector2, b: Vector2, centre: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = edge_name
	body.collision_layer = 1
	body.collision_mask = 0
	var dir := (b - a).normalized()
	var normal := Vector2(-dir.y, dir.x)
	if normal.dot((a + b) / 2.0 - centre) < 0.0:
		normal = -normal
	var shape := CollisionPolygon2D.new()
	shape.name = "CollisionPolygon2D"
	var ext := dir * 80.0
	shape.polygon = PackedVector2Array([a - ext, b + ext, b + ext + normal * 80.0, a - ext + normal * 80.0])
	body.add_child(shape)
	return body


func _footprint_body(body_name: String, feet: Vector2, radius: float, length: float) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = body_name
	body.position = feet
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var capsule := CapsuleShape2D.new()
	capsule.radius = radius
	capsule.height = length
	shape.shape = capsule
	shape.rotation = PI / 2.0
	shape.position = Vector2(0, -4)
	body.add_child(shape)
	return body


func _pillar(pillar_name: String, feet: Vector2) -> StaticBody2D:
	var body := _footprint_body(pillar_name, feet, 22.0, 80.0)
	body.add_child(_poly("Shadow", _ellipse(0, 0, 48, 20), SHADOW))
	body.add_child(_poly("Shaft", _rect(-30, -190, 60, 190), Color("4a5875")))
	body.add_child(_poly("ShaftShade", _rect(8, -190, 22, 190), Color("3a4660")))
	body.add_child(_poly("Base", _ellipse(0, -4, 38, 16, 16), Color("56647f")))
	body.add_child(_poly("Cap", _ellipse(0, -190, 36, 15, 16), Color("6a7894")))
	return body


func _rock(rock_name: String, feet: Vector2) -> StaticBody2D:
	var body := _footprint_body(rock_name, feet, 20.0, 100.0)
	body.add_child(_poly("Shadow", _ellipse(0, 0, 66, 22), SHADOW))
	body.add_child(_poly("Body", PackedVector2Array([
		Vector2(-58, 0), Vector2(-50, -50), Vector2(-18, -88), Vector2(24, -80), Vector2(54, -38), Vector2(58, 0)]), ROCK))
	body.add_child(_poly("Side", PackedVector2Array([
		Vector2(14, 0), Vector2(24, -80), Vector2(54, -38), Vector2(58, 0)]), ROCK_DARK))
	body.add_child(_poly("Snowcap", PackedVector2Array([
		Vector2(-46, -54), Vector2(-18, -88), Vector2(24, -80), Vector2(10, -68), Vector2(-20, -70)]), Color("cfd9e6")))
	return body


func _drift(drift_name: String, feet: Vector2) -> StaticBody2D:
	var body := _footprint_body(drift_name, feet, 16.0, 140.0)
	body.add_child(_poly("Mound", _ellipse(0, -14, 86, 34, 16), Color("dfe7f0")))
	body.add_child(_poly("Lip", _ellipse(0, -4, 84, 16, 16), Color("b8c6d6")))
	return body
