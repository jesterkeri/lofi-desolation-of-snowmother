class_name PretendSui
extends RefCounted
## Stands in for web/sui_bridge.js in the editor and in tests, so nothing there needs a wallet or the internet. SuiLink
## never uses it in a web build. It answers like the real one: one JSON text to the callback, a moment later.

var wallets := [{"id": "google", "name": "Sign in with Google", "google": true}, {"id": "slush", "name": "Slush", "google": false}]
var phone := false                          ## as in a phone's browser, where a wallet is an app of its own
var shown_the_way := 0                      ## how often the page was to say how the game gets into that app
var address := ""
var entries: Array[Dictionary] = []
var fail := ""                              ## set to an error code and the next question gets it
var profiles := {}                          ## address -> {"name", "face"}, and "yeti" when they have chosen one
var in_wallet := {}                         ## address -> {"yetis": [{"n", "key"}], "frozen", "more"}, their Mystic Yetis
var pictures := {}                          ## key -> the picture as base64; a key without one gets "no_picture"
var asked: Array[String] = []               ## the keys whose pictures were asked for
var typed: Variant = null                   ## what a phone's name box would give back
var silent := false                         ## never answers (the network is gone)
var delay := 0.4
var hunts: Array[Dictionary] = []           ## the hunt's ranking, the longest first
var ticket := false                         ## the server knows when this hunt began
var signed := {}                            ## address -> true: has signed for the saved game, so the server knows whose hunts they are


func _init() -> void:
	for i in 12:
		entries.append({"player": "0x%064x" % (0xbeef0000 + i * 7919), "score": 14200 - i * 1150, "waves": maxi(9 - i, 0)})
		hunts.append({"address": entries[i]["player"], "ms": 431_700 - i * 33_100, "kills": 58 - i * 4, "level": 14 - i})


func sign_in(id: String, back: Callable) -> void:
	_answer(back, func() -> Dictionary:
		address = "0x%064x" % (0xa11ce if id == "google" else 0x51054)
		return {"address": address})


var kept := 0                               ## how often a game was to go with the profile

func keep_game(back: Callable) -> void:
	_answer(back, func() -> Dictionary:
		kept += 1
		signed[address] = true
		return {})


func sign_out(back: Callable) -> void:
	address = ""
	_answer(back, func() -> Dictionary: return {})


func my_profile(back: Callable) -> void:
	_answer(back, func() -> Dictionary: return profiles.get(address, {"name": "", "face": -1}))


func save_profile(player: String, face: int, yeti: int, back: Callable) -> void:
	_answer(back, func() -> Dictionary:
		profiles[address] = {"name": player.strip_edges(), "face": face}
		if yeti > 0:
			profiles[address]["yeti"] = key_of(yeti)
		return profiles[address])


static func key_of(yeti: int) -> String:
	return "%d-%016x" % [yeti, yeti * 7919]


func my_yetis(back: Callable) -> void:
	_answer(back, func() -> Dictionary: return in_wallet.get(address, {"yetis": [], "frozen": 0, "more": 0}))


func yeti_picture(key: String, back: Callable) -> void:
	asked.append(key)
	if silent:
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.create_timer(delay, true, false, true).timeout
	back.call([JSON.stringify({"ok": true, "data": {"picture": pictures[key]}} if pictures.has(key) else {"ok": false, "error": "no_picture"})])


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
			out.append({"name": prof["name"], "face": prof["face"], "yeti": prof.get("yeti", ""), "short": p.left(6) + "..." + p.right(4), "you": p == address, "score": e["score"], "waves": e["waves"]})
		return {"entries": out})


func hunt_begins() -> void:
	ticket = fail == "" and not silent
	fail = ""


func send_hunt(run: Dictionary, pressed: bool, back: Callable) -> void:
	if fail == "" and not silent:
		if not ticket:
			fail = "no_ticket"
		elif address == "":
			fail = "sign_in"
		elif not signed.has(address) and not pressed and address.ends_with("51054"):     # (Google signs without a question)
			fail = "prove"
	_answer(back, func() -> Dictionary:
		signed[address] = true
		var old := hunts.filter(func(h: Dictionary) -> bool: return h["address"] == address)
		var best := old.is_empty() or int(run["time_ms"]) >= int(old[0]["ms"])
		if best:
			hunts = hunts.filter(func(h: Dictionary) -> bool: return h["address"] != address)
			hunts.append({"address": address, "ms": run["time_ms"], "kills": run["kills"], "level": run["level"]})
			hunts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["ms"]) > int(b["ms"]))
		var all := _hunts()
		return all.merged({"rank": all["you"]["rank"], "best": best}))


func read_hunts(back: Callable) -> void:
	_answer(back, _hunts)


func _hunts() -> Dictionary:
	var out := []
	var own: Variant = null
	for h in hunts:
		var p := str(h["address"])
		var prof: Dictionary = profiles.get(p, {"name": "", "face": -1})
		var before := hunts.filter(func(o: Dictionary) -> bool: return int(o["ms"]) > int(h["ms"]))
		out.append({"rank": before.size() + 1, "address": p, "short": p.left(6) + "..." + p.right(4), "name": prof["name"], "face": prof["face"], "yeti": prof.get("yeti", ""), "you": p == address,
			"ms": h["ms"], "wave": 1 + floori(int(h["ms"]) / 25_000.0), "kills": h["kills"], "level": h["level"]})      # (Hunt.WAVE)
		if p == address:
			own = out.back()
	return {"entries": out.slice(0, 20), "you": own}


func _answer(back: Callable, work: Callable) -> void:
	if silent:
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.create_timer(delay, true, false, true).timeout
	var error := fail
	fail = ""
	back.call([JSON.stringify({"ok": false, "error": error} if error != "" else {"ok": true, "data": work.call()})])
