class_name YetiMob
extends CharacterBody2D
## A follower of Ullr on foot. The club yeti is heavy but not slow: he runs up, waits for his turn, then either swings his tusk across (a long wind-up;
## hit him during it and it breaks off) or, from further away, leaps and brings it down where Lofi stood (nothing but the slam stops him then; step aside
## and he is wide open). Several of them stand round Lofi and hunt as a pack (yeti_pack.gd). Two others are built on this one: the spear and shield yeti
## (yeti_shield.gd) and the dagger yeti (yeti_dagger.gd). Drawn by BeastView from art/characters/<who>/. The drawings say when the weapon strikes and how
## far a move steps. Built in code: YetiMob.new(), set position, add to the level's y-sorted World.

signal died(mob: YetiMob, by_slam: bool)

enum S { SPAWN, STALK, SWING, SMASH, STAGGER, DEAD, HELD }

const ISO := 0.5
const PX := BeastView.PX_PER_M
const PACK := preload("res://scripts/enemies/yeti_pack.gd")
## Every kind of yeti, by the name the levels' data use: his drawings and his script.
const KINDS := {
	"yeti": ["yeti_club", ""],
	"shield": ["yeti_shield", "res://scripts/enemies/yeti_shield.gd"],
	"dagger": ["yeti_dagger", "res://scripts/enemies/yeti_dagger.gd"],
	"clubber": ["hunter_club", "res://scripts/enemies/hunter_club.gd"],          # (the human hunters: hunter_mob.gd)
	"spearman": ["hunter_spear", "res://scripts/enemies/hunter_spear.gd"],
}
const FOLLOWERS := ["yeti", "shield", "dagger"]      ## Ullr's, without the humans

@export var who := "yeti_club"
var kind := "yeti"                     ## the name Growth.KINDS knows him by
@export var coat := -1
@export var max_hp := 8
@export var walk_speed := 160.0        ## floor px/s; the walk's own pace is 100 (1.6 times that still looks right)
## Until then 265, in
## slow motion: the run is drawn for 391. Now quicker than Lofi running (470), slower than his sprint (611), like the wolves.
@export var run_speed := 540.0
@export var push := 1900.0             ## floor px/s2: how fast he gets going and stops
@export var stand_off := 235.0         ## floor px: where he waits for his turn
@export var swing_range := 175.0       ## floor px: close enough to swing
@export var smash_range := Vector2(270.0, 430.0)   ## floor px: from here he may leap
@export var smash_chance := 0.45
@export var swing_damage := 14
@export var smash_damage := 22
@export var windup_rate := 0.8         ## how fast the wind-up plays (the warning), the strike and the way back
@export var strike_rate := 1.15
@export var recover_rate := 0.9
@export var cooldown := Vector2(1.1, 2.2)
@export var grit := 2                  ## so many blows in a row knock him back; from then on he feels them but goes on (Growth.grit: fewer, the stronger he is)
var poise := Poise.new()               ## and what he takes before one of them does it at all
@export var nerve := 1.0               ## how sure of himself he is (Growth.nerve): under 1 he winds up slower and waits longer, over 1 less
@export var body_height := 1.05        ## metres, for the hurtbox

var state := S.SPAWN
var hp := 8
var target: Node2D
var _t := 0.0                          ## time in the state
var _clip := 0.0                       ## time in the move's drawings
var _cool := 0.0
var _plan := S.SWING                   ## what he does when his turn comes
var _spot := 0.0                       ## where he likes to stand round Lofi (radians)
var _face := Vector2.LEFT              ## screen direction
var _aim := Vector2.LEFT               ## floor direction of the blow
var _stretch := 1.0                    ## how far the leap goes, against the drawn one
var _hit := false
var _landed := false
var _flash := 0.0
var _last_slam := false
var _held := 0.0                       ## how long the vines hold him (S.HELD)
var stays := false                     ## beaten, he lies there until Lofi rests at a fire (the story); otherwise he fades away (survival)
var detour := Vector2.INF              ## something solid stands between him and Lofi: the place to run to first (Survival)
var _sent := -1.0                      ## seconds since the pack sent him (YetiPack); under 0: it hasn't
var _staggers := 0                     ## in a row: after two he shrugs blows off until he has had his swing

