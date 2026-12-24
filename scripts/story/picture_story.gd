class_name PictureStory
extends CanvasLayer
## A story in painted pictures, like a picture book: a voice reads, the words come as they are spoken, and the picture moves slowly. New Game shows the
## opening; survival never does. data/story/<name>.json says which pictures, which words at which second and which small sounds: art_sources/intro/ship.py
## writes it from the script, the reading and the paintings. The voice itself plays in the page (Sound.say). Any press goes on to the next picture; Esc,
## Start, B or the word "Skip" goes straight into the game.
##   PictureStory.here("intro") are its pictures in this build?
##   PictureStory.play(get_tree(), "intro", callable) shows it over everything; the callable runs as the game comes back

signal covered                                     ## the screen is dark: whatever was there before can go

const INK := Color("090f1b")
const TURN := 1.5                                  ## seconds in which the next picture is painted over the last
const LEAD := 0.7                                  ## seconds a picture stands before the voice begins
const DARK := 0.7                                  ## seconds until the screen is dark, at the very beginning
const GAP := 0.35                                  ## seconds between two presses that count
const SHORT := 9                                   ## letters: two sentences as short as that share a line

static var folder := "res://data/story/"           ## (the tests bring their own)

var pictures: Array = []                           ## as in the file
var at := -1                                       ## the picture that shows
var t := 0.0                                       ## seconds since it came
var ending := false
var song_at := 0.0                                 ## the second of the song that belongs to this picture's beginning
var _after: Callable
var _all: Control
var _old: TextureRect
var _new: TextureRect
var _snow: ColorRect
var _fire: Sprite2D
var _shade: TextureRect
var _canvas: Control
var _font: Font
var _tex := {}
var _begun := 0.0                                  ## seconds since the story was opened
var _said := false
var _sent := 0                                     ## how many of this picture's small sounds have been sent
var _pressed := 0.0
var _lines := []                                   ## this picture's words, laid out (_lay_out)
var _lines_for := Vector2.ZERO
var _last := []                                    ## the last picture's, on their way out
var _skip := Rect2()
var _hint := 0.0


static func read(which: String) -> Array:
	var file := folder + which + ".json"
	if not FileAccess.file_exists(file):
		return []
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	return (d as Dictionary).get("pictures", []) if d is Dictionary else []


static func here(which: String) -> bool:
	var all := read(which)
	return not all.is_empty() and all.all(func(p: Dictionary) -> bool: return ResourceLoader.exists(str(p["picture"])))


static func is_open(tree: SceneTree) -> bool:
	return tree.root.get_children().any(func(n: Node) -> bool: return n is PictureStory and not (n as PictureStory).ending)


## What is to be heard around the picture that shows ({"wind": 0.4, "fire"...}); nothing at all = no story is told.
static func around(tree: SceneTree) -> Dictionary:
	for n in tree.root.get_children():
		if n is PictureStory and not (n as PictureStory).ending:
			var s := n as PictureStory
			var a: Dictionary = s.pictures[maxi(s.at, 0)].get("around", {}) if not s.pictures.is_empty() else {}
			return a if not a.is_empty() else {"wind": 0.25}
	return {}


static func play(tree: SceneTree, which: String, after: Callable) -> PictureStory:
	var s := PictureStory.new()
	s.pictures = read(which)
	s._after = after
	tree.root.add_child(s)
	return s


func _init() -> void:
	name = "PictureStory"
	layer = 36                                     # over the main menu (35), under the pause menu (40), which stays shut meanwhile
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	get_tree().paused = true
	Sound.say_ready()
	_font = load(StoryHud.FONT)
	for n in ["plate_cap_l", "plate_mid", "plate_cap_r"]:
		_tex[n] = load(StoryHud.KIT + n + ".png")
	_all = _full(Control.new(), self)
	_all.modulate.a = 0.0
	var ink := _full(ColorRect.new(), _all) as ColorRect
	ink.color = INK
	_fire = Sprite2D.new()                         # in the dark, before the first picture: only the light of a fire
	_fire.texture = load("res://art/fx/glow_soft.png")
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_fire.material = add
	_fire.modulate = Color(0.95, 0.5, 0.2, 0.0)
	_all.add_child(_fire)
	_old = _picture()
	_new = _picture()
	_snow = _full(ColorRect.new(), _all) as ColorRect
	var fall := ShaderMaterial.new()
	fall.shader = load("res://scripts/fx/snowfall.gdshader")
	fall.set_shader_parameter("alpha", 0.0)
	_snow.material = fall
	_shade = TextureRect.new()                     # it gets darker towards the words
	var grad := Gradient.new()
	grad.set_color(0, Color(INK, 0.0))
	grad.set_color(1, Color(INK, 0.9))
	grad.add_point(0.55, Color(INK, 0.55))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_to = Vector2(0, 1)
	_shade.texture = gt
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_all.add_child(_shade)
	_canvas = _full(Control.new(), _all)
	_canvas.draw.connect(_draw_all)


