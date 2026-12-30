class_name ScoreScreens
extends CanvasLayer
## The end of a survival run, the sign-in list and the leaderboard. They look like the game menu
## (PauseMenu): the screen behind dimmed evenly, a title with a thin rule and a list on the left with the chosen
## row on the kit's slanted plate, the details on the right, button hints at the bottom. All HUD kit and Crimson Pro.
##   ScoreScreens.open_board(get_tree()) the leaderboard from anywhere (a menu, the title screen); guests can read it. It has two tabs, both on Sui: the canyon's scores and
##                                           the hunt's times. open_board(tree, "hunt") opens on that one, without a name on the one that fits
##   ScoreScreens.open_sign_in(get_tree()) the sign-in list, or who is signed in; account_word() names it in a menu
##   show_run(result) the end of a run (GameHud does this)
## The game is paused while they show. Nothing here ever waits for the network: every row works while an answer is due.
## Clicks and taps act when they are LET GO: phone browsers only allow the Google window then.

signal retry                                       ## "Try again" was chosen
signal closed

const ROW := Rect2(63, 0, 500, 36)                 ## a list row (x, width, height); taller on phones
const NEEDS_CLICK_LINK := "Your browser won't copy the link for a controller. Click anywhere or press Enter."
const NEEDS_CLICK := "Your browser won't open the Google window for a controller. Click anywhere or press Enter."
const NEEDS_CLICK_PROOF := "Your browser won't open a page for a controller. Click anywhere or press Enter."
const FACE_NAMES := ["Lofi", "Mother", "Elder", "Little one", "Lanky", "Toddler", "Big one", "Hide-scraper", "Wood-carrier", "Club yeti",
	"Scout", "Frost-touched", "Shaman", "Ullr", "Dire wolf"]    ## the order of art/ui/faces/faces.png (web/tools/make_faces.py)
const FACE_BACK := Color8(52, 66, 88)               ## behind them (make_faces.py, BACK)
const NAMES_A := ["Snow", "Frost", "Ice", "Storm", "Bone", "Moon", "Stone", "Ash", "Pine", "Winter"]
const NAMES_B := ["Tusk", "Fang", "Horn", "Paw", "Walker", "Drifter", "Howler", "Hunter", "Mane", "Claw"]
const HOLD := 0.6                                  ## seconds before the first press counts: he was still swinging

var view := "":                                    ## "" (hidden), "over", "sign_in" or "board"
	set(to):
		if (to == "board") != (view == "board"):
			_corner(to == "board")
		view = to
var run := {}                                      ## the run on the card: {"score", "waves", "wave", "kills", "time_ms"}
var rank := -1                                     ## his place on the leaderboard: -1 = not sent, 0 = sent, but it keeps only the best hundred
var best := false                                  ## this run is his best there
var lost := ""                                     ## why this run can't go on it at all (SuiLink.words)
var number := 0                                    ## its number on Sui, 0 = Sui doesn't have all of it (yet)
var proof := ""                                    ## where it is on Sui: the proof page shows it. "" = nowhere, there was no connection when it began
var busy := ""                                     ## what we are waiting for, in words
var note := ""                                     ## the last thing that went wrong, in words
var focus := 0
var entries: Array[Dictionary] = []                ## the canyon's leaderboard
var own_entry := {}                                ## the player's own row there, however far down it is
var board_state := ""                              ## "loading", "ready" or an error in words
var which := "canyon"                              ## the tab of the board: "canyon" or "hunt"
var _choosing := false                             ## a menu has opened it and asks for neither: both are fetched, and the one that fits is shown (_fitting)
var hunts: Array[Dictionary] = []                  ## the hunt's
var own_hunt := {}
var hunts_state := ""
var _and_back := false                             ## another page only wants a sign-in from us: then this one closes again
var _trail: Array[String] = []                     ## the views Back returns to, the last one first
var _send_after := false                           ## he signed in to send this run
var _run_no := 0                                   ## answers for an older run are ignored
var _wallets: Array[Dictionary] = []
var _t := 0.0
var _pressed := ""
var draft_name := ""                               ## the profile screen: what he has chosen so far
var draft_face := 0
var draft_yeti := ""                               ## one of his Mystic Yetis instead (a key, see SuiLink.yetis), "" = none; draft_face stays underneath
var yetis: Array[String] = []                      ## those he can choose from
var yetis_state := ""                              ## "loading", "ready" or an error in words
var _frozen := 0                                   ## and how many of his are still frozen
var _yetis_from := 0                               ## the first of the five that show
var typing := false
var picking := false                               ## he is in the pictures: the stick goes from one to the next there, and A or B leads back to the list
var _face_before := 0                              ## ours when he went in, which stays underneath a yeti
var _setup := false                                ## the first time: he has no profile yet
var _at_click := Callable()                        ## what a controller chose and the browser only allows after a click or a key
var _hits: Array[Dictionary] = []
var _tex := {}
var _font: Font
var _back: ColorRect
var _canvas: Control


## run_to_prove: somebody has pressed for the proof of this run (HuntPage), with a finger or a controller. A browser opens a page only when the finger is lifted, or for a click or a key.
static func open_board(tree: SceneTree, tab := "", run_to_prove := "") -> ScoreScreens:
	var s := ScoreScreens.new()
	s._choosing = tab == "" and SuiLink.played == ""
	s.which = tab if tab != "" else ("canyon" if s._choosing else SuiLink.played)
	tree.root.add_child(s)
	s.closed.connect(s.queue_free)
	s.show_board()
	if run_to_prove != "":
		s.proof = run_to_prove
		s.focus = maxi(s.rows().find_custom(func(r: Dictionary) -> bool: return r["do"] == "proof"), 0)
		s._at_click = s._show_proof
		s.note = NEEDS_CLICK_PROOF if InputDevice.scheme() == "pad" else ""
	return s


## Sign-in from anywhere, with no run to send. Signed in already: his profile, with Sign out. and_back = it closes as soon as he is signed in (HuntPage).
static func open_sign_in(tree: SceneTree, and_back := false) -> ScoreScreens:
	var s := ScoreScreens.new()
	s._and_back = and_back
	tree.root.add_child(s)
	s.closed.connect(s.queue_free)
	if SuiLink.address() != "":
		s.show_profile()
	else:
		s._ask_sign_in(false)
	return s


## What a menu calls that entry. "" = there is no sign-in on this page, so leave the entry out.
static func account_word() -> String:
	if not SuiLink.available():
		return ""
	return "Sign in" if SuiLink.address() == "" else "Profile"


func _init() -> void:
	layer = 45
	name = "ScoreScreens"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_font = load(StoryHud.FONT)
	_tex["faces"] = load("res://art/ui/faces/faces.png")
	for n in ["plate_cap_l", "plate_mid", "plate_cap_r", "bullet", "ring_thin"]:
		_tex[n] = load(StoryHud.KIT + n + ".png")
	_back = ColorRect.new()
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.color = PauseMenu.DIM
	add_child(_back)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_canvas.draw.connect(_draw_screen)
	add_child(_canvas)
	visible = view != ""


