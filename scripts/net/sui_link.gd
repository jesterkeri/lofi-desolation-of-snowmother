class_name SuiLink
extends RefCounted
## The game's side of sign-in and the leaderboard. The work is done by web/sui_bridge.js, which puts `LofiSui` on the
## page; this asks it things and checks every answer (names and numbers from outside are not to be trusted).
##   if SuiLink.available()... false = no bridge on the page: sign-in off, everything else plays
##   var answer := await SuiLink.submit(run) {"ok": true, "data": {...}} or {"ok": false, "error": "offline"}
##   SuiLink.words(answer["error"]) what to tell the player
##   SuiLink.hunt_begins(), send_hunt(run), fetch_hunt() the hunt's own ranking, which is on our server and not on the chain
## Outside the browser (editor, tests) a stand-in answers (PretendSui). In a web build there is never a stand-in.

const ON_BOARD := 20
const HUNTS_KEPT := 500                            ## places in the hunt's ranking (web/lib/hunts.js); its first ON_BOARD are shown
const NAME_MIN := 3                                ## as in web/lib/profiles.js, which has the last word
const NAME_MAX := 16
const FACES := 15                                  ## the pictures in art/ui/faces/faces.png

const YETIS := 5555                                ## Mystic Yetis, Lofi's own NFTs (web/lib/yetis.js)

static var me := {}                                ## the signed-in player's profile once the page told us: {"of", "name", "face", "yeti"}; name "" = none yet
static var _yetis := {}                            ## what yetis() has found, and for whom: {"of", "keys", "frozen", "more"}

static var _js: JavaScriptObject
static var _looked := false                        ## the page was asked once; its scripts load before the game
static var _pretend: PretendSui
static var _app := ""                              ## wallet_app(), once the page was asked
static var _open: Array[Reply] = []                ## asked and not answered; JavaScript's callback must be kept that long


## One question to the page and its answer.
class Reply extends RefCounted:
	signal done
	var over := false
	var answer := {}
	var callback: JavaScriptObject

	func from_page(args: Array) -> void:
		SuiLink._open.erase(self)
		var said: Variant = JSON.parse_string(str(args[0])) if args.size() > 0 else null
		if said is Dictionary and said.get("ok") == true and said.get("data") is Dictionary:
			finish({"ok": true, "data": said["data"]})
		else:
			finish({"ok": false, "error": str(said.get("error", "failed")) if said is Dictionary else "failed"})

	func finish(what: Dictionary) -> void:
		if over:
			return                                      # it already took too long and the player was told
		over = true
		answer = what
		done.emit()


static func available() -> bool:
	return _page() != null or pretend() != null


## The stand-in, outside the browser only.
static func pretend() -> PretendSui:
	if OS.has_feature("web"):
		return null
	if _pretend == null:
		_pretend = PretendSui.new()
	return _pretend


static func _page() -> JavaScriptObject:
	if not _looked:
		_looked = true
		_js = on_page("LofiSui")
	return _js


## Something our own page scripts put on the page, or null. Godot logs an error when it is asked for one that isn't
## there, so look first. `name` is always one of our own fixed names.
static func on_page(name: String) -> JavaScriptObject:
	# (Compare text: a true from the page arrives as the number 1, and 1 == true is false here.)
	if not OS.has_feature("web") or str(JavaScriptBridge.eval("typeof window.%s" % name, true)) != "object":
		return null
	return JavaScriptBridge.get_interface(name)


## [{"id", "name", "google"}], Google first.
static func wallets() -> Array[Dictionary]:
	var list: Variant = null
	if _page():
		list = JSON.parse_string(str(_js.listWallets()))
	elif pretend():
		list = _pretend.wallets
	var out: Array[Dictionary] = []
	if list is Array:
		for w: Variant in list:
			if w is Dictionary and w.get("id") is String:
				out.append({"id": w["id"], "name": _plain(w.get("name", "Wallet"), 28), "google": w.get("google") == true})
	return out


