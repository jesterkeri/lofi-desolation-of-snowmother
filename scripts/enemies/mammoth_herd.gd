extends "res://scripts/enemies/mammoth_pair.gd"
## Mammoths out in the open land (the hunt, from wave 15 on). Each finds its way round the rocks to Lofi: it turns round and goes back where there is no
## way through. When there are several, one strikes while the others come up from other sides, and after every blow it is the next one's turn: hard, but
## there is always only one blow to get away from. Its ground is the wide part of the net of ways (Ways.fields), so it never stands in the rocks. (No
## class_name: Hunt preloads it.)

const EVERY := 24                              ## steps between two looks for the way (0.4 s)
const ROUND_HIM := 1050.0                      ## floor px from Lofi where the ones wait whose turn it isn't
const PASSES := 540.0                          ## floor px between two middles: so near may the one come by whose turn it is ...
const KEEPS := 760.0                           ## ... and the others
const GIVES_UP := 4.0                          ## seconds: who can't get at him for so long lets the next one try

var _ways := {}                                ## id -> {"at": step, "to": where it wants to go, "next": the next stretch, "left": how far it is}


func join(who: Mammoth) -> void:
	super.join(who)
	who.land = self


func leave(who: Mammoth) -> void:
	all.erase(who)


## One blow, then it is the next one's turn.
func may(who: Mammoth) -> bool:
	if others(who).is_empty():
		return true
	if not is_instance_valid(whose) or whose.state == Mammoth.S.DEAD:
		_give(who)
	if whose == who:
		return true
	if whose.state in [Mammoth.S.TUSK, Mammoth.S.BRACE, Mammoth.S.CHARGE, Mammoth.S.TOSS, Mammoth.S.STOMP, Mammoth.S.SKID]:
		return false
	if (_moves >= 1 or whose.state == Mammoth.S.STALK and whose._t > GIVES_UP or who._to().length() + NEARER < whose._to().length()) and who._to().length() < 1500.0:
		_give(who)
		who._t = 0.0
		return true
	return false


func too_close(who: Mammoth, next: Vector2) -> bool:
	for o: Mammoth in others(who):
		var then := Mammoth._floor(o.global_position - next).length()
		if then < (PASSES if who == whose else KEEPS) and then < Mammoth._floor(o.global_position - who.global_position).length():
			return true
	return false


## Where a step may take it: never off its ground, along the edge of it if need be.
func held(at: Vector2, from: Vector2) -> Vector2:
	for p: Vector2 in [at, Vector2(at.x, from.y), Vector2(from.x, at.y)]:
		if Ways.field_at(p) > 0:
			return p
	if Ways.field_at(from) > 0:
		return from
	var back := Ways.room_near(from)
	return from.move_toward(back, 6.0) if back.is_finite() else at


## The next stretch of its way there, from where it stands (floor px): straight on where it has the room, else round the rocks. Zero = it is as near as it can get.
func next(who: Mammoth, there: Vector2) -> Vector2:
	return Mammoth._floor(_way(who, there)["next"] - who.global_position)


## How long that way still is (floor px).
func left(who: Mammoth, there: Vector2) -> float:
	return _way(who, there)["left"]


func _way(who: Mammoth, there: Vector2) -> Dictionary:
	var now := Engine.get_physics_frames()
	var known: Dictionary = _ways.get(who.get_instance_id(), {})
	if not known.is_empty() and now - int(known["at"]) < EVERY and (known["to"] as Vector2).distance_to(there) < 160.0:
		return known
	var from := who.global_position
	var goal := Ways.room_near(there, Ways.field_at(from))
	var way := {"at": now + who.get_instance_id() % 5, "to": there, "next": from, "left": 0.0}       # (not all of them in the same step)
	if goal.is_finite():
		if Ways.big_line(from, goal):
			way["next"] = goal
			way["left"] = Mammoth._floor(goal - from).length()
		else:
			var spots := Ways.big_way(from, goal)
			if spots.is_empty():
				way["left"] = 99999.0                              # there is no way (Hunt brings it nearer by then)
			for i in range(1, spots.size()):
				way["left"] += Mammoth._floor(spots[i] - spots[i - 1]).length()
			for i in range(mini(spots.size() - 1, 14), 0, -1):      # as far along it as it can go in one line
				if i == 1 or Ways.big_line(from, spots[i]):
					way["next"] = spots[i]
					break
	_ways[who.get_instance_id()] = way
	return way


## Not its turn: it comes up from another side than the others, and waits there.
func post(who: Mammoth) -> Vector2:
	var now := Engine.get_physics_frames()
	var known: Array = _posts.get(who.get_instance_id(), [])
	if not known.is_empty() and now - int(known[1]) < 90:
		return known[0]
	var him := who.target.global_position
	var field := Ways.field_at(who.global_position)
	var best := who.global_position
	var most := -INF
	for k in 12:
		var p := him + Mammoth._screen(Vector2.from_angle(TAU * k / 12.0) * ROUND_HIM)
		if Ways.field_at(p) != field or not Ways.wide_at(p):
			continue
		var good := -0.3 * Mammoth._floor(p - who.global_position).length()
		for o: Mammoth in others(who):
			good += minf(Mammoth._floor(p - o.global_position).length(), 1500.0)
		if good > most:
			most = good
			best = p
	_posts[who.get_instance_id()] = [best, now]
	return best
