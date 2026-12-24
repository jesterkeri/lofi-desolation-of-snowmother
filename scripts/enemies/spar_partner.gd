class_name SparPartner
extends CharacterBody2D
## The yeti hunter in the training yard fights Lofi for practice: two training plans, one after the other.
##   1 the spear alone: read the blow, roll or flash step away, answer while he recovers.
##   2 once Lofi has beaten that: spear and shield. The shield stops everything from the front. Every blow on it wears his
##      guard down, but only a whole chain of blows breaks it (five strikes, the slam last); then he stands open for a moment.
##      Blows from behind, and while his own thrust is on its way back, get past the shield too. It is practice: nobody dies. A blow that would take Lofi's
##        last health ends the bout, and he gets his health back either way. offer() puts "Spar" on the villager who stands in the yard: a few words first, then
##        he steps aside for this one while the bout lasts. His moves are drawn from art_3d/spar_moves.py in the CLAY folder: art/characters/yeti_spar/ for the
##        first plan, yeti_spar_shield/ for the second. The spear hits where it is drawn: along its line, or as it comes round. In the game since 23 Dec, late.
##        How he moves: he never walks. He runs, or flash steps aside. A blow is three beats: he SNAPS into the coil, FREEZES there for a moment with a glint on
##        the point (that is when to read it), and DARTS across the floor with it.

signal ended(won: bool)

enum S { GREET, STALK, HOP, STRIKE, BLOCK, FLINCH, OPEN, DOWN, BYE }

const ISO := 0.5
const PX := BeastView.PX_PER_M
const ART := "res://art/characters/%s/%s.json"
## tell: seconds he freezes before the strike. pause: between his blows. chain: how often one blow runs straight on into the next.
const PLANS := [
	{"art": "yeti_spar", "hp": 16, "guard": 0, "tell": 0.32, "pause": Vector2(0.45, 0.95), "chain": 0.25, "moves": ["thrust", "sweep", "jabs", "spin"]},
	{"art": "yeti_spar_shield", "hp": 16, "guard": 6, "tell": 0.24, "pause": Vector2(0.35, 0.8), "chain": 0.4, "moves": ["shield_thrust", "shield_bash"]},      # a chain is worth 8: five light blows and the slam's 3
]
## from / to: how far away Lofi may stand. dash: how far he darts with it at most, stop: how near to Lofi that takes him (floor px).
## Seconds, strikes and reach (metres to the point) come from the drawings; the numbers here only stand in for them.
## kind: the spear strikes along a `line`, comes round in a `fan` from his right to his left, or the shield pushes like a `wall`.
## wide: half its width, floor px.
const BLOWS := {
	"thrust": {"from": 150.0, "to": 420.0, "dash": 230.0, "stop": 195.0, "kind": "line", "wide": 24.0, "damage": 9, "seconds": 1.27, "strikes": [[0.40, 0.50]], "reach": [1.40]},
	"sweep": {"from": 0.0, "to": 290.0, "dash": 130.0, "stop": 165.0, "kind": "fan", "wide": 0.0, "damage": 10, "seconds": 1.47, "strikes": [[0.47, 0.60]], "reach": [1.38]},
	"jabs": {"from": 100.0, "to": 330.0, "dash": 150.0, "stop": 180.0, "kind": "line", "wide": 22.0, "damage": 5, "seconds": 1.20, "strikes": [[0.27, 0.33], [0.53, 0.63]], "reach": [1.29, 1.32]},
	"spin": {"from": 330.0, "to": 760.0, "dash": 380.0, "stop": 330.0, "kind": "", "wide": 0.0, "damage": 0, "seconds": 1.0, "strikes": [], "reach": [], "then": "thrust", "at": 0.4},
	"shield_thrust": {"from": 140.0, "to": 420.0, "dash": 230.0, "stop": 190.0, "kind": "line", "wide": 24.0, "damage": 9, "seconds": 1.40, "strikes": [[0.43, 0.53]], "reach": [1.38]},
	"shield_bash": {"from": 0.0, "to": 330.0, "dash": 260.0, "stop": 70.0, "kind": "wall", "wide": 62.0, "damage": 7, "seconds": 1.13, "strikes": [[0.37, 0.47]], "reach": [0.68]},
}
const SNAP := 1.9                              ## into the coil at this pace, as drawn = 1
const RECOVER := 1.7                           ## and back into the guard at this one
const RUN := 550.0                             ## floor px a second: faster than Lofi runs (470), slower than he sprints (611)
## His side step is Lofi's flash step: the same
## speed, time, copies, dust, skid and sound, from Lofi's own tuning. His copies are pale ice, the green is Lofi's blade.
const GHOST := Color(0.6, 1.5, 2.9, 0.6)         ## (above 1 on purpose: his fur is brown, and the copies must still read as ice blue)
const LANDING := 0.13                          ## seconds from the end of the dash until he stands
const GREET_FOR := 1.15                        ## seconds
const SIT_FOR := 1.9
const FLINCH_FOR := 0.42
const OPEN_FOR := 2.6                          ## seconds his broken guard stays down
const GUARD_BACK := 4.0                        ## seconds without a blow and his guard is whole again
const WORDS := "res://data/dialogue/sparring.json"

