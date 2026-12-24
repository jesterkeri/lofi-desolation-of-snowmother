extends Node2D
## The light round Lofi while he gets health back: a pool of his blade's green on the floor, a soft beam, small crosses and motes rising.
##   burst() a beaten enemy gave him some: about a second
##   rest() he has rested at a fire: three seconds, the full light
##   drink() from his flask: about a second, the full light
##   by itself, faint: his wounds close while he stands somewhere quiet (Lofi._recover)
## He makes one for himself (no class_name: whoever needs it preloads it). This node is what lies and shines behind him, `front` what passes
## before him. It costs nothing while it is out.

const RADIUS := 118.0                       ## px: the pool, from his feet to its edge
const BEAM := Vector2(178, 330)
const GREEN := Color(0.62, 1.0, 0.76)       ## what it lights at night
const MOST := 40
enum { CROSS, MOTE, STREAK }

var lofi                                    # Lofi (without its type: lofi.gd loads this script)
var front := Node2D.new()
var _pool: ColorRect
var _beams: Array[ColorRect] = []           # behind him, before him
var _bits: Array[Dictionary] = []
var _now := 0.0
var _left := 0.0                            # seconds the light stays
var _shine := 0.0                           # how strong it is to be meanwhile, on the floor
var _column := 0.0                          # and the beam
var _pool_is := 0.0
var _beam_is := 0.0
var _grown := 0.0
var _next := 0.0
var _sip := 0.0                             # a glow from the lights that go into him
var _due := -1.0                            # seconds since an enemy fell, while the light for it still waits
var _was := Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _plus: Texture2D = preload("res://art/fx/heal/plus.png")
var _dot: Texture2D = preload("res://art/fx/glow_soft.png")


func _ready() -> void:
	name = "HealAura"
	lofi = get_parent()
	var noise: Texture2D = load("res://art/fx/noise_tile.png")
	_pool = _quad(load("res://scripts/fx/heal_pool.gdshader"), noise, Vector2(RADIUS * 2.0, RADIUS))
	_pool.position = -_pool.size * 0.5
	_pool.z_as_relative = false
	_pool.z_index = -3                          # on the ground, under every shadow (CastShadow)
	add_child(_pool)
	for who: Node2D in [self, front]:
		var b := _quad(load("res://scripts/fx/heal_beam.gdshader"), noise, BEAM)
		b.position = Vector2(-BEAM.x * 0.5, 26.0 - BEAM.y)
		who.add_child(b)
		_beams.append(b)
		var painter := Node2D.new()
		painter.draw.connect(_paint.bind(painter, who == front))
		who.add_child(painter)
	front.name = "HealFront"
	visible = false
	front.visible = false
	_was = lofi.global_position
	lofi.move_child.call_deferred(self, 0)      # behind his drawings
	lofi.add_child.call_deferred(front)


func _quad(shader: Shader, noise: Texture2D, s: Vector2) -> ColorRect:
	var q := ColorRect.new()
	q.size = s
	q.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("noise_tex", noise)
	q.material = m
	return q


## It comes when his blow has burnt out and he is on the ground again: in the light of the blade nobody would see it.
func burst() -> void:
	if _due < 0.0:
		_due = 0.0


func _shine_now() -> void:
	_due = -1.0
	_light(0.85, 0.80, 0.60)
	_throw(7, 10, 4, 0.40, 1.0)


func rest() -> void:
	_light(1.0, 2.5, 0.85)
	_throw(14, 20, 9, 2.2, 1.15)


## He has drunk from his flask: as bright as a rest, only shorter.
func drink() -> void:
	_light(1.0, 1.0, 0.85)
	_throw(12, 16, 7, 0.8, 1.1)


## A green light with points has gone into him (points_flow.gd): a small answer from the floor and his chest.
func sip() -> void:
	_sip = minf(_sip + 0.34, 0.75)


## How bright it is now, 0 to 1 (at night it lights the ground: DayNight).
func shine() -> float:
	return maxf(_pool_is, _beam_is)


func _light(how: float, seconds: float, beam: float) -> void:
	if _left <= 0.0:
		_shine = 0.0
		_column = 0.0
	_shine = maxf(_shine, how)
	_column = maxf(_column, beam)
	_left = maxf(_left, seconds)


## Crosses, motes and streaks, born one after another within the next `over` seconds.
func _throw(crosses: int, motes: int, streaks: int, over: float, size: float) -> void:
	for n: Array in [[CROSS, crosses], [MOTE, motes], [STREAK, streaks]]:
		for i in n[1]:
			if _bits.size() >= MOST:
				return
			_add(n[0], over * (i + _rng.randf()) / float(n[1]), size * (1.0 if i % 3 == 0 else 0.72))


