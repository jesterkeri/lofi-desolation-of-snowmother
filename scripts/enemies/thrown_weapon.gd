extends Node2D
## A hunter's weapon on its own: the spear he throws, or what he lets go of when he is knocked off his feet. A thrown one goes straight on, a little past the one it was meant
## for, and sticks in the ground; one can see it coming, step aside or roll under it. Drawn like the ones in the mammoth's scene (art_3d/spear_picture.py: level, the point to
## the right), turned and shortened the way a stick looks from up here. (No class_name: hunter_mob.gd preloads it.)

const PICS := {"spear": "res://art/fx/hunter_spear.png", "club": "res://art/fx/hunter_club.png"}
const PPM := 192.0                      ## pixels a metre in those pictures
const PX := BeastView.PX_PER_M
const SPEED := 1080.0                   ## floor px/s
const PAST := 250.0                     ## floor px behind the one it was meant for: there it comes down
const TIP := 0.95 * PX                  ## from its middle to its point
const WIDE := 40.0                      ## floor px to both sides of its line where it still hits him
const CHEST := 0.82                     ## metres: its middle when the point is at Lofi (that is a little lower)
const LIES := 6.0                       ## seconds a thrown one stays

var _way := Vector2.RIGHT               ## where it points, on the floor
var _high := 1.55                       ## metres over the ground
var _up := 0.0                          ## how steeply up it points (metres a metre)
var _pic: Sprite2D
var _shade: Sprite2D
var _what := "spear"
var _damage := 0
var _whom: Node2D
var _flies := false
var _gone := 0.0                        ## floor px it has flown
var _far := 0.0                         ## ... and to the one it is meant for
var _whose: Node2D                      ## who dropped it: it goes when he goes


## Out of his hand, at this spot (px).
static func throw_from(him: Node2D, what: String, at: Vector2, hurts: int, whom: Node2D) -> Node2D:
	var w = _new(him, what)
	var to := YetiMob._floor(at - w.position)
	w._way = to.normalized() if to.length() > 1.0 else YetiMob._floor(him._face).normalized()
	w.position += YetiMob._screen(w._way) * 70.0
	w._far = maxf(to.length() - 70.0, 60.0)
	w._damage = hurts
	w._whom = whom
	w._flies = true
	him.get_parent().add_child(w)
	return w


## He lets go of it: it tumbles off to that side and stays with him.
static func drop_from(him: Node2D, what: String, way: Vector2, far: float, high: float) -> Node2D:
	var w = _new(him, what)
	w._whose = him
	w._way = YetiMob._floor(him._face).normalized()
	w._high = high
	him.get_parent().add_child(w)
	var from: Vector2 = w.position
	var was: Vector2 = w._way
	var turned := was.rotated(randf_range(-1.1, 1.1))
	var tw: Tween = w.create_tween()
	tw.tween_method(func(k: float) -> void:
		w.global_position = from + YetiMob._screen(way) * far * k
		w._high = lerpf(high, 0.04, k * k) + 0.5 * k * (1.0 - k)
		w._way = was.slerp(turned, k).normalized()
		w._draw_it(), 0.0, 1.0, 0.45)
	tw.tween_callback(func() -> void:
		w.z_index = -1
		Fx.dust(w.get_parent(), w.global_position, Vector2.ZERO, 2, 0.8, 0.35))
	return w


static func _new(him: Node2D, what: String) -> Node2D:
	var w = new()
	w.name = "Weapon"
	w._what = what
	w.position = him.global_position
	return w


func _ready() -> void:
	_shade = _part()
	_shade.material = CastShadow.material_for("sprite")
	_shade.z_as_relative = false
	_shade.z_index = -1
	_pic = _part()
	_draw_it()


func _part() -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = load(PICS[_what])
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(s)
	return s


func _draw_it() -> void:
	var flat := 1.0 / sqrt(1.0 + _up * _up)                         # of a metre of it: so much along the floor, so much upwards
	var rise := _up * flat
	var on_floor := Vector2(_way.x, _way.y * 0.5) * flat
	_lay(_pic, on_floor - Vector2(0, rise * 0.866), Vector2(0, -_high * PX * 0.866))
	_lay(_shade, on_floor + CastShadow.slide(1.0) * rise * 0.866, CastShadow.slide(_high * PX * 0.866))      # its shadow meets it where it touches the ground


func _lay(s: Sprite2D, seen: Vector2, at: Vector2) -> void:
	s.position = at
	s.rotation = seen.angle()
	s.scale = Vector2(maxf(seen.length(), 0.25), -1.0 if seen.x < 0.0 else 1.0) * PX / PPM


func _physics_process(delta: float) -> void:
	if not _flies:
		if _what != "" and _whose != null:                          # it fades with him, and goes when he goes
			if not is_instance_valid(_whose) or _whose.is_queued_for_deletion():
				queue_free()
			else:
				modulate.a = (_whose.get("look") as Node2D).modulate.a
		return
	var was := global_position
	var step := SPEED * delta
	_gone += step
	global_position += YetiMob._screen(_way) * step
	# from his shoulder to Lofi's chest (its point is there first), and on down into the ground
	var near := maxf(_far - TIP, 30.0)
	var k := _gone / near
	var high := lerpf(1.55, CHEST, k) + 0.5 * k * (1.0 - k) if k <= 1.0 else CHEST * (1.0 - pow((_gone - near) / (PAST + _far - near), 1.4))
	_up = clampf((high - _high) * PX / step, -0.9, 0.6)
	_high = high
	_draw_it()
	var there: Array = Golem.side(get_tree()) if _whom else []       # whoever of the two is in its way
	if _whom and is_instance_valid(_whom) and not there.has(_whom):
		there.append(_whom)
	for v: Node2D in there:
		if int(v.get("state")) == Lofi.State.DEAD or bool(v.get("invincible")) or _high >= 1.45:
			continue
		var to := YetiMob._floor(v.global_position - was)
		var along := to.dot(_way)
		if along > TIP - 30.0 - step and along < TIP + step and absf(to.cross(_way)) < (WIDE if v is Lofi else WIDE * 1.5):
			v.call("take_hit", _damage, was, YetiMob._screen(_way))
			Sound.at("yeti_hit", self, 0.9, 1.35)
			_flies = false
			_stay(0.0, 0.25)
			return
	var ahead := PhysicsRayQueryParameters2D.create(was + Ground.FEET, global_position + YetiMob._screen(_way) * TIP * 0.8 + Ground.FEET, 1)
	var wall := not get_world_2d().direct_space_state.intersect_ray(ahead).is_empty()
	if wall or _gone >= _far + PAST:
		_flies = false
		_high = maxf(_high, 0.42)
		_up = -0.55 if not wall else -0.1
		_draw_it()
		Sound.at("dummy", self, 0.6, 1.3)
		Fx.dust(get_parent(), global_position + YetiMob._screen(_way) * TIP * 0.8, Vector2.ZERO, 3, 1.0, 0.4)
		_stay(LIES, 0.6)


func _stay(seconds: float, fades: float) -> void:
	var tw := create_tween()
	tw.tween_interval(maxf(seconds, 0.01))
	tw.tween_property(self, "modulate:a", 0.0, fades)
	tw.tween_callback(queue_free)
