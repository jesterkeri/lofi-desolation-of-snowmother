class_name Ground
extends RefCounted
## Nobody leaves the ground. Its edge is made of thin lines, and someone pressed into a corner, or pushed by a body behind him, can be
## squeezed across such a line within one step. Outside there is nothing that holds him any more (23 Dec: a robot player got out of the
## survival yard that way and ran off across the map; the enemies then came in out there too).

const FEET := Vector2(0, -4)                    ## the middle of Lofi's body on the ground


## move_and_slide(), but a step that would carry the middle of the body across a wall is taken back.
static func step(body: CharacterBody2D) -> void:
	var was := body.global_position
	body.move_and_slide()
	if body.global_position.distance_squared_to(was) < 0.01:
		return
	var way := PhysicsRayQueryParameters2D.create(was + FEET, body.global_position + FEET, 1)
	if not body.get_world_2d().direct_space_state.intersect_ray(way).is_empty():
		body.global_position = was
		body.velocity = Vector2.ZERO


## Every spot a body of this width can walk to from here, `apart` px from each other, and from each spot the ones next to it: {spot: [spots]}.
static func reach(space: PhysicsDirectSpaceState2D, from: Vector2, width: float, apart: float, most := 6000) -> Dictionary:
	var body := CircleShape2D.new()
	body.radius = width
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = body
	q.collision_mask = 1
	var first := from.snapped(Vector2(apart, apart))
	var found := {first: []}
	var todo: Array[Vector2] = [first]
	var i := 0
	while i < todo.size() and todo.size() < most:
		var p := todo[i]
		i += 1
		for d: Vector2 in [Vector2(apart, 0), Vector2(-apart, 0), Vector2(0, apart), Vector2(0, -apart)]:
			q.transform = Transform2D(0.0, p)
			q.motion = d
			if space.cast_motion(q)[0] < 1.0:
				continue
			found[p].append(p + d)
			if not found.has(p + d):
				found[p + d] = []
				todo.append(p + d)
	return found


## The spot closest to this place.
static func nearest(spots: Dictionary, at: Vector2, apart: float) -> Vector2:
	var c := at.snapped(Vector2(apart, apart))
	if spots.has(c):
		return c
	var best := Vector2.INF
	for ring in range(1, 9):
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				var p := c + Vector2(x, y) * apart
				if maxi(absi(x), absi(y)) == ring and spots.has(p) and p.distance_squared_to(at) < best.distance_squared_to(at):
					best = p
		if best.is_finite():
			return best
	return c


## How many steps every spot is away from this one.
static func steps_from(spots: Dictionary, goal: Vector2) -> Dictionary:
	var far := {goal: 0}
	var todo: Array[Vector2] = [goal]
	var i := 0
	while i < todo.size():
		var p := todo[i]
		i += 1
		for n: Vector2 in spots.get(p, []):
			if not far.has(n):
				far[n] = int(far[p]) + 1
				todo.append(n)
	return far


## Can a body of this width walk straight from here to there? (The last stretch may be too narrow: he may stand against a wall.)
static func clear_way(space: PhysicsDirectSpaceState2D, from: Vector2, to: Vector2, width := 20.0, short := 70.0) -> bool:
	var body := CircleShape2D.new()
	body.radius = width
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = body
	q.collision_mask = 1
	q.transform = Transform2D(0.0, from)
	q.motion = to - from
	return (1.0 - space.cast_motion(q)[0]) * from.distance_to(to) <= short