func _add(kind: int, wait: float, size: float) -> void:
	var a := _rng.randf() * TAU
	var r := sqrt(_rng.randf_range(0.06, 0.72)) * RADIUS
	var at := Vector2(cos(a), sin(a) * 0.5) * r
	var b := {"kind": kind, "born": _now + wait, "at": at, "front": at.y > 0.0, "sway": _rng.randf_range(-9.0, 9.0), "pic": _rng.randi() % 3}
	match kind:
		CROSS:
			b.merge({"life": _rng.randf_range(0.85, 1.2), "rise": _rng.randf_range(96.0, 176.0), "size": _rng.randf_range(24.0, 32.0) * size})
		MOTE:
			b.merge({"life": _rng.randf_range(0.6, 1.1), "rise": _rng.randf_range(40.0, 130.0), "size": _rng.randf_range(7.0, 12.0)})
		STREAK:
			b.merge({"life": _rng.randf_range(0.5, 0.8), "rise": _rng.randf_range(150.0, 230.0), "size": _rng.randf_range(34.0, 60.0)})
			b["front"] = false                  # (no line across his face)
	_bits.append(b)


## Out of a fight, not whole yet, and standing: then he heals little by little (Lofi._recover).
func _quiet() -> bool:
	return lofi.hp > 0 and lofi.hp < lofi.max_hp and lofi.calm >= lofi.tuning.calm_after and lofi.velocity.length() < 40.0


func _process(delta: float) -> void:
	_now += delta
	_left -= delta
	if _due >= 0.0:
		_due += delta
		var aloft: bool = lofi.rig.position.y < -8.0 or lofi._slam_hidden > 0.0
		if lofi.hp <= 0:
			_due = -1.0
		elif _due > 0.18 and not aloft and (lofi.state != lofi.State.ATTACK and lofi._after != "rec" or _due > 1.8):      # ("rec": still bent over his blade)
			_shine_now()
	var pool := 0.0
	var beam := 0.0
	if _left > 0.0:
		pool = _shine
		beam = _column
	elif _quiet():
		pool = 0.44
		beam = 0.12
		if _now >= _next:
			_next = _now + _rng.randf_range(0.5, 0.8)
			_add(CROSS, 0.0, 0.62)
			_add(MOTE, 0.2, 1.0)
	_sip = maxf(_sip - delta * 1.7, 0.0)
	pool = maxf(pool, _sip)
	beam = maxf(beam, _sip * 0.35)
	_pool_is = move_toward(_pool_is, pool, delta / (0.22 if pool > _pool_is else 0.6))
	_beam_is = move_toward(_beam_is, beam, delta / (0.20 if beam > _beam_is else 0.5))
	var on := _pool_is > 0.0 or not _bits.is_empty()
	visible = on
	front.visible = on
	var here: Vector2 = lofi.global_position
	if not on:
		_grown = 0.0
		_was = here
		return
	_grown = move_toward(_grown, 1.0, delta / 0.35)
	for i in range(_bits.size() - 1, -1, -1):
		var b := _bits[i]
		if _now > b["born"] + b["life"]:
			_bits.remove_at(i)
		elif _now > b["born"]:
			b["at"] -= (here - _was) * 0.3        # when he runs they stay behind a little
	_was = here
	_pool.material.set_shader_parameter("strength", _pool_is)
	_pool.material.set_shader_parameter("grown", ease(_grown, 0.4))
	_pool.material.set_shader_parameter("now", _now)
	for i in 2:
		_beams[i].visible = _beam_is > 0.0
		_beams[i].material.set_shader_parameter("strength", _beam_is * (1.0 if i == 0 else 0.34))
		_beams[i].material.set_shader_parameter("now", _now)
		(get_child(2) if i == 0 else front.get_child(1)).queue_redraw()


func _paint(on: Node2D, before: bool) -> void:
	for b in _bits:
		var t: float = (_now - b["born"]) / b["life"]
		if t < 0.0 or t > 1.0 or b["front"] != before:
			continue
		var up: float = b["rise"] * (1.0 - pow(1.0 - t, 1.7))
		var at: Vector2 = b["at"] + Vector2(b["sway"] * sin(t * 4.0), -up)
		var fade := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.62, 1.0, t))
		var s: float = b["size"]
		match b["kind"]:
			CROSS:
				s *= 0.5 + 0.5 * ease(minf(t / 0.16, 1.0), 0.3)
				on.draw_texture_rect_region(_plus, Rect2(at - Vector2(s, s) * 0.5, Vector2(s, s)), Rect2(128.0 * b["pic"], 0, 128, 128), Color(1, 1, 1, fade))
			MOTE:
				on.draw_texture_rect(_dot, Rect2(at - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(0.55, 1.0, 0.70, fade))
				on.draw_circle(at, s * 0.16, Color(0.86, 1.0, 0.90, fade))
			STREAK:
				on.draw_line(at, at - Vector2(0, s * (1.0 - 0.5 * t)), Color(0.80, 1.0, 0.72, 0.55 * fade), 2.0)
