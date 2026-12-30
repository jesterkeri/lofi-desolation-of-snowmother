class_name TouchControls
extends CanvasLayer
## On-screen controls for phones and tablets. Left side: a move stick that appears under the thumb wherever it lands and moves in screen directions, like
## a controller's left stick. Right side: Attack (big), Roll, Flash step, Sprint and, next to someone who talks, Talk. Dragging from the Attack button, or
## from any free spot on the right, is the aim stick: it turns Lofi while he runs, like the right stick, and the next swing goes that way. Everything
## presses the same input actions as a controller, so Lofi's own code does not need to know it is on a phone. Only on a phone or tablet: never on a PC,
## touch screen or not. Hidden during talks and once a key or controller is used. Where each control sits and its size come from TouchLayout, which the
## player changes in the control editor. While the game is paused the controls step aside.

static var active := false              ## the touch controls are in use (TalkSpot shows "Talk" instead of "E  Talk")
static var last_touch_ms := -100000     ## when a finger last touched (browsers can add mouse events after a tap)

const MOVE_ACTIONS := ["move_left", "move_right", "move_up", "move_down"]
const AIM_ACTIONS := ["aim_left", "aim_right", "aim_up", "aim_down"]
const PRESS := {"attack": "attack", "roll": "roll", "dash": "flash_step", "sprint": "sprint_toggle", "vine": "vine", "tornado": "tornado", "golem": "golem", "flask": "flask", "talk": "interact"}
const INK := Color(0.05, 0.06, 0.08, 0.42)
const LINE := Color(0.93, 0.95, 0.98, 0.6)
const GREEN := Color("4fd688")          ## Lofi's blade green (the attack, like the talk box accent)
const ICE := Color("7fe3f0")            ## ice cyan (aiming)

@export var stick_radius := 92.0        ## how far the knob travels from the stick's centre (px on the 720-high screen)
@export var knob_radius := 38.0
@export var follow := 0.62              ## the thumb is at the stick's edge after this share of its radius, and from there the stick comes along: so turning round is a short way too
@export var dead := 0.2                 ## share of that way that does nothing (11 px on the 720-high screen; until 30 Dec it was 31) ...
@export var dead_keep := 0.1            ## ... and less than this lets go of the stick again
@export var dead_aim := 0.3             ## the same for the aim stick, which nobody should push by accident
@export var attack_aim_start := 40.0    ## px a finger must slide from where it came down on the Attack button before it aims

const SHOW_ON_MOBILE := true            ## false hides the buttons everywhere

var shown := false
var mobile := false                     ## a phone or tablet: the only place the buttons show
var _pad: Control
var _touches := {}                      ## finger index -> {kind, origin, pos}
var _move_on := false
var _aim_on := false

static var _instance: TouchControls


## One set of controls for the whole game, kept across level changes.
static func ensure(tree: SceneTree) -> void:
	if is_instance_valid(_instance):
		return
	_instance = TouchControls.new()
	_instance.name = "TouchControls"
	tree.root.add_child.call_deferred(_instance)


static func instance() -> TouchControls:
	return _instance if is_instance_valid(_instance) else null


## Phone or tablet? The web build knows the browser's system from its user agent (web_android, web_ios); iPads that
## call themselves Macs give themselves away with touch points (a Mac has none). Windows, Linux and Mac browsers are
## PCs, touch screen or not.
static func is_mobile_device() -> bool:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if OS.has_feature("web"):
		# (as a word: a true from the page arrives as the number 1, and comparing that with true is an error here)
		return str(JavaScriptBridge.eval("/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1 ? 'yes' : ''", true)) == "yes"
	return false


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pad = Control.new()
	_pad.name = "Pad"
	_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.draw.connect(_draw_pad)
	_pad.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # the HUD kit's buttons are drawn large, shown small
	add_child(_pad)
	mobile = SHOW_ON_MOBILE and is_mobile_device()
	_set_shown(mobile)


