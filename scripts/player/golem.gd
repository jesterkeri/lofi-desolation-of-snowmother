class_name Golem
extends CharacterBody2D
## Hrungnir, the stone golem that Lofi calls out of the ground, named after the giant with a heart of stone in the Norse stories.
## He grows with Lofi's health, has far more of it and hits a little harder. He walks with Lofi and fights whoever is after the two of them, and enemies would rather have him than Lofi: _draw_eyes().
##   blow_1 .. blow_4 four blows that run into each other, the slam last: every one begins as the last one ended, so the great ones only come when he stands
##   rise, roar, fall out of the ground, his voice when he is up, and the end
##   beam, great_slam the two great ones, by turns and rarely: a beam, and a road of spikes that tears open away from him. The beam goes to wherever
##                      they are, near or far, so he also burns it at those who are still coming
## When nobody fights the two of them he recovers as slowly as Lofi does, and a rest at a fire makes him whole; whom he beats gives him nothing.
## Where he can't follow he goes into the ground and comes up again beside Lofi. When he has fallen Lofi waits for the next
## one (Lofi.golem_wait). He is bought at the workshop (TradePage) and is Lofi's then in the story, in survival and in the hunt; the village stays without him.
## Lofi can also send him away, with the same button: he goes into the ground, recovers there twice as fast, and comes back with as much as he has by then (leave, Lofi.golem_life).
## Drawn by BeastView from art/characters/stone_golem/. When a blow strikes and how far he steps in it is what the drawings say. Without them he can only be tested: MOVES, blind.
## To the enemies he looks like Lofi: state, hp, velocity, invincible, take_hit().

static var live := true                         ## in the game since 31 Dec
static var blind := false                       ## tests without the drawings
static var _asked := false                      ## his drawings and sounds are on their way
static var way := Callable()                    ## (who, to): shows him the way round what is solid. Survival's canyon has a net of its own; everywhere else it is Ways

enum D { RISE, ROAR, STAND, BLOW, SINK, FALL }

const LIGHT := preload("res://scripts/fx/golem_fx.gd")
const BEAM := preload("res://scripts/fx/golem_beam.gd")
const ROAD := preload("res://scripts/fx/golem_road.gd")
const HEAL := preload("res://scripts/fx/heal_aura.gd")
const WHO := "stone_golem"
const ISO := 0.5
const PX := BeastView.PX_PER_M
const TALL := 2.5  ## metres; Lofi has 1, the mammoth 3.3
const SHARE := 3.5                              ## so many times Lofi's health
const HIDE := 0.7                               ## so much of a blow gets through his stone
const BLOW := 1.5                               ## his blows against Lofi's light one
const WAIT := [60.0, 45.0]  ## seconds from his fall to the next one: Lofi at level 1, at the top level
const AWAY := 3.0                               ## ... and from the moment he is gone, when Lofi has sent him away
const RESTS := 0.04                             ## so much of his health comes back every second while he rests in the ground (beside Lofi: calm_heal, 0.02, and only after four quiet seconds)
const AHEAD := 230.0                            ## floor px from Lofi to where he comes up
const BODY := 40.0                              ## px: his own body, for walls and for those who run against him
const WALK := 250.0                             ## floor px a second ...
const RUN := 560.0                              ## ... Lofi runs 470 and sprints 611: only sprinting he leaves him behind
const FOLLOWS := 380.0                          ## floor px: when Lofi is further away than this he goes after him ...
const BESIDE := 215.0                           ## ... to a place behind him, a little to one side
const LOST := 1700.0                            ## px from Lofi, or STUCK seconds without getting on: into the ground, and up again beside him
const STUCK := 2.2
const SEEKS := 900.0                            ## floor px: he goes for enemies this near ...
const LEASH := 1100.0                           ## ... and not further from Lofi than this
const REACH := 300.0                            ## floor px: from here he begins a blow (he steps into it)
const OVER := 250.0                             ## ... and this near nothing hides anybody from him: he reaches over the ring of a fire, a trunk, the corner of a rock, as their teeth do
const EYES := 1150.0                            ## floor px: enemies this near to him rather go for him
static var ANGRY := 9.0                         ## blows of Lofi's in a row (four seconds or so): then the one he hammers at turns round to him ...  (static only so that the robots can try others, like the next one)
static var KEEN := 0.6                          ## the golem may be so much further away than Lofi (1 / KEEN), and they still go for him
const CALMS := 1.2                              ## ... and so much of that wears off every second
static var GREAT_EVERY := 12.0                  ## seconds between two of the great ones, at least ...
const PLAIN := 4                                ## ... and so many of his four blows: his fists are the main thing
const GREAT_FROM := 650.0                       ## floor px: so far away they still count for one of them ...
static var GREAT_FOR := 2                       ## ... and so many have to stand before him, or one giant  (static only for trying him out: boot.gd, &great=3)
const BEAM_LONG := 1490.0                       ## floor px that the beam reaches at most: eight metres, about as far as the picture goes. It ends at those it is meant for (_how_far) (the road of spikes: golem_road.gd)
const BEAM_FROM := 280.0                        ## ... he burns it at those who are still coming if they will still be this far away when it fires; else his fists wait for them
const BEAM_WIDE := 95.0                         ## to both sides
const COMPANY := 0.9                            ## the camera sits so much further back while he is there (Room.company): he is two and a half times Lofi ...
const GREAT_VIEW := 0.84                        ## ... and with his great attacks still further, and it leans towards them by this share of the way, or half of them would lie outside the picture
const LEAN := 0.45
const LEAN_MOST := Vector2(330, 210)            ## px: Lofi never stands at the edge
const LEAN_FAR := Vector2(430, 270)             ## ... with the beam, which goes further ...
const FAR_VIEW := 0.76                          ## ... and at its full length, so that the picture still shows what it hits
## His moves. seconds, strike and step (metres forward) only stand in for what the drawings say. worth = against one of his blows. What a blow reaches, in floor px:
##   at, round a circle so far ahead of his middle (there his fist comes down). His slam reaches as far as Lofi's
##   sweep, wide everybody that near, up to so far to both sides (radians)
## push = how hard it throws them: the first ones leave them where the next one can meet them. from = in the middle of the four he only goes on to this one when somebody is that near.
## back_1 .. back_3 = from the end of that blow back to standing, when nobody is left to hit.
const MOVES := {
	"rise": {"seconds": 2.4},
	"roar": {"seconds": 1.2},
	"blow_1": {"seconds": 1.0, "strike": [0.6, 0.733], "step": 0.43, "worth": 1.0, "push": 0.5, "at": 130.0, "round": 150.0},
	"blow_2": {"seconds": 0.867, "strike": [0.567, 0.667], "worth": 1.0, "push": 0.5, "sweep": 290.0, "wide": 1.35, "from": 300.0},
	"blow_3": {"seconds": 0.767, "strike": [0.3, 0.4], "step": 0.36, "worth": 1.0, "push": 0.7, "sweep": 290.0, "wide": 1.9, "from": 310.0},
	"blow_4": {"seconds": 1.867, "strike": [0.6, 0.7], "worth": 3.0, "push": 1.0, "at": 165.0, "round": 380.0, "from": 375.0},
	"back_1": {"seconds": 0.567},
	"back_2": {"seconds": 0.633},
	"back_3": {"seconds": 0.633},
	"beam": {"seconds": 4.233, "strike": [1.533, 3.3], "worth": 6.0},
	"great_slam": {"seconds": 2.7, "strike": [0.8, 0.9], "step": 0.77, "worth": 4.0, "at": 166.0, "round": 230.0},
	"fall": {"seconds": 2.6},
}
const GREAT := ["beam", "great_slam"]
const THROWS := 640.0                           ## px a second: no faster than this somebody flies off when he is hit
const BITES := 6                                ## the beam's worth comes in so many bites