## The signed-in player's address, "" for a guest.
static func address() -> String:
	if _page():
		return str(_js.address())
	return _pretend.address if pretend() else ""


static func short_address() -> String:
	var a := address()
	return a.left(6) + "..." + a.right(4) if a != "" else ""


## On a phone a wallet is an app of its own, and the browser has none. The page knows the way into it (tools/web/index.loader.js).
static func wallet_app() -> bool:
	if pretend() != null:
		return _pretend.phone
	if _app == "":
		_app = "yes" if str(JavaScriptBridge.eval("window.LofiLoader && LofiLoader.wallet ? LofiLoader.wallet(false) : ''", true)) == "yes" else "no"
	return _app == "yes"


static func show_wallet_app() -> void:
	if pretend() != null:
		_pretend.shown_the_way += 1
	else:
		JavaScriptBridge.eval("LofiLoader.wallet(true)", true)


static func sign_in(id: String) -> Dictionary:
	return await _ask(180.0, func(r: Reply) -> void:
		if _page():
			_js.signIn(id, r.callback)
		else:
			_pretend.sign_in(id, r.from_page))


## His saved game goes with the profile from now on (SaveLink). Google signs for that without a word, a wallet asks him.
static func keep_game() -> Dictionary:
	return await _ask(120.0, func(r: Reply) -> void:
		if _page():
			_js.keepGame(r.callback)
		else:
			_pretend.keep_game(r.from_page))


static func sign_out() -> Dictionary:
	me = {}
	_yetis = {}
	return await _ask(15.0, func(r: Reply) -> void:
		if _page():
			_js.signOut(r.callback)
		else:
			_pretend.sign_out(r.from_page))


## The player's own profile. The answer's data: {"name", "face", "yeti"}, name "" when they have none yet. Asked once, then known.
static func profile() -> Dictionary:
	if known():
		return {"ok": true, "data": me}
	return _take_profile(address(), await _ask(12.0, func(r: Reply) -> void:
		if _page():
			_js.myProfile(r.callback)
		else:
			_pretend.my_profile(r.from_page)))


## Has the page told us about this player's profile?
static func known() -> bool:
	return address() != "" and me.get("of") == address()


## Google signs without asking; a wallet shows the player what they sign. `yeti` = one of the keys from yetis(), "" = none. The server looks whether it is really theirs.
static func save_profile(player: String, face: int, yeti := "") -> Dictionary:
	return _take_profile(address(), await _ask(120.0, func(r: Reply) -> void:
		if _page():
			_js.saveProfile(player, face, yeti_number(yeti), r.callback)
		else:
			_pretend.save_profile(player, face, yeti_number(yeti), r.from_page)))


## The Mystic Yetis in the player's wallet. The answer's data: {"keys", "frozen", "more"}: a key for each one that can be a face, how many are still frozen, and how many didn't fit in.
## The key says which yeti it is (yeti_number) and opens its picture (YetiFaces). Asked once, then known. Google players have none: theirs is an address made for this game.
static func yetis() -> Dictionary:
	if address() != "" and _yetis.get("of") == address():
		return {"ok": true, "data": _yetis}
	var of := address()
	var a := await _ask(25.0, func(r: Reply) -> void:
		if _page():
			_js.myYetis(r.callback)
		else:
			_pretend.my_yetis(r.from_page))
	if a["ok"]:
		var keys: Array[String] = []
		var list: Variant = a["data"].get("yetis")
		if list is Array:
			for y: Variant in (list as Array).slice(0, 60):
				var key := _yeti(y.get("key")) if y is Dictionary else ""
				if key != "" and not keys.has(key):
					keys.append(key)
		a["data"] = {"of": of, "keys": keys, "frozen": _whole(a["data"].get("frozen")), "more": _whole(a["data"].get("more"))}
		if of == address():
			_yetis = a["data"]
	return a


