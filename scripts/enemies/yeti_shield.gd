extends YetiMob
## The spear and shield yeti: white, with Ullr's marks. His sheet: art_reference/cast/follower_sheet_a_white.png.
##   With his shield nothing hurts him, from no side: every blow goes into the shield. When it has had enough it bursts, he stands stunned for a moment, and from
##   then on he fights with the spear alone, and bleeds like everybody else.
## He never walks: he runs, and flash steps to his place like the hunter in the yard (SparPartner, whose blows these are). Snap into the coil, freeze with a glint on
## the point (that is when to read it), dart.
## Drawings: art/characters/yeti_shield/ (art_3d/shield_render.sh). (No class_name: Encounter and Survival preload it.)

const BLOWS := SparPartner.BLOWS
const WITH := ["shield_thrust", "shield_bash"]
const WITHOUT := ["thrust", "jabs"]
const PLANKS := preload("res://art/fx/planks/planks.png")
const PLANK := [Rect2(2, 2, 40, 120), Rect2(46, 2, 40, 120), Rect2(90, 2, 40, 120), Rect2(134, 2, 40, 120), Rect2(178, 2, 40, 120), Rect2(222, 2, 40, 120)]      ## his shield in pieces
const STUNNED := 1.9                     ## seconds after it bursts
const SHUN := 1.0                       ## seconds he won't flash step after a blow on his shield: a whole chain can reach him

@export var shield := 9                 ## what it takes: a chain is worth 8 (five light blows and the slam's 3)
@export var tell := 0.24                ## seconds he freezes before the strike
var broken := false
var harder := 1.0                       ## his blows against the usual ones, in a survival wave
var foe := 0                            ## his level, if he comes from a place in the story (Growth)

var _move := ""
var _struck := {}
var _left := 0.0                        ## how long he still freezes
var _carry := 0.0                       ## floor px this blow carries him
var _hop := -1.0                        ## seconds into a flash step; under 0: in none
var _hop_dir := Vector2.ZERO            ## on the floor
var _hop_cool := 0.6
var _ghost := 0.0
var _block := 0.0                       ## how long he still braces behind the shield


func _init() -> void:
	who = "yeti_shield"
	max_hp = 7
	run_speed = 550.0
	stand_off = 255.0
	cooldown = Vector2(0.5, 1.1)


func strengthen(level: int) -> void:
	super(level)
	foe = level
	shield = Growth.foe_health(shield, level)


func toughen(health: float, blows: float) -> void:
	super(health, blows)
	shield = maxi(1, roundi(shield * health))
	harder = blows


func guards() -> bool:
	return not broken


func _named(m: String) -> String:
	if broken or m == "death":
		return m
	return "shield_block" if m == "hit" else "shield_" + m


func _stalk(delta: float, off_duty: bool) -> void:
	if off_duty:
		if _hop >= 0.0:
			_stand()
		velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
		view.play(_named("idle"))
		view.advance(delta)
		return
	var to := _floor(target.global_position - global_position)
	if _hop >= 0.0:
		_flash_step(to, delta)
		return
	_hop_cool -= delta
	_block -= delta
	if _block > 0.0:
		velocity = velocity.move_toward(Vector2.ZERO, 1300.0 * delta)
		_face = _turned(to, delta * 1.6)
		view.advance(delta)
		return
	var far := to.length()
	var mine: bool = _cool <= 0.0 and PACK.of(target).may_strike(self) and not detour.is_finite()
	if mine:
		var fits := (WITHOUT if broken else WITH).filter(func(m: String) -> bool: return far >= BLOWS[m]["from"] and far <= BLOWS[m]["to"])
		if not fits.is_empty():
			_begin(fits.pick_random(), to)
			return
		if far < 110.0 and _hop_cool <= 0.0:                       # on top of him, and the spear needs room
			_begin_step(-to.normalized())
			return
	_spread(delta)
	var goal := to if mine else to + Vector2.from_angle(_spot) * stand_off
	if detour.is_finite():
		goal = _floor(detour - global_position)
	var left := goal.length()
	if left > 150.0 and far < 760.0 and _hop_cool <= 0.0 and not detour.is_finite():      # to his place in one step, round Lofi rather than through him
		var way := goal.normalized()
		if absf(way.angle_to(to.normalized())) < 0.5 and not mine:
			way = way.rotated(0.9 if way.cross(to) < 0.0 else -0.9)
		_begin_step(way)
		return
	var running := left > (28.0 if view.move == _named("run") else 80.0)
	var want := goal.normalized() * run_speed if running else Vector2.ZERO
	velocity = velocity.move_toward(_screen(want + _separation() * walk_speed), 4200.0 * delta)
	view.play(_named("run" if running else "idle"))
	view.advance(delta, _floor(velocity).length() if running else 0.0)
	_face = _turned(_floor(velocity) if running and left > 200.0 else to, delta * 1.6)


