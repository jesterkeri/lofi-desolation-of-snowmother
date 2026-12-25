extends YetiMob
## The human hunters as enemies. Bigger than Lofi, quick on their feet, and weak: two good strikes and one is down. They come as a band: they circle him,
## always facing him, one or two come in at a time (YetiPack), and now and then one springs back out of the way of his blade. What the two kinds do is in
## hunter_club.gd and hunter_spear.gd. The moves are Astra's (art_3d/astra/level1_creatures). (No class_name: YetiMob.make loads them.)

const THROWN := preload("res://scripts/enemies/thrown_weapon.gd")
const FALL := 1.3                       ## seconds until he lies

@export var damage := 10                ## a blow of his, before his level
@export var circle_speed := 300.0       ## floor px/s: the side step is drawn for 279
@export var wary := 0.30                ## how often he springs back when Lofi strikes at him
var weapon := ""                        ## the picture of what he drops (THROWN.PICS)
var circles := -1.0                     ## the side step is drawn to his right (1) or his left (-1: art_3d, measured by his planted feet)

var _move := ""
var _struck := false
var _spring := -1.0                     ## seconds into a spring back; under 0: in none
var _spring_cool := 0.8
var _saw := false                       ## Lofi's blade was out a moment ago


func _init() -> void:
	max_hp = 5
	run_speed = 600.0
	push = 2600.0
	body_height = 1.5
	cooldown = Vector2(0.9, 1.7)


func strengthen(level: int) -> void:
	super(level)
	damage = Growth.foe_blow(kind, damage, level)


func _named(m: String) -> String:
	return {"hit": "idle", "death": "thrown", "walk": "circle"}.get(m, m)


# --- round him ---

func _stalk(delta: float, off_duty: bool) -> void:
	if off_duty:
		_spring = -1.0
		super(delta, true)
		return
	var to := _floor(target.global_position - global_position)
	var far := to.length()
	if _spring >= 0.0:
		_spring_back(to, delta)
		return
	_spring_cool -= delta
	var strikes := int(target.get("state")) == Lofi.State.ATTACK
	if strikes and not _saw and _spring_cool <= 0.0 and far < 270.0:
		_saw = true
		if randf() < wary * clampf(nerve, 0.7, 1.4):
			_begin_spring(to)
			return
	_saw = strikes
	var mine: bool = _cool <= 0.0 and PACK.of(target).may_strike(self) and not detour.is_finite()
	if mine and _his_turn(to, far):
		return
	_spread(delta)
	_spot += PACK.of(target)._way * 0.35 * delta                    # they never quite stand still
	var goal := (_from_where(to) if mine else to + Vector2.from_angle(_spot) * stand_off) if not detour.is_finite() else _floor(detour - global_position)
	var left := goal.length()
	var runs := left > (190.0 if view.move == "run" else 280.0) or detour.is_finite() or mine
	var want := goal.normalized() * (run_speed if runs else minf(circle_speed, left * 3.0)) if left > 14.0 else Vector2.ZERO
	velocity = velocity.move_toward(_screen(want + _separation() * circle_speed), push * delta)
	var v := _floor(velocity)
	if runs:
		view.play("run")
		view.advance(delta, v.length())
		_face = _turned(v if v.length() > 60.0 else to, delta * 1.7)
		return
	_face = _turned(to, delta * 1.6)
	if v.length() < 40.0:
		view.play("idle")
		view.advance(delta)
		return
	view.play("circle")                                              # forwards or backwards, by which side he steps to
	var right := _floor(_face).normalized().orthogonal() * -1.0
	view.advance(delta, v.length() * (1.0 if v.dot(right) * circles >= 0.0 else -1.0))


## It is his turn: does he begin? (The kinds.)
func _his_turn(_to: Vector2, _far: float) -> bool:
	return false


## Where he runs to for his blow.
func _from_where(to: Vector2) -> Vector2:
	return to


# --- back, out of the way ---

func _begin_spring(to: Vector2) -> void:
	_spring = 0.0
	_spring_cool = randf_range(2.2, 4.0)
	_face = _screen(to).normalized()
	view.play("dodge", 0.0, true)
	Fx.dust(get_parent(), global_position, _screen(to.normalized()), 4, 1.3, 0.4)
	Sound.at("roll", self, 0.7, 1.15)


func _spring_back(_to: Vector2, delta: float) -> void:
	var was := _spring
	_spring += delta * 1.25
	velocity = _screen(_floor(_face).normalized()) * (_path(_spring) - _path(was)) * PX / delta
	view.at(_spring)
	if _spring >= float(view.about("dodge")["seconds"]):
		_spring = -1.0
		_cool = minf(_cool, 0.35)                                     # and he answers


# --- his blows ---

