class_name Tornado
extends CharacterBody2D
## Lofi's tornado. He whirls round in the air, and as he lands it rises in front of him and goes after whoever is nearest by itself.
##   small everybody with whirl(seconds): drawn in, carried round off his feet, helpless, and hurt about twice a second for as long as it stands (whirled.gd): a yeti two levels above
##          Lofi just gets through one of them
##   giant whoever has only prick(damage, at): it runs after him and tears at him while it touches him, a share of his whole health that grows with Lofi's level, as the
##          vines' thorns do. It neither holds him nor slows him down
##   ice: lake and pond break under it piece by piece (IcePatch.storm), what is made of ice bursts (Breakable, the gate only when his own blows could)
## Half as strong and half as often as at first.
## Everybody else it touches is only hurt. It is a body that walls stop, so it never leaves the ground, and nobody it carries does either (reach); only open water doesn't
## stop it, and whoever it drops there goes in.
## Whatever is a pair here is [level 1, top level], and evenly between them (Growth.grows).
## He buys it at the workshop (TradePage), and then it is his in the story, in survival and in the hunt. What there is to see: SHOW.

static var live := true

const SHOW := preload("res://scripts/fx/tornado_show.gd")
const WHIRLED := preload("res://scripts/player/whirled.gd")
const BLAST := preload("res://scripts/fx/blast.gd")
const ISO := 0.5
const AHEAD := 330.0                    ## floor px from him to where it rises
const LASTS := [6.0, 9.0]               ## seconds it stands
const WAIT_LEAST := 14.0                ## seconds until the next one at the top level (at level 1: tuning.tornado_cooldown)
const CATCHES := [300.0, 390.0]         ## floor px: whoever is this near is drawn in
const BLOWS := [10.0, 19.0]             ## so many blows of 1 for whoever is in it from the beginning to the end (the vines: 2). What a blow is worth grows with him anyway (Growth.lofi_blow)
const LATE := 0.5                       ## seconds until the first of them
const ICE_BLOW := 2                     ## for crystals and the frozen gate, twice a second
const RISES := 0.22                     ## seconds before it catches the first one
const SEEKS := 900.0                    ## floor px: it goes after enemies this near ...
const LEASH := 1000.0                   ## ... and no further from where it rose than this, but for a giant
const SPEED := 520.0                    ## floor px a second: a little faster than Lofi and whoever runs after him (it hurried behind them at 400 and missed one in ten) ...
const AHEAD_OF := 0.6                   ## ... and it runs to where they will be, at most so many seconds from now
const ROAMS := 230.0                    ## the same when nobody is left to go after: it runs on in bends, it never just stands there
const STAYS := 640.0                    ## floor px from Lofi: there it turns round then
const BREAKS := 170.0                   ## floor px from its middle: so far the ice of a lake breaks
const GRINDS := 130.0                   ## px: things of ice this near burst
const AFTER_GIANTS := 640.0             ## the mammoth walks 280 and charges 1020: it falls behind then, and comes up again
const TOUCHES := 190.0                  ## floor px from its middle to a giant's nearest leg: it has him
const LETS_GO := 1500.0                 ## a giant that has got away so far is forgotten
const WIDE := 36.0                      ## px: its own body, for the walls
const BACK := 0.81                      ## the camera sits so much further back while it stands (Room.wide): it is taller than the mammoth
## What one of them takes from a giant, as a share of his whole health, if it is at him all the time: somewhat more than the vines', but there are far
## fewer of these.
const TEARS_FIRST := 0.02               ## Lofi at level 1 ...
const TEARS_TEN := 0.05                 ## ... at level 10 ...
const TEARS_MORE := 0.006               ## ... and so much more with every level after that
const TEARS_MOST := 0.12

var over := false                       ## it flies apart: whoever it carries comes down (Whirled)
var level := 1                          ## Lofi's, when he made it
var water: Array[RID] = []              ## the walls round open water, which don't stop it
var heading := Vector2.RIGHT            ## the way it runs, on the floor
var lofi: Lofi
var prey: Node2D                        ## whom it goes after
var _t := 0.0
var _born := Vector2.ZERO
var _show: Node2D
var _room: Room                         ## whose camera has stepped back for it
var _next := 0.0                        ## seconds until it hurts those it can't carry again
var _owed := 0.0                        ## what the giant has still to take: whole points as they come together
var _look := 0.0
var _hum := 0.0
var _grind := 0.0
var _bites := 0
static var _waiting: Node2D             ## what there is to see is made while he whirls, so nothing stutters when it rises


