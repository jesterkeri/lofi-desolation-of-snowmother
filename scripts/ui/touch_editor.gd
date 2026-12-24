class_name TouchEditor
extends CanvasLayer
## The control editor for phones. Opened from the pause menu; the game stays paused underneath. Every phone control shows where it sits, with a thin ring
## to say it can be moved:
##   drag a control to move it; pinch with a second finger, or use the Size slider, to make the chosen one bigger or
##   smaller; See-through sets how solid all of them are; Reset puts back the starting layout; Done saves it on the
##   phone (TouchLayout) and goes back to the game.
## Built from the HUD kit: the controls themselves (TouchControls.draw_kit_*), the thin ring, the long plates, the
## plain flash track with the stone knob as a slider, the HUD font. A mouse works too (for trying it on a PC).

static var _instance: TouchEditor

const CREAM := Color("efe4cf")
const ICE := Color("7fe3f0")
const PANEL := Vector2(440, 150)

var selected := "attack"
var _canvas: Control
var _font: Font
var _tex := {}
var _ptr := {}                           ## finger index -> {"what": control / "size" / "see", "grab": Vector2}
var _pinch := {}                         ## {"d0", "s0"} while two fingers are down


static func open(tree: SceneTree) -> void:
	if is_instance_valid(_instance):
		_instance.visible = true
		_instance._ptr.clear()
		return
	_instance = TouchEditor.new()
	_instance.name = "TouchEditor"
	tree.root.add_child(_instance)


static func instance() -> TouchEditor:
	return _instance if is_instance_valid(_instance) and _instance.visible else null


static func is_open() -> bool:
	return instance() != null


func _init() -> void:
	layer = 41
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	TouchLayout.ensure_loaded()
	_font = load(StoryHud.FONT)
	for n in ["ring_thin", "plate_long", "track_flash_plain", "stick_knob", "bullet"]:
		_tex[n] = load(StoryHud.KIT + n + ".png")
	_canvas = Control.new()
	_canvas.name = "Editor"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_canvas.draw.connect(_draw_editor)
	add_child(_canvas)


func _screen() -> Vector2:
	return get_viewport().get_visible_rect().size


func done() -> void:
	TouchLayout.save()
	visible = false
	_ptr.clear()
	_pinch.clear()
	get_tree().paused = false


# --- Layout of the editor's own panel (top centre: the HUD keeps the corners) ----------------------------------

func panel_rect() -> Rect2:
	var s := _screen()
	return Rect2(Vector2((s.x - PANEL.x) * 0.5, 18), PANEL)


func slider_rect(which: String) -> Rect2:
	var p := panel_rect()
	var y := p.position.y + (16.0 if which == "size" else 56.0)
	return Rect2(Vector2(p.position.x + 170, y + 11), Vector2(205, 10))


func button_rect(which: String) -> Rect2:
	var p := panel_rect()
	var w := 150.0
	var x := p.position.x + PANEL.x * 0.5 + (-w - 12.0 if which == "reset" else 12.0)
	return Rect2(Vector2(x, p.position.y + 100), Vector2(w, 38))


func slider_value(which: String) -> float:
	if which == "size":
		return inverse_lerp(TouchLayout.MIN_SCALE, TouchLayout.MAX_SCALE, TouchLayout.scale_of(selected))
	return inverse_lerp(TouchLayout.MIN_OPACITY, 1.0, TouchLayout.opacity)


func _set_slider(which: String, x: float) -> void:
	var r := slider_rect(which)
	var f := clampf((x - r.position.x) / r.size.x, 0.0, 1.0)
	if which == "size":
		TouchLayout.set_scale(selected, lerpf(TouchLayout.MIN_SCALE, TouchLayout.MAX_SCALE, f), _screen())
	else:
		TouchLayout.set_opacity(lerpf(TouchLayout.MIN_OPACITY, 1.0, f))


## The control under a point (the nearest one, within a little more than its size).
func control_at(pos: Vector2) -> String:
	var s := _screen()
	var best := ""
	var best_d := INF
	for n in TouchLayout.shown():
		var d := pos.distance_to(TouchLayout.centre(n, s))
		if d <= TouchLayout.radius(n) * 1.15 and d < best_d:
			best = n
			best_d = d
	return best


# --- Pointers (fingers, or the mouse as finger 0) ----------------------------------------------------------------

func press(index: int, pos: Vector2) -> void:
	if button_rect("done").grow(6).has_point(pos):
		done()
		return
	if button_rect("reset").grow(6).has_point(pos):
		TouchLayout.reset()
		return
	for which in ["size", "see"]:
		if slider_rect(which).grow_individual(8, 14, 8, 14).has_point(pos):
			_ptr[index] = {"what": which}
			_set_slider(which, pos.x)
			return
	if _ptr.size() == 1 and _ptr.values()[0]["what"] in TouchLayout.shown():
		# a second finger while one holds a control: pinch it
		var other: Dictionary = _ptr.values()[0]
		_ptr[index] = {"what": "pinch", "pos": pos}
		_pinch = {"d0": maxf(pos.distance_to(other["pos"]), 20.0), "s0": TouchLayout.scale_of(selected)}
		return
	var n := control_at(pos)
	if n != "":
		selected = n
		_ptr[index] = {"what": n, "grab": TouchLayout.centre(n, _screen()) - pos, "pos": pos}


