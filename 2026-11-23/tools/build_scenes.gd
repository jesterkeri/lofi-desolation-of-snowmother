extends SceneTree
## Builds the Milestone 1 scenes from code so they are always valid:
##   scenes/player/Lofi.tscn placeholder Lofi: 5 drawn views (S, SE, E, NE, N), each a cut-out rig
##   scenes/props/StrawDummy.tscn training dummy
##   scenes/levels/TestRoom.tscn isometric test room (Hades-style view)
## Run: tools/build_scenes.ps1
##
## Isometric view: floor tiles are 128 x 64 diamonds, every object's origin is at its feet, the
## World node Y-sorts its children, and collisions use footprints on the floor.
## Later, the director's art replaces each view's coloured shapes one for one; joints and animations stay.

const FUR := Color("e9eef5")
const FUR_SHADE := Color("c3cedc")
const FUR_BACK := Color("d6dee9")
const FACE := Color("9fb4cc")
const EYE := Color("1b2130")
const CAPE := Color("2e6fd8")
const CAPE_DARK := Color("2459b0")
const BLADE := Color("3ddc84")
const HILT := Color("4a3b2a")
const SHADOW := Color(0.02, 0.03, 0.08, 0.45)
const PELVIS_REST := Vector2(0, -52)
const JOINTS := ["Pelvis/Torso", "Pelvis/Torso/Head", "Pelvis/Torso/Cape", "Pelvis/Torso/ArmBack",
	"Pelvis/Torso/ArmBack/ForearmBack", "Pelvis/Torso/ArmFront", "Pelvis/Torso/ArmFront/ForearmFront",
	"Pelvis/LegBack", "Pelvis/LegBack/ShinBack", "Pelvis/LegFront", "Pelvis/LegFront/ShinFront"]

## Per-view layout. frontal = seen from the front or back (legs side by side, limbs move up/down).
## arm_x / leg_x = [back, front] x positions. face: "front", "three_quarter", "side" or "none".
## cape: "behind" (drawn first) or "over" (drawn on top, we see Lofi's back).
const VIEWS := {
	"S":  {"frontal": true,  "amp": 1.0, "arm_x": [-30.0, 30.0], "leg_x": [-11.0, 11.0], "chest": 52.0, "face": "front", "cape": "behind"},
	"SE": {"frontal": false, "amp": 0.8, "arm_x": [-22.0, 24.0], "leg_x": [-6.0, 9.0], "chest": 48.0, "face": "three_quarter", "cape": "behind"},
	"E":  {"frontal": false, "amp": 1.0, "arm_x": [-12.0, 13.0], "leg_x": [-7.0, 7.0], "chest": 44.0, "face": "side", "cape": "behind"},
	"NE": {"frontal": false, "amp": 0.8, "arm_x": [22.0, -20.0], "leg_x": [9.0, -6.0], "chest": 48.0, "face": "none", "cape": "over"},
	"N":  {"frontal": true,  "amp": 1.0, "arm_x": [30.0, -30.0], "leg_x": [11.0, -11.0], "chest": 52.0, "face": "none", "cape": "over"},
}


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
	capsule.radius = 12.0
	capsule.height = 44.0
	col.shape = capsule
	col.rotation = PI / 2.0
	col.position = Vector2(0, -4)
	root.add_child(col)

	root.add_child(_poly("Shadow", _ellipse(0, 0, 32, 13), SHADOW))
	var rig := Node2D.new()
	rig.name = "Rig"
	for view_name in ["S", "SE", "E", "NE", "N"]:
		var view := _build_view(view_name, VIEWS[view_name])
		view.visible = view_name == "E"
		rig.add_child(view)
	root.add_child(rig)

	var hurtbox := _area("Hurtbox", 32, 0, Vector2(44, 40), Vector2(0, -20))  # player_hurtbox
	hurtbox.monitoring = false
	root.add_child(hurtbox)

	# Aim: holds the hitbox (moved by code onto the floor in the facing direction) and the slash arc,
	# drawn flat on the floor: SlashGround squashes everything under it to half height.
	var aim := _joint("Aim", Vector2(0, -20))
	var hitbox := _area("Hitbox", 8, 64, Vector2(96, 60), Vector2(60, 0))  # player_attack -> enemy_hurtbox
	hitbox.monitorable = false
	(hitbox.get_node("CollisionShape2D") as CollisionShape2D).disabled = true
	aim.add_child(hitbox)
	var ground := _joint("SlashGround", Vector2.ZERO)
	ground.scale = Vector2(1.0, 0.5)
	ground.add_child(_poly("Slash", _arc(34.0, 110.0, -1.1, 1.1, 14), Color(0.75, 1.0, 0.85, 0.9)))
	aim.add_child(ground)
	root.add_child(aim)

	var cam := Camera2D.new()
	cam.name = "Camera2D"
	cam.position = Vector2(0, -60)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.0
	root.add_child(cam)
	return root