var look: Node2D
var view: BeastView
var blow: Area2D
var _blow_shape: CollisionShape2D
var hurtbox: Area2D


static func make(kind: String) -> YetiMob:
	return YetiMob.new() if KINDS[kind][1] == "" else load(KINDS[kind][1]).new()


## An enemy of this level (Growth), before he is put into the world.
func strengthen(foe: int) -> void:
	max_hp = Growth.foe_health(kind, max_hp, foe)
	swing_damage = Growth.foe_blow(kind, swing_damage, foe)
	smash_damage = Growth.foe_blow(kind, smash_damage, foe)
	poise.most = Growth.poise(kind, foe)
	grit = Growth.grit(kind, foe)
	nerve = Growth.nerve(foe)


func _ready() -> void:
	hp = max_hp
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1 | 4
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var body := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 26.0
	body.shape = c
	add_child(body)
	look = Node2D.new()
	look.name = "Look"
	add_child(look)
	view = BeastView.new()
	view.who = who
	view.coat = coat
	look.add_child(view)
	hurtbox = Area2D.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = 64
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	var hs := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(86, body_height * PX * 0.8)
	hs.shape = box
	hs.position = Vector2(0, -box.size.y * 0.5)
	hurtbox.add_child(hs)
	add_child(hurtbox)
	blow = Area2D.new()
	blow.name = "Blow"
	blow.collision_layer = 16
	blow.collision_mask = 32
	blow.monitorable = false
	_blow_shape = CollisionShape2D.new()
	_blow_shape.shape = CircleShape2D.new()
	_blow_shape.disabled = true
	blow.add_child(_blow_shape)
	blow.area_entered.connect(_on_blow)
	add_child(blow)
	_spot = randf() * TAU
	_cool = randf_range(0.5, 1.3)
	look.modulate.a = 0.0
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Node2D


func _physics_process(delta: float) -> void:
	CastShadow.in_shade(self, delta)
	_t += delta
	_cool -= delta
	_flash = maxf(_flash - delta / 0.15, 0.0)
	var off_duty: bool = target == null or not is_instance_valid(target) or int(target.get("state")) == Lofi.State.DEAD
	if _sent >= 0.0:
		_sent = _sent + delta if _sent < 3.6 else -1.0
	if not off_duty:
		PACK.of(target).update(delta)
	match state:
		S.SPAWN:
			look.modulate.a = minf(_t / 0.4, 1.0)
			view.play(_named("idle"))
			view.advance(delta)
			if _t >= 0.45:
				_go(S.STALK)
		S.STALK:
			_stalk(delta, off_duty)
		S.SWING, S.SMASH:
			_attack(delta, off_duty)
		S.STAGGER:
			_reel(delta)
		S.HELD:                                                       # he strains against them
			velocity = Vector2.ZERO
			view.play(_named("hit" if _t < 0.45 else "idle"), 0.45 if _t < 0.45 else 0.0)
			view.advance(delta)
			if _t >= _held:
				_cool = maxf(_cool, 0.4)
				_go(S.STALK)
		S.DEAD:
			_fall(delta)
	look.position.x = sin(_t * 37.0) * 2.2 * (0.35 + 0.65 * absf(sin(_t * 5.0))) if state == S.HELD else 0.0
	Ground.step(self)
	if state != S.DEAD:
		view.face(_face)
	var warn := 0.0
	if (state == S.SWING or state == S.SMASH) and _clip < _strike().x:
		warn = 0.18 + 0.2 * (1.0 + sin(_t * 20.0)) * clampf(_clip / _strike().x, 0.0, 1.0)
	var tint := Color.WHITE.lerp(Color(1.45, 0.84, 0.8), warn).lerp(Color(2.2, 2.2, 2.2), _flash)
	view.modulate = Color(tint.r, tint.g, tint.b)


