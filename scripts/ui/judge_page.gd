class_name JudgePage
extends PauseMenu
## For whoever judges the game (<site>/?judge, story/judge.gd): what there is to see, how long it takes and what to look at, and every part of it is one press away. The game menu's
## page over the title picture, like the fire's and the travelling one. It opens by itself when the menu comes up and again after every stop, and points to the next one. Back leads
## to the main menu, whose first line leads here again.
##   A stop whose drawings are still on their way says how far they are. Chosen, it is fetched first and begins by itself as soon as it is here.

const STOPS := [
	{"id": "mammoth", "name": "The mammoth", "takes": "3 minutes",
		"text": "The boss at the end of the chapter. A band of humans hunts it first, then it turns on you. Step aside when it charges. If it runs into the rocks, it is dazed for a while."},
	{"id": "canyon", "name": "Survival: the canyon", "takes": "5 minutes",
		"text": "Wave after wave, until you fall. Sui is told of every wave while you play, times it and adds up your points. Afterwards you can see the proof and sign in for the leaderboard."},
	{"id": "hunt", "name": "Survival: the hunt", "takes": "5 minutes",
		"text": "They come after you across the whole map, more and more of them. Every fire heals you once. The longest time wins. Sui checks it and writes down every wave."},
	{"id": "map", "name": "The whole map", "takes": "As long as you like",
		"text": "You begin at the hunter's camp, in the middle of the trail. Every fire is lit: rest at one to level up, or to travel to another. Your map shows how strong the enemies are."},
	{"id": "story", "name": "The story", "takes": "From level 1",
		"text": "The game as everybody plays it: the opening, the village, then after Ullr. You begin at level 1 with nothing bought. It is saved, so you can go on with it later."},
	{"id": "board", "name": "Leaderboard and proof", "takes": "On Sui",
		"text": "Our contract on Sui keeps both rankings. The proof page shows every run wave by wave, straight from Sui, and adds it up again before your eyes."},
]
const WAITING := "It is still loading. It begins by itself as soon as it is here."

var title: TitleScreen
var waits := ""                                 ## chosen, but not here yet
var _then := ""                                 ## a line of the main menu that waits for the same files


static func open_on(t: TitleScreen) -> JudgePage:
	var p := JudgePage.new()
	p.name = "JudgePage"
	p.title = t
	PauseMenu.trading = p
	t.get_tree().root.add_child(p)
	p._show("judge")
	p.focus = p.next_stop()
	Gently.gap = 0                              # nobody plays yet: the drawings may be unpacked as fast as they come
	if not TouchControls.active:                # (a phone only takes what was chosen)
		for what: String in ["mammoth", "canyon"]:
			Judge.unpack(what, t.get_tree())
	return p


## The one after the one he has just been to; at first the first.
func next_stop() -> int:
	var at := STOPS.find_custom(func(s: Dictionary) -> bool: return s["id"] == Judge.last)
	return (at + 1) % STOPS.size() if at >= 0 else 0


func tabs() -> PackedStringArray:
	return PackedStringArray(["judge", "controls"])


func items() -> Array:
	if tab == "controls":
		return _his_controls()
	var out := []
	for s: Dictionary in STOPS:
		var part := Judge.here(s["id"])
		var row := _line(s["name"], s["id"], WAITING if waits == s["id"] else s["text"], "Start")
		row["keys"] = ["~" + (str(s["takes"]) if part >= 1.0 else "Loading  %d%%" % floori(part * 100.0))]
		if waits == s["id"]:
			row["tag"] = {}
		out.append(row)
	return out


## With the vines, the tornado and the flask among them: the one who is lent has them all.
func _his_controls() -> Array:
	var was := Progress.owned
	Progress.owned = {}
	for id: String in Judge.OWNS:
		Progress.owned[id] = true
	var out := PauseMenu.controls_list()
	Progress.owned = was
	return out


func activate() -> void:
	if tab != "judge" or focus < 0 or focus >= STOPS.size():
		return
	var what: String = STOPS[focus]["id"]
	_then = ""
	if Judge.here(what) >= 1.0:
		_go(what)
	elif what != waits:
		Sound.menu("ui_choose")
		waits = what
		Judge.fetch(what, get_tree())


## The main menu's own line needs the same files as this stop: it goes on by itself when they are here.
func wait_for(what: String, then: String) -> void:
	focus = STOPS.find_custom(func(s: Dictionary) -> bool: return s["id"] == what)
	waits = what
	_then = then
	Judge.fetch(what, get_tree())


func _process(delta: float) -> void:
	super._process(delta)
	if shown and waits != "" and Judge.here(waits) >= 1.0:
		_go(waits)


func _go(what: String) -> void:
	Judge.last = what
	var t := title
	var then := _then
	close(false)
	if not is_instance_valid(t):
		return
	if then != "":
		t.choose(then)
	else:
		t.go_and_see(what)


func back() -> void:
	close(false)


func hints() -> Array:
	var out := super.hints()
	if tab == "judge":
		var s := InputDevice.scheme()
		out.push_front(["Start", "A" if s == "pad" else ("Tap" if s == "touch" else "Enter")])
	return out


## The menu behind it stays as it is: the game goes on standing still.
func close(_resume := true) -> void:
	super.close(false)
	Gently.gap = Gently.GAP
	queue_free()
