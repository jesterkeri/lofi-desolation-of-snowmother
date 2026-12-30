class_name Ways
extends RefCounted
## The way to Lofi for whoever hunts him in the open land: round a rock spire, not against it. The floor is known as a net of spots 80 px
## apart (data/levels/ways.json, made by tools/art/make_ways.py from the level's finished walls), so nothing has to be felt out while
## playing. Survival's canyon has its own (Survival._show_the_way).
##   Ways.show(enemies, lofi) sets each one's `detour`: where to run first, or Vector2.INF when it can run straight at him

const FILE := "res://data/levels/ways.json"
const FAR := 64                                     ## steps from Lofi that are looked at, at most

static var _step := 80.0
static var _from := Vector2.ZERO
static var _w := 0
static var _h := 0
static var _free := PackedByteArray()
static var _big_bits := PackedByteArray()
static var _wide_bits := PackedByteArray()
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
		_big_bits = Marshalls.base64_to_raw(d.get("big", ""))
		_wide_bits = Marshalls.base64_to_raw(d.get("wide", ""))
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


## Each of them the way to whoever he is after: Lofi, or his golem.
static func after(enemies: Array, lofi: Node2D) -> void:
	var here := enemies.filter(func(e: Variant) -> bool: return is_instance_valid(e))
	show(here.filter(func(e: Node2D) -> bool: return is_same(Golem.whom(e, lofi), lofi)), lofi)
	var golem := Golem.one(lofi.get_tree())
	if golem:
		show(here.filter(func(e: Node2D) -> bool: return is_same(Golem.whom(e, lofi), golem)), golem)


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


# --- for a mammoth ---------------------------------------------------------------------------------------------------------
# It needs far more room. "Big" are the spots where it can walk on between two rocks, "wide" those where it can also turn round (tools/art/make_ways.py). All of them that
# hang together are a field: the open land is one, the snowfield and the hunter's camp have a small one each. The forest is too narrow for it.

static var _field := PackedByteArray()              ## for every spot of the net the number of its field, 0 = too narrow
static var _fields := {}                            ## number -> its spots
static var _grid: AStarGrid2D                       ## the way over them, rather where it is wide
static var _shut := {}                              ## spots that are open water by now (IcePatch) -> the field they belonged to


## Works the fields out, once (some milliseconds: Hunt does it long before the first of them comes).
static func fields() -> Array:
	if _fields.is_empty() and _read() and not _big_bits.is_empty():
		_field.resize(_w * _h)
		_field.fill(0)
		_grid = AStarGrid2D.new()
		_grid.region = Rect2i(0, 0, _w, _h)
		_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_grid.update()
		_grid.fill_solid_region(_grid.region, true)
		for start in _w * _h:
			if _field[start] != 0 or not _bit(_big_bits, start):
				continue
			var n := _fields.size() + 1
			var spots := PackedInt32Array([start])
			_field[start] = n
			var k := 0
			while k < spots.size():
				var i := spots[k]
				k += 1
				var c := Vector2i(i % _w, floori(float(i) / _w))
				_grid.set_point_solid(c, false)
				if not _bit(_wide_bits, i):
					_grid.set_point_weight_scale(c, 3.0)
				for d in [1, -1, _w, -_w]:
					var o: int = i + d
					if o >= 0 and o < _field.size() and _field[o] == 0 and _bit(_big_bits, o) and (absi(d) > 1 or floori(float(o) / _w) == c.y):
						_field[o] = n
						spots.append(o)
			_fields[n] = spots
		for k: int in _shut.keys():                     # (the ice may have gone before the first mammoth came)
			_close(k)
	return _fields.keys()


static func _bit(bits: PackedByteArray, i: int) -> bool:
	return (bits[i >> 3] >> (7 - (i & 7))) & 1 == 1


static func _index(p: Vector2) -> int:
	var c := Vector2i(((p - _from) / _step).round())
	return c.y * _w + c.x if c.x >= 0 and c.y >= 0 and c.x < _w and c.y < _h else -1


## The number of the field this place belongs to, 0 = no room for a mammoth here.
static func field_at(p: Vector2) -> int:
	var i := _index(p) if not fields().is_empty() else -1
	return _field[i] if i >= 0 else 0


## Can it turn round here?
static func wide_at(p: Vector2) -> bool:
	return field_at(p) > 0 and _bit(_wide_bits, _index(p))


## The nearest place with room for it, in this field (0 = in any). Vector2.INF = there is none.
static func room_near(p: Vector2, field := 0) -> Vector2:
	if fields().is_empty():
		return Vector2.INF
	var c := Vector2i(((p - _from) / _step).round())
	var best := Vector2.INF
	var near := INF
	for ring in 14:                                     # outwards, ring by ring; up and down the screen counts double
		for y in range(maxi(c.y - ring, 0), mini(c.y + ring, _h - 1) + 1):
			var edge := absi(y - c.y) == ring
			for x in (range(maxi(c.x - ring, 0), mini(c.x + ring, _w - 1) + 1) if edge else [c.x - ring, c.x + ring]):
				if x < 0 or x >= _w or _field[y * _w + x] == 0 or field > 0 and _field[y * _w + x] != field:
					continue
				var to := _at(y * _w + x) - p
				var d := Vector2(to.x, to.y * 2.0).length()
				if d < near:
					near = d
					best = _at(y * _w + x)
		if near < ring * _step:
			return best
	if best.is_finite():
		return best
	for f: int in _fields:                              # far from any of them
		if field > 0 and f != field:
			continue
		for i: int in _fields[f]:
			if _field[i] != f:
				continue
			var to := _at(i) - p
			var d := Vector2(to.x, to.y * 2.0).length()
			if d < near:
				near = d
				best = _at(i)
	return best


## Every place in a field where it can turn round.
static func wide_spots(field: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	fields()
	for i: int in _fields.get(field, PackedInt32Array()):
		if _bit(_wide_bits, i) and _field[i] == field:
			out.append(_at(i))
	return out


## Room for it all along the straight line between two places?
static func big_line(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / 50.0)
	for k in n + 1:
		if field_at(a.lerp(b, float(k) / maxi(n, 1))) == 0:
			return false
	return true


## The ice has gone there: a mammoth walks round it, too, with some room between. (`spots` as in _free.)
static func shut_big(spots: PackedInt32Array) -> void:
	for i in spots:
		for d in [0, 1, -1, _w, -_w]:
			var k: int = i + d
			if k < 0 or k >= _w * _h or _shut.has(k):
				continue
			_shut[k] = _field[k] if not _field.is_empty() else 0
			_close(k)


static func _close(k: int) -> void:
	if not _field.is_empty() and _field[k] > 0:
		_shut[k] = _field[k]
		_field[k] = 0
		@warning_ignore("integer_division")
		_grid.set_point_solid(Vector2i(k % _w, k / _w), true)


static func open_big() -> void:
	for k: int in _shut:
		if int(_shut[k]) > 0 and not _field.is_empty():
			_field[k] = _shut[k]
			@warning_ignore("integer_division")
			_grid.set_point_solid(Vector2i(k % _w, k / _w), false)
	_shut.clear()


## Its way from one place to another round the rocks, spot by spot; empty = there is none.
static func big_way(a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if field_at(a) == 0 or field_at(a) != field_at(b):
		return out
	var i := _index(a)
	var j := _index(b)
	for c in _grid.get_id_path(Vector2i(i % _w, floori(float(i) / _w)), Vector2i(j % _w, floori(float(j) / _w))):
		out.append(_from + Vector2(c) * _step)
	return out
