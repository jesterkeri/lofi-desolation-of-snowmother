extends RefCounted
## Whom Lofi means. At most one enemy, looked for anew ten times a second and whenever a blow begins, never held on to: his strikes, his vines and his
## tornado go at him, and FoeTags puts gold corners round his level. Running, rolling and dashing know nothing of it: Lofi faces where he runs.
##   the stick pushed whoever stands that way, the closer to it the better, and of two alike the nearer one. Nobody there: nobody is meant, and the blow goes that way
##   let go the one he was pushed at last; else whoever is within reach, also behind him, but rather the near ones and those in front. Further off only somebody
##                      straight ahead
##   the right stick (on a phone the aim stick) whoever he aims at; how near counts only half as much
##   the mouse the cursor aims, as it always did: whoever is under it is marked, that is all
## Never somebody behind a rock, in his tornado or between two portals, never a fox, and beyond his reach nobody one doesn't see on the screen. Whoever is about to strike
## him comes a little sooner.
## What players of that game complain about is what these rules are for: a target that changes in the middle of a combo (target_keep), one far away while others bite
## (target_near), a hero who spins round to somebody one runs from (target_angle), the nearest one taken although the right stick points at another.
## The numbers: PlayerTuning, group "Target". (No class_name: Lofi preloads it. lofi.meant.foe() is the one, or null.)

const ISO := 0.5
const FLAT := 0.8                       ## he runs flatter over the screen than the stick points (tuning.vertical_speed_scale): what the player means lies between the two
const BROAD := 45.0                     ## floor px to both sides of somebody: a crate or a trunk doesn't hide him, a rock that covers these too does
const STILL := 0.9                      ## the one he means already may be a tenth further off, or further aside, than anybody else: nobody comes and goes right at the edge

var lofi: Lofi
var _foe: Variant = null                ## (untyped: he may be gone by now)
var _next := 0.0                        ## seconds until the next look round
var _ray := PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ZERO, 1)


func _init(who: Lofi) -> void:
	lofi = who


## The one he means just now, null = nobody.
func foe() -> Node2D:
	if not _there(_foe) or lofi.state == Lofi.State.DEAD:
		_foe = null                                                        # (somebody who is gone already is not null, and nobody may get hold of him)
	return _foe


## Every step. push = where the stick points, ZERO = let go.
func step(push: Vector2, delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		look(push)


## Looks round now. anywhere: with the stick let go it may be anybody in range, in front of him or not.
func look(push: Vector2, anywhere := false) -> Node2D:
	var was := foe()
	_foe = null
	_next = lofi.tuning.target_every
	if lofi.tuning.target_range <= 0.0 or lofi.state == Lofi.State.DEAD:
		return null
	var cursor := lofi.cursor_rules()
	var picture := lofi.get_viewport().get_canvas_transform().affine_inverse() * lofi.get_viewport().get_visible_rect()
	var least := INF
	for e: Node2D in lofi.get_tree().get_nodes_in_group("enemies"):
		if not _there(e):
			continue
		var to := Tornado.near_of(e, lofi.global_position) - lofi.global_position
		var off := _off_cursor(e) if cursor else _off(e, to, push, anywhere, is_same(e, was))
		if is_same(e, was):
			off -= lofi.tuning.target_keep
		if off < least and (cursor or _sees(to, picture)):
			least = off
			_foe = e
	return _foe


## Can he be meant at all? (A fox is nobody's enemy: it has no target.)
static func _there(e: Variant) -> bool:
	if not is_instance_valid(e) or not (e as Node).is_in_group("enemies") or not "target" in e or int(e.get("hp")) <= 0 or (e as Node).has_node("Whirled"):
		return false
	if e is Mammoth and (e as Mammoth).state in [Mammoth.S.WAIT, Mammoth.S.ACT]:      # it has its scene first, and nothing hurts it until then
		return false
	var body: Variant = e.get("view")
	return (e as CanvasItem).is_visible_in_tree() and (not body is CanvasItem or (body as CanvasItem).visible)


## How far somebody who stands there (seen from Lofi) is from being the one: 0 = just him, INF = it can't be him. his = he is the one already.
func _off(e: Node2D, to: Vector2, push: Vector2, anywhere: bool, his: bool) -> float:
	var t := lofi.tuning
	var still := STILL if his else 1.0
	var far := Vector2(to.x, to.y / ISO).length()
	var aims := lofi._aim_stick != Vector2.ZERO
	var free := push == Vector2.ZERO and not aims
	var way := lofi._aim_stick if aims else (lofi.aim if free else Vector2(push.x, push.y * FLAT))
	var beside := rad_to_deg(absf(way.angle_to(to)))                       # on the screen, as the player sees it
	var out := clampf((far * still - t.target_near) / maxf(t.target_range - t.target_near, 1.0), 0.0, 1.0)      # 0 = a strike gets there, 1 = at the end of the range
	var give := INF
	if not free:
		give = lerpf(t.target_angle_aimed if aims else t.target_angle, t.target_angle_far, out)
	elif out > 0.0 and not anywhere:
		give = t.target_angle_far
	if far * still > t.target_range or beside * still > give:
		return INF
	var near := far / t.target_near
	near = maxf(near, 2.0 * near - 1.0) - (t.target_threat if _strikes(e) else 0.0)      # (what no strike reaches counts double)
	if free:                                                               # (whichever way Lofi looks by now, the one he was pushed at last stays the one)
		return near + (0.0 if his else t.target_facing * beside / 180.0)
	return near * t.target_nearness * (0.5 if aims else 1.0) + beside / give


## With the mouse: how far the cursor is from his body, 1 = target_cursor px.
func _off_cursor(e: Node2D) -> float:
	var at := lofi.global_position + lofi._to_cursor()
	var feet := Tornado.near_of(e, at)
	var off := at.distance_to(Geometry2D.get_closest_point_to_segment(at, feet, feet - Vector2(0, FoeTags.tall(e) * 0.8))) / lofi.tuning.target_cursor
	return off if off <= 1.0 else INF


## Is he drawing back, or on his way already?
static func _strikes(e: Node2D) -> bool:
	return e is DireWolf and (e as DireWolf).state in [DireWolf.S.WINDUP, DireWolf.S.LUNGE] or e is YetiMob and (e as YetiMob).state in [YetiMob.S.SWING, YetiMob.S.SMASH]


## Is somebody who stands there on the screen (or within reach), and nothing solid before him?
func _sees(to: Vector2, picture: Rect2) -> bool:
	if Vector2(to.x, to.y / ISO).length() > lofi.tuning.target_near and not picture.has_point(lofi.global_position + to + Vector2(0, -50)):
		return false
	var space := lofi.get_world_2d().direct_space_state
	var side := Vector2(-to.y / ISO, to.x).normalized() * BROAD
	_ray.from = lofi.global_position + Ground.FEET
	for k: float in [0.0, 1.0, -1.0]:
		_ray.to = _ray.from + to + Vector2(side.x, side.y * ISO) * k
		if space.intersect_ray(_ray).is_empty():
			return true
	return false
