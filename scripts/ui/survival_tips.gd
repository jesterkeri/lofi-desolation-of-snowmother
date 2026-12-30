class_name SurvivalTips
extends Control
## Three short tips in a player's first survival run: attack, roll, flash step. One at a time, low in the middle where no thumb
## and no HUD piece is, with the key of whatever they play with. A tip goes away when they do it, or after a while, and what
## they have seen or done never comes again (kept in the browser's storage like the save).
## Made from the HUD kit's plates, like every prompt. GameHud puts it in and starts it with the first wave.

const FILE := "user://tips.json"
const TIPS := [                                    # id, the words with a key, the words for phones
	["attack", "Attack. Keep pressing for five hits", "Tap the big button to attack. Keep tapping"],
	["roll", "Roll away when an enemy winds up", "Roll away when an enemy winds up"],
	["flash", "Flash step, straight through enemies", "Flash step, straight through enemies"],
]
## The judges' link puts somebody into the middle of the game who has bought nothing by himself: he is told of what the lent Lofi has, too (Judge).
const LENT := [
	["tornado", "Tornado. It runs after them and lifts them up", "Tornado. It runs after them and lifts them up"],
	["vine", "Vines. They hold whoever they reach", "Vines. They hold whoever they reach"],
	["golem", "Hrungnir, the stone golem. He fights beside you", "Hrungnir, the stone golem. He fights beside you"],
	["flask", "Drink when you are hurt. You can run meanwhile", "Drink when you are hurt. You can run meanwhile"],
]
const TIMES := {"attack": 3, "roll": 1, "flash": 1, "tornado": 1, "vine": 1, "golem": 1, "flask": 1}   ## how often they have to do it
const SHOW := 11.0                                 ## seconds a tip waits for that
const LEAST := 2.2                                 ## and stays at least, so it can be read
const PAUSE := 1.2

static var file := FILE                            ## tests write somewhere else

var tip := ""                                      ## the one on screen, "" = none
var seen := {}
var _done := {}                                    ## id -> times done in this run
var _t := 0.0
var _wait := 0.0
var _on := false
var _lofi: Lofi
var _alpha := 0.0
var _font: Font
var _tex := {}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _ready() -> void:
	_font = load(StoryHud.FONT)
	for n in ["plate_cap_l", "plate_mid", "plate_cap_r"]:
		_tex[n] = load(StoryHud.KIT + n + ".png")
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	if d is Array:
		for id: Variant in d:
			seen[str(id)] = true


func bind(lofi: Lofi) -> void:
	_lofi = lofi
	lofi.drank.connect(_did.bind("flask"))
	lofi.attacked.connect(_did.bind("attack"))
	lofi.rolled.connect(_did.bind("roll"))
	lofi.flash_stepped.connect(_did.bind("flash"))


func start() -> void:
	_on = true
	_wait = 1.6                                    # "Wave 1" first


func stop() -> void:
	_on = false
	tip = ""
	_alpha = 0.0                                   # at once: the game is paused behind the end card, so nothing would fade
	queue_redraw()


func _did(id: String) -> void:
	_done[id] = int(_done.get(id, 0)) + 1


## What there is to tell, in this order.
static func rows() -> Array:
	return TIPS if not Judge.on else TIPS + LENT.filter(func(r: Array) -> bool: return (r[0] != "flask" or Lofi.flasks_full > 0) and (r[0] != "golem" or Golem.known()))


func _enough(id: String) -> bool:
	return int(_done.get(id, 0)) >= int(TIMES[id])


func _process(delta: float) -> void:
	if is_instance_valid(_lofi) and _lofi.state in [Lofi.State.TORNADO, Lofi.State.VINE]:
		_done["tornado" if _lofi.state == Lofi.State.TORNADO else ("golem" if _lofi._calls else "vine")] = 1
	if tip != "":
		_t += delta
		if _t >= SHOW or _t >= LEAST and _enough(tip):
			_remember(tip)
			tip = ""
			_wait = PAUSE
	elif _on:
		_wait -= delta
		if _wait <= 0.0:
			_next()
	_alpha = move_toward(_alpha, 1.0 if tip != "" else 0.0, delta * 5.0)
	queue_redraw()


func _next() -> void:
	for row: Array in rows():
		var id: String = row[0]
		if seen.has(id):
			continue
		if _enough(id):
			_remember(id)                          # found out alone
			continue
		if id == "roll" and not InputDevice.has_roll():
			continue
		tip = id
		_t = 0.0
		return
	_on = false


func _remember(id: String) -> void:
	seen[id] = true
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(seen.keys()))


## The words and the key in front of them ("" on phones: their buttons show pictures).
static func words(id: String) -> PackedStringArray:
	var key := "" if InputDevice.scheme() == "touch" else InputDevice.key_name(id)
	for row: Array in TIPS + LENT:
		if row[0] == id:
			return PackedStringArray([key, row[2] if key == "" else row[1]])
	return PackedStringArray(["", ""])


var _last := PackedStringArray(["", ""])


func _draw() -> void:
	if _alpha <= 0.0:
		return
	if tip != "":
		_last = words(tip)
	var s := size
	var key := _last[0]
	var tw := _font.get_string_size(_last[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var kw := maxf(_font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 20.0, 32.0) if key != "" else 0.0
	var w := tw + (kw + 14.0 if key != "" else 0.0) + 60.0
	var r := Rect2((s.x - w) * 0.5, s.y - 172.0, w, 44.0)
	var ink := Color(1, 1, 1, _alpha)
	_plate(r, ink)
	var x := r.position.x + 30.0
	if key != "":
		var k := Rect2(x, r.get_center().y - 14.0, kw, 28.0)
		_plate(k.grow(1.5), Color(PauseMenu.GOLD, 0.95 * _alpha))
		_plate(k, ink)
		draw_string(_font, Vector2(x, k.get_center().y + 6.0), key, HORIZONTAL_ALIGNMENT_CENTER, kw, 17, Color(PauseMenu.GOLD, _alpha))
		x += kw + 14.0
	draw_string(_font, Vector2(x, r.get_center().y + 7.5), _last[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(PauseMenu.CREAM, _alpha))


func _plate(r: Rect2, tint: Color) -> void:
	TitleScreen.draw_plate(self, _tex["plate_cap_l"], _tex["plate_mid"], _tex["plate_cap_r"], r, tint)
