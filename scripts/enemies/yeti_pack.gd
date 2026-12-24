extends RefCounted
## Ullr's yetis hunt together. All the yetis after the same target share one YetiPack:
##   1. They spread out round him, evenly, and the ring turns slowly, so somebody is always behind him.
##   2. They strike by plan: from the front and from behind almost at once (whoever has a shield draws his eyes to the front), or one after the other, each as the
##      one before is done.
## How bold they are depends on their level (YetiMob.nerve): careful ones come one at a time, with long waits. One yeti alone keeps his own ways.
## Angles and distances are on the floor (y not squashed). (No class_name: YetiMob preloads it.)

const ISO := 0.5
const PINCER := 0.55                    ## how often two come at once
const WAIT := Vector2(0.8, 1.7)         ## seconds between two attacks of the pack

var target: Node2D
var strikers: Array = []                ## who has been sent, and isn't done yet
var together := false                   ## two at once
var places := {}                        ## id -> his angle on the ring

var _queue: Array = []
var _wait := 0.9
var _base := 0.0
var _way := 1.0
var _count := 0
var _frame := -1
var _last := 0

static var _packs := {}


static func of(t: Node2D) -> RefCounted:
	var id := t.get_instance_id()
	if not _packs.has(id):
		for k in _packs.keys():
			if not is_instance_id_valid(k):
				_packs.erase(k)
		var p = new()
		p.target = t
		p._way = 1.0 if randf() < 0.5 else -1.0
		_packs[id] = p
	return _packs[id]


## Called by every yeti each physics frame; the first call does the work.
func update(delta: float) -> void:
	var f := Engine.get_physics_frames()
	if f == _frame or not is_instance_valid(target):
		return
	_frame = f
	var all: Array = []
	for n in target.get_tree().get_nodes_in_group("enemies"):
		if n is YetiMob and n.target == target and n.state != YetiMob.S.SPAWN and n.state != YetiMob.S.DEAD:
			all.append(n)
	if f - _last >= 90:                   # a new fight
		strikers = []
		_queue = []
		places = {}
		_wait = 0.9
	_last = f
	_count = all.size()
	if _count < 2:
		strikers = []
		_queue = []
		places = {}
		return
	_spread(delta, all)
	_orders(delta, all)


## Everybody gets the place nearest to where he is now, so nobody has to cross the ring.
func _spread(delta: float, all: Array) -> void:
	all.sort_custom(func(a, b) -> bool: return _angle(a) < _angle(b))
	var mean := Vector2.ZERO
	for i in all.size():
		mean += Vector2.from_angle(_angle(all[i]) - TAU * i / all.size())
	if places.is_empty():
		_base = mean.angle()
	_base = lerp_angle(_base, mean.angle(), 1.0 - exp(-1.6 * delta)) + _way * 0.45 * delta
	places = {}
	for i in all.size():
		places[all[i].get_instance_id()] = _base + TAU * i / all.size()


func place(m: Node, or_else: float) -> float:
	return places.get(m.get_instance_id(), or_else)


## May he go for him now? Alone, whenever he likes.
func may_strike(m: Node) -> bool:
	return _count < 2 or strikers.has(m)


func _orders(delta: float, all: Array) -> void:
	# (new lists every time: something deleted must never be handed to erase() or has(), see WolfPack._send)
	strikers = strikers.filter(func(m) -> bool: return is_instance_valid(m) and all.has(m) and m.at_it())
	_queue = _queue.filter(func(m) -> bool: return is_instance_valid(m) and all.has(m) and m.rested())
	if not _queue.is_empty():
		if strikers.is_empty() or together and strikers.size() == 1 and strikers[0].committed():
			var m = _queue.pop_front()
			strikers.append(m)
			m.sent()
		return
	if not strikers.is_empty():
		_wait = -1.0
		return
	var nerve: float = all.reduce(func(n: float, m) -> float: return maxf(n, m.nerve), 0.6)
	if _wait == -1.0:                     # they are all back: a breath
		_wait = randf_range(WAIT.x, WAIT.y) / nerve
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.0
	var ready := all.filter(func(m) -> bool: return m.rested())
	if ready.is_empty():
		return
	var face := Vector2.RIGHT
	if target is Lofi:
		face = _floor(Vector2.from_angle(Lofi.SECTORS.find((target as Lofi).facing) * PI / 4.0)).normalized()
	var front := func(m) -> float: return Vector2.from_angle(_angle(m)).dot(face) + (0.8 if m.guards() else 0.0)
	ready.sort_custom(func(a, b) -> bool: return front.call(a) > front.call(b))      # before his eyes first, behind his back last
	together = ready.size() > 1 and nerve >= 0.85 and randf() < PINCER * nerve
	if together:
		_queue = [ready[0], ready[-1]]
	else:
		_queue = [ready[-1]]
		if ready.size() > 1 and nerve >= 0.85:
			_queue.append(ready[randi() % (ready.size() - 1)])


func _angle(m: Node2D) -> float:
	return fposmod(_floor(m.global_position - target.global_position).angle(), TAU)


static func _floor(v: Vector2) -> Vector2:
	return Vector2(v.x, v.y / ISO)
