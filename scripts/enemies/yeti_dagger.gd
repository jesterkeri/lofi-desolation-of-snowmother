extends YetiMob
## The dagger yeti, Ullr's assassin: small, fast and weak.
##   He runs round Lofi out of reach and never stands still for long. His turn: either he flash steps in and cuts twice, or he dives into a portal. Then a second
##   one opens behind Lofi, stands there for a moment, flares up, and he comes out of it with both daggers first. Turn round or step aside and he lands in the snow,
##   wide open.
## Drawings: art/characters/yeti_dagger/ (art_3d/dagger_render.sh). (No class_name: Encounter and Survival preload it.)

const PORTAL := preload("res://scripts/fx/portal.gd")
const BEHIND := 150.0                   ## floor px: how far behind Lofi the portal opens
const DIVE := 0.34                      ## seconds from the portal's opening until he is through it
const AWAY := 0.35                      ## seconds he is nowhere
const WARNING := 0.62                   ## seconds the second portal stands there before he comes out (longer for careful ones)
const LEAP := 235.0                     ## floor px his jump out of it carries him at most

@export var cut_damage := 6             ## each of two
@export var stab_damage := 14
@export var venom := 1                  ## what his poison takes from Lofi every second after any of them (Growth.venom)
## ten portals
## a minute against somebody who stands still, more against somebody who runs (until then 6.7 with 0.9 and 1.8 to 3 seconds, before that 4.4)
@export var portal_chance := 0.95
@export var portal_wait := Vector2(0.9, 1.7)     ## seconds from one portal to the next, at least

var _move := ""
var _struck := {}
var _hop := -1.0
var _hop_dir := Vector2.ZERO
var _hop_cool := 0.5
var _ghost := 0.0
var _gone := -1.0                       ## seconds since he began to dive; under 0: he is here
var _out := false                       ## the second portal is open
var _door: Node2D
var _exit := Vector2.ZERO
var _portal_cool := 1.5
var _carry := 0.0
var _swirl := 1.0


func _init() -> void:
	who = "yeti_dagger"
	kind = "dagger"
	max_hp = 5
	run_speed = 600.0
	stand_off = 360.0
	body_height = 0.9
	cooldown = Vector2(0.6, 1.3)


func _ready() -> void:
	super()
	PORTAL.load_up()
	_swirl = 1.0 if randf() < 0.5 else -1.0


func strengthen(level: int) -> void:
	super(level)
	cut_damage = Growth.foe_blow(kind, cut_damage, level)
	stab_damage = Growth.foe_blow(kind, stab_damage, level)
	venom = Growth.venom(level)


func at_it() -> bool:
	return super() or _gone >= 0.0


func committed() -> bool:
	return super() or _out                                       # his portal is open: now the others may come


func rested() -> bool:
	return super() and _gone < 0.0


func _stalk(delta: float, off_duty: bool) -> void:
	if _gone >= 0.0:
		_through(delta, off_duty)
		return
	if off_duty:
		if _hop >= 0.0:
			_stand()
		super(delta, true)
		return
	var to := _floor(target.global_position - global_position)
	if _hop >= 0.0:
		_flash_step(to, delta)
		return
	_hop_cool -= delta
	_portal_cool -= delta
	var far := to.length()
	var mine: bool = _cool <= 0.0 and PACK.of(target).may_strike(self) and not detour.is_finite()
	if mine:
		if _plan == S.SMASH and _portal_cool <= 0.0 and far > 150.0:
			_dive(to)
			return
		if far <= 215.0:
			_begin("cut", to)
			return
		if far < 560.0 and _hop_cool <= 0.0:                      # right up to him, a little to one side
			_begin_step(to.normalized().rotated(randf_range(-0.35, 0.35)))
			return
	_spread(delta)
	_spot += _swirl * 0.9 * delta                                 # round and round
	var goal := to if mine else to + Vector2.from_angle(_spot) * stand_off
	if detour.is_finite():
		goal = _floor(detour - global_position)
	elif not mine and far < 190.0 and _hop_cool <= 0.0:            # too close for him: gone
		_begin_step((-to.normalized()).rotated(randf_range(-0.8, 0.8)))
		return
	var left := goal.length()
	var running := left > (24.0 if view.move == "run" else 70.0)
	velocity = velocity.move_toward(_screen((goal.normalized() * run_speed if running else Vector2.ZERO) + _separation() * walk_speed), 3600.0 * delta)
	view.play("run" if running else "idle")
	view.advance(delta, _floor(velocity).length() if running else 0.0)
	_face = _turned(_floor(velocity) if running else to, delta * 1.8)


