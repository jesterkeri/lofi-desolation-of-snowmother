extends Node2D
## Fire light that breathes (8 Dec, "no life in the environment"): the parent glow's brightness and size wander with
## the fire, stepped at 12 drawings a second like the flame.

@export var base_alpha := 0.35
@export var alpha_jitter := 0.12
@export var size_jitter := 0.06
@export var steps_per_second := 12.0

var _t := 0.0
var _acc := 0.0
var _base_scale := Vector2.ONE
var _noise := FastNoiseLite.new()


func _ready() -> void:
	if name == "DoorGlow":                             # the hut's doorway shines out into the night (DayNight)
		add_to_group("night_light")
	_base_scale = scale
	_noise.seed = randi()
	_noise.frequency = 1.6


func _process(delta: float) -> void:
	_t += delta
	_acc += delta
	if _acc < 1.0 / steps_per_second:
		return
	_acc = 0.0
	var n := _noise.get_noise_1d(_t)                     # -1..1
	var n2 := _noise.get_noise_1d(_t * 2.7 + 40.0)
	modulate.a = clampf(base_alpha + n * alpha_jitter + n2 * alpha_jitter * 0.5, 0.0, 1.0)
	scale = _base_scale * (1.0 + n2 * size_jitter)
