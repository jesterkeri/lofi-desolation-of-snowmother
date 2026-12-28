class_name DialogueBox
extends CanvasLayer
## The talk box, in the dark brush style the director picked (4 Dec; private reference
## a private reference, made our own): a flat 2D portrait bottom-left that runs off the
## bottom of the screen, a dark see-through bar across the bottom, the speaker's name on a light slanted tab, a torn
## brush stroke behind the tab and an ink splatter at the bar's end in the speaker's colour, the line typed out, and a
## bobbing arrow once it is done. The game keeps running behind it; Lofi stands still while it is open.
##
##   DialogueBox.open(get_tree(), lines) lines = [{"name": "Lofi", "portrait": "lofi_standin", "text": "..."}...]
##   DialogueBox.load_lines("res://data/dialogue/x.json") reads such a list from a file.
## Advance: E, J, Space, Enter or a left click; controller Y, X or A; on a phone a tap anywhere. A press while a line is typing shows all of it.

signal finished

static var active := false

const PORTRAIT_DIR := "res://art/ui/portraits/"
const BRUSH := preload("res://art/ui/brush_stroke.png")
const SPLAT := preload("res://art/ui/ink_splatter.png")
const ACCENT := {"Lofi": Color("4fd688")}       # each speaker's brush colour; Lofi = his blade green
const DEFAULT_ACCENT := Color("7fe3f0")          # ice cyan for everyone else until they get their own
const CHARS_PER_SEC := 45.0
const ADVANCE := ["interact", "attack", "flash_step", "ui_accept", "attack_mouse", "move_mouse"]

var _lines: Array = []
var _i := -1
var _shown := 0.0
var _hold := 0.2           # ignore presses just after opening (the press that opened it)
var _closing := false
var _tapped := false       # a finger came down
var _speaker := ""
var _face := ""
var _t := 0.0

var _root: Control
var _portrait: TextureRect
var _brush: TextureRect
var _splat: TextureRect
var _tab: Panel
var _name: Label
var _text: Label
var _arrow: Polygon2D


static func open(tree: SceneTree, lines: Array) -> DialogueBox:
	var box := DialogueBox.new()
	box.layer = 20
	box._lines = lines
	tree.root.add_child(box)
	return box


static func load_lines(path: String) -> Array:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Array else []


func _ready() -> void:
	active = true
	_build()
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.15)
	_next()


func _exit_tree() -> void:
	active = false


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# darken the bottom of the screen so the bar and text sit on something calm
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.0))
	grad.set_color(1, Color(0, 0, 0, 0.62))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	_bottom(shade, 0, 0, -300, 0, true)
	_root.add_child(shade)
	# ink splatter peeking out above the bar's right end (drawn behind the bar)
	_splat = TextureRect.new()
	_splat.texture = SPLAT
	_splat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_splat.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_splat.offset_left = -230; _splat.offset_right = -40
	_splat.offset_top = -268; _splat.offset_bottom = -78
	_root.add_child(_splat)
	# the bar
	var bar := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.06, 0.075, 0.88)
	sb.border_width_top = 2
	sb.border_color = Color(1, 1, 1, 0.12)
	bar.add_theme_stylebox_override("panel", sb)
	_bottom(bar, 330, -40, -168, -24, true)                 # three lines of text fit into it
	_root.add_child(bar)
	# portrait: flat 2D drawing in front of the bar, standing on the bottom edge and running off it
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var edge := ShaderMaterial.new()
	edge.shader = load("res://scripts/fx/portrait_edge.gdshader")
	_portrait.material = edge
	_bottom(_portrait, 10, 430, -420, 40)
	_root.add_child(_portrait)
	# torn brush stroke behind the name tab
	_brush = TextureRect.new()
	_brush.texture = BRUSH
	_brush.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bottom(_brush, 318, 318 + 400, -230, -150)
	_brush.pivot_offset = Vector2(200, 40)
	_brush.rotation = -0.05
	_root.add_child(_brush)
	# light slanted name tab
	_tab = Panel.new()
	var tb := StyleBoxFlat.new()
	tb.bg_color = Color(0.93, 0.92, 0.89)
	tb.skew = Vector2(0.35, 0)
	_tab_style_margins(tb)
	_tab.add_theme_stylebox_override("panel", tb)
	_bottom(_tab, 356, 356 + 210, -208, -168)
	_root.add_child(_tab)
	_name = Label.new()
	_name.set_anchors_preset(Control.PRESET_FULL_RECT)
	_name.offset_left = 22
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.add_theme_color_override("font_color", Color(0.08, 0.09, 0.11))
	_name.add_theme_font_size_override("font_size", 22)
	_tab.add_child(_name)
	# the line
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_text.add_theme_color_override("font_color", Color(0.95, 0.95, 0.93))
	_text.add_theme_font_size_override("font_size", 25)
	_bottom(_text, 386, -92, -152, -36, true)
	_root.add_child(_text)
	# bobbing arrow once the line is done
	_arrow = Polygon2D.new()
	_arrow.polygon = PackedVector2Array([Vector2(-10, -6), Vector2(10, -6), Vector2(0, 7)])
	bar.add_child(_arrow)
	_arrow.modulate.a = 0.0                            # (never `visible`: taken away and put back it is built anew, and browsers stumble over that)


