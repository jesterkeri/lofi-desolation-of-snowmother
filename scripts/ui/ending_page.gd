class_name EndingPage
extends CanvasLayer
## The end of the first chapter, after the wounded mammoth: his title painting comes up out of the dark, Lofi looks after Ullr's footprints, and "To be
## continued" stands where the menu's words are otherwise. Any press leads to the main menu, where survival is open now. The game is saved before, with
## the mammoth beaten for good.

const PICTURE := "res://art/ui/title/title.png"
const WORDS := Vector2(740, 505)                 ## on the painting (1536 x 1024): where the menu begins, in the middle
const WAIT := 3.2                                ## seconds until a press counts

var t := 0.0
var leaving := false
var _picture: Texture2D
var _font: Font
var _canvas: Control
var _tex := {}


static func open(tree: SceneTree) -> EndingPage:
	var it := EndingPage.new()
	tree.root.add_child(it)
	return it


static func is_open(tree: SceneTree) -> bool:
	return tree.root.get_children().any(func(n: Node) -> bool: return n is EndingPage and not (n as EndingPage).leaving)


func _init() -> void:
	layer = 34                                   # over the game and its HUD, under the main menu that follows it (35)
	name = "EndingPage"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	get_tree().paused = true
	_picture = load(PICTURE)
	_font = load(StoryHud.FONT)
	for n in ["plate_cap_l", "plate_mid", "plate_cap_r", "bullet"]:
		_tex[n] = load(StoryHud.KIT + n + ".png")
	var dark := ColorRect.new()
	dark.color = Story.BLACK
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	var snow := ColorRect.new()
	snow.set_anchors_preset(Control.PRESET_FULL_RECT)
	snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/snowfall.gdshader")
	snow.material = m
	add_child(snow)


func _process(delta: float) -> void:
	t += delta
	_canvas.queue_redraw()


## The painting covers the screen, as in the main menu.
func _cover(s: Vector2) -> Rect2:
	var size := _picture.get_size()
	var k := maxf(s.x / size.x, s.y / size.y)
	return Rect2((s.x - size.x * k) * 0.5, (s.y - size.y * k) * 0.45, size.x * k, size.y * k)


func _draw_all() -> void:
	var s := _canvas.get_viewport_rect().size
	var r := _cover(s)
	_canvas.draw_texture_rect(_picture, r, false, Color(1, 1, 1, clampf(t / 1.6, 0.0, 1.0)))
	var k := r.size.x / _picture.get_width()
	var at := r.position + WORDS * k
	_line("To be continued", at, roundi(minf(62.0, 62.0 * k * 1.25)), clampf((t - 1.2) / 1.0, 0.0, 1.0), TitleScreen.CREAM)
	_line("Thanks for playing the beta build! Lofi is still being built.", at + Vector2(0, 46.0 * k * 1.2), roundi(minf(25.0, 25.0 * k * 1.3)), clampf((t - 1.9) / 1.0, 0.0, 1.0), TitleScreen.CREAM)
	_line("For now, play Survival and the Hunt. Both are open.", at + Vector2(0, 84.0 * k * 1.2), roundi(minf(25.0, 25.0 * k * 1.3)), clampf((t - 2.4) / 1.0, 0.0, 1.0), TitleScreen.GOLD)
	_line("Too weak for them? Continue the story and gain more levels first.", at + Vector2(0, 116.0 * k * 1.2), roundi(minf(20.0, 20.0 * k * 1.3)), clampf((t - 2.9) / 1.0, 0.0, 1.0) * 0.85, TitleScreen.CREAM)
	var a := clampf((t - WAIT) / 0.6, 0.0, 1.0)
	if a > 0.0:                                  # the one thing to choose, on the menu's gold plate
		var w := 230.0
		var plate := Rect2(at.x - w * 0.5, minf(at.y + 144.0 * k * 1.2, s.y - 74.0), w, 42.0)
		TitleScreen.draw_plate(_canvas, _tex["plate_cap_l"], _tex["plate_mid"], _tex["plate_cap_r"], plate.grow(2.0), Color(TitleScreen.GOLD, 0.95 * a))
		TitleScreen.draw_plate(_canvas, _tex["plate_cap_l"], _tex["plate_mid"], _tex["plate_cap_r"], plate, Color(1, 1, 1, a))
		for side in [-1.0, 1.0]:
			var b := plate.get_center() + Vector2(side * (w * 0.5 - 26.0), 0)
			_canvas.draw_texture_rect(_tex["bullet"], Rect2(b - Vector2.ONE * 5.0, Vector2.ONE * 10.0), false, Color(1, 1, 1, a))
		_canvas.draw_string(_font, Vector2(plate.position.x, plate.get_center().y + 9.0), "Main menu", HORIZONTAL_ALIGNMENT_CENTER, w, 27, Color(TitleScreen.GOLD, a))


func _line(text: String, at: Vector2, fs: int, a: float, col: Color) -> void:
	if a <= 0.0:
		return
	var p := Vector2(at.x - _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, at.y)
	_canvas.draw_string_outline(_font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(TitleScreen.SHADE, TitleScreen.SHADE.a * a))
	_canvas.draw_string(_font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, a))


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		return
	InputDevice.note(event)
	get_viewport().set_input_as_handled()
	if leaving or t < WAIT:
		return
	var press := event.is_action_pressed("ui_accept") or event.is_action_pressed("interact") or event.is_action_pressed("attack") \
			or event.is_action_pressed("flash_step") or event.is_action_pressed("pause") or PauseMenu.is_back(event)
	if event is InputEventScreenTouch and event.pressed:
		TouchControls.last_touch_ms = Time.get_ticks_msec()
		press = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press = true
	if press:
		leave()


func leave() -> void:
	leaving = true
	Sound.menu("ui_choose")
	TitleScreen.points_to = "survival"
	TitleScreen.back_to_menu(get_tree())
	var out := create_tween()
	out.tween_interval(0.6)                      # (the menu's own painting has covered this one by then)
	out.tween_callback(queue_free)