func _full(c: Control, into: Node) -> Control:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	into.add_child(c)
	return c


func _picture() -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/paint_in.gdshader")
	r.material = m
	r.visible = false
	_all.add_child(r)
	return r


# --- the course of it -------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	delta = minf(delta, 0.1)                       # the page was hidden for a while: the voice stood still too
	_begun += delta
	_pressed += delta
	if ending:
		return
	if at < 0:
		_all.modulate.a = clampf(_begun / DARK, 0.0, 1.0)
		if _begun >= DARK + 0.25 and (Sound.can_say() or _begun > 4.0):
			covered.emit()
			_behind(false)
			_turn_to(0)
		return
	t += delta
	var p: Dictionary = pictures[at]
	if not _said and t >= LEAD:
		_said = true
		Sound.say(str(p.get("voice", "")))
	var small: Array = p.get("sounds", [])
	while _sent < small.size() and t - LEAD >= float(small[_sent][1]):
		Sound.play(str(small[_sent][0]), float(small[_sent][2]) if (small[_sent] as Array).size() > 2 else 1.0, float(small[_sent][3]) if (small[_sent] as Array).size() > 3 else 1.0)
		_sent += 1
	_hint = move_toward(_hint, 1.0, delta * 0.8) if _begun > 2.0 else 0.0
	_show(p)
	if t >= float(p["stay"]):
		_go_on()


func _go_on() -> void:
	if at + 1 < pictures.size():
		_turn_to(at + 1)
	else:
		_end()


func _turn_to(i: int) -> void:
	if i > 0:
		_last = [_lines, t, 0.0]
		Sound.say("")
	var was := _old
	_old = _new
	_new = was
	_all.move_child(_new, _snow.get_index() - 1)   # the new one lies on the last one
	at = i
	t = 0.0
	song_at = 0.0
	for k in i:
		song_at += float(pictures[k]["stay"])
	Music.along(song_at)
	_said = false
	_sent = 0
	_lines_for = Vector2.ZERO
	_new.texture = load(str(pictures[i]["picture"]))
	_new.visible = false


## Is the village drawn behind all this? Nobody sees it, and half a phone's work is saved.
func _behind(yes: bool) -> void:
	var scene := get_tree().current_scene as CanvasItem
	if scene:
		scene.visible = yes


func _end() -> void:
	ending = true
	Sound.say("")
	_behind(true)
	get_tree().paused = false
	if not _after.is_null():                       # (not is_valid(): asking that of a function whose owner is gone reads freed memory)
		_after.call()
	var fade := create_tween()
	fade.tween_interval(0.1)
	fade.tween_property(_all, "modulate:a", 0.0, 1.2).set_ease(Tween.EASE_IN)
	fade.tween_callback(queue_free)


# --- what is to be seen -----------------------------------------------------------------------------------------------------

