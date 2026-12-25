class_name DireWolf
extends CharacterBody2D
## A dire wolf (LEVELS.md Level 1: "Wolves lunge; the player learns to flash step through the lunge and strike from
## behind"). It closes in, circles Lofi with the rest of the pack, and when it gets its turn it crouches (the warning),
## lunges at where he stood and bites, then stands open for a moment. At most `max_attackers` wolves attack at once
## (the others keep circling), so a pack is a fight, not a pile-on. Two or more hunt as one: see wolf_pack.gd (they follow
## each other round him and strike in tandem). Lofi's blows make it flinch and slide back; the
## slam knocks it down. `drawn` = its rendered frames (BeastView) instead of the stand-in cut from the model sheet; on
## since 22 Dec.
## Built in code (no scene): DireWolf.new(), set position, add to the level's y-sorted World.

signal died(wolf: DireWolf, by_slam: bool)

enum S { SPAWN, CHASE, WINDUP, LUNGE, RECOVER, STAGGER, DEAD, HELD }

const ANSWER := 0.36                   ## seconds it crouches before it answers a row of blows: a short warning, but a warning
const ISO := 0.5                       ## floor to screen squash (as Lofi.ISO_Y)
const TEX := {
	"side": preload("res://art/characters/dire_wolf/standin_side.png"),
	"front": preload("res://art/characters/dire_wolf/standin_front.png"),
	"back": preload("res://art/characters/dire_wolf/standin_back.png"),
}

@export var max_hp := 5                ## Lofi's moves do 1 (the double swing twice), the slam 3: one full combo kills
@export var run_speed := 540.0  ## floor px/s: quicker than Lofi running (470), slower than his sprint (611)
@export var circle_radius := 300.0     ## floor px: where the pack waits round him
@export var lunge_range := 320.0       ## floor px: close enough to start the crouch
## Floor px: while crouching it backs off to at least this far, so every lunge travels before the bite lands (the
## dodge window after the warning).
@export var strike_distance := 230.0
@export var windup_time := 0.5         ## the warning: crouched, shaking, red
@export var lunge_speed := 1050.0
@export var lunge_time := 0.26
@export var bite_after := 0.07         ## seconds into the leap before the bite can land (from below it used to land at once)
@export var recover_time := 0.6        ## open to a counter after the lunge
@export var cooldown := Vector2(0.9, 1.8)  ## seconds before it may attack again (random in this range)
@export var bite_damage := 12
@export var max_attackers := 2
@export var nerve := 1.0               ## how sure of itself it is (Growth.nerve): under 1 it warns and waits longer, over 1 less
@export var turn_still := 7.0           ## radians a second it turns standing, and at full run
@export var turn_running := 5.4
@export var room := 215.0              ## floor px it keeps from the others
@export var look_scale := 0.8          ## stand-in size (the sheet cut is 150 px tall)
@export var coat := -1                 ## -1 brown (as drawn), 0 grey, 1 white

static var drawn := true

var kind := "wolf"                     ## the name Growth.KINDS knows it by

var state := S.SPAWN
var hp := 5
var target: Node2D
var _t := 0.0                          ## time in the current state
var _cool := 0.0
var _crouch := 0.5                     ## how long this crouch lasts: shorter when few of them are left (WolfPack.haste)
var _ring := 0.0                       ## its place round Lofi (radians), drifting
var _ring_dir := 1.0
var _lunge_dir := Vector2.RIGHT        ## floor direction of the lunge
var _bit := false
var _face := Vector2.LEFT              ## screen direction it faces
var _run_phase := 0.0
var _flash := 0.0
var _last_slam := false
var _held := 0.0                       ## how long the vines hold it (S.HELD)
var grit := 0                           ## so many blows in a row make it flinch; the next one it takes and answers with a leap (0 = every blow does; the stronger ones have it: Growth.grit)
var poise := Poise.new()               ## and what it takes before one of them does it at all
var _blows := 0                        ## in a row
var _blow_t := 0.0                     ## seconds since the last of them
var stays := false                     ## beaten, it lies there until he rests at a fire (the story); otherwise it fades away (survival)
var detour := Vector2.INF              ## something solid stands between it and him: the place to run to first (Survival)
var _pacing := false                   ## walking its place on the ring, watching him
var _sent := 0.0                       ## seconds since the pack sent it at him