# --- the flash step ---

func _begin_step(way: Vector2) -> void:
	_hop = 0.0
	_ghost = 0.0
	_hop_dir = way
	var back := _floor(_face).normalized().dot(way) < -0.2
	view.play("hop_back" if back else "run", 0.0, true)
	if not back:
		_face = _screen(way).normalized()
	collision_mask = 1
	Fx.dust(get_parent(), global_position, _screen(-way), 6, 1.7, 0.5)
	Sound.at("flash", self, 0.9, 1.15)


func _flash_step(to: Vector2, delta: float) -> void:
	var tune := _his_tuning()
	_hop += delta
	if _hop <= tune.flash_step_duration:
		velocity = _screen(_hop_dir) * tune.flash_step_speed
		_ghost -= delta
		if _ghost <= 0.0:
			_ghost = tune.afterimage_interval
			Fx.streaks(get_parent(), global_position, _screen(_hop_dir), Color(0.75, 0.80, 1.0, 0.6))
			view.afterimage(Color(0.7, 0.9, 3.2, 0.6), tune.afterimage_life)      # the blue of his portals
		if view.move == "hop_back":
			view.at(lerpf(0.10, 0.27, _hop / tune.flash_step_duration))
		else:
			view.advance(delta, run_speed)
		return
	if collision_mask == 1:
		collision_mask = 1 | 4
		velocity *= tune.flash_step_exit_speed_scale
	velocity = velocity.move_toward(Vector2.ZERO, 5200.0 * delta)
	_face = _turned(to, delta * 2.5)
	if _hop >= tune.flash_step_duration + 0.07:
		_hop = -1.0
		_hop_cool = randf_range(0.5, 1.1)


## Whatever breaks into a flash step ends it.
func _go(s: S) -> void:
	if _hop >= 0.0 and s != S.STALK:
		_stand()
	super(s)


func _stand() -> void:
	_hop = -1.0
	collision_mask = 1 | 4


# --- the portals ---

func _dive(to: Vector2) -> void:
	_gone = 0.0
	_out = false
	_face = _screen(to.normalized()).normalized()
	_exit = global_position + _face * 84.0                         # (for now: where the first one stands)
	_door = PORTAL.open(get_parent(), _exit, PX, 0.46)
	Sound.at("vanish", self, 0.9, 0.8)
	view.play("run")


func _through(delta: float, off_duty: bool) -> void:
	_gone += delta
	if _gone < DIVE:                                              # in he goes
		velocity = (_exit - global_position) / maxf(DIVE - _gone, delta) * 0.9
		view.advance(delta, run_speed)
		look.modulate.a = clampf((DIVE - _gone) / 0.06, 0.0, 1.0)
		return
	if view.visible:
		view.visible = false
		velocity = Vector2.ZERO
		collision_layer = 0
		collision_mask = 0
		hurtbox.set_deferred("monitorable", false)
	if off_duty:                                                  # nobody left to stab: he comes out where he went in
		_appear()
		_go(S.STALK)
		return
	if _gone < DIVE + AWAY:
		return
	if not _out:
		_out = true
		_exit = _blind_spot()
		global_position = _exit                                    # (he is there already, unseen: whoever looks for the nearest enemy finds the portal)
		_door = PORTAL.open(get_parent(), _exit, PX)
		Sound.at("flash", self, 1.0, 0.62)
		return
	var open := _gone - DIVE - AWAY
	var wait := WARNING / clampf(nerve, 0.7, 1.25)
	if open >= wait - 0.20 and open - delta < wait - 0.20 and is_instance_valid(_door):
		_door.flare()
		Sound.at("dive", self, 1.0, 1.2)
	if open >= wait:
		if is_instance_valid(_door):
			_door.shut()
		var to := _floor(target.global_position - global_position)
		_appear()
		_begin("pounce", to if to != Vector2.ZERO else Vector2.RIGHT)