static var live := true
static var blind := false                      ## tests without the drawings
static var _lost := false                      ## the last bout went to him: he says it shorter this time

var plan := 0
var state := S.GREET
var hp := 16
var guard := 0
var target: Lofi
var home := Vector2.ZERO
var leash := 1500.0                            ## floor px from his place: Lofi has walked away from the bout
var pause := Vector2(0.45, 0.95)               ## seconds between his blows (from the plan)
var view: BeastView                            ## null while he isn't drawn yet (tests)

var _t := 0.0
var _clip := 0.0
var _cool := 1.0
var _calm := 0.0                               ## since the last blow on him
var _move := ""
var _struck := {}                              ## strikes of this move that have landed
var _face := Vector2.LEFT
var _aim := Vector2.LEFT
var _side := 1.0
var _flash := 0.0
var _won := false
var _healthy := 0                              ## Lofi's health before the bout
var _carry := 0.0                              ## floor px this blow carries him
var _tell := 0.0                               ## how long he still freezes before the strike
var _chained := 0                              ## blows since his last pause
var _hop_cool := 0.4
var _hop_dir := Vector2.ZERO                   ## on the floor
var _ghost_t := 0.0


## The villager in the yard gets a "Spar" to press. `said` shows a line on the HUD, `after` hears how the bout went (won or not).
static func offer(who: Villager, said := Callable(), after := Callable()) -> TalkSpot:
	var spot := TalkSpot.new()
	spot.name = "Spar"
	spot.word = "Spar"
	spot.radius = 170.0
	spot.prompt_offset = Vector2(0, -250)
	spot.used.connect(func() -> void: ask(who, said, after))
	who.add_child(spot)
	var watch := Timer.new()                    # his drawings come in while Lofi walks up to him, and go again when he is far away
	watch.wait_time = 1.0
	watch.autostart = true
	watch.timeout.connect(func() -> void:
		var lofi := who.get_tree().get_first_node_in_group("player") as Node2D
		if lofi == null:
			return
		var far := lofi.global_position.distance_to(who.global_position)
		if far < 2700.0:
			LateArt.want("spar")
			if next_plan() == 1:
				LateArt.want("shield")
		for plan_: Dictionary in PLANS:
			if far < 1300.0 and plan_ == PLANS[next_plan()] and drawn(PLANS.find(plan_)):
				BeastView.warm_slowly(plan_["art"], who.get_tree())
			elif far > 2600.0:
				BeastView.forget(plan_["art"]))
	spot.add_child(watch)
	return spot


