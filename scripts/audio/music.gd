class_name Music
extends Node
## Which song belongs to what is happening, and the sounds that are always there (the wind, the fires, the brook): the main menu, the village, the road, a fight, survival, and silence while Lofi lies in
## the snow. The page plays it (tools/web/index.music.js), because the browser can repeat and blend songs without ever stuttering; so
## there is music in the web build only. The songs are made with art_sources/music/tools (one lullaby, set for every scene).
## Boot (scripts/boot/boot.gd) puts one of these into the game and it stays.

const LOOK_EVERY := 0.2                        ## seconds
const AFTER_FIGHT := 4.0                       ## seconds the fight's song goes on when nobody hunts him any more
const VILLAGE_ENDS := Vector2(4950, 5250)      ## world x: going back he is home at the first, leaving he is on the road from the second
const STEPS := [1.0, 0.8, 0.6, 0.4, 0.2, 0.0]  ## how loud, in the order the Settings row goes through them
const KEEP := "user://sound.cfg"

static var level := 1.0

var now := ""
var _calm := 0.0                               ## seconds since the last hunt
var _t := 0.0
var _soft := false


## Does this build have music at all?
static func here() -> bool:
	return OS.has_feature("web") and str(JavaScriptBridge.eval("typeof window.LofiMusic", true)) == "object"


static func start(tree: SceneTree) -> void:
	if here():
		tree.root.add_child.call_deferred(Music.new())


## The next step of the Settings row.
static func turn() -> void:
	level = STEPS[(STEPS.find(level) + 1) % STEPS.size()] if level in STEPS else 1.0
	var c := ConfigFile.new()
	c.load(KEEP)
	c.set_value("sound", "music", level)
	c.save(KEEP)
	_tell("volume(%.2f)" % level)


static func says() -> String:
	return "Off" if level <= 0.0 else "%d%%" % roundi(level * 100.0)


## Something loud happens: the music steps back for a moment.
static func dip(depth: float, seconds: float) -> void:
	_tell("dip(%.2f, %.2f)" % [depth, seconds])


## The opening's song goes along with its pictures: now it should be at this second (PictureStory). While the storyteller speaks it steps back by
## itself (index.sound.js).
static func along(seconds: float) -> void:
	_tell("along(%.2f)" % seconds)


static func _tell(what: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.LofiMusic && LofiMusic.%s" % what, true)


func _init() -> void:
	name = "Music"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	read()


## As loud as he had it the last time.
static func read() -> void:
	var c := ConfigFile.new()
	if c.load(KEEP) == OK:
		level = clampf(float(c.get_value("sound", "music", 1.0)), 0.0, 1.0)
	_tell("volume(%.2f)" % level)


func _process(delta: float) -> void:
	_t -= delta / maxf(Engine.time_scale, 0.05)
	if _t > 0.0:
		return
	_t = LOOK_EVERY
	var next := song_for(get_tree(), now, LOOK_EVERY)
	if next != now:
		now = next
		_tell("play('%s')" % now)
	var soft := PauseMenu.is_open() and now != "title"
	if soft != _soft:
		_soft = soft
		_tell("soft(%s)" % ("true" if soft else "false"))
		if Sound.here():
			Sound._page.soft(soft)
	_around()


## What can be heard all the time where he is.
func _around() -> void:
	if not Sound.here():
		return
	var wind := 0.7
	var fire := Vector2.ZERO
	var brook := Vector2.ZERO
	var story := get_tree().get_first_node_in_group("story") as Story
	if now == "title":
		wind = 0.55
		fire = Vector2(0.35, -0.5)                 # the little fire by the huts in the painting
	elif story and is_instance_valid(story.lofi):
		var fires := get_tree().get_nodes_in_group("save_fire").filter(func(f: SaveFire) -> bool: return f.lit or f.painted).map(func(f: SaveFire) -> Vector2: return f.global_position)
		fire = Sound.from_places(story.lofi, fires, 620.0)
		brook = Sound.from_places(story.lofi, Sound.RIVER, 760.0)
		wind = 1.0 if story.lofi.global_position.x > VILLAGE_ENDS.y else 0.5
	var tells := PictureStory.around(get_tree())       # the pictures bring their own
	if not tells.is_empty():
		wind = float(tells.get("wind", 0.0))
		fire = Vector2(float(tells.get("fire", 0.0)), 0.0)
		brook = Vector2(float(tells.get("brook", 0.0)), 0.0)
	Sound.loop("wind_loop", wind)
	Sound.loop("rain_loop", Weather.rain if now != "title" and tells.is_empty() else 0.0)
	Sound.loop("fire_loop", fire.x, fire.y)
	Sound.loop("brook_loop", brook.x, brook.y)


## The song for this moment. `was` = the one that plays, `step` = seconds since the last question.
func song_for(tree: SceneTree, was: String, step: float) -> String:
	if PictureStory.is_open(tree):
		return "story"
	if TitleScreen.is_open(tree) or EndingPage.is_open(tree):
		return "title"
	var scene := tree.current_scene
	if scene is Survival:
		return "" if (scene as Survival).over else "fight"
	if scene is Hunt:
		_calm = 0.0 if (scene as Hunt).close_by() else _calm + step
		return "" if (scene as Hunt).over else ("fight" if _calm == 0.0 or was == "fight" and _calm < AFTER_FIGHT else "explore")
	var story := tree.get_first_node_in_group("story") as Story
	if story == null or not is_instance_valid(story.lofi):
		return was
	if story.lofi.state == Lofi.State.DEAD:
		_calm = AFTER_FIGHT
		return ""
	if story.boss and (story.boss.fighting or story.boss.scene):
		_calm = AFTER_FIGHT
		return "boss"
	_calm = 0.0 if story.hunted() else _calm + step
	if _calm == 0.0 or (was == "fight" and _calm < AFTER_FIGHT):
		return "fight"
	var x := story.lofi.global_position.x
	return "explore" if x > (VILLAGE_ENDS.x if was == "explore" else VILLAGE_ENDS.y) else "village"