## Not his turn: stand off, facing Lofi, spread round him. His turn: come within reach and strike.
func _stalk(delta: float, off_duty: bool) -> void:
	if off_duty:
		velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
		view.play("idle")
		view.advance(delta)
		return
	var to := _floor(target.global_position - global_position)
	var dist := to.length()
	var mine: bool = _cool <= 0.0 and PACK.of(target).may_strike(self)
	if _plan == S.SMASH and target is CharacterBody2D and _floor((target as CharacterBody2D).velocity).dot(to) > 250.0 * dist:
		_plan = S.SWING                                         # Lofi runs away from him: he would only leap into the snow behind him
	if mine and not detour.is_finite():
		if _plan == S.SMASH and dist >= smash_range.x and dist <= smash_range.y:
			_start(S.SMASH, to)
			return
		if dist <= swing_range:
			_start(S.SWING, to)
			return
	var goal := to
	if detour.is_finite():
		goal = _floor(detour - global_position)
	elif not mine or (_plan == S.SMASH and dist < smash_range.x):
		_spread(delta)
		var ring := Vector2(cos(_spot), sin(_spot)) * (stand_off if _plan == S.SWING else smash_range.x + 30.0)
		goal = to + ring
		if _plan == S.SMASH and mine and _t > 3.0:
			_plan = S.SWING                                     # no room for the leap: walk up instead
	var left := goal.length()
	var want := Vector2.ZERO
	if left > (24.0 if view.move == "idle" else 10.0):
		var fast := left > (45.0 if mine else 110.0) or detour.is_finite()     # his turn: he runs in
		want = goal.normalized() * (run_speed if fast else walk_speed)
	want += _separation() * walk_speed
	velocity = velocity.move_toward(_screen(want), push * delta)
	var v := _floor(velocity)
	var speed := v.length()
	if speed < 22.0:
		view.play("idle")
		view.advance(delta)
		_face = _turned(to, delta)
		return
	var ahead := v.normalized().dot(to.normalized())
	if speed > walk_speed * 1.5:
		view.play("run")
		view.advance(delta, speed)
		_face = _turned(v, delta)
	else:                                                         # walking he keeps his eyes on Lofi, backwards if need be
		view.play("walk")
		view.advance(delta, -speed if ahead < -0.35 else speed)
		_face = _turned(to if absf(ahead) > 0.35 else v, delta)


func _start(s: S, to: Vector2) -> void:
	_go(s)
	_clip = 0.0
	_hit = false
	_landed = false
	_aim = to.normalized()
	_face = _screen(_aim).normalized()
	view.play("swing" if s == S.SWING else "smash", 0.0, true)
	Sound.at("yeti_breath" if s == S.SWING else "yeti_roar", self, 1.0, 1.0, 0.07)
	view.at(0.0)
	Fx.dust(get_parent(), global_position, Vector2.ZERO, 3, 1.0, 0.35)


func _strike() -> Vector2:
	var s: Array = view.about(view.move).get("strike", [0.5, 0.7])
	return Vector2(s[0], s[1])


