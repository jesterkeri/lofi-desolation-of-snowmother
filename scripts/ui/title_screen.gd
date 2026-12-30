class_name TitleScreen
extends CanvasLayer
## The main menu. His painting fills the screen (art/ui/title/title.png); the words under the logo are live: Continue (once there is a save), New Game,
## Survival, Leaderboard, Sign in (where the page can do it), Settings. The chosen one sits on the HUD kit's plate. Opened with the judges' link (Judge),
## its first word is "For judges", and that page (JudgePage) comes up by itself. The page's loading screen shows the same painting at the same place, so
## one goes over into the other. The village already stands behind it, paused, so a new game starts at once. Mouse, keys, controller and fingers all work.
##   TitleScreen.back_to_menu(get_tree()) from a run or the story back here (the end card and the pause menu use it)

const PICTURE := "res://art/ui/title/title.png"
const FILM := "res://art/ui/title/title.ogv"   ## the same painting alive: cape, snow, fire, aurora (his loop of 12 s, 23 Dec)
const SIZE := Vector2(1536, 1024)              ## the painting's own px: everything below is placed on it
const LEAN := 0.45                             ## how the height is cut on wide screens (as in tools/web/index.loading.css)
const MIDDLE := 740.0                          ## the logo's middle
const FIRST := 478.0                           ## the first word's middle
const FIRE := Vector2(333, 738)                ## the little fire by the huts
const CREAM := Color("f1ead9")
const GOLD := Color("e6c68c")
const SHADE := Color(0.02, 0.04, 0.1, 0.75)

static var shown_once := false
static var points_to := ""                     ## the line that is chosen when it opens the next time (EndingPage: survival is open now)

var rows: Array[Dictionary] = []               ## {id, text}
var focus := 0
var leaving := false
var coming := false                            ## on its way in over a game that is being left
var film: VideoStreamPlayer                    ## null until its file is in (LateArt): the still picture stands in for it
var _all: Control                              ## everything, for fading out
var _back: Control                             ## the still picture, with falling snow and firelight of our own until the film runs
var _canvas: Control                           ## the words
var _picture: Texture2D
var _font: Font
var _tex := {}
var _hits: Array[Rect2] = []
var _glow: Sprite2D
var _t := 0.0
var _drawn := 0                                ## frames so far
var _sure := false                             ## "New Game" asked once whether to start over
var _lit := 0.0                                ## the plate easing in under a newly chosen word
var _ask := 0.0                                ## seconds until it asks again who is signed in
var _covered := OS.has_feature("web")          ## the page's "Press any key" may still lie over it: that press is not for this menu
var _look := 0.0
var _aside := 0.0                              ## 0..1: the words step aside while settings, leaderboard or sign-in lie on top
var _asked := false                            ## which of two games shall count: only once each time the menu opens
var _led := not Judge.on                       ## the judges' page has come up by itself: once each time the menu opens


static func open(tree: SceneTree) -> TitleScreen:
	var t := TitleScreen.new()
	tree.root.add_child(t)
	return t


## The painting comes up over the game being left; behind it the village stands again as at the very start.
static func back_to_menu(tree: SceneTree) -> TitleScreen:
	Engine.time_scale = 1.0                    # a hit-stop or the fall's slow motion may have been cut short
	var t := open(tree)
	t.coming = true
	t._all.modulate.a = 0.0
	var fade := t.create_tween()
	fade.tween_property(t._all, "modulate:a", 1.0, 0.4)
	fade.tween_callback(tree.change_scene_to_file.bind(str(ProjectSettings.get_setting("application/run/main_scene"))))
	fade.tween_interval(0.1)
	fade.tween_callback(func() -> void: t.coming = false)
	return t


static func is_open(tree: SceneTree) -> bool:
	return tree.root.get_children().any(func(n: Node) -> bool: return n is TitleScreen and not (n as TitleScreen).leaving)


