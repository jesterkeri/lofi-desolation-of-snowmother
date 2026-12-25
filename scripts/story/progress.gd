class_name Progress
extends RefCounted
## What the game remembers from one visit to the next: the fires Lofi has lit, the stones he has woken, the fire he rested at last, how strong he is, and
## the spot he stood on when it was saved. In the browser it stays in the player's own storage. "Continue" in the menu reads it.
## Written when he rests or falls, lights a fire, beats a whole pack, leaves by the menu, and with "Save" there (Story).

const FILE := "user://progress.json"

static var file := FILE                        ## tests write somewhere else
static var locked := false                     ## a hunt runs (Hunt): nothing of it goes into the save
static var lit := {}                           ## fire -> true
static var stones := {}                        ## rune stone -> true, once he has woken it
static var last_fire := ""
static var owned := {}                         ## what he has bought: "vine" -> true
static var sparred := 0                        ## training plans he has beaten the hunter in (SparPartner)
static var opened := {}                        ## what he has broken open for good: "gate_ice" -> true
static var met := {}                           ## bosses whose scene he has seen: "mammoth" -> true (then the fight begins at once)
static var done := {}                          ## bosses he has beaten for good: "mammoth" -> [x, y, which way it lies]
static var told := {}                          ## what the village has said to him and what he has done for it: "begun", "training", "chief" ... (VillagePath)
static var here := {}                          ## {"at": [x, y], "hp": n, "beaten": {encounter: [who]}}; empty = he is at last_fire


static func reset() -> void:
	lit = {}
	stones = {}
	last_fire = ""
	here = {}
	owned = {}
	sparred = 0
	opened = {}
	met = {}
	done = {}
	told = {}
	Seen.reset()
	Growth.reset()


static func has_save() -> bool:
	return FileAccess.file_exists(file)


## For survival, which can be chosen straight from the menu: Lofi comes as he is by now in the story, his level and what he has bought. Nothing else of
## the save is touched.
static func bring_along() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(file)) if has_save() else null
	if d is Dictionary:
		for id in (d as Dictionary).get("owned", []):
			owned[str(id)] = true
		Growth.level = clampi(maxi(Growth.level, int((d as Dictionary).get("level", 1))), 1, Growth.TOP)


static func save() -> void:
	if locked:
		return
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"lit": lit.keys(), "stones": stones.keys(), "last_fire": last_fire, "level": Growth.level, "learned": Growth.learned,
			"owned": owned.keys(), "sparred": sparred, "opened": opened.keys(), "met": met.keys(), "told": told.keys(), "done": done, "seen": Seen.text(), "here": here}))


## Reads the save. False when there is none, or it makes no sense.
static func restore() -> bool:
	if not has_save():
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not (d is Dictionary):
		return false
	reset()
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
	if has_save():
		DirAccess.remove_absolute(file)
