extends Node2D
## An arctic fox. It trots along the bank, sniffs, listens, pounces into the snow, and runs when Lofi comes near. It never bites back, so it is the easy
## way to a level: one blow is enough, but he has to catch it first. A sprint does; and it tires soon. It never sets foot on the ice, so it can't go down
## with it either, and never runs through anything solid. Its drawings: art_3d/fox_moves.py. (No class_name: wildlife.gd preloads it.)

signal died(who: Node2D, by_slam: bool)

enum S { LOOK, TROT, POUNCE, RUN, HELD, DEAD }

const WHO := "arctic_fox"
const ISO := 0.5
const PX := BeastView.PX_PER_M
const ELSE := {"pounce": "idle", "run": "trot", "trot": "idle", "fall": "idle"}
const AFRAID := 330.0                          ## floor px from Lofi: it runs ...
const SAFE := 760.0                            ## ... until it is so far away
const TROTS := 215.0                           ## floor px/s
const RUNS := 540.0                            ## (he runs 470 and sprints 611)
const TIRED := 390.0                           ## ... and after so many seconds of it no faster than this,
const LASTS := 2.6                             ## until it has had a rest
const APART := 620.0                           ## floor px it keeps from any other fox: they live alone
const THIN := 16.0                             ## px round it that have to be free

var state := S.LOOK
var hp := 1                                    ## one blow
var max_hp := 1
var small := 0.56                              ## how big it is beside a wolf (Vines: how far they go round it)
var hurtbox: Area2D
var home := Vector2.INF
var roam := 900.0                              ## px from its place that it goes at most
var bank := 420.0                              ## px from the ice at most, where there is ice near it
var ice: Array[PackedVector2Array] = []        ## where it never goes (wildlife.gd: every lake and pond)
var netted := false                            ## it lives in the open land, where the net of spots knows the ground (Ways)
var view: BeastView                            ## null while it isn't drawn (tests)

var _t := 0.0
var _for := 1.0
var _goal := Vector2.INF
var _yaw := 0.0
var _speed := 0.0
var _look_t := 0.0
var _dived := false
var _shore := false                            ## it lives by the ice
var _ran := 0.0                                ## seconds it has been running
var _held := 0.0
var _slide := Vector2.ZERO                     ## floor px/s: the blow throws it over
var _face := Vector2.RIGHT                     ## which way it faces on the screen


func _ready() -> void:
	if not home.is_finite():
		home = global_position
	_shore = not ice.is_empty() and _off(home) < bank + 80.0
	_yaw = randf() * TAU
	modulate.a = 0.0
	add_to_group("foxes")
	add_to_group("enemies")                    # his blade, his vines and the outline behind rocks find it; it has no target, so nobody waits for it
	hurtbox = Area2D.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = 64               # enemy_hurtbox: Lofi's hitbox finds it
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	var c := CollisionShape2D.new()
	c.shape = RectangleShape2D.new()
	(c.shape as RectangleShape2D).size = Vector2(130, 84)
	c.position = Vector2(0, -34)
	hurtbox.add_child(c)
	add_child(hurtbox)
	if FileAccess.file_exists("res://art/characters/%s/%s.json" % [WHO, WHO]):
		view = BeastView.new()
		view.who = WHO
		add_child(view)
	_for = randf_range(0.5, 3.0)


func _physics_process(delta: float) -> void:
	modulate.a = move_toward(modulate.a, 1.0, delta / 0.5)
	CastShadow.in_shade(self, delta)
	_t += delta
	if state == S.DEAD:
		_fall(delta)
		return
	if state == S.HELD:
		_loop("idle", delta)
		if _t >= _held:
			_go(S.LOOK)
			_for = 0.1
		return
	_look_t -= delta
	_ran = _ran + delta if state == S.RUN else maxf(_ran - delta * 0.6, 0.0)
	var lofi := get_tree().get_first_node_in_group("player") as Node2D
	var far := _floor(lofi.global_position - global_position).length() if lofi else INF
	if _look_t <= 0.0 and far < (AFRAID if state != S.RUN else SAFE) and (state != S.RUN or _headed_for(lofi.global_position)):
		_look_t = 0.25
		_run_from(lofi.global_position)
	match state:
		S.LOOK:
			_speed = 0.0
			_loop("idle", delta)
			if _t >= _for:
				_what_next()
		S.TROT, S.RUN:
			_along(delta, far)
		S.POUNCE:
			_pounce(delta)
	_face = _screen(Vector2.from_angle(_yaw)).normalized()
	if view:
		view.face(_face)


