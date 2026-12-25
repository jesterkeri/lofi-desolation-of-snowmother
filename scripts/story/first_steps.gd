class_name FirstSteps
extends CanvasLayer
## Shows somebody who has never played what to do (23 Dec, after a first-time player's game), the way LEVELS.md
## wants the opening: run, up to the training yard, the straw dummy that only falls to all five blows, then the roll, the flash step,
## the gate that Ullr froze shut behind him, and off after him. Later, once each: what a growl means, and what a fire is for.
## One line at a time, low in the middle where no thumb and no HUD piece is, with the button of whatever he plays with; it goes when he
## has done it. Wherever he is to go inside the village a dim blue light lies on the whole way there (way_light.gd; the ways: data/story/routes.json,
## tools/make_routes.gd). Once he is on the road out of the village nothing shows him the way any more: there are the map and the tracks.
## What was learned never comes again (kept like the save). What the story asks of him in the village does, in every new game: up to the training
## ground, back to the chief, to the sick child, to the merchant and out after Ullr (village_path.gd); it stands among the lessons, with a line and the light.

const FILE := "user://first_steps.json"
const ROUTES := "res://data/story/routes.json"
const DUMMY := Vector2(3462, 134)
const LIGHT := preload("res://scripts/fx/way_light.gd")
const ROAD := Vector2(4960, 880)                   ## right of this and below it he is out on the snowfield
const STREET := Vector2(2950, 1350)                ## ... and right of this and below it on the village street: there nobody is shown the way back
const ICE := Vector2(4885, -2120)                  ## over the frozen gate
const BEFORE_IT := Vector2(4870, -1690)            ## where he stands to smash it
const YARD := ["run", "yard", "attack", "roll", "flash", "gate", "road"]      ## one after another
const PATH := ["chief", "child", "merchant", "leave"]      ## where the story sends him (VillagePath)
const WHO := {"chief": VillagePath.ELDER, "child": VillagePath.CHILD, "merchant": VillagePath.MERCHANT}
## the ways there; of two, the one he is nearer to
const WAYS := {"yard": ["to_the_yard"], "chief": ["to_the_chief"], "child": ["to_the_child"], "merchant": ["to_the_merchant"], "gate": ["to_the_gate"], "leave": ["from_the_merchant", "to_the_road"]}
## id -> [the button, words with a button, words on a phone (its buttons show pictures)]
const WORDS := {
	"run": ["move", "Run", "Put your left thumb down and run"],
	"yard": ["", "Follow the blue light up to the training ground", "Follow the blue light up to the training ground"],
	"chief": ["", "Go back down to the chief. He waits by his fire", "Go back down to the chief. He waits by his fire"],
	"child": ["", "Look in on the sick little one beside the chief's hut", "Look in on the sick little one beside the chief's hut"],
	"merchant": ["", "The merchant has something for you. Follow the light down the street", "The merchant has something for you. Follow the light down the street"],
	"leave": ["", "The road out is at the end of the street. Follow Ullr's tracks", "The road out is at the end of the street. Follow Ullr's tracks"],
	"attack": ["attack", "Strike the straw dummy. Keep pressing for all five blows", "Tap the big button to strike the dummy. Keep tapping for all five blows"],
	"roll": ["roll", "Roll away from a blow", "Roll away from a blow"],
	"flash": ["flash", "Flash step, right through an enemy", "Flash step, right through an enemy"],
	"gate": ["attack", "Ullr froze the village gate shut behind him. Smash the ice", "Ullr froze the village gate shut behind him. Smash the ice"],
	"road": ["", "The way is open. Follow Ullr's tracks", "The way is open. Follow Ullr's tracks"],
	"growl": ["roll", "When a wolf growls it is about to leap. Roll away, then strike", "When a wolf growls it is about to leap. Roll away, then strike"],
	"flask": ["flask", "You are hurt. Drink from your flask, you can run while you do it", "You are hurt. Drink from your flask, you can run while you do it"],
	"level": ["", "You have enough mork to level up. Go back to a fire", "You have enough mork to level up. Go back to a fire"],
	"fire": ["talk", "Light the fire and rest. It heals you and saves the game", "Light the fire and rest. It heals you and saves the game"],
}
const LEAST := 1.6                                 ## seconds a line stays at least