func _init() -> void:
	layer = 35                                 # over the game and its HUD, under the menu (40) and the leaderboard (45)
	name = "TitleScreen"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	shown_once = true
	Judge.give_back(get_tree())
	_aside = 1.0 if Judge.on else 0.0
	get_tree().paused = true
	_picture = load(PICTURE)
	_font = load(StoryHud.FONT)
	for n in ["plate_cap_l", "plate_mid", "plate_cap_r", "bullet"]:
		_tex[n] = load(StoryHud.KIT + n + ".png")
	_all = _layer(self)
	_back = _layer(_all)
	_back.draw.connect(func() -> void: _back.draw_texture_rect(_picture, cover(_view()), false))
	_glow = Sprite2D.new()                     # until the film runs, the fire breathes and the snow falls as in the village
	_glow.texture = load("res://art/fx/glow_soft.png")
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	_glow.modulate = Color(0.95, 0.58, 0.26, 0.3)
	_glow.scale = Vector2(1.15, 0.7)
	_glow.set_script(load("res://scripts/fx/flicker.gd"))
	_glow.set("base_alpha", 0.3)
	_back.add_child(_glow)
	var snow := ColorRect.new()
	snow.set_anchors_preset(Control.PRESET_FULL_RECT)
	snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/snowfall.gdshader")
	snow.material = m
	_back.add_child(snow)
	_canvas = _layer(_all)
	_canvas.draw.connect(_draw_words)
	LateArt.when("title", _start_film)
	SaveLink.meet()
	_look_elsewhere()
	fill()
	if points_to != "":
		focus = maxi(rows.find_custom(func(r: Dictionary) -> bool: return r["id"] == points_to), 0)
		points_to = ""
	ScoreScreens.open_challenge.call_deferred(get_tree())   # opened with a friend's link: says so once, over the menu


func _layer(into: Node) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	into.add_child(c)
	return c


## The film fades in over the still picture (its first moment), and our own snow and glow stop.
func _start_film() -> void:
	if not is_inside_tree() or leaving or film != null:
		return
	film = VideoStreamPlayer.new()
	film.name = "Film"
	film.stream = load(FILM)
	film.expand = true
	film.loop = true
	film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	film.modulate.a = 0.0
	_all.add_child(film)
	_all.move_child(film, _back.get_index() + 1)
	_place()
	film.play()
	if OS.has_feature("web"):                  # the page's loading screen shows the same loop: go on where it is
		var at := float(str(JavaScriptBridge.eval("window.LofiLoader ? LofiLoader.film() : 0", true)))
		if at > 0.1 and at < 11.5:
			film.stream_position = at
	var t := create_tween()
	t.tween_property(film, "modulate:a", 1.0, 0.6)
	t.tween_callback(_back.hide)


## Has he played on somewhere else (SaveLink)? A newer game is simply taken; when there are two, he chooses.
func _look_elsewhere() -> void:
	match SaveLink.look():
		"take":
			SaveLink.choose(true)
			_fill_again()
		"ask":
			if not _asked and not _busy():
				_asked = true
				SavesPage.ask(get_tree(), SaveLink.offer(), func(d: Dictionary) -> String: return _story().where(d) if _story() else "", _fill_again)


## The same words, with Continue if there is a game now. That one is chosen when it has just come; otherwise what he had chosen stays chosen.
func _fill_again() -> void:
	if leaving or rows.any(func(r: Dictionary) -> bool: return r["id"] == "back"):
		return
	var was: String = rows[focus]["id"] if focus < rows.size() else ""
	var new := not rows.any(func(r: Dictionary) -> bool: return r["id"] == "continue")
	fill()
	if not (new and Progress.has_save()):
		focus = maxi(rows.find_custom(func(r: Dictionary) -> bool: return r["id"] == was), 0)


## The words that make sense now.
func fill() -> void:
	rows.clear()
	if Judge.on:
		rows.append({"id": "judge", "text": "For judges"})
	if Progress.has_save():
		rows.append({"id": "continue", "text": "Continue"})
	rows.append({"id": "new", "text": "New Game"})
	var open := Progress.finished()
	rows.append({"id": "survival", "text": "Survival", "shut": not open})
	if open:
		LateArt.want("arena")                      # (small, and here before anybody has chosen it)
	rows.append({"id": "board", "text": "Leaderboard"})
	if ScoreScreens.account_word() != "":
		rows.append({"id": "account", "text": ScoreScreens.account_word()})
	rows.append({"id": "settings", "text": "Settings"})
	if Judge.door:                                 # (the hackathon's form holds the normal link)
		rows.append({"id": "judges", "text": "For judges"})
	focus = 0
	_sure = false