func _attack(delta: float, off_duty: bool) -> void:
	var st := _strike()
	var secs := float(view.about(view.move)["seconds"])
	var rate := windup_rate * clampf(nerve, 0.8, 1.15) if _clip < st.x else strike_rate if _clip < st.y else recover_rate
	var was := _clip
	_clip += delta * rate
	var leap := state == S.SMASH
	if was < st.x - 0.12 and _clip >= st.x - 0.12:                   # the air before the blow
		Sound.at("yeti_swing", self, 1.0, 0.92 if leap else 1.0)
	# he turns with Lofi until shortly before the blow, then he is committed
	if not off_duty and _clip < st.x - (0.42 if leap else 0.12):
		var to := _floor(target.global_position - global_position)
		if to != Vector2.ZERO:
			_aim = _aim.slerp(to.normalized(), minf(6.0 * delta, 1.0)).normalized() if _aim.dot(to.normalized()) > -0.95 else to.normalized()
			_face = _screen(_aim).normalized()
			if leap:
				var travel := _path(st.y) * PX
				_stretch = clampf((to.length() - 105.0) / maxf(travel, 1.0), 0.45, 1.45)
	velocity = Vector2.ZERO
	if leap:
		velocity = _screen(_aim) * (_path(_clip) - _path(was)) * PX * _stretch / delta
	elif _clip > st.x - 0.1 and _clip < st.y:
		velocity = _screen(_aim) * 130.0                          # a step into the swing
	var live := _clip >= st.x and _clip <= st.y and not _hit
	_blow_shape.set_deferred("disabled", not live)
	(_blow_shape.shape as CircleShape2D).radius = 88.0 if leap else 80.0
	_blow_shape.position = _screen(_aim) * (112.0 if leap else 96.0) + Vector2(0, -34)
	if leap and not _landed and _clip >= lerpf(st.x, st.y, 0.5):
		_landed = true
		Sound.at("yeti_smash", self)
		var at := global_position + _screen(_aim) * 125.0
		for k in 5:
			Fx.dust(get_parent(), at, Vector2.RIGHT.rotated(TAU * k / 5.0), 3, 1.5, 0.5)
	view.at(_clip)
	if _clip >= secs:
		_staggers = 0
		_blow_shape.set_deferred("disabled", true)
		_cool = randf_range(cooldown.x, cooldown.y) / nerve
		_sent = -1.0
		_plan = S.SMASH if randf() < smash_chance else S.SWING
		_go(S.STALK)


## How far forward the drawings have stepped by then, in metres.
func _path(t: float) -> float:
	var an := view.about(view.move)
	var p: Array = an.get("path", [])
	var at: Array = an["at"]
	if p.is_empty():
		return 0.0
	for i in range(1, at.size()):
		if t <= float(at[i]):
			return lerpf(p[i - 1], p[i], clampf(inverse_lerp(float(at[i - 1]), float(at[i]), t), 0.0, 1.0))
	return float(p[-1])


## The pack gives everybody his place round Lofi; alone he stands where he is.
func _spread(delta: float) -> void:
	var here := _floor(global_position - target.global_position).angle()
	_spot = lerp_angle(_spot, PACK.of(target).place(self, here), minf(3.0 * delta, 1.0))


# --- what the pack asks (yeti_pack.gd) ---
## He has been sent, and hasn't struck yet or is in the middle of it.
func at_it() -> bool:
	return _sent >= 0.0 and _sent < 3.5 and state in [S.STALK, S.SWING, S.SMASH]


## His wind-up has begun: now the other one may start.
func committed() -> bool:
	return state in [S.SWING, S.SMASH] and _t > 0.14


func rested() -> bool:
	return state == S.STALK and _cool <= 0.0 and _sent < 0.0 and not detour.is_finite()


func sent() -> void:
	_sent = 0.0


## Does he stand behind a shield? Then he draws Lofi's eyes to the front.
func guards() -> bool:
	return false


## The name of a move's drawings (the shield yeti has two sets).
func _named(m: String) -> String:
	return m


func _separation() -> Vector2:
	var push := Vector2.ZERO
	for w in get_tree().get_nodes_in_group("enemies"):
		if w == self or not (w is Node2D):
			continue
		var d := _floor(global_position - (w as Node2D).global_position)
		var l := d.length()
		if l > 0.0 and l < 140.0:
			push += d / l * (1.0 - l / 140.0) * 1.6
	return push


func _on_blow(area: Area2D) -> void:
	if _hit or (state != S.SWING and state != S.SMASH):
		return
	var it := area.get_parent()
	if it and it.has_method("take_hit"):
		_hit = true
		it.take_hit(smash_damage if state == S.SMASH else swing_damage, global_position, _screen(_aim))
		Sound.at("yeti_hit", self)