static func drawn(plan_: int) -> bool:
	var path := ART % [PLANS[plan_]["art"], PLANS[plan_]["art"]]
	return FileAccess.file_exists(path) and ResourceLoader.exists(path.replace(".json", "_0.png"))


static func next_plan() -> int:
	return Progress.sparred % 2 if Progress.sparred >= 2 else mini(Progress.sparred, 1)


## What he has to say: a list of lines, empty when there is nothing.
static func words(about: String) -> Array:
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string(WORDS))
	return (all as Dictionary).get(about, []) if all is Dictionary else []


## Lofi talks to him: a few words, then the bout. In the browser it begins once his drawings are unpacked.
static func ask(who: Villager, said := Callable(), after := Callable()) -> void:
	var tree := who.get_tree()
	var lofi := tree.get_first_node_in_group("player") as Lofi
	if lofi == null or not who.visible or DialogueBox.active or lofi.state == Lofi.State.DEAD:
		return
	if not drawn(next_plan()) and not blind:                # still on their way
		if said.is_valid():
			said.call("He is getting ready")
		return
	BeastView.warm_slowly(PLANS[next_plan()]["art"], tree)
	lofi.face_toward(who.global_position - lofi.global_position)
	var id := who.get_instance_id()                         # (the level may be gone by the time he has finished)
	var about: String = "more" if Progress.sparred >= 2 else ["spear", "shield"][next_plan()] + ("_again" if _lost else "")
	DialogueBox.open(tree, words(about)).finished.connect(func() -> void:
		var waited := 0
		while is_instance_id_valid(id) and not BeastView.at_hand(PLANS[next_plan()]["art"]) and not blind:
			waited += 1
			if waited == 40 and said.is_valid():
				said.call("He is getting ready")
			await tree.process_frame
		if is_instance_id_valid(id):
			begin(instance_from_id(id) as Villager, said, after))


static func begin(who: Villager, said := Callable(), after := Callable()) -> SparPartner:
	var lofi := who.get_tree().get_first_node_in_group("player") as Lofi
	if lofi == null or not who.visible or lofi.state == Lofi.State.DEAD:
		return null
	if not drawn(next_plan()) and not blind:                # his drawings are still on their way
		if said.is_valid():
			said.call("He is getting ready")
		return null
	LateArt.want("shield")                                  # (in the browser: so that it is there when he has won this one)
	var it := SparPartner.new()
	it.name = "SparPartner"
	it.plan = next_plan()
	it.target = lofi
	it.home = who.home                          # (he may still be on his way back from the last bout)
	it.position = who.position
	who.step_aside(true)
	for c in who.get_children():
		if c is TalkSpot:
			(c as TalkSpot).near = false                    # nobody to talk to meanwhile (the phone's Talk button goes)
	it.ended.connect(func(won: bool) -> void:
		who.global_position = it.global_position
		who.step_aside(false)
		_lost = not won
		var about := "lost"
		if won:
			Progress.sparred += 1
			about = "won_more" if Progress.sparred > 2 else ["won_spear", "won_shield"][it.plan]
		if after.is_valid():
			after.call(won)
		var home_ := it.home
		if DialogueBox.active or lofi.state == Lofi.State.DEAD or _floor(lofi.global_position - who.global_position).length() > 900.0:
			who.go_to(home_)                                      # nobody there to talk to
			return
		lofi.face_toward(who.global_position - lofi.global_position)
		var id := who.get_instance_id()
		DialogueBox.open(who.get_tree(), words(about)).finished.connect(func() -> void:
			if is_instance_id_valid(id):
				(instance_from_id(id) as Villager).go_to(home_)))
	who.get_parent().add_child(it)
	return it


