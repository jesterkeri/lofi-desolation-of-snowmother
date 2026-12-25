extends Node2D
## The assassin's poison in Lofi, for as long as it works (Lofi.poison): violet smoke comes off him, thicker every time it takes some of his health. Violet, because green is what
## heals him. He makes one for himself when it first happens to him (no class_name: he preloads it); while there is none in him it costs nothing.

const PUFFS: Array[Texture2D] = [preload("res://art/fx/smoke/puff_1.png"), preload("res://art/fx/smoke/puff_3.png"), preload("res://art/fx/smoke/puff_6.png")]
const DOT: Texture2D = preload("res://art/fx/glow_soft.png")
const SMOKE := Color("8b4fd6")
const DROPS := Color("d3b0ff")
const MOST := 22

var lofi                                    # Lofi (without its type: lofi.gd loads this script)
var _all: Array[Dictionary] = []
var _next := 0.0
var _was := Vector2.ZERO


func _ready() -> void:
	name = "Venom"
	lofi = get_parent()
	_was = lofi.global_position


## It has just taken something: a whole cloud.
func bite() -> void:
	for i in 5:
		_puff(1.25)


func _puff(big: float) -> void:
	if _all.size() >= MOST:
		return
	var side := randf_range(-1.0, 1.0)
	_all.append({"t": 0.0, "life": randf_range(0.8, 1.25), "at": Vector2(side * 38.0, randf_range(-150, -46)), "rise": randf_range(54, 104), "to": side * randf_range(8, 26),
		"size": randf_range(28, 46) * big, "pic": randi() % PUFFS.size(), "turn": randf() * TAU, "drop": randf() < 0.35})


func _process(delta: float) -> void:
	var on: bool = lofi.is_poisoned()
	if not on and _all.is_empty():
		visible = false
		_was = lofi.global_position
		return
	visible = true
	_next -= delta
	if on and _next <= 0.0:
		_next = 0.09
		_puff(1.0)
	var by: Vector2 = lofi.global_position - _was
	_was = lofi.global_position
	for p in _all:
		p["t"] += delta / float(p["life"])
		p["at"] -= by * 0.7                      # when he runs it trails behind him
	_all = _all.filter(func(p: Dictionary) -> bool: return p["t"] < 1.0)
	queue_redraw()


func _draw() -> void:
	for p in _all:
		var t: float = p["t"]
		var at: Vector2 = p["at"] + Vector2(float(p["to"]) * t, -float(p["rise"]) * (1.0 - pow(1.0 - t, 1.6)))
		var a := smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.35, 1.0, t))
		var s: float = float(p["size"]) * (0.7 + 0.9 * t)
		if p["drop"]:
			draw_texture_rect(DOT, Rect2(at - Vector2(s, s) * 0.2, Vector2(s, s) * 0.4), false, Color(DROPS, a))
			continue
		draw_set_transform(at, float(p["turn"]) + t * 0.7)
		draw_texture_rect(PUFFS[p["pic"]], Rect2(-Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(SMOKE, 0.78 * a))
	draw_set_transform(Vector2.ZERO)
