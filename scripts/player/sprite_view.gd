class_name SpriteView
extends Node2D
## One of the rendered views of the 3D Lofi, drawn from sprite sheets rendered in Blender (art/characters/lofi3d/, made from
## art_3d/tripo/lofi_tripo.blend). It has the same interface as the cut-out views (CutoutView): an AnimationPlayer called
## "Anim", the "stepped" signal for footstep dust, and the setters lofi.gd calls. The sheets already hold the cape, the
## fists and the nagamaki, so the setters have nothing to move.
## Built in two steps: make() = the body sheet (standing, running, sprinting, stop and turn), saved in Lofi.tscn by
## tools/build_scenes.gd; add_moves() = the strikes, the side steps ..., added when their sheets are in (LateArt).

signal stepped(foot: String)

const DIR := "res://art/characters/lofi3d/"
const SCALE := 0.93                    ## his size in the game against the render (320 px over 1.6 m)
const ROLL_LIVE := true  ## the dodge roll
const LOOPS := ["idle", "run", "sprint", "strafe_l", "strafe_r", "run_back", "atk_guard"]

var is_ghost := false       ## set on the afterimage copies made by the flash step
var trail_active := false   ## the blade smear belongs to the cut-out rig
## Floor speed (metres per second) each stride covers at normal playback, from the Mixamo root travel,
## and how many screen pixels one metre of floor is. lofi.gd uses them so the feet don't slide.
@export var strides := {}
@export var travels := {}   ## transitions rendered in place: metres forward per frame, so the game moves him the same
@export var handovers := {} ## where in the run loop (0..1) the stride continues after each transition
@export var px_per_m := 186.0
@export var view_key := ""  ## "e", "sse", "d11" ... (lofi3d.json)

static var _info := {}
static var _kept := {}      ## his sheets stay loaded from one level to the next (reading them again takes seconds in the browser)


## What the packer wrote (tools/art/pack_lofi3d.py): the sheets, every move's frames and timing, the foot contacts.
static func info() -> Dictionary:
	if _info.is_empty():
		_info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "lofi3d.json"))
	return _info


static func make(key: String) -> SpriteView:
	var meta := info()
	var v: Dictionary = meta["views"][key]
	var view := SpriteView.new()
	view.name = key.to_upper()
	view.view_key = key
	for m in meta["anims"]:
		var a: Dictionary = meta["anims"][m]
		view.strides[m] = float(a.get("stride_mps", 0.0))
		if a.has("travel"):
			view.travels[m] = a["travel"]
			view.handovers[m] = float(a.get("handover", 0.0))
	view.px_per_m = 320.0 / 1.6 * SCALE
	var body := Sprite2D.new()
	body.name = "Body"
	body.texture = _sheet(str(v["sheet"]))
	body.hframes = int(meta["columns"])
	body.vframes = int(v["rows"])
	body.centered = false
	body.offset = Vector2(-float(v["anchor"][0]), -float(v["anchor"][1]))
	body.scale = Vector2.ONE * SCALE * 320.0 / float(meta["base_px"])     # shown at the same size whatever size they are stored
	body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	body.material = Fine.paint()
	view.add_child(body)
	var player := AnimationPlayer.new()
	player.name = "Anim"
	var lib := AnimationLibrary.new()
	for m in meta["anims"]:
		var a: Dictionary = meta["anims"][m]
		if a["group"] == "body" and (not v.has("only") or m in v["only"]):
			lib.add_animation(m, _grid(int(a["start"]), int(a["frames"]), float(a["seconds"]), m in LOOPS, a["contacts"]))
	if not v.has("only"):               # the dash holds a stride; "attack" is only the cut-out rig's swing, kept so both views match
		lib.add_animation("attack", _grid(int(meta["anims"]["idle"]["start"]), 1, 0.32, false, []))
		lib.add_animation("flash_step", _grid(int(meta["anims"]["run"]["start"]) + 3, 1, 0.14, false, []))
	player.add_animation_library("", lib)
	view.add_child(player)
	return view


## Loads the pages of a group of moves for this view, a page every few frames (Gently): await it, then add_moves() has them at hand.
func fetch(group: String, tree: SceneTree) -> void:
	for f: String in info()["views"][view_key].get("groups", {}).get(group, {}).get("pages", []):
		await fetch_sheet(f, tree)


