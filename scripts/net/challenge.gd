class_name Challenge
extends RefCounted
## "Beat my score": a link a player sends to a friend, which opens the game with that score to beat. The page makes and reads it
## (web/public/challenge.js); without that script there is no challenge and nothing to share.

static var _looked := false
static var _target := {}
static var _page: JavaScriptObject
static var _open: Array[JavaScriptObject] = []     ## callbacks waiting for an answer
static var pretend := {}                           ## tests: {"target": {...}, "answer": "copied"}


## {"score", "name" ("" = we don't know who), "face"}, or {} when the game wasn't opened with a challenge.
static func target() -> Dictionary:
	if not _looked:
		_looked = true
		_page = SuiLink.on_page("LofiChallenge")
	var said: Variant = pretend.get("target")
	if _page:
		said = JSON.parse_string(str(_page.target()))  # (asked again each time: the name comes a moment later)
	_target = {}
	if said is Dictionary and SuiLink._whole(said.get("score")) > 0:
		var letters := ""
		for c in SuiLink._plain(said.get("name", ""), SuiLink.NAME_MAX):
			if SuiLink.name_letter(c):
				letters += c
		_target = {"score": SuiLink._whole(said["score"]), "name": letters.strip_edges(), "face": SuiLink._face(said.get("face"), "0")}
	return _target


static func who() -> String:
	var name := str(target().get("name", ""))
	return name if name != "" else "A friend"


static func can_share() -> bool:
	target()
	return _page != null or not pretend.is_empty()


## The answer: "shared", "copied", "cancelled" or "blocked" (the browser wants a click or a key first).
static func share(points: int) -> String:
	if not _page:
		return str(pretend.get("answer", "blocked"))
	var r := SuiLink.Reply.new()
	var back := JavaScriptBridge.create_callback(func(args: Array) -> void: r.finish({"how": str(args[0]) if args.size() > 0 else ""}))
	_open.append(back)
	_page.share(points, SuiLink.address() if SuiLink.available() else "", back)
	if not r.over:
		(Engine.get_main_loop() as SceneTree).create_timer(120.0, true, false, true).timeout.connect(r.finish.bind({"how": "cancelled"}))
		await r.done
	_open.erase(back)
	return str(r.answer["how"])
