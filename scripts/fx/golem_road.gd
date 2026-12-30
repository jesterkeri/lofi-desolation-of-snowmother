extends Node2D
## The road of spikes that tears open when the golem drives both fists into the ground. Which rock stands where, how it leans, when it comes and falls is
## what the 3D says (art_3d/giant_road.py -> data/fx/golem_road.json); here every one of them is a picture of its own, so the road goes any way he
## strikes, and Lofi and the enemies stand among the points. The rocks do everything themselves by the clock (golem_rock.gdshader).
##   begin() his leap begins: the rocks are made ready, a few in every frame, and nobody sees them
##   aim() he can't turn any more: they get their places. Where something solid stands in the way there are none
##   burst() his fists are down
## (No class_name: golem.gd preloads it.)

const ROCK := preload("res://scripts/fx/golem_rock.gdshader")
const SCAR := preload("res://scripts/fx/golem_scar.gdshader")
const ART := "res://art/fx/golem_road/"
const BOOK := "res://data/fx/golem_road.json"
const SIZE := 0.75                          ## of the road in the 3D: seven metres of it wouldn't fit on the screen
const UP := 0.866                           ## metres up -> metres on the screen
const ISO := 0.5
const FALL := CastShadow.FALL               ## where a point one metre up throws its shadow: metres to the right, towards us
const AT_ONCE := 12                         ## rocks made ready in one frame
const LANES := [-1.0, -0.5, 0.0, 0.5, 1.0]
const LINES := 14                           ## so many outlines at most of those who stand behind a rock
const GRAIN := 3.0                          ## px of the ground for one of the shadows' picture

static var _book := {}
static var _wide: Array = []
static var _nets := {}
static var _sorts := {}                     ## tall, high, mid ... -> their names
static var _pics := {}

var world: Node
var px := 186.0 * SIZE                      ## a metre of the road
var fw := Vector2.RIGHT                     ## the way it goes, on the floor
var rt := Vector2.DOWN
var now := -100.0                           ## thirtieths of a second since the ground burst
var lanes: Array = [99.0, 99.0, 99.0, 99.0, 99.0]      ## metres (of the 3D) until something solid stands there, in every lane
var rocks: Array = []                       ## [sprite, its line in the book, its picture's]
var _mats: Array = []
var _aimed := false
var _burst := false
var _to_break: Array = []
var _stage := 0                             ## how much of it is in its place
var _shades: Array = []
var _shade: Shade
var _vp: SubViewport
var _rng := RandomNumberGenerator.new()
var _crumbled := false
var _tall: Array = []                       ## the rocks that can hide somebody
var _lines: Array = []
var _last := 0.0                            ## when the last one has gone


static func load_up() -> bool:
	if _book.is_empty() and FileAccess.file_exists(BOOK):
		_book = JSON.parse_string(FileAccess.get_file_as_string(BOOK))
		_wide = _book["wide"]
		for name_: String in _book["rocks"]:
			(_sorts.get_or_add(name_.get_slice("_", 0), []) as Array).append(name_)
	if _pics.is_empty() and ResourceLoader.exists(ART + "rocks.png"):
		for n in ["rocks", "heat", "noise"]:
			_pics[n] = load(ART + n + ".png")
	return not _book.is_empty()


static func drawn() -> bool:
	return load_up() and not _pics.is_empty()


# --- where it reaches: for whoever stands there, and for the ground ------------------------------------------------------------------------

## Half as wide as it is there. u = 0 at its beginning, 1 at its end (metres of the 3D).
static func half(u: float) -> float:
	for i in range(1, _wide.size()):
		if u <= float(_wide[i][0]):
			return lerpf(_wide[i - 1][1], _wide[i][1], clampf(inverse_lerp(_wide[i - 1][0], _wide[i][0], u), 0.0, 1.0))
	return float(_wide[-1][1])


## Has it come to this spot by then? right, ahead: metres on the floor from where his fists went in. frames: since the ground burst.
static func covers(right: float, ahead: float, frames: float) -> bool:
	if not load_up():
		return false
	var u := (ahead / SIZE - float(_book["begins"])) / float(_book["long"])
	return u > -0.1 and u < 1.16 and absf(right) < (half(u) + 0.25) * SIZE and frames >= 7.0 * pow(maxf(u, 0.0), 0.8)


## So many metres from his fists to its far end.
static func long() -> float:
	return (float(_book["begins"]) + 1.10 * float(_book["long"])) * SIZE if load_up() else 5.0