var look: Node2D
var view: BeastView                    ## the drawn wolf (null = the stand-in)
var sprite: Sprite2D
var bite: Area2D
var _bite_shape: CollisionShape2D
var hurtbox: Area2D


## An enemy of this level (Growth), before it is put into the world.
func strengthen(foe: int) -> void:
	max_hp = Growth.foe_health(kind, max_hp, foe)
	bite_damage = Growth.foe_blow(kind, bite_damage, foe)
	poise.most = Growth.poise(kind, foe)
	grit = Growth.grit(kind, foe)
	nerve = Growth.nerve(foe)


func _ready() -> void:
	hp = max_hp
	add_to_group("enemies")
	collision_layer = 4                 # enemy_body
	collision_mask = 1 | 4              # the world and the other wolves (Lofi runs through them, like a dash)
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var body := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 24.0
	body.shape = circle
	add_child(body)
	var shadow := Polygon2D.new()
	shadow.name = "Shadow"
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(Vector2(cos(a) * 78.0, sin(a) * 20.0))
	shadow.polygon = pts
	shadow.color = Color(0.04, 0.06, 0.1, 0.28)
	add_child(shadow)
	shadow.visible = not drawn              # the drawn wolf brings its own shadow
	look = Node2D.new()
	look.name = "Look"
	look.scale = Vector2.ONE * look_scale
	add_child(look)
	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.centered = false
	look.add_child(sprite)
	if drawn:
		view = BeastView.new()
		view.coat = coat
		look.scale = Vector2.ONE
		sprite.visible = false
		look.add_child(view)
	hurtbox = Area2D.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = 64        # enemy_hurtbox: Lofi's hitbox finds it
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	var hs := CollisionShape2D.new()
	var hshape := RectangleShape2D.new()
	hshape.size = Vector2(170, 100)
	hs.shape = hshape
	hs.position = Vector2(0, -50)
	hurtbox.add_child(hs)
	add_child(hurtbox)
	bite = Area2D.new()
	bite.name = "Bite"
	bite.collision_layer = 16           # enemy_attack
	bite.collision_mask = 32            # Lofi's hurtbox
	bite.monitorable = false
	_bite_shape = CollisionShape2D.new()
	var bshape := CircleShape2D.new()
	bshape.radius = 50.0
	_bite_shape.shape = bshape
	_bite_shape.disabled = true
	bite.add_child(_bite_shape)
	bite.area_entered.connect(_on_bite)
	add_child(bite)
	_ring = randf() * TAU
	_ring_dir = 1.0 if randf() < 0.5 else -1.0
	_cool = randf_range(0.4, 1.0)
	_set_look("side", false)
	look.modulate.a = 0.0
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Node2D


