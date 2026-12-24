class_name Ways
extends RefCounted
## The way to Lofi for whoever hunts him in the open land: round a rock spire, not against it. The floor is known as a net of spots 80 px
## apart (data/levels/ways.json, made by tools/art/make_ways.py from the level's finished walls), so nothing has to be felt out while
## playing. Survival's yard has its own (Survival._show_the_way).
##   Ways.show(enemies, lofi) sets each one's `detour`: where to run first, or Vector2.INF when it can run straight at him

const FILE := "res://data/levels/ways.json"
const FAR := 64                                     ## steps from Lofi that are looked at, at most

static var _step := 80.0
static var _from := Vector2.ZERO
static var _w := 0
static var _h := 0
static var _free := PackedByteArray()
static var _links := {}                             ## spot -> the ones it leads to through a pass that is too narrow for the net (the forest's mouth)
static var _goal := -1
static var _far := PackedInt32Array()               ## for every spot: steps to the goal, 99999 = not looked at yet
static var _todo := PackedInt32Array()              ## the search goes on from here when somebody stands further away
static var _k := 0


static func _read() -> bool:
	if _w == 0 and FileAccess.file_exists(FILE):
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		_step = float(d["step"])
		_from = Vector2(d["x"], d["y"])
		_free = Marshalls.base64_to_raw(d["free"])
		_h = int(d["h"])
		_w = int(d["w"])
		for l: Array in d.get("links", []):
			for k in 2:
				if not _links.has(int(l[k])):
					_links[int(l[k])] = []
				_links[int(l[k])].append(int(l[1 - k]))
	return _w > 0