signal fell

static var tally := {}                          ## how often he has begun each of his attacks (tests and robots)

var calm := 0.0                                 ## seconds since somebody last fought him or Lofi ...
var tuning: Resource:                           ## ... the rest of it is as with Lofi: how long he waits, how much comes back (heal_aura.gd reads it, too)
	get:
		return lofi.tuning if is_instance_valid(lofi) else null
var aura: Node2D                                ## the same green light, as large as he is
var _healing := 0.0
var lofi: Lofi
var doing := D.RISE
var hp := 100
var max_hp := 100
var invincible := false                         ## (enemies ask before they strike)
var prey: Node2D                                ## whom he goes for
var detour := Vector2.INF                       ## something solid is in his way: the place to go to first (Ways, Survival)
var view: BeastView                             ## null while he isn't drawn (tests)
var look: Node2D
var light: Node2D                               ## the light behind his fists, and where the ground bursts (golem_fx.gd)
var hurtbox: Area2D
var struck := 0                                 ## how often one of his blows has met somebody (tests)
## What the enemies ask Lofi for. DEAD = nobody can go for him just now.
var state: int:
	get:
		if not up():
			return Lofi.State.DEAD
		return Lofi.State.ATTACK if doing == D.BLOW and _clip < _strike(_move).y else Lofi.State.IDLE

var _t := 0.0                                   ## seconds in what he is doing
var _clip := 0.0                                ## ... and in the move's drawings
var _move := "rise"
var _yaw := 0.0                                 ## the way he faces, on the floor
var _carry := 1.0                               ## how long his step in this blow is, against the drawn one
var _landed := false
var _bites := 0
var beam: Node2D                                ## the beam, as long as it burns (golem_beam.gd)
var _far := BEAM_LONG                           ## floor px: how far it gets this time
var road: Node2D                                ## the road of spikes, from his leap on (golem_road.gd; null without its pictures)
var _fists := Vector2.INF                       ## where it begins, once he can't turn any more ...
var _way := Vector2.RIGHT                       ## ... and the way it goes, on the floor
var _dug := 0
var _faces := 0.0                               ## the way he turns before he goes into the ground
var _ending := 0.0                              ## seconds that the last step of his walk takes by now
var _stage := Vector2.ZERO                      ## the middle of the great attack, in the world ...
var _shown := 0.0                               ## ... and so many seconds more it is shown
var _cut := false                               ## the light of this blow has begun
var _stamps := 0                                ## how many of this move's steps have come down ...
var _shouts := 0                                ## ... and how often he has opened his mouth
var _had := {}                                  ## whom this blow has met already
var _combo := 0                                 ## the blow that comes next
var _since := 0.0                               ## seconds since the last one
var _rest := 0.0
var _great := 4.0                               ## seconds until he may do one of the great ones (below zero: so long he could have)
var _plain := 0                                 ## his blows since the last of them (also at the beginning: his fists come first)
var _scan := 0.0                                ## seconds until he looks once more who is coming from afar
static var _did := ""                           ## the last of the two great ones: next time it is the other one's turn, also for the next golem (else every new one began with the beam)
var _over := 0.0                                ## a blow is worth one and a half: what is left over goes into the next one
var _owed := 0.0                                ## the same for what gets through to him
var _look := 0.0
var _goes := false
var _side := 1.0
var _stuck := 0.0
var _flash := 0.0
var _sore := 0.0
var _again := false                             ## he only comes up again beside Lofi, or has rested: quicker, and without a roar
var _leaves := false                            ## Lofi has sent him away: he goes as soon as the blow he is in is over
var _angry := {}                                ## enemy's id -> how much of Lofi's hammering is still in it
var _mad := {}                                  ## ... and those who go for Lofi because of it
var _room: Room
var _step_t := 0.0


## Has he bought him, and is he in the game? (His drawings only come for somebody who has him.)
static func known() -> bool:
	if live and Progress.owned.has("golem"):
		if not _asked:
			_asked = true
			LateArt.want("vine")                             # (Lofi plants his sword to call him: the drawings of the vine attack)
			LateArt.want("golem")
			Sound.want("golem")
			LateArt.when("golem", func() -> void:             # unpacked long before he is called: nothing may stutter when he climbs out of the ground
				if drawn():
					BeastView.warm_slowly(WHO, Engine.get_main_loop() as SceneTree))
		return true
	return false


static func drawn() -> bool:
	return ResourceLoader.exists("res://art/characters/%s/%s_0.png" % [WHO, WHO]) and FileAccess.file_exists("res://art/characters/%s/%s.json" % [WHO, WHO])


## Can he be shown? (In the browser his drawings have to be here, and those unpacked in which he climbs out and stands; the others follow meanwhile: rise.)
static func at_hand() -> bool:
	return blind or drawn() and BeastView.begun(WHO)


## The one who is there, null = nobody, or only his stones.
static func one(tree: SceneTree) -> Golem:
	for g in tree.get_nodes_in_group("golem"):
		if (g as Golem).doing != D.FALL and not g.is_queued_for_deletion():
			return g
	return null


## Whoever an enemy's blow can meet: Lofi, and his golem when he stands.
static func side(tree: SceneTree) -> Array:
	var out := []
	var him := tree.get_first_node_in_group("player") as Lofi
	if him:
		out.append(him)
	var g := one(tree)
	if g and g.up():
		out.append(g)
	return out


## Is this one after Lofi? Whoever fights his golem is.
static func hunts(e: Object, him: Node) -> bool:
	var t: Variant = e.get("target")
	return is_same(t, him) or t is Golem


## The one it is after, as far as it is one of the two; else Lofi.
static func whom(e: Object, him: Node2D) -> Node2D:
	var t: Variant = e.get("target")
	return t if t is Golem and is_instance_valid(t) else him


## His health for this level of Lofi's.
static func health(of: int) -> int:
	return roundi(of * SHARE)