## One drawn view of Lofi. Same joint names in every view, so the same animation names work.
## Draw order = tree order (no z_index), so Y-sorting in the world stays correct.
func _build_view(view_name: String, v: Dictionary) -> Node2D:
	var view := Node2D.new()
	view.name = view_name
	var frontal: bool = v["frontal"]
	var back_view: bool = v["cape"] == "over"
	var pelvis := _joint("Pelvis", PELVIS_REST)
	view.add_child(pelvis)

	var legs := {}
	for i in 2:
		var side: String = ["Back", "Front"][i]
		var color := FUR if frontal or i == 1 else FUR_SHADE
		var leg := _joint("Leg" + side, Vector2(v["leg_x"][i], 6), _rest_rot(view_name, v, "Pelvis/Leg" + side))
		leg.add_child(_poly("Thigh", _rect(-9, 0, 18, 26), color))
		var shin := _joint("Shin" + side, Vector2(0, 24))
		shin.add_child(_poly("Shin", _rect(-8, 0, 16, 22), color))
		var foot := _rect(-10, 18, 20, 8) if frontal else _rect(-9, 18, 22, 8)
		shin.add_child(_poly("Foot", foot, color))
		leg.add_child(shin)
		legs[side] = leg

	var torso := _joint("Torso", Vector2(0, -2))
	var chest_w: float = v["chest"]
	var hips := _poly("Hips", _rect(-chest_w * 0.42, -6, chest_w * 0.84, 16), FUR)

	# Legs and torso order: from the back we see the cape over the legs, so legs go first.
	if back_view:
		pelvis.add_child(legs["Back"])
		pelvis.add_child(legs["Front"])
		pelvis.add_child(hips)
		pelvis.add_child(torso)
	else:
		pelvis.add_child(torso)
		pelvis.add_child(legs["Back"])
		pelvis.add_child(hips)
		pelvis.add_child(legs["Front"])

	var cape := _joint("Cape", Vector2(-chest_w * 0.2 if view_name in ["SE", "E"] else 0.0, -42), _rest_rot(view_name, v, "Pelvis/Torso/Cape"))
	if back_view:
		cape.add_child(_poly("Cloth", PackedVector2Array([Vector2(-chest_w * 0.45, 0), Vector2(chest_w * 0.45, 0), Vector2(chest_w * 0.55, 66), Vector2(-chest_w * 0.55, 66)]), CAPE))
		cape.add_child(_poly("Fold", _rect(-3, 4, 6, 58), CAPE_DARK))
	elif frontal:
		cape.add_child(_poly("ClothL", PackedVector2Array([Vector2(-chest_w * 0.5, 0), Vector2(-chest_w * 0.3, 0), Vector2(-chest_w * 0.42, 64), Vector2(-chest_w * 0.7, 60)]), CAPE_DARK))
		cape.add_child(_poly("ClothR", PackedVector2Array([Vector2(chest_w * 0.3, 0), Vector2(chest_w * 0.5, 0), Vector2(chest_w * 0.7, 60), Vector2(chest_w * 0.42, 64)]), CAPE_DARK))
	else:
		cape.add_child(_poly("Cloth", PackedVector2Array([Vector2(-6, 0), Vector2(10, 0), Vector2(6, 62), Vector2(-22, 58)]), CAPE))

	var arms := {}
	for i in 2:
		var side: String = ["Back", "Front"][i]
		var color := FUR if frontal or i == 1 else FUR_SHADE
		if back_view and i == 1:
			color = FUR_SHADE  # sword arm is on the far side when we see Lofi's back
		var arm := _joint("Arm" + side, Vector2(v["arm_x"][i], -38), _rest_rot(view_name, v, "Pelvis/Torso/Arm" + side))
		arm.add_child(_poly("Upper", _rect(-7, 0, 14, 24), color))
		var fore := _joint("Forearm" + side, Vector2(0, 22), _rest_rot(view_name, v, "Pelvis/Torso/Arm%s/Forearm%s" % [side, side]))
		fore.add_child(_poly("Fore", _rect(-6, 0, 12, 22), color))
		if side == "Front":
			var sword := _joint("Sword", Vector2(0, 22))
			sword.add_child(_poly("Hilt", _rect(-3, -6, 6, 16), HILT))
			sword.add_child(_poly("Guard", _rect(-9, 8, 18, 4), HILT))
			sword.add_child(_poly("Blade", PackedVector2Array([Vector2(-4, 12), Vector2(4, 12), Vector2(3, 54), Vector2(0, 61), Vector2(-3, 54)]), BLADE))
			fore.add_child(sword)
		arm.add_child(fore)
		arms[side] = arm

	var chest := _poly("Chest", _rect(-chest_w / 2.0, -46, chest_w, 48), FUR_BACK if back_view else FUR)
	var head := _build_head(v["face"], back_view)
	match view_name:
		"S":
			torso.add_child(cape)
			torso.add_child(chest)
			torso.add_child(head)
			torso.add_child(arms["Back"])
			torso.add_child(arms["Front"])
		"SE", "E":
			torso.add_child(cape)
			torso.add_child(arms["Back"])
			torso.add_child(chest)
			torso.add_child(head)
			torso.add_child(arms["Front"])
		"NE":
			torso.add_child(arms["Front"])
			torso.add_child(chest)
			torso.add_child(head)
			torso.add_child(cape)
			torso.add_child(arms["Back"])
		"N":
			torso.add_child(arms["Front"])
			torso.add_child(arms["Back"])
			torso.add_child(chest)
			torso.add_child(head)
			torso.add_child(cape)

	var anim := AnimationPlayer.new()
	anim.name = "Anim"
	anim.add_animation_library("", _build_animations(view_name, v))
	view.add_child(anim)
	return view


