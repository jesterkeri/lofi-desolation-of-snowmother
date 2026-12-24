class_name WolfPack
extends RefCounted
## Wolves hunt together. All the wolves after the same target share one WolfPack:
##   1. They come in as a file, nose to tail behind a leader, and run round him, never through him.
##   2. The file strings out until it closes the ring round him. If he breaks out, they close up and run after him.
##   4. The fewer are left, the bolder they get: shorter waits, and sometimes a quicker leap.
##   3. They strike in tandem, starting behind his back: either one after another (each leaps as the one before lands)
##      or two at once from opposite sides. Every wolf still crouches first, so each bite can be read and dodged.
## How bold they are at all depends on their level (Growth.nerve): at the start of the game one goes at a time and the waits are long.
## A lone wolf keeps its own simple behaviour (dire_wolf.gd). Angles and distances are on the floor (y not squashed).

const ISO := 0.5

var radius := 335.0                     ## floor px from him
var pace := 195.0                       ## floor px/s round the ring
var file_gap := 0.95                    ## radians between two wolves while they run in a file
var string_out := 2.0                   ## seconds from a file to a closed ring
var strike_every := Vector2(1.3, 2.4)   ## seconds between two attacks of the pack
var pincer_chance := 0.4

var target: Node2D
var way := 1.0                          ## which way round they run
var ring: Array[DireWolf] = []          ## leader first, then each wolf behind the one before
var strikers: Array[DireWolf] = []      ## who goes for him, in order; the first ones may already be leaping
var pincer := false

var _centre := Vector2.ZERO
var _lead := 0.0                        ## the leader's place on the ring
var _gap := 0.95
var _open := 0.0                        ## 0 = a file, 1 = the closed ring
var _wait := 1.6
var _order_t := 0.0
var _stuck := 0.0
var _shy := 0.0                         ## they give ground for a moment when one of them falls
var _count := 0
var _full := 0                          ## how many there were at most in this fight
var _nerve := 1.0                       ## their own (DireWolf.nerve): the boldest one's
var _last := 0                          ## the physics frame of the last update: a long gap = a new fight
var _frame := -1

static var _packs := {}


static func of(t: Node2D) -> WolfPack:
	var id := t.get_instance_id()
	if not _packs.has(id):
		for k in _packs.keys():
			if not is_instance_id_valid(k):
				_packs.erase(k)
		var p := WolfPack.new()
		p.target = t
		p._centre = _floor(t.global_position)
		p.way = 1.0 if randf() < 0.5 else -1.0
		_packs[id] = p
	return _packs[id]


## How desperate they are: 0 while the pack is whole, 0.5 with half of it left, 0.75 for the last of four.
func fury() -> float:
	return 1.0 - float(_count) / _full if _full > 0 else 0.0


## Sometimes the next leap comes quicker, the more often the fewer are left. 1 = the usual crouch, never under two thirds of it.
func haste() -> float:
	return randf_range(0.66, 0.8) if randf() < fury() * 0.8 else 1.0


## Called by every wolf each physics frame; the first call does the work.
func update(delta: float) -> void:
	var f := Engine.get_physics_frames()
	if f == _frame or not is_instance_valid(target):
		return
	_frame = f
	var all: Array[DireWolf] = []
	for n in target.get_tree().get_nodes_in_group("enemies"):
		var w := n as DireWolf
		if w and w.target == target and w.state != DireWolf.S.SPAWN and w.state != DireWolf.S.DEAD:
			all.append(w)
	if all.size() < _count:
		_shy = 0.7
	_count = all.size()
	_nerve = all.reduce(func(n: float, w: DireWolf) -> float: return maxf(n, w.nerve), 0.8)
	if f - _last >= 90:                   # a new fight: whoever was in the last one is forgotten
		_full = 0
		strikers.clear()
		_queue.clear()
		ring.clear()
	_full = maxi(_full, _count)
	_last = f
	_shy = maxf(_shy - delta, 0.0)
	var here := _floor(target.global_position)
	var ran := here.distance_to(_centre)
	_centre = _centre.lerp(here, 1.0 - exp(-4.0 * delta))
	if ran > 230.0:                       # he broke out: close up and run after him
		_open = move_toward(_open, 0.0, delta * 1.2)
	_strike(delta, all)
	_form_up(delta, all)