## Nobody of stone walks about in the village. (Only the story has one; in a hunt it is shut.)
static func barred(tree: SceneTree, at: Vector2) -> bool:
	return not Story.hunting and tree.get_first_node_in_group("story") != null and Encounter.VILLAGE.has_point(at)


## Lofi's sword is in the ground: there he comes.
static func rise(who: Lofi) -> Golem:
	BeastView.hurry(WHO)
	var g := Golem.new()
	g.name = "Golem"
	g.lofi = who
	g._yaw = Vector2(who.aim.x, who.aim.y / ISO).angle()
	g.position = spot(who)
	who.get_parent().add_child(g)
	return g


## Free ground near Lofi: rather before him, then round him.
static func spot(who: Lofi, far := AHEAD) -> Vector2:
	var space := who.get_world_2d().direct_space_state
	var ahead := Vector2(who.aim.x, who.aim.y / ISO).normalized()
	var best := who.global_position
	var most := -1.0
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9, 2.6, -2.6, PI]:
		var p := Tornado.reach(space, who.global_position, who.global_position + _screen(ahead.rotated(turn)) * far, BODY)
		var got := _floor(p - who.global_position).length()
		if _in_water(who.get_tree(), p) or barred(who.get_tree(), p):
			continue
		if got > far * 0.85:
			return p
		if got > most:
			most = got
			best = p
	return best


static func _in_water(tree: SceneTree, p: Vector2) -> bool:
	return tree.get_nodes_in_group("ice").any(func(i: Node) -> bool: return i is IcePatch and (i as IcePatch).is_water(p))


## Lofi stands somewhere else behind a dark screen (a rest, a journey): so does he. rested = and he is whole again.
static func with_him(who: Lofi, rested := false) -> void:
	var g := one(who.get_tree())
	if rested:
		who._golem_wait = 0.0
		who.golem_life = 1.0
	if g == null:
		return
	if rested:
		g.max_hp = health(who.max_hp)
		g.hp = g.max_hp
	if not barred(who.get_tree(), who.global_position):
		g.global_position = spot(who, BESIDE)
		g.velocity = Vector2.ZERO
		g._yaw = Vector2(who.aim.x, who.aim.y / ISO).angle()
	g._stand()


func _ready() -> void:
	max_hp = health(lofi.max_hp)
	hp = clampi(roundi(max_hp * lofi.golem_life), 1, max_hp)
	_great = minf(_great, GREAT_EVERY)
	add_to_group("golem")
	collision_layer = 4                               # enemies run against him, not through him ...
	collision_mask = 1                                # ... and he pushes them aside
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	add_collision_exception_with(lofi)
	lofi.add_collision_exception_with(self)
	var body := CollisionShape2D.new()
	body.shape = CircleShape2D.new()
	(body.shape as CircleShape2D).radius = BODY
	add_child(body)
	hurtbox = Area2D.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = 32                      # where the wolves' teeth and the yetis' tusks look for Lofi
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	hurtbox.monitorable = false
	var h := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(150, TALL * PX * 0.7)
	h.shape = box
	h.position = Vector2(0, -box.size.y * 0.5)
	hurtbox.add_child(h)
	add_child(hurtbox)
	look = Node2D.new()
	look.name = "Look"
	add_child(look)
	if drawn():
		view = BeastView.new()
		view.who = WHO
		look.add_child(view)
		var cover := Cover.new()                      # behind him Lofi shows as an outline
		cover.name = "Cover"
		cover.view = view
		add_child(cover)
		light = LIGHT.put_on(self, view)
	aura = HEAL.new()
	add_child(aura)
	aura.scale = Vector2.ONE * 1.9
	aura.front.scale = aura.scale
	lofi.hit_landed.connect(_on_lofi_hit)
	var n: Node = lofi
	while n and not n is Room:
		n = n.get_parent()
	_room = n as Room
	if _room:
		_room.company = COMPANY
	_begin_rise(lofi.golem_rests)
	lofi.golem_rests = false


func _exit_tree() -> void:
	_let_go()
	if _room and is_instance_valid(_room):
		_room.company = 1.0
		_room.drift = Vector2.ZERO
	if is_instance_valid(lofi):
		lofi.remove_collision_exception_with(self)


func _lean_along(delta: float) -> void:
	if _room == null or not is_instance_valid(_room) or not is_instance_valid(lofi):
		return
	_shown = maxf(_shown - delta, 0.0)
	if doing == D.BLOW and _move in GREAT:
		_stage = global_position + _screen(front()) * (clampf(_far * 0.6, 400.0, 900.0) if _move == "beam" else 640.0)
		_shown = 0.9
	var most := LEAN_FAR if _move == "beam" else LEAN_MOST
	var to := ((_stage - lofi.global_position) * LEAN).clamp(-most, most) if _shown > 0.0 else Vector2.ZERO
	_room.drift = _room.drift.lerp(to, 1.0 - exp(-delta * 2.6))
	if doing != D.FALL:
		var back := lerpf(GREAT_VIEW, FAR_VIEW, clampf(inverse_lerp(900.0, BEAM_LONG, _far), 0.0, 1.0)) if _move == "beam" else GREAT_VIEW
		_room.company = back if _shown > 0.0 else COMPANY


## Does he stand and fight?
func up() -> bool:
	return doing in [D.ROAR, D.STAND, D.BLOW] and hp > 0


## The way he faces, on the floor.
func front() -> Vector2:
	return Vector2.from_angle(_yaw)


# --- what the mammoth does to whoever it is after ---

func _snow() -> Node:
	return lofi._snow() if is_instance_valid(lofi) else null


func _shake(strength := 1.0) -> void:
	if is_instance_valid(lofi):
		lofi._shake(strength * clampf(1.3 - global_position.distance_to(lofi.global_position) / 1300.0, 0.15, 1.0))


