extends CharacterBody2D
## A giant elk. Two or three of them graze between the rock spires, calm and proud, and Lofi can
## walk right past. Strike one and it turns on him: it warns, runs at him with its antlers down, throws them up, runs on, comes round, and again; the others run away. Only one
## fights at a time: whoever else his blade meets meanwhile (one swing reaches two of them) runs too. It is
## 2 m at the shoulder and takes far more than a yeti. One gets out of its way and strikes while it stands and gets its breath back; a run that ends in the rocks dazes it.
## When he is far away, or he has fallen, it lets him be and grazes again. The vines don't hold it, their thorns only hurt it (prick).
## The moves are Astra's (art_3d/astra/level1_creatures, part C); until they are drawn wildlife.gd puts none of them there. (No class_name: wildlife.gd preloads it.)

signal died(who: Node2D, by_slam: bool)
signal angered(who: Node2D)                    ## Lofi has struck it

enum S { GRAZE, WALK, FLEE, WARN, CHARGE, GORE, BRAKE, OPEN, AWAY, STALK, FLINCH, DEAD, WHIRLED }

const WHO := "giant_elk"
const ISO := 0.5
const PX := BeastView.PX_PER_M
## Measured on the model at 2.0 m to the shoulder (floor px). ANTLERS: look again when Astra's charge is drawn (art_3d/weapon_reach.py).
const LONG := 0.95 * PX                        ## from its middle to its chest, and to its rump
const WIDE := 0.48 * PX                        ## to its side
const ANTLERS := 2.35 * PX                     ## to the points of its antlers
const SPREAD := 1.05 * PX                      ## to both sides, that they catch him (they are 3.3 m wide; right at the edge he gets away with it)
const MOVES := {                               ## Astra's lengths, for as long as nothing is drawn
	"warn": {"seconds": 1.133}, "gore": {"seconds": 0.8, "strike": [0.3, 0.42]}, "flinch": {"seconds": 0.467}, "fall": {"seconds": 1.667}}
const ELSE := {"graze": "idle", "warn": "idle", "charge": "run", "run": "walk", "gore": "charge", "flinch": "idle", "fall": "idle"}      ## not drawn yet: the nearest one

@export var max_hp := 22
@export var gore_damage := 24
@export var charge_damage := 16
@export var walk_speed := 130.0                ## floor px/s
@export var run_speed := 600.0
@export var charge_speed := 760.0              ## Lofi runs 470 and sprints 611
@export var roam := 260.0                      ## px round its place where it grazes
@export var lets_go := 1700.0                  ## floor px between them, or ...
@export var leash := 2600.0                    ## ... px from its place: it gives up

var state := S.GRAZE
var hp := 22
var target: Node2D                             ## Lofi, while it is angry
var home := Vector2.INF
var nerve := 1.0
var netted := false                            ## it lives in the open land, where the net of spots knows the ground (Ways)
var detour := Vector2.INF                      ## something solid stands between them: where to run first (Ways.show, by wildlife.gd)
var herd: Array = []                           ## the others (and this one): wildlife.gd
var stays := true                              ## beaten, it lies there until he rests
var coat := -1
var look: Node2D
var view: BeastView                            ## null while it isn't drawn (tests)
var hurtbox: Area2D

var _t := 0.0
var _clip := 0.0
var _for := 0.0                                ## how long this goes on
var _yaw := 0.0                                ## which way it faces, on the floor
var _dir := Vector2.RIGHT                      ## where the run goes, on the floor
var _speed := 0.0
var _ran := 0.0
var _goal := Vector2.INF
var _still := 0                                ## steps it hasn't got on, though it wants to
var _hit := false
var _flash := 0.0
var _pain := 0
var _steady := 0.0                             ## seconds in which no blow throws it off again
var _last_slam := false
var _far_t := 0.0
var _whirl := 0.0                              ## how long the tornado still has it (S.WHIRLED)
var _shy := false                              ## one of them was struck: it keeps away from him until he has rested
var _step_t := 0.0
var _scraped := 0
var _side: StaticBody2D
var _bodies: Array[CollisionShape2D] = []
var _hurts: Array[CollisionShape2D] = []


## As strong as this level makes it (Growth).
var kind := "elk"