func _exit_tree() -> void:
	_release_everything()
	if _instance == self:
		active = false


func _set_shown(on: bool) -> void:
	if on == shown:
		return
	shown = on
	active = on
	if not on:
		_release_everything()
	for n in get_tree().get_nodes_in_group("keyboard_hint"):
		(n as CanvasItem).visible = not on       # the keyboard help line means nothing on a phone
	_pad.queue_redraw()


func _process(_delta: float) -> void:
	if not shown:
		return
	for n in get_tree().get_nodes_in_group("keyboard_hint"):
		(n as CanvasItem).visible = false        # a new level brings its keyboard help line back
	if (DialogueBox.active or MammothScene.playing) and not _touches.is_empty():
		_release_everything()                    # a talk opened: let go (a tap moves the talk on, as a click)
	_pad.visible = not DialogueBox.active and not MammothScene.playing
	_pad.queue_redraw()


func _input(event: InputEvent) -> void:
	if get_tree().paused:
		if not _touches.is_empty():
			_release_everything()                # the pause menu or the control editor has the screen
		return
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) and not mobile:
		last_touch_ms = Time.get_ticks_msec()
		return                                   # a touch screen on a PC: no buttons, the mouse and keys play
	if event is InputEventScreenTouch:
		last_touch_ms = Time.get_ticks_msec()
		_set_shown(true)                         # back after a keyboard or controller hid them
		if DialogueBox.active:
			return
		var t := event as InputEventScreenTouch
		if t.pressed:
			_finger_down(t.index, t.position)
		else:
			_finger_up(t.index)
	elif event is InputEventScreenDrag:
		last_touch_ms = Time.get_ticks_msec()
		var d := event as InputEventScreenDrag
		if _touches.has(d.index):
			_finger_move(d.index, d.position)
	elif shown and event is InputEventKey and event.pressed and not event.echo:
		_set_shown(false)
	elif shown and (event is InputEventJoypadButton and event.pressed):
		_set_shown(false)
	elif shown and event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if Time.get_ticks_msec() - last_touch_ms > 800 and (event as InputEventMouseMotion).relative.length() > 6.0:
			_set_shown(false)                    # a mouse plugged into a tablet


# --- Layout ----------------------------------------------------------------------------------

func _screen() -> Vector2:
	return get_viewport().get_visible_rect().size


## The buttons: name -> [centre, radius], in screen px (the screen is 720 high; wider phones show more width), from
## the player's layout (TouchLayout). The pause button sits left of the minimap and is not moved by the editor.
func buttons() -> Dictionary:
	var s := _screen()
	var b := {}
	for k in (["attack", "roll", "dash", "sprint"] if InputDevice.has_roll() else ["attack", "dash", "sprint"]):
		b[k] = [TouchLayout.centre(k, s), TouchLayout.radius(k)]
	if Vines.known():                              # (in survival too: until 25 Dec a phone had them in the story only)
		b["vine"] = [TouchLayout.centre("vine", s), TouchLayout.radius("vine")]
	if Tornado.known():
		b["tornado"] = [TouchLayout.centre("tornado", s), TouchLayout.radius("tornado")]
	if Golem.known():
		b["golem"] = [TouchLayout.centre("golem", s), TouchLayout.radius("golem")]
	if Lofi.flasks_full > 0:
		b["flask"] = [TouchLayout.centre("flask", s), TouchLayout.radius("flask")]
	if _talk_near():
		b["talk"] = [TouchLayout.centre("talk", s), TouchLayout.radius("talk")]
	if PauseMenu.live:
		b["pause"] = [pause_spot(s), PAUSE_R]
	return b


const PAUSE_R := 24.0


static func pause_spot(s: Vector2) -> Vector2:
	return Vector2(s.x - 22.0 - 112.0 - 44.0, 52.0)     # left of the phone HUD's minimap (StoryHud._layout)


