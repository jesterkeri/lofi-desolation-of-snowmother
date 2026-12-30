class_name Mammoth
extends CharacterBody2D
## Level 1's boss: the wounded mammoth. It stands 3.3 m tall, more than three times Lofi, and everything it does can be read before it comes:
##   tusk it draws its head to one side and sweeps the tusks across the ground in front of it. Beside its legs they don't reach
##   stomp it rears up and comes down with both front feet. Whoever stands near them is hit, and ice falls: a shadow grows where each
##           piece will land (IceFall)
##   charge three of them, all begin with the head going down and a foot scraping the ground (brace):
##           "run" straight at Lofi and on past him. Flash step through it, or let it run into the rocks: then it is dazed for longer
##           "toss" the same run, but before him the tusks dip and are thrown up: the blow comes later than he thinks
##           "wild" when it is badly hurt: it follows him with its head swinging, for as long as its breath lasts
## When Lofi stays at its side for a while it breaks away: straight ahead, out of his reach, to turn round and charge.
## The hunters' spears stick in its back. Lofi's blows from the side and from behind drive them deeper: twice the damage, three times
## while it gets its breath back (they glow then). Enough of that and it flinches.
## Below 40% it roars once more, then: two stomps in a row, more ice, the wild charge, shorter rests.
## Drawn by BeastView from art/characters/mammoth/. The moves are Astra's (art_3d/astra/level1_creatures in the CLAY folder); when a move
## strikes comes from the drawings. Without them it can only be tested, never met: drawn().
## BossFight (scripts/story/boss_fight.gd) puts it there, plays its scene and shows its bar.

static var live := true                         ## Astra's moves are drawn (24 Dec)

signal died(who: Mammoth, by_slam: bool)
signal hurt                                    ## a blow has reached it

enum S { WAIT, ACT, ROAR, STALK, TUSK, BRACE, CHARGE, TOSS, SKID, STOMP, OPEN, FLINCH, DEAD }

const FX := preload("res://scripts/fx/mammoth_fx.gd")
const ISO := 0.5
const PX := BeastView.PX_PER_M
const WHO := "mammoth"
## Its size, as it is drawn (3.3 m to the top of its head: art_3d/cast/astra.json), on the floor from its middle:
const LONG := 1.9 * PX                         ## to its chest, and to its tail
const WIDE := 0.67 * PX                        ## to its side
const TUSKS := 4.1 * PX                        ## to the points of the tusks
const SPEARS := Vector2(0.45, 3.2)             ## metres behind its middle and up: where the light round the spears is
const HEAD := 3.6 * PX                          ## this close to the rocks its tusks are in them
const NEAR_TUSKS := 1.9 * PX                   ## closer to its middle than this they pass over him
const RAGE := 0.4                              ## share of its health where it gets angry
## Stand in for what the drawings say (tests).
const MOVES := {
	"tusk": {"seconds": 1.5, "strike": [0.73, 0.9]},
	"charge_toss": {"seconds": 1.13, "strike": [0.43, 0.63]},
	"stomp": {"seconds": 1.67, "strike": [1.0, 1.1]},
	"roar": {"seconds": 2.0},
	"flinch": {"seconds": 0.5},
	"fall": {"seconds": 2.33},
}

@export var max_hp := 190
@export var walk_speed := 280.0                ## floor px/s (Astra's walk goes 296: slower and it wades)
@export var trot_speed := 640.0                ## out in the open land, when he is far away
@export var charge_speed := 1020.0
@export var wild_speed := 800.0
@export var wild_for := 3.4                    ## seconds its breath lasts for the wild one
@export var tusk_damage := 18
@export var charge_damage := 22
@export var toss_damage := 24
@export var stomp_damage := 17
@export var ice_damage := 8
@export var stomp_reach := 350.0               ## floor px round its front feet
@export var rest := Vector2(0.35, 0.9)         ## seconds between getting its breath back and the next move

var state := S.WAIT
var hp := 150
var target: CharacterBody2D                    ## Lofi, or his golem
var ring := PackedVector2Array()               ## where its middle may go: far enough from the rocks that it can turn round (BossFight; empty = anywhere)
var clearing := Rect2()                        ## the whole clearing: when Lofi stands outside it doesn't follow him
var home := Vector2.INF                        ## where it goes when Lofi stands outside
var nerve := 1.0                               ## Growth.nerve, as with every enemy
var kind := "mammoth"                          ## and the name Growth.KINDS knows it by
var steady := 24                               ## what its wounds take before it rears back from them (Growth.poise)
var angry := false
var view: BeastView                            ## null while it isn't drawn (tests)
var act := ""                                  ## S.ACT: the move the scene lets it play
var act_speed := 0.0                           ## ... and the pace of its feet, for a loop

var _t := 0.0
var _clip := 0.0                               ## time in the move's drawings
var _cool := 0.8
var _yaw := PI                                 ## which way it faces, on the floor (radians)
var _dir := Vector2.LEFT                       ## where a charge goes, on the floor
var _speed := 0.0
var _ran := 0.0                                ## how far this charge has gone (floor px)
var _stuck := 0
var _hit := false:                             ## its blow has met the one it is after
	set(on):
		_hit = on
		if not on:
			_had.clear()