func _physics_process(delta: float) -> void:
	CastShadow.in_shade(self, delta)
	_t += delta
	_sent += delta
	_cool -= delta
	_blow_t += delta
	if _blow_t > 1.4:
		_blows = 0
	_flash = maxf(_flash - delta / 0.15, 0.0)
	var lofi_down: bool = target == null or not is_instance_valid(target) or int(target.get("state")) == Lofi.State.DEAD
	match state:
		S.SPAWN:
			look.modulate.a = minf(_t / 0.4, 1.0)
			velocity = Vector2.ZERO
			if _t >= 0.45:
				_go(S.CHASE)
		S.CHASE:
			_chase(delta, lofi_down)
		S.WINDUP:
			var back := Vector2.ZERO
			if not lofi_down:
				var off := _floor(global_position - target.global_position)
				if off.length() < strike_distance:
					back = _screen(off.normalized()) * 300.0   # too close to leap: give ground while crouching
			velocity = velocity.move_toward(back, 2400.0 * delta)
			if not lofi_down and view and _t < _crouch - 0.1:         # it follows him until just before the leap, then it is committed
				_face_to(_screen(Vector2.from_angle(rotate_toward(_floor(_face).angle(), _floor(target.global_position - global_position).angle(), 9.0 * delta))))
			elif not lofi_down and view == null:
				_face_to(target.global_position - global_position)
			if _t >= _crouch:
				var to := _floor(target.global_position - global_position) if not lofi_down and view == null else _floor(_face)
				_lunge_dir = to.normalized() if to != Vector2.ZERO else _floor(_face).normalized()
				_bit = false
				Fx.dust(get_parent(), global_position, -_screen(_lunge_dir), 6, 1.4, 0.45)
				_blows = 0                               # after its leap it flinches again
				_go(S.LUNGE)
		S.LUNGE:
			velocity = _screen(_lunge_dir) * lunge_speed
			_bite_shape.position = _screen(_lunge_dir) * 70.0 + Vector2(0, -30)
			if _t >= bite_after and _t < lunge_time and not _bit:      # the jaws reach him only once it is in the air: every leap can be dodged
				_bite_shape.set_deferred("disabled", false)
			if _t >= lunge_time:
				_bite_shape.set_deferred("disabled", true)
				_go(S.RECOVER)
		S.RECOVER:
			velocity = velocity.move_toward(Vector2.ZERO, 3200.0 * delta)
			if _t >= recover_time:
				_cool = randf_range(cooldown.x, cooldown.y) * lerpf(1.0, 0.4, WolfPack.of(target).fury() if is_instance_valid(target) else 0.0) / nerve
				_go(S.CHASE)
		S.STAGGER:
			velocity = velocity.move_toward(Vector2.ZERO, 1500.0 * delta)
			if _t >= (0.9 if _last_slam else 0.3):
				_go(S.CHASE)
		S.HELD:
			velocity = Vector2.ZERO
			if _t >= _held:
				_cool = maxf(_cool, 0.5)
				_go(S.CHASE)
		S.DEAD:
			velocity = velocity.move_toward(Vector2.ZERO, 1400.0 * delta)
	Ground.step(self)
	_animate(delta)


## Close in; wait on the ring round him until it is this wolf's turn; then go straight for him.
func _chase(delta: float, lofi_down: bool) -> void:
	if lofi_down:
		velocity = velocity.move_toward(Vector2.ZERO, 1200.0 * delta)
		return
	var to := target.global_position - global_position
	var dist := _floor(to).length()
	var pack := WolfPack.of(target)
	pack.update(delta)
	if detour.is_finite():
		_pacing = false
		_run((_floor(detour - global_position).normalized() * run_speed + _separation() * run_speed * 0.4).limit_length(run_speed), _floor(to), delta)
		return
	if pack.ring.size() + pack.strikers.size() >= 2:
		_hunt(delta, pack, to, dist)
		return
	var my_turn := _cool <= 0.0 and _attackers() < most()
	var goal := target.global_position
	if not my_turn:
		_ring += _ring_dir * 0.45 * delta
		goal += _screen(Vector2(cos(_ring), sin(_ring))) * circle_radius
	elif dist <= lunge_range:
		_go(S.WINDUP)
		Fx.dust(get_parent(), global_position, Vector2.ZERO, 3, 1.0, 0.35)
		return
	var want := _floor(goal - global_position)
	var speed := run_speed
	if want.length() < 30.0:
		want = Vector2.ZERO
	elif not my_turn and want.length() < 140.0:
		speed *= 0.55                     # pacing on the ring, not sprinting
	var dir := want.normalized() if want != Vector2.ZERO else Vector2.ZERO
	dir += _separation() * 0.8
	_pacing = not my_turn and want.length() < 140.0
	if view:
		_run(dir.normalized() * speed if dir != Vector2.ZERO else Vector2.ZERO, _floor(to), delta)
		return
	velocity = velocity.move_toward(_screen(dir.normalized()) * speed if dir != Vector2.ZERO else Vector2.ZERO, 2200.0 * delta)
	if to != Vector2.ZERO and (velocity.length() < 40.0 or _pacing):
		_face_to(to)                      # pacing: keep the eyes on him
	elif velocity.length() > 40.0:
		_face_to(velocity)