# --- his blows ----------------------------------------------------------------------------------------------------------

func take_hit(damage: int, from_position: Vector2, direction: Vector2) -> void:
	if state == S.DEAD:
		return
	hp = 0
	var push := _floor(direction if direction != Vector2.ZERO else global_position - from_position).normalized()
	_slide = Vector2.ZERO if state == S.HELD else push * (560.0 if damage >= 3 else 400.0)
	Sound.at("hit", self)
	Sound.at("wolf_hurt", self, 0.7, 1.75, 0.08)
	_go(S.DEAD)
	hurtbox.set_deferred("monitorable", false)
	remove_from_group("foxes")
	remove_from_group("enemies")
	died.emit(self, damage >= 3)
	get_tree().call_group("player", "on_enemy_beaten")


## Lofi's vines have wrapped around it (Vines).
func hold(seconds: float) -> void:
	if state == S.DEAD:
		return
	_held = seconds
	_speed = 0.0
	_go(S.HELD)


## Lofi's tornado carries it round (Tornado). Its first blow is enough.
func whirl(seconds: float) -> void:
	hold(seconds)


## Over it goes, and there it lies until he rests (wildlife.gd): a picture on the ground that everyone walks over, and it costs nothing any more.
func _fall(delta: float) -> void:
	_slide = _slide.move_toward(Vector2.ZERO, 1300.0 * delta)
	var on := global_position + _screen(_slide) * delta
	if _slide != Vector2.ZERO and _free(global_position, on):
		global_position = on
	var secs := 0.0
	if view:
		view.play(_drawn("fall"))
		if view.move == "fall":
			view.at(_t)
			secs = float(view.about("fall")["seconds"])
	if _t > secs + 0.4 and _slide == Vector2.ZERO:
		z_index = -1
		modulate.a = 1.0
		hurtbox.queue_free()
		set_physics_process(false)


func _what_next() -> void:
	if randf() < 0.22:
		_dived = false
		_go(S.POUNCE)
		return
	_goal = _spot(260.0, 680.0, func(p: Vector2) -> float: return randf() + 0.8 * Vector2.from_angle(_yaw).dot(_floor(p - global_position).normalized()))
	if _goal.is_finite():
		_go(S.TROT)
	else:
		_go(S.LOOK)
		_for = randf_range(0.4, 1.2)


func _along(delta: float, far: float) -> void:
	var way := _floor(_goal - global_position)
	var fast := state == S.RUN
	_speed = move_toward(_speed, (RUNS if _ran < LASTS else TIRED) if fast else TROTS, (2600.0 if fast else 700.0) * delta)
	var on := _speed * delta
	_yaw = rotate_toward(_yaw, way.angle(), (13.0 if fast else 6.0) * delta)
	if on >= way.length():
		global_position = _goal
		if fast and far < SAFE:
			_look_t = 0.0                      # on, to the next spot, at the next step
			_go(S.LOOK)
			_for = 0.15
			return
		_go(S.LOOK)
		_for = randf_range(0.8, 3.0)
		return
	global_position += _screen(way.normalized()) * on      # (the whole way was looked at before it set off)
	if fast and int(_t * 9.0) != int((_t - delta) * 9.0):
		Fx.dust(get_parent(), global_position, _screen(-way.normalized()), 1, 0.7, 0.3)
	_loop("run" if fast else "trot", delta, _speed)


## Listens, jumps high, and dives nose first into the snow.
func _pounce(delta: float) -> void:
	var secs := float(view.about("pounce")["seconds"]) if view and view.has("pounce") else 1.27
	var a := Mammoth.path_of(view, "pounce", _t - delta)
	var b := Mammoth.path_of(view, "pounce", _t)
	if not is_nan(a) and not is_nan(b):
		var on := _screen(Vector2.from_angle(_yaw)) * (b - a)
		if _free(global_position, global_position + on * 2.0):
			global_position += on
	if view:
		view.play(_drawn("pounce"))
		if view.move == "pounce":
			view.at(_t)
		else:
			view.advance(delta)
	if not _dived and _t > secs * 0.62:
		_dived = true
		Fx.dust(get_parent(), global_position + _screen(Vector2.from_angle(_yaw)) * 30.0, Vector2.ZERO, 5, 1.0, 0.45)
	if _t >= secs:
		_go(S.LOOK)
		_for = randf_range(1.0, 3.0)