var _had := {}                                 ## everybody this blow has met
var _landed := false
var _again := false                            ## one more stomp straight after this one
var _open_for := 1.2
var _brakes := 1.0                             ## how long this skid is, against Astra's
var _kind := "run"                             ## which charge: run, toss, wild, or "break" (it only wants to get away from him)
var _close := 0.0                              ## seconds since its last charge
var _pain := 0                                 ## what the spears have done to it since it last flinched
var _last := ""
var _row := 0                                  ## how often the last move came in a row
var _flash := 0.0
var _glow := 0.0
var _step_t := 0.0
var _last_slam := false
var _bodies: Array[CollisionShape2D] = []
var _hurts: Array[CollisionShape2D] = []
var _spears: Sprite2D
var fx: Node2D                                 ## what its blows look like (mammoth_fx.gd)
var _scraped := 0
var hurtbox: Area2D
var pair: RefCounted                           ## there are two of them (mammoth_pair.gd): whose turn it is, and that they keep apart. null = it is alone
var land: RefCounted                           ## out in the open land, in the hunt (mammoth_herd.gd): where it has room, and its way round the rocks. null = it has a ring


static func drawn() -> bool:
	return live and ResourceLoader.exists("res://art/characters/%s/%s_0.png" % [WHO, WHO]) and FileAccess.file_exists("res://art/characters/%s/%s.json" % [WHO, WHO])


## As strong as this level makes it (Growth). `share` = how hard it hits against the story's (survival).
func strengthen(foe: int, share := 1.0) -> void:
	max_hp = Growth.foe_health(kind, max_hp, foe)
	tusk_damage = Growth.foe_blow(kind, tusk_damage * share, foe)
	charge_damage = Growth.foe_blow(kind, charge_damage * share, foe)
	toss_damage = Growth.foe_blow(kind, toss_damage * share, foe)
	stomp_damage = Growth.foe_blow(kind, stomp_damage * share, foe)
	ice_damage = Growth.foe_blow(kind, ice_damage * share, foe)
	steady = roundi(Growth.poise(kind, foe))
	nerve = Growth.nerve(foe)


func _ready() -> void:
	hp = max_hp
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	hurtbox = Area2D.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = 64
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	add_child(hurtbox)
	for i in 4:                                       # from its chest to its tail, one behind the other
		var c := CollisionShape2D.new()
		c.shape = CircleShape2D.new()
		(c.shape as CircleShape2D).radius = 74.0
		add_child(c)
		_bodies.append(c)
		var h := CollisionShape2D.new()
		h.shape = CircleShape2D.new()
		(h.shape as CircleShape2D).radius = 108.0
		hurtbox.add_child(h)
		_hurts.append(h)
	if drawn():
		view = BeastView.new()
		view.who = WHO
		add_child(view)
		var cover := Cover.new()                      # behind it Lofi shows as an outline
		cover.name = "Cover"
		cover.view = view
		add_child(cover)
	_spears = Sprite2D.new()                          # the light round the spears
	_spears.texture = load("res://art/fx/glow_soft.png")
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_spears.material = add
	_spears.modulate = Color(1.0, 0.72, 0.3, 0.0)
	_spears.z_index = 1
	add_child(_spears)
	fx = FX.put_on(self, view)
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Lofi
	_place()


func _physics_process(delta: float) -> void:
	CastShadow.in_shade(self, delta)
	_t += delta
	_cool -= delta
	_close += delta
	_flash = maxf(_flash - delta / 0.15, 0.0)
	var to := _to()
	match state:
		S.WAIT:
			_stand(delta)
		S.ACT:
			_play_act(delta)
		S.ROAR:
			if not _roars and _clip > 0.45:                          # (its head is up: Astra's frame 14)
				_roars = true
				fx.roar(_floor_dir())
				_shake(1.8)
			velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
			_turn(to, 1.2, delta)
			_run_clip("roar", delta)
			if _clip >= _secs("roar"):
				_go(S.STALK)
				_cool = 0.25
		S.STALK:
			_stalk(to, delta)
		S.TUSK:
			_tusk(to, delta)
		S.BRACE:
			_brace(to, delta)
		S.CHARGE:
			_charge(to, delta)
		S.TOSS:
			_toss(to, delta)
		S.SKID:
			var was := _clip
			if _t <= delta * 1.5:
				_brakes = _skid_k()
			if _has("skid"):
				_run_clip("skid", delta)
			fx.skid(_dir, _speed, delta)
			if _along("skid", was, _clip, _dir, delta, _brakes):
				_speed = _floor(velocity).length()
			else:
				_speed = move_toward(_speed, 0.0, 2300.0 * delta)
				velocity = _screen(_dir) * _speed
			_feet(delta)
			if not _has("skid"):
				_play("charge")
				if view:
					view.advance(delta, _speed)
			if _speed <= 20.0 and (not _has("skid") or _clip >= _secs("skid") * 0.8):
				if _kind == "break":                              # round, and now at him
					_kind = "run"
					_go(S.STALK)
					_cool = 0.0
				else:
					_breathe(1.15 if _kind != "wild" else 2.3)
		S.STOMP:
			_stomp(to, delta)
		S.OPEN:
			_stand(delta)
			if _t > _open_for * 0.65:
				_turn(to, 0.9, delta)
			if _t >= _open_for:
				_go(S.STALK)
				_cool = randf_range(rest.x, rest.y) * _wait()
		S.FLINCH:
			velocity = velocity.move_toward(Vector2.ZERO, 700.0 * delta)
			_run_clip("flinch", delta)
			if _clip >= _secs("flinch"):
				_breathe(1.5)
		S.DEAD:
			velocity = Vector2.ZERO
			_run_clip("fall", delta)
	_place()
	if not _bound():
		Ground.step(self)
	else:                                             # nothing pushes it about, and it never leaves its place
		var next := _held(global_position + velocity * delta)
		if pair == null or state == S.DEAD or not pair.too_close(self, next):
			global_position = next
	_look(delta)