func drag(index: int, pos: Vector2) -> void:
	if not _ptr.has(index):
		return
	var p: Dictionary = _ptr[index]
	p["pos"] = pos
	var what: String = p["what"]
	if what == "size" or what == "see":
		_set_slider(what, pos.x)
	elif not _pinch.is_empty():
		var pts: Array = []
		for q in _ptr.values():
			pts.append(q["pos"])
		if pts.size() >= 2:
			var d: float = (pts[0] as Vector2).distance_to(pts[1])
			TouchLayout.set_scale(selected, _pinch["s0"] * d / _pinch["d0"], _screen())
	elif what in TouchLayout.shown():
		TouchLayout.place(what, pos + p["grab"], _screen())


func release(index: int) -> void:
	_ptr.erase(index)
	if _ptr.size() < 2:
		_pinch.clear()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventScreenTouch:
		if event.pressed:
			press(event.index, event.position)
		else:
			release(event.index)
	elif event is InputEventScreenDrag:
		drag(event.index, event.position)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press(0, event.position)
		else:
			release(0)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		drag(0, event.position)
	elif event.is_action_pressed("pause") or PauseMenu.is_back(event):
		done()


func _process(_delta: float) -> void:
	if visible and _canvas:
		_canvas.queue_redraw()


# --- Drawing -----------------------------------------------------------------------------------------------------

func _draw_editor() -> void:
	var c := _canvas
	var s := _screen()
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0.03, 0.05, 0.42))
	var a := TouchLayout.opacity
	for n in TouchLayout.shown():
		var at := TouchLayout.centre(n, s)
		var r := TouchLayout.radius(n)
		if n == "move":
			TouchControls.draw_kit_stick(c, at, Vector2.ZERO, r, TouchLayout.KNOB_R * TouchLayout.scale_of("move"), 0.75 * a)
		else:
			TouchControls.draw_kit_button(c, n, at, r, false, a)
		var on: bool = n == selected
		var rr := r * 1.16
		if on:
			# the chosen one: a doubled, bright ring and the kit's gold bullet on top
			for k in [1.16, 1.22]:
				var q: float = r * k
				c.draw_texture_rect(_tex["ring_thin"], Rect2(at - Vector2.ONE * q, Vector2.ONE * q * 2.0), false, Color(2.4, 2.4, 2.4, 1.0))
			var b := 16.0
			c.draw_texture_rect(_tex["bullet"], Rect2(at + Vector2(-b * 0.5, -r * 1.22 - b * 0.5), Vector2(b, b)), false)
		else:
			c.draw_texture_rect(_tex["ring_thin"], Rect2(at - Vector2.ONE * rr, Vector2.ONE * rr * 2.0), false, Color(1.4, 1.4, 1.4, 0.6))
	# the panel: two sliders and two buttons
	var p := panel_rect()
	c.draw_texture_rect(_tex["plate_long"], Rect2(p.position, Vector2(p.size.x, 92)), false, Color(1, 1, 1, 0.94))
	_slider("size", "Size", slider_value("size"))
	_slider("see", "See-through", slider_value("see"))
	for which in ["reset", "done"]:
		var r := button_rect(which)
		c.draw_texture_rect(_tex["plate_long"], r, false)
		var fs := 20
		c.draw_string(_font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + fs * 0.34), "Reset" if which == "reset" else "Done",
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, CREAM)
	var tip := "Drag a control to move it.  Pinch it, or use Size, to resize."
	var tp := Vector2(0, p.end.y + 26)
	c.draw_string_outline(_font, tp, tip, HORIZONTAL_ALIGNMENT_CENTER, s.x, 17, 6, Color(0.03, 0.04, 0.06, 0.9))
	c.draw_string(_font, tp, tip, HORIZONTAL_ALIGNMENT_CENTER, s.x, 17, CREAM)


func _slider(which: String, label: String, f: float) -> void:
	var c := _canvas
	var r := slider_rect(which)
	var fs := 19
	c.draw_string(_font, Vector2(r.position.x - 140, r.position.y + r.size.y * 0.5 + fs * 0.34), label, HORIZONTAL_ALIGNMENT_RIGHT, 124, fs, CREAM)
	c.draw_texture_rect(_tex["track_flash_plain"], r, false)
	var k := 13.0
	var kc := Vector2(r.position.x + r.size.x * f, r.position.y + r.size.y * 0.5)
	c.draw_texture_rect(_tex["stick_knob"], Rect2(kc - Vector2(k, k), Vector2(k, k) * 2.0), false)