func _exit_tree() -> void:
	if view == "board":
		_corner(false)
	if view != "":
		get_tree().paused = false


func _process(delta: float) -> void:
	if view != "":
		_t += delta / maxf(Engine.time_scale, 0.01)
		_canvas.queue_redraw()
		if not typing:
			_walk(MenuSteps.held(delta))                 # the stick, and what is held down
		_look -= delta
		if view == "over" and _look <= 0.0:
			_look_at_the_run()
	elif _waiting:
		_look -= delta
		if _look <= 0.0:
			_look = 0.1
			if not _page_covers():
				_waiting = false
				_go("challenge")


# --- Opening and closing ------------------------------------------------------------------------------------------

func show_run(result: Dictionary) -> void:
	run = result
	rank = -1
	best = false
	lost = ""
	number = 0
	proof = ""
	note = ""
	busy = ""
	_run_no += 1
	_trail.clear()
	_go("over")
	_look_at_the_run()
	if SuiLink.address() != "" and not SuiLink.known():
		SuiLink.profile()                              # so the card can offer him one


## Has Sui heard of all of it by now? Or can it never be ranked, because there was no connection when it began?
func _look_at_the_run() -> void:
	_look = 0.5
	if not SuiLink.available() or number > 0 and rank >= 0:
		return
	var is_ := SuiLink.run_state()
	number = is_["number"] if is_["closed"] else 0
	var at: String = is_["id"] if is_["lost"] == "" else ""       # (known since the run began, so its line is there from the first moment)
	if rank < 0 and busy == "" and is_["lost"] != lost or at != proof:
		var on := str(rows()[clampi(focus, 0, rows().size() - 1)]["do"])
		if rank < 0 and busy == "":
			lost = is_["lost"]
		proof = at
		focus = maxi(rows().find_custom(func(row: Dictionary) -> bool: return row["do"] == on), 0)      # (a row may have come or gone, and the chosen one stays the chosen one)


func show_board() -> void:
	_enter("board")
	if _choosing:
		_choose()
	else:
		_fetch()


func _choose() -> void:
	_fetch_board()
	_fetch_hunts()
	while _choosing and is_inside_tree() and "loading" in [board_state, hunts_state]:
		await get_tree().process_frame
	if _choosing and is_inside_tree():
		_choosing = false
		which = _fitting()


## Where he stands himself, or else where anybody stands. The canyon when both will do. (29 Dec: somebody was number 1 of the hunt and found the leaderboard empty, because it always
## opened on the canyon's tab.)
func _fitting() -> String:
	return "hunt" if own_entry.is_empty() and not own_hunt.is_empty() or entries.is_empty() and not hunts.is_empty() else "canyon"


func show_profile() -> void:
	_enter("profile")
	_fill_profile()
	_fetch_board()                                     # for his best run
	if SuiLink.known():
		return
	busy = "Fetching your profile"
	var answer := await SuiLink.profile()
	if not is_inside_tree() or view != "profile":
		return
	busy = ""
	if answer["ok"]:
		_fill_profile()
	else:
		note = SuiLink.words(answer["error"])


func _fill_profile() -> void:
	typing = false
	picking = false
	_setup = SuiLink.known() and SuiLink.me["name"] == ""
	draft_name = SuiLink.me["name"] if SuiLink.known() else ""
	draft_face = SuiLink.me["face"] if SuiLink.known() else SuiLink._face(-1, SuiLink.address())
	draft_yeti = SuiLink.me["yeti"] if SuiLink.known() else ""
	if draft_name == "":
		_other_name()
	if SuiLink.known():
		_fetch_yetis()


## The Mystic Yetis in his wallet. Nothing waits for them: they join the pictures when they are found.
func _fetch_yetis() -> void:
	yetis.assign([draft_yeti] if draft_yeti != "" else [])
	_yetis_from = 0
	_frozen = 0
	yetis_state = "loading"
	var of := SuiLink.address()
	var answer := await SuiLink.yetis()
	if not is_inside_tree() or SuiLink.address() != of:
		return
	if not answer["ok"]:
		yetis_state = SuiLink.words(answer["error"])
		return
	var chosen: Array = yetis.filter(func(y: String) -> bool: return not answer["data"]["keys"].has(y))      # (one that has just been sold stays until he chooses again)
	yetis.assign(chosen + answer["data"]["keys"])
	_frozen = answer["data"]["frozen"]
	yetis_state = "ready"
	_show_yeti()


## Five fit side by side. Turns to the five with the chosen one among them.
func _show_yeti() -> void:
	var at := yetis.find(draft_yeti)
	if at >= 0:
		_yetis_from = at / 5 * 5


## A made-up one, so nobody has to type (a controller can't).
func _other_name() -> void:
	var old := draft_name
	while draft_name == old:
		draft_name = "%s %s" % [NAMES_A.pick_random(), NAMES_B.pick_random()]


func _changed() -> bool:
	return not SuiLink.known() or draft_name.strip_edges() != SuiLink.me["name"] or draft_face != SuiLink.me["face"] or draft_yeti != SuiLink.me["yeti"]


func _save_profile() -> void:
	typing = false
	draft_name = draft_name.strip_edges()
	if draft_name.length() < SuiLink.NAME_MIN:
		note = SuiLink.words("bad_name")
		return
	note = ""
	busy = "Saving your profile"
	var answer := await SuiLink.save_profile(draft_name, draft_face, draft_yeti)
	if not is_inside_tree() or view != "profile":
		return
	busy = ""
	if not answer["ok"]:
		note = SuiLink.words(answer["error"])
	elif _setup:
		_after_sign_in()
	else:
		Sound.menu("save")
		note = "Saved. The leaderboard shows it from now on."
		_fetch_board()


func _save_game_here() -> void:
	note = ""
	busy = "Your game goes with this profile from now on"
	var answer := await SuiLink.keep_game()
	if not is_inside_tree() or view != "profile":
		return
	busy = ""
	if answer["ok"]:
		Sound.menu("save")
	else:
		note = SuiLink.words(answer["error"])


func _ask_sign_in(then_send: bool) -> void:
	_wallets = SuiLink.wallets()
	note = ""
	_send_after = then_send
	_enter("sign_in")


## Opens a view on top of this one: Back returns here.
## On a phone the page's "Full screen" button lies in the top left corner of every menu. The leaderboard has its heading there.
func _corner(taken: bool) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.LofiLoader && LofiLoader.corner && LofiLoader.corner(%s)" % ("true" if taken else "false"), true)


## Is this a phone's browser, without a wallet in it? Then the wallet is an app of its own.
func _wallet_elsewhere() -> bool:
	return SuiLink.wallet_app() and not _wallets.any(func(w: Dictionary) -> bool: return not w["google"])


func _enter(to: String) -> void:
	if view != "":
		_trail.append(view)
	_go(to)