# --- what it does --------------------------------------------------------------------------------------------------------

## The scene is over, or Lofi is back: it roars, and the fight is on.
func begin(at_once := false) -> void:
	_pain = 0
	if at_once:
		_go(S.STALK)
		return
	_clip = 0.0
	_go(S.ROAR)
	Sound.at("yeti_roar", self, 1.4, 0.55)
	_shake(1.4)
	_roars = false


## The scene plays it (BossFight): this move, at this pace of its feet.
func perform(move: String, pace := 0.0) -> void:
	if state != S.ACT or act != move:
		_clip = 0.0
	act = move
	act_speed = pace
	if state != S.ACT:
		_go(S.ACT)


func _play_act(delta: float) -> void:
	velocity = _screen(_floor_dir()) * act_speed
	if view == null:
		_clip += delta
		return
	var m := act if view.has(act) else ("charge" if act == "skid" else "walk")
	view.play(m)
	if view.about(m).get("loop", false):
		view.advance(delta, act_speed)
	else:
		_along(m, _clip, _clip + delta, _floor_dir(), delta)
		_clip += delta
		view.at(_clip)
	if act_speed > 300.0:
		_feet(delta)


func _stand(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
	_play("idle")
	if view:
		view.advance(delta)


## It turns to him and comes closer, slowly, until it is time for the next move.
func _stalk(to: Vector2, delta: float) -> void:
	if target == null or not is_instance_valid(target) or target.state == Lofi.State.DEAD:
		_stand(delta)
		return
	if not angry and hp <= roundi(max_hp * RAGE):
		angry = true
		begin()
		return
	var out := clearing.has_area() and not clearing.grow(40.0).has_point(target.global_position)
	if out:                                                       # he has left the clearing: back to its place, and watch him
		var back := _floor(home - global_position)
		if back.length() > 60.0:
			_turn(back, 1.7, delta)
			velocity = velocity.move_toward(_screen(_floor_dir()) * walk_speed, 700.0 * delta)
			_play("walk")
			if view:
				view.advance(delta, _floor(velocity).length())
			return
	if pair and not pair.may(self):
		_keep_back(to, delta)
		return
	if land:
		_seek(to, delta)
		return
	_turn(to, 1.7 if not angry else 2.1, delta)
	var off := absf(_floor_dir().angle_to(to))
	var walks := (to.length() > 560.0 or off > 0.6) and not out and _can_walk()
	velocity = velocity.move_toward(_screen(_floor_dir()) * (walk_speed if walks else 0.0), 700.0 * delta)
	_play("walk" if walks else "idle")
	if view:
		view.advance(delta, _floor(velocity).length())
	if _cool > 0.0:
		return
	_take(choose(to.length(), off, _free_way()), out)


func _take(m: String, out := false) -> void:
	if out and m != "stomp":
		return
	if m != "":
		_row = _row + 1 if m == _last else 1
		_last = m
		_begin(m)


## Out in the open land: it goes round the rocks, turning back where it must, trots when he is far away, and only strikes when nothing is between them.
func _seek(to: Vector2, delta: float) -> void:
	var there := target.global_position
	var seen := _on_ground(there + Ground.FEET)                   # nothing solid between them (another mammoth is no rock: it only can't charge past it)
	var left: float = land.left(self, there)
	var way: Vector2 = land.next(self, there)
	if seen and to.length() < 1100.0 or way.length() < 50.0:
		way = to
	_go_along(way, (left > 900.0 or to.length() > 1300.0) and left > 200.0, (to.length() > 560.0 or not seen) and left > 60.0, delta)
	if _cool > 0.0 or to.length() > 1700.0 or not seen and left > 350.0 or seen and to.length() > 1250.0 and left > 200.0:
		return                                                    # first it has to get there
	_take(choose(to.length(), absf(_floor_dir().angle_to(to)), seen and _free_way()))


## Turns that way and goes, on the spot when it is behind it.
func _go_along(way: Vector2, far: bool, on: bool, delta: float) -> void:
	_turn(way, 1.7 if not angry else 2.1, delta)
	var off := absf(_floor_dir().angle_to(way))
	var pace := 0.0
	if _can_walk() and off < 1.3 and (on or off > 0.6):
		pace = trot_speed if far and off < 0.45 else walk_speed
	velocity = velocity.move_toward(_screen(_floor_dir()) * pace, 700.0 * delta)
	var speed := _floor(velocity).length()
	_play("charge" if speed > 420.0 else ("walk" if speed > 40.0 or off > 0.6 else "idle"))
	if speed > 420.0:
		_feet(delta)
	if view:
		view.advance(delta, maxf(speed, 170.0 if off > 0.6 else 0.0))      # (its feet move while it turns on the spot)


## The other one fights: it draws back to its corner, and watches.
func _keep_back(to: Vector2, delta: float) -> void:
	_cool = maxf(_cool, 0.3)
	if land:
		var spot: Vector2 = pair.post(self)
		var there := _floor(spot - global_position).length() < 200.0
		_go_along(to if there else land.next(self, spot), not there and land.left(self, spot) > 700.0, not there, delta)
		return
	var way := _floor(pair.post(self) - global_position)
	var walks := way.length() > 170.0 and _can_walk()
	_turn(way if walks else to, 1.7, delta)
	velocity = velocity.move_toward(_screen(_floor_dir()) * (walk_speed if walks else 0.0), 700.0 * delta)
	_play("walk" if walks else "idle")
	if view:
		view.advance(delta, _floor(velocity).length())


## Is the ground before it free of the other one?
func _can_walk() -> bool:
	return pair == null or not pair.too_close(self, global_position + _screen(_floor_dir()) * 40.0)


## Nothing solid between them? (Else a charge would only end in the rocks.)
func _free_way() -> bool:
	if pair and pair.ahead(self, _to().normalized()) < _to().length() + 150.0:
		return false
	return _on_ground(target.global_position + Ground.FEET)


## Which move fits: by how far away he is (from its middle), whether he is in front of it, and whether the way to him is free. "" = none,
## come closer first. It never charges at somebody who already stands within reach of its tusks: nobody could get out of the way.
func choose(far: float, off: float, free := true) -> String:
	var can := {}
	if far < TUSKS and far > NEAR_TUSKS and off < 1.1:
		can["tusk"] = 3.0
	if far < 620.0:
		can["stomp"] = 1.6 if off < 1.1 else 2.4                     # he is beside it or behind it
	elif far > 900.0 or _t > 2.5:
		can["stomp"] = 0.8                                            # ice reaches everywhere, also when it cannot get at him
	if far > TUSKS + 40.0 and free:
		var eager := 1.0 if _close < 9.0 else 4.0
		can["run"] = 2.0 * eager
		can["toss"] = 1.8 * eager
		if angry:
			can["wild"] = 2.6 * eager
	elif far < 620.0 and _close > (4.0 if not angry else 3.0) and _room_ahead() > 330.0:
		can["break"] = 5.0
	if _row >= 2 and can.size() > 1:
		can.erase(_last)
	var sum := 0.0
	for k: String in can:
		sum += float(can[k])
	var pick := randf() * sum
	for k: String in can:
		pick -= float(can[k])
		if pick <= 0.0:
			return k
	return ""


## How far it could run straight on (floor px) before it has to brake for the rocks.
func _room_ahead() -> float:
	return _rocks(_floor_dir()) - HEAD - 365.0


## The rocks that way (floor px from its middle).
func _rocks(dir: Vector2) -> float:
	const FAR := 3000.0
	var from := global_position + Ground.FEET
	var hit := get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, from + _screen(dir) * FAR, 1))
	var far := FAR if hit.is_empty() else _floor(hit["position"] - from).length()
	return far if pair == null else minf(far, pair.ahead(self, dir))