## The leader keeps its lead; the others line up behind it by where they are now, so nobody has to cross the ring.
func _form_up(delta: float, all: Array[DireWolf]) -> void:
	var free: Array[DireWolf] = []
	for w in all:
		if w.state == DireWolf.S.CHASE and not strikers.has(w):
			free.append(w)
	if free.is_empty():
		ring.clear()
		return
	var lead: DireWolf = ring[0] if not ring.is_empty() and is_instance_valid(ring[0]) and free.has(ring[0]) else null
	if lead == null:
		lead = free[0]
		for w in ring:
			if is_instance_valid(w) and free.has(w):
				lead = w
				break
		_lead = _angle(lead)
	var at := _angle(lead)
	free.sort_custom(func(a: DireWolf, b: DireWolf) -> bool: return _behind(at, a) < _behind(at, b))
	free.erase(lead)
	free.push_front(lead)
	ring = free
	var near := absf(_offset(lead).length() - radius) < radius * 0.5
	if near:
		_open = move_toward(_open, 1.0, delta / string_out * maxf(_nerve, 1.0))
	_gap = move_toward(_gap, lerpf(file_gap, maxf(TAU / ring.size(), 0.45), smoothstep(0.0, 1.0, _open)), 1.5 * delta)
	_lead += way * pace * lerpf(1.55, 1.0, _open) / radius * delta      # the leader pulls ahead while the file strings out
	_lead = at + clampf(angle_difference(at, _lead), -0.35, 0.35)
	# something solid in the way of the file: the whole pack turns round
	var blocked := false
	for w in ring:
		if w.velocity.length() > 60.0 and w.get_real_velocity().length() < w.velocity.length() * 0.25:
			blocked = true
	_stuck = _stuck + delta if blocked else 0.0
	if _stuck > 0.35:
		_stuck = 0.0
		way = -way
		ring.reverse()
		_lead = _angle(ring[0])


## Where this wolf should be going (floor px/s): round him to its place behind the wolf in front.
func steer(w: DireWolf) -> Vector2:
	var i := ring.find(w)
	if i < 0:
		return Vector2.ZERO
	var off := _offset(w)
	var r := maxf(off.length(), 1.0)
	var out := off / r
	var along := Vector2(-out.y, out.x)
	var want := radius + 70.0 * _shy
	var err := angle_difference(off.angle(), _lead - way * _gap * i)
	# too far ahead: slow to a prowl and let the file come by, never turn back against it
	var round_ := way * (pace + clampf(way * err * radius * 1.9, -pace * 0.8, w.run_speed))
	if r > radius * 1.7:                  # still far off: come in first, drifting toward the file
		round_ = clampf(round_, -w.run_speed * 0.45, w.run_speed * 0.45)
	return (out * clampf((want - r) * 3.0, -w.run_speed, w.run_speed) + along * round_).limit_length(w.run_speed)


## On its place and walking it (the drawn wolf stalks with its head turned to him), or running to catch up?
func pacing(w: DireWolf) -> bool:
	return absf(_offset(w).length() - radius) < 95.0


func may_strike(w: DireWolf) -> bool:
	return strikers.has(w)


# --- the attack ----------------------------------------------------------------------------------------------