static var live := true
static var file := FILE                            ## tests write somewhere else

var now := ""                                      ## the line on screen, "" = none
var seen := {}
var _story: Story
var _lofi: Lofi
var _routes := {}
var _t := 0.0
var _ran := 0.0
var _was := Vector2.INF
var _did := {}                                     ## what he has done since the line came: "attack", "roll", "flash", "toppled"
var _alpha := 0.0
var _clock := 0.0
var _canvas: Control
var _font: Font
var _tex := {}
var _light: Node2D                                 ## the blue light in the world


static func over() -> bool:
	return FileAccess.file_exists(file) and (JSON.parse_string(FileAccess.get_file_as_string(file)) as Array).has("road")


func _init() -> void:
	name = "FirstSteps"
	add_to_group("first_steps")
	layer = 19                                     # over the world and the night, under the HUD


func setup(story: Story) -> void:
	_story = story
	_lofi = story.lofi
	read()
	if FileAccess.file_exists(ROUTES):
		var r: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROUTES))
		for k: String in r:
			_routes[k] = PackedVector2Array((r[k] as Array).map(func(p: Array) -> Vector2: return Vector2(p[0], p[1])))
	_font = load(StoryHud.FONT)
	for n in ["plate_cap_l", "plate_mid", "plate_cap_r"]:
		_tex[n] = load(StoryHud.KIT + n + ".png")
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	_light = LIGHT.new()
	_light.lofi = _lofi
	_story.world.add_child.call_deferred(_light)
	_lofi.attacked.connect(func() -> void: _did["attack"] = int(_did.get("attack", 0)) + 1)
	_lofi.rolled.connect(func() -> void: _did["roll"] = 1)
	_lofi.flash_stepped.connect(func() -> void: _did["flash"] = 1)
	var dummy := _story.world.find_child("TrainingDummy", true, false)
	if dummy and dummy.has_signal("toppled"):
		dummy.connect("toppled", func() -> void: _did["toppled"] = 1)
	if _out() or Progress.lit.has("snowfield"):       # a game that goes on: he is past the village
		_past_the_village()


## What he has learned already.
func read() -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	if d is Array:
		for id: Variant in d:
			seen[str(id)] = true


func _out() -> bool:
	return _lofi.global_position.x > ROAD.x and _lofi.global_position.y > ROAD.y or _lofi.global_position.x > 7000.0


## The village gate with its ice, once its pictures are here; null = not yet (then the way out is the street).
func _gate() -> Outland:
	var g := _story.room.get_node_or_null("VillageGate") as Outland
	return g if g and g.ready_to_load else null


## In front of the frozen gate, wherever he is in the yard's lessons.
func _at_the_gate() -> bool:
	return not seen.has("gate") and _gate() != null and not _gate().gone.has("gate_ice") and _lofi.global_position.distance_to(BEFORE_IT) < (1000.0 if now == "gate" else 800.0)


## On the village street, or behind the gate: he goes his own way, so no light and no line pulls him back.
func _on_the_street() -> bool:
	return _lofi.global_position.x > STREET.x and _lofi.global_position.y > STREET.y


func _past_the_village() -> void:
	for id in YARD:
		seen[id] = true


func _process(delta: float) -> void:
	_clock += delta
	if _story == null or not is_instance_valid(_lofi):
		return
	var quiet: bool = TitleScreen.is_open(get_tree()) or DialogueBox.active or _story.busy or _lofi.state == Lofi.State.DEAD \
		or get_tree().get_first_node_in_group("sparring") != null or MammothScene.playing      # (the hunter teaches him now; a scene plays)
	if not quiet:
		if _was.is_finite():
			_ran += minf(_lofi.global_position.distance_to(_was), 40.0)
		_was = _lofi.global_position
		_t += delta
		if now != "" and _t >= LEAST and _done(now):
			_learn(now)
			now = ""
		if now == "" or now in YARD or now in PATH:
			var next := _next()
			if next != now:
				now = next
				_t = 0.0
				_ran = 0.0
				_did.clear()
	_alpha = move_toward(_alpha, 1.0 if now != "" and not quiet else 0.0, delta * 4.0)
	_show_the_way(not quiet)
	_canvas.queue_redraw()