func _build_head(face: String, back_view: bool) -> Node2D:
	var head := _joint("Head", Vector2(0, -46))
	head.add_child(_poly("Skull", _ellipse(0, -18, 23, 21, 12), FUR_BACK if back_view else FUR))
	match face:
		"front":
			head.add_child(_poly("Face", _rect(-12, -26, 24, 18), FACE))
			head.add_child(_poly("EyeL", _rect(-7, -22, 4, 5), EYE))
			head.add_child(_poly("EyeR", _rect(3, -22, 4, 5), EYE))
		"three_quarter":
			head.add_child(_poly("Face", _rect(-2, -26, 22, 18), FACE))
			head.add_child(_poly("EyeL", _rect(3, -22, 4, 5), EYE))
			head.add_child(_poly("EyeR", _rect(12, -22, 4, 5), EYE))
		"side":
			head.add_child(_poly("Face", _rect(6, -26, 18, 18), FACE))
			head.add_child(_poly("Eye", _rect(16, -22, 4, 5), EYE))
	return head


## Rest pose per view. Front/back views: arms hang slightly outward. Side views: the walking pose.
func _rest_rot(view_name: String, v: Dictionary, joint: String) -> float:
	if v["frontal"]:
		if joint.ends_with("ArmBack"):
			return 0.12 * -signf(v["arm_x"][0])
		if joint.ends_with("ArmFront"):
			return 0.12 * -signf(v["arm_x"][1])
		return 0.0
	var side_rest := {
		"Pelvis/Torso/Cape": 0.1, "Pelvis/Torso/ArmBack": 0.15, "Pelvis/Torso/ArmBack/ForearmBack": -0.2,
		"Pelvis/Torso/ArmFront": -0.3, "Pelvis/Torso/ArmFront/ForearmFront": -0.3,
		"Pelvis/LegBack": 0.05, "Pelvis/LegFront": -0.05,
	}
	var r: float = side_rest.get(joint, 0.0)
	# NE is drawn facing up-right with the sword arm on the far (left) side: mirror the arm poses.
	if view_name == "NE" and joint.contains("Arm"):
		r = -r
	return r


# --- Animations ---------------------------------------------------------------------------------