func _ready() -> void:
	hp = PLANS[plan]["hp"]
	guard = PLANS[plan]["guard"]
	pause = PLANS[plan]["pause"]
	_healthy = target.hp
	add_to_group("enemies")                    # Lofi's lunges stop at him
	add_to_group("sparring")
	collision_layer = 4
	collision_mask = 1 | 4
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var body := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 26.0
	body.shape = c
	add_child(body)
	if drawn(plan):
		view = BeastView.new()
		view.who = PLANS[plan]["art"]
		add_child(view)
	var hurtbox := Area2D.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = 64
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	var hs := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(86, 156)
	hs.shape = box
	hs.position = Vector2(0, -78)
	hurtbox.add_child(hs)
	add_child(hurtbox)
	_go(S.GREET, _named("greet"), GREET_FOR)


func _physics_process(delta: float) -> void:
	_t += delta
	_cool -= delta
	_calm += delta
	_hop_cool -= delta
	_flash = maxf(_flash - delta / 0.15, 0.0)
	if not is_instance_valid(target) or target.state == Lofi.State.DEAD:
		_finish(false)
		return
	var to := _floor(target.global_position - global_position)
	if state < S.DOWN and _floor(target.global_position - home).length() > leash:
		_finish(false)
		return
	if shielded() and guard < int(PLANS[plan]["guard"]) and _calm > GUARD_BACK and state == S.STALK:
		guard = PLANS[plan]["guard"]
	match state:
		S.GREET:
			_turn(to, delta)
			if _t >= GREET_FOR:
				_cool = pause.x                              # nobody is struck the moment the bow is over
				_go(S.STALK, _named("guard"))
		S.STALK:
			_stalk(to, delta)
		S.HOP:
			_hop(to, delta)
		S.STRIKE:
			_strike(to, delta)
		S.BLOCK, S.FLINCH, S.OPEN:
			velocity = velocity.move_toward(Vector2.ZERO, 1300.0 * delta)
			if _t >= {S.BLOCK: 0.42, S.FLINCH: FLINCH_FOR, S.OPEN: OPEN_FOR}[state]:
				if state == S.OPEN:
					guard = PLANS[plan]["guard"]                   # the shield comes up again, whole
				_go(S.STALK, _named("guard"))
		S.DOWN:
			velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
			if _t >= SIT_FOR:
				_go(S.BYE, _named("greet"))
		S.BYE:
			velocity = Vector2.ZERO
			if _t >= GREET_FOR:
				ended.emit(_won)
				queue_free()
				return
	Ground.step(self)
	if view:
		view.face(_face)
		if state == S.BYE:                                        # the greeting backwards: out of the guard, and a nod
			view.at(_secs(_named("greet"), 1.73) * (1.0 - _t / GREET_FOR))
		elif state == S.STALK or state == S.GREET or state > S.STRIKE:
			view.advance(delta, _floor(velocity).dot(_floor(_face).normalized()))
		var warn := 0.0
		if state == S.STRIKE and BLOWS[_move]["kind"] != "" and _clip < _first():      # frozen in the coil he glows: now read it
			warn = 0.08 + 0.13 * (1.0 + sin(_t * 26.0))
		var tint := Color.WHITE.lerp(Color(1.45, 0.84, 0.8), warn).lerp(Color(2.2, 2.2, 2.2), _flash)
		view.modulate = tint


func shielded() -> bool:
	return int(PLANS[plan]["guard"]) > 0


## Does the shield stop a blow that comes from there?
func covered(from_position: Vector2) -> bool:
	if not shielded() or state in [S.OPEN, S.FLINCH, S.DOWN, S.BYE]:
		return false
	if state == S.STRIKE and BLOWS[_move]["kind"] == "line" and _clip > float(_strikes()[-1][0]):
		return false                                              # the thrust is on its way back: the shield hangs aside
	return _floor(from_position - global_position).normalized().dot(_floor(_face).normalized()) > 0.1