# --- it is made ready ------------------------------------------------------------------------------------------------------------------------

static func begin(world_: Node, px_per_m := 186.0) -> Node2D:
	if not drawn() or world_ == null:
		return null
	var r = new()
	r.name = "Road"
	r.world = world_
	r.px = px_per_m * SIZE
	r.y_sort_enabled = true
	r.visible = false
	r._rng.randomize()
	for pieces in [false, true]:
		var m := ShaderMaterial.new()
		m.shader = ROCK
		for k in [["heat_map", _pics["heat"]], ["unrest", _pics["noise"]], ["low", _book["low"]], ["span", _book["span"]], ["px", r.px], ["pieces", pieces], ["now", -100.0]]:
			m.set_shader_parameter(k[0], k[1])
		r._mats.append(m)
	world_.add_child(r)
	return r


func _make(i: int) -> void:
	var it: Array = _book["spikes"][i]
	var h := float(it[3])
	var sort := "slab" if it[0] == "slab" else "tall" if h > 3.1 else "high" if h > 1.9 else "mid" if h > 0.98 else "low" if it[0] == "point" or h > 0.6 else "splinter"
	var names: Array = _sorts[sort]
	var its: Dictionary = _book["rocks"][names[(i * 7 + _rng.randi() % 3) % names.size()]]
	var s := _picture(its, _mats[0])
	add_child(s)
	rocks.append([s, it, its])


func _picture(its: Dictionary, mat: ShaderMaterial) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _pics["rocks"]
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.material = mat
	s.centered = false
	s.region_enabled = true
	s.region_rect = Rect2(its["rect"][0], its["rect"][1], its["rect"][2], its["rect"][3])
	s.offset = -Vector2(its["foot"][0], its["foot"][1])
	return s


## Metres on the floor (to his right, ahead) -> px on the screen.
func ground(right: float, ahead: float) -> Vector2:
	var q := rt * right + fw * ahead
	return Vector2(q.x, q.y * ISO) * px


## at: where his fists go in. ahead: the way he strikes, on the floor.
func aim(at: Vector2, ahead: Vector2) -> void:
	while rocks.size() < _book["spikes"].size():
		_make(rocks.size())
	_aimed = true
	global_position = at
	fw = ahead.normalized()
	rt = Vector2(-fw.y, fw.x)
	lanes = look(world, at, fw, px)
	_get_ready()


## Everything gets its place, a part of it in every frame (he is still in the air).
func _get_ready() -> void:
	match _stage:
		0, 1:
			for i in range(_stage * rocks.size() / 2, (_stage + 1) * rocks.size() / 2):
				_put(rocks[i])
		2:
			_tear_ground()
			_throw_shade(_shades)
		3:
			_chips()
	_stage += 1


## A lake: under its ice, whole or broken, there is water and no ground that could tear open.
static func on_lake(tree: SceneTree, p: Vector2) -> bool:
	return tree.get_nodes_in_group("ice").any(func(i: Node) -> bool:
		return i is IcePatch and (i as IcePatch).ice.size() > 2 and (i as IcePatch).box.grow(4.0).has_point(p) \
				and (Geometry2D.is_point_in_polygon(p, (i as IcePatch).ice) or Geometry2D.is_point_in_polygon(p + Vector2(0.7, 0.4), (i as IcePatch).ice)))      # (the engine errs now and then)


## How far it can go from there, that way: a look along every lane, as the road runs (it is narrow, then as wide as a leaf, then narrow again), to whatever is solid, or to the shore of a
## lake. Metres of the 3D, 99 = to its end.
static func look(world_: Node, at: Vector2, ahead_: Vector2, px_: float) -> Array:
	var space := world_.get_viewport().world_2d.direct_space_state
	var tree := world_.get_tree()
	var out := []
	var across := Vector2(-ahead_.y, ahead_.x)
	for lane: float in LANES:
		var free_ := 99.0
		var from := Vector2.ZERO
		var was := 0.0
		for u: float in [0.0, 0.12, 0.28, 0.5, 0.75, 1.0, 1.12]:
			var ahead := float(_book["begins"]) + u * float(_book["long"])
			var q := (across * lane * half(u) + ahead_ * ahead) * px_
			var to := Vector2(q.x, q.y * ISO)
			var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(at + from + Ground.FEET, at + to + Ground.FEET, 1))
			if not hit.is_empty():
				free_ = lerpf(was, ahead, clampf((Vector2(hit["position"]) - at - Ground.FEET - from).length() / maxf((to - from).length(), 1.0), 0.0, 1.0)) - 0.25
				break
			from = to
			was = ahead
		var there := 0.0
		while there < minf(free_, float(_book["begins"]) + 1.12 * float(_book["long"])):
			var q := (across * lane * half((there - float(_book["begins"])) / float(_book["long"])) + ahead_ * there) * px_
			if on_lake(tree, at + Vector2(q.x, q.y * ISO)):
				free_ = there - 0.3
				break
			there += 0.45
		out.append(free_)
	return out