func _go(to: String) -> void:
	RankPop.away()
	view = to
	typing = false
	picking = false
	_at_click = Callable()
	focus = 0
	_t = 0.0
	_pressed = ""
	visible = true
	get_tree().paused = true


func close() -> void:
	RankPop.away()
	view = ""
	visible = false
	get_tree().paused = false
	closed.emit()


func back() -> void:
	if picking:
		_leave_pictures("ui_back")
		return
	note = ""
	if view == "over":
		return                                         # the card stays until he picks something
	Sound.menu("ui_back")
	_send_after = false
	if _trail.is_empty():
		close()
	else:
		_go(_trail.pop_back())


# --- Rows ---------------------------------------------------------------------------------------------------------

func rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match view:
		"over":
			out.append({"name": "Try again", "do": "retry"})
			if SuiLink.available():
				if rank < 0 and lost == "" and int(run.get("score", 0)) > 0:
					if SuiLink.address() != "":
						out.append({"name": "Put it on the leaderboard", "do": "send"})
					else:
						out.append({"name": "Sign in to put this score on the leaderboard", "do": "sign_in"})
				out.append({"name": "See the leaderboard", "do": "board"})
				if proof != "":
					out.append({"name": "See the proof on Sui", "do": "proof"})
				if SuiLink.address() != "":
					var new: bool = SuiLink.known() and SuiLink.me["name"] == ""
					out.append({"name": "Choose your name and picture" if new else "Your profile", "do": "profile"})
			if int(run.get("score", 0)) > 0 and Challenge.can_share():
				out.append({"name": "Challenge a friend", "do": "share"})
			out.append({"name": "Main menu", "do": "menu"})
		"challenge":
			if Progress.finished():
				out.append({"name": "Take it", "do": "take"})
			out.append({"name": "Main menu", "do": "leave"})
		"board":
			if SuiLink.available():
				if SuiLink.address() == "":
					out.append({"name": "Sign in to take part", "do": "sign_in"})
				out.append({"name": "See the proof on Sui", "do": "proof"})
		"sign_in":
			if SuiLink.address() != "" and busy == "":
				out.append({"name": "Your profile", "do": "profile"})
				out.append({"name": "See the leaderboard", "do": "board"})
				out.append({"name": "Sign out", "do": "sign_out"})
				return out
			for w in _wallets:
				out.append({"name": "Google" if w["google"] else w["name"], "do": "wallet:" + str(w["id"]), "google": w["google"]})
			if _wallet_elsewhere():
				out.append({"name": "Sui wallet", "do": "wallet_app"})
		"profile":
			out.append({"name": "Name", "do": "name", "value": draft_name + ("|" if typing and fmod(_t, 1.0) < 0.6 else "")})
			out.append({"name": "Another name", "do": "other_name"})
			out.append({"name": "Picture", "do": "face", "value": "Mystic Yeti #%d" % SuiLink.yeti_number(draft_yeti) if draft_yeti != "" else FACE_NAMES[draft_face]})
			if _setup:
				out.append({"name": "Save and go on", "do": "save"})
				out.append({"name": "Not now", "do": "skip"})
			else:
				if _changed():
					out.append({"name": "Save", "do": "save"})
				if SaveLink.kept() and not SaveLink.with_profile(SuiLink.address()):
					out.append({"name": "Save my game with this profile", "do": "keep"})
				out.append({"name": "See the leaderboard", "do": "board"})
				out.append({"name": "Sign out", "do": "sign_out"})
	return out


## `by_pad`: a controller button. Browsers never open a window for one, only for a click, a tap or a key.
func activate(by_pad := false) -> void:
	var list := rows()
	if focus < 0 or focus >= list.size() or _t < HOLD and (view == "over" and rank < 0 and busy == "" and note == "" or view == "board" and list[focus]["do"] == "proof"):
		return
	var what := str(list[focus]["do"])
	if (busy == "" or what in ["retry", "board"]) and not what in ["take", "leave"]:       # (those two have a sound of their own)
		Sound.menu("ui_choose")
	if what == "retry":
		close()
		retry.emit()
	elif what == "board":
		show_board()
	elif busy != "":
		return                                         # one thing at a time
	elif what == "profile":
		show_profile()
	elif what == "name":
		_type_name(by_pad)
	elif what == "other_name":
		note = ""
		_other_name()
	elif what == "face" and _touch():
		_next_face(1)                                  # (a finger picks them directly; this is for whoever taps the line)
	elif what == "face":
		picking = true
		_face_before = draft_face
		_show_yeti()
	elif what == "save":
		_save_profile()
	elif what == "keep":
		_save_game_here()
	elif what == "skip":
		_after_sign_in()
	elif what == "share":
		_share(by_pad)
	elif what == "take":
		_take_challenge()
	elif what == "leave":
		back()
	elif what == "menu":
		close()
		TitleScreen.back_to_menu(get_tree())
	elif what == "send":
		_send()
	elif what == "sign_in":
		_ask_sign_in(view == "over")
	elif what == "sign_out":
		_sign_out()
	elif what.begins_with("wallet:") and list[focus]["google"] and by_pad:
		_at_click = _sign_in.bind(what.trim_prefix("wallet:"), true)
		note = NEEDS_CLICK
	elif what.begins_with("wallet:"):
		_sign_in(what.trim_prefix("wallet:"), list[focus]["google"])
	elif what == "wallet_app":
		SuiLink.show_wallet_app()
	elif what == "proof" and by_pad:
		_at_click = _show_proof
		note = NEEDS_CLICK_PROOF
	elif what == "proof":
		_show_proof()


## After a run that run, on the leaderboard everybody's.
func _show_proof() -> void:
	note = ""
	_at_click = Callable()
	SuiLink.show_proof(proof if proof != "" and (view == "over" or _trail.is_empty()) else which)


func _sign_in(id: String, google: bool) -> void:
	note = ""
	_at_click = Callable()
	busy = "Waiting for the Google window" if google else "Waiting for your wallet"
	var answer := await SuiLink.sign_in(id)
	if not is_inside_tree():
		return
	if not answer["ok"]:
		busy = ""
		note = SuiLink.words(answer["error"])
		return
	if google or _trail.is_empty():                    # (a wallet asks him to sign for it: not in the middle of sending a score)
		await _keep_game(google)
	if not is_inside_tree():
		return
	busy = "Looking for your profile"
	await SuiLink.profile()
	if not is_inside_tree():
		return
	busy = ""
	if view != "sign_in":
		return
	if SuiLink.known() and SuiLink.me["name"] == "":
		_go("profile")                                 # the first time, as other games do: a name and a picture
		_fill_profile()
	else:
		_after_sign_in()


## His saved game goes with the profile from now on, and one that he has played elsewhere comes here (SaveLink).
func _keep_game(silent: bool) -> void:
	if not SaveLink.kept() or SaveLink.with_profile(SuiLink.address()):
		return
	busy = "Looking for your game" if silent else "Your wallet asks you to sign, so that your game goes with this profile"
	await SuiLink.keep_game()