## The thumbstick's size (the player's layout scales it; the aim stick and an aiming slide keep the plain size).
func _stick_r(kind := "move") -> float:
	return stick_radius * TouchLayout.scale_of("move") if kind == "move" else stick_radius


func _talk_near() -> bool:
	for t in get_tree().get_nodes_in_group("talk_spot"):
		if t.get("near"):
			return true
	return false


# --- Fingers ---------------------------------------------------------------------------------

func _finger_down(index: int, pos: Vector2) -> void:
	var kind := ""
	var origin := pos
	var b := buttons()
	var least := 1.2
	for k in b:                                  # the button it is nearest to, by their sizes
		var off := pos.distance_to(b[k][0]) / float(b[k][1])
		if off <= least:
			least = off
			kind = k
			origin = b[k][0]
	if kind == "" and pos.distance_to(b["attack"][0]) <= float(b["attack"][1]) * 1.55:
		kind = "attack"                          # just beside it, on nothing else: in a fight nobody looks at their thumb
		origin = b["attack"][0]
	if kind == "pause":
		PauseMenu.open(get_tree())
		return
	if kind == "" and MapPage.here(get_tree()) and PauseMenu.live and StoryHud.phone_map(_screen()).has_point(pos):
		PauseMenu.open(get_tree(), "map")        # a tap on the small map: the big one
		return
	if kind == "":
		var s := _screen()
		var stick_side := pos.x < s.x * 0.45 if TouchLayout.stick_on_left(s) else pos.x > s.x * 0.55
		kind = "move" if stick_side else "aim"
		origin = pos                             # its middle is under the thumb, also right at the edge of the screen: landing there is no push (until 30 Dec it was one)
	for f in _touches.values():
		if f["kind"] == kind:
			return                               # that control already has a finger on it
	_touches[index] = {"kind": kind, "origin": origin, "pos": pos, "from": pos}
	if PRESS.has(kind):
		Input.action_press(PRESS[kind])
	_apply()


func _finger_move(index: int, pos: Vector2) -> void:
	var f: Dictionary = _touches[index]
	f["pos"] = pos
	if f["kind"] == "move" or f["kind"] == "aim":
		var off: Vector2 = pos - f["origin"]
		var r := _stick_r(f["kind"]) * follow
		if off.length() > r:
			f["origin"] = pos - off.normalized() * r   # the stick follows a thumb that runs past its edge
	_apply()


func _finger_up(index: int) -> void:
	if not _touches.has(index):
		return
	var kind: String = _touches[index]["kind"]
	_touches.erase(index)
	if PRESS.has(kind):
		Input.action_release(PRESS[kind])
	_apply()


func _release_everything() -> void:
	for f in _touches.values():
		if PRESS.has(f["kind"]):
			Input.action_release(PRESS[f["kind"]])
	_touches.clear()
	_apply()


## The sticks' push, 0..1 long, screen directions (y down).
func stick(kind: String) -> Vector2:
	for f in _touches.values():
		if f["kind"] == kind:
			if kind == "attack":
				# a tap swings where he is pushed, wherever on the button it lands; only a slide aims. (Until 30 Dec it was measured from the button's middle: a tap on its
				# left half sent the blow to the left. The first review from outside found it.)
				var slid: Vector2 = f["pos"] - f["from"]
				return (slid / _stick_r(kind)).limit_length(1.0) if slid.length() >= attack_aim_start else Vector2.ZERO
			var v := ((f["pos"] - f["origin"]) as Vector2 / (_stick_r(kind) * follow)).limit_length(1.0)
			var least := dead_aim if kind == "aim" else (dead_keep if _move_on else dead)
			return v if v.length() >= least else Vector2.ZERO
	return Vector2.ZERO