## What one of them takes from a giant at this level of Lofi's.
static func tears(level: int) -> float:
	return minf(TEARS_TEN + TEARS_MORE * (level - 10), TEARS_MOST) if level >= 10 else lerpf(TEARS_FIRST, TEARS_TEN, (level - 1) / 9.0)


static func lasts(at := Growth.level) -> float:
	return Growth.grows(LASTS[0], LASTS[1], at)


static func catches(at := Growth.level) -> float:
	return Growth.grows(CATCHES[0], CATCHES[1], at)


static func blows(at := Growth.level) -> int:
	return roundi(Growth.grows(BLOWS[0], BLOWS[1], at))


## Seconds between two of them.
static func every(at := Growth.level) -> float:
	return (lasts(at) - LATE) / blows(at)


## Has he bought it, and is it in the game? (Its pictures are only loaded for somebody who has it.)
static func known() -> bool:
	if live and Progress.owned.has("tornado"):
		SHOW.load_up()
		return true
	return false


## Too big to be carried. (The vines ask for prick() alone, but the elk has that too, and the tornado is strong enough for an elk.)
static func giant(e: Node) -> bool:
	return e.has_method("prick") and not e.has_method("whirl")


## How far a body this wide gets from here to there before a wall stops it. through: walls that don't count.
static func reach(space: PhysicsDirectSpaceState2D, from: Vector2, to: Vector2, wide: float, through: Array[RID] = []) -> Vector2:
	# first its middle alone: a wall that the body already touches where it begins doesn't count for cast_motion(), and it would go right through
	var long := from.distance_to(to)
	if long < 0.01:
		return from
	var way := (to - from) / long
	var wall := space.intersect_ray(PhysicsRayQueryParameters2D.create(from, from + way * long * 10.0, 1, through))
	if not wall.is_empty():
		var off := (from - (wall["position"] as Vector2)).dot(wall["normal"])      # so far its middle is from that wall now; it may come this near to it:
		to = from + way * minf(long, maxf(off - minf(wide, off * 0.9), 0.0) / maxf(-way.dot(wall["normal"]), 0.0001))
	var body := CircleShape2D.new()
	body.radius = wide
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = body
	q.collision_mask = 1
	q.exclude = through
	q.transform = Transform2D(0.0, from)
	q.motion = to - from
	return from + (to - from) * space.cast_motion(q)[0]


## The walls that stand round open water where ice was (IcePatch).
static func waters(tree: SceneTree) -> Array[RID]:
	var out: Array[RID] = []
	for ice in tree.get_nodes_in_group("ice"):
		if ice is IcePatch and (ice as IcePatch)._walls:
			out.append((ice as IcePatch)._walls.get_rid())
	return out


static func _spot(who: Lofi) -> Vector2:
	var way := Vector2(who.aim.x, who.aim.y / ISO).normalized()
	return reach(who.get_world_2d().direct_space_state, who.global_position, who.global_position + Vector2(way.x, way.y * ISO) * AHEAD, WIDE, waters(who.get_tree()))


## He begins to whirl: what one will see gets ready.
static func ready_up(who: Lofi) -> void:
	_waiting = SHOW.ready_up(who.get_parent(), _spot(who), who._px_per_m())


## He lands: here it is. (At a high level the next one is ready before the last one has gone: there is never more than one.)
static func release(who: Lofi) -> Tornado:
	for old in who.get_tree().get_nodes_in_group("tornado"):
		(old as Tornado).stop()
	var w := Tornado.new()
	w.name = "Tornado"
	w.lofi = who
	w.level = Growth.level
	w.heading = Vector2(who.aim.x, who.aim.y / ISO).normalized()
	w.water = waters(who.get_tree())
	w.position = _spot(who)
	if not is_instance_valid(_waiting) or _waiting.is_queued_for_deletion() or _waiting.get_parent() != who.get_parent():
		ready_up(who)
	w._show = _waiting
	_waiting = null
	who.get_parent().add_child(w)
	return w


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var c := CollisionShape2D.new()
	c.shape = CircleShape2D.new()
	(c.shape as CircleShape2D).radius = WIDE - 4.0
	add_child(c)
	add_to_group("tornado")
	for ice in get_tree().get_nodes_in_group("ice"):
		if ice is IcePatch and (ice as IcePatch)._walls:
			add_collision_exception_with((ice as IcePatch)._walls)
	_born = global_position
	_show.start(global_position)
	BLAST.strike(get_parent(), global_position, heading, lofi._px_per_m(), 1.0, {}, Vector3(2.0, 2.0, 2.0), true)      # it breaks out of the ground with the fire of his slam
	_step_back()


