extends Node2D
## An arctic fox. It trots along the bank, sniffs, listens, pounces into the snow, and runs when Lofi comes near.
## Nobody can hurt it. It never sets foot on the ice, so it can't go down with it either, and never runs through anything solid.
## The moves are Astra's (art_3d/astra/level1_creatures, part C); until they are drawn wildlife.gd puts none there. (No class_name: wildlife.gd preloads it.)

enum S { LOOK, TROT, POUNCE, RUN }

const WHO := "arctic_fox"
const ISO := 0.5
const PX := BeastView.PX_PER_M
const ELSE := {"pounce": "idle", "run": "trot", "trot": "idle"}
const AFRAID := 430.0                          ## floor px from Lofi: it runs ...
const SAFE := 820.0                            ## ... until it is so far away
const TROTS := 215.0                           ## floor px/s
const RUNS := 700.0                            ## (his sprint: 611)
const THIN := 16.0                             ## px round it that have to be free

var state := S.LOOK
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


func _ready() -> void:
	if not home.is_finite():
		home = global_position
	_yaw = randf() * TAU
	modulate.a = 0.0
	if FileAccess.file_exists("res://art/characters/%s/%s.json" % [WHO, WHO]):
		view = BeastView.new()
		view.who = WHO
		add_child(view)
	_for = randf_range(0.5, 3.0)


func _physics_process(delta: float) -> void:
	modulate.a = move_toward(modulate.a, 1.0, delta / 0.5)
	CastShadow.in_shade(self, delta)
	_t += delta
	_look_t -= delta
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
	if view:
		view.face(_screen(Vector2.from_angle(_yaw)))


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
	_speed = move_toward(_speed, RUNS if fast else TROTS, (2600.0 if fast else 700.0) * delta)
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
		if at_home and (p.distance_to(home) > roam and p.distance_to(home) > global_position.distance_to(home) or not _by_the_bank(p)):
			continue
		var w: float = worth.call(p)
		if w > good and _free(global_position, p):
			good = w
			best = p
	return best


## Near enough to the ice, where it lives by a lake (or nearer than it is now).
func _by_the_bank(p: Vector2) -> bool:
	if ice.is_empty():
		return true
	return _off(p) < bank or _off(p) < _off(global_position)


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
	return Ground.clear_way(get_world_2d().direct_space_state, from, to, THIN, 2.0)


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