## Is there room for it? (Between trees and rocks it would only be a stump, and on a lake nothing: then he had better do something else.) The middle has to be free nearly to its end, and most
## of the rest.
static func has_room(world_: Node, at: Vector2, ahead_: Vector2, px_per_m := 186.0) -> bool:
	if not load_up():
		return false
	var free_ := look(world_, at, ahead_, px_per_m * SIZE)
	return minf(free_[2], minf(free_[1], free_[3])) > 5.2 and minf(free_[0], 8.0) + minf(free_[4], 8.0) > 8.0


func _free_at(right: float, ahead: float) -> float:
	var lane := clampf(right / maxf(half((ahead - float(_book["begins"])) / float(_book["long"])), 0.2), -1.0, 1.0) * 2.0 + 2.0
	var i := mini(int(lane), 3)
	return lerpf(lanes[i], lanes[i + 1], lane - i)


## Its place, and how it leans. What would lean straight at us stands upright instead (it would only be a lump), what leans to the side leans a little more: as in the 3D.
func _put(r: Array) -> void:
	var s: Sprite2D = r[0]
	var it: Array = r[1]
	var its: Dictionary = r[2]
	var h := float(it[3])
	if float(it[2]) > _free_at(it[1], it[2]):
		s.visible = false
		return
	var l := fw * tan(deg_to_rad(minf(it[6], 60.0))) + rt * tan(deg_to_rad(clampf(it[5], -60.0, 60.0)))
	if it[0] != "slab":
		l.x *= 1.0 + 0.35 * maxf(l.y, 0.0) / (absf(l.x) + absf(l.y) + 0.00001)
		l.y *= 0.10 if l.y > 0.0 else 1.0
	var up := Vector3(l.x, l.y, 1.0).normalized()
	var way := Vector2(up.x, up.y * ISO - up.z * UP) * px * h                       # from its foot to its point, on the screen
	var ppm := float(_book["ppm"])
	s.position = ground(it[1], it[2])
	s.rotation = way.angle() + PI * 0.5
	s.scale = Vector2(float(it[4]) / float(its["half"]) * px / ppm * (1.0 if _rng.randf() < 0.5 else -1.0), way.length() / (float(its["tall"]) * UP * ppm))
	var wide := float(it[4]) * px / maxf(cos(s.rotation), 0.55)
	var breaks: bool = not (its["parts"] as Array).is_empty() and h > 0.6
	s.self_modulate = Color(float(it[7]) / 256.0, float(it[8]) / 256.0, wide / 512.0, float(its["foot"][1]) / 1024.0 + (2.0 if breaks else 0.0))
	r.append(wide)
	if h > 1.1:
		var box := Rect2(global_position + s.position - Vector2(wide, 0.0), Vector2(wide * 2.0, 1.0)).expand(global_position + s.position + way)
		r.append(box)
		_tall.append(r)
	_last = maxf(_last, float(it[8]) + 20.0)
	if breaks:
		_to_break.append(r)
	if h > 0.8 or it[0] == "point":
		var q := Vector2(up.x, up.y) + FALL * up.z                                  # its point's shadow on the floor
		_shades.append([float(it[7]), float(it[8]), s.position, s.position + Vector2(q.x, q.y * ISO) * px * h, float(it[4]) * px * 0.78])


func _tear_ground() -> void:
	for n: String in ["scar", "cracks"]:
		var m := MeshInstance2D.new()
		m.mesh = _net(n)
		m.z_as_relative = false
		m.z_index = -1
		m.transform = Transform2D(Vector2(rt.x, rt.y * ISO) * px, Vector2(fw.x, fw.y * ISO) * px, Vector2.ZERO)
		var mat := ShaderMaterial.new()
		mat.shader = SCAR
		mat.set_shader_parameter("unrest", _pics["noise"])
		mat.set_shader_parameter("crack", n == "cracks")
		mat.set_shader_parameter("far", Vector4(lanes[0], lanes[1], lanes[2], lanes[3]))
		mat.set_shader_parameter("far_right", lanes[4])
		mat.set_shader_parameter("now", -100.0)
		m.material = mat
		_mats.append(mat)
		add_child(m)


