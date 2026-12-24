class_name Villager
extends AnimatableBody2D
## One of the village yetis.
## Drawn from an atlas rendered in Blender (art/characters/villagers/<who>.json, packed by tools/art/pack_villagers.py).
## With no `path` it stands where it is and plays `idle`. With a path it walks the loop, rests a moment at each corner,
## and stops to look at Lofi when he comes close. A `follow` villager trails another one instead (the toddler after the
## lanky kid), and the one in front waits for it at the corners.
## Villagers are solid like enemies' bodies: Lofi walks round them, his flash step goes through, his sword ignores them.

const DIR := "res://art/characters/villagers/"
const ISO := 0.5                              ## floor to screen squash (as Lofi.ISO_Y)
const GAME_PX_PER_M := 186.0                  ## Lofi's size in the game: 186 px to a metre
## The five rendered views by the screen angle they walk toward; the left side is the same views mirrored.
const VIEWS := [["e", false], ["se", false], ["s", false], ["se", true], ["e", true], ["ne", true], ["n", false], ["ne", false]]

@export var who := "mother"                   ## which atlas
@export var idle := "relax"                   ## animation while standing
@export var view := "se"                      ## the way it faces while standing (still villagers have only this view)
@export var mirrored := false
@export var path := PackedVector2Array()      ## world points of the loop it walks (empty = stands still)
@export var pace := 1.0                       ## walk playback speed; the feet set the ground speed
@export var pause := Vector2(1.2, 3.0)        ## seconds it rests at a corner (random in this range)
@export var notice := 190.0                   ## floor px: closer than this it stops for Lofi
@export var turns := false                    ## stands still but turns to face Lofi within `notice` (needs all five views)
@export var follow := NodePath()              ## trail this villager instead of walking a path of its own
@export var girth := 1.0                      ## shadow and body size (1 = Lofi)
@export var coat := Color.WHITE               ## another fur colour from the same drawings (multiplied; white = as drawn)

var anim := ""
var walking := false
var facing := Vector2.ZERO                    ## screen direction while it walks or looks at Lofi

var _data: Dictionary
var _pages: Array = []
var _t := 0.0
var _leg := 0
var home := Vector2.ZERO                      ## where he was put
var _errand := false                          ## on his way to a spot of his own (go_to)
var _rest := 0.0
var _calm := 0.0                              ## time since Lofi was last close
var _sprite: Sprite2D
var _cast: CastShadow
var _leader: Villager
var _tail: Villager                           ## whoever follows this one
var _lofi: Node2D
var _step_t := 0.0
var _left := false

static var _cache := {}                       ## who -> {data, pages}; several villagers can share one atlas
## How they sit in the painted light.
## 0 = as rendered, 1 = bold outline + firelight + grounded shadow (colours as rendered), 2 = that + a gentle dusk,
## 3 = that + full dusk, 4 = matched to Lofi (rejected: "the chracters shouldnt be the same color as lofi"),
## 5 = own colours with coloured lines.
static var look_preset := 5
const LOOKS := [
	{},
	{"outline_px": 2.6, "fire": true, "ground": true},
	{"ambient": Color(0.91, 0.94, 1.0), "value": 0.96, "contrast": 1.12, "saturation": 1.0, "outline_px": 2.6, "fire": true, "ground": true},
	{"ambient": Color(0.80, 0.86, 1.0), "value": 0.92, "contrast": 1.18, "saturation": 0.92, "outline_px": 2.6, "fire": true, "ground": true},
	# 4 = matched to Lofi in the scene: the villagers averaged brightness
	# 158 and warm cream, Lofi 109 cool grey, the painting 133 blue; this lands them between Lofi and the painting, muted
	# and a touch cool, with Lofi's thin solid edge and a little grain
	{"ambient": Color(0.93, 0.95, 1.0), "value": 0.82, "contrast": 1.06, "saturation": 0.78, "outline_px": 1.0, "grain": 0.10,
		"outline_color": Color(0.094, 0.125, 0.227, 1.0), "fire": true, "ground": true},
	# 5 = own colours, drawn lines: no colour cast and no muting, so cream stays cream and the hunter stays brown, all dimmed evenly so the gaps between them
	# stay; only near-white highlights roll off a little more. No added edge; the black ink becomes a darker shade of the fur beside it and the packed ring
	# fades. Light grain and the contact shadow kept; the firelight is gentle so the white elder by the fire stays white.
	{"value": 0.9, "knee": 0.74, "knee_slope": 0.6, "grain": 0.06,
		"line_soft": 0.8, "line_dark": 0.5, "ring_keep": 0.35, "fire": true, "fire_amount": 0.3, "ground": true},
]
var _mat: ShaderMaterial
var _fire := Vector2.INF
var _fire_amount := 0.75                      ## firelight strength right beside the fire


func _ready() -> void:
	add_to_group("villagers")
	home = global_position
	collision_layer = 4                       # the same layer as enemies' bodies
	collision_mask = 0
	sync_to_physics = false
	set_physics_process(false)
	LateArt.when("villagers", _begin)         # on the web their drawings come in a moment after the village