## He keeps his distance and goes round Lofi, then steps in with a blow that fits the distance.
func _stalk(to: Vector2, delta: float) -> void:
	_turn(to, delta)
	var far := to.length()
	if _cool <= 0.0:
		var fits := (PLANS[plan]["moves"] as Array).filter(func(m: String) -> bool: return far >= BLOWS[m]["from"] and far <= BLOWS[m]["to"])
		if not fits.is_empty():
			_begin_blow(fits.pick_random(), to)
			return
	var running := far > (250.0 if view and view.move == _named("run") else 330.0)
	if not running and _hop_cool <= 0.0:
		_begin_hop(to)
		return
	velocity = velocity.move_toward(_screen(to.normalized() * RUN) if running else Vector2.ZERO, 5200.0 * delta)
	_show(_named("run" if running else "guard"))


## A flash step to one side, or away when Lofi is on top of him, that ends where a spear likes to be: about two metres off.
func _begin_hop(to: Vector2) -> void:
	var ahead := to.normalized()
	var far := to.length()
	var m := "hop_back"
	if far < 130.0 or (far < 190.0 and randf() < 0.4):
		_hop_dir = -ahead
	else:
		_side = -_side if randf() < 0.45 else _side
		_hop_dir = (ahead.orthogonal() * _side + ahead * clampf((far - 215.0) / 200.0, -0.8, 0.8)).normalized()
		m = "hop_l" if _side > 0.0 else "hop_r"
	_go(S.HOP, _named(m))
	if m != "hop_back" and view and view.mirrored():            # drawn the other way round, left is right
		_show(_named("hop_r" if m == "hop_l" else "hop_l"), true)
	if view:
		view.at(0.1)                                            # already off the ground
	_ghost_t = 0.0
	collision_mask = 1                                          # through bodies, not through walls, as Lofi does
	Fx.dust(get_parent(), global_position, _screen(-_hop_dir), 9, 2.2, 0.55)
	_skid(0.9, 2.4)
	Sound.at("flash", self)


func _hop(to: Vector2, delta: float) -> void:
	_turn(to, delta)
	var dash := target.tuning.flash_step_duration
	if _t <= dash:
		velocity = _screen(_hop_dir) * target.tuning.flash_step_speed
		_ghost_t -= delta
		if _ghost_t <= 0.0:
			_ghost_t = target.tuning.afterimage_interval
			Fx.streaks(get_parent(), global_position, _screen(_hop_dir), Color(0.92, 0.96, 1.0, 0.6))
			if view:
				view.afterimage(GHOST, target.tuning.afterimage_life)
		if view:
			view.at(lerpf(0.1, 0.24, _t / dash))
		return
	if collision_mask == 1:
		collision_mask = 1 | 4
		velocity *= target.tuning.flash_step_exit_speed_scale
		Fx.dust(get_parent(), global_position, _screen(_hop_dir), 7, 1.8, 0.5)
		_skid(0.85, 2.0)
	velocity = velocity.move_toward(Vector2.ZERO, 5200.0 * delta)
	if view:
		view.at(lerpf(0.26, 0.467, (_t - dash) / LANDING))
	if _t >= dash + LANDING * (0.4 if _cool <= 0.0 else 1.0):    # he can strike straight out of the landing
		_hop_cool = randf_range(0.3, 0.8)
		_go(S.STALK, _named("guard"))


## The dash gouges the snow.
func _skid(deep: float, wide: float) -> void:
	var trail := target._snow()
	if trail:
		trail.stamp(global_position, _screen(_hop_dir), 50.0, deep, wide)


func _begin_blow(m: String, to: Vector2) -> void:
	_move = m
	_clip = 0.0
	_struck = {}
	_aim = to.normalized()
	_tell = float(PLANS[plan]["tell"])
	_chained += 1
	_measure(to)
	_go(S.STRIKE, m)
	Sound.at("yeti_breath", self, 1.0, 1.0, 0.07)


func _measure(to: Vector2) -> void:
	_carry = clampf(to.length() - float(BLOWS[_move]["stop"]), 0.0, float(BLOWS[_move]["dash"]))