func _apply() -> void:
	_move_on = _drive(MOVE_ACTIONS, stick("move").normalized(), _move_on)      # (any push runs at full pace: he only has to know which way)
	var aim := stick("aim")
	if aim == Vector2.ZERO:
		aim = stick("attack")
	_aim_on = _drive(AIM_ACTIONS, aim, _aim_on)
	_pad.queue_redraw()


## Press the four actions of a stick to match its push (only touching them while the stick is in use, so keys and
## controllers keep working on a laptop with a touch screen). Returns whether the stick is pushed.
func _drive(actions: Array, v: Vector2, was_on: bool) -> bool:
	var on := v != Vector2.ZERO
	if not on and not was_on:
		return false
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for i in 4:
		if parts[i] > 0.0:
			Input.action_press(actions[i], parts[i])
		else:
			Input.action_release(actions[i])
	return on


# --- Drawing ---------------------------------------------------------------------------------

func _draw_pad() -> void:
	if not shown:
		return
	var s := _screen()
	if s.y > s.x * 1.05:
		_pad.draw_rect(Rect2(Vector2.ZERO, s), Color(0.03, 0.035, 0.05, 0.82))
		var font := ThemeDB.fallback_font
		var msg := "Turn your phone sideways to play"
		var size := int(s.x / 17.0)               # about the screen's width, readable on a phone held upright
		var w := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		_pad.draw_string(font, Vector2((s.x - w) * 0.5, s.y * 0.5), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1, 0.9))
		return
	if get_tree().paused:
		return                                   # the pause menu / control editor draws over the game
	var held := {}
	for f in _touches.values():
		held[f["kind"]] = f
	if StoryHud.live:
		_draw_kit(held, s)
		return
	# the move stick: under the thumb, or a faint ring where it usually goes
	if held.has("move"):
		_stick_at(held["move"]["origin"], stick("move"), LINE)
	else:
		_pad.draw_arc(TouchLayout.centre("move", s), _stick_r(), 0, TAU, 48, Color(LINE, 0.22), 2.0, true)
		_pad.draw_circle(TouchLayout.centre("move", s), knob_radius, Color(INK, 0.18))
	if held.has("aim"):
		_stick_at(held["aim"]["origin"], stick("aim"), ICE)
	var lofi := get_tree().get_first_node_in_group("player")
	var sprinting: bool = lofi != null and bool(lofi.get("sprinting"))
	var b := buttons()
	for k in b:
		if k == "pause":
			continue                             # (only with the kit look)
		var c: Vector2 = b[k][0]
		var r: float = b[k][1]
		var lit: bool = held.has(k) or (k == "sprint" and sprinting)
		var tint := GREEN if k == "attack" else (ICE if k == "talk" else LINE)
		_pad.draw_circle(c, r, Color(tint, 0.35) if lit else INK)
		_pad.draw_arc(c, r, 0, TAU, 56, Color(tint, 0.9 if lit else 0.65), 3.0, true)
		_icon(k, c, r, Color(1, 1, 1, 0.92) if lit else Color(tint, 0.95))
	# sliding off Attack aims the swing: show where
	var atk := stick("attack")
	if held.has("attack") and atk != Vector2.ZERO:
		var c0: Vector2 = b["attack"][0]
		_pad.draw_line(c0, c0 + atk * (stick_radius + 20.0), Color(ICE, 0.8), 4.0, true)
		_pad.draw_circle(c0 + atk * (stick_radius + 20.0), 12.0, Color(ICE, 0.85))


func _stick_at(origin: Vector2, v: Vector2, tint: Color) -> void:
	_pad.draw_circle(origin, stick_radius, Color(INK, 0.3))
	_pad.draw_arc(origin, stick_radius, 0, TAU, 56, Color(tint, 0.55), 3.0, true)
	_pad.draw_circle(origin + v * stick_radius, knob_radius, Color(tint, 0.55))
	_pad.draw_arc(origin + v * stick_radius, knob_radius, 0, TAU, 40, Color(tint, 0.9), 2.0, true)