## What has become of it, for his profile. "" = this page keeps no games.
func _about_game() -> String:
	if not SaveLink.kept():
		return ""
	if not SaveLink.with_profile(SuiLink.address()):
		return "Your game is only saved on this device so far."
	match SaveLink.look():
		"take":
			return "Your saved game is here. Go back to the main menu and choose Continue."
		"ask":
			return "There are two games of yours. The main menu asks which one you want to go on with."
	return "Your game is saved with this profile. Sign in on any device and play on from there."


## Signed in, and past the first setup: back to where he came from, and on with what he wanted.
func _after_sign_in() -> void:
	var send := _send_after
	_send_after = false
	if _and_back:
		close()
		return
	if _trail.is_empty():
		_go("profile")                                 # opened from a menu: stay, and show who is signed in
		_fill_profile()
		_setup = false
		_fetch_board()
		return
	_go(_trail.pop_back())
	if view == "board":
		_fetch()                                       # so it can mark his own row
	if send:
		_send()                                        # it is what he signed in for


## Phones open their share sheet, computers copy the link.
func _share(by_pad := false) -> void:
	note = ""
	_at_click = Callable()
	if by_pad:
		_at_click = _share
		note = NEEDS_CLICK_LINK
		return
	var mine := _run_no
	var how: String = await Challenge.share(int(run.get("score", 0)))
	if not is_inside_tree() or mine != _run_no or view != "over":
		return
	note = {"copied": "Copied. Paste the link to a friend.", "shared": "Sent. Now they have to beat it.",
		"blocked": "Your browser didn't let the game copy the link. Try again."}.get(how, "")


## The game was opened with a friend's score to beat: says so once, over the main menu.
static func open_challenge(tree: SceneTree) -> ScoreScreens:
	if _challenge_shown or Challenge.target().is_empty():
		return null
	_challenge_shown = true
	if Progress.finished():
		LateArt.want("wolves")                         # "Take it" leads straight to them, so they get ready while he reads
		LateArt.when("wolves", func() -> void: BeastView.warm_slowly("dire_wolf", tree))
	var s := ScoreScreens.new()
	tree.root.add_child(s)
	s.closed.connect(s.queue_free)
	if _page_covers():
		s._waiting = true
	else:
		s._go("challenge")
	return s


## The page's "Press any key" may still lie over the menu. That press must not choose anything here.
static func _page_covers() -> bool:
	return OS.has_feature("web") and str(JavaScriptBridge.eval("window.LofiLoader ? LofiLoader.covers() : ''", true)) == "yes"


static var _challenge_shown := false
var _waiting := false
var _look := 0.0                                   ## seconds until it looks again: at the page's "Press any key", and at the run on Sui


## Straight into survival, the way the main menu does it.
func _take_challenge() -> void:
	var tree := get_tree()
	close()
	for n in tree.root.get_children():
		if n is TitleScreen and not n.leaving:
			(n as TitleScreen).choose("canyon")
			return


func _type_name(by_pad: bool) -> void:
	note = ""
	if by_pad:
		note = "Type it on a keyboard, or take \"Another name\"."
	elif _touch():
		var said: Variant = SuiLink.ask_name(draft_name)
		if said is String:
			draft_name = ""
			for c: String in said:
				_add_letter(c)
	else:
		typing = true
		_t = 0.0


func _add_letter(c: String) -> void:
	if draft_name.length() < SuiLink.NAME_MAX and SuiLink.name_letter(c) and not (c == " " and (draft_name == "" or draft_name.ends_with(" "))):
		draft_name += c


## Every key belongs to the name while he types it: W A S D and J are letters now.
func _type(event: InputEventKey) -> void:
	if not event.pressed:
		return
	_t = 0.0
	match event.keycode:
		KEY_BACKSPACE:
			draft_name = draft_name.left(-1)
		KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_TAB, KEY_UP, KEY_DOWN:
			typing = false
		_:
			if event.unicode > 0 and not event.ctrl_pressed and not event.meta_pressed:
				_add_letter(char(event.unicode))


## Our faces, and then his yetis.
func _next_face(by: int) -> void:
	var ours := FACE_NAMES.size()
	var at := ours + yetis.find(draft_yeti) if yetis.has(draft_yeti) else draft_face
	at = posmod(at + by, ours + yetis.size())
	draft_yeti = yetis[at - ours] if at >= ours else ""
	if at < ours:
		draft_face = at
	_show_yeti()


## The pictures as they lie there: ours in rows of five, and under them the five yetis that show. Right from the fifth yeti come the next five.
func _pick_next(by: Vector2i) -> void:
	var was := [draft_face, draft_yeti]
	var ours := FACE_NAMES.size()
	var at := yetis.find(draft_yeti)
	if draft_yeti == "" or at < 0:
		draft_yeti = ""
		if by.x != 0 and draft_face % 5 + by.x in range(5):
			draft_face = mini(draft_face + by.x, ours - 1)
		elif by.y != 0 and draft_face + by.y * 5 in range(ours):
			draft_face += by.y * 5
		elif by.y > 0 and not yetis.is_empty():
			draft_yeti = yetis[mini(_yetis_from + draft_face % 5, yetis.size() - 1)]
	elif by.x != 0:
		draft_yeti = yetis[clampi(at + by.x, 0, yetis.size() - 1)]
	elif by.y < 0:
		draft_yeti = ""
		draft_face = ours - 5 + at % 5
	_show_yeti()
	if was != [draft_face, draft_yeti]:
		Sound.menu("ui_move")


## Back to the list. What he stands on is his picture now; it is saved with the rest.
func _leave_pictures(sound: String) -> void:
	picking = false
	if draft_yeti != "":
		draft_face = _face_before
	if sound != "":
		Sound.menu(sound)


## One step with the keys, the d-pad or the stick.
func _walk(by: Vector2i) -> void:
	if by == Vector2i.ZERO:
		return
	var n := rows().size()
	if picking:
		_pick_next(by)
	elif view == "profile" and by.x != 0 and focus < n and rows()[focus]["do"] == "face" and busy == "":
		activate()
	elif view == "board" and by.x != 0 and not MenuSteps.again:
		_turn_to("canyon" if which == "hunt" else "hunt")
	elif by.y != 0 and n > 0:
		_go_to(MenuSteps.along(focus, by.y, n))


func _sign_out() -> void:
	await SuiLink.sign_out()
	if not is_inside_tree():
		return
	note = ""
	focus = 0
	if view == "profile":
		_go("sign_in")
	if view == "sign_in":
		_wallets = SuiLink.wallets()


func _send() -> void:
	var mine := _run_no
	note = ""
	busy = "Sending your run"
	var answer := await SuiLink.rank_run(true)
	if not is_inside_tree() or mine != _run_no:
		return
	busy = ""
	if answer["ok"]:
		rank = answer["data"]["rank"]
		best = answer["data"]["best"]
		focus = 0
		if best and rank > 0:
			RankPop.show_place(get_tree(), rank, "%s point%s" % [commas(int(run.get("score", 0))), "" if int(run.get("score", 0)) == 1 else "s"])
		if view == "board":
			_fetch()                                       # (he has looked at it meanwhile: now he stands on it)
	else:
		note = SuiLink.words(answer["error"])
	_look_at_the_run()