func _begin() -> void:
	if OS.has_feature("web") and Engine.get_process_frames() > 30 and not _cache.has(who):      # under the menu or in play: page by page
		var held := []
		for p in (JSON.parse_string(FileAccess.get_file_as_string(DIR + who + ".json")) as Dictionary)["pages"] + ["shadow.png"]:
			held.append(await Gently.picture(DIR + String(p), get_tree()))
	_load_atlas()
	if is_inside_tree() and Engine.get_process_frames() > 30 and OS.has_feature("web"):
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.6)
	var shape := CollisionShape2D.new()
	var capsule := CapsuleShape2D.new()
	capsule.radius = 13.0 * girth
	capsule.height = 52.0 * girth
	shape.shape = capsule
	shape.rotation = PI / 2.0
	add_child(shape)
	var shadow: Polygon2D = null
	var drawn := CastShadow.read(DIR + "shadow.json")
	if (drawn.get("shadows", {}) as Dictionary).has(who) and ResourceLoader.exists(DIR + "shadow.png"):
		_cast = CastShadow.new()              # its own shape on the ground, frame by frame, like Lofi's
		_cast.name = "CastShadow"
		_cast.texture = load(DIR + "shadow.png")
		_cast.use_drawings(drawn["shadows"][who], float(drawn["px_per_m"]))
		add_child(_cast)
	else:
		shadow = Polygon2D.new()
		shadow.name = "Shadow"
		var pts := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			pts.append(Vector2(cos(a) * 34.0, sin(a) * 13.0) * girth)
		shadow.polygon = pts
		shadow.color = Color(0.04, 0.06, 0.1, 0.28)
		add_child(shadow)
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	_sprite.centered = false
	_sprite.region_enabled = true
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.scale = Vector2.ONE * GAME_PX_PER_M / float(_data.get("px_per_m", 300.0))
	add_child(_sprite)
	_apply_look(shadow)
	_play(idle)
	_t = randf() * 10.0                       # so neighbours don't breathe in step
	_rest = randf_range(0.0, pause.x)
	_calm = 10.0
	_draw_frame()
	if not follow.is_empty():
		_leader = get_node_or_null(follow) as Villager
		if _leader:
			_leader._tail = self
	set_physics_process(true)


func _apply_look(shadow: Polygon2D) -> void:
	var look: Dictionary = LOOKS[clampi(look_preset, 0, LOOKS.size() - 1)]
	if look.is_empty():
		return
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://scripts/fx/scene_grade.gdshader")
	for k in ["value", "contrast", "saturation", "outline_px", "grain", "outline_color", "knee", "knee_slope", "line_soft", "line_dark", "ring_keep"]:
		if look.has(k):
			_mat.set_shader_parameter(k, look[k])
	if look.has("ambient"):
		var a: Color = look["ambient"]
		_mat.set_shader_parameter("ambient", Vector3(a.r, a.g, a.b))
	if coat != Color.WHITE:
		_mat.set_shader_parameter("ambient", Vector3(coat.r, coat.g, coat.b))
	_sprite.material = _mat
	if shadow and look.get("ground", false):     # the painting grounds things with a dark blue contact shadow
		shadow.color = Color(0.03, 0.05, 0.13, 0.42)
		shadow.scale = Vector2(0.82, 0.8)
		var soft := shadow.duplicate() as Polygon2D
		soft.name = "ShadowSoft"
		soft.color = Color(0.04, 0.07, 0.16, 0.16)
		soft.scale = Vector2(1.35, 1.35)
		add_child(soft)
		move_child(soft, shadow.get_index())
	if look.get("fire", false):
		_fire_amount = look.get("fire_amount", 0.75)
		var fire := get_tree().root.find_child("CampFire", true, false) as Node2D
		if fire:
			_fire = fire.global_position


func _load_atlas() -> void:
	if not _cache.has(who):
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + who + ".json"))
		var pages: Array = []
		for p in data["pages"]:
			pages.append(load(DIR + String(p)))
		_cache[who] = {"data": data, "pages": pages}
	_data = _cache[who]["data"]
	_pages = _cache[who]["pages"]


const UNSEEN := 3400.0                        ## px from Lofi: from here on they stand still, nobody can see them
var _nap := 0.0
var _asleep := false

func _physics_process(delta: float) -> void:
	_nap -= delta
	if _nap <= 0.0:                              # (a look every third of a second is enough)
		_nap = 0.33
		var lofi := get_tree().get_first_node_in_group("player") as Node2D
		_asleep = lofi != null and lofi.global_position.distance_squared_to(global_position) > UNSEEN * UNSEEN
	if _asleep:
		return
	if not path.is_empty() or _leader:
		_move(delta)
	elif turns:
		_watch()
	_t += delta * (pace if walking else 1.0)
	_draw_frame()
	CastShadow.in_shade(self, delta)