func _begin(m: String, to: Vector2) -> void:
	_go(S.SWING if m != "throw_spear" else S.SMASH)
	_move = m
	_clip = 0.0
	_struck = false
	_aim = to.normalized()
	view.play(m, 0.0, true)
	view.at(0.0)
	Sound.at("talk_deep", self, 0.55, 1.35, 0.1)                      # a shout


## (YetiMob glows red until then.)
func _strike() -> Vector2:
	var s: Array = view.about(view.move).get("strike", [])
	return Vector2(s[0], s[1]) if s.size() == 2 else Vector2(0.43, 0.5)


func _attack(delta: float, off_duty: bool) -> void:
	var st := _strike()
	var was := _clip
	_clip += delta * (0.8 * clampf(nerve, 0.8, 1.2) if _clip < st.x else 1.0)
	var to := _floor(target.global_position - global_position) if not off_duty else _aim
	if _clip < st.x - 0.13 and to.length() > 1.0:                    # until just before it he follows Lofi; after that a step aside is enough
		_face = _turned(to, delta * 1.7)
		_aim = to.normalized()
	velocity = _screen(_aim) * (_path(_clip) - _path(was)) * PX * _steps() / delta
	if was < st.x - 0.05 and _clip >= st.x - 0.05:
		Sound.at("yeti_swing", self, 0.8, 1.25)
	_blow_at(st, was, to, off_duty)
	view.at(_clip)
	if _clip >= float(view.about(_move)["seconds"]):
		_staggers = 0
		_sent = -1.0
		_cool = randf_range(cooldown.x, cooldown.y) / nerve
		_go(S.STALK)


## How long his steps in this blow are, against the drawn ones.
func _steps() -> float:
	return 1.0


## Lands it? (The kinds.)
func _blow_at(_st: Vector2, _was: float, _to: Vector2, _off_duty: bool) -> void:
	pass


## Along the weapon's line, so far and so wide.
func _reaches(to: Vector2, far: float, wide: float) -> bool:
	return not bool(target.get("invincible")) and to.dot(_aim) > -20.0 and to.dot(_aim) < far and absf(to.cross(_aim)) < wide


func _hit_him(kick := 1.0) -> void:
	_struck = true
	target.call("take_hit", damage, global_position, _screen(_aim) * kick)
	Sound.at("yeti_hit", self, 0.9, 1.15)


# --- Lofi's blows ---

func take_hit(hurts: int, from_position: Vector2, direction: Vector2) -> void:
	if state == S.DEAD:
		return
	hp -= hurts
	_flash = 1.0
	_last_slam = hurts >= 3
	var away := _floor(direction if direction != Vector2.ZERO else global_position - from_position).normalized()
	if hp <= 0:
		_face = -_screen(away).normalized() if away != Vector2.ZERO else _face
		_die()
		return
	if state == S.HELD:
		return
	var gives := poise.gives(hurts)
	if not gives or not _last_slam and (_staggers >= grit or state in [S.SWING, S.SMASH] and _clip >= _strike().x - 0.05):      # he stands it, or it is too late to stop this one
		return
	poise.rest()
	_staggers += 1
	_spring = -1.0
	velocity = _screen(away) * (330.0 + 170.0 * (hurts - 1))
	_go(S.STAGGER)
	Sound.at("yeti_hurt", self, 0.8, 1.45, 0.08)
	_face = -_screen(away).normalized() if away != Vector2.ZERO else _face
	view.play("dodge", 0.0, true)
	_cool = minf(maxf(_cool, 0.25), 0.6)


## Thrown off his balance: the first drawings of the spring back.
func _reel(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 1300.0 * delta)
	view.at(minf(_t * 0.75, 0.2))
	if _t > (0.8 if _last_slam else 0.4):
		_go(S.STALK)


## Off his feet, 2.2 m back, and he stays down. What he held flies on its own.
func _die() -> void:
	velocity = Vector2.ZERO
	super()
	_clip = 0.0
	var way := -_floor(_face).normalized()
	get_tree().create_timer(0.12, false).timeout.connect(func() -> void:
		if is_inside_tree() and not weapon.is_empty():
			THROWN.drop_from(self, weapon, way.rotated(randf_range(-0.7, 0.7)), 190.0, 1.2))


func _fall(delta: float) -> void:
	var was := _clip
	_clip = minf(_clip + delta, FALL)
	velocity = _screen(_floor(_face).normalized()) * (_path(_clip) - _path(was)) * PX / delta if _clip > was else Vector2.ZERO
	view.at(_clip)
	if was < 0.62 and _clip >= 0.62:                                 # he comes down
		Fx.dust(get_parent(), global_position, Vector2.ZERO, 6, 1.5, 0.5)
		Sound.at("step_snow", self, 1.2, 0.6)


func hold(seconds: float) -> void:
	_spring = -1.0
	super(seconds)