## What the open tab shows.
func _fetch() -> void:
	if which == "hunt":
		_fetch_hunts()
	else:
		_fetch_board()


func _fetch_hunts() -> void:
	hunts_state = "loading"
	var answer := await SuiLink.board("hunt")
	if not is_inside_tree():
		return
	if answer["ok"]:
		hunts = answer["data"]["entries"]
		own_hunt = answer["data"]["you"]
		hunts_state = "ready"
	else:
		hunts_state = SuiLink.words(answer["error"])


## The other tab. What is there already stays; what is missing, or went wrong, is fetched.
func _turn_to(tab: String) -> void:
	_choosing = false
	if tab == which:
		return
	which = tab
	focus = 0
	note = ""
	_at_click = Callable()
	if _trail.is_empty():
		proof = ""                                     # (that was a run of the other kind)
	Sound.menu("ui_move")
	if not (hunts_state if tab == "hunt" else board_state) in ["ready", "loading"]:
		_fetch()


func _fetch_board() -> void:
	board_state = "loading"
	var answer := await SuiLink.board("canyon")
	if not is_inside_tree():
		return
	if answer["ok"]:
		entries = answer["data"]["entries"]
		own_entry = answer["data"]["you"]
		board_state = "ready"
	else:
		board_state = SuiLink.words(answer["error"])


# --- Input ----------------------------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if view == "":
		return
	get_viewport().set_input_as_handled()
	if typing and event is InputEventKey:
		_type(event)
		return
	var by := MenuSteps.pressed(event)
	if by != Vector2i.ZERO:
		_walk(by)
	elif view == "board" and PauseMenu._tab_step(event) != 0:
		_turn_to("canyon" if which == "hunt" else "hunt")
	elif event.is_action_pressed("pause") or PauseMenu.is_back(event):
		back()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("attack") or _is_a(event):
		if picking:
			_leave_pictures("ui_choose")
		else:
			activate(event is InputEventJoypadButton or event is InputEventJoypadMotion)
	elif event.device == InputEvent.DEVICE_ID_EMULATION:
		return                                           # the browser's copy of a tap
	elif event is InputEventMouseMotion:
		var over := _hit_at(event.position)
		if over.begins_with("row:") and not picking:
			_go_to(int(over.get_slice(":", 1)))
	elif event is InputEventScreenTouch or event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var hit := _hit_at(event.position)
		if event.is_pressed():
			typing = false
			_pressed = hit
			if picking and hit != "back":
				_leave_pictures("")                         # (a finger or the mouse needs no way in and out)
			if hit.begins_with("row:"):
				focus = int(hit.get_slice(":", 1))
		elif hit != "" and hit == _pressed:
			_pressed = ""
			if hit.begins_with("row:"):
				focus = int(hit.get_slice(":", 1))
				activate()
			elif hit == "back":
				back()
			elif hit.begins_with("tab:"):
				_turn_to(hit.get_slice(":", 1))
			elif hit.begins_with("face:") and busy == "":
				Sound.menu("ui_move")
				draft_face = int(hit.get_slice(":", 1))
				draft_yeti = ""
			elif hit.begins_with("yeti:") and busy == "":
				Sound.menu("ui_move")
				draft_yeti = hit.get_slice(":", 1)
			elif hit.begins_with("yetis:"):
				Sound.menu("ui_move")
				_yetis_from = int(hit.get_slice(":", 1))
		elif _at_click.is_valid() and busy == "":
			_at_click.call()                             # anywhere will do


func _go_to(i: int) -> void:
	if i != focus:
		focus = i
		Sound.menu("ui_move")


## The controller's A. Godot's ui_accept has only keys, so without this the button in our own "Select A" does nothing.
func _is_a(event: InputEvent) -> bool:
	return event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_A


func _hit_at(at: Vector2) -> String:
	for h in _hits:
		if (h["r"] as Rect2).has_point(at):
			return h["do"]
	return ""


# --- Drawing (the menu's measures: PauseMenu) --------------------------------------------------------------------------

func _who() -> String:
	return "Signed in as " + (str(SuiLink.me["name"]) if SuiLink.known() and SuiLink.me["name"] != "" else SuiLink.short_address())


func _touch() -> bool:
	return InputDevice.scheme() == "touch"


func _draw_screen() -> void:
	_hits.clear()
	if view == "":
		return
	var s := get_viewport().get_visible_rect().size
	_back.color = Color(PauseMenu.DIM, 0.74 if view == "board" else PauseMenu.DIM.a)   # small numbers need a quieter back
	if view == "board":
		_draw_board(s)
	else:
		_draw_list(s)
	_draw_hints(s)


func _draw_list(s: Vector2) -> void:
	var list := rows()
	focus = clampi(focus, 0, maxi(list.size() - 1, 0))
	var h := 48.0 if _touch() else ROW.size.y
	var step := h + 11.0
	var top := roundf((s.y - 96.0 - maxf(list.size() - 1, 3) * step) * 0.5)
	if view == "profile":
		top = roundf((s.y - (530.0 if not yetis.is_empty() else 470.0)) * 0.5)      # level with the card beside it
	var title := "Sign in" if SuiLink.address() == "" or busy != "" else "Signed in"
	if view == "over":
		title = "You died"
	elif view == "challenge":
		title = "A challenge"
		top += 46.0                                      # clear of the last line of the game's name behind it
	elif view == "profile":
		title = "Set up your profile" if _setup else "Your profile"
	_text(Vector2(75, top + 35), title, 32)
	_canvas.draw_line(Vector2(75, top + 44), Vector2(553, top + 44), Color(PauseMenu.CREAM, 0.22), 1.0)
	var y := top + 60.0
	for i in list.size():
		var r := Rect2(ROW.position.x, y, ROW.size.x, h)
		var on := i == focus
		_hits.append({"r": r.grow(4), "do": "row:%d" % i})
		if on:
			_plate(r.grow(2), Color(PauseMenu.GOLD, 0.35 if picking else 0.95))
			_plate(r, Color.WHITE)
			_canvas.draw_texture_rect(_tex["bullet"], Rect2(r.position.x + 14, r.get_center().y - 4.5, 9, 9), false, Color(1, 1, 1, 0.4 if picking else 1.0))
		_text(Vector2(97, r.get_center().y + 7), str(list[i]["name"]), 21, PauseMenu.GOLD if on else Color(PauseMenu.CREAM, 0.45 if picking else 0.9))
		if list[i].has("value"):
			_right(r.end.x - 26, r.get_center().y + 7, str(list[i]["value"]), 21, PauseMenu.CREAM)
		y += step
	if view == "sign_in" and list.is_empty():
		_words(Vector2(75, y + 24), "No Sui wallet found in this browser, and Google sign-in is not open yet.", 470)
	var x := maxf(s.x - 480.0, 640.0)
	if view == "over":
		_draw_run(x, top)
	elif view == "challenge":
		_draw_challenge(x, top)
	elif view == "profile":
		_draw_profile(x, top)
	else:
		if SuiLink.address() != "" and busy == "":
			_words(Vector2(x, top + 82), "Your Sui address: %s\nAfter a survival run you can put your score on the leaderboard." % SuiLink.short_address(), 400)
			return
		var why := "Signing in only puts your runs on the leaderboard."
		if SaveLink.kept():
			why = "Sign in and your game goes where you go: play on from the same spot on any device. You can also put your survival runs on the leaderboard."
		var under := top + 96 + _words(Vector2(x, top + 82), why + "\nIt costs nothing, and the game never sees your keys.", 400)
		if _wallet_elsewhere() or _wallets.any(func(w: Dictionary) -> bool: return not w["google"]):
			under += 14 + _words(Vector2(x, under), "Do you hold a Mystic Yeti? Sign in with its wallet, and it can be your picture.", 400, PauseMenu.GOLD)
		_draw_status(x, under + 20)


