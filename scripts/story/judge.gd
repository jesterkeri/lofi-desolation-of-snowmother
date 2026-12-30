class_name Judge
extends RefCounted
## <site>/?judge: for whoever judges the game and has a few minutes. Every part of it is one press away (ui/judge_page.gd), with a Lofi lent to them who is strong enough for all
## of it: level 15, the vines and the tornado bought. The story can be begun there as everybody begins it, at level 1, and is kept like everybody's.
##   What is played with the lent one is nobody's saved game. Survival saves nothing anyway. In the story's land it goes into files of its own, and the player's are as they were
## when the main menu is back (give_back).
##   /?survival=open, the link from before, leads here as well: it has been given out.

const LEVEL := 15                               ## as strong as the mammoth
const MORK := 400                               ## so that a level at a fire can be tried too
const OWNS := ["vine", "tornado", "golem"]       ## (the golem shows only once he is switched on: Golem.live)
const FILE := "user://judge.json"
const STEPS := "user://judge_steps.json"
const LEARNED := ["run", "yard", "attack", "roll", "flash", "gate", "road", "fire", "level"]      ## lessons that would lead him away from where he has been put (FirstSteps)
const CAMP := Vector2(11285, 220)               ## where the whole map begins: at the hunter's camp, in the middle of the trail
const HOUR := 15.0
## What has to be here before a stop can begin: its files (LateArt), and whose drawings have to be unpacked as well, with the file they come in.
const NEEDS := {
	"mammoth": [["arena", "mammoth", "band"], {"mammoth": "mammoth", "human_clubber": "band", "human_spearman": "band"}],
	"canyon": [["arena", "wolves"], {"dire_wolf": "wolves"}],
	"hunt": [["road", "open", "wolves"], {"dire_wolf": "wolves"}],
	"map": [["road", "open", "villagers"], {}],     # (the hunter in his camp is one of the village's people)
	"story": [["story", "villagers"], {}],
	"board": [[], {}],
}
const FILES_SHARE := 0.92                       ## of the way: the files. The rest is unpacking

static var on := false                          ## the page was opened with that link (Boot)
static var door := false                        ## it was opened with the normal one, and judges are about: the main menu shows them the way over (Boot asks the page: DOOR in index.loader.js)
static var stop := ""                           ## what is played with the lent one in the story's land: "mammoth" or "map". "" = nothing: it is the player's own game
static var last := ""                           ## what was chosen last (the page points to what comes after it)
static var _own := {}                           ## the player's own files meanwhile
static var _looked := {}                        ## stop -> [when it was looked at last, how much of it was here then]


## From the normal link's menu to the judges' link: the page opens anew with it. Nearly all of its files are in the browser by then.
static func come_over() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.assign('?judge')", true)


## The lent Lofi. Whoever has come further by himself keeps his level.
static func strengthen() -> void:
	Growth.level = maxi(Growth.level, LEVEL)
	for id: String in OWNS:
		Progress.owned[id] = true


## He stands in the story's land: in front of the mammoth's canyon, or at the camp with every fire lit, every stone awake and the whole map open.
static func lend(story: Story, what: String) -> void:
	if _own.is_empty():
		_own = {"save": Progress.file, "steps": FirstSteps.file, "off": SaveLink.off}
	stop = what
	SaveLink.off = true
	Progress.file = FILE
	FirstSteps.file = STEPS
	for id: String in LEARNED:
		FirstSteps.remember(id)
	Progress.reset()
	Growth.level = 1
	strengthen()
	Growth.learned = MORK
	if what == "map":                               # (for the mammoth nobody sees them, and their pictures may still be on their way)
		for id: String in story.fires:
			Progress.lit[id] = true
		for id: String in story.stones:
			Progress.stones[id] = true
	Progress.opened["gate_ice"] = true
	for id: String in ["begun", "called", "sent", "out"] + VillagePath.STEPS:      # the village has nothing more to ask of him
		Progress.told[id] = true
	Seen.all()
	var at := story.boss.gate.back if what == "mammoth" else CAMP
	Progress.last_fire = "valley" if what == "mammoth" else "camp"
	Progress.here = {"at": [at.x, at.y], "hour": HOUR}
	story.carry_on()


## The main menu is back, and with it the player's own game. (The land that was played in is still fading out behind it: nothing of that may go into the player's file.)
static func give_back(tree: SceneTree) -> void:
	if stop == "":
		return
	stop = ""
	for s in tree.get_nodes_in_group("story"):
		(s as Story).going = false
	SaveLink.off = _own["off"]
	Progress.file = _own["save"]
	FirstSteps.file = _own["steps"]
	_own = {}
	Progress.reset()


# --- what a stop needs ---------------------------------------------------------------------------------------------------

## How much of it is here, 0 to 1. (The page draws it all the time, so it is only looked at a few times a second.)
static func here(what: String) -> float:
	var now := Time.get_ticks_msec()
	if not _looked.has(what) or now - int(_looked[what][0]) > 120:
		_looked[what] = [now, _here(what)]
	return _looked[what][1]


static func _here(what: String) -> float:
	var files: Array = NEEDS[what][0]
	if not files.all(func(p: String) -> bool: return LateArt.has(p) or LateArt.lost(p)):
		return FILES_SHARE * minf(_come(files), 0.999)
	var who: Array = (NEEDS[what][1] as Dictionary).keys().filter(func(n: String) -> bool: return not LateArt.lost(NEEDS[what][1][n]))
	var ready := who.filter(BeastView.begun).size()
	return 1.0 if ready == who.size() else FILES_SHARE + (1.0 - FILES_SHARE) * ready / who.size()


## That much of these files, as the page counts them.
static func _come(files: Array) -> float:
	if not OS.has_feature("web"):
		return 0.0
	return float(str(JavaScriptBridge.eval("window.LofiLoader && LofiLoader.part ? LofiLoader.part(%s) : 0" % JSON.stringify(_names(files)), true)))


static func _names(files: Array) -> Array:
	return files.map(func(p: String) -> String: return "late_%s.pck" % p)


## It was chosen: its files come before all others, and are unpacked as soon as they are here.
static func fetch(what: String, tree: SceneTree) -> void:
	for p: String in NEEDS[what][0]:
		LateArt.want(p)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.LofiLoader && LofiLoader.hurry && LofiLoader.hurry(%s)" % JSON.stringify(_names(NEEDS[what][0])), true)
	unpack(what, tree)


static func unpack(what: String, tree: SceneTree) -> void:
	var who: Dictionary = NEEDS[what][1]
	for n: String in who:
		LateArt.when(who[n], func() -> void:
			if n == Mammoth.WHO:                    # (its opening scene shows a fifth of its pictures: with those it begins, and the others are unpacked meanwhile, BossFight)
				BeastView.warm_first(n, MammothScene.SEEN, tree)
			else:
				BeastView.warm_slowly(n, tree))