func _move(delta: float) -> void:
	if _lofi == null or not is_instance_valid(_lofi):
		_lofi = get_tree().get_first_node_in_group("player") as Node2D
	var to_lofi := (_lofi.global_position - global_position) if _lofi else Vector2.INF
	_calm = 0.0 if _floor(to_lofi).length() < notice else _calm + delta
	if _calm < 0.7 and not _errand:           # stand and look at him; carry on once he has gone
		_stop()
		if _calm == 0.0:
			facing = to_lofi
		return
	var goal := global_position
	var near := 8.0
	if _leader:
		goal = _leader.global_position
		near = 100.0 if walking else 170.0    # floor px: start again only once the gap has grown
	else:
		if _rest > 0.0:
			_rest -= delta
			_stop()
			return
		goal = path[_leg]
	var want := _floor(goal - global_position)
	if want.length() <= near:
		if _errand:                           # there: he stands as before
			_errand = false
			path = PackedVector2Array()
			_stop()
			return
		if _leader == null and not _tail_behind():
			_leg = (_leg + 1) % path.size()
			_rest = randf_range(pause.x, pause.y)
		_stop()
		return
	var speed := float(_data["anims"]["walk"]["stride_mps"]) * GAME_PX_PER_M * pace
	var step := want.normalized() * minf(speed * delta, want.length())
	global_position += Vector2(step.x, step.y * ISO)
	facing = Vector2(want.x, want.y * ISO)
	walking = true
	_play("walk")
	_step_t += delta * pace                   # a print in the snow at every footfall, like Lofi's
	if _step_t >= float(_data["anims"]["walk"]["seconds"]) / 2.0:
		_step_t = 0.0
		_left = not _left
		var dir := want.normalized()
		var side := Vector2(-dir.y, dir.x) * (6.0 if _left else -6.0) * girth
		for t in get_tree().get_nodes_in_group("snow_trail"):
			var tr := t as Node2D
			var local := global_position - tr.global_position
			if local.x >= 0.0 and local.y >= 0.0 and local.x < float(tr.get("area").x) and local.y < float(tr.get("area").y):
				tr.call("stamp", global_position + Vector2(side.x, side.y * ISO), dir, 34.0 * girth, 0.55, 1.0, _left)
				break


## Standing: the eyes on Lofi while he is near, else back to the way it faces by itself.
func _watch() -> void:
	if _lofi == null or not is_instance_valid(_lofi):
		_lofi = get_tree().get_first_node_in_group("player") as Node2D
		if _lofi == null:
			return
	var to := _lofi.global_position - global_position
	facing = to if _floor(to).length() < notice else Vector2.ZERO


## Someone else takes his place for a while (the sparring partner): gone from sight and out of the way, or back again.
func step_aside(away: bool) -> void:
	visible = not away
	collision_layer = 0 if away else 4
	process_mode = Node.PROCESS_MODE_DISABLED if away else Node.PROCESS_MODE_INHERIT


## Walks to a spot, whoever stands near, and stays there.
func go_to(spot: Vector2) -> void:
	_errand = true
	_leg = 0
	_rest = 0.0
	path = PackedVector2Array([spot])


## True while the one trailing this villager is still far behind (it waits at the corner).
func _tail_behind() -> bool:
	return _tail != null and is_instance_valid(_tail) and _floor(_tail.global_position - global_position).length() > 200.0


func _stop() -> void:
	walking = false
	_play(idle)


func _play(a: String) -> void:
	if anim != a:
		anim = a
		_t = 0.0


## [view, mirrored] for the way it faces now.
func look() -> Array:
	if facing == Vector2.ZERO or not (_data["regions"] as Dictionary).has("e"):
		return [view, mirrored]
	return VIEWS[posmod(roundi(facing.angle() / (PI / 4.0)), 8)]


func _draw_frame() -> void:
	var v := look()
	var a: Dictionary = _data["anims"][anim]
	var frames: Array = _data["regions"][v[0]][anim]
	var i := int(_t / float(a["seconds"]) * frames.size()) % frames.size()
	var r: Array = frames[i]                  # page, x, y, w, h, offset from the feet
	_sprite.texture = _pages[int(r[0])]
	_sprite.region_rect = Rect2(r[1], r[2], r[3], r[4])
	_sprite.flip_h = v[1]
	_sprite.offset = Vector2(-r[5] - r[3] if v[1] else r[5], r[6])
	if _cast:
		_cast.show_drawing(v[0], anim, i, v[1])
	if _mat:
		_mat.set_shader_parameter("region", Vector4(r[1], r[2], r[3], r[4]))
		if _fire.is_finite():                 # firelight on the side that faces the fire, fading with distance
			var to := _fire - global_position
			var k := clampf(1.0 - Villager._floor(to).length() / 750.0, 0.0, 1.0)
			_mat.set_shader_parameter("warm_amount", _fire_amount * k)
			_mat.set_shader_parameter("warm_dir", Vector2(-to.x if v[1] else to.x, to.y).normalized())


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / ISO)
