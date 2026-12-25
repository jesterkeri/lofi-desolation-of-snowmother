class_name PretendSui
extends RefCounted
## Stands in for web/sui_bridge.js in the editor and in tests, so nothing there needs a wallet or the internet. SuiLink
## never uses it in a web build. It answers like the real one: one JSON text to the callback, a moment later.

var wallets := [{"id": "google", "name": "Sign in with Google", "google": true}, {"id": "slush", "name": "Slush", "google": false}]
var address := ""
var entries: Array[Dictionary] = []
var fail := ""                              ## set to an error code and the next question gets it
var profiles := {}                          ## address -> {"name", "face"}
var typed: Variant = null                   ## what a phone's name box would give back
var silent := false                         ## never answers (the network is gone)
var delay := 0.4


func _init() -> void:
	for i in 12:
		entries.append({"player": "0x%064x" % (0xbeef0000 + i * 7919), "score": 14200 - i * 1150, "waves": maxi(9 - i, 0)})


func sign_in(id: String, back: Callable) -> void:
	_answer(back, func() -> Dictionary:
		address = "0x%064x" % (0xa11ce if id == "google" else 0x51054)
		return {"address": address})


var kept := 0                               ## how often a game was to go with the profile

func keep_game(back: Callable) -> void:
	_answer(back, func() -> Dictionary:
		kept += 1
		return {})


func sign_out(back: Callable) -> void:
	address = ""
	_answer(back, func() -> Dictionary: return {})


func my_profile(back: Callable) -> void:
	_answer(back, func() -> Dictionary: return profiles.get(address, {"name": "", "face": -1}))


func save_profile(player: String, face: int, back: Callable) -> void:
	_answer(back, func() -> Dictionary:
		profiles[address] = {"name": player.strip_edges(), "face": face}
		return profiles[address])


func submit(run: Dictionary, back: Callable) -> void:
	_answer(back, func() -> Dictionary:
		var old := entries.filter(func(e: Dictionary) -> bool: return e["player"] == address)
		if not old.is_empty():
			if int(old[0]["score"]) >= int(run["score"]):
				return {"rank": 0}
			entries.erase(old[0])
		var at := 0
		while at < entries.size() and int(entries[at]["score"]) >= int(run["score"]):
			at += 1
		if at >= 20:
			return {"rank": 0}
		entries.insert(at, {"player": address, "score": run["score"], "waves": run["waves"]})
		entries = entries.slice(0, 20)
		return {"rank": at + 1})


func read(back: Callable) -> void:
	_answer(back, func() -> Dictionary:
		var out := []
		for e in entries:
			var p := str(e["player"])
			var prof: Dictionary = profiles.get(p, {"name": "", "face": -1})
			out.append({"name": prof["name"], "face": prof["face"], "short": p.left(6) + "..." + p.right(4), "you": p == address, "score": e["score"], "waves": e["waves"]})
		return {"entries": out})


func _answer(back: Callable, work: Callable) -> void:
	if silent:
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.create_timer(delay, true, false, true).timeout
	var error := fail
	fail = ""
	back.call([JSON.stringify({"ok": false, "error": error} if error != "" else {"ok": true, "data": work.call()})])