## Lofi's numbers, for those who can do what he can (his flash step), whoever they are after.
func _his_tuning() -> PlayerTuning:
	var lofi := get_tree().get_first_node_in_group("player") as Lofi
	return lofi.tuning if lofi else PlayerTuning.new()


## Lofi's vines have wrapped around him (Vines): he can't move or strike until they let go.
func hold(seconds: float) -> void:
	if state == S.DEAD:
		return
	_held = seconds
	_blow_shape.set_deferred("disabled", true)
	velocity = Vector2.ZERO
	_go(S.HELD)


## Lofi's tornado carries him round (Tornado): as helpless in there as in the vines.
func whirl(seconds: float) -> void:
	hold(seconds)


## Lofi's blows (through the Hurtbox on layer 64).
func take_hit(damage: int, from_position: Vector2, direction: Vector2) -> void:
	if state == S.DEAD:
		return
	hp -= damage
	_flash = 1.0
	_last_slam = damage >= 3
	var push := _floor(direction if direction != Vector2.ZERO else global_position - from_position).normalized()
	if hp <= 0:
		velocity = _screen(push) * 380.0
		_die()
		return
	if state == S.HELD:                                              # no blow knocks him out of the vines
		return
	var gives := poise.gives(damage)
	var braced := state == S.SMASH or (state == S.SWING and _clip >= _strike().x - 0.1) or _staggers >= grit
	if not gives or braced and not _last_slam:
		return                                                       # he feels it but keeps going
	poise.rest()
	_blow_shape.set_deferred("disabled", true)
	velocity = _screen(push) * (300.0 + 180.0 * (damage - 1))
	_staggers += 1
	_go(S.STAGGER)
	Sound.at("yeti_hurt", self, 1.0, 1.0, 0.07)
	_face = -_screen(push).normalized()
	view.play("hit", 0.95 if _last_slam else 0.55, true)
	_cool = minf(maxf(_cool, 0.15), 0.4)                             # and he answers


## Staggering back from a blow.
func _reel(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 1300.0 * delta)
	view.advance(delta)
	if view.done:
		_go(S.STALK)


## Beaten: he goes down.
func _fall(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
	view.advance(delta)


func _die() -> void:
	_go(S.DEAD)
	Sound.at("yeti_die", self, 1.0, 1.0, 0.06)
	collision_layer = 0
	collision_mask = 1
	hurtbox.set_deferred("monitorable", false)
	_blow_shape.set_deferred("disabled", true)
	remove_from_group("enemies")
	died.emit(self, _last_slam)
	get_tree().call_group("player", "on_enemy_beaten")
	view.play(_named("death"), 1.7)
	var tween := create_tween()
	tween.tween_interval(3.4)
	if stays:
		tween.tween_callback(_lie_still)
		return
	tween.tween_property(look, "modulate:a", 0.0, 0.6)
	tween.tween_callback(queue_free)


## He lies where he fell: a picture on the ground that everyone walks over.
func _lie_still() -> void:
	velocity = Vector2.ZERO
	z_index = -1
	blow.queue_free()
	hurtbox.queue_free()
	set_physics_process(false)


## A game that was saved with him lying here: he lies here again.
func lie_dead(toward: Vector2) -> void:
	state = S.DEAD
	collision_layer = 0
	remove_from_group("enemies")
	look.modulate.a = 1.0
	_face = toward.normalized()
	view.face(_face)
	view.play(_named("death"))
	view.at(99.0)
	CastShadow.in_shade(self, 0.0)
	_lie_still()


func _go(s: S) -> void:
	state = s
	_t = 0.0
	if s in [S.STAGGER, S.HELD, S.DEAD]:
		_sent = -1.0


func _turned(to_floor: Vector2, delta: float) -> Vector2:
	if to_floor.length() < 1.0:
		return _face
	var a := _floor(_face).angle()
	return _screen(Vector2.from_angle(rotate_toward(a, to_floor.angle(), 7.0 * delta))).normalized()


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / ISO)


static func _screen(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y * ISO)
