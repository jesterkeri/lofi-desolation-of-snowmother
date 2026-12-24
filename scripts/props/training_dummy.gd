class_name TrainingDummy
extends Node2D
## The training dummy in the yard's ring. Every blow makes it wobble away from the hit (left or right frames); the full combo's finisher, the slam, knocks
## it flat (LEVELS.md: "the dummy only topples when the full chain ends in the teleport slam"), and after a moment it rocks back up. It never breaks.
## Frames: intact, wobble_left, wobble_right, topple, rise.

signal was_hit(total_hits: int)
signal toppled

@export var frames: Array[Texture2D] = []
@export var ranges := {}                      ## name -> Vector2i(first, last), from break_assets.json
@export var fps := 15.0
@export var get_up_after := 1.2                ## seconds it lies flat before rocking back up

var hits := 0
var down := false
var frame := 0
var _end := 0
var _queue: Array = []                         ## beats to play after this one
var _clock := 0.0
var _anim: Sprite2D
var _shade: CastShadow


func _ready() -> void:
	add_to_group("stops_lunge")               # his blows are meant for it: they don't carry him past it (Lofi._target_ahead)
	_anim = get_node_or_null("Anim") as Sprite2D
	if _anim and not frames.is_empty():
		_anim.texture = frames[0]
		_shade = CastShadow.new()             # its picture laid down on the ground (it wobbles and falls with it)
		_shade.name = "Shade"
		add_child(_shade)
		_shade.lay_down(_anim)
		_anim.texture_changed.connect(func() -> void: _shade.lay_down(_anim))
	set_process(false)


func take_hit(damage: int, _from_position: Vector2, direction: Vector2) -> void:
	hits += 1
	was_hit.emit(hits)
	Sound.at("dummy", self, 1.3 if damage >= 3 else 1.0)
	if _anim:
		_anim.modulate = Color(1.6, 1.6, 1.6)
		create_tween().tween_property(_anim, "modulate", Color.WHITE, 0.14)
	if down:
		return
	if damage >= 3:                            # the slam
		down = true
		_play("topple")
		_queue = [["wait", get_up_after], "rise"]
		toppled.emit()
	else:
		_play("wobble_left" if direction.x < 0.0 else "wobble_right")
		_queue = ["intact"]


func _play(beat: String) -> void:
	var r: Vector2i = ranges.get(beat, Vector2i.ZERO)
	frame = r.x
	_end = r.y
	_clock = 0.0
	if _anim and frame < frames.size():
		_anim.texture = frames[frame]
	set_process(true)


func _process(delta: float) -> void:
	_clock += delta
	if frame < _end:
		var step := 1.0 / fps
		while _clock >= step and frame < _end:
			_clock -= step
			frame += 1
			_anim.texture = frames[frame]
		return
	if _queue.is_empty():
		set_process(false)
		return
	var next = _queue[0]
	if next is Array:                          # ["wait", seconds]
		if _clock < float(next[1]):
			return
		_queue.pop_front()
		_clock = 0.0
		return
	_queue.pop_front()
	if next == "intact":
		frame = 0
		_end = 0
		_anim.texture = frames[0]
		set_process(false)
	elif next == "rise":
		_play("rise")
		_queue = ["stand"]
	elif next == "stand":
		down = false
		frame = 0
		_anim.texture = frames[0]
		set_process(false)
