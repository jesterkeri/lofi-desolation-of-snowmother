class_name Sound
extends RefCounted
## The sound effects. The page plays them (tools/web/index.sound.js), so there is sound in the web build only; everywhere else these
## calls do nothing. The effects and their takes are made by art_sources/sound/tools (make.py, pack.py), from CC0 and public
## domain recordings (CREDITS.md).
##   Sound.at("wolf_growl", self) something in the world: quieter further away, from its side of the screen
##   Sound.play("wave") a sign, from nowhere in particular
##   Sound.menu("ui_choose") a menu's own sound, clear even while the world is dulled behind the menu
## Where it is a voice or a step, every call picks another take and a slightly different pitch.

const KEEP := "user://sound.cfg"                    ## (Music keeps its own loudness there too)
## Where wood is under his feet: the two bridges, as lines with half their width.
const BRIDGES := [[Vector2(1880, 1060), Vector2(2290, 915), 62.0], [Vector2(3085, 1918), Vector2(3410, 1863), 52.0]]
## The village's river, a point every few steps.
const RIVER := [Vector2(2208, 1095), Vector2(2364, 1265), Vector2(2466, 1435), Vector2(2671, 1605), Vector2(2852, 1775), Vector2(3123, 1877),
	Vector2(3172, 2047), Vector2(3167, 2217), Vector2(3219, 2387), Vector2(3295, 2557), Vector2(3412, 2727)]

static var level := 1.0
static var heard: Array[String] = []                ## every name that was asked for, while `listening` (tests)
static var listening := false
static var _page: JavaScriptObject
static var _looked := false
static var _wanted := {}


static func here() -> bool:
	if not _looked:
		_looked = true
		if OS.has_feature("web") and str(JavaScriptBridge.eval("typeof window.LofiSound", true)) == "object":
			_page = JavaScriptBridge.get_interface("LofiSound")
			read()
	return _page != null


## Sounds that only some players need, in a file of their own (index.sound.js also): fetched once, from now on they are there like the others.
static func want(id: String) -> void:
	if here() and not _wanted.has(id):
		_wanted[id] = true
		JavaScriptBridge.eval("LofiSound.also && LofiSound.also('%s')" % id, true)


## As loud as he had them the last time.
static func read() -> void:
	var c := ConfigFile.new()
	if c.load(KEEP) == OK:
		level = clampf(float(c.get_value("sound", "effects", 1.0)), 0.0, 1.0)
	if _page:
		_page.volume(level)


static func play(name: String, gain := 1.0, rate := 1.0) -> void:
	_send(name, gain, 0.0, rate, "")


static func menu(name: String, gain := 1.0) -> void:
	_send(name, gain, 0.0, 1.0, "menu")


## `spread` = how much the pitch may differ from call to call.
static func at(name: String, who: Node2D, gain := 1.0, rate := 1.0, spread := 0.05) -> void:
	if who == null or not who.is_inside_tree():
		return
	if listening:
		heard.append(name)
	if not here():
		return
	var ear := _from(who, who.global_position)
	if gain * ear.x > 0.004:
		_page.play(name, gain * ear.x, ear.y, rate * randf_range(1.0 - spread, 1.0 + spread), "")


## The wind, a fire, the brook: how loud now, and from where (Music calls this a few times a second).
static func loop(name: String, gain: float, pan := 0.0) -> void:
	if here():
		_page.loop(name, gain, pan)


## The one of these places that is nearest to him: how loud it is where he stands (0..1), and from which side.
static func from_places(who: Node2D, places: Array, reach: float) -> Vector2:
	var best := INF
	var there := Vector2.ZERO
	for p: Vector2 in places:
		var d := (p - who.global_position) * Vector2(1.0, 1.6)
		if d.length() < best:
			best = d.length()
			there = p
	var near := clampf(1.0 - best / reach, 0.0, 1.0)
	return Vector2(near * near, clampf((there.x - who.global_position.x) / 900.0, -0.7, 0.7))


## x = how much of it is left where the screen is, y = from the left (-1) or the right (1).
static func _from(who: Node2D, spot: Vector2) -> Vector2:
	var vp := who.get_viewport()
	var s := vp.get_visible_rect().size
	var p := vp.get_canvas_transform() * spot
	var off := Vector2(maxf(maxf(-p.x, p.x - s.x), 0.0), maxf(maxf(-p.y, p.y - s.y), 0.0)).length() / s.x     # how far outside the picture, in screens
	return Vector2(clampf(1.0 - off * 1.4, 0.0, 1.0), clampf((p.x - s.x * 0.5) / (s.x * 0.7), -0.75, 0.75))


static func _send(name: String, gain: float, pan: float, rate: float, through: String) -> void:
	if listening:
		heard.append(name)
	if here():
		_page.play(name, gain, pan, rate, through)


## The storyteller (PictureStory): one line of his, the last one stops; "" = he is silent.
static func say(line: String) -> void:
	if listening and line != "":
		heard.append(line)
	if here():
		_page.say(line)


## Fetches his voice before he begins. can_say() = it is there, or there is none to wait for.
static func say_ready() -> void:
	if here():
		_page.ready()


static func can_say() -> bool:
	return not here() or str(_page.ready()) != "coming"


## What is under his feet there?
static func ground(spot: Vector2, snow: bool) -> String:
	for b: Array in BRIDGES:
		if Geometry2D.get_closest_point_to_segment(spot, b[0], b[1]).distance_to(spot) < float(b[2]):
			return "step_wood"
	return "step_snow" if snow else "step_earth"


## The next step of the Settings row.
static func turn() -> void:
	level = Music.STEPS[(Music.STEPS.find(level) + 1) % Music.STEPS.size()] if level in Music.STEPS else 1.0
	var c := ConfigFile.new()
	c.load(KEEP)
	c.set_value("sound", "effects", level)
	c.save(KEEP)
	if here():
		_page.volume(level)


static func says() -> String:
	return "Off" if level <= 0.0 else "%d%%" % roundi(level * 100.0)