## (Who stands at a place is dealt anew every time: only a real wolf growls.)
func _a_wolf_near(w: Variant) -> bool:
	return is_instance_valid(w) and w is DireWolf and (w as DireWolf).global_position.distance_to(_lofi.global_position) < 1000.0


## The line for this moment. A growl and a fire come first: they are about what is in front of him.
func _next() -> String:
	if not seen.has("growl") and _story.encounters.any(func(e: Encounter) -> bool: return e.awake and e.living.any(_a_wolf_near)):
		return "growl"
	if not seen.has("flask") and _lofi.flasks > 0 and _lofi.hp < _lofi.max_hp * 0.5:
		return "flask"
	if _story.hunted():
		return ""
	if not seen.has("fire") and _story.fires.values().any(func(f: SaveFire) -> bool: return not f.lit and not f.painted and f.global_position.distance_to(_lofi.global_position) < 520.0):
		return "fire"
	if not seen.has("level") and Growth.ready():
		return "level"
	if _out() and not seen.has("road"):
		_past_the_village()
		_keep()
	var step := VillagePath.step()
	if step != "" and _story.path != null:
		return _for_the_story(step)
	if _gate() != null and _gate().gone.has("gate_ice") and not seen.has("gate"):
		_learn("gate")
	if _at_the_gate():                                # walked past the dummy? What stands in front of him goes first
		return "gate"
	if seen.has("road") or seen.has("run") and _on_the_street():
		return ""                                     # (he left without the gate: that is no reason to call him back)
	for id: String in YARD:
		if not seen.has(id) and not (id == "roll" and not InputDevice.has_roll()) and not (id == "gate" and (_gate() == null or _gate().gone.has("gate_ice"))):
			return id
	return ""


## The line for what the village asks of him. The lessons he hasn't had yet stand among it, where they belong.
func _for_the_story(step: String) -> String:
	var far := _lofi.global_position.distance_to(DUMMY)
	if step == "training":
		if not Progress.told.has("called"):           # the chief is about to call him
			return ""
		if not seen.has("run"):
			return "run"
		return "attack" if far < 420.0 else "yard"
	if step == "chief" and far < 1100.0:
		if not seen.has("roll") and InputDevice.has_roll():
			return "roll"
		if not seen.has("flash"):
			return "flash"
	if step == "leave" and _up_there():               # he takes the gate: that is as good a way
		return "gate" if _gate() != null and not _gate().gone.has("gate_ice") else ""
	return step


## On the path from the training ground up to the gate, or behind it.
func _up_there() -> bool:
	var at := _lofi.global_position
	return at.y < -260.0 and at.x > 3900.0 or at.x > 4990.0 and at.y < ROAD.y


func _done(id: String) -> bool:
	match id:
		"run":
			return _ran > 420.0
		"yard":
			return _lofi.global_position.distance_to(DUMMY) < 360.0
		"attack":
			return _did.has("toppled") or int(_did.get("attack", 0)) >= 15
		"roll", "flash":
			return _did.has(id)
		"gate":
			return _gate() == null or _gate().gone.has("gate_ice")
		"road":
			return _out() or _t > 8.0
		"chief", "child", "merchant", "leave":
			return VillagePath.step() != id
		"flask":
			return _lofi.flasks < Lofi.flasks_full or _lofi.hp > _lofi.max_hp * 0.8 or _t > 12.0
		"level":
			return not Growth.ready() or _t > 9.0
		"growl":
			return not _story.hunted() and _t > 4.0
		"fire":
			return _story.fires.values().all(func(f: SaveFire) -> bool: return f.lit or f.global_position.distance_to(_lofi.global_position) > 700.0)
	return true


func _learn(id: String) -> void:
	if id in PATH:
		return
	seen[id] = true
	if id == "attack":
		Sound.play("save", 0.8)
		if _story.path:
			_story.path.did("training")
	if id == "gate":                                  # whoever broke through knows how to run and strike: nobody is sent back to the dummy
		for before in ["run", "yard", "attack"]:
			seen[before] = true
	_keep()