func _physics_process(delta: float) -> void:
	_t += delta
	if over:
		if _t > 0.5:                                              # (those it carried have looked where they come down by now)
			queue_free()
		return
	var long := lasts(level)
	if _t >= long or not is_instance_valid(lofi) or lofi.state == Lofi.State.DEAD:
		stop()
		return
	if _t >= RISES:
		_catch()
		_move(delta)
		_tear(delta)
		_break_ice(delta)
	_show.go(global_position)
	_hum -= delta
	if _hum <= 0.0:                                               # its roar comes with it
		_hum = 0.1
		var ear := Sound.from_places(lofi, [global_position], 3400.0)      # (a storm is loud from far away)
		Sound.loop("tornado_loop", ear.x * smoothstep(0.0, 0.4, _t) * (1.0 - smoothstep(long - 0.5, long, _t)), ear.y)


## It flies apart.
func stop() -> void:
	if over:
		return
	if is_instance_valid(prey) and giant(prey) and int(prey.get("hp")) > 0:
		_prick(int(_owed + 0.0001))                               # what it still had for him
	over = true
	_t = 0.0
	velocity = Vector2.ZERO
	_come_back()
	Sound.loop("tornado_loop", 0.0)
	Sound.at("tornado_end", self)
	if is_instance_valid(_show):
		_show.stop()


## The camera makes room for it. Whoever has moved it already (the mammoth's fight) keeps it.
func _step_back() -> void:
	var n: Node = lofi
	while n and not n is Room:
		n = n.get_parent()
	if n and (n as Room).wide == 1.0:
		_room = n
		_room.wide = BACK


func _come_back() -> void:
	if is_instance_valid(_room) and _room.wide == BACK:
		_room.wide = 1.0
	_room = null


func _exit_tree() -> void:
	_come_back()
	if not over:                                                  # the level was left in the middle of it
		Sound.loop("tornado_loop", 0.0)
		if is_instance_valid(_show):
			_show.stop()


# --- whom it gets --------------------------------------------------------------------------------------------------------

func _catch() -> void:
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		if e.has_method("whirl") and _off(e.global_position) <= catches(level) and _there(e) and e.get_node_or_null("Whirled") == null and _sees(e.global_position):
			WHIRLED.into(e, self)


## Is he in the world just now? (The assassin between his two portals isn't, and whoever only just comes fades in first: caught before that he would stay half see-through.)
static func _there(e: Node2D) -> bool:
	var view: Variant = e.get("view")
	var look: Variant = e.get("look")
	return int(e.get("hp")) > 0 and e.is_visible_in_tree() and (view == null or (view as CanvasItem).visible) and (look == null or (look as CanvasItem).modulate.a > 0.98)


## Nothing solid between them.
func _sees(p: Vector2) -> bool:
	var way := PhysicsRayQueryParameters2D.create(global_position, p + Ground.FEET, 1, water)
	return get_world_2d().direct_space_state.intersect_ray(way).is_empty()


## Floor px from its middle.
func _off(p: Vector2) -> float:
	var d := p - global_position
	return Vector2(d.x, d.y / ISO).length()


static func near_of(e: Node2D, from: Vector2) -> Vector2:
	return e.call("near_point", from) if e.has_method("near_point") else e.global_position


# --- after them ----------------------------------------------------------------------------------------------------------

