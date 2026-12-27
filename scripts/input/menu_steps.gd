class_name MenuSteps
extends RefCounted
## Walking through a menu with whatever the player has in hand. One press of a key or of the d-pad is one step, and so is one push of the stick, however unsteadily it comes: a stick
## tells every little change of where it is, and each of those used to count as a press. Whatever is held goes on stepping. A menu asks twice:
##   MenuSteps.pressed(event) in its input function: the keys and the d-pad
##   MenuSteps.held(delta) every frame, as long as it is the menu on top: the stick, and whatever is held
## Both give one step, (0, 1) = down, (1, 0) = right, or Vector2i.ZERO. MenuSteps.again: it comes from holding, not from a new press.

const ON := 0.6                                    ## how far the stick has to be pushed ...
const OFF := 0.35                                  ## ... and how far it has to come back before the next push counts
const FIRST := 0.5                                 ## seconds until something held steps again ...
const NEXT := 0.13                                 ## ... and again
const WAYS := {"left": Vector2i.LEFT, "right": Vector2i.RIGHT, "up": Vector2i.UP, "down": Vector2i.DOWN}

static var again := false
static var _way := Vector2i.ZERO                   ## what is held just now
static var _wait := 0.0                            ## until it steps again
static var _frame := -9                            ## when a menu asked last


static func pressed(event: InputEvent) -> Vector2i:
	if event is InputEventJoypadMotion:
		return Vector2i.ZERO                          # held() looks after the stick
	for w: String in WAYS:
		if event.is_action_pressed("ui_" + w) or event.is_action_pressed("move_" + w):
			again = false
			_way = WAYS[w]
			_wait = FIRST
			return _way
	return Vector2i.ZERO


static func held(delta: float) -> Vector2i:
	var frame := Engine.get_process_frames()
	var just_opened := frame - _frame > 2
	_frame = frame
	var push := Vector2(_strength("right") - _strength("left"), _strength("down") - _strength("up"))
	var onward := push.dot(Vector2(_way))
	var across := absf(push.x if _way.x == 0 else push.y)
	var way := _way if _way != Vector2i.ZERO and onward > OFF and across < onward + 0.25 else Vector2i.ZERO
	if way == Vector2i.ZERO and maxf(absf(push.x), absf(push.y)) >= ON:
		way = Vector2i(roundi(signf(push.x)), 0) if absf(push.x) > absf(push.y) else Vector2i(0, roundi(signf(push.y)))
	if just_opened:                                  # held from before this menu was there (he was running): it only counts once it has been let go
		_way = way
		_wait = INF
		return Vector2i.ZERO
	if way != _way:
		_way = way
		_wait = FIRST
		again = false
		return way
	_wait -= delta
	if way == Vector2i.ZERO or _wait > 0.0:
		return Vector2i.ZERO
	_wait = NEXT
	again = true
	return way


## Where a step leads in a list of `n`: from the last to the first and the other way round, but not while something is held, or it would run round and round.
static func along(focus: int, by: int, n: int) -> int:
	return clampi(focus + by, 0, n - 1) if again else posmod(focus + by, n)


static func _strength(way: String) -> float:
	return maxf(Input.get_action_raw_strength("ui_" + way), Input.get_action_raw_strength("move_" + way))