# --- the flash step (Lofi's own speed, time and copies; pale ice instead of green) ---

func _begin_step(way: Vector2) -> void:
	_hop = 0.0
	_ghost = 0.0
	_hop_dir = way
	var side := _floor(_face).normalized().cross(way)
	var m := "hop_back" if _floor(_face).normalized().dot(way) < -0.7 else ("hop_r" if side > 0.0 else "hop_l")
	view.play(_named(m), 0.0, true)
	if m != "hop_back" and view.mirrored():                       # drawn the other way round, left is right
		view.play(_named("hop_l" if m == "hop_r" else "hop_r"), 0.0, true)
	collision_mask = 1                                            # through bodies, not through walls
	Fx.dust(get_parent(), global_position, _screen(-way), 7, 2.0, 0.5)
	Sound.at("flash", self)


func _flash_step(to: Vector2, delta: float) -> void:
	var tune: PlayerTuning = (target as Lofi).tuning
	_hop += delta
	_face = _turned(to, delta * 1.6)
	if _hop <= tune.flash_step_duration:
		velocity = _screen(_hop_dir) * tune.flash_step_speed
		_ghost -= delta
		if _ghost <= 0.0:
			_ghost = tune.afterimage_interval
			Fx.streaks(get_parent(), global_position, _screen(_hop_dir), Color(0.92, 0.96, 1.0, 0.6))
			view.afterimage(SparPartner.GHOST, tune.afterimage_life)
		view.at(lerpf(0.1, 0.24, _hop / tune.flash_step_duration))
		return
	if collision_mask == 1:
		collision_mask = 1 | 4
		velocity *= tune.flash_step_exit_speed_scale
		Fx.dust(get_parent(), global_position, _screen(_hop_dir), 5, 1.6, 0.45)
	velocity = velocity.move_toward(Vector2.ZERO, 5200.0 * delta)
	view.at(lerpf(0.26, 0.467, (_hop - tune.flash_step_duration) / SparPartner.LANDING))
	if _hop >= tune.flash_step_duration + SparPartner.LANDING * 0.7:
		_hop = -1.0
		_hop_cool = randf_range(0.5, 1.2)


## Whatever breaks into a flash step ends it.
func _go(s: S) -> void:
	if _hop >= 0.0 and s != S.STALK:
		_stand()
	super(s)


func _stand() -> void:
	_hop = -1.0
	collision_mask = 1 | 4


# --- his blows ---

func _begin(m: String, to: Vector2) -> void:
	_go(S.SWING)
	_move = m
	_clip = 0.0
	_struck = {}
	_left = tell / clampf(nerve, 0.75, 1.3)
	_aim = to.normalized()
	_measure(to)
	view.play(m, 0.0, true)
	Sound.at("yeti_breath", self, 1.0, 1.0, 0.07)


func _measure(to: Vector2) -> void:
	_carry = clampf(to.length() - float(BLOWS[_move]["stop"]), 0.0, float(BLOWS[_move]["dash"]))


func _strike() -> Vector2:                      # (YetiMob glows red until then)
	return Vector2(float(view.about(_move)["strikes"][0][0]), float(view.about(_move)["strikes"][-1][1]))