## The torn ground out of the book: one net for all roads.
static func _net(n: String) -> ArrayMesh:
	if _nets.has(n):
		return _nets[n]
	var it: Dictionary = _book[n]
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = Marshalls.base64_to_raw(it["at"]).to_vector2_array()
	a[Mesh.ARRAY_TEX_UV] = Marshalls.base64_to_raw(it["when"]).to_vector2_array()
	a[Mesh.ARRAY_COLOR] = Marshalls.base64_to_raw(it["rim"]).to_color_array()
	a[Mesh.ARRAY_INDEX] = Marshalls.base64_to_raw(it["tri"]).to_int32_array()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_nets[n] = m
	return m


## Their shadows: hard, navy, and never darker where two of them meet. So all of them are drawn white into a small picture first, and that is one shadow.
func _throw_shade(shades: Array) -> void:
	if shades.is_empty():
		return
	var box := Rect2(shades[0][2], Vector2.ZERO)
	for s: Array in shades:
		box = box.expand((s[2] as Vector2) - Vector2(s[4], s[4])).expand((s[2] as Vector2) + Vector2(s[4], s[4])).expand(s[3])
	box = box.grow(8.0)
	_vp = SubViewport.new()
	_vp.name = "Shades"
	_vp.size = Vector2i((box.size / GRAIN).ceil())
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_shade = Shade.new()
	_shade.road = self
	_shade.all = shades
	_shade.transform = Transform2D(Vector2(1.0 / GRAIN, 0.0), Vector2(0.0, 1.0 / GRAIN), -box.position / GRAIN)
	_vp.add_child(_shade)
	var s := Sprite2D.new()
	s.name = "Shadow"
	s.texture = _vp.get_texture()
	s.centered = false
	s.position = box.position
	s.scale = Vector2(GRAIN, GRAIN)
	s.z_as_relative = false
	s.z_index = -1
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	s.material = CastShadow.material_for("drawing")
	add_child(s)


class Shade extends Node2D:
	var road
	var all: Array = []

	func _draw() -> void:
		for s: Array in all:
			var x: float = road.now - float(s[0])
			var k := 1.0 - pow(1.0 - clampf(x / 2.3, 0.0, 1.0), 2.0)
			k *= clampf(1.0 - (road.now - float(s[1]) - 3.0) / 9.0, 0.0, 1.0)
			if k <= 0.02:
				continue
			var foot: Vector2 = s[2]
			var along: Vector2 = ((s[3] as Vector2) - foot) * k
			var side := along.orthogonal().normalized() * float(s[4]) * minf(k * 2.0, 1.0)
			var shape := PackedVector2Array([foot + side, foot + along * 0.62 + side * 0.60, foot + along, foot + along * 0.62 - side * 0.60, foot - side])
			draw_colored_polygon(shape, Color.WHITE)
			shape.append(shape[0])
			draw_polyline(shape, Color.WHITE, GRAIN, true)                  # (its edge fades over one spot of the small picture: then it is straight in the large one)


## Chips of rock that fly up where the ground bursts.
func _chips() -> void:
	var small: Array = (_sorts["slab"] as Array) + (_sorts["splinter"] as Array)
	for i in 30:
		var u := maxf(_rng.randf_range(-0.3, 0.95), 0.0)
		var right := _rng.randf_range(-0.8, 0.8) * half(u)
		var ahead := float(_book["begins"]) + u * float(_book["long"])
		if ahead > _free_at(right, ahead):
			continue
		var its: Dictionary = _book["rocks"][small[_rng.randi() % small.size()]]
		var s := _picture(its, _mats[1])
		s.offset = -Vector2(its["rect"][2], its["rect"][3]) * 0.5
		s.scale = Vector2.ONE * _rng.randf_range(0.18, 0.42)
		s.position = ground(right, ahead)
		s.self_modulate = Color((7.0 * pow(u, 0.8) + 0.3) / 256.0, -_rng.randf_range(16.0, 26.0), _rng.randf_range(5.0, 9.5) / 16.0, _rng.randf_range(0.05, 1.0))
		add_child(s)


# --- it happens ------------------------------------------------------------------------------------------------------------------------------

## His fists are down: two frames later the ground bursts.
func burst() -> void:
	if not _aimed or _burst:
		return
	while _stage < 4:
		_get_ready()
	_burst = true
	visible = true
	now = float(_book["land"])


func is_open() -> bool:
	return _burst


