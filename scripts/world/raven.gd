extends Node2D
## A raven. It crosses the sky over the open land, beating its wings and gliding, with its shadow on the ground
## below; now and then it comes down, pecks at the snow, and is off again when Lofi gets near. Nobody can hurt it.
## This node is the spot on the ground under it: the bird is drawn above it, its shadow where the light throws it.
## The moves are Astra's (art_3d/astra/level1_creatures, part C); until they are drawn wildlife.gd lets none fly. (No class_name: wildlife.gd preloads it.)

enum S { CROSS, DOWN, SIT, UP }

const WHO := "raven"
const ISO := 0.5
const PX := BeastView.PX_PER_M
const ELSE := {"glide": "fly", "takeoff": "fly", "perch": "fly", "idle": "fly"}
const FLIES := 520.0                           ## floor px/s
const AFRAID := 340.0                          ## floor px from Lofi: it is off
const GONE := 2300.0                           ## px from Lofi: out of everybody's sight

var state := S.CROSS
var over := 3.6                                ## metres above the ground when it crosses
var land := Vector2.INF                        ## where it means to come down; INF = it only flies over
var sits := 12.0                               ## seconds it stays there
var high := 3.6                                ## metres above the ground now
var view: BeastView                            ## null while it isn't drawn (tests)

var _t := 0.0
var _yaw := 0.0
var _speed := FLIES
var _glides := false
var _change := 1.5                             ## seconds until it beats its wings again, or stops
var _bend := 0.0


## Which way it goes, on the floor.
func off(way: Vector2) -> void:
	_yaw = way.angle()


func _ready() -> void:
	high = over
	_bend = randf_range(-0.05, 0.05)
	if FileAccess.file_exists("res://art/characters/%s/%s.json" % [WHO, WHO]):
		view = BeastView.new()
		view.who = WHO
		add_child(view)
		view.play(_drawn("fly"))
	_lift()


func _physics_process(delta: float) -> void:
	_t += delta
	var lofi := get_tree().get_first_node_in_group("player") as Node2D
	var far := _floor(lofi.global_position - global_position).length() if lofi else INF
	match state:
		S.CROSS:
			_wings(delta)
			_yaw += _bend * delta
			high = move_toward(high, over, 1.2 * delta)
			if land.is_finite():
				var to := _floor(land - global_position)
				_yaw = rotate_toward(_yaw, to.angle(), 1.6 * delta)
				if to.length() < 900.0:
					_go(S.DOWN)
			_fly(delta)
		S.DOWN:
			var to := _floor(land - global_position)
			var k := clampf(to.length() / 900.0, 0.0, 1.0)
			if k < 0.6 and lofi and _floor(lofi.global_position - land).length() < AFRAID:      # he stands there
				_up(lofi)
			else:
				_yaw = to.angle() if to.length() > 1.0 else _yaw
				_speed = lerpf(130.0, FLIES, smoothstep(0.0, 0.6, k))
				high = minf(high, over * smoothstep(0.0, 1.0, k))
				_loop("glide" if k > 0.16 else "fly", delta)
				if to.length() <= _speed * delta + 2.0:
					global_position = land
					high = 0.0
					_go(S.SIT)
					Fx.dust(get_parent(), global_position, Vector2.ZERO, 2, 0.6, 0.3)
				else:
					_fly(delta)
		S.SIT:
			_loop("perch", delta)
			if far < AFRAID or _t > sits:
				_up(lofi)
		S.UP:
			_climb(delta)
	_lift()
	CastShadow.in_shade(self, delta) if high < 0.5 else set("modulate", modulate.lerp(Color.WHITE, minf(4.0 * delta, 1.0)))
	if lofi and state != S.SIT and state != S.DOWN and lofi.global_position.distance_to(global_position) > GONE and _t > 1.0:
		queue_free()


## Beats its wings for a while, then glides for a while.
func _wings(delta: float) -> void:
	_change -= delta
	if _change <= 0.0:
		_glides = not _glides
		_change = randf_range(1.2, 2.6) if _glides else randf_range(1.6, 3.4)
	_speed = move_toward(_speed, FLIES * (0.94 if _glides else 1.06), 90.0 * delta)
	_loop("glide" if _glides else "fly", delta)


func _fly(delta: float) -> void:
	global_position += _screen(Vector2.from_angle(_yaw)) * _speed * delta


## Up, and away from him.
func _up(lofi: Node2D) -> void:
	if lofi:
		_yaw = _floor(global_position - lofi.global_position).angle() + randf_range(-0.6, 0.6)
	land = Vector2.INF
	_speed = 60.0
	_go(S.UP)
	Fx.dust(get_parent(), global_position, Vector2.ZERO, 2, 0.6, 0.3)


func _climb(delta: float) -> void:
	var secs := float(view.about("takeoff")["seconds"]) if view and view.has("takeoff") else 0.73
	if _t < secs and high < 1.5:
		if view:
			view.play(_drawn("takeoff"))
			if view.move == "takeoff":
				view.at(_t)
			else:
				view.advance(delta)
	else:
		_loop("fly", delta)
	var on := clampf(_t / secs, 0.0, 1.0)      # it crouches first
	_speed = move_toward(_speed, FLIES * 1.15, 900.0 * delta * on)
	high = minf(high + (0.4 + 2.2 * on) * delta * on, over)
	_fly(delta)
	if high >= over:
		_go(S.CROSS)


## The bird up there, its shadow down here (the light: CastShadow). In the air it is above everything, on the ground it stands among the others.
func _lift() -> void:
	if view == null:
		return
	var up := high * PX * 0.866
	view._body.position = Vector2(0, -up)
	view._shade.position = CastShadow.slide(up)
	view._body.z_index = 30 if high > 0.6 else 0
	view.face(_screen(Vector2.from_angle(_yaw)))


func _go(s: S) -> void:
	state = s
	_t = 0.0


func _drawn(m: String) -> String:
	while not view.has(m) and ELSE.has(m):
		if m == "fly":
			break
		m = ELSE[m]
	return m


func _loop(m: String, delta: float) -> void:
	if view:
		view.play(_drawn(m))
		view.advance(delta)


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / ISO)


static func _screen(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y * ISO)