static func fetch_sheet(file: String, tree: SceneTree) -> void:
	if not _kept.has(file):
		_kept[file] = await Gently.picture(DIR + file, tree)


static func _sheet(file: String) -> Texture2D:
	if not _kept.has(file):
		_kept[file] = load(DIR + file)
	return _kept[file]


func _ready() -> void:
	var body := get_node_or_null("Body") as Sprite2D
	if body and body.texture:
		_kept[body.texture.resource_path.get_file()] = body.texture
	if body and body.material == null:      # (the main directions come ready-made out of his scene)
		body.material = Fine.paint()
	if body == null or has_node("BodyAtk"):
		return
	# The sprite the packed moves are drawn on. It has to be here before they come: a level that is loaded again ("Try again",
	# back from the main menu) shares the animations with the one before, moves and all, and they look for it at once.
	var s := Sprite2D.new()
	s.name = "BodyAtk"
	s.centered = false
	s.region_enabled = true
	s.scale = body.scale
	s.texture_filter = body.texture_filter
	s.material = Fine.paint()
	s.visible = false
	add_child(s)
	move_child(s, body.get_index() + 1)


## The moves on the packed sheets: group "atk" (the five strikes), "ends" (their recoveries, the guard, the sheathe), "side" (side
## steps, backing off) or "roll".
func add_moves(group: String) -> void:
	var meta := info()
	var g: Dictionary = meta["views"][view_key].get("groups", {}).get(group, {})
	var player: AnimationPlayer = get_node("Anim")
	if g.is_empty() or player.has_animation(g["regions"].keys()[0]):
		return
	var pages: Array = (g["pages"] as Array).map(func(f: String) -> Texture2D: return _sheet(f))
	var lib := player.get_animation_library("")
	for m in g["regions"]:
		var a: Dictionary = meta["anims"][m]
		lib.add_animation(m, _packed(g["regions"][m], pages, float(a["seconds"]), m in LOOPS or a.get("loop", false), a["contacts"]))


static func on_packed_sheet(anim_name: String) -> bool:
	return anim_name.begins_with("atk_") or anim_name.begins_with("strafe_") or anim_name in ["run_back", "roll"]


## Steps Body:frame through count frames from start, evenly over seconds; footstep calls at the contacts.
static func _grid(start: int, count: int, seconds: float, loop: bool, contacts: Array) -> Animation:
	var anim := Animation.new()
	anim.length = seconds
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var t := _track(anim, "Body:frame")
	for i in count:
		anim.track_insert_key(t, seconds * i / count, start + i)
	_steps(anim, contacts, count, seconds)
	return anim


## A move on a packed sheet: per frame, its page, its region and its offset from his feet.
static func _packed(regions: Array, pages: Array, seconds: float, loop: bool, contacts: Array) -> Animation:
	var anim := Animation.new()
	anim.length = seconds
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var tt := _track(anim, "BodyAtk:texture")
	var tr := _track(anim, "BodyAtk:region_rect")
	var to := _track(anim, "BodyAtk:offset")
	var n := regions.size()
	for i in n:
		var r: Array = regions[i]
		var t := seconds * i / n
		anim.track_insert_key(tt, t, pages[int(r[0])])
		anim.track_insert_key(tr, t, Rect2(float(r[1]), float(r[2]), float(r[3]), float(r[4])))
		anim.track_insert_key(to, t, Vector2(float(r[5]), float(r[6])))
	_steps(anim, contacts, n, seconds)
	return anim


static func _track(anim: Animation, path: String) -> int:
	var t := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t, path)
	anim.value_track_set_update_mode(t, Animation.UPDATE_DISCRETE)
	return t


static func _steps(anim: Animation, contacts: Array, count: int, seconds: float) -> void:
	if contacts.is_empty():
		return
	var m := anim.add_track(Animation.TYPE_METHOD)
	anim.track_set_path(m, ".")
	for c in contacts:
		anim.track_insert_key(m, seconds * float(c[0]) / count, {"method": "footstep", "args": [str(c[1])]})


## Called by the run and sprint animations on each foot contact.
func footstep(foot: String) -> void:
	if not is_ghost:
		stepped.emit(foot)


func set_sword_drawn(_drawn: bool) -> void:
	pass  # the sheets hold the sword


func set_expression(_face_name: String) -> void:
	pass  # the 3D face is fixed (sleepy) in these sheets