func _move(delta: float) -> void:
	_look -= delta
	if _look <= 0.0 or not _wanted(prey):
		_look = 0.25
		prey = _choose()
	var want := Vector2.ZERO
	if prey:
		var to := near_of(prey, global_position) - global_position
		var way := Vector2(to.x, to.y / ISO)
		var fast := AFTER_GIANTS if giant(prey) else SPEED
		var goes: Variant = prey.get("velocity")
		if goes is Vector2 and not giant(prey):
			way += Vector2((goes as Vector2).x, (goes as Vector2).y / ISO) * minf(way.length() / fast, AHEAD_OF)
		var left := way.length() - (70.0 if giant(prey) else 0.0)
		want = way.normalized() * fast * clampf(left / 140.0, 0.0, 1.0)
		if way.length() > 1.0:
			heading = way.normalized()
	else:                                                         # nobody left: on it runs, in bends, and back when it gets far from him
		var home := lofi.global_position - global_position
		home.y /= ISO
		heading = Vector2.from_angle(rotate_toward(heading.angle(), home.angle(), 4.0 * delta)) if home.length() > STAYS else heading.rotated(1.2 * sin(_t * 1.9) * delta)
		want = heading * ROAMS
	velocity = velocity.move_toward(Vector2(want.x, want.y * ISO), 1900.0 * delta)
	_step()
	if prey == null and get_slide_collision_count() > 0:          # off a wall it turns like a top
		var n := get_last_slide_collision().get_normal()
		n = Vector2(n.x / ISO, n.y).normalized()
		if heading.dot(n) < 0.0:
			heading = heading.bounce(n)


## Like Ground.step(), only that open water doesn't stop it.
func _step() -> void:
	var was := global_position
	move_and_slide()
	if global_position.distance_squared_to(was) < 0.01:
		return
	var way := PhysicsRayQueryParameters2D.create(was + Ground.FEET, global_position + Ground.FEET, 1, water)
	if not get_world_2d().direct_space_state.intersect_ray(way).is_empty():
		global_position = was
		velocity = Vector2.ZERO


## Still worth going after? (Untyped: he may be gone by now.)
func _wanted(e: Variant) -> bool:
	if not is_instance_valid(e) or not (e as Node).is_in_group("enemies") or not _there(e):
		return false
	if giant(e):
		return _off(near_of(e, global_position)) < LETS_GO
	return e.get_node_or_null("Whirled") == null


## The nearest one it hasn't got yet. A giant it has once gone after it stays with; on the way it takes along whoever it meets.
func _choose() -> Node2D:
	if _wanted(prey) and giant(prey):
		return prey
	var best: Node2D = null
	var least := SEEKS
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		if not _wanted(e) or not _sees(e.global_position) and not giant(e):
			continue
		var d := near_of(e, global_position) - _born
		var off := _off(near_of(e, global_position))
		if off < least and (giant(e) or Vector2(d.x, d.y / ISO).length() < LEASH):
			least = off
			best = e
	return best


# --- those it can't carry ------------------------------------------------------------------------------------------------

func _tear(delta: float) -> void:
	var at_him := prey != null and giant(prey) and _off(near_of(prey, global_position)) <= TOUCHES
	if at_him:
		_owed += float(prey.get("max_hp")) * tears(level) * delta / (lasts(level) - RISES)
	_next -= delta
	if _next > 0.0:
		return
	_next = every(level)
	if at_him:
		_prick(int(_owed + 0.0001))
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		if not e.has_method("whirl") and not giant(e) and e.has_method("take_hit") and int(e.get("hp")) > 0 and _off(e.global_position) <= catches(level) * 0.7:
			var before := HitNumber.life(e)
			e.call("take_hit", 1, global_position, Vector2.ZERO)
			HitNumber.from_blow(get_parent(), e, e.global_position, before, 1)


# --- ice -----------------------------------------------------------------------------------------------------------------

func _break_ice(delta: float) -> void:
	_grind -= delta
	if _grind > 0.0:
		return
	_grind = 0.1
	var on_ice := false
	for ice in get_tree().get_nodes_in_group("ice"):
		if ice is IcePatch:
			(ice as IcePatch).storm(global_position, BREAKS)
			on_ice = on_ice or (ice as IcePatch).is_ice(global_position)
	_show.on_ice = on_ice
	_bites += 1
	if _bites % 5 != 1:                                           # twice a second at what stands there: crystals, the frozen gate
		return
	var near := CircleShape2D.new()
	near.radius = GRINDS
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = near
	q.collision_mask = 64
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.transform = Transform2D(0.0, global_position)
	for hit: Dictionary in get_world_2d().direct_space_state.intersect_shape(q):
		var thing := (hit["collider"] as Node).get_parent() as Breakable
		if thing and thing.kind == "ice":
			thing.take_hit(ICE_BLOW, global_position, Vector2.ZERO)      # (the village gate says by itself when it can't be broken)


func _prick(whole: int) -> void:
	if whole <= 0:
		return
	_owed -= whole
	var spot := near_of(prey, global_position)
	if prey.call("prick", whole, spot):
		HitNumber.pop(get_parent(), spot + Vector2(0, -90), whole * Growth.shown(prey))