static func _is_free(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= _w or y >= _h:
		return false
	var i := y * _w + x
	return (_free[i >> 3] >> (7 - (i & 7))) & 1 == 1


static func _at(i: int) -> Vector2:
	return _from + Vector2(i % _w, floori(float(i) / _w)) * _step


## The free spot nearest to this place, -1 = none within three steps.
static func _spot(p: Vector2) -> int:
	var c := Vector2i(((p - _from) / _step).round())
	var best := -1
	var near := INF
	for y in range(c.y - 3, c.y + 4):
		for x in range(c.x - 3, c.x + 4):
			if _is_free(x, y):
				var d := _at(y * _w + x).distance_squared_to(p)
				if d < near:
					near = d
					best = y * _w + x
	return best


## The free spot nearest to somebody who stands here that he can walk to in a straight line: a thin rock may lie between him and the nearest of all.
static func _spot_by(space: PhysicsDirectSpaceState2D, p: Vector2) -> int:
	var i := _spot(p)
	if i < 0 or Ground.clear_way(space, p, _at(i), 16.0, 4.0):
		return i
	var c := Vector2i(((p - _from) / _step).round())
	var near := []
	for y in range(c.y - 3, c.y + 4):
		for x in range(c.x - 3, c.x + 4):
			if _is_free(x, y):
				near.append([_at(y * _w + x).distance_squared_to(p), y * _w + x])
	near.sort()
	for n: Array in near.slice(1, 12):
		if Ground.clear_way(space, p, _at(n[1]), 16.0, 4.0):
			return n[1]
	return i


## The free spot nearest to this place; Vector2.INF = there is none close by.
static func free_near(p: Vector2) -> Vector2:
	var i := _spot(p) if _read() else -1
	return _at(i) if i >= 0 else Vector2.INF


## How many steps of 80 px it is from here to there round everything solid, -1 = no way (or too far).
static func steps(from: Vector2, to: Vector2) -> int:
	if not _read():
		return -1
	var a := _spot(from)
	var b := _spot(to)
	if a < 0 or b < 0:
		return -1
	_look_from(b, a)
	return _far[a] if _far[a] < 99999 else -1


## The spots round a place that can be reached from it without leaving that circle, and have free ground on all sides (Shuffle).
static func open_round(at: Vector2, far: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var from := _spot(at) if _read() else -1
	if from < 0:
		return out
	var seen := {from: true}
	var todo := [from]
	while not todo.is_empty():
		var i: int = todo.pop_back()
		var x := i % _w
		var y := floori(float(i) / _w)
		var room := true
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var free := _is_free(x + dx, y + dy)
				room = room and free
				if free and (dx == 0 or dy == 0) and not seen.has(i + dy * _w + dx) and _at(i + dy * _w + dx).distance_to(at) < far:
					seen[i + dy * _w + dx] = true
					todo.append(i + dy * _w + dx)
		if room:
			out.append(_at(i))
	return out


## Every spot from which it is that many steps of 80 px to here, round everything solid (the nearest first).
static func round_about(here: Vector2, least: int, at_most: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var goal := _spot(here) if _read() else -1
	if goal < 0:
		return out
	_look_from(goal, -1, at_most)
	for i in _todo:
		if _far[i] >= least and _far[i] <= at_most:
			out.append(_at(i))
	return out


## Free ground on all sides of this spot of the net?
static func roomy(p: Vector2) -> bool:
	var c := Vector2i(((p - _from) / _step).round())
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if not _is_free(c.x + dx, c.y + dy):
				return false
	return true


## Looks outward from Lofi's spot, only until it has reached this one (until = -1: until it has looked at everything within so many steps).
static func _look_from(goal: int, until: int, so_far := 0) -> void:
	if goal != _goal or _far.size() != _w * _h:
		_goal = goal
		_far.resize(_w * _h)
		_far.fill(99999)
		_far[goal] = 0
		_todo = PackedInt32Array([goal])
		_k = 0
	while _k < _todo.size() and (_far[until] == 99999 if until >= 0 else _far[_todo[_k]] < so_far):
		var i := _todo[_k]
		var n := _far[i] + 1
		if n > FAR:
			return
		_k += 1
		var x := i % _w
		@warning_ignore("integer_division")
		var y := i / _w
		if _far[mini(i + 1, _far.size() - 1)] == 99999 and _is_free(x + 1, y):
			_far[i + 1] = n
			_todo.append(i + 1)
		if _far[maxi(i - 1, 0)] == 99999 and _is_free(x - 1, y):
			_far[i - 1] = n
			_todo.append(i - 1)
		if _is_free(x, y + 1) and _far[i + _w] == 99999:
			_far[i + _w] = n
			_todo.append(i + _w)
		if _is_free(x, y - 1) and _far[i - _w] == 99999:
			_far[i - _w] = n
			_todo.append(i - _w)
		if _links.has(i):
			for j: int in _links[i]:
				if _far[j] == 99999:
					_far[j] = n
					_todo.append(j)


static func show(enemies: Array, lofi: Node2D) -> void:
	if not _read():
		return
	var space := lofi.get_world_2d().direct_space_state
	var goal := _spot_by(space, lofi.global_position)
	for e: Node2D in enemies:
		if not is_instance_valid(e):
			continue
		if Ground.clear_way(space, e.global_position, lofi.global_position):
			e.set("detour", Vector2.INF)
			continue
		var at := _spot_by(space, e.global_position)
		if goal < 0 or at < 0:
			e.set("detour", Vector2.INF)
			continue
		_look_from(goal, at)
		if _far[at] == 99999:
			e.set("detour", Vector2.INF)
			continue
		for k in 7:                                 # a few steps on, as far as it can run there in one line
			var next := at
			for d in [1, -1, _w, -_w]:
				if at + d >= 0 and at + d < _far.size() and _far[at + d] < _far[next]:
					next = at + d
			var through := false                    # through the pass: first to where it begins, then straight on
			for j: int in _links.get(at, []):
				if _far[j] < _far[next]:
					next = j
					through = true
			if next == at or ((k > 0 or through) and not Ground.clear_way(space, e.global_position, _at(next), 24.0, 4.0)):
				break
			at = next
		e.set("detour", _at(at))