func strengthen(foe: int) -> void:
	max_hp = Growth.foe_health(kind, max_hp, foe)
	gore_damage = Growth.foe_blow(kind, gore_damage, foe)
	charge_damage = Growth.foe_blow(kind, charge_damage, foe)
	nerve = Growth.nerve(foe)


func _ready() -> void:
	hp = max_hp
	if not home.is_finite():
		home = global_position
	_yaw = randf() * TAU
	collision_layer = 0
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var middle := CollisionShape2D.new()
	middle.shape = CircleShape2D.new()
	(middle.shape as CircleShape2D).radius = 52.0
	add_child(middle)
	_side = StaticBody2D.new()                 # what the others walk against: its whole length
	_side.name = "Side"
	_side.collision_layer = 4
	_side.collision_mask = 0
	add_child(_side)
	hurtbox = Area2D.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = 64
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	add_child(hurtbox)
	for i in 3:
		var c := CollisionShape2D.new()
		c.shape = CircleShape2D.new()
		(c.shape as CircleShape2D).radius = 50.0
		_side.add_child(c)
		_bodies.append(c)
		var h := CollisionShape2D.new()
		h.shape = CircleShape2D.new()
		(h.shape as CircleShape2D).radius = 84.0
		hurtbox.add_child(h)
		_hurts.append(h)
	look = Node2D.new()
	look.name = "Look"
	look.modulate.a = 0.0
	add_child(look)
	if FileAccess.file_exists("res://art/characters/%s/%s.json" % [WHO, WHO]):
		view = BeastView.new()
		view.who = WHO
		look.add_child(view)
		var cover := Cover.new()               # behind it Lofi shows as an outline
		cover.name = "Cover"
		cover.view = view
		add_child(cover)
	_for = randf_range(1.0, 6.0)
	_place()


func _physics_process(delta: float) -> void:
	CastShadow.in_shade(self, delta)
	look.modulate.a = move_toward(look.modulate.a, 1.0, delta / 0.5)
	_t += delta
	_steady -= delta
	_flash = maxf(_flash - delta / 0.15, 0.0)
	var to := _to()
	if angry() and _lets_him_be(to, delta):
		_calm_down()
	if angry() and Encounter.talking:          # somebody speaks to him: everybody waits
		_stand(delta)
		_after(delta)
		return
	match state:
		S.GRAZE:
			_graze(delta)
		S.WALK, S.FLEE, S.AWAY:
			_go_there(delta)
		S.STALK:
			_stalk(to, delta)
		S.WARN:
			_warn(to, delta)
		S.CHARGE:
			_charge(to, delta)
		S.GORE:
			_gore(to, delta)
		S.BRAKE:
			_speed = move_toward(_speed, 0.0, 1500.0 * delta)
			velocity = _screen(_dir) * _speed
			_feet(delta)
			_loop("run" if _speed > 240.0 else "walk", delta, _speed)
			if _speed <= 40.0:
				_breathe(0.75)
		S.OPEN:
			_stand(delta)
			if _t > _for * 0.6:
				_turn(to, 1.4, delta)
			if _t >= _for:
				_come_round(to)
		S.FLINCH:
			velocity = velocity.move_toward(Vector2.ZERO, 700.0 * delta)
			_once("flinch", delta)
			if _clip >= _secs("flinch"):
				_breathe(_for)
		S.WHIRLED:                                 # helpless in Lofi's tornado
			velocity = Vector2.ZERO
			_loop("idle", delta)
			if _t >= _whirl:
				if angry():
					_breathe(0.9)
				else:
					_rest_a_while()
		S.DEAD:
			velocity = velocity.move_toward(Vector2.ZERO, 500.0 * delta)
			_once("fall", delta)
			if _clip >= _secs("fall") + 0.3:
				_lie_still()
	_after(delta)


func _after(delta: float) -> void:
	var was := global_position
	Ground.step(self)
	var on := _floor(global_position - was).length()
	_still = _still + 1 if _floor(velocity).length() > 60.0 and on < 0.35 * _floor(velocity).length() * delta else 0
	_place()
	_show(delta)


# --- calm ----------------------------------------------------------------------------------------------------------------

func angry() -> bool:
	return target != null


