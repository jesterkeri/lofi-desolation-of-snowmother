class_name HitNumber
extends Node2D
## What a blow has taken, as a number that jumps off the one who was hit. In the scale of the menu's page about Lofi:
## his first swing is 10, it grows with his level, and it shrinks on a thick hide and on whoever is far above him (Growth.shown). Strong blows are larger and gold;
## what only a shield has taken is grey, what poison takes from Lofi himself violet. One painter for all of them; it costs nothing while there are none. Settings has a switch for it.

const KEEP := "user://looks.cfg"
const LASTS := 0.85
const PLAIN := Color("f3ead8")
const STRONG := Color("ffcf7a")
const SHIELD := Color("b9bec8")
const VENOM := Color("c79bff")
const INK := Color(0.05, 0.06, 0.10)

static var on := true
static var _read := false
static var _me: HitNumber

var _all: Array[Dictionary] = []
var _font: Font


static func says() -> String:
	_look()
	return "On" if on else "Off"


static func turn() -> void:
	_look()
	on = not on
	var c := ConfigFile.new()
	c.load(KEEP)
	c.set_value("looks", "numbers", on)
	c.save(KEEP)


static func _look() -> void:
	if not _read:
		read()


static func read() -> void:
	_read = true
	var c := ConfigFile.new()
	if c.load(KEEP) == OK:
		on = bool(c.get_value("looks", "numbers", true))


## What it still takes to beat somebody: his shield counts too. -1 = he can't be beaten (the straw dummy).
static func life(e: Object) -> int:
	if e.get("hp") == null:
		return -1
	return int(e.get("hp")) + (int(e.get("shield")) if e.get("shield") != null and e.has_method("guards") and e.call("guards") else 0)


## A blow of so many points has just gone into him; `before` = life() until then, `at` = where on the floor it met him.
static func from_blow(world: Node, e: Node2D, at: Vector2, before: int, points: int) -> void:
	if before < 0:
		if e.is_in_group("stops_lunge"):
			pop(world, at, points * Growth.shown(), points >= 3)
		return
	if not e.is_in_group("enemies") and int(e.get("hp")) > 0:                    # (ice, crystals, pots)
		return
	var took := before - life(e)
	if int(e.get("hp")) <= 0:
		took = maxi(took, points)
	if took > 0:
		pop(world, at, took * Growth.shown(e), took >= 3, SHIELD if e.has_method("guards") and e.call("guards") else Color.TRANSPARENT)


## `what` = the number as it is to be read (points of a blow times Growth.shown).
static func pop(world: Node, at: Vector2, what: float, strong := false, tint := Color.TRANSPARENT) -> void:
	_look()
	if not on or world == null or what <= 0.0:
		return
	if not is_instance_valid(_me) or _me.get_parent() != world or _me.is_queued_for_deletion():
		_me = HitNumber.new()
		_me.name = "HitNumbers"
		_me.z_index = 60
		_me.z_as_relative = false
		world.add_child(_me)
	_me._all.append({"at": at + Vector2(randf_range(-22, 22), -138), "to": randf_range(-26, 26), "text": ("-" if tint == VENOM else "") + str(maxi(1, roundi(what))),
		"t": 0.0, "size": 40 if strong else 29, "tint": tint if tint.a > 0.0 else (STRONG if strong else PLAIN)})
	if _me._all.size() > 24:
		_me._all.pop_front()
	_me.set_process(true)


func _ready() -> void:
	_font = load(StoryHud.FONT)


func _process(delta: float) -> void:
	for n in _all:
		n["t"] += delta
	_all = _all.filter(func(n: Dictionary) -> bool: return n["t"] < LASTS)
	queue_redraw()
	if _all.is_empty():
		set_process(false)


func _draw() -> void:
	for n in _all:
		var k: float = n["t"] / LASTS
		var up := 1.0 - pow(1.0 - minf(k / 0.55, 1.0), 3.0)
		var a := 1.0 - smoothstep(0.62, 1.0, k)
		var fs := roundi(float(n["size"]) * (1.0 + 0.45 * pow(1.0 - minf(k / 0.16, 1.0), 2.0)))
		var w := _font.get_string_size(n["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p: Vector2 = n["at"] - global_position + Vector2(float(n["to"]) * up - w * 0.5, -58.0 * up)
		draw_string_outline(_font, p, n["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 9, Color(INK, 0.85 * a))
		draw_string(_font, p, n["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(n["tint"], a))