func _strike(to: Vector2, delta: float) -> void:
	var was := _clip
	var b: Dictionary = BLOWS[_move]
	var first := _first()
	if b.has("then"):                                          # the twirl brings him in, and runs straight on into the lunge
		_clip += delta * 1.2
		_turn(to, delta)
		_aim = to.normalized()
		if _clip >= first:
			_move = b["then"]
			b = BLOWS[_move]
			_clip = float(b["strikes"][0][0]) - 0.034
			was = _clip
			first = _first()
			_tell = 0.12
			_measure(to)
			_show(_move, true)
			_glint()
	else:
		var coil := first - 0.034                              # the last drawing before the strike
		if _clip < coil:
			_clip = minf(_clip + delta * SNAP, coil)
			if _clip >= coil:
				_glint()
		elif _tell > 0.0:
			_tell -= delta
			if _tell <= 0.0:
				Sound.at("yeti_swing", self, 1.0, 1.15)
				Fx.dust(get_parent(), global_position, _screen(-_aim), 4, 1.1, 0.35)
				if _carry > 90.0:
					Fx.streaks(get_parent(), global_position, _screen(_aim), Color(0.92, 0.96, 1.0, 0.55))
		else:
			_clip += delta * (RECOVER if _clip > float(_strikes()[-1][1]) + 0.17 else 1.0)
		if _tell > 0.07 and to != Vector2.ZERO:                # until just before it he follows Lofi; after that a step aside is enough
			_turn(to, delta)
			_aim = to.normalized()
			_measure(to)
	velocity = _screen(_aim) * (_share(_clip) - _share(was)) * _carry / delta
	var s := _strikes()
	for i in s.size():
		if not _struck.has(i) and _clip >= float(s[i][0]) and was <= float(s[i][1]) + 0.05 and _lands(i, to, was):
			_struck[i] = true
			_hit()
			if state != S.STRIKE:
				return
	if view:
		view.at(_clip)
	if _clip >= _secs(_move, b["seconds"]):
		var on := _chained < 3 and randf() < float(PLANS[plan]["chain"])
		_cool = 0.0 if on else randf_range(pause.x, pause.y)
		if not on:
			_chained = 0
		_hop_cool = randf_range(0.1, 0.35)
		_go(S.STALK, _named("guard"))


## The point catches the light: he is about to strike.
func _glint() -> void:
	Fx.glint(get_parent(), global_position + _screen(_aim) * 105.0 + Vector2(0, -92), 0.75, Color(0.9, 0.97, 1.0))


## Is Lofi where the weapon is right now? Measured on the floor.
func _lands(i: int, to: Vector2, was: float) -> bool:
	if target.invincible:
		return false
	var b: Dictionary = BLOWS[_move]
	var reach := float((view.about(_move) if view else b).get("reach", b["reach"])[i]) * PX + 20.0
	if b["kind"] == "fan":
		if to.length() > reach:
			return false
		var s: Array = _strikes()[i]
		var other := -1.0 if view and view.mirrored() else 1.0       # drawn mirrored, it comes from the other side
		var where := func(t: float) -> float: return lerpf(105.0, -95.0, clampf(inverse_lerp(float(s[0]), float(s[1]), t), 0.0, 1.0)) * other
		var a: float = where.call(was)
		var z: float = where.call(_clip)
		var his := rad_to_deg(_aim.angle_to(to))
		return to.length() < 45.0 or (his > minf(a, z) - 14.0 and his < maxf(a, z) + 14.0)
	var along := to.dot(_aim)
	return along > -15.0 and along < reach and absf(to.cross(_aim)) < float(b["wide"]) + 22.0


func _hit() -> void:
	var damage := int(BLOWS[_move]["damage"])
	if damage >= target.hp:                                      # practice: he stops short of it
		_finish(false)
		return
	target.take_hit(damage, global_position, _screen(_aim))
	Sound.at("yeti_hit", self)