## The picture that belongs to a key: {"picture"}, base64 of a WebP. The first time it can take a while.
static func yeti_picture(key: String) -> Dictionary:
	return await _ask(150.0, func(r: Reply) -> void:
		if _page():
			_js.yetiPicture(key, r.callback)
		else:
			_pretend.yeti_picture(key, r.from_page))


## "1418-0a1b2c3d4e5f6071" -> 1418
static func yeti_number(key: String) -> int:
	return int(key.get_slice("-", 0))


## A key from outside, or "" when it isn't one.
static func _yeti(key: Variant) -> String:
	if not key is String or (key as String).length() > 21:
		return ""
	var parts := (key as String).split("-")
	var fine := parts.size() == 2 and parts[0] == str(int(parts[0])) and int(parts[0]) >= 1 and int(parts[0]) <= YETIS and parts[1].length() == 16
	return key if fine and Array(parts[1].split("")).all(func(c: String) -> bool: return c in "0123456789abcdef") else ""


static func _take_profile(of: String, a: Dictionary) -> Dictionary:
	if a["ok"]:
		a["data"] = {"of": of, "name": _plain(a["data"].get("name", ""), NAME_MAX), "face": _face(a["data"].get("face"), of), "yeti": _yeti(a["data"].get("yeti"))}
		if of == address():
			me = a["data"]
	return a


## A player without a profile gets a face that is always the same one, from the end of the address.
static func _face(n: Variant, of: String) -> int:
	var face := int(n) if n is float or n is int else -1
	return face if face >= 0 and face < FACES else of.right(4).hex_to_int() % FACES


## Letters for a player's name; the server checks again. Latin with accents (and Yoruba's and Igbo's dots), digits, _ -. '
static func name_letter(c: String) -> bool:
	var n := c.unicode_at(0)
	return c in " _.-'" or n >= 48 and n < 58 or n >= 65 and n < 91 or n >= 97 and n < 123 \
		or n >= 0xC0 and n < 0x250 and n != 0xD7 and n != 0xF7 or n >= 0x1E00 and n < 0x1F00


## On phones the browser's own question, with its own keyboard. null = he changed his mind.
static func ask_name(now: String) -> Variant:
	if not OS.has_feature("web"):
		return _pretend.typed if pretend() else null
	return JavaScriptBridge.eval("prompt('Your player name (%d to %d letters)', %s)" % [NAME_MIN, NAME_MAX, JSON.stringify(now)], true)


## `run` is Survival.result(): {"score", "waves" (cleared), "kills", "time_ms"}. The answer's data: {"rank"}, 0 = the
## board did not change.
static func submit(run: Dictionary) -> Dictionary:
	var a := await _ask(120.0, func(r: Reply) -> void:
		if _page():
			_js.submitScore(int(run["score"]), int(run["waves"]), int(run["kills"]), int(run["time_ms"]), r.callback)
		else:
			_pretend.submit(run, r.from_page))
	if a["ok"]:
		a["data"] = {"rank": clampi(_whole(a["data"].get("rank")), 0, ON_BOARD)}
	return a


## The board, for guests too. The answer's data: {"entries": [{"rank", "name" ("" = no profile), "short", "face", "yeti" ("" = none), "you",
## "score", "wave"}]}. "wave" is the one he fell in: the chain keeps the waves CLEARED, and he always falls in the next.
static func board() -> Dictionary:
	var a := await _ask(20.0, func(r: Reply) -> void:
		if _page():
			_js.readLeaderboard(r.callback)
		else:
			_pretend.read(r.from_page))
	if not a["ok"]:
		return a
	var raw: Variant = a["data"].get("entries")
	if not raw is Array:
		return {"ok": false, "error": "failed"}
	var out: Array[Dictionary] = []
	for e: Variant in (raw as Array).slice(0, ON_BOARD):
		if e is Dictionary:
			var short := _plain(e.get("short", ""), 24)
			out.append({"rank": out.size() + 1, "name": _plain(e.get("name", ""), NAME_MAX), "short": short, "face": _face(e.get("face"), short), "yeti": _yeti(e.get("yeti")), "you": e.get("you") == true,
				"score": _whole(e.get("score")), "wave": _whole(e.get("waves")) + 1})
	return {"ok": true, "data": {"entries": out}}