# --- where things are -------------------------------------------------------------------------------------------------

func _view() -> Vector2:
	return _canvas.get_viewport_rect().size


## The painting covers the screen: its size there and its top left corner.
func cover(s: Vector2) -> Rect2:
	var k := maxf(s.x / SIZE.x, s.y / SIZE.y)
	var shown := SIZE * k
	return Rect2(Vector2((s.x - shown.x) * 0.5, (s.y - shown.y) * LEAN), shown)


func _row_rect(i: int, s: Vector2) -> Rect2:
	var c := cover(s)
	var k := c.size.x / SIZE.x
	var first := c.position.y + FIRST * k
	var room := s.y - 34.0 - first
	var step := minf(58.0 if TouchControls.active else 50.0, room / rows.size())
	var wide := 300.0
	return Rect2(c.position.x + MIDDLE * k - wide * 0.5, first + step * i - step * 0.42, wide, step * 0.84)


# --- input ------------------------------------------------------------------------------------------------------------

func _busy() -> bool:                          # something of ours is open on top
	return leaving or coming or _covered or PauseMenu.is_open() or get_tree().root.get_children().any(func(n: Node) -> bool: return n is ScoreScreens)


func _input(event: InputEvent) -> void:
	if _busy():
		return
	InputDevice.note(event)                                # (this screen keeps the event, so the watcher would never see it)
	var n := rows.size()
	var by := MenuSteps.pressed(event).y
	if by != 0:
		_go_to(MenuSteps.along(focus, by, n))
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("attack") or event.is_action_pressed("interact"):
		choose(rows[focus]["id"])
	elif rows.any(func(r: Dictionary) -> bool: return r["id"] == "back") and (event.is_action_pressed("pause") or PauseMenu.is_back(event)):
		choose("back")
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var over := _at(event.position)
		if over >= 0:
			_go_to(over)
		return
	else:
		var at := Vector2.INF
		if event is InputEventScreenTouch and event.pressed:
			TouchControls.last_touch_ms = Time.get_ticks_msec()
			at = event.position
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
				and event.device != InputEvent.DEVICE_ID_EMULATION and Time.get_ticks_msec() - TouchControls.last_touch_ms > 800:
			at = event.position
		if at == Vector2.INF:
			return
		var hit := _at(at)
		if hit >= 0:
			_go_to(hit)
			choose(rows[hit]["id"])
	get_viewport().set_input_as_handled()


func _at(p: Vector2) -> int:
	for i in _hits.size():
		if _hits[i].has_point(p):
			return i
	return -1


func _go_to(i: int) -> void:
	if i == focus:
		return
	focus = i
	Sound.menu("ui_move")
	_lit = 0.0
	if _sure:
		_sure = false
		for r in rows:
			if r["id"] == "new":
				r["text"] = "New Game"