func _draw_run(x: float, top: float) -> void:
	_text(Vector2(x, top + 35), "Score", 19, Color(PauseMenu.CREAM, 0.75))
	_text(Vector2(x, top + 88), commas(int(run.get("score", 0))), 54)
	_canvas.draw_line(Vector2(x, top + 106), Vector2(x + 330, top + 106), Color(PauseMenu.CREAM, 0.22), 1.0)
	var secs := int(run.get("time_ms", 0)) / 1000
	var facts := [["Wave", str(run.get("wave", 0))], ["Defeated", str(run.get("kills", 0))], ["Time", "%d:%02d" % [secs / 60, secs % 60]]]
	for i in facts.size():
		_text(Vector2(x + i * 115, top + 132), facts[i][0], 17, Color(PauseMenu.CREAM, 0.75))
		_text(Vector2(x + i * 115, top + 160), facts[i][1], 24)
	var to_beat := int(Challenge.target().get("score", 0))
	if to_beat > 0:
		var left := to_beat - int(run.get("score", 0))
		_text(Vector2(x, top + 198), versus(left, _whose(to_beat)), 19,
			PauseMenu.GOLD if left < 0 else Color(PauseMenu.CREAM, 0.9))
	var y := top + (240 if to_beat > 0 else 206)
	y += _draw_status(x, y)
	if number > 0 and busy == "":
		_text(Vector2(x, y + 8), HuntPage.on_sui(number), 16, Color(PauseMenu.CREAM, 0.6))


## How a run did against a friend's score, with `left` points missing.
static func versus(left: int, whose: String) -> String:
	if left < 0:
		return "You beat %s!" % whose
	if left == 0:
		return "Level with %s" % whose
	return "%s point%s short of %s" % [commas(left), "" if left == 1 else "s", whose]


func _whose(points: int) -> String:
	var name := str(Challenge.target().get("name", ""))
	return "%s's %s" % [name if name != "" else "your friend", commas(points)]


func _draw_challenge(x: float, top: float) -> void:
	var t := Challenge.target()
	if t.get("name", "") != "":
		_face(Rect2(x, top, 110, 110), t["face"])
	var at := x + (130.0 if t.get("name", "") != "" else 0.0)
	_text(Vector2(at, top + 35), "%s reached" % Challenge.who(), 22)
	_text(Vector2(at, top + 88), commas(int(t.get("score", 0))), 54, PauseMenu.GOLD)
	_words(Vector2(x, top + 146), "Hold out against the waves and beat that score. You don't need an account." if Progress.finished()
		else "Survival opens when you have finished the story. Then come back and beat that score.", 400)


## His card as others see it, all the pictures to pick from, and what we are waiting for.
func _draw_profile(x: float, top: float) -> void:
	_own_face(Rect2(x, top, 120, 120), draft_face, 1.0, draft_yeti)
	_text(Vector2(x + 140, top + 42), draft_name if draft_name != "" else "...", 30)
	_text(Vector2(x + 140, top + 72), SuiLink.short_address(), 17, Color(PauseMenu.CREAM, 0.65))
	var best := entries.filter(func(e: Dictionary) -> bool: return e["you"]) if board_state == "ready" else []
	if not best.is_empty():
		_text(Vector2(x + 140, top + 104), "Number %d with %s points" % [best[0]["rank"], commas(best[0]["score"])], 19, PauseMenu.GOLD)
	elif board_state == "ready":
		_text(Vector2(x + 140, top + 104), "Not on the leaderboard yet", 19, Color(PauseMenu.CREAM, 0.75))
	var cell := 78.0 if yetis.is_empty() else 72.0
	var y := top + 146.0
	for i in FACE_NAMES.size():
		_pick(Rect2(x + (i % 5) * cell, y + (i / 5) * cell, cell - 8, cell - 8), i, "", "face:%d" % i)
	y += 3 * cell + 24.0
	if not yetis.is_empty():
		_draw_yetis(x, y - 6.0, cell)
		y += cell + 34.0
	if busy != "" or note != "":
		_draw_status(x, y)
		return
	if _setup or _changed():
		y += _words(Vector2(x, y), "Everyone can see your name and picture. Choose a player name, not your real one.", 400, Color(PauseMenu.CREAM, 0.75)) + 10.0
	elif _about_game() != "":
		y += _words(Vector2(x, y), _about_game(), 400) + 10.0
	if yetis.is_empty() and _about_yetis() != "":
		_words(Vector2(x, y), _about_yetis(), 400, Color(PauseMenu.CREAM, 0.75))


## One of the pictures to pick from, with a gold ring round the chosen one.
func _pick(r: Rect2, face: int, yeti: String, what: String) -> void:
	var on := draft_yeti == yeti and (yeti != "" or draft_face == face)
	_own_face(r, face, 1.0 if on else 0.62, yeti)
	if on:
		_canvas.draw_arc(r.get_center(), r.size.x * 0.5 + 1.0, 0.0, TAU, 48, PauseMenu.GOLD, 3.0, true)
	if on and picking:                               # here is where the stick is
		_canvas.draw_arc(r.get_center(), r.size.x * 0.5 + 6.0, 0.0, TAU, 48, Color(PauseMenu.GOLD, 0.55 + 0.35 * sin(_t * 5.0)), 2.5, true)
	_hits.append({"r": r.grow(4), "do": what})