## The HUD kit's look: the thumbstick as a bone ring with a stone knob,
## the buttons as dark discs (the attack one with the red rim, a darker disc while pressed) with the kit's white icons.
static var _kit := {}
const KIT_ICONS := {"attack": "icon_slash", "roll": "icon_roll", "dash": "icon_dash", "sprint": "icon_sprint", "vine": "icon_vine", "tornado": "icon_tornado", "golem": "icon_golem", "flask": "icon_flask", "talk": "icon_talk", "pause": "icon_pause"}


static func _kit_tex(n: String) -> Texture2D:
	if not _kit.has(n):
		if n == "icon_vine" and not ResourceLoader.exists("res://art/ui/hud/kit/icon_vine.png"):
			return _kit_tex("bullet")            # (its icon is still being drawn; the vines are switched off until then)
		_kit[n] = load("res://art/ui/hud/kit/%s.png" % n)
	return _kit[n]


func _draw_kit(held: Dictionary, s: Vector2) -> void:
	var a := TouchLayout.opacity
	var origin := TouchLayout.centre("move", s)
	var v := Vector2.ZERO
	if held.has("move"):
		origin = held["move"]["origin"]
		v = stick("move")
	var idle := 0.75 if held.has("move") else 0.45
	draw_kit_stick(_pad, origin, v, _stick_r(), TouchLayout.KNOB_R * TouchLayout.scale_of("move"), idle * a)
	var lofi := get_tree().get_first_node_in_group("player")
	var sprinting: bool = lofi != null and bool(lofi.get("sprinting"))
	var b := buttons()
	for k in b:
		var lit: bool = held.has(k) or (k == "sprint" and sprinting)
		draw_kit_button(_pad, k, b[k][0], b[k][1], lit, a if k != "pause" else 1.0, StoryHud.HERE if k == "golem" and Golem.one(get_tree()) else Color.WHITE)
		if k == "vine" and lofi and float(lofi.call("vines_ready")) < 1.0:
			StoryHud.draw_wait(_pad, b[k][0], b[k][1], float(lofi.call("vines_ready")))
		if k == "tornado" and lofi and float(lofi.call("tornado_ready")) < 1.0:
			StoryHud.draw_wait(_pad, b[k][0], b[k][1], float(lofi.call("tornado_ready")))
		if k == "golem" and lofi is Lofi:
			if (lofi as Lofi).golem_ready() < 1.0:
				StoryHud.draw_wait(_pad, b[k][0], b[k][1], (lofi as Lofi).golem_ready())
			if (lofi as Lofi).golem_about():
				StoryHud.draw_life(_pad, b[k][0], float(b[k][1]) * 1.02, (lofi as Lofi).golem_share())
		if k in ["roll", "dash"] and lofi is Lofi:                    # not enough stamina for it just now
			var has: float = (lofi as Lofi).stamina / ((lofi as Lofi).tuning.roll_stamina if k == "roll" else (lofi as Lofi).tuning.flash_stamina)
			if has < 1.0:
				StoryHud.draw_wait(_pad, b[k][0], b[k][1], has)
		if k == "sprint" and lofi is Lofi and (lofi as Lofi).winded:
			StoryHud.draw_wait(_pad, b[k][0], b[k][1], minf((lofi as Lofi).stamina / (lofi as Lofi).tuning.stamina_again, 1.0))
		if k == "flask" and lofi:
			if int(lofi.get("flasks")) <= 0:
				StoryHud.draw_wait(_pad, b[k][0], b[k][1], 0.0)
			StoryHud.draw_count(_pad, load(StoryHud.FONT), Rect2(b[k][0] - Vector2.ONE * float(b[k][1]), Vector2.ONE * float(b[k][1]) * 2.0), int(lofi.get("flasks")), a)
	var atk := stick("attack")
	if held.has("attack") and atk != Vector2.ZERO:
		var c0: Vector2 = b["attack"][0]
		_pad.draw_line(c0, c0 + atk * (stick_radius + 20.0), Color(1, 1, 1, 0.7 * a), 4.0, true)