# --- every step --------------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	CastShadow.in_shade(self, delta)
	_t += delta
	_since += delta
	_rest = maxf(_rest - delta, 0.0)
	_great -= delta
	_flash = maxf(_flash - delta / 0.15, 0.0)
	_sore = maxf(_sore - delta, 0.0)
	if doing != D.FALL and (not is_instance_valid(lofi) or lofi.state == Lofi.State.DEAD):
		fall()
	_recover(delta)
	_look -= delta
	if _look <= 0.0:
		_look = 0.2
		_calm_down(0.2)
		_draw_eyes()
		if up():
			var before := prey
			if doing == D.BLOW and _move == "beam":
				prey = _line_up(maxf(_strike("beam").x - _clip, 0.0))[0]
			else:
				prey = _choose()
			_find_way()
			if prey and not _wanted(before) and _since > 5.0 and doing == D.STAND:      # somebody new
				_since = 0.0
				Sound.at("golem_growl", self)
	match doing:
		D.RISE:
			velocity = Vector2.ZERO
			_clip += delta * (2.0 if _again else 1.0)
			_stamp()
			if _clip >= _secs("rise"):
				_come_up()
		D.ROAR:
			velocity = Vector2.ZERO
			_clip += delta
			_stamp()
			if _clip >= _secs("roar") or _leaves:
				_stand()
		D.STAND:
			_walk(delta)
		D.BLOW:
			_blow(delta)
		D.SINK:
			velocity = Vector2.ZERO
			if _turns():                                              # (he comes and goes facing us, so he turns round first)
				_yaw = rotate_toward(_yaw, _faces, 6.0 * delta)
			else:
				_clip -= delta * 2.6
			if _clip <= 0.0 and _leaves:
				lofi.golem_left(float(hp) / max_hp)
				queue_free()
			elif _clip <= 0.0:
				global_position = spot(lofi, BESIDE)
				_begin_rise(true)
		D.FALL:
			velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
			_clip += delta
			_stamp()
			if _clip >= _secs("fall") + 3.0:
				look.modulate.a = move_toward(look.modulate.a, 0.0, delta / 0.8)
				if look.modulate.a <= 0.0:
					queue_free()
	Ground.step(self)
	_lean_along(delta)
	_show(delta)


func _begin_rise(again: bool) -> void:
	_again = again
	doing = D.RISE
	_play("rise")
	_yaw = _drawn_way("rise", _yaw)
	_stuck = 0.0
	hurtbox.set_deferred("monitorable", false)
	Sound.at("golem_rise", self, 0.6 if again else 1.0, 1.25 if again else 1.0, 0.02)
	_break_ground(1.0)
	if not again:
		_shake(1.4)


## Out of the ground: from now on he is somebody to go for.
func _come_up() -> void:
	_stand()
	if _again:
		return
	Sound.at("golem_roar", self, 1.0, 1.0, 0.03)
	_shake(2.2)
	_break_ground(1.4)
	if blind or view and view.has("roar"):
		doing = D.ROAR
		_play("roar")


## A move from its beginning on.
func _play(m: String) -> void:
	_t = 0.0
	_clip = 0.0
	_move = m
	_stamps = 0
	_shouts = 0
	if view and view.has(m):
		view.play(m, 0.0, true)


func _stand() -> void:
	doing = D.STAND
	_t = 0.0
	_stuck = 0.0
	_goes = false
	invincible = false
	hurtbox.set_deferred("monitorable", true)
	_look = 0.0


## The way, on the floor, nearest to this one in which a move is drawn.
func _drawn_way(m: String, yaw: float) -> float:
	if view == null or not view.has(m):
		return yaw
	var a := view.nearest(m, _screen(Vector2.from_angle(yaw)).angle())
	return Vector2(cos(a), sin(a) / ISO).angle()


func _turns() -> bool:
	return doing == D.SINK and _t < 0.8 and absf(angle_difference(_yaw, _faces)) > 0.1


## He goes into the ground here, and comes up beside Lofi.
func _go_under() -> void:
	doing = D.SINK
	_t = 0.0
	_faces = _drawn_way("rise", _yaw)
	_clip = _secs("rise")
	velocity = Vector2.ZERO
	hurtbox.set_deferred("monitorable", false)
	Sound.at("golem_rise", self, 0.5, 1.4, 0.02)
	_break_ground(0.8)
	_draw_eyes()


func _break_ground(big: float) -> void:
	for k in 8:
		var a := Vector2.from_angle(TAU * k / 8.0)
		Fx.dust(get_parent(), global_position + _screen(a) * 70.0 * big, _screen(a), 3, 1.9 * big, 0.6)
	Fx.rocks(get_parent(), global_position, Vector2.ZERO, 0.9 * big)
	var trail := _snow()
	if trail:
		trail.crater(global_position, 95.0 * big, 0.8)


# --- with Lofi ---------------------------------------------------------------------------------------------------------------

## Lofi sends him away: he goes back into the ground.
func leave() -> void:
	if up() and not _leaves:
		_leaves = true
		Sound.at("golem_growl", self)
		if doing == D.BLOW and _clip < 0.25 and not _move in GREAT:      # (he had hardly begun it)
			_stand()


## After somebody, or after Lofi, or he stands there.
func _walk(delta: float) -> void:
	if _leaves:
		_go_under()
		return
	if _since > 1.6:
		_combo = 0
	if MammothScene.playing or DialogueBox.active or lofi.resting:      # somebody speaks, or it is dark: he waits
		_run(Vector2.ZERO, _to(lofi), delta)
		return
	_scan -= delta
	if _rest <= 0.0 and _scan <= 0.0 and _ripe("beam"):
		_scan = 0.2
		var coming := _from_afar()
		if coming != Vector2.ZERO:
			_begin("beam", coming)
			return
	if _wanted(prey):
		var to := _to(prey)
		if to.length() <= REACH and _rest <= 0.0 and _sees(prey):
			_begin(_next(to), to)
			return
		var goal := to if not detour.is_finite() else _floor(detour - global_position)
		_run(goal.normalized() * (RUN if goal.length() > 300.0 else WALK * 1.3) if to.length() > REACH * 0.8 or detour.is_finite() else Vector2.ZERO, to, delta)
		_getting_on(delta, goal.length() > 120.0)
		return
	if global_position.distance_to(lofi.global_position) > LOST and not barred(get_tree(), lofi.global_position):
		_go_under()
		return
	var place := _place()
	var left := _floor(place - global_position)
	var off := _to(lofi).length()
	if _goes:
		_goes = left.length() > 45.0
	else:
		_goes = off > FOLLOWS or off < 95.0
	if not _goes or barred(get_tree(), place):
		_run(Vector2.ZERO, _floor(lofi.aim) if off < FOLLOWS else _to(lofi), delta)
		_stuck = 0.0
		return
	var goal := left if not detour.is_finite() else _floor(detour - global_position)
	_run(goal.normalized() * (RUN if off > FOLLOWS * 1.35 else WALK), goal, delta)
	_getting_on(delta, true)


## Where he likes to stand: behind Lofi, a little to the side he is on already.
func _place() -> Vector2:
	var ahead := _floor(lofi.aim).normalized()
	var from := -_to(lofi)
	if absf(ahead.cross(from)) > 60.0:
		_side = signf(ahead.cross(from))
	return Tornado.reach(get_world_2d().direct_space_state, lofi.global_position, lofi.global_position + _screen((-ahead).rotated(-0.9 * _side)) * BESIDE, BODY)


## He wants to go on and can't: after a while he takes the way through the ground.
func _getting_on(delta: float, wants: bool) -> void:
	_stuck = _stuck + delta if wants and _floor(get_real_velocity()).length() < 45.0 else 0.0
	if _stuck > STUCK and not barred(get_tree(), lofi.global_position):
		_go_under()


