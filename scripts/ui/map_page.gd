class_name MapPage
extends Control
## The map in the game menu: Level 1 from its own paintings on old paper (tools/art/make_map_page.py).
## Where Lofi has not been yet the paper is bare (Progress.seen, kept in the save). On it: he himself, the fires (a warm light round those that burn), the
## rune stones (blue round those that are awake), the followers' camp once they have spoken, the way to the mammoth once he has found it, and the names of
## the places. Opened by the menu's Map tab, by M, the controller's View button, or a tap on the phone's small map.
##   One press brings it closer, round Lofi; then the stick, the keys, the mouse or a finger move it.

const LAND := "res://art/ui/hud/map_land.webp"
const PAPER := "res://art/ui/hud/map_paper.webp"
const MARKS := "res://art/ui/hud/map_marks.png"
## The world the picture shows, with its paper all round.
const WORLD := Rect2(-627.2, -5599.2, 20070.4, 9039.5)
const CLOSER := 2.7
const INK := Color("3a2c22")
const PALE := Color(0.957, 0.914, 0.816)
enum { FIRE, STONE, SKULL, BANNER }

var menu                                          # PauseMenu (without its type: it loads this script)
var closer := false
var _k := 1.0                                     ## how close just now: 1 = the whole map
var _at := Vector2.ZERO                           ## what lies in the middle (world)
var _land: ColorRect
var _top: Control                                 ## the marks and names
var _t := 0.0
var _drag := false
var _moved := 0.0
var _marks: Texture2D
var _glow: Texture2D


## Is there a map to look at just now? (Survival has its canyon only.)
static func here(tree: SceneTree) -> bool:
	return tree.get_first_node_in_group("story") is Story and not TitleScreen.is_open(tree) and ResourceLoader.exists(LAND)


static func put_into(m) -> MapPage:
	var p := MapPage.new()
	p.name = "MapPage"
	p.menu = m
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(p)
	m.move_child(p, 1)                            # over the dimmed game, under the menu's own words
	return p


func _ready() -> void:
	_marks = load(MARKS)
	_glow = load("res://art/fx/glow_soft.png")
	_land = ColorRect.new()
	_land.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/map_page.gdshader")
	m.set_shader_parameter("land", load(LAND))
	m.set_shader_parameter("paper", load(PAPER))
	m.set_shader_parameter("noise_tex", load("res://art/fx/noise_tile.png"))
	m.set_shader_parameter("seen", ImageTexture.create_from_image(Seen.picture()))
	m.set_shader_parameter("cells", Vector4((Seen.LAND.position.x - WORLD.position.x) / WORLD.size.x, (Seen.LAND.position.y - WORLD.position.y) / WORLD.size.y,
		Seen.LAND.size.x / WORLD.size.x, Seen.LAND.size.y / WORLD.size.y))
	_land.material = m
	add_child(_land)
	_top = Control.new()
	_top.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.clip_contents = true
	_top.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_top.draw.connect(_draw_top)
	add_child(_top)
	_at = WORLD.get_center()
	_lay_out()


func _story() -> Story:
	return get_tree().get_first_node_in_group("story") as Story


## Where the sheet lies on the screen.
func window() -> Rect2:
	var s := get_viewport_rect().size
	var room := Rect2(36, 74, s.x - 72, s.y - 74 - 84)
	var size_ := WORLD.size * minf(room.size.x / WORLD.size.x, room.size.y / WORLD.size.y)
	return Rect2(room.get_center() - size_ * 0.5, size_) if not closer and _k <= 1.001 else Rect2(room.get_center() - size_.lerp(room.size, (_k - 1.0) / (CLOSER - 1.0)) * 0.5, size_.lerp(room.size, (_k - 1.0) / (CLOSER - 1.0)))


## Px on the screen for one of the world.
func _scale() -> float:
	var s := get_viewport_rect().size
	return minf((s.x - 72) / WORLD.size.x, (s.y - 158) / WORLD.size.y) * _k


func to_screen(w: Vector2) -> Vector2:
	return window().get_center() + (w - _at) * _scale()


func toggle() -> void:
	closer = not closer
	if closer:
		_at = _held(_lofi_at(), CLOSER)
	Sound.menu("ui_choose")


func _lofi_at() -> Vector2:
	var story := _story()
	if story == null or story.lofi == null:
		return WORLD.get_center()
	var p := story.lofi.global_position
	if not WORLD.has_point(p) and story.boss:               # in the mammoth's canyon, off this map: its way in
		return story.boss.gate.global_position if story.boss.gate else story.boss.global_position
	return p


