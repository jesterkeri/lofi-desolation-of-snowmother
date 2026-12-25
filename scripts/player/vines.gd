class_name Vines
extends Node2D
## Lofi's vine attack. He plants his sword in the snow and thorny vines burst out of the ground in front of him. Whoever they reach is hurt, and held in place if he is small: an enemy
## that can be held has hold(seconds). Whoever is too big for that (prick(damage, at): the mammoth) keeps some of them round its legs and bleeds for six
## seconds (thorns.gd). He buys it at the workshop (TradePage), and then it is his in the story and in survival. This node is one burst: it finds who is
## in reach, hurts them, and goes when the vines have gone. What there is to see: SHOW. With his level they reach further, hold longer and are ready
## sooner.._MOST = at the top level (Growth.grows).

static var live := true

const SHOW := preload("res://scripts/fx/vine_show.gd")
const BLAST := preload("res://scripts/fx/blast.gd")
const THORNS := preload("res://scripts/player/thorns.gd")
const ISO := 0.5
const REACH := 215.0                    ## floor px from him to the middle of the patch
const REACH_MOST := 280.0
const WIDE := 290.0                     ## floor px: how far the patch reaches from there
const WIDE_MOST := 377.0
const GROW := 0.5                       ## seconds in which they still catch whoever runs into them
const HOLD := 3.0                       ## seconds they hold somebody
const HOLD_MOST := 5.0
const BLOWS := 2  ## blows of 1 meanwhile.
const WITHERS := 0.9                    ## seconds more until this is gone
const WAIT_LEAST := 3.0  ## seconds until the next ones at the top level
## Too big to be held: it bleeds (thorns.gd), only a little. A share of its whole health with each burst, whatever the spears:
const BLEED_FOR := 6.0                  ## seconds
const BLEED_EVERY := 1.0                ## seconds between two bites
const BLEED_FIRST := 0.01               ## Lofi at level 1 ...
const BLEED_TEN := 0.03                 ## ... at level 10 ...
const BLEED_MORE := 0.004               ## ... and so much more with every level after that (level 15: 5%)
const BLEED_MOST := 0.08
const PLANTED := 0.38                   ## metres ahead of him: where his sword goes into the ground

var towards := Vector2.RIGHT            ## floor direction they run
var reached: Array[Node2D] = []
var level := 1                          ## Lofi's, when he planted his sword
var _t := 0.0
var _blow := 0
var _show: Node2D
static var _waiting: Node2D             ## what there is to see is made while he leaps, so nothing stutters when the sword comes down


## What one burst takes from somebody too big to be held, as a share of his whole health.
static func bleeds(level: int) -> float:
	return minf(BLEED_TEN + BLEED_MORE * (level - 10), BLEED_MOST) if level >= 10 else lerpf(BLEED_FIRST, BLEED_TEN, (level - 1) / 9.0)


static func holds(at := Growth.level) -> float:
	return Growth.grows(HOLD, HOLD_MOST, at)


static func blows(_at := Growth.level) -> int:
	return BLOWS


static func wide(at := Growth.level) -> float:
	return Growth.grows(WIDE, WIDE_MOST, at)


## Has he bought it, and is it in the game?
static func known() -> bool:
	if live and Progress.owned.has("vine"):
		LateArt.want("vine")                                               # (his drawings for it come over the net now)
		return true
	return false


static func _patch(lofi: Lofi) -> Array:
	var way := Vector2(lofi.aim.x, lofi.aim.y / ISO).normalized()
	return [way, lofi.global_position + Vector2(way.x, way.y * ISO) * PLANTED * lofi._px_per_m(), lofi.global_position + Vector2(way.x, way.y * ISO) * Growth.grows(REACH, REACH_MOST)]


static func ready_up(lofi: Lofi) -> void:
	var p := _patch(lofi)
	_waiting = SHOW.ready_up(lofi.get_parent(), p[1], p[2], wide(), p[0], lofi._px_per_m(), holds() + 0.1)


static func burst(lofi: Lofi) -> Vines:
	var v := Vines.new()
	v.name = "Vines"
	var p := _patch(lofi)
	v.towards = p[0]
	v.position = p[2]
	v.level = Growth.level
	lofi.get_parent().add_child(v)
	if not is_instance_valid(_waiting) or _waiting.is_queued_for_deletion() or _waiting.get_parent() != lofi.get_parent():
		ready_up(lofi)
	v._show = _waiting
	_waiting = null
	v._show.start(p[1])
	BLAST.strike(lofi.get_parent(), p[1], p[0], lofi._px_per_m(), 0.42)
	return v


func _physics_process(delta: float) -> void:
	if _t < GROW:
		for e: Node2D in get_tree().get_nodes_in_group("enemies"):
			if not reached.has(e) and _over(e):
				reached.append(e)
				if e.has_method("prick"):                             # too big to be held
					THORNS.into(e)
				elif e.has_method("hold"):
					e.call("hold", holds(level))
					if is_instance_valid(_show):
						_show.wrap(e, holds(level), _girth(e), _beast(e) > 0.0 and absf((e._face as Vector2).normalized().x) > 0.55)
	_t += delta
	while _blow < blows(level) and _t >= _blow * holds(level) / blows(level):
		_blow += 1
		for e in reached:
			if is_instance_valid(e) and int(e.get("hp")) > 0 and not e.has_method("prick") and (e.has_method("hold") or _over(e)):     # a big one may have walked out of them
				var before := HitNumber.life(e)
				e.call("take_hit", 1, global_position, Vector2.ZERO)
				HitNumber.from_blow(get_parent(), e, e.global_position, before, 1)
	if _t >= holds(level) + WITHERS:
		queue_free()


func _over(e: Node2D) -> bool:
	var d: Vector2 = (e.call("near_point", global_position) if e.has_method("near_point") else e.global_position) - global_position      # (the mammoth: its nearest leg, not its middle)
	return Vector2(d.x, d.y / ISO).length() <= wide(level)


## Long and low, on four legs: how big beside a wolf. 0 = on two legs.
static func _beast(e: Node2D) -> float:
	return 1.0 if e is DireWolf else (float(e.get("small")) if e.get("small") != null else 0.0)


## How far round somebody the vines go (right and toward us on the screen) and how high, in metres.
static func _girth(e: Node2D) -> Vector3:
	if _beast(e) > 0.0:                                                    # long and low: seen from the side as long as it is
		var side := absf((e._face as Vector2).normalized().x)
		return Vector3(lerpf(0.27, 0.54, side), lerpf(0.34, 0.20, side), 0.62) * _beast(e)
	return Vector3(0.36, 0.22, 0.98 * maxf(float(e.get("body_height") if e.get("body_height") != null else 1.05) / 1.05, 0.9))
