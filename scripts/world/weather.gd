class_name Weather
extends Node
## What falls from the sky where Lofi is.
## Snow in the village and the snow lands, rain from the thaw on. Each place in data/story/<level>.json may say {"weather": "rain"},
## "snow" (the usual) or "clear". One goes over into the other while he walks. It lies in the level's own weather layer, under the frame.

const TURN := 6.0                                  ## seconds from one weather to the next
const WET := Color(0.84, 0.88, 0.95)               ## the ground in the rain (DayNight multiplies the world by it)

static var kind := "snow"
static var rain := 0.0                             ## 0..1 how much of it falls now
static var forced := ""                            ## for trying it out: http://localhost:4341/?weather=rain

var _snow: ColorRect
var _rain: ColorRect
var _snow_alpha := 0.85
var _falling := 1.0


static func put_into(room: Node) -> void:
	var layer := room.get_node_or_null("Weather")
	if layer == null or not layer.has_node("Snowfall"):
		return
	var w := Weather.new()
	w.name = "Sky"
	w._snow = layer.get_node("Snowfall")
	layer.add_child(w)


func _ready() -> void:
	rain = 0.0
	_snow_alpha = float((_snow.material as ShaderMaterial).get_shader_parameter("alpha")) if (_snow.material as ShaderMaterial).get_shader_parameter("alpha") != null else 0.85
	_rain = ColorRect.new()
	_rain.name = "Rain"
	_rain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/rain.gdshader")
	_rain.material = m
	_rain.visible = false
	get_parent().add_child.call_deferred(_rain)


func _process(delta: float) -> void:
	var want := forced if forced != "" else kind
	rain = move_toward(rain, 1.0 if want == "rain" else 0.0, delta / TURN)
	_falling = move_toward(_falling, 1.0 if want == "snow" else 0.0, delta / TURN)
	_snow.visible = _falling > 0.0
	if _falling < 1.0:
		(_snow.material as ShaderMaterial).set_shader_parameter("alpha", _snow_alpha * _falling)
	_rain.visible = rain > 0.0
	if _rain.visible:
		var m := _rain.material as ShaderMaterial
		var s := _rain.get_viewport_rect().size
		var cam := get_viewport().get_camera_2d()
		m.set_shader_parameter("screen", s)
		m.set_shader_parameter("amount", rain)
		if cam:
			m.set_shader_parameter("cam", (cam.get_screen_center_position() - s * 0.5) * cam.zoom.x)