func _strike(delta: float, all: Array[DireWolf]) -> void:
	_order_t += delta
	if not _queue.is_empty() or not strikers.is_empty():
		_send(all)
		return
	if all.size() < 2:
		return
	var closed := _widest(all) < deg_to_rad(125.0 if all.size() >= 4 else 200.0) or _order_t > 6.0 / maxf(_nerve, 1.0)
	if not closed:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	var ready: Array[DireWolf] = []
	for w in ring:
		if is_instance_valid(w) and all.has(w) and w.rested() and pacing(w):
			ready.append(w)
	if ready.is_empty():
		return
	var face := Vector2.ZERO
	if target is Lofi:
		face = _floor(Vector2.from_angle(Lofi.SECTORS.find((target as Lofi).facing) * PI / 4.0)).normalized()
	var first: DireWolf = ready[0]
	var best := -INF
	for w in ready:                       # the one he has his back to goes first
		var s := -_offset(w).normalized().dot(face) + randf() * 0.5
		if s > best:
			best = s
			first = w
	_queue = [first]
	pincer = false
	if ready.size() > 1 and _nerve >= 0.85:
		var a := _angle(first)
		var across: DireWolf = null
		for w in ready:
			if w != first and absf(angle_difference(a, _angle(w))) > 1.75 and (across == null or absf(angle_difference(a, _angle(w))) > absf(angle_difference(a, _angle(across)))):
				across = w
		if across and randf() < pincer_chance * _nerve:
			pincer = true
			_queue.append(across)
		else:                             # down the file: the wolf behind it, and one more in a big pack
			var i := ring.find(first)
			for k in range(1, (3 if ring.size() >= 4 else 2) + (1 if _nerve >= 1.3 else 0)):
				var w := ring[(i + k) % ring.size()]
				if ready.has(w) and not _queue.has(w):
					_queue.append(w)
	_order_t = 0.0
	_send(all)


var _queue: Array[DireWolf] = []        ## still to be sent


func _send(all: Array[DireWolf]) -> void:
	# Done are those that have landed, been knocked back, or died. A dead one may be gone altogether by now: the last wolf of a wave falls in the middle of
	# its leap, nobody asks the pack for a while, then the next wave comes. So the ones still at it make a new list.
	var busy: Array[DireWolf] = []
	for w in strikers:
		if is_instance_valid(w) and all.has(w) and not w.state in [DireWolf.S.RECOVER, DireWolf.S.STAGGER, DireWolf.S.HELD] and w.strike_age() <= 3.0:
			busy.append(w)
	strikers = busy
	while not _queue.is_empty() and (not is_instance_valid(_queue[0]) or not all.has(_queue[0]) or _queue[0].state != DireWolf.S.CHASE):
		_queue.pop_front()
	if not _queue.is_empty():
		var go := strikers.is_empty()
		if pincer and strikers.size() == 1:                               # the other side, a breath later
			go = strikers[0].state == DireWolf.S.WINDUP and strikers[0].state_time() > 0.12
		if go:
			var w: DireWolf = _queue.pop_front()
			strikers.append(w)
			w.sent()
	if _queue.is_empty() and strikers.is_empty():
		_wait = randf_range(strike_every.x, strike_every.y) * lerpf(1.0, 0.35, fury()) / _nerve
		_open = minf(_open, 0.6)          # the ring has a gap now; it closes again


# --- floor maths ---------------------------------------------------------------------------------------------

func _offset(w: DireWolf) -> Vector2:
	return _floor(w.global_position) - _centre


func _angle(w: DireWolf) -> float:
	return _offset(w).angle()


## The widest gap between two wolves next to each other on the ring.
func _widest(all: Array[DireWolf]) -> float:
	var at: Array[float] = []
	for w in all:
		at.append(fposmod(_angle(w), TAU))
	at.sort()
	var most := 0.0
	for i in at.size():
		most = maxf(most, fposmod(at[(i + 1) % at.size()] - at[i], TAU) if at.size() > 1 else TAU)
	return most


## How far behind `at` a wolf is, going back against the way they run (0 to TAU).
func _behind(at: float, w: DireWolf) -> float:
	return fposmod((at - _angle(w)) * way, TAU)


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / ISO)
