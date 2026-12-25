extends "res://scripts/enemies/hunter_mob.gd"
## The hunter with the club: he runs in and brings it down in front of him with both hands.

const REACH := 1.19 * PX + 24.0         ## how far the club comes, from where he stands (measured in the 3D model, art_3d/weapon_reach.py)
const LANDS := 0.467                    ## seconds into his blow: the drawing with the club down
const BEGINS := 285.0                   ## floor px: his step carries him 0.4 m nearer


func _init() -> void:
	super()
	who = "hunter_club"
	kind = "clubber"
	weapon = "club"
	max_hp = 5
	damage = 12
	stand_off = 300.0


func _his_turn(to: Vector2, far: float) -> bool:
	if far > BEGINS:
		return false
	_begin("swing", to)
	return true


func _blow_at(_st: Vector2, was: float, to: Vector2, off_duty: bool) -> void:
	if not off_duty and not _struck and _clip >= LANDS and was <= LANDS + 0.06 and _reaches(to, REACH, 66.0):
		_hit_him()
	if was < LANDS and _clip >= LANDS:                # it hits the ground
		Sound.at("yeti_smash", self, 0.6, 1.3)
		Fx.dust(get_parent(), global_position + _screen(_aim) * REACH * 0.85, _screen(_aim), 5, 1.5, 0.45)
