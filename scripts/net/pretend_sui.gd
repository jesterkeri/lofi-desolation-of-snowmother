class_name PretendSui
extends RefCounted
## Stands in for web/sui_bridge.js in the editor and in tests, so nothing there needs a wallet or the internet. SuiLink
## never uses it in a web build. It answers like the real one: one JSON text to the callback, a moment later.

var wallets := [{"id": "google", "name": "Sign in with Google", "google": true}, {"id": "slush", "name": "Slush", "google": false}]
var phone := false                          ## as in a phone's browser, where a wallet is an app of its own
var shown_the_way := 0                      ## how often the page was to say how the game gets into that app
var address := ""
var entries: Array[Dictionary] = []         ## the canyon's leaderboard, the most points first: {"address", "score", "wave", "kills", "ms", "level"}
var fail := ""                              ## set to an error code and the next question gets it
var profiles := {}                          ## address -> {"name", "face"}, and "yeti" when they have chosen one
var in_wallet := {}                         ## address -> {"yetis": [{"n", "key"}], "frozen", "more"}, their Mystic Yetis
var pictures := {}                          ## key -> the picture as base64; a key without one gets "no_picture"
var asked: Array[String] = []               ## the keys whose pictures were asked for
var typed: Variant = null                   ## what a phone's name box would give back
var silent := false                         ## never answers (the network is gone)
var delay := 0.4
var hunts: Array[Dictionary] = []           ## the hunt's, the longest first: the same
var run := {}                               ## the last run as Sui knows it: {"number", "mode", "level", "score", "kills", "ms", "wave", "closed", "lost"}
var opened := 217                           ## runs so far
var told: Array[Dictionary] = []            ## every wave of the last run as it was told: {"fallen", "slams", "ms", "over"} (tests/soak_waves.gd --news=)
var signed: Array[String] = []              ## what the wallet was asked to sign for: the runs' numbers
var proof_shown: Array[String] = []         ## the leaderboards and runs whose proof was opened

## How Sui adds up (Rules in move/sources/runs.move).
const POINTS := [100, 200, 250, 300, 150, 150, 1000]
const SLAM := 50
const WAVE := 250


func _init() -> void:
	for i in 12:
		var who := "0x%064x" % (0xbeef0000 + i * 7919)
		entries.append({"address": who, "score": 14200 - i * 1150, "wave": maxi(10 - i, 1), "kills": 40 - i * 3, "ms": 260_000 - i * 19_000, "level": 14 - i})
		hunts.append({"address": who, "score": 0, "wave": 1 + floori((431_700 - i * 33_100) / 25_000.0), "kills": 58 - i * 4, "ms": 431_700 - i * 33_100, "level": 14 - i})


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


func run_begins(mode: String, level: int) -> void:
	opened += 1
	told.clear()
	run = {"number": opened, "mode": mode, "level": level, "score": 0, "kills": 0, "ms": 0, "wave": 0, "closed": false, "lost": "no_ticket" if fail != "" or silent else ""}
	if run["lost"] != "":
		run["number"] = 0
	fail = ""


func run_wave(fallen: Array, slams: int, ms: int, over: bool) -> void:
	if run.is_empty() or run["lost"] != "" or run["closed"]:
		return
	told.append({"fallen": fallen.duplicate(), "slams": slams, "ms": ms, "over": over})
	run["wave"] += 1
	run["ms"] = ms
	run["closed"] = over
	for kind in fallen.size():
		run["kills"] += int(fallen[kind])
		if run["mode"] == "canyon":
			run["score"] += int(fallen[kind]) * POINTS[kind]
	if run["mode"] == "canyon":
		run["score"] += slams * SLAM + (0 if over else WAVE * int(run["wave"]))


## A whole run that is over: for tests of what comes after it.
func ran(mode: String, how: Dictionary) -> void:
	run_begins(mode, 7)
	run.merge(how, true)
	run["closed"] = true


## The last run with every wave of it, for web/tests/robot_runs.mjs, which looks whether Sui would believe it.
func write_down(file: String) -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string(JSON.stringify({"mode": run["mode"], "level": run["level"], "score": run["score"], "kills": run["kills"], "waves": told}))
	f.close()


func run_state() -> Dictionary:
	if run.is_empty():
		return {"number": 0, "id": "", "waves": 0, "told": 0, "closed": false, "lost": "no_ticket"}
	return {"number": run["number"], "id": "0x%064x" % run["number"] if run["number"] > 0 else "", "waves": run["wave"], "told": run["wave"] if run["lost"] == "" else 0, "closed": run["closed"], "lost": run["lost"]}


func rank_run(pressed: bool, back: Callable) -> void:
	if fail == "" and not silent:
		if run.is_empty() or run["lost"] != "":
			fail = "no_ticket" if run.is_empty() else str(run["lost"])
		elif address == "":
			fail = "sign_in"
		elif not pressed and address.ends_with("51054"):     # (Google signs without a question)
			fail = "prove"
	_answer(back, func() -> Dictionary:
		var list := hunts if run["mode"] == "hunt" else entries
		var by := "ms" if run["mode"] == "hunt" else "score"
		var old := list.find_custom(func(e: Dictionary) -> bool: return e["address"] == address)
		var best := old < 0 or int(list[old][by]) < int(run[by])
		if best:
			signed.append(str(run["number"]))
			if old >= 0:
				list.remove_at(old)
			var at := list.find_custom(func(e: Dictionary) -> bool: return int(e[by]) < int(run[by]))
			list.insert(at if at >= 0 else list.size(), {"address": address, "score": run["score"], "wave": run["wave"], "kills": run["kills"], "ms": run["ms"], "level": run["level"]})
		return {"rank": 1 + list.find_custom(func(e: Dictionary) -> bool: return e["address"] == address), "best": best})


func read_board(which: String, back: Callable) -> void:
	_answer(back, func() -> Dictionary:
		var out := []
		var own: Variant = null
		for e: Dictionary in (hunts if which == "hunt" else entries):
			var p := str(e["address"])
			var prof: Dictionary = profiles.get(p, {"name": "", "face": -1})
			out.append(e.merged({"rank": out.size() + 1, "short": p.left(6) + "..." + p.right(4), "name": prof["name"], "face": prof["face"], "yeti": prof.get("yeti", ""), "you": p == address, "run": p}))
			if p == address:
				own = out.back()
		return {"entries": out.slice(0, 20), "you": own})


func _answer(back: Callable, work: Callable) -> void:
	if silent:
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.create_timer(delay, true, false, true).timeout
	var error := fail
	fail = ""
	back.call([JSON.stringify({"ok": false, "error": error} if error != "" else {"ok": true, "data": work.call()})])