## He goes where his nose points, and turns on the spot when he stands; so his feet never slide sideways.
func _run(want: Vector2, eyes: Vector2, delta: float) -> void:
	var speed := _floor(velocity).length()
	var aim := want if want.length() > 25.0 else eyes
	if aim.length() > 1.0:
		var off := absf(angle_difference(_yaw, aim.angle()))
		if want.length() > 25.0 or off > 0.35:
			_yaw = rotate_toward(_yaw, aim.angle(), lerpf(4.2, 3.4, clampf(speed / RUN, 0.0, 1.0)) * delta)
		var pace := want.length() * clampf(1.25 - off / 1.6, 0.15, 1.0) if want.length() > 25.0 else 0.0
		speed = move_toward(speed, pace, (1300.0 if pace < speed else 900.0) * delta)
	else:
		speed = move_toward(speed, 0.0, 1300.0 * delta)
	velocity = _screen(front() * speed)


func _find_way() -> void:
	var to: Node2D = prey if _wanted(prey) else lofi
	if way.is_valid():
		way.call(self, to)
	else:
		Ways.show([self], to)


# --- whom they go for ------------------------------------------------------------------------------------------------------------

## Whoever is after the two of them goes for the golem, as long as he is near enough. For Lofi only somebody who has him right before his nose and the golem far away, or whom Lofi has
## hammered at for a while. Nobody changes his mind in the middle of a blow.
func _draw_eyes() -> void:
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		if not "target" in e:
			continue
		var t: Variant = e.get("target")
		var on_me := is_same(t, self)
		if not on_me and not is_same(t, lofi) or not _may_turn(e):
			continue
		if (up() and _wants_me(e, on_me)) != on_me:
			_send(e, lofi if on_me else self)


func _wants_me(e: Node2D, on_me: bool) -> bool:
	if _mad.has(e.get_instance_id()):
		return false
	var me := _off(e)
	if me > EYES * (1.25 if on_me else 1.0):
		return false
	return me * KEEN * (0.8 if on_me else 1.0) < _floor(Tornado.near_of(e, lofi.global_position) - lofi.global_position).length() + 120.0


## Is he free to look round just now?
static func _may_turn(e: Node2D) -> bool:
	if e is DireWolf:
		return (e as DireWolf).state == DireWolf.S.CHASE
	if e is YetiMob:
		return (e as YetiMob).state == YetiMob.S.STALK
	if e is Mammoth:
		return (e as Mammoth).state in [Mammoth.S.STALK, Mammoth.S.OPEN]
	return false


static func _send(e: Node2D, to: Node2D) -> void:
	e.set("target", to)
	if "detour" in e:
		e.set("detour", Vector2.INF)
	if e is YetiMob:
		(e as YetiMob)._sent = -1.0                          # (another pack from now on: YetiPack.of(target))


## He goes: nobody may be left looking for him.
func _let_go() -> void:
	if not is_instance_valid(lofi):
		return
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		if e is Node2D and "target" in e and is_same(e.get("target"), self):
			_send(e, lofi)


func _on_lofi_hit(whom_: Node) -> void:
	if whom_ is Node2D and whom_.is_in_group("enemies"):
		var id := whom_.get_instance_id()
		_angry[id] = minf(float(_angry.get(id, 0.0)) + 1.0, ANGRY + 2.0)
		if _angry[id] >= ANGRY:
			_mad[id] = true


func _calm_down(seconds: float) -> void:
	for id: int in _angry.keys():
		_angry[id] = float(_angry[id]) - CALMS * seconds
		if _angry[id] < ANGRY * 0.4:
			_mad.erase(id)
		if _angry[id] <= 0.0:
			_angry.erase(id)


# --- whom he goes for ----------------------------------------------------------------------------------------------------------------

func _choose() -> Node2D:
	var best: Node2D = null
	var least := INF
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		if not _wanted(e):
			continue
		var off := _off(e)
		if off > SEEKS or _floor(e.global_position - lofi.global_position).length() > LEASH:
			continue
		off -= (130.0 if is_same(e, prey) else 0.0) + (150.0 if is_same(e.get("target"), lofi) else 0.0)
		if off < least:
			least = off
			best = e
	return best


## Somebody to fight: he is after the two of them, and there. (Untyped: he may be gone by now.) coming: it is enough that he will be there soon, whoever has only just come in still fades.
func _wanted(e: Variant, coming := false) -> bool:
	return is_instance_valid(e) and (e as Node).is_in_group("enemies") and "target" in e and hunts(e, lofi) and (Tornado._there(e) or coming and int(e.get("hp")) > 0 and (e as CanvasItem).is_visible_in_tree()) \
			and (e as Node).get_node_or_null("Whirled") == null


## Floor px from him to the nearest of somebody.
func _off(e: Node2D) -> float:
	return _to(e).length()


func _to(e: Node2D) -> Vector2:
	return _floor(Tornado.near_of(e, global_position) - global_position)


## Nothing solid between them, or too near for that to help.
func _sees(e: Node2D) -> bool:
	if _off(e) <= OVER:
		return true
	var ray := PhysicsRayQueryParameters2D.create(global_position + Ground.FEET, Tornado.near_of(e, global_position) + Ground.FEET, 1)
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


# --- his blows -----------------------------------------------------------------------------------------------------------------------

## The next blow of the four; now and then, when it is worth it, one of the great ones.
func _next(to: Vector2) -> String:
	if _combo == 0 and _worth_it(to):
		for m: String in (["beam", "great_slam"] if _did == "great_slam" else ["great_slam", "beam"]):
			if _ripe(m) and (m == "beam" or _room_for(to)):              # (between trees and rocks the road would only be a stump, on a lake there is no ground)
				return m
	return "blow_%d" % (_combo + 1)


## Has he waited and struck long enough for this one of the great ones? They come strictly by turns; only where the other one couldn't come for three times as long (nothing but trees, a lake)
## the same one may come twice.
func _ripe(m: String) -> bool:
	return _great <= 0.0 and _plain >= PLAIN and _greats().has(m) and (_did != m or _great <= -maxf(3.0 * GREAT_EVERY, 30.0) or _greats().size() == 1)


## Is somebody worth the beam still on his way (GREAT_FOR of them in one line, or one giant), and nobody here yet? The way to the one he means then, on the floor; zero = no.
func _from_afar() -> Vector2:
	if not _greats().has("beam") or get_tree().get_nodes_in_group("enemies").any(func(e: Node) -> bool: return _wanted(e) and _off(e) < REACH * 1.2):
		return Vector2.ZERO
	var line := _line_up(_strike("beam").x, BEAM_FROM)
	if line[0] == null or int(line[1]) < GREAT_FOR:
		return Vector2.ZERO
	prey = line[0]
	return _to(prey)


