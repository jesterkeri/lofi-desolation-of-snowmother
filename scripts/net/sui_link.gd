class_name SuiLink
extends RefCounted
## The game's side of sign-in and the leaderboards. The work is done by web/sui_bridge.js, which puts `LofiSui` on the
## page; this asks it things and checks every answer (names and numbers from outside are not to be trusted).
##   if SuiLink.available()... false = no bridge on the page: sign-in off, everything else plays
##   var answer := await SuiLink.board("canyon") {"ok": true, "data": {...}} or {"ok": false, "error": "offline"}
##   SuiLink.words(answer["error"]) what to tell the player
##   SuiLink.run_begins(), run_wave(), rank_run() a run of survival is written to Sui while it is played (RunNews does the first two)
## Outside the browser (editor, tests) a stand-in answers (PretendSui). In a web build there is never a stand-in.

const ON_BOARD := 20                               ## rows that are shown
const PLACES := 100                                ## players on each leaderboard (PLACES in move/sources/runs.move)
const NAME_MIN := 3                                ## as in web/lib/profiles.js, which has the last word
const NAME_MAX := 16
const FACES := 15                                  ## the pictures in art/ui/faces/faces.png

const YETIS := 5555                                ## Mystic Yetis, Lofi's own NFTs (web/lib/yetis.js)

static var me := {}                                ## the signed-in player's profile once the page told us: {"of", "name", "face", "yeti"}; name "" = none yet
static var _yetis := {}                            ## what yetis() has found, and for whom: {"of", "keys", "frozen", "more"}

static var _js: JavaScriptObject
static var _next_look := 0                         ## when the page is asked again: its Sui part loads beside the game, and on a bad connection it may come later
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
	if _js == null and Time.get_ticks_msec() >= _next_look:
		_next_look = Time.get_ticks_msec() + 1000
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


# --- a run of survival, and the two leaderboards (both on Sui: move/sources/runs.move) --------------------------------------

static var played := ""                           ## the kind of survival that was played last since the page was opened: the leaderboard opens on it


## Survival begins ("canyon" or "hunt"), with a Lofi of this level: Sui opens a run. Nothing waits for this.
static func run_begins(mode: String, level: int) -> void:
	played = mode
	if _page():
		_js.runBegins(mode, level)
	elif pretend():
		_pretend.run_begins(mode, level)


## A wave is over: how many of each kind have fallen in it (RunNews.KINDS), how many of them to the slam, and the run's clock. over = Lofi fell in it.
static func run_wave(fallen: Array[int], slams: int, ms: int, over: bool) -> void:
	if _page():
		_js.runWave(JSON.stringify(fallen), slams, ms, over)
	elif pretend():
		_pretend.run_wave(fallen.duplicate(), slams, ms, over)


## What Sui knows of the last run: {"number" (0 = not opened yet), "id" (where it is on Sui, "" = not opened yet), "waves" (what the game has told), "told" (what Sui knows of it), "closed",
## "lost"}. lost = an error: this run can't be ranked any more.
static func run_state() -> Dictionary:
	var said: Variant = JSON.parse_string(str(_js.runState())) if _page() else (_pretend.run_state() if pretend() else null)
	if not said is Dictionary:
		return {"number": 0, "id": "", "waves": 0, "told": 0, "closed": false, "lost": "off"}
	return {"number": _whole(said.get("number")), "id": _id(said.get("id")), "waves": _whole(said.get("waves")), "told": _whole(said.get("told")), "closed": said.get("closed") is bool and said["closed"],
		"lost": _plain(said.get("lost", ""), 40)}


## The last run is over and wants its place. The answer's data: {"rank", "best"}: the player's place with their best run (0 = not among the best 100), and whether this one is their best.
## Nothing is sent for one that isn't. The same run may be sent again. `pressed`: the player has just asked for this. A wallet has to sign, and it is only opened then: otherwise the error
## is "prove". Tell them, and send it again when they press. With Google they notice nothing.
static func rank_run(pressed := false) -> Dictionary:
	var a := await _ask(150.0, func(r: Reply) -> void:
		if _page():
			_js.rankRun(pressed, r.callback)
		else:
			_pretend.rank_run(pressed, r.from_page))
	if a["ok"]:
		a["data"] = {"rank": clampi(_whole(a["data"].get("rank")), 0, PLACES), "best": a["data"].get("best") is bool and a["data"]["best"]}
	return a


## A leaderboard, "canyon" or "hunt", for guests too. The answer's data: {"entries": [{"rank", "name" ("" = no profile), "short", "address", "face", "yeti" ("" = none), "you", "score",
## "wave" (the one he fell in), "kills", "ms", "level", "run" (its ID on Sui)}], "you"}: the first 20, and the player's own row however far down it is, {} when they have none.
static func board(which := "canyon") -> Dictionary:
	var a := await _ask(20.0, func(r: Reply) -> void:
		if _page():
			_js.readBoard(which, r.callback)
		else:
			_pretend.read_board(which, r.from_page))
	if a["ok"]:
		if not a["data"].get("entries") is Array:
			return {"ok": false, "error": "failed"}
		a["data"] = _rows(a["data"])
	return a


static func _rows(said: Dictionary) -> Dictionary:
	var out: Array[Dictionary] = []
	for e: Variant in (said["entries"] as Array).slice(0, ON_BOARD):
		if e is Dictionary:
			out.append(_row(e))
			out.back()["rank"] = out.size()
	return {"entries": out, "you": _row(said["you"]) if said.get("you") is Dictionary else {}}


static func _row(e: Dictionary) -> Dictionary:
	var short := _plain(e.get("short", ""), 24)
	return {"rank": clampi(_whole(e.get("rank")), 1, PLACES), "name": _plain(e.get("name", ""), NAME_MAX), "short": short, "address": _plain(e.get("address", ""), 66),
		"face": _face(e.get("face"), short), "yeti": _yeti(e.get("yeti")), "you": e.get("you") is bool and e["you"], "score": _whole(e.get("score")), "wave": maxi(_whole(e.get("wave")), 1),
		"kills": _whole(e.get("kills")), "ms": _whole(e.get("ms")), "level": clampi(_whole(e.get("level")), 1, Growth.TOP), "run": _plain(e.get("run", ""), 66)}


## An object's address on Sui, or "".
static func _id(v: Variant) -> String:
	var t := str(v)
	return t if t.length() == 66 and t.begins_with("0x") and Array(t.substr(2).split("")).all(func(c: String) -> bool: return c in "0123456789abcdef") else ""


## Opens the page on which everybody can look at the runs behind a leaderboard (web/public/proof.html), beside the game: `which` = "canyon", "hunt" or one run's ID. Browsers only do
## that right after a click, a tap or a key.
static func show_proof(which: String) -> void:
	if pretend() != null:
		_pretend.proof_shown.append(which)
	elif _page():
		JavaScriptBridge.eval("window.open('proof.html#%s', '_blank')" % which, true)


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
		"run_refused", "bad_run", "bad_ticket":
			return "The leaderboard did not accept this run."
		"sign_in":
			return "Sign in to put your run on the leaderboard."
		"prove":
			return "Your wallet has to sign that this run is yours. It costs nothing."
		"no_ticket":
			return "There was no connection when this run began, so it can't go on the leaderboard. The next one can."
		"old_ticket":
			return "This run began too long ago for the leaderboard."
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
