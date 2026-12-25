extends "res://scripts/enemies/hunter_mob.gd"
## The hunter with the spears: he keeps his distance and throws (one sees it coming, and steps aside or rolls under it). Whoever gets close to him he thrusts at, and
## springs back.

const REACH := 1.81 * PX + 14.0         ## the point, from where he stands (art_3d/weapon_reach.py, bent forward by thrust_low.py)
const BEGINS := 350.0                   ## floor px: his step carries him nearer
const THROWS := Vector2(340.0, 740.0)   ## floor px: from here he throws
const LETS_GO := 0.467                  ## seconds into the throw: the first drawing with an empty hand
const AIMS := 0.31                      ## ... and from here on he no longer follows Lofi

var _throw_cool := 0.6
var _at := Vector2.ZERO                 ## where he throws it


func _init() -> void:
	super()
	who = "hunter_spear"
	kind = "spearman"
	weapon = "spear"
	max_hp = 4
	damage = 10
	stand_off = 500.0
	wary = 0.4


func _physics_process(delta: float) -> void:
	_throw_cool -= delta
	super(delta)


func _his_turn(to: Vector2, far: float) -> bool:
	if far <= BEGINS:
		_begin("thrust", to)
		return true
	if far >= THROWS.x and far <= THROWS.y and _throw_cool <= 0.0 and _free_line():
		_throw_cool = randf_range(2.4, 3.6)
		_begin("throw_spear", to)
		return true
	return false


## To where he can throw from; when his next spear isn't ready he comes to thrust.
func _from_where(to: Vector2) -> Vector2:
	if _throw_cool > 0.5:
		return to
	return to - to.normalized() * lerpf(THROWS.x, THROWS.y, 0.6)


func _free_line() -> bool:
	var way := PhysicsRayQueryParameters2D.create(global_position + Ground.FEET, target.global_position + Ground.FEET, 1)
	return get_world_2d().direct_space_state.intersect_ray(way).is_empty()


## Two steps run-up; shorter ones when Lofi is near.
func _steps() -> float:
	return 1.0 if _move != "throw_spear" else clampf((_floor(target.global_position - global_position).length() - 210.0) / 330.0, 0.15, 1.0) if target and is_instance_valid(target) else 0.5


func _blow_at(st: Vector2, was: float, to: Vector2, off_duty: bool) -> void:
	if _move == "throw_spear":
		if _clip < AIMS or was < AIMS:
			_at = target.global_position + ((target.get("velocity") as Vector2) * 0.22 if target is CharacterBody2D else Vector2.ZERO) if not off_duty else global_position + _screen(_aim) * 500.0
		if was < LETS_GO and _clip >= LETS_GO:
			THROWN.throw_from(self, weapon, _at, damage, target if not off_duty else null)
			Sound.at("yeti_swing", self, 0.9, 1.5)
		return
	if not off_duty and not _struck and _clip >= st.x and was <= st.y and _reaches(to, REACH, 40.0):
		_hit_him()
	if was < st.y + 0.12 and _clip >= st.y + 0.12 and to.length() < 260.0 and _spring_cool <= 1.0:      # and away from him again
		_sent = -1.0
		_cool = randf_range(cooldown.x, cooldown.y) / nerve
		_go(S.STALK)
		_begin_spring(to)