## In whose direction would the beam meet the most of them, so many seconds from now (they run towards him meanwhile)? [him, how many], [null, 0] = nobody. A giant counts like GREAT_FOR.
## least: only those who will still be this far away.
func _line_up(soon: float, least := 0.0) -> Array:
	var them := []
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		if not _wanted(e, soon > 0.8):
			continue
		var to := _to(e)
		var off := maxf(to.length(), 1.0)
		var comes := maxf(-_floor((e as CharacterBody2D).velocity).dot(to / off), 0.0) if e is CharacterBody2D else 0.0
		if off > SEEKS * 0.5 and not Tornado.giant(e):           # (whoever is still that far away and after them will run, also if he has only just come in)
			comes = maxf(comes, float(e.get("run_speed")) * 0.9 if "run_speed" in e else 0.0)
		var then := maxf(off - comes * soon, minf(off, 200.0))
		if then >= least and then < BEAM_LONG and _sees(e):
			them.append([e, to / off * then])
	var best: Array = [null, 0]
	var most := -INF
	for a: Array in them:
		var way_ := (a[1] as Vector2).normalized()
		var n := GREAT_FOR - 1 if Tornado.giant(a[0]) else 0
		for b: Array in them:
			n += int((b[1] as Vector2).dot(way_) > 0.0 and absf((b[1] as Vector2).cross(way_)) < BEAM_WIDE)
		if n + 0.6 * front().dot(way_) > most:                     # (as many on two sides: rather the way he looks already)
			most = n + 0.6 * front().dot(way_)
			best = [a[0], n]
	return best


## How far the beam has to go: to the farthest of those who stand in its line now, and a little into him.
func _how_far() -> float:
	var far := 0.0
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		if _wanted(e, true):
			var to := _to(e)
			if to.length() < BEAM_LONG and to.dot(front()) > 0.0 and absf(to.cross(front())) < BEAM_WIDE * 1.3:
				far = maxf(far, to.dot(front()) + 40.0)
	if far == 0.0:                                               # (he is still turning to them)
		far = _off(prey) + 40.0 if _wanted(prey, true) else _far
	return clampf(far, 260.0, BEAM_LONG)


## Can the road of spikes unfold that way (no wall, no lake)? to: from him to the one he means, on the floor.
func _room_for(to: Vector2) -> bool:
	var ahead := to.normalized()
	return ROAD.has_room(get_parent(), global_position + _screen(ahead) * (float(MOVES["great_slam"]["at"]) + 0.77 * PX), ahead, PX)


## The great ones that are drawn.
func _greats() -> Array:
	return GREAT if view == null or blind else GREAT.filter(func(m: String) -> bool: return view.has(m))


func _worth_it(to: Vector2) -> bool:
	if _greats().is_empty():
		return false
	if Tornado.giant(prey):
		return true
	var n := 0
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		if _wanted(e) and _off(e) < GREAT_FROM and absf(to.angle_to(_to(e))) < 0.65:
			n += 1
	return n >= (1 if _great <= -3.0 else GREAT_FOR)                  # (once it has been his turn for a while a single one will do, or the road would hardly ever come in the hunt: one against five beams)


func _begin(m: String, to: Vector2) -> void:
	if m == "beam":                                              # rather at the many than at the nearest
		var line := _line_up(_strike(m).x)
		if line[0] != null:
			prey = line[0]
			to = _to(prey)
	doing = D.BLOW
	_play(m)
	_landed = false
	_cut = false
	beam = null
	road = ROAD.begin(get_parent(), PX) if m == "great_slam" and view else null
	_fists = Vector2.INF
	_dug = 0
	_far = _how_far()
	_bites = 0
	_had = {}
	var its: Dictionary = MOVES[m]
	var steps := _path(m, _secs(m)) * PX
	_carry = 1.0                                                 # (only a little longer or shorter than drawn, or the leg he stands on would slide)
	if steps > 1.0:
		_carry = clampf((to.length() - float(its.get("at", float(its.get("sweep", 300.0)) * 0.7))) / steps, 0.6, 1.3)
	if m in GREAT:
		_great = GREAT_EVERY
		_plain = 0
		_did = m
	else:
		_plain += 1
	tally[m] = int(tally.get(m, 0)) + 1
	if view == null or not view.has(m):                          # (when he opens his mouth stands in the drawings: _stamp)
		if m in GREAT:
			Sound.at("golem_roar", self, 0.9, 1.04)
		elif m == "blow_4":
			Sound.at("golem_shout", self)
	Fx.dust(get_parent(), global_position, Vector2.ZERO, 3, 1.5, 0.4)


## Nobody left to hit: from the end of this blow back to standing.
func _back() -> void:
	_combo = 0
	_carry = 1.0
	_play("back_" + _move.right(1))


func _blow(delta: float) -> void:
	var st := _strike(_move)
	var was := _clip
	_clip += delta * (1.7 if _leaves and _move.begins_with("back") else 1.0)
	if _clip < st.x - 0.16 and _wanted(prey, _move == "beam"):   # until just before it he turns with the one he means; after that whoever steps aside is safe
		_yaw = rotate_toward(_yaw, _to(prey).angle(), 3.8 * delta)
	velocity = _screen(front()) * (_path(_move, _clip) - _path(_move, was)) * PX * _carry / delta
	_stamp()
	if light:
		if not _cut and _clip >= st.x - 0.16:                    # (he has turned to the one he means)
			_cut = true
			light.swing(_move, front())
		light.follow(_clip)
	if _move.begins_with("back"):
		if _clip >= _secs(_move):
			_stand()
		return
	if _move == "great_slam" and not _fists.is_finite() and _clip >= st.x - 0.16:      # where his fists will come down, and which way the ground will tear open
		_way = front()
		_fists = global_position + _screen(_way) * ((_path(_move, st.y) - _path(_move, _clip)) * PX * _carry + float(MOVES[_move]["at"]))
		if is_instance_valid(road):
			road.aim(_fists, _way)
	if _move != "beam":
		var quick := st.y < 0.5                                   # (the backhand follows so soon that there is no time to grind back)
		var sounds := maxf(st.y - (0.38 if quick else 0.65), 0.0)      # (his arm grinds back before it flies: the fist lands 0.65 s after the sound begins)
		if was <= sounds and _clip > sounds:
			var deeper := 0.92 if _move in ["blow_4", "great_slam"] else 1.0
			Sound.at("golem_swing_quick" if quick else "golem_swing", self, 1.0, deeper)
	if _move == "beam":
		_burn(st, was)
		while _bites < BITES and _clip >= st.x + (st.y - st.x) * _bites / BITES:
			_bites += 1
			_had = {}
			_shake(0.7)
			_strike_all(_in_beam, float(MOVES["beam"]["worth"]) / BITES, 0.35)
	elif not _landed and _clip >= st.y - 0.02:
		_landed = true
		_land()
	if _move == "great_slam" and _landed and _clip <= st.y + 0.5:      # it tears open from his fists to its far end
		_tear((_clip - st.y - 0.067) * 30.0)
	if _clip < _secs(_move):
		return
	var great := _move in GREAT
	_since = 0.0
	_combo = 0 if great or _move == "blow_4" else _combo + 1
	_rest = 0.55 if _combo == 0 else 0.0
	prey = _choose()                                             # (whoever it was may be beaten)
	if _combo == 0:
		_stand()
	elif _leaves:
		_back()
	elif _wanted(prey) and _to(prey).length() <= float(MOVES["blow_%d" % (_combo + 1)]["from"]) and _sees(prey):
		_begin(_next(_to(prey)), _to(prey))
	else:
		_back()