## Lofi's blows (through the Hurtbox on layer 64).
func take_hit(damage: int, from_position: Vector2, direction: Vector2) -> void:
	if state == S.DOWN or state == S.BYE or state == S.GREET or (state == S.HOP and collision_mask == 1):      # (mid flash step nothing touches him, as with Lofi)
		return
	_calm = 0.0
	var push := _floor(direction if direction != Vector2.ZERO else global_position - from_position).normalized()
	if covered(from_position):
		guard -= damage
		Sound.at("dummy", self, 1.1, 0.8)
		velocity = _screen(push) * 150.0
		_hop_cool = maxf(_hop_cool, 1.8)                          # behind his shield he stands his ground: a whole chain can reach him, slam and all
		if guard > 0:
			if state != S.STRIKE:
				_go(S.BLOCK, "shield_block")
			return
		guard = 0
		velocity = _screen(push) * 420.0
		Sound.at("break_wood", self, 0.8, 0.9)
		Sound.at("yeti_hurt", self)
		_go(S.OPEN, "shield_break")
		return
	hp -= damage
	_flash = 1.0
	if hp <= 0:
		velocity = _screen(push) * 380.0
		_finish(true)
		return
	Sound.at("yeti_hurt", self, 0.8, 1.0, 0.07)
	if state == S.OPEN or (state == S.STRIKE and (_move == "spin" or _tell < 0.1 and _clip <= float(_strikes()[-1][1]))):
		return                                                    # already helpless, or in the middle of the blow
	velocity = _screen(push) * (260.0 + 170.0 * (damage - 1))
	_cool = clampf(_cool, 0.2, 0.6)
	_go(S.FLINCH, _named("flinch"), FLINCH_FOR)


func _finish(won: bool) -> void:
	if state == S.DOWN or state == S.BYE:
		return
	_won = won
	remove_from_group("enemies")
	if is_instance_valid(target) and target.state != Lofi.State.DEAD and target.hp < _healthy:
		target.heal(_healthy - target.hp)
	_go(S.DOWN if won else S.BYE, _named("sit_down" if won else "greet"), SIT_FOR if won else GREET_FOR)


func _go(s: S, move := "", seconds := 0.0) -> void:
	state = s
	_t = 0.0
	collision_mask = 1 | 4
	if s != S.STRIKE:
		_clip = 0.0
	if move != "":
		_show(move, true, seconds)


func _show(move: String, again := false, seconds := 0.0) -> void:
	if view:
		view.play(move, seconds, again)


## With the shield up, the same standing and stepping has its own drawings.
func _named(move: String) -> String:
	return "shield_" + move if shielded() else move


func _secs(move: String, brief: float) -> float:
	return float(view.about(move)["seconds"]) if view else brief


func _strikes() -> Array:
	return view.about(_move).get("strikes", BLOWS[_move]["strikes"]) if view else BLOWS[_move]["strikes"]


## When the first strike of this move begins. The twirl has none of its own: it ends where the lunge begins.
func _first() -> float:
	var s := _strikes() if _move != "" else []
	return float(s[0][0]) if not s.is_empty() else (_secs(_move, 1.0) if _move != "" else 1.0)


## The share of a blow's way he has gone (0..1): nearly all of it in the few drawings of the strike.
func _share(t: float) -> float:
	var first := _first()
	if BLOWS[_move].has("then"):
		return smoothstep(0.15, first, t)
	return smoothstep(first - 0.034, first + 0.12, t)


func _turn(to_floor: Vector2, delta: float) -> void:
	if to_floor.length() > 1.0:
		_face = _screen(Vector2.from_angle(rotate_toward(_floor(_face).angle(), to_floor.angle(), 13.0 * delta))).normalized()


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / ISO)


static func _screen(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y * ISO)