func _build_animations(view_name: String, v: Dictionary) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var amp: float = v["amp"]
	var T := "Pelvis/Torso"
	var AF := T + "/ArmFront"
	var AB := T + "/ArmBack"
	var LF := "Pelvis/LegFront"
	var LB := "Pelvis/LegBack"
	var rest := {}
	for j in JOINTS:
		rest[j] = _rest_rot(view_name, v, j)
	# Sword arm swing direction: arm on the right swings up-left then across to the right.
	var s := signf(v["arm_x"][1])
	var bob := [[0, 0.125, 0.25, 0.375, 0.5], [PELVIS_REST, PELVIS_REST + Vector2(0, -4), PELVIS_REST, PELVIS_REST + Vector2(0, -4), PELVIS_REST]]
	var idle_bob := [[0, 0.6, 1.2], [PELVIS_REST, PELVIS_REST + Vector2(0, 2), PELVIS_REST]]

	if v["frontal"]:
		var legs_still := [[LF + ":scale", [0.0], [Vector2.ONE]], [LB + ":scale", [0.0], [Vector2.ONE]]]
		_add_anim(lib, "idle", 1.2, true, rest, {
			AF: [[0, 0.6, 1.2], [rest[AF], rest[AF] - 0.05 * s, rest[AF]]],
		}, idle_bob, legs_still)
		_add_anim(lib, "run", 0.5, true, rest, {
			AF: [[0, 0.25, 0.5], [rest[AF] + 0.3, rest[AF] - 0.3, rest[AF] + 0.3]],
			AB: [[0, 0.25, 0.5], [rest[AB] - 0.3, rest[AB] + 0.3, rest[AB] - 0.3]],
			T + "/Cape": [[0, 0.25, 0.5], [0.05, -0.05, 0.05]],
		}, bob, [
			[LF + ":scale", [0, 0.25, 0.5], [Vector2(1, 0.75), Vector2.ONE, Vector2(1, 0.75)]],
			[LB + ":scale", [0, 0.25, 0.5], [Vector2.ONE, Vector2(1, 0.75), Vector2.ONE]],
		])
		_add_anim(lib, "attack", 0.32, false, rest, {
			T: [[0, 0.07, 0.15, 0.32], [0.0, -0.06 * s, 0.1 * s, 0.03 * s]],
			AF: [[0, 0.07, 0.15, 0.32], [rest[AF], 2.6 * s, -1.35 * s, -0.6 * s]],
			AF + "/ForearmFront": [[0, 0.07, 0.15, 0.32], [0.0, -0.5 * s, 0.0, -0.2 * s]],
			AB: [[0, 0.15, 0.32], [rest[AB], rest[AB] - 0.4 * s, rest[AB]]],
		}, [[0, 0.15, 0.32], [PELVIS_REST, PELVIS_REST + Vector2(0, 3), PELVIS_REST]], legs_still)
		_add_anim(lib, "flash_step", 0.14, false, rest, {
			AF: [[0, 0.14], [rest[AF] + 0.7 * -s, rest[AF] + 0.7 * -s]],
			AB: [[0, 0.14], [rest[AB] + 0.7 * s, rest[AB] + 0.7 * s]],
		}, [[0, 0.14], [PELVIS_REST + Vector2(0, 5), PELVIS_REST + Vector2(0, 5)]], [
			[LF + ":scale", [0.0], [Vector2(1, 0.85)]], [LB + ":scale", [0.0], [Vector2(1, 0.85)]],
		])
		return lib

	# Side and three-quarter views: legs and arms swing forward and back.
	var m := 1.0 if view_name != "NE" else -1.0  # NE arms are mirrored
	_add_anim(lib, "idle", 1.2, true, rest, {
		T: [[0, 0.6, 1.2], [0.0, 0.03, 0.0]],
		AF: [[0, 0.6, 1.2], [rest[AF], rest[AF] - 0.06 * m, rest[AF]]],
		T + "/Cape": [[0, 0.6, 1.2], [0.08, 0.16, 0.08]],
	}, idle_bob)
	_add_anim(lib, "run", 0.5, true, rest, {
		T: [[0, 0.5], [0.1 * amp, 0.1 * amp]],
		LF: [[0, 0.25, 0.5], [-0.6 * amp, 0.5 * amp, -0.6 * amp]],
		LF + "/ShinFront": [[0, 0.125, 0.25, 0.375, 0.5], [0.15, 0.2, 0.7 * amp, 0.4, 0.15]],
		LB: [[0, 0.25, 0.5], [0.5 * amp, -0.6 * amp, 0.5 * amp]],
		LB + "/ShinBack": [[0, 0.125, 0.25, 0.375, 0.5], [0.7 * amp, 0.4, 0.15, 0.2, 0.7 * amp]],
		AF: [[0, 0.25, 0.5], [0.4 * amp * m, -0.7 * amp * m, 0.4 * amp * m]],
		AB: [[0, 0.25, 0.5], [-0.6 * amp * m, 0.5 * amp * m, -0.6 * amp * m]],
		T + "/Cape": [[0, 0.25, 0.5], [0.45 * amp, 0.65 * amp, 0.45 * amp]],
	}, bob)
	_add_anim(lib, "attack", 0.32, false, rest, {
		T: [[0, 0.07, 0.15, 0.32], [0.0, -0.12 * amp, 0.28 * amp, 0.08 * amp]],
		AF: [[0, 0.07, 0.15, 0.32], [rest[AF], 2.6 * s, -1.35 * s, -0.6 * s]],
		AF + "/ForearmFront": [[0, 0.07, 0.15, 0.32], [rest[AF + "/ForearmFront"], -0.6 * s, 0.0, -0.2 * s]],
		AB: [[0, 0.15, 0.32], [rest[AB], 0.7 * m, 0.3 * m]],
		LF: [[0, 0.15, 0.32], [rest[LF], -0.45 * amp, -0.25 * amp]],
		LB: [[0, 0.15, 0.32], [rest[LB], 0.4 * amp, 0.2 * amp]],
		T + "/Cape": [[0, 0.15, 0.32], [0.1, 0.5, 0.25]],
	})
	_add_anim(lib, "flash_step", 0.14, false, rest, {
		T: [[0, 0.14], [0.4 * amp, 0.4 * amp]],
		AF: [[0, 0.14], [1.1 * m, 1.1 * m]],
		AB: [[0, 0.14], [1.3 * m, 1.3 * m]],
		LF: [[0, 0.14], [-0.2, -0.2]],
		LF + "/ShinFront": [[0, 0.14], [0.5, 0.5]],
		LB: [[0, 0.14], [0.8 * amp, 0.8 * amp]],
		LB + "/ShinBack": [[0, 0.14], [0.6, 0.6]],
		T + "/Cape": [[0, 0.14], [1.3 * amp, 1.3 * amp]],
	}, [[0, 0.14], [PELVIS_REST + Vector2(0, 4), PELVIS_REST + Vector2(0, 4)]])
	return lib