## Is nothing solid in the way so many metres ahead?
func is_free(ahead: float) -> bool:
	return ahead / SIZE < float(lanes[2])


func _process(delta: float) -> void:
	if not _aimed:
		for i in mini(AT_ONCE, _book["spikes"].size() - rocks.size()):
			_make(rocks.size())
		return
	if _stage < 4:
		_get_ready()
	if not _burst:
		return
	var was := now
	now += delta * 30.0
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("now", now)
	if was < 0.0 and now >= 0.0:
		Sound.at("golem_spikes", self)
		_dust(0.0)
	if was < 4.0 and now >= 4.0:
		_dust(0.55)
	if was < 7.0 and now >= 7.0:
		_dust(1.0)
	if now > 20.0:                                              # while it stands the pieces are made that it will break into, a few in every frame
		for i in mini(3, _to_break.size()):
			_split(_to_break.pop_back())
	if not _crumbled and now >= 70.0:
		_crumbled = true
		Sound.at("golem_crumble", self)
	if was < 76.0 and now >= 76.0:
		_dust(0.15)
	if was < 84.0 and now >= 84.0:
		_dust(0.6)
	if was < 92.0 and now >= 92.0:
		_dust(1.0)
	if _vp:
		var moves := now < 14.0 or now > 70.0
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if moves else SubViewport.UPDATE_DISABLED
		if moves:
			_shade.queue_redraw()
	_show_hidden()
	if now > _last + 4.0:
		queue_free()


# --- whoever stands behind a rock ------------------------------------------------------------------------------------------------------------

## The rocks stay solid, and whoever is hidden shows as a thin outline on them, as behind
## the mammoth (Cover). Lofi first, then the enemies near him, as far as the lines last.
func _show_hidden() -> void:
	var used := 0
	if now > 5.0 and now < 88.0:
		var all: Array = [get_tree().get_first_node_in_group("player")]
		for e: Node in get_tree().get_nodes_in_group("enemies"):
			if e is Node2D and (e as Node2D).global_position.distance_squared_to(global_position) < 1.8e6:
				all.append(e)
		for who: Variant in all:
			var body := SeeThrough.body_of(who) if who else null
			if body == null or used >= LINES:
				continue
			var box := body.get_global_transform() * body.get_rect()
			box = box.grow_individual(-box.size.x * 0.3, -box.size.y * 0.2, -box.size.x * 0.3, -box.size.y * 0.1)      # (the edges of a drawing are empty)
			var y := (who as Node2D).global_position.y
			for r: Array in _tall:
				var s: Sprite2D = r[0]
				if used < LINES and s.global_position.y > y and now < float(r[1][8]) and (r[4] as Rect2).intersects(box):
					var line := _line(used)
					used += 1
					if line.get_parent() != s:
						line.reparent(s, false)
					SeeThrough.copy_drawing(line, body)
					Cover.lay(line, s, 1.0)
					line.visible = true
	for i in range(used, _lines.size()):
		(_lines[i] as Sprite2D).visible = false


func _line(i: int) -> Sprite2D:
	while _lines.size() <= i:
		var s := Sprite2D.new()
		s.name = "Outline"
		s.region_enabled = true
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/fx/xray_outline.gdshader")
		s.material = m
		add_child(s)
		_lines.append(s)
	return _lines[i]


func _dust(u: float) -> void:
	var ahead := float(_book["begins"]) + u * float(_book["long"])
	for side: float in [-0.75, 0.0, 0.75]:
		var right := side * half(u)
		if ahead < _free_at(right, ahead):
			Fx.dust(world, global_position + ground(right, ahead) + Vector2(0, 6), Vector2(ground(side, 0.4).x, -30.0).normalized() * 1.5, 3, 3.0, 0.6)


## The pieces of a rock: they hang on it (so they lie where it stands, behind and before the same things) and wait for their moment.
func _split(r: Array) -> void:
	var s: Sprite2D = r[0]
	var parts: Array = r[2]["parts"]
	for k in parts.size():
		var its: Dictionary = parts[k]
		var mid := Vector2(its["mid"][0], its["mid"][1])
		var p := _picture(its, _mats[1])
		p.position = mid
		p.offset -= mid
		p.self_modulate = Color((float(r[1][8]) + 1.4) / 256.0, floorf(float(r[3])) + 1.4 * (parts.size() - 1 - k) / 16.0, maxf(-s.transform.basis_xform(mid).y, 1.0) / 1024.0, _rng.randf_range(0.05, 1.0))
		s.add_child(p)