# --- the hunt's ranking: on our own server (web/lib/hunts.js) -------------------------------------------------------------

## A hunt begins. The server notes when, so that nobody can send one that is longer than it really was, and the page keeps that note. Nothing waits
## for this. Without a connection just now this hunt can't be ranked, and nothing else happens.
static func hunt_begins() -> void:
	if _page():
		_js.huntBegins()
	elif pretend():
		_pretend.hunt_begins()


## `run` is Hunt.result(): {"time_ms", "kills", "level"}. The answer's data: {"rank", "best", "entries", "you"}: the player's place with their best hunt
## (0 = not among the best 500), whether this one is their best, and the ranking as fetch_hunt gives it. The same hunt may be sent again, it counts once.
## `pressed`: the player has just asked for this. A wallet that has to sign for them once is only opened then. Otherwise the error is "prove": tell them,
## and send it again when they press.
static func send_hunt(run: Dictionary, pressed := false) -> Dictionary:
	var a := await _ask(120.0, func(r: Reply) -> void:
		if _page():
			_js.sendHunt(int(run["time_ms"]), int(run["kills"]), int(run["level"]), pressed, r.callback)
		else:
			_pretend.send_hunt(run, pressed, r.from_page))
	if a["ok"]:
		var said: Dictionary = a["data"]
		a["data"] = _hunts(said)
		a["data"]["rank"] = clampi(_whole(said.get("rank")), 0, HUNTS_KEPT)
		a["data"]["best"] = said.get("best") is bool and said["best"]
	return a


## The ranking, for guests too. The answer's data: {"entries": [{"rank", "name" ("" = no profile), "short", "address", "face", "yeti", "you", "ms", "wave", "kills",
## "level"}], "you"}: the first 20, and the player's own row however far down it is, {} when they have none. The same time is the same place.
static func fetch_hunt() -> Dictionary:
	var a := await _ask(20.0, func(r: Reply) -> void:
		if _page():
			_js.readHunts(r.callback)
		else:
			_pretend.read_hunts(r.from_page))
	if a["ok"]:
		if not a["data"].get("entries") is Array:
			return {"ok": false, "error": "failed"}
		a["data"] = _hunts(a["data"])
	return a


## Whose place a hunt would get, "" = nobody's: they have to sign in first. A sign-in runs out after a day or two, but a browser in which they have signed
## for their saved game goes on knowing them (SaveLink), and there send_hunt works without signing in again.
static func ranked_as() -> String:
	if address() != "":
		return address()
	var copies := SaveLink.page()
	var owner := str(copies.whose()) if copies else ""
	return owner if owner.begins_with("0x") else ""


static func _hunts(said: Dictionary) -> Dictionary:
	var out: Array[Dictionary] = []
	var raw: Variant = said.get("entries")
	if raw is Array:
		for e: Variant in (raw as Array).slice(0, ON_BOARD):
			if e is Dictionary:
				var row := _hunt(e)
				row["rank"] = clampi(row["rank"], out.back()["rank"] if out else 1, out.size() + 1)
				out.append(row)
	return {"entries": out, "you": _hunt(said["you"]) if said.get("you") is Dictionary else {}}


static func _hunt(e: Dictionary) -> Dictionary:
	var short := _plain(e.get("short", ""), 24)
	return {"rank": clampi(_whole(e.get("rank")), 1, HUNTS_KEPT), "name": _plain(e.get("name", ""), NAME_MAX), "short": short, "address": _plain(e.get("address", ""), 66),
		"face": _face(e.get("face"), short), "yeti": _yeti(e.get("yeti")), "you": e.get("you") is bool and e["you"], "ms": _whole(e.get("ms")), "wave": maxi(_whole(e.get("wave")), 1), "kills": _whole(e.get("kills")),
		"level": clampi(_whole(e.get("level")), 1, Growth.TOP)}