func choose(id: String) -> void:
	if Judge.on and id in ["new", "continue"] and Judge.here("story") < 1.0:      # (with that link the people of the village come after the menu)
		JudgePage.open_on(self).wait_for("story", id)
		return
	var shut: bool = id == "survival" and focus < rows.size() and rows[focus].get("shut", false)
	Sound.menu("ui_back" if shut else "ui_choose")
	match id:
		"continue":
			SaveLink.meet()                            # (it may have gone on in another tab)
			if Progress.restore():
				_leave(func() -> void:
					var story := _story()
					if story:
						story.carry_on())
			else:
				fill()                                 # the save makes no sense: start fresh
		"new":
			if Progress.has_save() and not _sure:
				_sure = true
				rows[focus]["text"] = "Start over?  Press again"
				return
			Progress.forget()
			DayNight.hour = DayNight.START
			var begin := Story.begin_anew.bind(get_tree())
			if PictureStory.here("intro"):                 # first the old yeti tells how it all came about
				leaving = true
				PictureStory.play(get_tree(), "intro", begin).covered.connect(queue_free)
			else:
				_leave(begin)
		"survival" when rows.any(func(r: Dictionary) -> bool: return r["id"] == "survival" and r.get("shut", false)):
			return                                     # (the line itself says why)
		"survival":                                # which of the two? The words change, the picture stays
			rows = [{"id": "canyon", "text": "The canyon"}, {"id": "hunt", "text": "The hunt"}, {"id": "back", "text": "Back"}]
			focus = 0
		"back":
			fill()
			focus = maxi(rows.find_custom(func(r: Dictionary) -> bool: return r["id"] == "survival"), 0)
		"canyon", "hunt":
			leaving = true
			get_tree().paused = false
			var tree := get_tree()
			var fade := create_tween()
			fade.tween_property(_all, "modulate", Color(0.02, 0.03, 0.05), 0.35)
			fade.tween_callback(func() -> void:
				tree.change_scene_to_file("res://scenes/survival/%s.tscn" % ("Hunt" if id == "hunt" else "Survival")))
			fade.tween_interval(0.4)
			fade.tween_property(_all, "modulate:a", 0.0, 0.5)
			fade.tween_callback(queue_free)
		"judge":
			JudgePage.open_on(self)
		"judges":
			Judge.come_over()
		"mammoth", "map":
			_lend(id)
		"board":
			ScoreScreens.open_board(get_tree())
		"account":
			ScoreScreens.open_sign_in(get_tree())
		"settings":
			PauseMenu.open(get_tree(), "settings")


## One of the stops on the judges' page.
func go_and_see(what: String) -> void:
	match what:
		"story":                                     # as everybody begins it. If there is a game already, the menu asks first whether to start over
			focus = maxi(rows.find_custom(func(r: Dictionary) -> bool: return r["id"] == "new"), 0)
			choose("new")
		"board":                                     # and back to that page
			Sound.menu("ui_choose")
			var me := get_instance_id()
			ScoreScreens.open_board(get_tree()).closed.connect(func() -> void:
				if is_instance_id_valid(me):
					_led = false)
		_:
			choose(what)


## The lent Lofi goes into the story's land: straight into the mammoth's canyon, or to the camp in the middle of the trail.
func _lend(what: String) -> void:
	var story := _story()
	if story == null:
		return
	if what == "map":
		_leave(func() -> void: Judge.lend(story, what))
		return
	leaving = true
	get_tree().paused = false
	Judge.lend(story, what)
	var gate := story.boss.gate
	gate.gone_in.connect(queue_free, CONNECT_ONE_SHOT)      # its dark sheet lies over this picture by then
	var t := 0.0
	while not gate.ready_for_him() and t < 12.0:            # (the page has seen to it that everything is here: a moment at most)
		await get_tree().process_frame
		t += get_process_delta_time()
	if gate.ready_for_him():
		gate.enter()
	else:                                                   # something never came: then he stands before the canyon, and can go in by himself
		_leave(func() -> void: pass)


func _story() -> Story:
	return get_tree().get_first_node_in_group("story") as Story


## The painting melts away and the village behind it comes to life.
func _leave(first: Callable) -> void:
	leaving = true
	get_tree().paused = false
	first.call()
	var t := create_tween()
	t.tween_interval(0.1)
	t.tween_property(_all, "modulate:a", 0.0, 0.8).set_ease(Tween.EASE_IN)
	t.tween_callback(queue_free)