## The middle may not leave the sheet so far that bare screen shows more than a hand's breadth.
func _held(p: Vector2, k: float) -> Vector2:
	var s := get_viewport_rect().size
	var per := minf((s.x - 72) / WORLD.size.x, (s.y - 158) / WORLD.size.y) * k
	var half := Vector2(s.x - 72, s.y - 158) * 0.5 / per
	var free := WORLD.grow_individual(-half.x, -half.y, -half.x, -half.y)
	return Vector2(clampf(p.x, minf(free.position.x, WORLD.get_center().x), maxf(free.end.x, WORLD.get_center().x)), clampf(p.y, minf(free.position.y, WORLD.get_center().y), maxf(free.end.y, WORLD.get_center().y)))


func _process(delta: float) -> void:
	_t += delta
	_k = lerpf(_k, CLOSER if closer else 1.0, 1.0 - exp(-delta * 11.0))
	if absf(_k - (CLOSER if closer else 1.0)) < 0.004:
		_k = CLOSER if closer else 1.0
	if closer:
		var push := Input.get_vector("move_left", "move_right", "move_up", "move_down") + (Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down") if InputMap.has_action("aim_left") else Vector2.ZERO)
		_at = _held(_at + push.limit_length(1.0) * delta * 620.0 / _scale(), CLOSER)
	else:
		_at = _at.lerp(WORLD.get_center(), 1.0 - exp(-delta * 11.0))
	_lay_out()


func _lay_out() -> void:
	var w := window()
	_land.position = w.position
	_land.size = w.size
	var part := w.size / _scale()
	var from := _at - part * 0.5 - WORLD.position
	(_land.material as ShaderMaterial).set_shader_parameter("rim", Vector3(w.size.x, w.size.y, (_k - 1.0) / (CLOSER - 1.0)))
	(_land.material as ShaderMaterial).set_shader_parameter("view", Vector4(from.x / WORLD.size.x, from.y / WORLD.size.y, part.x / WORLD.size.x, part.y / WORLD.size.y))
	_top.position = w.position
	_top.size = w.size
	_top.queue_redraw()


## Does this belong to the map? (The menu asks before it looks at an event itself.)
func takes(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("attack"):
		toggle()
		return true
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var b := event as InputEventMouseButton
		if b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if closer != (b.button_index == MOUSE_BUTTON_WHEEL_UP):
				toggle()
			return true
		if b.button_index == MOUSE_BUTTON_LEFT:
			return _finger(b.pressed, b.position)
	elif event is InputEventScreenTouch and event.index == 0:
		return _finger(event.pressed, event.position)
	elif _drag and (event is InputEventScreenDrag and event.index == 0 or event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION):
		var by: Vector2 = event.relative
		_moved += by.length()
		if closer:
			_at = _held(_at - by / _scale(), CLOSER)
		return true
	return event.is_action("move_up") or event.is_action("move_down") or event.is_action("ui_up") or event.is_action("ui_down")


## A tap on the sheet brings it closer or back; a drag moves it.
func _finger(down: bool, at: Vector2) -> bool:
	if down:
		_drag = window().has_point(at)
		_moved = 0.0
		return _drag
	if _drag and _moved < 14.0:
		if not closer:
			closer = true
			_at = _held(_at + (at - window().get_center()) / _scale(), CLOSER)
			Sound.menu("ui_choose")
		else:
			toggle()
	_drag = false
	return true


# --- what lies on it --------------------------------------------------------------------------------------------------------

func _on(w: Vector2) -> Vector2:
	return to_screen(w) - _top.position


func _draw_top() -> void:
	var story := _story()
	if story == null:
		return
	var c := _top
	var font: Font = menu._font
	var big := lerpf(1.0, 1.55, (_k - 1.0) / (CLOSER - 1.0))
	# fires and stones
	var over: Array[Vector2] = []                  # where marks lie: the names keep below them
	for f: SaveFire in story.fires.values():
		if f.lit or Seen.at(f.global_position):
			_mark(FIRE, f.global_position, 30.0 * big, Color(1.0, 0.55, 0.18) if f.lit and not f.spent else Color.TRANSPARENT, 0.35 if f.spent else 1.0)      # (in a hunt a fire burns once)
			over.append(_on(f.global_position))
	for s: RuneStone in story.stones.values():
		if s.is_awake() or Seen.at(s.global_position):
			_mark(STONE, s.global_position, 34.0 * big, Color(0.35, 0.75, 1.0) if s.is_awake() else Color.TRANSPARENT)
			over.append(_on(s.global_position))
	if Progress.met.has("talk followers"):
		for e in story.encounters:
			if e.mix == "camp":
				_mark(BANNER, e.global_position + Vector2(-560, 60), 34.0 * big)
	if story.boss and story.boss.gate and (Seen.at(story.boss.gate.global_position) or Progress.met.has(story.boss.id)):
		_mark(SKULL, story.boss.gate.global_position, 36.0 * big, Color.TRANSPARENT, 0.45 if story.boss.beaten() else 1.0)
	# the names of the places he knows, in the middle of what he has seen of them
	var named := {}
	for p: Dictionary in story._places:
		var r := Rect2(p["rect"][0], p["rect"][1], p["rect"][2], p["rect"][3])
		if WORLD.encloses(r) and (not named.has(p["name"]) or (named[p["name"]] as Rect2).get_area() < r.get_area()):
			named[p["name"]] = r
	for n: String in named:
		var r: Rect2 = named[n]
		if Seen.share(r) < 0.12 or n == "The Followers' Camp" and not Progress.met.has("talk followers"):
			continue
		var fs := roundi((16.0 if r.size.x > 1500.0 else 13.0) * big)
		var at := _on(Seen.middle(r))
		var w := font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		for o in over:
			if absf(o.x - at.x) < w * 0.5 + 16.0 * big and at.y > o.y - 20.0 * big and at.y < o.y + 32.0 * big:
				at.y = o.y + 32.0 * big
		if at.y > c.size.y + fs or at.y < -4.0 or at.x < -w * 0.5 or at.x > c.size.x + w * 0.5:
			continue
		at.x = clampf(at.x - w * 0.5, 14.0, maxf(c.size.x - w - 14.0, 14.0))
		c.draw_string_outline(font, at, n, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, roundi(7.0 * big), Color(PALE, 0.88))
		c.draw_string(font, at, n, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
		# how strong they are who live there; red while some of them are far too strong for him (Growth.gap)
		var weak := 99
		var strong := 0
		for e in story.encounters:
			if r.has_point(e.global_position):
				weak = mini(weak, Growth.foe_level(e.place_level))
				strong = maxi(strong, Growth.foe_level(e.place_level))
		if strong > 0:
			var lv := "Level %d" % weak if weak == strong else "Level %d to %d" % [weak, strong]
			var small := roundi(fs * 0.78)
			var under := at + Vector2((w - font.get_string_size(lv, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x) * 0.5, small * 1.05)
			c.draw_string_outline(font, under, lv, HORIZONTAL_ALIGNMENT_LEFT, -1, small, roundi(6.0 * big), Color(PALE, 0.88))
			c.draw_string(font, under, lv, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color("9c2a18") if strong > Growth.level + 2 else Color(INK, 0.85))
	# Lofi: his badge over the spot he stands on
	var lofi := story.lofi
	if lofi:
		var at := _on(_lofi_at())
		var up := 4.0 * absf(sin(_t * 2.6))
		var badge: Texture2D = menu._tex["portrait_lofi"]
		var h := 42.0 * big
		var w := h * badge.get_width() / badge.get_height()
		c.draw_colored_polygon(PackedVector2Array([at, at + Vector2(-6, -11) * big, at + Vector2(6, -11) * big]), INK)
		c.draw_texture_rect(_glow, Rect2(at + Vector2(-w, -h * 1.05 - 9.0 * big - up - h * 0.42), Vector2(w * 2.0, h * 1.9)), false, Color(PALE, 0.55))
		c.draw_texture_rect(badge, Rect2(at + Vector2(-w * 0.5, -h - 8.0 * big - up), Vector2(w, h)), false)


func _mark(which: int, w: Vector2, size_: float, light := Color.TRANSPARENT, strong := 1.0) -> void:
	var at := _on(w)
	if light.a > 0.0:
		var g := size_ * (2.3 + 0.14 * sin(_t * 5.0 + w.x))
		_top.draw_texture_rect(_glow, Rect2(at - Vector2(g, g) * 0.5, Vector2(g, g)), false, Color(light, 0.95))
	_top.draw_texture_rect_region(_marks, Rect2(at - Vector2(size_, size_) * 0.5, Vector2(size_, size_)), Rect2(which * 96.0, 0, 96, 96), Color(1, 1, 1, strong))