## Asks, and waits for the answer or for `seconds`, whichever comes first.
static func _ask(seconds: float, start: Callable) -> Dictionary:
	if not available():
		return {"ok": false, "error": "off"}
	var r := Reply.new()
	_open.append(r)
	if _page():
		r.callback = JavaScriptBridge.create_callback(r.from_page)
	start.call(r)
	if not r.over:
		var tree := Engine.get_main_loop() as SceneTree
		tree.create_timer(seconds, true, false, true).timeout.connect(r.finish.bind({"ok": false, "error": "no_answer"}))
		await r.done
	return r.answer


## Text from outside: plain letters only, not too long.
static func _plain(text: Variant, most: int) -> String:
	var out := ""
	for c in str(text).left(most):
		var n := c.unicode_at(0)
		if n >= 32 and n < 0x250 and n != 127 or n >= 0x1E00 and n < 0x1F00 or n == 0x2026:
			out += c
	return out


static func _whole(n: Variant) -> int:
	return maxi(int(n), 0) if n is float or n is int else 0


## What to tell the player.
static func words(error: String) -> String:
	match error:
		"cancelled":
			return "Cancelled. Nothing was sent."
		"popup_blocked":
			if InputDevice.scheme() == "touch":            # (a phone's app that shows pages itself, as after a tap on a link)
				return "This browser doesn't open the sign-in window. Open the game in Safari or Chrome itself, and sign in there."
			return "Your browser blocked the sign-in window. Click or tap the name instead of using a controller, or allow pop-ups for this page."
		"not_signed_in":
			return "You are signed out. Sign in and try again."
		"offline":
			return "No connection. Check your internet and try again."
		"slow_down":
			return "Too many tries. Wait a minute, then try again."
		"daily_limit":
			return "You have sent all your runs for today. Come back tomorrow."
		"game_daily_limit":
			return "The leaderboard is full for today. Come back tomorrow."
		"month_full":
			return "The leaderboard takes no more scores this month. You can still play."
		"bad_name":
			return "A name needs %d to %d letters or numbers." % [NAME_MIN, NAME_MAX]
		"name_refused":
			return "That name is not allowed. Try another one."
		"profile_limit":
			return "You have changed your profile a lot today. Try again tomorrow."
		"not_your_yeti":
			return "That Mystic Yeti isn't in this wallet any more. Choose another picture."
		"yeti_frozen":
			return "That Mystic Yeti is still frozen. You can use it here once it is revealed."
		"yeti_unknown":
			return "Sui doesn't answer right now, so we can't look for Mystic Yetis. Try again in a minute."
		"wallet_cannot_sign":
			return "This wallet can't sign for you here. Try another one, or Google."
		"impossible_run", "run_refused", "bad_run", "bad_ticket", "used_ticket":
			return "The leaderboard did not accept this run."
		"sign_in":
			return "Sign in to put your hunt on the leaderboard."
		"prove":
			return "Your wallet has to sign once, so that we know the hunt is yours. It costs nothing."
		"no_ticket":
			return "There was no connection when this hunt began, so it can't go on the leaderboard. The next one can."
		"old_ticket":
			return "This hunt began too long ago for the leaderboard."
		"expired":
			return "That took too long. Try again."
		"no_answer":
			return "No answer yet. Look at the leaderboard before you try again: your run may be there."
		"wrong_network":
			return "Switch your wallet to Sui Testnet, then try again."
		"wallet_changed_transaction":
			return "This wallet did not work with the leaderboard. Try another one."
		"off", "not_set_up":
			return "The leaderboard is not open right now."
	return "That didn't work. Try again."
