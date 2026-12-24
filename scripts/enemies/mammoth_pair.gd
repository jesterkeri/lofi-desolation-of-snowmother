extends RefCounted
## Two mammoths against one Lofi. They are far too big to
## strike together: nobody could get away. So one of them fights and the other draws back to the far side of the ground, and watches.
## After a few moves they change over, at once when Lofi goes for the one that watches, or when the one that fights has fallen.
## They keep apart, too: what is in the way of a charge stops it, and that can be the other one. (No class_name: Survival preloads it.)

const APART := 900.0                           ## floor px between their middles: as close as they get
const MOVES := 2                               ## so many blows, then it is the other one's turn
const NEARER := 260.0                          ## floor px Lofi must be closer to the one that watches before it takes over

var all: Array = []
var whose: Mammoth                             ## the one that fights
var _moves := 0
var _posts := {}                               ## id -> [where it draws back to, when that was worked out]


func join(who: Mammoth) -> void:
	all.append(who)
	who.pair = self


func others(than: Mammoth) -> Array:
	return all.filter(func(o: Variant) -> bool: return is_instance_valid(o) and o != than and o.state != Mammoth.S.DEAD)


## May it strike now?
func may(who: Mammoth) -> bool:
	if others(who).is_empty():
		return true
	if not is_instance_valid(whose) or whose.state == Mammoth.S.DEAD:
		_give(who)
	if whose == who:
		return true
	if whose.state in [Mammoth.S.TUSK, Mammoth.S.BRACE, Mammoth.S.CHARGE, Mammoth.S.TOSS, Mammoth.S.STOMP, Mammoth.S.SKID]:
		return false                                 # one blow at a time
	if _moves >= MOVES or who._to().length() + NEARER < whose._to().length():
		_give(who)
		return true
	return false


func _give(who: Mammoth) -> void:
	whose = who
	_moves = 0


func struck() -> void:
	_moves += 1


## How far it is to the other one that way (floor px from middle to flank), INF when it isn't there.
func ahead(who: Mammoth, dir: Vector2) -> float:
	var far := INF
	for o: Mammoth in others(who):
		var to := Mammoth._floor(o.global_position - who.global_position)
		if to.dot(dir) > 0.0 and absf(to.cross(dir)) < Mammoth.LONG:
			far = minf(far, to.dot(dir) - Mammoth.LONG)
	return far


## Would this step bring it too close to the other one?
func too_close(who: Mammoth, next: Vector2) -> bool:
	for o: Mammoth in others(who):
		var then := Mammoth._floor(o.global_position - next).length()
		if then < APART and then < Mammoth._floor(o.global_position - who.global_position).length():
			return true
	return false


## Where it draws back to: a corner of the ground that is far from the other one and from Lofi, and not behind the other one's back.
func post(who: Mammoth) -> Vector2:
	var now := Engine.get_physics_frames()
	var known: Array = _posts.get(who.get_instance_id(), [])
	if not known.is_empty() and now - int(known[1]) < 90:
		return known[0]
	var best := who.global_position
	var most := -INF
	for p in who.ring:
		var way := Mammoth._floor(p - who.global_position)
		var good := 0.6 * minf(Mammoth._floor(p - who.target.global_position).length(), 1100.0) - 0.35 * way.length()
		for o: Mammoth in others(who):
			good += minf(Mammoth._floor(p - o.global_position).length(), 1300.0)
			if way.length() > 1.0 and ahead(who, way.normalized()) < way.length():
				good -= 700.0
		if good > most:
			most = good
			best = p
	_posts[who.get_instance_id()] = [best, now]
	return best