func _tab_style_margins(sb: StyleBoxFlat) -> void:
	sb.content_margin_left = 12
	sb.content_margin_right = 12


## Anchor a control to the bottom of the screen. With `stretch` it spans left..(right edge + right); otherwise
## left..right are both measured from the left edge.
func _bottom(c: Control, left: float, right: float, top: float, bottom: float, stretch := false) -> void:
	c.anchor_left = 0.0
	c.anchor_right = 1.0 if stretch else 0.0
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = left
	c.offset_right = right
	c.offset_top = top
	c.offset_bottom = bottom
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _next() -> void:
	_i += 1
	if _i >= _lines.size():
		_close()
		return
	var line: Dictionary = _lines[_i]
	var who := str(line.get("name", ""))
	Sound.menu("talk_small" if line.get("small", false) else "talk_deep", 1.0 if who != _speaker else 0.6)     # {"small": true} in the line = a child
	var accent: Color = ACCENT.get(who, DEFAULT_ACCENT)
	_name.text = who
	_tab.visible = who != ""
	_brush.visible = who != ""
	_brush.modulate = accent
	_splat.modulate = Color(accent, 0.92)
	_arrow.self_modulate = accent                      # (not `color`: that makes the engine build the arrow anew, and in browsers it stumbles over that)
	_text.text = str(line.get("text", ""))
	_text.visible_characters = 0
	_shown = 0.0
	_arrow.modulate.a = 0.0
	var path := PORTRAIT_DIR + str(line.get("portrait", "")) + ".png"
	_portrait.texture = load(path) if ResourceLoader.exists(path) else null
	_stand_portrait()
	if who != _speaker or path != _face:
		# a new speaker slides in (two of the same name are told apart by their faces)
		_speaker = who
		_face = path
		_portrait.modulate.a = 0.0
		var x0 := _portrait.offset_left
		_portrait.offset_left = x0 - 40
		_portrait.offset_right -= 40
		var tw := create_tween().set_parallel()
		tw.tween_property(_portrait, "modulate:a", 1.0, 0.18)
		tw.tween_property(_portrait, "offset_left", x0, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(_portrait, "offset_right", _portrait.offset_right + 40, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## Every portrait runs off the bottom of the screen, whatever its shape (a wide one used to end a little above it, cut off straight).
func _stand_portrait() -> void:
	if _portrait.texture == null:
		return
	var size := _portrait.texture.get_size()
	var s := minf(420.0 / size.x, 460.0 / size.y)
	var low := clampf(size.y * s - 420.0, 4.0, 40.0)             # how far below the edge
	_portrait.offset_left = -6.0 + (420.0 - size.x * s) / 2.0
	_portrait.offset_right = _portrait.offset_left + size.x * s
	_portrait.offset_bottom = low
	_portrait.offset_top = low - size.y * s


func _close() -> void:
	if _closing:
		return
	_closing = true
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.15)
	tw.tween_callback(func():
		active = false
		finished.emit()
		queue_free())


func line_done() -> bool:
	return _text.visible_characters < 0 or _text.visible_characters >= _text.text.length()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_tapped = true


func _process(delta: float) -> void:
	if _closing:
		return
	_t += delta
	if not line_done():
		_shown += CHARS_PER_SEC * delta
		_text.visible_characters = mini(int(_shown), _text.text.length())
	_arrow.modulate.a = 1.0 if line_done() else 0.0
	if line_done():
		var bar := _arrow.get_parent() as Control
		_arrow.position = Vector2(bar.size.x - 40, bar.size.y - 24 + sin(_t * 6.0) * 3.0)
	var go := _tapped
	_tapped = false
	if _hold > 0.0:
		_hold -= delta
		return
	var finger := Time.get_ticks_msec() - TouchControls.last_touch_ms < 800      # (some browsers send a click after the tap: that one is not a second press)
	for a in ADVANCE:
		if InputMap.has_action(a) and Input.is_action_just_pressed(a) and not (finger and a in ["move_mouse", "attack_mouse"]):
			go = true
	if go:
		if line_done():
			_next()
		else:
			_text.visible_characters = _text.text.length()