## His own Mystic Yetis, five at a time.
func _draw_yetis(x: float, y: float, cell: float) -> void:
	_text(Vector2(x, y + 8), "Your Mystic Yeti" + ("s" if yetis.size() > 1 else ""), 19, PauseMenu.GOLD)
	if yetis.size() > 5:
		_right(x + 5 * cell - 8, y + 8, "%d to %d of %d" % [_yetis_from + 1, mini(_yetis_from + 5, yetis.size()), yetis.size()], 17, Color(PauseMenu.CREAM, 0.65))
	y += 20.0
	for i in mini(5, yetis.size() - _yetis_from):
		var key := yetis[_yetis_from + i]
		_pick(Rect2(x + i * cell, y, cell - 8, cell - 8), draft_face, key, "yeti:" + key)
	for side: int in [-1, 1]:
		var to := _yetis_from + side * 5
		if to < 0 or to >= yetis.size():
			continue
		var at := Vector2(x - 24.0 if side < 0 else x + 5 * cell + 12.0, y + (cell - 8) * 0.5)
		_canvas.draw_polyline([at + Vector2(-5 * side, -10), at + Vector2(5 * side, 0), at + Vector2(-5 * side, 10)], PauseMenu.CREAM, 2.5, true)
		_hits.append({"r": Rect2(at - Vector2(20, 34), Vector2(40, 68)), "do": "yetis:%d" % to})


## For somebody without one to choose, below everything else.
func _about_yetis() -> String:
	if yetis_state == "ready" and _frozen > 1:
		return "Your Mystic Yetis are still frozen. You can use one here as soon as it is revealed."
	if yetis_state == "ready":
		return "Your Mystic Yeti is still frozen. You can use it here once it is revealed." if _frozen == 1 else "Do you hold a Mystic Yeti? Sign in with the wallet that holds it."
	return "" if yetis_state == "loading" else yetis_state


## On his own page a yeti whose picture is still on its way (the first time that can take half a minute) shows its number in the same ring. Others see his other face meanwhile.
func _own_face(r: Rect2, face: int, light: float, yeti: String) -> void:
	if yeti == "" or YetiFaces.of(yeti):
		_face(r, face, light, yeti)
		return
	var size := roundi(r.size.x * 0.24)
	var number := "#%d" % SuiLink.yeti_number(yeti)
	_canvas.draw_circle(r.get_center(), r.size.x * 0.445, FACE_BACK * Color(light, light, light), true, -1.0, true)
	_canvas.draw_texture_rect(_tex["ring_thin"], r, false, Color(light, light, light))
	_text(r.get_center() + Vector2(_width(number, size) * -0.5, size * 0.34), number, size, PauseMenu.CREAM * Color(light, light, light))


## `yeti` = the player's own Mystic Yeti instead, when its picture is there.
func _face(r: Rect2, face: int, light := 1.0, yeti := "") -> void:
	var own := YetiFaces.of(yeti)
	if own:
		_canvas.draw_texture_rect(own, r, false, Color(light, light, light))
		return
	var size: float = _tex["faces"].get_width() / 4.0
	_canvas.draw_texture_rect_region(_tex["faces"], r, Rect2((face % 4) * size, (face / 4) * size, size, size), Color(light, light, light))


## Under the details: what we are waiting for, what went wrong, or the place he took. Returns how high it is.
func _draw_status(x: float, y: float) -> float:
	if busy != "":
		return _words(Vector2(x, y), busy + ".".repeat(1 + int(_t * 2.0) % 3), 400)
	if note != "":
		return _words(Vector2(x, y), note, 400)
	if view != "over":
		return 0.0
	if rank > 0:
		return _words(Vector2(x, y), ("You are number %d on the leaderboard." if best else "Your best run is number %d on the leaderboard.") % rank, 400, PauseMenu.GOLD)
	if rank == 0:
		return _words(Vector2(x, y), "The leaderboard keeps the %d best. This one was not enough yet." % SuiLink.PLACES, 400)
	if lost != "" and SuiLink.available() and int(run.get("score", 0)) > 0:
		return _words(Vector2(x, y), SuiLink.words(lost), 400, Color(PauseMenu.CREAM, 0.75))
	if SuiLink.address() != "":
		return _words(Vector2(x, y), _who(), 400, Color(PauseMenu.CREAM, 0.75))
	return 0.0


## Two columns of ten, so the rows stay big enough to read on a phone.
func _draw_board(s: Vector2) -> void:
	var step := 40.0
	var top := maxf(roundf((s.y - 130.0 - step * 10.0) * 0.5) - 24.0, 20.0)
	_text(Vector2(75, top + 35), "Leaderboard on Sui", 32)
	_draw_tabs(Vector2(s.x - 75.0, top + 26))
	var hunt := which == "hunt"
	var under := "Survival in the canyon: the most points win. Sui times every run while it is played and adds up its points, so everyone can check them."
	if hunt:
		under = "The hunt: whoever holds out the longest wins. Sui's own clock runs along with every hunt, so everyone can check the times."
	_text(Vector2(75, top + 66), under, 17, Color(PauseMenu.CREAM, 0.75))
	_canvas.draw_line(Vector2(75, top + 80), Vector2(s.x - 75, top + 80), Color(PauseMenu.CREAM, 0.22), 1.0)
	_draw_board_button(s)
	var state := "loading" if _choosing else (hunts_state if hunt else board_state)
	var list := hunts if hunt else entries
	if state != "ready":
		_words(Vector2(75, top + 124), "Fetching the board" + ".".repeat(1 + int(_t * 2.0) % 3) if state == "loading" else state, 560)
		return
	if list.is_empty():
		_words(Vector2(75, top + 124), "Nobody is on it yet. The first %s takes the top." % ("hunt" if hunt else "run"), 560)
		return
	var gap := 50.0
	var w := (s.x - 150.0 - gap) * 0.5
	var dim := Color(PauseMenu.CREAM, 0.65)
	for col in (1 if list.size() <= 10 else 2):
		var x := 75.0 + col * (w + gap)
		_right(x + w - 116, top + 104, "Wave", 16, dim)      # where he fell, as on the "You died" card
		_right(x + w - 16, top + 104, "Time" if hunt else "Score", 16, dim)
		_right(x + w - 168, top + 104, "Level", 16, dim)      # Lofi's: some come up through the story, others with the judges' link
		for i in 10:
			var k := col * 10 + i
			if k >= list.size():
				break
			var e := list[k]
			var y := top + 134.0 + i * step
			var ink := PauseMenu.CREAM
			if e["you"]:
				var r := Rect2(x - 12, y - 24, w + 26, 34)
				_plate(r.grow(2), Color(PauseMenu.GOLD, 0.95))
				_plate(r, Color.WHITE)
				ink = PauseMenu.GOLD
			_right(x + 34, y, str(e["rank"]), 20, ink if e["you"] else dim)
			_face(Rect2(x + 48, y - 25, 36, 36), e["face"], 1.0, e["yeti"])
			var player: String = e["name"] if e["name"] != "" else e["short"]
			_text(Vector2(x + 96, y), player, 20, ink)
			var more: String = "You" if e["you"] else (e["short"] if e["name"] != "" else "")   # names can be taken twice, addresses can't
			var from := x + 96 + _width(player, 20) + 12
			if from + _width(more, 20 if e["you"] else 15) < x + w - 198:       # (a long name leaves no room beside the level)
				_text(Vector2(from, y), more, 20 if e["you"] else 15, ink if e["you"] else dim)
			_right(x + w - 116, y, commas(e["wave"]), 20, ink)
			_right(x + w - 16, y, Hunt.clock(e["ms"] / 1000.0) if hunt else commas(e["score"]), 20, ink)
			_right(x + w - 168, y, str(e["level"]), 20, ink)