## Something else that is kept for good, also through a new game ("finished": Progress.finished).
static func remember(id: String) -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	var all: Array = d if d is Array else []
	if not id in all:
		all.append(id)
		var f := FileAccess.open(file, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(all))
	for n in (Engine.get_main_loop() as SceneTree).get_nodes_in_group("first_steps"):
		(n as FirstSteps).seen[id] = true


static func remembers(id: String) -> bool:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	return d is Array and id in d


func _keep() -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(seen.keys()))


# --- the way ----------------------------------------------------------------------------------------------------------------

## The point on the way that he should run to next, a good stretch ahead of the place on it that is nearest to him.
func ahead(route: PackedVector2Array, at: Vector2, stretch := 330.0) -> Vector2:
	if route.size() < 2:
		return route[0] if route.size() == 1 else at
	var best := INF
	var k := 0
	var on := route[0]
	for i in route.size() - 1:
		var p := Geometry2D.get_closest_point_to_segment(at, route[i], route[i + 1])
		if p.distance_to(at) < best:
			best = p.distance_to(at)
			k = i
			on = p
	var left := stretch
	while k < route.size() - 1:
		var d := on.distance_to(route[k + 1])
		if d >= left:
			return on.move_toward(route[k + 1], left)
		left -= d
		on = route[k + 1]
		k += 1
	return route[-1]


func _draw_all() -> void:
	if _alpha <= 0.0 or now == "" and _last.is_empty():
		return
	if now != "":
		_last = [InputDevice.key_name(WORDS[now][0]) if WORDS[now][0] != "" and not TouchControls.active else "", WORDS[now][2] if TouchControls.active else WORDS[now][1]]
	_line(_last[0], _last[1])


## The blue light: along the whole way to where he is to go, and round what waits there. It stays while he runs; only while somebody speaks it is gone.
func _show_the_way(on: bool) -> void:
	if not on or not is_instance_valid(_light):
		return
	var to := now
	if to == "attack" or to == "run" and VillagePath.step() == "training":      # (the first lesson is said, but he may as well see where it leads)
		to = "yard"
	if not WAYS.has(to):
		return
	match to:
		"yard":
			_light.lead(_nearest(WAYS[to]), DUMMY + Vector2(0, 26), Vector2(74, 27))
		"gate":
			_light.lead(_nearest(WAYS[to]), BEFORE_IT + Vector2(30, -14), Vector2(150, 26))
		_:
			_light.lead(_nearest(WAYS[to]), _at_whom().global_position + Vector2(0, 6) if _at_whom() else Vector2.INF, Vector2(78, 28))


## Of these ways the one that begins or passes nearest to him.
func _nearest(ways: Array) -> PackedVector2Array:
	var here := _lofi.global_position
	var best := PackedVector2Array()
	for w: String in ways:
		var route: PackedVector2Array = _routes.get(w, PackedVector2Array())
		if best.is_empty() or here.distance_to(ahead(route, here, 0.0)) < here.distance_to(ahead(best, here, 0.0)):
			best = route
	return best


func _at_whom() -> Node2D:
	return _story.world.get_node_or_null(str(WHO.get(now, ""))) as Node2D


## So many px ahead of him along the way. Is he off it, it leads back to it first.
func _point_ahead(far: float, route: PackedVector2Array) -> Vector2:
	var here := _lofi.global_position
	var on := ahead(route, here, 0.0)
	var off := here.distance_to(on)
	return here.lerp(on, far / off) if far < off else ahead(route, here, far - off)


var _last := []


func _line(key: String, words: String) -> void:
	var s := _canvas.size
	var tw := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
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
		_canvas.draw_string(_font, Vector2(x, k.get_center().y + 6.0), key, HORIZONTAL_ALIGNMENT_CENTER, kw, 17, Color(PauseMenu.GOLD, _alpha))
		x += kw + 14.0
	_canvas.draw_string(_font, Vector2(x, r.get_center().y + 7.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(PauseMenu.CREAM, _alpha))


func _plate(r: Rect2, tint: Color) -> void:
	TitleScreen.draw_plate(_canvas, _tex["plate_cap_l"], _tex["plate_mid"], _tex["plate_cap_r"], r, tint)
