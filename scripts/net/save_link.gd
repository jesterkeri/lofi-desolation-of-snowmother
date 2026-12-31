class_name SaveLink
extends RefCounted
## The game's side of the saved game's other copies: one beside it in the browser, and one on our server, which goes with a profile to any device. Which
## of them counts is decided on the page (tools/web/index.save.js); the server's rules are in web/lib/saves.js. The game only hands its files over
## whenever it has saved, and takes others in when the main menu is open. Where there is no such page (editor, tests), none of this happens and the game's
## own files are all there is.

## What goes along with the story's save: his best hunt, what he has been shown already, and his settings. All of them lie in `folder`.
const MORE := ["hunt.json", "first_steps.json", "tips.json", "sound.cfg", "looks.cfg", "touch_layout.cfg"]

static var folder := "user://"                 ## (tests have their own)
static var off := false                        ## a place is being tried out on this computer (Boot): that is nobody's game
static var pretend: Object                     ## tests: stands in for the page
static var _js: JavaScriptObject
static var _looked := false
static var _anew := false                      ## a new game has begun and hasn't been saved yet
static var _leave: JavaScriptObject            ## (JavaScript's callback has to be kept)


static func page() -> Object:
	if off:
		return null
	if pretend:
		return pretend
	if not _looked:
		_looked = true
		_js = SuiLink.on_page("LofiSave")
	return _js


## Everything that is kept, as the page wants it. `story` = what has just been written into the save, if anything.
static func all(story := "") -> String:
	var more := {}
	for n: String in MORE:
		if FileAccess.file_exists(folder + n):
			more[n] = FileAccess.get_file_as_string(folder + n)
	return JSON.stringify({"game": story if story != "" else Progress.text(), "more": more})


## The game has saved something: the copies hear of it at once. Is it safe with them? (Without such a page there is only the file.)
static func hand_over(story := "") -> bool:
	var p := page()
	if p == null:
		return false
	var safe := str(p.keep(all(story), _anew)) == "yes"
	_anew = false
	return safe


## From here on he plays his own game in this tab: an older tab with an older game in it can't put that over this one any more.
static func play_here() -> void:
	var p := page()
	if p:
		p.play()


## May the game be written here? Not when he has begun to play in another tab since.
static func mine() -> bool:
	var p := page()
	return p == null or str(p.mine()) == "yes"


## The old game is given up; the next save is a new one's. (Continue takes it back.)
static func begin_anew(yes := true) -> void:
	_anew = yes


# --- for the main menu ---------------------------------------------------------------------------------------------------

## It opens: do the copies know more than the files here?
static func meet() -> void:
	Progress.stamp_it()
	var p := page()
	if p:
		_put(str(p.meet(all())))


## "" nothing to do, "take" a newer one has come from elsewhere, "ask" there are two different ones.
static func look() -> String:
	var p := page()
	return str(p.look()) if p else ""


## Those two: {"here": {"all", "ago"}, "there": {"all", "ago"}, "profile"}, `ago` in ms.
static func offer() -> Dictionary:
	var p := page()
	var d: Variant = JSON.parse_string(str(p.offer())) if p else null
	return d if d is Dictionary else {}


## The one from elsewhere counts from now on, or the one here stays.
static func choose(from_there: bool) -> void:
	var p := page()
	if p:
		_put(str(p.choose("there" if from_there else "here")))


## Files that count more than ours go into their places.
static func _put(text: String) -> void:
	var d: Variant = JSON.parse_string(text) if text != "" else null
	if not d is Dictionary:
		return
	Progress.put(str(d.get("game", "")))
	var more: Variant = d.get("more")
	if not more is Dictionary:
		return
	for n: String in MORE:
		if more.get(n) is String and (not FileAccess.file_exists(folder + n) or FileAccess.get_file_as_string(folder + n) != more[n]):
			var f := FileAccess.open(folder + n, FileAccess.WRITE)
			if f:
				f.store_string(more[n])
				f.close()
			match n:                                    # (these have been read already)
				"sound.cfg":
					Music.read()
					Sound.read()
				"looks.cfg":
					HitNumber.read()
				"touch_layout.cfg":
					TouchLayout.read()


# --- while he plays ------------------------------------------------------------------------------------------------------

## The page calls this just before it goes away (another tab, a locked phone, the end).
static func on_leave(what: Callable) -> void:
	var p := page()
	if p is JavaScriptObject:
		_leave = JavaScriptBridge.create_callback(func(_args: Array) -> void: what.call())
		p.onLeave(_leave)


## Does this page keep games at all?
static func kept() -> bool:
	var p := page()
	return p != null and str(p.server()) == "yes"


## Does the game go with this address?
static func with_profile(address: String) -> bool:
	return address != "" and kept() and str(page().whose()) == address