## It runs where its nose points: the body comes round at a limited rate, slower into a tight turn, so it swings through
## a curve instead of sliding off sideways. Standing, it turns on the spot to face Lofi.
func _run(want: Vector2, to: Vector2, delta: float) -> void:
	var speed := _floor(velocity).length()
	var nose := _floor(_face).angle()
	var aim := want if want.length() > 25.0 else to
	if aim != Vector2.ZERO:
		var off := absf(angle_difference(nose, aim.angle()))
		var rate := lerpf(turn_still, turn_running, clampf(speed / run_speed, 0.0, 1.0))
		nose = rotate_toward(nose, aim.angle(), rate * delta)
		_face_to(_screen(Vector2.from_angle(nose)))
		var pace := want.length() * clampf(1.25 - off / 1.7, 0.22, 1.0) if want.length() > 25.0 else 0.0
		speed = move_toward(speed, pace, (1100.0 if pace < speed else 800.0) * delta)
	else:
		speed = move_toward(speed, 0.0, 1100.0 * delta)
	velocity = _screen(Vector2.from_angle(nose) * speed)


## With the pack: follow the wolf in front round him, or, when sent, go straight for him.
func _hunt(delta: float, pack: WolfPack, to: Vector2, dist: float) -> void:
	var go := pack.may_strike(self)
	if go and dist <= lunge_range and _attackers() < most():
		_go(S.WINDUP)
		Fx.dust(get_parent(), global_position, Vector2.ZERO, 3, 1.0, 0.35)
		return
	var v := _floor(to).normalized() * run_speed if go else pack.steer(self)
	v += _separation() * run_speed * 0.6
	_pacing = not go and pack.pacing(self) and _floor(velocity).length() < 265.0
	if view:
		_run(v.limit_length(run_speed), _floor(to), delta)
		return
	velocity = velocity.move_toward(_screen(v.limit_length(run_speed)), 1900.0 * delta)
	if _pacing:
		_face_to(to)
	elif velocity.length() > 30.0:
		_face_to(velocity)


## How many may leap at once.
func most() -> int:
	return max_attackers + (1 if nerve >= 1.3 else 0)


## The pack's questions.
func rested() -> bool:
	return _cool <= 0.0


func state_time() -> float:
	return _t


func sent() -> void:
	_sent = 0.0


func strike_age() -> float:
	return _sent


## Push away from pack mates closer than `room` floor px (floor space). A wolf is about 280 px long.
func _separation() -> Vector2:
	var push := Vector2.ZERO
	for w in get_tree().get_nodes_in_group("enemies"):
		if w == self or not (w is Node2D):
			continue
		var d := _floor(global_position - (w as Node2D).global_position)
		var l := d.length()
		if l > 0.0 and l < room:
			push += d / l * (1.0 - l / room)
	return push


func _attackers() -> int:
	var n := 0
	for w in get_tree().get_nodes_in_group("enemies"):
		var dw := w as DireWolf
		if dw and dw != self and (dw.state == S.WINDUP or dw.state == S.LUNGE):
			n += 1
	return n


func _on_bite(area: Area2D) -> void:
	if _bit or state != S.LUNGE:
		return
	var who := area.get_parent()
	if who and who.has_method("take_hit"):
		_bit = true
		who.take_hit(bite_damage, global_position, _screen(_lunge_dir))


## Lofi's vines have wrapped around it (Vines): it can't move or bite until they let go.
func hold(seconds: float) -> void:
	if state == S.DEAD:
		return
	_held = seconds
	_bite_shape.set_deferred("disabled", true)
	velocity = Vector2.ZERO
	_go(S.HELD)


## Lofi's tornado carries it round (Tornado): as helpless in there as in the vines.
func whirl(seconds: float) -> void:
	hold(seconds)


