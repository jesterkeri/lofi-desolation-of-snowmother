class_name DayNight
extends CanvasLayer
## Day and night. One clock for the whole world,
## a day takes twenty-four minutes, an hour of theirs one of ours. It lies over the paintings and everyone in them together, under the falling snow and the HUD, so nobody
## stands out. At night the fires, the hut's doorway, the rune stone and Lofi's own blade are what one sees by.
## Story and Survival put one into their room; the clock itself goes on from one to the next and is kept in the save.

const DAY := 1440.0                                ## seconds
const SLEEP := 6.0  ## hours a rest at a fire takes at least
const MORNING := 7.0
const START := 15.0                                ## a new game begins in the afternoon: he sees the evening come in the village
## hour -> the colour the world is multiplied by
const HOURS := [
	[0.0, Color(0.34, 0.475, 0.64)], [5.0, Color(0.36, 0.49, 0.66)], [6.2, Color(0.64, 0.66, 0.82)], [7.3, Color(1.0, 0.87, 0.80)], [8.8, Color(1, 1, 1)],
	[16.2, Color(1, 1, 1)], [17.6, Color(1.0, 0.89, 0.77)], [18.7, Color(0.88, 0.68, 0.74)], [19.8, Color(0.48, 0.55, 0.76)], [21.2, Color(0.34, 0.475, 0.64)], [24.0, Color(0.34, 0.475, 0.64)],
]                                                  ## (the night is measured from his own title picture: its snow has this blue)
const FIRE := Color(1.0, 0.82, 0.58)
const ICE := Color(0.72, 0.95, 1.0)
const BLADE := Color(0.74, 0.96, 0.84)
const MOST := 12

static var live := true
static var hour := START
static var held := false                           ## somebody holds the clock (a story moment, a test)

var _rect: ColorRect
var _mat: ShaderMaterial
var _lofi: Lofi
var _t := 0.0
var _shade := -1.0


static func put_into(room: Node, lofi: Lofi) -> void:
	if live:
		var d := DayNight.new()
		d._lofi = lofi
		room.add_child(d)


## He rests: six hours, or, if it would be dark by then, until the morning.
static func sleep() -> void:
	var up := hour + SLEEP
	if up >= 18.5 and up < 24.0 + MORNING:
		up = 24.0 + MORNING
	hour = fposmod(up, 24.0)


## What time of day it is, in a word.
static func word() -> String:
	return "night" if hour < 5.0 or hour >= 20.0 else ("morning" if hour < 11.0 else ("day" if hour < 16.5 else "evening"))


## 0 = day, 1 = deep night.
static func dark() -> float:
	return clampf((1.0 - tint_at(hour).get_luminance()) / 0.54, 0.0, 1.0)


static func tint_at(h: float) -> Color:
	h = fposmod(h, 24.0)
	for i in range(1, HOURS.size()):
		if h <= float(HOURS[i][0]):
			return (HOURS[i - 1][1] as Color).lerp(HOURS[i][1], smoothstep(float(HOURS[i - 1][0]), float(HOURS[i][0]), h))
	return HOURS[0][1]


func _init() -> void:
	name = "DayNight"
	layer = 2                                      # over the world, under the snow (3), the frame (4) and the HUD


func _ready() -> void:
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://scripts/fx/day_night.gdshader")
	_rect.material = _mat
	add_child(_rect)
	_show()


func _exit_tree() -> void:
	CastShadow.fade(1.0)


func _process(delta: float) -> void:
	_t += delta
	if not held:
		hour = fposmod(hour + delta * 24.0 / DAY, 24.0)
	_show()


func _show() -> void:
	var tint := tint_at(hour) * Color.WHITE.lerp(Weather.WET, Weather.rain)
	_rect.visible = tint != Color(1, 1, 1)
	var night := dark()
	if absf(night - _shade) > 0.02:                # by the moon shadows are faint
		_shade = night
		CastShadow.fade(1.0 - 0.55 * night)
	if not _rect.visible or not is_instance_valid(_lofi):
		return
	var s := get_viewport().get_visible_rect().size
	var view := get_viewport().get_canvas_transform()
	var zoom := view.get_scale().x
	var at := PackedVector4Array()
	var colors := PackedColorArray()
	for l: Array in _lights():
		var p: Vector2 = view * (l[0] as Vector2)
		var reach: float = float(l[1]) * zoom
		if p.x < -reach or p.y < -reach or p.x > s.x + reach or p.y > s.y + reach or at.size() >= MOST:
			continue
		at.append(Vector4(p.x, p.y, reach, float(l[2]) * night))
		colors.append(l[3])
	_mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_mat.set_shader_parameter("screen", s)
	_mat.set_shader_parameter("count", at.size())
	at.resize(MOST)
	colors.resize(MOST)
	_mat.set_shader_parameter("lights", at)
	var rgb := PackedVector3Array()
	for c in colors:
		rgb.append(Vector3(c.r, c.g, c.b))
	_mat.set_shader_parameter("colors", rgb)


## What gives light: [where, how far (world px), how strong, its colour]. Fires breathe.
func _lights() -> Array:
	var out := [[_lofi.global_position + Vector2(0, -50), 430.0, 0.8, BLADE]]     # (wide enough to see who comes: the dark grass of the open land)
	if _lofi.aura and _lofi.aura.shine() > 0.02:                                   # the healing light round him
		var s: float = _lofi.aura.shine()
		out.append([_lofi.global_position + Vector2(0, -20), 210.0 + 130.0 * s, 0.95 * s * s, _lofi.aura.GREEN])
	var breath := 1.0 + 0.035 * sin(_t * 9.1) + 0.03 * sin(_t * 5.3 + 1.7)
	for f: SaveFire in get_tree().get_nodes_in_group("save_fire"):
		if f.lit or f.painted:
			out.append([f.global_position + Vector2(0, -10), 560.0 * breath, 1.0, FIRE])
	for g in get_tree().get_nodes_in_group("way_light"):                           # the blue light that shows him the way
		out.append_array(g.night())
	for g in get_tree().get_nodes_in_group("own_light"):                           # Lofi's tornado
		out.append_array(g.night())
	for g: Node2D in get_tree().get_nodes_in_group("night_light"):
		var awake: bool = not g.has_method("is_awake") or g.call("is_awake")
		out.append([g.global_position, float(g.get_meta("reach", 280.0)) * (breath if not g.has_method("is_awake") else 1.0), 1.0 if awake else 0.45, ICE if g.has_method("is_awake") else FIRE])
	return out