func _show(p: Dictionary) -> void:
	var s := _canvas.size
	var dark := float(p.get("dark", 0.0))          # the first picture waits in the dark for its words
	var on := clampf((t - dark) / TURN, 0.0, 1.0)
	_new.visible = t > dark
	(_new.material as ShaderMaterial).set_shader_parameter("shown", smoothstep(0.0, 1.0, on))
	(_new.material as ShaderMaterial).set_shader_parameter("wide", s.x / s.y)
	(_new.material as ShaderMaterial).set_shader_parameter("heart", _v(p.get("heart", [0.5, 0.45])))
	_place(_new, p, (t - dark) / maxf(float(p["stay"]) - dark, 1.0))
	if at > 0 and on < 1.0:
		_old.visible = true
		(_old.material as ShaderMaterial).set_shader_parameter("shown", 1.0)
		var q: Dictionary = pictures[at - 1]
		_place(_old, q, (_last[1] + t) / maxf(float(q["stay"]), 1.0))
	else:
		_old.visible = false
	_fire.position = Vector2(s.x * 0.5, s.y * 0.78)
	_fire.scale = Vector2.ONE * s.x / _fire.texture.get_width() * Vector2(0.95, 0.75)
	_fire.modulate.a = (1.0 - on) * clampf(t * 0.8, 0.0, 1.0) * (0.3 + 0.03 * sin(_begun * 9.1) + 0.025 * sin(_begun * 5.3 + 1.7)) if at == 0 else 0.0
	var snows := float(p.get("snow", 0.0)) * on
	if at > 0:
		snows += float(pictures[at - 1].get("snow", 0.0)) * (1.0 - on)
	(_snow.material as ShaderMaterial).set_shader_parameter("alpha", 0.75 * snows)
	(_snow.material as ShaderMaterial).set_shader_parameter("cam", Vector2(_begun * 9.0, 0.0))
	_snow.visible = snows > 0.01
	_shade.position = Vector2(0, s.y * 0.58)
	_shade.size = Vector2(s.x, s.y * 0.42 + 1.0)
	_canvas.queue_redraw()


## The picture fills the screen; `look` = where on it the screen's middle is and how close, at its beginning and at its end.
func _place(r: TextureRect, p: Dictionary, k: float) -> void:
	var s := _canvas.size
	var look: Array = p.get("look", [[0.5, 0.45, 1.1], [0.5, 0.48, 1.02]])
	k = clampf(k, 0.0, 1.2)
	var close := lerpf(float(look[0][2]), float(look[1][2]), k)
	var size := Vector2(r.texture.get_size())
	var shown := size * maxf(s.x / size.x, s.y / size.y) * maxf(close, 1.0)
	var middle := _v(look[0]).lerp(_v(look[1]), k)
	r.size = shown
	r.position = Vector2(clampf(s.x * 0.5 - shown.x * middle.x, s.x - shown.x, 0.0), clampf(s.y * 0.5 - shown.y * middle.y, s.y - shown.y, 0.0))