## Behind Lofi's back, on free ground.
func _blind_spot() -> Vector2:
	var face := Vector2.RIGHT
	if target is Lofi:
		face = _floor(Vector2.from_angle(Lofi.SECTORS.find((target as Lofi).facing) * PI / 4.0)).normalized()
	elif target is Golem:
		face = (target as Golem).front()
	var space := get_world_2d().direct_space_state
	for turn in [0.0, 0.7, -0.7, 1.4, -1.4, PI]:                    # straight behind him if there is room
		var way := _screen(-face.rotated(turn)) * BEHIND
		if Ground.clear_way(space, target.global_position, target.global_position + way * 1.25, 26.0, 4.0):      # (a little further than it stands, so that it never opens in a wall)
			return target.global_position + way
	return target.global_position


func _appear() -> void:
	_gone = -1.0
	_out = false
	view.visible = true
	look.modulate.a = 1.0
	collision_layer = 4
	collision_mask = 1 | 4
	hurtbox.set_deferred("monitorable", true)
	_portal_cool = randf_range(portal_wait.x, portal_wait.y)


# --- his blows ---

func _begin(m: String, to: Vector2) -> void:
	_go(S.SWING if m == "cut" else S.SMASH)
	_move = m
	_clip = 0.0
	_struck = {}
	_aim = to.normalized()
	_face = _screen(_aim).normalized()
	_carry = clampf(to.length() - 70.0, 0.0, LEAP if m == "pounce" else 130.0)
	view.play(m, 0.0, true)
	view.at(0.0)
	if m == "cut":
		Sound.at("yeti_breath", self, 0.7, 1.35, 0.07)


func _strike() -> Vector2:
	return Vector2(float(view.about(_move)["strikes"][0][0]), float(view.about(_move)["strikes"][-1][1]))


func _attack(delta: float, off_duty: bool) -> void:
	var st: Array = view.about(_move)["strikes"]
	var first := float(st[0][0])
	var was := _clip
	_clip += delta * (clampf(nerve, 0.8, 1.15) * (1.0 if _move == "pounce" else 0.72) if _clip < first else (1.0 if _clip < float(st[-1][1]) + 0.1 else 0.85))
	var to := _floor(target.global_position - global_position) if not off_duty else _aim
	if _move == "cut" and _clip < first - 0.10 and to != Vector2.ZERO:       # until just before it he follows Lofi
		_aim = to.normalized()
		_face = _turned(to, delta * 1.8)
		_carry = clampf(to.length() - 70.0, 0.0, 130.0)
	if was < first - 0.06 and _clip >= first - 0.06:
		Sound.at("yeti_swing", self, 0.8, 1.5)
	var share := func(t: float) -> float: return smoothstep(0.0, first + 0.03, t) if _move == "pounce" else smoothstep(first - 0.05, first + 0.16, t)
	velocity = _screen(_aim) * (share.call(_clip) - share.call(was)) * _carry / delta
	for i in st.size():
		if not _struck.has(i) and not off_duty and _clip >= float(st[i][0]) and was <= float(st[i][1]) + 0.04 and not bool(target.get("invincible")) \
				and to.length() < 118.0 and (to.length() < 40.0 or to.normalized().dot(_aim) > 0.35):
			_struck[i] = true
			var had := int(target.get("hp"))
			target.call("take_hit", stab_damage if _move == "pounce" else cut_damage, global_position, _screen(_aim))
			if int(target.get("hp")) < had and target.has_method("poison"):      # his blades are poisoned
				target.call("poison", venom)
			Sound.at("yeti_hit", self, 0.9, 1.25)
	view.at(_clip)
	if _clip >= float(view.about(_move)["seconds"]):
		_staggers = 0
		_sent = -1.0
		_cool = randf_range(cooldown.x, cooldown.y) / nerve
		_plan = S.SMASH if randf() < portal_chance else S.SWING
		_go(S.STALK)
		_begin_step((-to.normalized()).rotated(randf_range(-0.5, 0.5)))       # and away from him


func take_hit(damage: int, from_position: Vector2, direction: Vector2) -> void:
	if _gone >= DIVE or (_hop >= 0.0 and collision_mask == 1 and state == S.STALK):
		return
	if _gone >= 0.0:                                              # caught on his way in
		_appear()
	super(damage, from_position, direction)


func hold(seconds: float) -> void:
	if _gone >= DIVE:
		return
	if _gone >= 0.0:
		_appear()
	super(seconds)


func _exit_tree() -> void:
	if is_instance_valid(_door) and _out:
		_door.shut()
