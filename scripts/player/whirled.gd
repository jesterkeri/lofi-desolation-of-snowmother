extends Node
## One enemy in Lofi's tornado (Tornado): drawn in, carried round and round off his feet, hurt twice a second, and thrown out when it ends or when he is beaten. It is
## his child, so it goes with him, and it lets him down by itself as soon as the tornado is gone, for whatever reason: nobody stays up there.
## He keeps his own state and drawings; this only says where he is, how high, and which drawing he hangs in there with. It runs after him in every step.
## (No class_name: Tornado preloads it.)

const ISO := 0.5
const DRAWN_IN := 0.38                  ## seconds from his place to his way round
const TURN := 7.6                       ## radians a second round it, the way it turns: from left to right before it (one turn and a fifth, like its sound)
const NEAR := 185.0                     ## floor px from its middle ...
const FAR := 265.0                      ## ... to the outermost of them
const HIGH := Vector2(80.0, 290.0)      ## px he is lifted off his feet, between these two
const OUT := 0.46                       ## seconds he flies when it lets go of him
const THROWS := 190.0                   ## floor px he is thrown, alive; beaten ones half as far again
const DAZED := 0.35                     ## seconds he still lies there after that
const HEARD := 340                      ## ms at least between two of its blows that one hears, however many it carries: the wind is to be heard, not a rattle on one beat
## The drawings he hangs in there with, by who he is: [move, from, till] in seconds of it, there and back; "round" = over and over (the cowards have a somersault of their own).
const POSES := {
	"dire_wolf": ["lunge", 0.07, 0.20], "yeti_club": ["smash", 0.60, 0.87], "yeti_dagger": ["pounce", 0.0, 0.10], "arctic_fox": ["pounce", 0.70, 0.95],
	"hunter_club": ["thrown", 0.20, 0.80, "round"], "hunter_spear": ["thrown", 0.20, 0.80, "round"]}

static var _heard := -HEARD
var by: Tornado
var view: BeastView
var _t := 0.0
var _a := 0.0                           ## where round it he is
var _from := 0.0                        ## floor px from its middle when it caught him
var _wide := NEAR
var _high := 0.0                        ## px off his feet
var _stands := 60.0                     ## px from the ground to the middle of him when he stands
var _level := 0.5                       ## 0..1: his own height in there
var _tumble := 0.0
var _spin := 1.0
var _next := 0.0
var _given := 0                         ## blows he has had
var _layer := 0                         ## his body, for the others: nobody walks against somebody who flies
var _room := 34.0                       ## px he needs round him
var _water: Array[RID] = []             ## open water is no wall for somebody in the air (Tornado.water)
var _thrown := -1.0                     ## seconds since it let go of him; under 0: it hasn't
var _at := Vector2.ZERO
var _to := Vector2.ZERO
var _was_high := 0.0
var _dead := false


## It has caught this one.
static func into(who: Node2D, tornado: Tornado) -> void:
	var w = new()
	w.name = "Whirled"
	w.by = tornado
	w.process_physics_priority = 10                               # after him
	who.add_child(w)
	w._begin(who)


func _begin(who: Node2D) -> void:
	view = who.get("view") as BeastView
	_water = by.water
	who.call("whirl", 0.3)
	var d := who.global_position - by.global_position
	var fl := Vector2(d.x, d.y / ISO)
	_a = fl.angle() if fl.length() > 1.0 else randf() * TAU
	_from = fl.length()
	_wide = randf_range(NEAR, FAR)
	_level = randf()
	_stands = float(who.get("body_height")) * 0.42 * BeastView.PX_PER_M if "body_height" in who else (150.0 if who.has_method("near_point") else 62.0 * (float(who.get("small")) if "small" in who else 1.0))
	_tumble = randf_range(-0.4, 0.4)
	_spin = randf_range(1.6, 3.0) * (1.0 if randf() < 0.5 else -1.0)
	_next = Tornado.LATE * randf_range(0.6, 1.3)                   # (not all of them on one beat)
	if who is CollisionObject2D:
		_layer = (who as CollisionObject2D).collision_layer
		(who as CollisionObject2D).collision_layer = 0
	if who is Mammoth or who.has_method("near_point"):            # (an elk needs more room)
		_room = 58.0
	Fx.dust(who.get_parent(), who.global_position, Vector2(-d.x, -d.y).normalized(), 4, 1.3, 0.4)