## Scrapes and eats, looks round, and walks a few steps now and then. When he comes close it lifts its head and watches him go by.
func _graze(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 500.0 * delta)
	var lofi := _lofi()
	var near := _floor(lofi.global_position - global_position).length() if lofi else INF
	if _shy and near < 620.0 and lofi:
		flee(lofi.global_position)
		return
	if near < 330.0 and _for - _t < 1.0 and _for < 9.0:
		_for = _t + 1.0                        # (it doesn't walk off while he stands there)
		_loop("idle", delta)
		return
	_loop("graze" if int(_for * 10.0) % 3 != 0 and near > 330.0 else "idle", delta)
	if hp < max_hp and near > 900.0:
		hp = max_hp
	if _t < _for:
		return
	var there := _spot_near(home, roam) if global_position.distance_to(home) < roam * 1.6 or not _shy or near > 1500.0 else Vector2.INF
	if there.is_finite():
		_goal = there
		_go(S.WALK)
	else:
		_rest_a_while()


func _rest_a_while() -> void:
	_go(S.GRAZE)
	_for = randf_range(4.0, 9.0)


## To the spot it has chosen: at a walk, or as fast as it can.
func _go_there(delta: float) -> void:
	var way := _floor(_goal - global_position) if _goal.is_finite() else Vector2.ZERO
	var fast := state != S.WALK
	var lofi := _lofi()
	if not fast and lofi and _floor(lofi.global_position - global_position).length() < 330.0:      # he stands there: it waits
		_rest_a_while()
		return
	if way.length() < (70.0 if fast else 26.0) or _still > 20 or _t > (3.0 if fast else 9.0):
		match state:
			S.FLEE:
				if lofi and way.length() < 70.0 and _floor(lofi.global_position - global_position).length() < 760.0:      # still too close
					flee(lofi.global_position)
				else:
					_rest_a_while()
			S.AWAY:
				_go(S.STALK)
			_:
				_rest_a_while()
		return
	_turn(way, 5.0 if fast else 1.8, delta)
	var off := absf(_floor_dir().angle_to(way))
	var pace := (run_speed if fast else walk_speed) * clampf(1.25 - off * (0.45 if fast else 0.9), 0.25, 1.0)
	_speed = move_toward(_speed, pace, (1500.0 if fast else 300.0) * delta)
	velocity = _screen(way.normalized() if off < 0.35 else _floor_dir()) * _speed
	if fast:
		_feet(delta)
	_loop("run" if fast else "walk", delta, _speed)


## One of the others was struck, or he comes near it after that: off, as far as it can.
func flee(from: Vector2) -> void:
	if state == S.DEAD or angry():
		return
	_shy = true
	_goal = _somewhere(from, 700.0, 1150.0, func(p: Vector2) -> float: return _floor(p - from).length())
	if _goal.is_finite():
		_go(S.FLEE)
	else:
		_rest_a_while()


# --- angry ---------------------------------------------------------------------------------------------------------------

func anger(who: Node2D) -> void:
	if state == S.DEAD or who == null:
		return
	target = who
	add_to_group("enemies")                    # from now on his blade looks for it, the vines reach it, and he doesn't heal meanwhile
	_far_t = 0.0
	_steady = 1.2                              # (it isn't thrown off before it has even warned him)
	_clip = 0.0
	_scraped = 0
	_go(S.WARN)
	Sound.at("yeti_breath", self, 1.3, 0.62)
	angered.emit(self)


## He is far away, or down, or sits by a fire: nothing to be angry about any more.
func _lets_him_be(to: Vector2, delta: float) -> bool:
	if state == S.DEAD:
		return false
	if not is_instance_valid(target) or int(target.get("state")) == Lofi.State.DEAD or bool(target.get("resting")):
		return true
	_far_t = _far_t + delta if to.length() > lets_go else 0.0
	return _far_t > 1.5 or global_position.distance_to(home) > leash


func _calm_down() -> void:
	target = null
	remove_from_group("enemies")
	detour = Vector2.INF
	_pain = 0
	_goal = _spot_near(home, roam) if netted else home
	_go(S.WALK if _goal.is_finite() else S.GRAZE)
	_for = 2.0