## What the drawings of a move know: when something of him comes down on the ground, and where (stamps), and when he opens his mouth (roars).
func _stamp() -> void:
	if view == null or not view.has(_move):
		return
	var all: Array = view.about(_move).get("stamps", [])
	while _stamps < all.size() and _clip >= float(all[_stamps][0]):
		_stamps += 1
		_tread(all[_stamps - 1], doing in [D.BLOW, D.ROAR])
	all = view.about(_move).get("roars", [])
	while _shouts < all.size() and _clip >= float(all[_shouts][0]):
		_shouts += 1
		var how := str(all[_shouts - 1][2])
		if how.begins_with("growl"):
			Sound.at("golem_growl", self)
		elif how.begins_with("long"):
			Sound.at("golem_roar" if _move in GREAT else "golem_shout", self, 0.95)
		elif how.begins_with("short") and randf() < 0.3:
			Sound.at("golem_shout", self)


## One stamp: [seconds, metres to his right, metres ahead, how hard]. sounds: not where the move has a sound of its own for it (rising, falling apart).
func _tread(s: Array, sounds := true) -> void:
	var hard := float(s[3])
	var right := front().orthogonal() * (1.0 if view and view.mirrored() else -1.0)      # (drawn the other way round his left is on the right)
	var at := global_position + _screen(right * float(s[1]) + front() * float(s[2])) * PX
	Fx.dust(get_parent(), at, Vector2.ZERO, 3, 1.6 * hard, 0.5)
	if sounds:
		Sound.at("golem_step", self, 0.9 * hard)
	_shake(0.5 * hard)


## The beam: light gathers for a second, then it burns from before his chest to those it is meant for, or to something solid.
func _burn(st: Vector2, was: float) -> void:
	var gathers := st.x - BEAM.GATHERS
	if was <= gathers and _clip > gathers:
		Sound.at("golem_charge", self, 1.0, 1.0, 0.0)
		if view and view.has("beam"):
			beam = BEAM.begin(get_parent(), BEAM_LONG, PX, st)
	if _clip < st.x - 0.1:
		var to := Tornado.reach(get_world_2d().direct_space_state, global_position, global_position + _screen(front()) * _how_far(), 24.0)
		_far = maxf(_floor(to - global_position).length(), 260.0)
	if was <= st.x and _clip > st.x:
		Sound.at("golem_beam", self, 1.0, 1.0, 0.0)
		_shake(3.4)
	if is_instance_valid(beam):
		beam.feed(_clip, global_position, front(), view.mirrored(), _chest(_clip), _far)


## Where the light sits in his chest at this moment of the move: metres to his right, ahead, up.
func _chest(clip: float) -> Vector3:
	var all: Array = view.about(_move).get("source", []) if view and view.has(_move) else []
	var at: Array = view.about(_move)["at"] if not all.is_empty() else []
	for i in range(1, mini(all.size(), at.size())):
		if clip <= float(at[i]):
			var u := clampf(inverse_lerp(float(at[i - 1]), float(at[i]), clip), 0.0, 1.0)
			return Vector3(lerpf(all[i - 1][0], all[i][0], u), lerpf(all[i - 1][1], all[i][1], u), lerpf(all[i - 1][2], all[i][2], u))
	return Vector3(-0.03, 0.3, 1.8) if all.is_empty() else Vector3(all[-1][0], all[-1][1], all[-1][2])


## His legs in walking and running: with the drawings when they say so, else one step a metre.
func _tramp(delta: float, was: float) -> void:
	var speed := _floor(velocity).length()
	var all: Array = view.about(view.move).get("stamps", []) if view else []
	if not all.is_empty():
		var now := view.clock()
		for s: Array in all:
			if was < float(s[0]) and now >= float(s[0]) or now < was and (float(s[0]) > was or float(s[0]) <= now):      # (the loop has begun again)
				_tread(s)
		return
	_step_t += delta * speed / PX
	if speed > 60.0 and _step_t >= 0.95:
		_step_t = 0.0
		_tread([0.0, 0.0, 0.2, 0.8])


## The road of spikes, so many thirtieths of a second after the ground has burst: whoever stands where it has come to is hit, and the snow is dug up.
func _tear(frames: float) -> void:
	_strike_all(_in_road.bind(frames), float(MOVES["great_slam"]["worth"]), 1.0)
	var trail := _snow()
	while _dug < 5 and frames >= _dug * 1.4:
		var ahead := (0.10 + 0.21 * _dug) * ROAD.long()
		if trail and (not is_instance_valid(road) or road.is_free(ahead)):
			trail.crater(_fists + _screen(_way) * ahead * PX, 90.0 + 34.0 * _dug, 0.9)
		_dug += 1
		if _dug == 1:
			_shake(3.6)


## His fist (or both of them) is down.
func _land() -> void:
	var its: Dictionary = MOVES[_move]
	var slam := _move in ["blow_4", "great_slam"]
	if _move != "great_slam":
		_strike_all(_in_blow, float(its["worth"]), float(its["push"]))
	elif is_instance_valid(road):
		road.burst()
	if not its.has("sweep"):
		var at := global_position + _screen(front()) * float(its.get("at", 185.0))
		Sound.at("golem_slam" if slam else "golem_hit", self)
		_shake(3.0 if slam else 1.5)
		if light:
			light.call("slam" if slam else "punch", at, front())
		var trail := _snow()
		if trail:
			trail.crater(at, 130.0 if slam else 70.0, 1.0)


func _in_blow(to: Vector2) -> bool:
	var its: Dictionary = MOVES[_move]
	if its.has("sweep"):
		return to.length() <= float(its["sweep"]) and (to.length() < 70.0 or absf(front().angle_to(to)) <= float(its["wide"]))
	return (to - front() * float(its["at"])).length() <= float(its["round"])


func _in_beam(to: Vector2) -> bool:
	return to.dot(front()) > 0.0 and to.dot(front()) < _far + 60.0 and absf(to.cross(front())) < BEAM_WIDE


func _in_road(to: Vector2, frames: float) -> bool:
	var off := _floor(global_position + _screen(to) - _fists) / PX
	return off.length() * PX < float(MOVES["great_slam"]["round"]) or ROAD.covers(off.cross(_way), off.dot(_way), frames)