func _run_from(who: Vector2) -> void:
	var here := global_position
	var from_him := _floor(here - who).normalized()
	var to := _spot(380.0, 900.0, func(p: Vector2) -> float:
		return _floor(p - who).length() / 900.0 + _floor(p - here).normalized().dot(from_him) - 2.0 * maxf(0.0, _floor(p - here).normalized().dot(-from_him) - 0.3), false)
	if to.is_finite():
		_goal = to
		_go(S.RUN)


## Does it run towards him? (Then it thinks again: he has cut it off.)
func _headed_for(who: Vector2) -> bool:
	return _goal.is_finite() and _floor(_goal - who).length() < AFRAID * 0.8


# --- where it can go -----------------------------------------------------------------------------------------------------

## The best spot (`worth` says how good one is) that it can run to from here in one line; INF = none.
func _spot(least: float, most: float, worth: Callable, at_home := true) -> Vector2:
	var best := Vector2.INF
	var good := -INF
	var luck := randf() * TAU
	for k in 36:
		var p := global_position + _screen(Vector2.from_angle(luck + TAU * k / 18.0) * (randf_range(least, most) if k < 18 else least * randf_range(0.35, 0.9)))
		if at_home and (p.distance_to(home) > roam and p.distance_to(home) > global_position.distance_to(home) or not _by_the_bank(p) or _anothers(p)):
			continue
		var w: float = worth.call(p)
		if w > good and _free(global_position, p):
			good = w
			best = p
	return best


## Near enough to the ice, if it lives by a lake (or nearer than it is now). The others may go anywhere round their place.
func _by_the_bank(p: Vector2) -> bool:
	if ice.is_empty() or not _shore:
		return true
	return _off(p) < bank or _off(p) < _off(global_position)


## Another fox lives there: not its place. (Unless this one is that near already; then anywhere further off will do.)
func _anothers(p: Vector2) -> bool:
	for o: Node2D in get_tree().get_nodes_in_group("foxes"):
		if o != self:
			var off := _floor(p - o.global_position).length()
			if off < APART and off < _floor(global_position - o.global_position).length():
				return true
	return false


func _off(p: Vector2) -> float:
	var best := INF
	for edge in ice:
		for i in edge.size():
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, edge[i], edge[(i + 1) % edge.size()])))
	return best


## Nothing solid between here and there, no ice, and the net knows the spot.
func _free(from: Vector2, to: Vector2) -> bool:
	if netted:
		var known := Ways.free_near(to)
		if not known.is_finite() or known.distance_to(to) > 70.0:
			return false
	for edge in ice:
		if Geometry2D.is_point_in_polygon(to, edge) or not Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([from, to]), edge).is_empty():
			return false
	# clear_way looks past whatever it touches at the start: so it never stops right against something, and no edge lies across its way
	var space := get_world_2d().direct_space_state
	var room := PhysicsShapeQueryParameters2D.new()
	room.shape = CircleShape2D.new()
	(room.shape as CircleShape2D).radius = THIN + 4.0
	room.collision_mask = 1
	room.transform = Transform2D(0.0, to)
	return space.intersect_shape(room, 1).is_empty() and space.intersect_ray(PhysicsRayQueryParameters2D.create(from, to, 1)).is_empty() \
		and Ground.clear_way(space, from, to, THIN, 2.0)


# --- small things --------------------------------------------------------------------------------------------------------

func _go(s: S) -> void:
	state = s
	_t = 0.0


func _drawn(m: String) -> String:
	while not view.has(m) and ELSE.has(m):
		m = ELSE[m]
	return m


func _loop(m: String, delta: float, speed := 0.0) -> void:
	if view:
		view.play(_drawn(m))
		view.advance(delta, speed)


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / ISO)


static func _screen(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y * ISO)