## Lofi's blows (through the Hurtbox on layer 64).
func take_hit(damage: int, from_position: Vector2, direction: Vector2) -> void:
	if state == S.DEAD:
		return
	hp -= damage
	_flash = 1.0
	_last_slam = damage >= 3
	_blows += 1
	_blow_t = 0.0
	var gives := poise.gives(damage)
	if hp > 0 and grit > 0 and _blows > grit and not _last_slam and state not in [S.HELD, S.SPAWN]:       # it has had enough of it
		if state not in [S.WINDUP, S.LUNGE]:
			_go(S.WINDUP)
			_crouch = ANSWER
		return
	if hp > 0 and not gives and state != S.HELD:      # it feels it, and goes on
		return
	poise.rest()
	_bite_shape.set_deferred("disabled", true)
	var push := direction if direction != Vector2.ZERO else global_position - from_position
	push = _floor(push).normalized()
	velocity = _screen(push) * (420.0 + 260.0 * (damage - 1))
	if hp <= 0:
		_die()
		return
	if state == S.HELD:                         # no blow knocks it out of the vines
		velocity = Vector2.ZERO
		return
	_go(S.STAGGER)
	if randf() < 0.6:                          # not at every blow of a combo
		Sound.at("wolf_hurt", self, 1.0, 1.0, 0.09)
	_cool = maxf(_cool, 0.5)


func _die() -> void:
	_go(S.DEAD)
	Sound.at("wolf_die", self, 1.0, 1.0, 0.08)
	collision_layer = 0
	collision_mask = 1
	hurtbox.set_deferred("monitorable", false)
	_bite_shape.set_deferred("disabled", true)
	remove_from_group("enemies")
	_set_look("side", _face.x < 0.0)
	died.emit(self, _last_slam)
	get_tree().call_group("player", "on_enemy_beaten")
	look.position = Vector2.ZERO
	var tween := create_tween()                 # it drops low and goes still (a side view turned on end read as standing)
	if view:
		view.play("death")
		tween.tween_interval(2.2)
		if stays:
			tween.tween_callback(_lie_still)
			return
		tween.tween_property(look, "modulate:a", 0.0, 0.5)
		tween.tween_callback(queue_free)
		return
	tween.set_parallel(true)
	tween.tween_property(look, "scale", Vector2(1.08, 0.52) * look_scale, 0.22).set_ease(Tween.EASE_OUT)
	tween.tween_property(look, "rotation", 0.12 if _face.x >= 0.0 else -0.12, 0.22)
	tween.tween_property(look, "modulate", Color(0.62, 0.62, 0.68), 0.5)
	tween.set_parallel(false)
	tween.tween_interval(0.7)
	tween.tween_callback(func() -> void: Fx.smoke_poof(get_parent(), global_position + Vector2(0, -30), 1.0, false))
	tween.tween_property(look, "modulate:a", 0.0, 0.4)
	tween.tween_property($Shadow, "modulate:a", 0.0, 0.2)
	tween.tween_callback(queue_free)


## It lies where it fell, and costs nothing any more: a picture on the ground that everyone walks over.
func _lie_still() -> void:
	velocity = Vector2.ZERO
	z_index = -1
	bite.queue_free()
	hurtbox.queue_free()
	set_physics_process(false)


## A game that was saved with it lying here: it lies here again.
func lie_dead(toward: Vector2) -> void:
	state = S.DEAD
	collision_layer = 0
	remove_from_group("enemies")
	look.modulate.a = 1.0
	_face_to(toward)
	view.face(_face)
	view.play("death")
	view.at(99.0)
	CastShadow.in_shade(self, 0.0)
	_lie_still()


func _go(s: S) -> void:
	if s == S.WINDUP:
		_crouch = windup_time * (WolfPack.of(target).haste() if is_instance_valid(target) else 1.0) / clampf(nerve, 0.8, 1.15)
	state = s
	_t = 0.0
	if s == S.WINDUP:
		Sound.at("wolf_growl", self, 1.0, 0.92 if coat == 1 else 1.0, 0.09)
	elif s == S.LUNGE:
		Sound.at("wolf_bite", self, 1.0, 1.0, 0.09)


# --- Look (stand-in: one drawing per view, moved by code) --------------------------------------

func _face_to(screen_dir: Vector2) -> void:
	if screen_dir.length() > 0.01:
		_face = screen_dir.normalized()