func _attack(delta: float, off_duty: bool) -> void:
	var to := _floor(target.global_position - global_position) if not off_duty else _aim
	var was := _clip
	var st: Array = view.about(_move)["strikes"]
	var coil := float(st[0][0]) - 0.034                          # the last drawing before the strike
	if _clip < coil:
		_clip = minf(_clip + delta * SparPartner.SNAP, coil)
		if _clip >= coil:
			Fx.glint(get_parent(), global_position + _screen(_aim) * 105.0 + Vector2(0, -92), 0.75, Color(0.9, 0.97, 1.0))
	elif _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			Sound.at("yeti_swing", self, 1.0, 1.15)
			Fx.dust(get_parent(), global_position, _screen(-_aim), 4, 1.1, 0.35)
			if _carry > 90.0:
				Fx.streaks(get_parent(), global_position, _screen(_aim), Color(0.92, 0.96, 1.0, 0.55))
	else:
		_clip += delta * (SparPartner.RECOVER if _clip > float(st[-1][1]) + 0.17 else 1.0)
	if _left > 0.07 and to != Vector2.ZERO:                      # until just before it he follows Lofi; after that a step aside is enough
		_face = _turned(to, delta * 1.8)
		_aim = to.normalized()
		_measure(to)
	velocity = _screen(_aim) * (_way(_clip) - _way(was)) * _carry / delta
	for i in st.size():
		if not _struck.has(i) and not off_duty and _clip >= float(st[i][0]) and was <= float(st[i][1]) + 0.05 and _lands(i, to):
			_struck[i] = true
			var damage := int(BLOWS[_move]["damage"])
			target.call("take_hit", Growth.foe_blow(damage, foe) if foe > 0 else roundi(damage * harder), global_position, _screen(_aim))
			Sound.at("yeti_hit", self)
	view.at(_clip)
	if _clip >= float(view.about(_move)["seconds"]):
		_staggers = 0
		_sent = -1.0
		_cool = randf_range(cooldown.x, cooldown.y) / nerve
		_hop_cool = randf_range(0.0, 0.3)
		_go(S.STALK)


## The share of a blow's way he has gone (0..1): nearly all of it in the few drawings of the strike.
func _way(t: float) -> float:
	var first := float(view.about(_move)["strikes"][0][0])
	return smoothstep(first - 0.034, first + 0.12, t)


## Is Lofi where the weapon is? Along the spear's line, or before the shield that pushes.
func _lands(i: int, to: Vector2) -> bool:
	if bool(target.get("invincible")):
		return false
	var reach := float(view.about(_move).get("reach", BLOWS[_move]["reach"])[i]) * PX + 20.0
	var along := to.dot(_aim)
	return along > -15.0 and along < reach and absf(to.cross(_aim)) < float(BLOWS[_move]["wide"]) + 22.0


# --- Lofi's blows ---

func take_hit(damage: int, from_position: Vector2, direction: Vector2) -> void:
	if state == S.DEAD or (_hop >= 0.0 and collision_mask == 1 and state == S.STALK):      # (mid flash step nothing touches him, as with Lofi)
		return
	if broken:
		super(damage, from_position, direction)
		return
	shield -= damage
	_hop_cool = maxf(_hop_cool, SHUN)
	Sound.at("dummy", self, 1.1, 0.8)
	var push := _floor(direction if direction != Vector2.ZERO else global_position - from_position).normalized()
	_chips(2 + damage, 0.55)
	if shield <= 0:
		_burst(push)
	elif state == S.STALK:
		velocity = _screen(push) * 170.0
		_block = 0.34
		view.play("shield_block", 0.0, true)


## The shield flies apart.
func _burst(push: Vector2) -> void:
	broken = true
	Sound.at("break_wood", self, 1.1, 0.9)
	Sound.at("yeti_hurt", self)
	_chips(12, 1.0)
	Fx.dust(get_parent(), global_position, _screen(push), 6, 1.6, 0.5)
	velocity = _screen(push) * 420.0
	if state == S.HELD:                                          # in the vines he can't even stagger
		return
	_blow_shape.set_deferred("disabled", true)
	_go(S.STAGGER)
	view.play("shield_break", STUNNED, true)


## Splinters of the shield: they fly up, spin, fall into the snow and fade.
func _chips(n: int, big: float) -> void:
	var at := global_position + _face * 34.0
	for i in n:
		var s := Sprite2D.new()
		s.texture = PLANKS
		s.region_enabled = true
		s.region_rect = PLANK[randi() % PLANK.size()]
		s.scale = Vector2.ONE * big * (randf_range(0.42, 0.62) if big > 0.9 else randf_range(0.16, 0.30))
		s.position = at + Vector2(randf_range(-26, 26), 0)
		s.offset = Vector2(0, -randf_range(60, 130) / s.scale.y)
		s.rotation = randf_range(-0.5, 0.5)
		s.z_index = 1
		get_parent().add_child(s)
		var out := _screen(Vector2.from_angle(randf() * TAU)) * randf_range(40, 150) * big
		var life := randf_range(0.45, 0.75)
		var tween := s.create_tween().set_parallel(true)
		tween.tween_property(s, "position", s.position + out, life)
		tween.tween_property(s, "offset:y", s.offset.y - randf_range(40, 110) / s.scale.y, life * 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(s, "offset:y", 0.0, life * 0.6).set_delay(life * 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(s, "modulate:a", 0.0, 0.5).set_delay(life + randf_range(0.6, 1.4))
		tween.chain().tween_callback(s.queue_free)