## Everybody it reaches (reaches: from his middle to somebody, on the floor), each of them once. push = how hard it throws them.
func _strike_all(reaches: Callable, worth: float, push: float) -> void:
	var points := -1
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		var id := e.get_instance_id()
		if _had.has(id) or not "target" in e or not Tornado._there(e) or not reaches.call(_to(e)) or not _sees(e):
			continue
		if points < 0:                                             # (what isn't whole goes over into his next blow, so that all of them together are worth one and a half)
			_over += worth * BLOW
			points = int(_over + 0.0001)
			_over -= points
		if points == 0:
			return
		_had[id] = true
		struck += 1
		var at := Tornado.near_of(e, global_position)
		var before := HitNumber.life(e)
		e.call("take_hit", points, global_position, _screen(_to(e).normalized()))
		if e is CharacterBody2D:                                   # (what throws them back counts the points of a blow: his would send a wolf right out of the picture)
			(e as CharacterBody2D).velocity = (e as CharacterBody2D).velocity.limit_length(THROWS * push)
		HitNumber.from_blow(get_parent(), e, at, before, points)
		Fx.hit_burst(get_parent(), at + Vector2(0, -60), _screen(_to(e).normalized()))


# --- what is done to him ---------------------------------------------------------------------------------------------------------------

## Out of a fight his cracks close by themselves, slowly.
func _recover(delta: float) -> void:
	if not up() or get_tree().get_nodes_in_group("enemies").any(func(e: Node) -> bool: return hunts(e, lofi) \
			and minf((e as Node2D).global_position.distance_to(global_position), (e as Node2D).global_position.distance_to(lofi.global_position)) < 1600.0):
		calm = 0.0
	else:
		calm += delta
	if calm < float(tuning.calm_after) or hp >= max_hp:
		_healing = 0.0
		return
	_healing += max_hp * float(tuning.calm_heal) * delta
	var whole := int(_healing)
	_healing -= whole
	hp = mini(hp + whole, max_hp)


func take_hit(damage: int, from_position: Vector2, direction: Vector2) -> void:
	if not up() or damage <= 0:
		return
	calm = 0.0
	_owed += damage * HIDE
	var whole := int(_owed + 0.0001)
	_owed -= whole
	hp = maxi(hp - whole, 0)
	_flash = 1.0
	var from := direction if direction != Vector2.ZERO else global_position - from_position
	Fx.rocks(get_parent(), global_position + from.normalized() * -30.0, from.normalized(), 0.35)      # chips fly off him
	if hp <= 0:
		fall()
	elif _sore <= 0.0:
		_sore = 1.3
		Sound.at("golem_hurt", self)


## He comes apart, and his stones go back into the ground after a while.
func fall() -> void:
	if doing == D.FALL:
		return
	hp = 0
	if is_instance_valid(road) and not road.is_open():              # (he fell in the middle of his leap)
		road.queue_free()
	doing = D.FALL
	_play("fall")
	prey = null
	collision_layer = 0
	hurtbox.set_deferred("monitorable", false)
	Sound.at("golem_fall", self, 1.0, 1.0, 0.03)
	if view == null or not view.has("fall"):                       # (else the stones bring dust and shaking with them, one after the other)
		_shake(1.8)
		_break_ground(1.3)
	_let_go()
	if _room and is_instance_valid(_room):
		_room.company = 1.0
	if is_instance_valid(lofi):
		lofi.golem_fell()
	fell.emit()


# --- his drawings -------------------------------------------------------------------------------------------------------------------------

func _secs(m: String) -> float:
	return float((view.about(m) if view and view.has(m) else MOVES[m])["seconds"])


## When this move strikes: from, to.
func _strike(m: String) -> Vector2:
	var s: Array = (MOVES[m] as Dictionary).get("strike", [0.0, 0.0])
	if view and view.has(m):
		s = view.about(m).get("strike", s)
	return Vector2(s[0], s[1])


## Metres he has stepped forward in it by then.
func _path(m: String, t: float) -> float:
	if view and view.has(m) and view.about(m).has("path"):
		var p: Array = view.about(m)["path"]
		var at: Array = view.about(m)["at"]
		for i in range(1, mini(p.size(), at.size())):
			if t <= float(at[i]):
				return lerpf(p[i - 1], p[i], clampf(inverse_lerp(float(at[i - 1]), float(at[i]), t), 0.0, 1.0))
		return float(p[-1]) if not p.is_empty() else 0.0
	var s := _strike(m)
	return float(MOVES[m].get("step", 0.0)) * smoothstep(s.x - 0.34, s.y, t)


func _show(delta: float) -> void:
	if view == null:
		if doing == D.STAND:
			_tramp(delta, 0.0)
		return
	match doing:
		D.STAND:
			_gait(delta)
		D.RISE, D.SINK, D.FALL:
			var m := "rise" if doing != D.FALL else "fall"
			if _turns():
				view.play("idle")
				view.advance(delta)
			elif view.has(m):
				view.play(m)
				view.at(_clip)
			else:                                                 # (not drawn yet: he is just there, and gone)
				view.play("idle")
				view.at(0.0)
				look.modulate.a = clampf(_clip / 0.4, 0.0, 1.0) if doing != D.FALL else 1.0 - clampf(_clip / 0.6, 0.0, 1.0)
		D.BLOW, D.ROAR:
			if view.has(_move):
				view.at(_clip)
	view.face(_screen(front()))
	var tint := Color.WHITE.lerp(Color(1.8, 1.8, 1.8), _flash)
	view.modulate = Color(tint.r, tint.g, tint.b)


## Standing, walking, running. He sets off, and he stops, at the moment of a step that is nearest to how he stands (the drawings know it: "stands"); from walking to running and back he
## changes in the middle of the same step.
func _gait(delta: float) -> void:
	var speed := _floor(velocity).length()
	var now := view.move
	var on := now in ["walk", "run"]
	var want := "idle"
	if speed >= 30.0:
		want = "run" if view.has("run") and speed > WALK * (1.35 if now == "run" else 1.6) else "walk"
	var was := view.clock()
	if want == "idle" and on and view.about(now).has("stands") and _ending < 0.6:      # the last step comes to its end
		_ending += delta
		var half := _secs(now) * 0.5
		var stands := float(view.about(now)["stands"])
		view.advance(delta, float(view.about(now)["stride_mps"]) * PX * 1.5)
		_tramp(delta, was)
		if fposmod(view.clock() - stands, half) > fposmod(was - stands, half):
			return
	_ending = 0.0
	if want != now:
		var from := 0.0
		if want != "idle":
			from = was * _secs(want) / maxf(_secs(now), 0.01) if on else float(view.about(want).get("stands", 0.0))
		view.play(want)
		view.wind(from)
		was = from
	view.advance(delta, speed)
	if speed >= 30.0:
		_tramp(delta, was)


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / ISO)


static func _screen(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y * ISO)