# --- drawing ----------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	if not _busy():
		var by := MenuSteps.held(delta).y               # the stick, and what is held down
		if by != 0:
			_go_to(MenuSteps.along(focus, by, rows.size()))
	_lit = minf(_lit + delta * 7.0, 1.0)
	if _covered:
		_look -= delta
		if _look <= 0.0:
			_look = 0.1
			_covered = str(JavaScriptBridge.eval("window.LofiLoader ? LofiLoader.covers() : ''", true)) == "yes"
	if not _led and not _busy():
		_led = true
		JudgePage.open_on(self)
	if not leaving and not get_tree().paused:
		get_tree().paused = true                       # the menu closed and let the game go on: not yet
	_aside = move_toward(_aside, 1.0 if not _led or _busy() and not leaving and not coming and not _covered else 0.0, delta * 7.0)
	_ask -= delta
	if _ask <= 0.0:                                    # he may have signed in just now, or the page only now remembers him
		_ask = 0.25
		if not leaving and not coming and not PauseMenu.is_open() and not get_tree().root.get_children().any(func(n: Node) -> bool: return n is ScoreScreens):
			_look_elsewhere()
		for r in rows:
			if r["id"] == "account":
				r["text"] = ScoreScreens.account_word()
	# Nobody sees the village behind the painting, so it isn't drawn (half the work of a frame on a phone). Its first frames
	# are: they make its shaders ready while the page still shows the loading picture (boot.gd).
	_drawn += 1
	var behind := get_tree().current_scene as CanvasItem
	if behind:
		behind.visible = leaving or coming or _drawn < 40
	_place()
	_canvas.queue_redraw()
	if _back.visible:
		_back.queue_redraw()


func _place() -> void:
	var c := cover(_view())
	_glow.position = c.position + FIRE * c.size.x / SIZE.x
	if film:
		film.position = c.position
		film.size = c.size


func _draw_words() -> void:
	var s := _view()
	_hits.clear()
	var there := clampf(_t * 1.6 - 0.2, 0.0, 1.0) * (1.0 - _aside)      # the words come a moment after the painting
	for i in rows.size():
		var r := _row_rect(i, s)
		_hits.append(r)
		var on := i == focus
		if on:
			_plate(r.grow_individual(2, 2, 2, 2), Color(GOLD, 0.95 * _lit * there))
			_plate(r, Color(1, 1, 1, _lit * there))
			for side in [-1.0, 1.0]:
				var b := 10.0
				var at := r.get_center() + Vector2(side * (r.size.x * 0.5 - 26.0), 0)
				_canvas.draw_texture_rect(_tex["bullet"], Rect2(at - Vector2.ONE * b * 0.5, Vector2.ONE * b), false, Color(1, 1, 1, _lit * there))
		var fs := roundi(minf(r.size.y * 0.66, 30.0))
		var shut: bool = rows[i].get("shut", false)
		var words: String = rows[i]["text"] if not (shut and on) else "Opens after the story"
		if words.length() > 14:
			fs = roundi(fs * 0.82)
		var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p := Vector2(r.get_center().x - wide * 0.5, r.get_center().y + fs * 0.33)
		_canvas.draw_string_outline(_font, p, words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(SHADE, SHADE.a * there * (0.0 if on else 1.0)))
		_canvas.draw_string(_font, p, words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(CREAM if shut else (GOLD if on else CREAM), there * (0.5 if shut else 1.0)))


func _plate(r: Rect2, tint: Color) -> void:
	draw_plate(_canvas, _tex["plate_cap_l"], _tex["plate_mid"], _tex["plate_cap_r"], r, tint)


## The kit's slanted plate, any width. (The pieces' own edges are see-through for a few px: those are left out, or seams show.)
static func draw_plate(on: CanvasItem, l: Texture2D, m: Texture2D, e: Texture2D, r: Rect2, tint: Color) -> void:
	const IN := 5.0
	var cap := roundf(r.size.y * (84.0 - IN) / 162.0)
	on.draw_texture_rect_region(m, Rect2(r.position + Vector2(cap, 0), Vector2(r.size.x - cap * 2, r.size.y)), Rect2(IN, 0, m.get_width() - IN * 2, m.get_height()), tint)
	on.draw_texture_rect_region(l, Rect2(r.position, Vector2(cap, r.size.y)), Rect2(0, 0, l.get_width() - IN, l.get_height()), tint)
	on.draw_texture_rect_region(e, Rect2(r.position + Vector2(r.size.x - cap, 0), Vector2(cap, r.size.y)), Rect2(IN, 0, e.get_width() - IN, e.get_height()), tint)