func _set_look(view: String, flip: bool) -> void:
	var tex: Texture2D = TEX[view]
	if sprite.texture != tex:
		sprite.texture = tex
	sprite.flip_h = flip
	var size := tex.get_size()
	sprite.offset = Vector2(-size.x * 0.5, -size.y + 4.0)   # paws on the node's origin


func _animate(delta: float) -> void:
	if view:
		_animate_drawn(delta)
		return
	if state != S.DEAD:
		var f := _face
		if absf(f.x) >= absf(f.y) * 1.1:
			_set_look("side", f.x < 0.0)
		else:
			_set_look("front" if f.y > 0.0 else "back", false)
	var squash := Vector2.ONE
	var lift := 0.0
	var tilt := 0.0
	var tint := Color.WHITE
	var speed := velocity.length()
	match state:
		S.CHASE:
			_run_phase += delta * clampf(speed / 290.0, 0.0, 1.4) * 13.0
			if speed > 40.0:
				lift = absf(sin(_run_phase)) * 7.0
				tilt = sin(_run_phase) * 0.035
				squash = Vector2(1.0 + 0.03 * cos(_run_phase * 2.0), 1.0 - 0.03 * cos(_run_phase * 2.0))
		S.WINDUP:
			var k := minf(_t / 0.18, 1.0)
			squash = Vector2(1.0 + 0.07 * k, 1.0 - 0.13 * k)
			look.position.x = sin(_t * 70.0) * 2.0 * k
			tint = Color.WHITE.lerp(Color(1.6, 0.78, 0.72), 0.3 + 0.35 * (1.0 + sin(_t * 24.0)))
		S.LUNGE:
			squash = Vector2(1.16, 0.9)
			lift = sin(minf(_t / lunge_time, 1.0) * PI) * 16.0
			tilt = -0.12 if _face.x >= 0.0 else 0.12
		S.STAGGER:
			squash = Vector2(0.94, 1.04)
			look.position.x = sin(_t * 60.0) * 3.0 * maxf(0.0, 1.0 - _t / 0.3)
	if state != S.WINDUP and state != S.STAGGER:
		look.position.x = 0.0
	if state != S.DEAD:
		look.scale = squash * look_scale
		look.rotation = tilt
		look.position.y = -lift
		var c := tint.lerp(Color(2.2, 2.2, 2.2), _flash)
		c.a = look.modulate.a
		look.modulate = c


## The drawn wolf: one move per state, stretched to the state's own length so the timing stays the tuned one.
func _animate_drawn(delta: float) -> void:
	var speed := _floor(velocity).length()
	match state:
		S.CHASE:
			if speed < 40.0:
				view.play("idle")
			elif _pacing and target:
				var side := _floor(velocity).cross(_floor(target.global_position - global_position))
				view.play("prowl_r" if side > 0.0 else "prowl_l")      # y points down: a positive turn is to its right
			else:
				view.play("run")
		S.WINDUP:
			view.play("windup", _crouch)
		S.LUNGE:
			view.play("lunge", lunge_time)
		S.RECOVER:
			view.play("recover", recover_time)
		S.STAGGER:
			view.play("knock" if _last_slam else "hit", 0.9 if _last_slam else 0.3, _t <= delta * 1.5)   # each blow starts it over
		S.SPAWN:
			view.play("idle")
		S.HELD:                                    # it tears at them
			view.play("hit" if _t < 0.3 else "idle", 0.3 if _t < 0.3 else 0.0)
	look.position.x = sin(_t * 41.0) * 2.4 * (0.35 + 0.65 * absf(sin(_t * 5.0))) if state == S.HELD else 0.0
	if state != S.DEAD:
		view.face(_face)
	view.advance(delta, speed)
	var tint := Color.WHITE
	if state == S.WINDUP:                       # the warning still reads at a glance
		tint = Color.WHITE.lerp(Color(1.35, 0.86, 0.84), 0.12 + 0.16 * (1.0 + sin(_t * 24.0)))
	var c := tint.lerp(Color(2.2, 2.2, 2.2), _flash)
	c.a = look.modulate.a
	view.modulate = Color(c.r, c.g, c.b)


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / ISO)


static func _screen(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y * ISO)