## Every animation keys every joint, so switching animations never leaves a limb stuck.
func _add_anim(lib: AnimationLibrary, anim_name: String, length: float, loop: bool, rest: Dictionary,
		overrides: Dictionary, pelvis_keys := [], extra_tracks := []) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for joint in JOINTS:
		var i := a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(i, joint + ":rotation")
		if overrides.has(joint):
			var keys: Array = overrides[joint]
			for k in keys[0].size():
				a.track_insert_key(i, keys[0][k], keys[1][k])
		else:
			a.track_insert_key(i, 0.0, rest[joint])
	var p := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(p, "Pelvis:position")
	if pelvis_keys.is_empty():
		a.track_insert_key(p, 0.0, PELVIS_REST)
	else:
		for k in pelvis_keys[0].size():
			a.track_insert_key(p, pelvis_keys[0][k], pelvis_keys[1][k])
	for t in extra_tracks:
		var e := a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(e, t[0])
		for k in t[1].size():
			a.track_insert_key(e, t[1][k], t[2][k])
	lib.add_animation(anim_name, a)
	return a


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

	var lofi: Node2D = load("res://scenes/player/Lofi.tscn").instantiate()
	lofi.name = "Lofi"
	lofi.position = _iso(5.5, 7.0)
	world.add_child(lofi)

	var hud := CanvasLayer.new()
	hud.name = "Hud"
	var help := Label.new()
	help.name = "Controls"
	help.text = "Move: WASD or arrows    Attack: J    Flash step: K, Space or Shift"
	help.position = Vector2(24, 16)
	help.add_theme_color_override("font_color", Color("e9eef5"))
	hud.add_child(help)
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