## Does it keep to a place of its own?
func _bound() -> bool:
	return land != null or not ring.is_empty()


## The closest spot of its place to this one.
func _held(at: Vector2) -> Vector2:
	if land:
		return land.held(at, global_position)
	if ring.is_empty() or Geometry2D.is_point_in_polygon(at, ring):
		return at
	var best := at
	var least := INF
	for i in ring.size():
		var q := Geometry2D.get_closest_point_to_segment(_floor(at), _floor(ring[i]), _floor(ring[(i + 1) % ring.size()]))
		if q.distance_squared_to(_floor(at)) < least:
			least = q.distance_squared_to(_floor(at))
			best = _screen(q)
	return best


## The ground inside these walls, this far from them (floor px), and not on what lies about there: there it can stand and turn.
static func inwards(walls: PackedVector2Array, stones: Array[PackedVector2Array] = [], by := 480.0, round_stones := 330.0) -> PackedVector2Array:
	var out := _largest(Geometry2D.offset_polygon(_flat(walls), -by))
	for s in stones:
		for grown: PackedVector2Array in Geometry2D.offset_polygon(_flat(s), round_stones):
			out = _largest(Geometry2D.clip_polygons(out, grown))
	for i in out.size():
		out[i] = _screen(out[i])
	return out


static func _flat(p: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in p:
		out.append(_floor(q))
	if Geometry2D.is_polygon_clockwise(out):
		out.reverse()
	return out


static func _largest(pieces: Array[PackedVector2Array]) -> PackedVector2Array:
	var most := 0.0
	var best := PackedVector2Array()
	for piece in pieces:
		var area := 0.0
		for i in piece.size():
			area += piece[i].cross(piece[(i + 1) % piece.size()]) * 0.5
		if absf(area) > most:
			most = absf(area)
			best = piece
	return best


func _begin(m: String) -> void:
	if pair:
		pair.struck()
	_clip = 0.0
	_hit = false
	_landed = false
	match m:
		"tusk":
			_go(S.TUSK)
			_swung = false
			Sound.at("yeti_breath", self, 1.3, 0.55)
		"run", "toss", "wild", "break":
			_kind = m
			_close = 0.0
			_scraped = 0
			_go(S.BRACE)
			var calls := m != "break"
			var pitch := 0.85 if m == "wild" else 0.7
			Sound.at("yeti_roar" if calls else "yeti_breath", self, 1.1, pitch)
		"stomp":
			_again = angry
			_go(S.STOMP)
			Sound.at("yeti_roar", self, 1.2, 0.6)


func _tusk(to: Vector2, delta: float) -> void:
	var s := _strike("tusk")
	var was := _clip
	_clip += delta * (_wind() if _clip < s.x else 1.0)
	if _clip < s.x - 0.16:
		_turn(to, 1.9, delta)
	if not _along("tusk", was, _clip, _floor_dir(), delta):
		velocity = _screen(_floor_dir()) * (190.0 if _clip > s.x - 0.12 and _clip < s.y else 0.0)
	if was < s.x - 0.06 and _clip >= s.x - 0.06:
		Sound.at("yeti_swing", self, 1.3, 0.7)
	if _clip >= s.x and was <= s.y:
		for v: Node2D in _before_it():
			var o := _floor(v.global_position - global_position)
			if o.length() < TUSKS + 25.0 and o.length() > NEAR_TUSKS and absf(_floor_dir().angle_to(o)) < 1.02:
				_strike_him(tusk_damage, _floor_dir().rotated(0.5 * signf(_floor_dir().cross(o))), v)
	_swing_fx("tusk", s.x - 0.12, _floor_dir())
	_show("tusk")
	if _clip >= _secs("tusk"):
		_breathe(0.75)


## Head down, two steps back: now it is coming.
func _brace(to: Vector2, delta: float) -> void:
	var away := _kind == "break"
	var long := (0.9 if not away else 0.4) / _wind()
	if _t < long - 0.16 and not away:
		_turn(to, 2.4, delta)
	var was := _clip
	if _has("brace"):
		_clip = _t / long * _secs("brace")
		_show("brace")
	if not _along("brace", was, _clip, _floor_dir(), delta):
		velocity = velocity.move_toward(_screen(-_floor_dir()) * (190.0 if not away else 0.0), 1200.0 * delta)
	if not away and _t > long * [0.36, 0.68, 9.0][_scraped]:              # one front foot scrapes the ground, twice
		_scraped += 1
		fx.scrape(_floor_dir())
	if not _has("brace"):
		_play("walk")
		if view:
			view.advance(delta, -190.0)
	if _t >= long:
		_dir = _floor_dir()
		_speed = 320.0
		_ran = 0.0
		_stuck = 0
		_clip = 0.0
		_go(S.CHARGE)
		fx.launch(_dir)
		Sound.at("yeti_smash", self, 0.9, 0.7)


func _charge(to: Vector2, delta: float) -> void:
	var wild := _kind == "wild"
	_speed = move_toward(_speed, wild_speed if wild else charge_speed * (1.1 if angry else 1.0), 2400.0 * delta)
	if to.dot(_dir) > 260.0 and _kind != "break" or wild:             # it can bend its way a little, but not turn; furious it follows him
		var most := (1.5 if wild else 0.4) * delta
		_dir = _dir.rotated(clampf(_dir.angle_to(to), -most, most))
		_yaw = _dir.angle()
	var was := global_position
	velocity = _screen(_dir) * _speed
	_feet(delta)
	fx.charge(_dir, _speed, delta)
	_play("charge_wild" if wild and _has("charge_wild") else "charge")
	if view:
		view.advance(delta, _speed)
	var along := to.dot(_dir)
	for v: Node2D in _before_it():                                    # its tusks, 205 px deep: a flash step carries him through 350, so he has nine frames
		var o := _floor(v.global_position - global_position)
		if o.dot(_dir) > TUSKS - 215.0 and o.dot(_dir) < TUSKS - 10.0 and absf(o.cross(_dir)) < WIDE + (45.0 if not wild else 150.0):
			_strike_him(charge_damage, _dir.rotated(0.7 * (1.0 if _dir.cross(o) >= 0.0 else -1.0)), v)
	_ran += _speed * delta
	# blocked: it has run into the rocks (measured after the step it takes now)
	var rocks := _rocks(_dir)
	if _was_blocked(was):
		_stuck += 1
	else:
		_stuck = 0
	if _stuck >= 3 or rocks < HEAD and _bound():
		_crash()
		return
	if _kind == "toss" and along < TUSKS + 140.0 and along > 200.0:    # now: the tusks go down, and up
		_clip = 0.0
		_hit = false
		_swung = false
		_go(S.TOSS)
		return
	var past := -420.0 if _kind != "break" else -700.0
	var ends := _t > wild_for if wild else along < past or _ran > (2000.0 if _kind != "break" else 900.0)
	# It brakes before the rocks. But while he is in front of it, it sees only him: if he steps aside too late for it to stop, it runs into them
	var stops_in := _slide() + HEAD
	if rocks < stops_in + 60.0 and (along < TUSKS or absf(to.cross(_dir)) > WIDE + 200.0):
		ends = true
	if ends and rocks < stops_in - 20.0 and _bound():
		return
	if ends:
		_clip = 0.0
		_go(S.SKID)


## Out of the run: the tusks dip to the ground and are thrown up. It comes a moment later than the run would have hit him.
func _toss(to: Vector2, delta: float) -> void:
	var s := _strike("charge_toss")
	var was := _clip
	_clip += delta
	if _along("charge_toss", was, _clip, _dir, delta):
		_speed = _floor(velocity).length()
	else:
		_speed = move_toward(_speed, 260.0 if _clip < s.y else 0.0, (1500.0 if _clip < s.y else 2600.0) * delta)
		velocity = _screen(_dir) * _speed
	_feet(delta)
	if was < s.x - 0.05 and _clip >= s.x - 0.05:
		Sound.at("yeti_swing", self, 1.4, 0.6)
	if _clip >= s.x and was <= s.y:
		for v: Node2D in _before_it():
			var o := _floor(v.global_position - global_position)
			if o.dot(_dir) > NEAR_TUSKS - 60.0 and o.dot(_dir) < TUSKS + 50.0 and absf(o.cross(_dir)) < WIDE + 120.0:
				_strike_him(toss_damage, _dir, v)
				if _had.has(v.get_instance_id()) and v is Lofi:       # up and away with him (his golem is too heavy)
					(v as Lofi).velocity += _screen(_dir) * 620.0
	if _clip < s.x:
		fx.charge(_dir, _speed, delta)
	_swing_fx("toss", s.x - 0.04, _dir)
	_show("charge_toss" if _has("charge_toss") else "tusk")
	if _clip >= _secs("charge_toss"):
		_breathe(1.4)


var _moved := Vector2.INF                       ## where it stood a step ago

func _was_blocked(now: Vector2) -> bool:
	var blocked := _moved.is_finite() and _t > 0.12 and _floor(now - _moved).length() < _speed / 60.0 * 0.4
	_moved = now
	return blocked


## Into the rocks with its head: dazed, and what hung up there comes down.
func _crash() -> void:
	velocity = Vector2.ZERO
	Sound.at("slam", self, 1.2, 0.8)
	_shake(2.6)
	fx.crash(_dir)
	var at := global_position + _screen(_dir * (TUSKS * 0.8))
	for k in 6:
		Fx.dust(get_parent(), at + Vector2.RIGHT.rotated(TAU * k / 6.0) * 40.0, Vector2.RIGHT.rotated(TAU * k / 6.0), 3, 2.0, 0.6)
	_ice(3, global_position, 330.0)
	_pain = 0
	_go(S.FLINCH)
	_clip = 0.0
	_open_after = 2.5

var _roars := false
var _open_after := 0.0                          ## seconds it stands open after this flinch, when that is longer than usual


func _stomp(to: Vector2, delta: float) -> void:
	var s := _strike("stomp")
	_clip += delta * (_wind() if _clip < s.x else 1.0)
	velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
	if _clip < s.x * 0.5:
		_turn(to, 1.2, delta)
	if not _landed and _clip >= s.x:
		_landed = true
		Sound.at("slam", self, 1.4, 0.65)
		_shake(3.4)
		_ring()
		fx.stomp(_floor_dir())
		for v: Node2D in _before_it():
			var from_feet := _floor(v.global_position - global_position) - _floor_dir() * LONG * 0.8
			if from_feet.length() < stomp_reach:
				_strike_him(stomp_damage, from_feet, v)
		if target and is_instance_valid(target):
			_ice(8 if angry else 5, target.global_position + target.velocity * 0.45, 560.0)
	_show("stomp")
	if _clip >= _secs("stomp") * (0.86 if _again else 1.0):
		if _again:
			_again = false
			_clip = s.x * 0.35                                        # up again at once
			_landed = false
			_hit = false
			_t = 0.0
			return
		_breathe(1.25)


## Ice comes down: the first pieces where he is going, the others round him.
func _ice(count: int, round_: Vector2, wide: float) -> void:
	var spots: Array[Vector2] = []
	for tries in count * 12:
		if spots.size() >= count:
			break
		var i := spots.size()
		var p := round_ if i == 0 else round_ + _screen(Vector2.from_angle(randf() * TAU) * randf_range(120.0, wide))
		if spots.any(func(o: Vector2) -> bool: return _floor(o - p).length() < 250.0) or not _on_ground(p):      # (room to step between two of them)
			continue
		spots.append(p)
	for i in spots.size():
		IceFall.drop(get_parent(), spots[i], i * 0.13, 0.95 / maxf(_wind(), 0.9), target, ice_damage)


## Is there ground, on this side of the rocks?
func _on_ground(p: Vector2) -> bool:
	var way := PhysicsRayQueryParameters2D.create(global_position + Ground.FEET, p, 1)
	return get_world_2d().direct_space_state.intersect_ray(way).is_empty()


## It stands and gets its breath back: now it can be hurt most.
func _breathe(seconds: float) -> void:
	_open_for = maxf(seconds * (0.8 if angry else 1.0) / clampf(nerve, 0.85, 1.25), _open_after)
	_open_after = 0.0
	_go(S.OPEN)
	Sound.at("yeti_breath", self, 1.2, 0.5)


func _strike_him(damage: int, push: Vector2, whom: Node2D = target) -> void:
	if whom == null or not is_instance_valid(whom) or bool(whom.get("invincible")) or int(whom.get("state")) == Lofi.State.DEAD:
		return
	var before := int(whom.get("hp"))
	whom.call("take_hit", damage, global_position, _screen(push).normalized())
	if int(whom.get("hp")) >= before:
		return
	if is_same(whom, target):
		_hit = true
	_had[whom.get_instance_id()] = true
	Sound.at("yeti_hit", self, 1.1, 0.75)


## Whoever a blow of its can meet and hasn't yet: the one it is after, and the other of the two, who may stand in the way.
func _before_it() -> Array:
	var all := Golem.side(get_tree())
	if target and is_instance_valid(target) and not all.has(target):
		all.append(target)
	return all.filter(func(v: Node2D) -> bool: return not _had.has(v.get_instance_id()))


# --- what is done to it --------------------------------------------------------------------------------------------------

## Do blows from there reach the spears? (Everywhere but its head.)
func at_the_spears(from_position: Vector2) -> bool:
	return absf(_floor_dir().angle_to(_floor(from_position - global_position))) > 1.05


## Lofi's blows (through the Hurtbox on layer 64).
func take_hit(damage: int, from_position: Vector2, direction: Vector2) -> void:
	if state in [S.WAIT, S.ACT, S.DEAD] or damage <= 0:
		return
	var deep := at_the_spears(from_position)
	var full := damage * ((3 if state == S.OPEN else 2) if deep else 1)
	hp = maxi(hp - full, 0)
	_flash = 1.0
	_last_slam = damage >= 3
	hurt.emit()
	var at := near_point(from_position)
	Sound.at("hit_hard" if deep else "hit", self, 1.0, 0.9)
	Blood.splash(get_parent(), at, direction, 1.0 if deep else 0.5)
	if deep:
		_glow = 1.6
		Fx.glint(get_parent(), global_position + _spears.position + Vector2(randf_range(-30, 30), randf_range(-20, 20)), 0.7, Color(1.0, 0.85, 0.5))
	if hp <= 0:
		_die()
		return
	if deep:
		_pain += full
	if _pain >= steady and state in [S.STALK, S.OPEN, S.TUSK, S.BRACE]:
		_pain = 0
		_clip = 0.0
		velocity = _screen(-_floor(from_position - global_position).normalized()) * 130.0
		_go(S.FLINCH)
		Sound.at("yeti_hurt", self, 1.3, 0.55)


## The vines are not strong enough for something this big (VINE_ATTACK.md) ...
func hold(_seconds: float) -> void:
	pass


## ... but some of them stay tied round its legs, and the thorns go on hurting it (Thorns). They don't reach the spears, and it doesn't flinch. False = nothing can hurt it now.
## (Lofi's tornado hurts it the same way: it has no whirl(), so it is a giant to it, runs after it and can't hold it.)
func prick(damage: int, at: Vector2) -> bool:
	if state in [S.WAIT, S.ACT, S.DEAD]:
		return false
	hp = maxi(hp - damage, 0)
	_flash = maxf(_flash, 0.45)
	_last_slam = false
	hurt.emit()
	Blood.splash(get_parent(), at, Vector2.from_angle(randf() * TAU), 0.3)
	if hp <= 0:
		_die()
	return true


func _die() -> void:
	_go(S.DEAD)
	_clip = 0.0
	Sound.at("yeti_die", self, 1.4, 0.5)
	hurtbox.set_deferred("monitorable", false)
	remove_from_group("enemies")
	died.emit(self, _last_slam)
	get_tree().call_group("player", "on_enemy_beaten")


## A game that was saved with it lying here: it lies here again.
func lie_dead(toward: Vector2) -> void:
	state = S.DEAD
	hp = 0
	remove_from_group("enemies")
	hurtbox.set_deferred("monitorable", false)
	_yaw = _floor(toward).angle()
	_clip = 99.0
	_place()


# --- small things --------------------------------------------------------------------------------------------------------

func _go(s: S) -> void:
	state = s
	_t = 0.0
	_moved = Vector2.INF


## Longer waits and longer warnings at the start of the game, shorter ones later, and when it is angry.
func _wind() -> float:
	return clampf(nerve, 0.85, 1.2) * (1.15 if angry else 1.0)


func _wait() -> float:
	return (0.55 if angry else 1.0) / clampf(nerve, 0.8, 1.3)


func _to() -> Vector2:
	return _floor(target.global_position - global_position) if target and is_instance_valid(target) else Vector2.LEFT * 900.0


func _turn(to: Vector2, pace: float, delta: float) -> void:
	if to.length() > 1.0:
		_yaw = rotate_toward(_yaw, to.angle(), pace * delta)


func face(toward: Vector2) -> void:
	_yaw = _floor(toward).angle()


func _floor_dir() -> Vector2:
	return Vector2.from_angle(_yaw)


## The nearest spot of its side, for a blade that comes from there (its middle is metres away from its tusks).
func near_point(from: Vector2) -> Vector2:
	var d := _floor(from - global_position)
	var ahead := _floor_dir()
	var axis := ahead * clampf(d.dot(ahead), -LONG, LONG)
	return global_position + _screen(axis + (d - axis).limit_length(WIDE * 0.8))


## Its shapes lie one behind the other the way it faces.
func _place() -> void:
	var d := _floor_dir()
	collision_layer = 0 if land != null or state in [S.CHARGE, S.TOSS, S.SKID, S.DEAD] else 4      # running it passes over whoever gets under it (and in the hunt it would stop up every narrow path for the others)
	for i in 4:
		var p := _screen(d * LONG * [0.78, 0.26, -0.26, -0.78][i])
		_bodies[i].position = p
		_hurts[i].position = p + Vector2(0, -34)
	_spears.position = _screen(-d * SPEARS.x * PX) + Vector2(0, -SPEARS.y * PX * 0.866)


## Dust from under its feet as it runs, and prints in the snow.
func _feet(delta: float) -> void:
	_step_t -= delta
	if _step_t > 0.0:
		return
	_step_t = 0.085
	var side := _floor_dir().orthogonal() * randf_range(-WIDE, WIDE) * 0.8
	var at := global_position + _screen(side + _floor_dir() * randf_range(-LONG, LONG) * 0.8)
	Fx.dust(get_parent(), at, _screen(-_floor_dir()), 3, 2.4, 0.55)


## The ring of dust where its feet come down.
func _ring() -> void:
	var at := global_position + _screen(_floor_dir() * LONG * 0.9)
	for k in 18:
		var a := Vector2.from_angle(TAU * k / 18.0)
		Fx.dust(get_parent(), at + _screen(a * 190.0), _screen(a) * 4.0, 3, 2.9, 0.65)
	var trail: Node = target._snow() if target and is_instance_valid(target) else null
	if trail:
		trail.crater(at, 170.0, 1.0)


## The nearer he is, the more the ground shakes under him.
func _shake(strength: float) -> void:
	if target and is_instance_valid(target):
		target._shake(strength * clampf(1.4 - _to().length() / 1500.0, 0.25, 1.0))


## How far a move has stepped forward by this moment of its time (floor px), from Astra's own numbers: moved by exactly this, the feet stand
## still on the ground. NAN = nobody has said (tests without the drawings).
static func path_of(v: BeastView, m: String, seconds: float) -> float:
	if v == null or not v.has(m):
		return NAN
	var path: Array = v.about(m).get("path", [])
	if path.is_empty():
		return NAN
	var at: Array = v.about(m)["at"]
	var i := at.size() - 1
	while i > 0 and float(at[i]) > seconds:
		i -= 1
	if i >= path.size() - 1:
		return float(path[-1]) * PX
	return lerpf(float(path[i]), float(path[i + 1]), clampf(inverse_lerp(float(at[i]), float(at[i + 1]), seconds), 0.0, 1.0)) * PX


## Moves it the way this move steps between two moments of its time. False = the drawings don't say.
func _along(m: String, from: float, till: float, dir: Vector2, delta: float, k := 1.0) -> bool:
	var a := path_of(view, m, from)
	var b := path_of(view, m, till)
	if is_nan(a) or is_nan(b):
		return false
	velocity = _screen(dir) * (b - a) * k / delta
	return true


## The light behind its tusks: it begins just before they strike.
var _swung := false

func _swing_fx(what: String, from: float, dir: Vector2) -> void:
	if _clip < from:
		return
	if not _swung:
		_swung = true
		fx.swing(what, dir)
	fx.follow(_clip)


## How far it slides when it brakes now (floor px).
func _slide() -> float:
	var whole := path_of(view, "skid", 99.0)
	return whole * _skid_k() if not is_nan(whole) else _speed * _speed / 4600.0


## Astra's skid is for a run of 5.5 m a second.
func _skid_k() -> float:
	return clampf(_speed / 1020.0, 0.7, 1.2)


## Is this move drawn? (Those of Astra's that are not in yet are played by the nearest one.)
func _has(m: String) -> bool:
	return view != null and view.has(m)


func _play(m: String) -> void:
	if view:
		view.play(m if view.has(m) else "walk")


func _show(m: String) -> void:
	if view:
		view.play(m)
		view.at(_clip)


func _run_clip(m: String, delta: float) -> void:
	_clip += delta
	_show(m)


func _secs(m: String) -> float:
	return float(view.about(m)["seconds"] if _has(m) else MOVES[m]["seconds"])


func _strike(m: String) -> Vector2:
	var s: Array = view.about(m).get("strike", MOVES[m]["strike"]) if _has(m) else MOVES[m]["strike"]
	return Vector2(s[0], s[1])


func _look(delta: float) -> void:
	var open := state in [S.OPEN, S.FLINCH]
	var low := 0.12 if state not in [S.DEAD, S.WAIT, S.ACT] else 0.0
	_glow = move_toward(_glow, (0.75 + 0.25 * sin(_t * 9.0)) if open else low, delta * 4.0)
	_spears.modulate.a = _glow * 0.85
	_spears.scale = Vector2(2.2, 1.7) * (0.75 + 0.12 * _glow)
	if view == null:
		return
	view.face(_screen(_floor_dir()))
	var warn := 0.0
	if state == S.BRACE:
		warn = 0.1 + 0.14 * (1.0 + sin(_t * 24.0))
	elif state in [S.TUSK, S.STOMP] and not _landed and _clip < _strike("tusk" if state == S.TUSK else "stomp").x:
		warn = 0.06 + 0.12 * (1.0 + sin(_t * 20.0))
	view.modulate = Color.WHITE.lerp(Color(1.4, 0.86, 0.82), warn).lerp(Color(1.9, 1.9, 1.9), _flash * 0.7)


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / ISO)


static func _screen(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y * ISO)