func _physics_process(delta: float) -> void:
	var who := get_parent() as Node2D
	_t += delta
	if _thrown < 0.0 and int(who.get("hp")) <= 0:
		_dead = true
		_let_go(who)
	elif _thrown < 0.0 and (not is_instance_valid(by) or by.over):
		_let_go(who)
	if not who.is_physics_processing():                           # the water has taken him, or he lies there already
		_down(who)
		return
	if _thrown >= 0.0:
		_fall(who, delta)
		return
	who.call("whirl", 0.3)
	_next -= delta
	if _next <= 0.0 and _given < Tornado.blows(by.level):
		_next = Tornado.every(by.level)
		_given += 1
		_hurt(who)
		if int(who.get("hp")) <= 0:
			return
	# round it, closer and closer, up and down
	var u := clampf(_t / DRAWN_IN, 0.0, 1.0)
	_a -= TURN * delta * lerpf(0.45, 1.0, u)
	var off := lerpf(_from, _wide, 1.0 - pow(1.0 - u, 2.2))
	var middle := by.global_position
	who.global_position = Tornado.reach(who.get_world_2d().direct_space_state, middle, middle + Vector2(cos(_a), sin(_a) * ISO) * off, _room, _water)
	who.set("velocity", Vector2.ZERO)
	_high = lerpf(0.0, lerpf(HIGH.x, HIGH.y, 0.5 + 0.5 * sin(_t * 2.1 + _level * TAU)), smoothstep(0.0, 1.0, u))
	_tumble += _spin * delta
	_show(who, true)


## A blow of it.
func _hurt(who: Node2D) -> void:
	var before := HitNumber.life(who)
	who.call("take_hit", 1, by.global_position, Vector2.ZERO)
	HitNumber.from_blow(who.get_parent(), who, who.global_position + Vector2(0, 40.0 - _high), before, 1)
	if Time.get_ticks_msec() - _heard > HEARD:
		_heard = Time.get_ticks_msec()
		Sound.at("hit", who, 0.2, 1.05, 0.12)


## Which way he looks: along his way round.
func _show(_who: Node2D, whirls: bool) -> void:
	if view == null:
		return
	if whirls:
		var pose: Array = POSES.get(view.who, [])
		if pose.is_empty() and _who.has_method("_named"):         # (the shield yeti: he braces, with his shield or without)
			pose = [_who.call("_named", "hit"), 0.05, 0.30]
		if not pose.is_empty() and view.has(pose[0]):
			var long := float(pose[2]) - float(pose[1])
			view.play(pose[0])
			view.at(float(pose[1]) + (fmod(_t, long) if pose.size() > 3 else pingpong(_t * 0.5, long)))
		var way := Vector2(sin(_a), -cos(_a) * ISO).normalized()
		view.face(way)
		if "_face" in _who:
			_who.set("_face", way)
	var turn := _tumble if (POSES.get(view.who, []) as Array).size() < 4 else 0.25 * sin(_tumble)      # (whoever turns over in his drawings isn't turned by hand as well)
	if whirls:
		view.fly(_stands + _high, turn)
	else:                                                         # down, until this drawing stands (or lies) where it belongs
		var u := clampf(_thrown / OUT, 0.0, 1.0)
		view.fly(lerpf(_stands + _was_high, view.middle(), u * u) + 46.0 * sin(u * PI), turn * (1.0 - u))


# --- down again ----------------------------------------------------------------------------------------------------------

## Out he goes, the way he was flying, and no further than there is ground.
func _let_go(who: Node2D) -> void:
	_thrown = 0.0
	_at = who.global_position
	_was_high = _high
	_tumble = wrapf(_tumble, -PI, PI)
	var way := (Vector2(sin(_a), -cos(_a)) + Vector2(cos(_a), sin(_a)) * 0.8).normalized()
	_to = Tornado.reach(who.get_world_2d().direct_space_state, _at, _at + Vector2(way.x, way.y * ISO) * THROWS * (1.5 if _dead else 1.0), _room, _water)


func _fall(who: Node2D, delta: float) -> void:
	_thrown += delta
	var u := clampf(_thrown / OUT, 0.0, 1.0)
	who.global_position = _at.lerp(_to, u)
	who.set("velocity", Vector2.ZERO)
	if not _dead:
		who.call("whirl", DAZED)
	_show(who, false)
	if u >= 1.0:
		Fx.dust(who.get_parent(), who.global_position, Vector2.ZERO, 5, 1.4, 0.45)
		if not _dead:
			Sound.at("step_snow", who, 1.1, 0.6)
		_down(who)


## On his own feet, and everything as it was.
func _down(who: Node2D) -> void:
	if view and is_instance_valid(view):
		view.land()
	if who is CollisionObject2D and int(who.get("hp")) > 0:
		(who as CollisionObject2D).collision_layer = _layer
	name = "WhirledGone"
	queue_free()
	set_physics_process(false)
	for ice in get_tree().get_nodes_in_group("ice"):
		if ice is IcePatch and who.is_physics_processing():
			(ice as IcePatch).comes_down(who)