static func _v(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


## The words of a picture in centred lines: [x, y, word, the second at which it is spoken, the second at which it goes]. Every sentence has a line of its own, so
## it stands in the middle from its first moment; only the very short ones share one ("Drip. Drop."). A part that is "fresh" begins on an empty page: what was
## said before makes room, so there are never more than a few lines.
func _lay_out(p: Dictionary, s: Vector2, fs: int) -> Array:
	var pages := []                                # [words, when it goes]
	var long := 0                                  # letters of the sentence before
	for part: Dictionary in p.get("parts", []):
		if pages.is_empty() or part.get("fresh", false):
			if not pages.is_empty():
				pages[-1][1] = float(part["at"]) - 0.25
			pages.append([[], INF])
		var words := str(part["text"]).split(" ", false)
		for i in words.size():
			(pages[-1][0] as Array).append([words[i], float(part["at"]), i == 0 and maxi(str(part["text"]).length(), long) > SHORT])
		long = str(part["text"]).length()
	var space := _font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var most := minf(s.x * 0.84, fs * 31.0)
	var step := fs * 1.32
	var out := []
	for page: Array in pages:
		var rows := [[]]
		var wide := [0.0]
		for w: Array in page[0]:
			var ww := _font.get_string_size(w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if wide[-1] > 0.0 and (w[2] or wide[-1] + space + ww > most):
				rows.append([])
				wide.append(0.0)
			var x: float = wide[-1] + (space if wide[-1] > 0.0 else 0.0)
			(rows[-1] as Array).append([x, w[0], w[1]])
			wide[-1] = x + ww
		var y := s.y - (0.085 if TouchControls.active else 0.075) * s.y - step * (rows.size() - 1)
		for i in rows.size():
			for w: Array in rows[i]:
				out.append([(s.x - wide[i]) * 0.5 + float(w[0]), y + step * i, w[1], w[2], page[1]])
	return out


func _draw_all() -> void:
	var s := _canvas.size
	if at < 0 or ending and _all.modulate.a <= 0.0:
		return
	var fs := roundi(clampf(s.y * (0.052 if TouchControls.active else 0.043), 24.0, 60.0))
	if _lines_for != s:
		_lines_for = s
		_lines = _lay_out(pictures[at], s, fs)
	if not _last.is_empty() and t < 0.4:
		_words(_last[0], float(_last[1]) - LEAD, 1.0 - t / 0.4, fs)
	_words(_lines, t - LEAD, 1.0, fs)
	_draw_skip(s)


func _words(lines: Array, now: float, strong: float, fs: int) -> void:
	for w: Array in lines:
		var a := strong * clampf((now - float(w[3]) + 0.08) / 0.45, 0.0, 1.0) * clampf((float(w[4]) - now) / 0.3, 0.0, 1.0)
		if a > 0.0:
			var p := Vector2(w[0], float(w[1]) + (1.0 - a) * 4.0)
			_canvas.draw_string_outline(_font, p, w[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(INK, 0.6 * a))
			_canvas.draw_string(_font, p, w[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(TitleScreen.CREAM, a))


func _draw_skip(_s: Vector2) -> void:
	_skip = draw_skip(_canvas, _hint)


## "Skip" with its button, small in the top right corner, where no thumb and no word is. Returns where it stands.
static func draw_skip(on: CanvasItem, strong: float) -> Rect2:
	var s := on.get_viewport_rect().size
	var font: Font = load(StoryHud.FONT)
	var l: Texture2D = load(StoryHud.KIT + "plate_cap_l.png")
	var m: Texture2D = load(StoryHud.KIT + "plate_mid.png")
	var e: Texture2D = load(StoryHud.KIT + "plate_cap_r.png")
	var key := "" if TouchControls.active else ("B" if InputDevice.scheme() == "pad" else "Esc")
	var kw := maxf(font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 18.0, 30.0) if key != "" else 0.0
	var tw := font.get_string_size("Skip", HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var w := tw + kw + (12.0 if key != "" else 0.0) + 48.0
	var h := 44.0 if TouchControls.active else 38.0
	var r := Rect2(s.x - w - 28.0, 26.0, w, h)
	var a := 0.8 * strong
	TitleScreen.draw_plate(on, l, m, e, r, Color(1, 1, 1, a))
	var x := r.position.x + 24.0
	var y := r.get_center().y
	if key != "":
		var k := Rect2(x, y - 13.0, kw, 26.0)
		TitleScreen.draw_plate(on, l, m, e, k.grow(1.5), Color(TitleScreen.GOLD, a))
		TitleScreen.draw_plate(on, l, m, e, k, Color(1, 1, 1, a))
		on.draw_string(font, Vector2(x, y + 5.5), key, HORIZONTAL_ALIGNMENT_CENTER, kw, 16, Color(TitleScreen.GOLD, a))
		x += kw + 12.0
	on.draw_string(font, Vector2(x, y + 7.0), "Skip", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(TitleScreen.CREAM, a))
	return r


# --- presses ----------------------------------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if ending:
		return
	InputDevice.note(event)
	var where := Vector2.INF
	var press := event.is_action_pressed("ui_accept") or event.is_action_pressed("attack") or event.is_action_pressed("interact") \
			or event.is_action_pressed("flash_step") or event.is_action_pressed("roll") or event.is_action_pressed("attack_mouse")
	if event is InputEventScreenTouch and event.pressed:
		TouchControls.last_touch_ms = Time.get_ticks_msec()
		press = true
		where = event.position
	elif event is InputEventMouseButton:
		press = event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] \
				and event.device != InputEvent.DEVICE_ID_EMULATION and Time.get_ticks_msec() - TouchControls.last_touch_ms > 800
		where = event.position
	elif event is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("pause") or PauseMenu.is_back(event) or press and where != Vector2.INF and _skip.grow(12.0).has_point(where) and _hint > 0.3:
		if at >= 0:
			Sound.menu("ui_back")
			_end()
		return
	if press and at >= 0 and _pressed > GAP and t > GAP:
		_pressed = 0.0
		_go_on()