## The two tabs, at the right end of the title's line: the open one on the plate, as in the game menu, and the keys that change it on both sides.
func _draw_tabs(right: Vector2) -> void:
	var pad := InputDevice.scheme() == "pad"
	var h := 44.0 if _touch() else 34.0
	var x := right.x
	if not _touch():
		x = _tag(x, right.y, "RB" if pad else "E") - 12.0
	for t: Array in [["hunt", "The hunt"], ["canyon", "The canyon"]]:
		var w := _width(t[1], 21) + 48.0
		var r := Rect2(x - w, right.y - h * 0.5, w, h)
		var on: bool = t[0] == which
		if on:
			_plate(r.grow(2), Color(PauseMenu.GOLD, 0.95))
			_plate(r, Color.WHITE)
		_text(Vector2(r.position.x + 24, right.y + 7), t[1], 21, PauseMenu.GOLD if on else Color(PauseMenu.CREAM, 0.8))
		_hits.append({"r": r.grow(4), "do": "tab:" + str(t[0])})
		x -= w + 6.0
	if not _touch():
		_tag(x - 6.0, right.y, "LB" if pad else "Q")


## A key's tag that ends at x. Returns where it begins.
func _tag(x: float, y: float, key: String) -> float:
	var w := maxf(_width(key, 16) + 18.0, PauseMenu.TAG_H)
	_plate(Rect2(x - w, y - PauseMenu.TAG_H * 0.5, w, PauseMenu.TAG_H), Color.WHITE)
	_canvas.draw_string(_font, Vector2(x - w, y + 5.5), key, HORIZONTAL_ALIGNMENT_CENTER, w, 16, PauseMenu.CREAM)
	return x - w


## Bottom left of the board: sign in, and under it the way to the proof; beside them who is signed in. (No Sign out here: a habitual Enter would do it.)
func _draw_board_button(s: Vector2) -> void:
	var list := rows()
	focus = clampi(focus, 0, maxi(list.size() - 1, 0))
	var h := 44.0 if _touch() else 36.0
	var x := 75.0
	for i in list.size():
		var words := str(list[i]["name"])
		var r := Rect2(63, s.y - 48.0 - h * 0.5 - (list.size() - 1 - i) * (h + 7.0), _width(words, 21) + 74.0, h)
		if i == focus:
			_plate(r.grow(2), Color(PauseMenu.GOLD, 0.95))
			_plate(r, Color.WHITE)
			_canvas.draw_texture_rect(_tex["bullet"], Rect2(r.position.x + 18, r.get_center().y - 4.5, 9, 9), false)
		_text(Vector2(r.position.x + 38, r.get_center().y + 7), words, 21, PauseMenu.GOLD if i == focus else Color(PauseMenu.CREAM, 0.9))
		_hits.append({"r": r.grow(3), "do": "row:%d" % i})
		x = maxf(x, r.end.x + 24.0)
	var about := note if note != "" else (_who() if SuiLink.address() != "" else "")
	var own := own_hunt if which == "hunt" else own_entry
	if note == "" and int(own.get("rank", 0)) > SuiLink.ON_BOARD:      # not among those above
		about += ". You are number %d with %s." % [own["rank"], Hunt.clock(own["ms"] / 1000.0) if which == "hunt" else commas(own["score"])]
	if about != "":
		var w := s.x - x - 250.0
		var high := _font.get_multiline_string_size(about, HORIZONTAL_ALIGNMENT_LEFT, w, 18, 2).y
		_canvas.draw_multiline_string(_font, Vector2(x, s.y - 48.0 - high * 0.5 + 17.0), about, HORIZONTAL_ALIGNMENT_LEFT, w, 18, 2, Color(PauseMenu.CREAM, 0.75))


func _draw_hints(s: Vector2) -> void:
	var y := s.y - 48.0
	var x := s.x - 75.0
	var pad := InputDevice.scheme() == "pad"
	if view != "over":
		if _touch():
			var r := Rect2(x - 110, y - 24, 110, 46)
			_plate(r, Color.WHITE)
			_canvas.draw_string(_font, Vector2(r.position.x, r.get_center().y + 7), "Back", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 21, PauseMenu.CREAM)
			_hits.append({"r": r.grow(8), "do": "back"})
			return
		var x0 := x
		x = _hint(x, y, "Back", "B" if pad else "Esc")
		_hits.append({"r": Rect2(x, y - 18, x0 - x, 36), "do": "back"})
		x -= 28
	if not _touch() and not rows().is_empty():
		var what := str(rows()[clampi(focus, 0, rows().size() - 1)]["do"])
		_hint(x, y, "Take this one" if picking else ("Choose a picture" if what == "face" else "Select"), "A" if pad else "Enter")


## Words and a key tag, ending at `x`. Returns where they start.
func _hint(x: float, y: float, words: String, key: String) -> float:
	var at := _tag(x, y, key) - 8 - _width(words, 19)
	_text(Vector2(at, y + 6.5), words, 19)
	return at


func _text(at: Vector2, text: String, size: int, color := PauseMenu.CREAM) -> void:
	_canvas.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _right(x: float, y: float, text: String, size: int, color: Color) -> void:
	_text(Vector2(x - _width(text, size), y), text, size, color)


## Returns how high they are.
func _words(at: Vector2, text: String, width: float, color := PauseMenu.CREAM) -> float:
	_canvas.draw_multiline_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, width, 19, 6, color)
	return _font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, 19, 6).y


func _width(text: String, size: int) -> float:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## The kit's slanted plate stretched to a rect, as in PauseMenu. The pieces have 4 empty columns where they meet, which
## showed as a light seam on rows this wide, so those are left out.
func _plate(r: Rect2, tint: Color) -> void:
	const EMPTY := 5.0
	var cap := roundf(r.size.y * 84.0 / 162.0)
	var part := func(piece: String, x: float, w: float, left: float, right: float) -> void:
		var tex: Texture2D = _tex[piece]
		_canvas.draw_texture_rect_region(tex, Rect2(r.position.x + x, r.position.y, w, r.size.y),
			Rect2(left, 0, tex.get_width() - left - right, tex.get_height()), tint)
	part.call("plate_cap_l", 0.0, cap, 0.0, EMPTY)
	part.call("plate_mid", cap, r.size.x - cap * 2.0, EMPTY, EMPTY)
	part.call("plate_cap_r", r.size.x - cap, cap, EMPTY, 0.0)


## 12345 -> "12,345"
static func commas(n: int) -> String:
	var s := str(n)
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ",")
		i -= 3
	return s
