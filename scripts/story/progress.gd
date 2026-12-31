class_name Progress
extends RefCounted
## What the game remembers from one visit to the next: the fires Lofi has lit, the stones he has woken, the fire he rested at last, how strong he is, and
## the spot he stood on when it was saved. In the browser it stays in the player's own storage. "Continue" in the menu reads it.
## Written when he rests or falls, lights a fire, beats a whole pack, leaves by the menu, with "Save" there, and quietly every now and then (Story).
## Every save is handed on to the copies in the browser and on our server (SaveLink).
## A SAVE MUST SURVIVE EVERY UPDATE: whatever is added here gets a value for saves that don't have it, nothing is ever renamed or taken away, and neither
## is the project's name: the browser's folder is called after it. tests/old_saves/ holds saves of the versions players have had, and a test plays on with each.

const FILE := "user://progress.json"
const VERSION := 2                             ## 1 = before 25 Dec, without "v" and "at"

static var file := FILE                        ## tests write somewhere else
static var stamp := 0                          ## the newest moment that a save here has had (ms): the next one is always later, whatever the clock says
static var locked := false                     ## a hunt runs (Hunt): nothing of it goes into the save
static var lit := {}                           ## fire -> true
static var stones := {}                        ## rune stone -> true, once he has woken it
static var last_fire := ""
static var given := {}                          ## localhost/?own=vine,tornado: what a game begins with, for trying it out (Boot)
static var owned := {}                         ## what he has bought: "vine" -> true, "tornado" -> true
static var sparred := 0                        ## training plans he has beaten the hunter in (SparPartner)
static var opened := {}                        ## what he has broken open for good: "gate_ice" -> true
static var met := {}                           ## bosses whose scene he has seen: "mammoth" -> true (then the fight begins at once)
static var done := {}                          ## bosses he has beaten for good: "mammoth" -> [x, y, which way it lies]
static var told := {}                          ## what the village has said to him and what he has done for it: "begun", "training", "chief" ... (VillagePath)
static var open_to_all := false                ## <site>/?judge: whoever judges the game gets into survival without the story (Boot, Judge)
static var here := {}                          ## {"at": [x, y], "hp": n, "beaten": {encounter: [who]}}; empty = he is at last_fire


static func reset() -> void:
	lit = {}
	stones = {}
	last_fire = ""
	here = {}
	owned = given.duplicate()
	sparred = 0
	opened = {}
	met = {}
	done = {}
	told = {}
	Seen.reset()
	Growth.reset()


static func has_save() -> bool:
	return text() != ""


## What lies in the file. "" when there is none, or it makes no sense.
static func text() -> String:
	var t := FileAccess.get_file_as_string(file) if FileAccess.file_exists(file) else ""
	return t if not read(t).is_empty() else ""


static func read(t: String) -> Dictionary:
	var json := JSON.new()                     # (parse_string would write an error into the browser's console)
	return json.data if t != "" and json.parse(t) == OK and json.data is Dictionary else {}


## Has he finished the story? Only then survival opens. It stays open when he begins a new game.
static func finished() -> bool:
	var was: Variant = read(text()).get("done")
	if done.has("mammoth") or was is Dictionary and (was as Dictionary).has("mammoth"):
		FirstSteps.remember("finished")
	return open_to_all or FirstSteps.remembers("finished")


## For survival, which can be chosen straight from the menu: Lofi comes as he is by now in the story, his level and what he has bought. Nothing else of
## the save is touched.
static func bring_along() -> void:
	var d := read(text())
	for id in d.get("owned", []):
		owned[str(id)] = true
	Growth.level = clampi(maxi(Growth.level, int(d.get("level", 1))), 1, Growth.TOP)
	if Judge.on:
		Judge.strengthen()


## Is it safe? False when it could be written nowhere, and when the game goes on in another tab.
static func save() -> bool:
	if locked or not SaveLink.mine():
		return false
	stamp = maxi(int(Time.get_unix_time_from_system() * 1000.0), stamp + 1)
	var t := JSON.stringify({"v": VERSION, "at": stamp, "lit": lit.keys(), "stones": stones.keys(), "last_fire": last_fire, "level": Growth.level, "learned": Growth.learned,
			"owned": owned.keys(), "sparred": sparred, "opened": opened.keys(), "met": met.keys(), "told": told.keys(), "done": done, "seen": Seen.text(), "here": here})
	var written := _write(t)                    # (the copies hear of it in any case: they may have room for it when the file has none)
	return SaveLink.hand_over(t) if SaveLink.page() else written


static func _write(t: String) -> bool:
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(t)
	f.close()
	return true


## One of the copies counts more than this file (SaveLink).
static func put(t: String) -> void:
	var d := read(t)
	if not d.is_empty():
		stamp = maxi(stamp, int(d.get("at", 0)))
		_write(t)


## A save from before 25 Dec doesn't say when it was written, and the copies can only be told apart by that. It gets the moment of its file.
static func stamp_it() -> void:
	var d := read(text())
	if d.is_empty():
		return
	if not d.has("at"):
		d["at"] = maxi(FileAccess.get_modified_time(file) * 1000, 1)
		_write(JSON.stringify(d))
	stamp = maxi(stamp, int(d["at"]))


## Reads the save. False when there is none, or it makes no sense.
static func restore() -> bool:
	var d := read(text())
	if d.is_empty():
		return false
	reset()
	stamp = maxi(stamp, int(d.get("at", 0)))
	SaveLink.begin_anew(false)
	for id in d.get("lit", []):
		lit[str(id)] = true
	for id in d.get("stones", []):
		stones[str(id)] = true
	last_fire = str(d.get("last_fire", ""))
	sparred = maxi(int(d.get("sparred", 0)), 0)
	for id in d.get("owned", []):
		owned[str(id)] = true
	for id in d.get("opened", []):
		opened[str(id)] = true
	for id in d.get("met", []):
		met[str(id)] = true
	for id in d.get("told", []):
		told[str(id)] = true
	if d.get("done") is Dictionary:
		done = d["done"]
	Seen.from_text(str(d.get("seen", "")))
	var h = d.get("here")
	if h is Dictionary:                                    # with "at" he goes on where he stood; without it at his fire, with the same enemies beaten
		if not (h.get("at") is Array and (h["at"] as Array).size() == 2):
			h.erase("at")
		if not h.get("beaten") is Dictionary:
			h["beaten"] = {}
		here = h
	Growth.level = clampi(int(d.get("level", 1)), 1, Growth.TOP)
	Growth.learned = maxi(int(d.get("learned", 0)), 0)
	return true


static func forget() -> void:
	reset()
	SaveLink.begin_anew()
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