## The kit thumbstick: bone ring and stone knob (also drawn by the control editor).
static func draw_kit_stick(canvas: CanvasItem, origin: Vector2, v: Vector2, r: float, knob_r: float, alpha: float) -> void:
	canvas.draw_texture_rect(_kit_tex("ring_bone"), Rect2(origin - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(1, 1, 1, alpha))
	var kc := origin + v * r
	canvas.draw_texture_rect(_kit_tex("stick_knob"), Rect2(kc - Vector2.ONE * knob_r, Vector2.ONE * knob_r * 2.0), false,
		Color(1, 1, 1, minf(alpha + 0.2, 1.0)))


## One kit button: dark disc (the attack one with the red rim, a darker disc while pressed) and its white icon.
## tint: of its icon (his golem's is green while he is there, as on the computer).
static func draw_kit_button(canvas: CanvasItem, k: String, c: Vector2, radius: float, lit: bool, alpha: float, tint := Color.WHITE) -> void:
	var r := radius * 1.06
	var disc := "button_attack" if k == "attack" else ("button_pressed" if lit else "button")
	var shade := 0.8 if lit and k == "attack" else 1.0
	canvas.draw_texture_rect(_kit_tex(disc), Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(shade, shade, shade, alpha))
	var icon := _kit_tex(KIT_ICONS[k])
	var asp := float(icon.get_width()) / float(icon.get_height())
	var size := 1.1 if k != "pause" else 0.8
	var iw := r * size if asp >= 1.0 else r * size * asp
	var ih := iw / asp
	canvas.draw_texture_rect(icon, Rect2(c - Vector2(iw, ih) * 0.5, Vector2(iw, ih)), false, Color(tint, alpha))


## Plain drawn symbols: a blade, a double chevron (dash), speed lines (sprint), a speech bubble (talk).
func _icon(kind: String, c: Vector2, r: float, col: Color) -> void:
	var u := r / 50.0
	match kind:
		"attack":
			_pad.draw_line(c + Vector2(-22, 22) * u, c + Vector2(26, -26) * u, col, 6.0 * u, true)       # blade
			_pad.draw_line(c + Vector2(-30, 8) * u, c + Vector2(-8, 30) * u, col, 5.0 * u, true)         # guard
			_pad.draw_line(c + Vector2(-20, 20) * u, c + Vector2(-34, 34) * u, col, 7.0 * u, true)       # grip
		"dash":
			for dx in [-12.0, 8.0]:
				_pad.draw_polyline(PackedVector2Array([c + Vector2(dx - 10, -16) * u, c + Vector2(dx + 6, 0) * u, c + Vector2(dx - 10, 16) * u]), col, 5.0 * u, true)
		"sprint":
			# an arrow with speed lines trailing behind it
			_pad.draw_line(c + Vector2(-4, 0) * u, c + Vector2(20, 0) * u, col, 5.0 * u, true)
			_pad.draw_polyline(PackedVector2Array([c + Vector2(10, -10) * u, c + Vector2(21, 0) * u, c + Vector2(10, 10) * u]), col, 5.0 * u, true)
			for i in 2:
				var y := -9.0 + i * 18.0
				_pad.draw_line(c + Vector2(-22, y) * u, c + Vector2(-8, y) * u, col, 3.5 * u, true)
		"talk":
			_pad.draw_arc(c + Vector2(0, -4) * u, 22.0 * u, 0, TAU, 32, col, 4.0 * u, true)
			_pad.draw_polyline(PackedVector2Array([c + Vector2(-10, 14) * u, c + Vector2(-16, 26) * u, c + Vector2(2, 17) * u]), col, 4.0 * u, true)