## Out of its reach first, or round the rocks to him, and as soon as the way is free: the warning.
func _stalk(to: Vector2, delta: float) -> void:
	var way := _floor(detour - global_position) if detour.is_finite() else to
	if not detour.is_finite() and to.length() < 980.0:
		_turn(to, 3.6, delta)
		_speed = move_toward(_speed, 0.0, 1400.0 * delta)
		velocity = _screen(_floor_dir()) * _speed
		_loop("walk", delta, maxf(_speed, 90.0))
		if absf(_floor_dir().angle_to(to)) < 0.5:
			_clip = 0.0
			_scraped = 0
			_go(S.WARN)
			Sound.at("yeti_breath", self, 1.2, 0.66)
		return
	_turn(way, 3.6, delta)
	_speed = move_toward(_speed, run_speed * 0.9, 1300.0 * delta)
	velocity = _screen(way.normalized() if absf(_floor_dir().angle_to(way)) < 0.35 else _floor_dir()) * _speed
	_feet(delta)
	_loop("run", delta, _speed)


## Head low, a hoof scrapes twice, and it follows him with its antlers until just before it sets off.
func _warn(to: Vector2, delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
	_clip += delta * clampf(nerve, 0.85, 1.15)
	var long := _secs("warn")
	if _clip < long - 0.18:
		_turn(to, 3.4, delta)
	_still_of("warn")
	if _clip > long * [0.3, 0.6, 9.0][_scraped]:
		_scraped += 1
		Fx.dust(get_parent(), global_position + _screen(_floor_dir() * LONG), _screen(-_floor_dir()), 5, 1.6, 0.45)
		Sound.at("step_snow", self, 1.3, 0.6)
	if _clip >= long:
		_dir = _floor_dir()
		_speed = 260.0
		_ran = 0.0
		_hit = false
		_go(S.CHARGE)
		Sound.at("yeti_roar", self, 0.8, 0.7)


## Straight at him, bending its way only a little: a roll or a flash step in time, and it runs past. (The antlers are too wide for a few steps.)
func _charge(to: Vector2, delta: float) -> void:
	_speed = move_toward(_speed, charge_speed, 1900.0 * delta)
	var along := to.dot(_dir)
	var off := to.cross(_dir)
	if along > ANTLERS * 0.9:
		var most := 0.55 * delta
		_dir = _dir.rotated(clampf(_dir.angle_to(to), -most, most))
		_yaw = _dir.angle()
	velocity = _screen(_dir) * _speed
	_ran += _speed * delta
	_feet(delta)
	_loop("charge", delta, _speed)
	if _still > 2 and _t > 0.15:               # into the rocks: dazed
		velocity = Vector2.ZERO
		Sound.at("slam", self, 0.8, 1.0)
		for k in 6:
			Fx.dust(get_parent(), global_position + _screen(_dir * ANTLERS * 0.7), Vector2.RIGHT.rotated(TAU * k / 6.0), 3, 1.7, 0.5)
		_clip = 0.0
		_for = 1.7
		_go(S.FLINCH)
		return
	var s := _strike("gore")
	if along > 0.0 and along < ANTLERS + _speed * s.x * 0.75 - 40.0 and absf(off) < SPREAD + 45.0 and not _hit:
		_clip = 0.0
		_go(S.GORE)
		Sound.at("yeti_swing", self, 1.2, 0.7)
		return
	if not _hit and along > -LONG and along < ANTLERS - 60.0 and absf(off) < WIDE + 26.0:      # run over
		_strike_him(charge_damage, _dir.rotated(0.8 * signf(_dir.cross(to))), 1.0)
	if along < -330.0 or _ran > 1500.0:
		_go(S.BRAKE)


## Out of the run: the antlers dip, and are thrown forward and up.
func _gore(to: Vector2, delta: float) -> void:
	var s := _strike("gore")
	var was := _clip
	_clip += delta
	if not _along("gore", was, _clip, delta):
		_speed = move_toward(_speed, 420.0 if _clip < s.y else 0.0, (1300.0 if _clip < s.y else 2300.0) * delta)
		velocity = _screen(_dir) * _speed
	_feet(delta)
	if _clip >= s.x and was <= s.y and not _hit:
		var along := to.dot(_dir)
		if along > 20.0 and along < ANTLERS + 40.0 and absf(to.cross(_dir)) < SPREAD:
			_strike_him(gore_damage, _dir, 1.9)
	_still_of("gore")
	if _clip >= _secs("gore"):
		_speed = 0.0
		_breathe(0.95)


func _strike_him(damage: int, push: Vector2, throws: float) -> void:
	_hit = true
	if bool(target.get("invincible")):
		_hit = false
		return
	target.call("take_hit", damage, global_position, _screen(push).normalized())
	target.set("velocity", (target.get("velocity") as Vector2) + _screen(push) * 320.0 * throws)
	Sound.at("yeti_hit", self, 1.1, 0.8)


## It stands and gets its breath back: now is the time to strike.
func _breathe(seconds: float) -> void:
	_go(S.OPEN)
	_for = seconds / clampf(nerve, 0.85, 1.25)


## Again: away from him far enough for another run, in a bow, and round.
func _come_round(to: Vector2) -> void:
	if to.length() > 560.0:
		_go(S.STALK)
		return
	var from := target.global_position
	_goal = _somewhere(from, 420.0, 900.0, func(p: Vector2) -> float:
		var far := _floor(p - from).length()
		return -absf(far - 720.0) + 260.0 * _floor_dir().dot(_floor(p - global_position).normalized()) - (2000.0 if far < 430.0 else 0.0))
	_go(S.AWAY if _goal.is_finite() else S.STALK)


# --- Lofi's blows --------------------------------------------------------------------------------------------------------

func take_hit(damage: int, from_position: Vector2, direction: Vector2) -> void:
	if state == S.DEAD or damage <= 0:
		return
	hp = maxi(hp - damage, 0)
	_flash = 1.0
	_last_slam = damage >= 3
	Blood.splash(get_parent(), near_point(from_position), direction, 0.5)
	if hp <= 0:
		_die()
		return
	if state == S.WHIRLED:                     # no blow gets it out of the tornado
		return
	Sound.at("yeti_hurt", self, 1.0, 0.66, 0.06)
	if not angry():
		if herd.any(func(o: Variant) -> bool: return is_instance_valid(o) and o.angry()):
			flee(from_position)
		else:
			anger(_lofi())
		return
	_pain += damage
	if _steady <= 0.0 and (_last_slam or _pain >= 7) and state in [S.WARN, S.OPEN, S.STALK, S.AWAY]:
		_pain = 0
		_steady = 4.0
		_clip = 0.0
		_for = 0.7
		velocity = _screen(_floor(global_position - from_position).normalized()) * 170.0
		_go(S.FLINCH)


## Too big for the vines (as the mammoth is) ...
func hold(_seconds: float) -> void:
	pass


## ... but the thorns hurt it.
func prick(damage: int, at: Vector2) -> bool:
	if state == S.DEAD:
		return false
	hp = maxi(hp - damage, 0)
	_flash = maxf(_flash, 0.45)
	_last_slam = false
	Blood.splash(get_parent(), at, Vector2.from_angle(randf() * TAU), 0.25)
	if hp <= 0:
		_die()
	return true


## Lofi's tornado is strong enough for it.
func whirl(seconds: float) -> void:
	if state == S.DEAD:
		return
	_whirl = seconds
	velocity = Vector2.ZERO
	_go(S.WHIRLED)


func _die() -> void:
	_go(S.DEAD)
	_clip = 0.0
	velocity = velocity.limit_length(200.0)
	Sound.at("yeti_die", self, 1.2, 0.62)
	_side.set_deferred("collision_layer", 0)
	hurtbox.set_deferred("monitorable", false)
	remove_from_group("enemies")
	target = null
	died.emit(self, _last_slam)
	get_tree().call_group("player", "on_enemy_beaten")


func _lie_still() -> void:
	velocity = Vector2.ZERO
	z_index = -1
	set_physics_process(false)


# --- small things --------------------------------------------------------------------------------------------------------

func _go(s: S) -> void:
	state = s
	_t = 0.0
	_still = 0


func _lofi() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D


func _to() -> Vector2:
	return _floor(target.global_position - global_position) if target and is_instance_valid(target) else _floor_dir() * 900.0


func _turn(to: Vector2, pace: float, delta: float) -> void:
	if to.length() > 1.0:
		_yaw = rotate_toward(_yaw, to.angle(), pace * delta)


func _floor_dir() -> Vector2:
	return Vector2.from_angle(_yaw)


## The nearest spot of its side, for a blade that comes from there.
func near_point(from: Vector2) -> Vector2:
	var d := _floor(from - global_position)
	var ahead := _floor_dir()
	var axis := ahead * clampf(d.dot(ahead), -LONG, LONG)
	return global_position + _screen(axis + (d - axis).limit_length(WIDE * 0.8))


## A free spot within so many px of a place, that it can walk to in one line.
func _spot_near(at: Vector2, far: float) -> Vector2:
	var space := get_world_2d().direct_space_state
	for k in 10:
		var p := at + _screen(Vector2.from_angle(randf() * TAU) * randf_range(0.2, 1.0) * far)
		if _good(p) and _floor(p - global_position).length() > 90.0 and _to_itself(p) and Ground.clear_way(space, global_position, p, 60.0, 4.0):
			return p
	return Vector2.INF


## The best free spot (`worth` says how good one is) that it can run to from here in one line.
func _somewhere(from: Vector2, least: float, most: float, worth: Callable) -> Vector2:
	var space := get_world_2d().direct_space_state
	var best := Vector2.INF
	var good := -INF
	var luck := randf() * TAU
	for k in 32:
		var p := global_position + _screen(Vector2.from_angle(luck + TAU * k / 16.0) * (randf_range(least, most) if k < 16 else least * randf_range(0.45, 0.9)))
		if not _good(p):
			continue
		var w: float = worth.call(p)
		var aside := _floor(p - global_position).normalized().dot(_floor(from - global_position).normalized())
		if aside > 0.75:                       # (not through him)
			w -= 900.0
		if w > good and Ground.clear_way(space, global_position, p, 60.0, 4.0):
			good = w
			best = p
	return best


## None of the others stands there: it needs four metres for itself.
func _to_itself(p: Vector2) -> bool:
	return not herd.any(func(o: Variant) -> bool: return is_instance_valid(o) and o != self and _floor(o.global_position - p).length() < 430.0)


func _good(p: Vector2) -> bool:
	return not netted or Ways.roomy(p)


## Its shapes lie one behind the other the way it faces. Running, nobody walks against it: it hits him or it doesn't.
func _place() -> void:
	if state == S.DEAD:
		return
	_side.collision_layer = 0 if state in [S.CHARGE, S.GORE, S.BRAKE, S.FLEE, S.AWAY, S.WHIRLED] else 4
	for i in 3:
		var p := _screen(_floor_dir() * LONG * [0.75, 0.0, -0.75][i])
		_bodies[i].position = p
		_hurts[i].position = p + Vector2(0, -70)


## Snow from under its hooves as it runs.
func _feet(delta: float) -> void:
	_step_t -= delta
	if _step_t > 0.0:
		return
	_step_t = 0.11
	Fx.dust(get_parent(), global_position + _screen(_floor_dir() * randf_range(-LONG, LONG) + _floor_dir().orthogonal() * randf_range(-WIDE, WIDE) * 0.6), _screen(-_floor_dir()), 2, 1.7, 0.45)


func _along(m: String, from: float, till: float, delta: float) -> bool:
	var a := Mammoth.path_of(view, m, from)
	var b := Mammoth.path_of(view, m, till)
	if is_nan(a) or is_nan(b):
		return false
	velocity = _screen(_dir) * (b - a) / delta
	return true


func _drawn(m: String) -> String:
	while not view.has(m) and ELSE.has(m):
		m = ELSE[m]
	return m


func _stand(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
	_loop("idle", delta)


func _loop(m: String, delta: float, speed := 0.0) -> void:
	if view:
		view.play(_drawn(m))
		view.advance(delta, speed)


func _once(m: String, delta: float) -> void:
	_clip += delta
	_still_of(m)


func _still_of(m: String) -> void:
	if view == null:
		return
	view.play(_drawn(m))
	if view.about(view.move).get("loop", false):
		view.advance(get_physics_process_delta_time(), _speed)
	else:
		view.at(_clip)


func _secs(m: String) -> float:
	return float(view.about(m)["seconds"] if view and view.has(m) else MOVES[m]["seconds"])


func _strike(m: String) -> Vector2:
	var s: Array = view.about(m).get("strike", MOVES[m]["strike"]) if view and view.has(m) else MOVES[m]["strike"]
	return Vector2(s[0], s[1])


func _show(_delta: float) -> void:
	if view == null:
		return
	view.face(_screen(_floor_dir()))
	var warn := 0.12 + 0.15 * (1.0 + sin(_t * 22.0)) if state == S.WARN else 0.0
	view.modulate = Color.WHITE.lerp(Color(1.4, 0.86, 0.82), warn).lerp(Color(2.0, 2.0, 2.0), _flash * 0.8)


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / ISO)


static func _screen(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y * ISO)
