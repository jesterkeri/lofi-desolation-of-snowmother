class_name PauseMenu
extends CanvasLayer
## The game menu, opened by Esc, the controller's Start or the phone's pause button (TouchControls); the game is paused
## while it shows. Built to the director's ChatGPT design (20 Dec, art_sources/art_3d/hud/menu_controls_design_v1.webp,
## after his references: a tabbed menu and The Witcher 3's polish), with his notes on it: a stronger
## selected row, larger key tags, and the HUD fading away while the menu is open (StoryHud).
##   A see-through overlay: the whole screen behind it dimmed evenly. Tabs at the top (Q / E, LB / RB, or a tap), the page title with
##   a thin rule, a list on the left (icon, name, the buttons as key tags on the right; the chosen row on a slanted plate
##   with a gold rim, the gold bullet and gold words), a detail panel on the right for the chosen row (its button disc,
##   name, a line or two, its key tag), and button hints at the bottom right.
##   Only tabs that work show: Game while one is running (23 Dec), Map in the story (MapPage), Lofi (24 Dec), Controls, Settings (full screen; Edit controls on phones).
## Everything drawn is the HUD kit (plates, icons, the gold bullet, the button discs; the Move icon is cut from the
## design itself) and Crimson Pro.

static var live := true
static var _instance: PauseMenu
static var trading: PauseMenu              ## the open trade page (TradePage), a menu page of its own

const DIM := Color(0.02, 0.031, 0.051, 0.6)  ## the even dim over the game
const CREAM := Color("ece4d5")
const GOLD := Color("c7a77a")
const TAB_NAMES := {"game": "Game", "map": "Map", "lofi": "Lofi", "controls": "Controls", "settings": "Settings", "trade": "Trade", "fire": "The fire", "travel": "Travel", "hunt": "The hunt", "saves": "Two games", "judge": "For judges"}
const ROW_H := 47.0                        ## list spacing (the design's 70 px at 1080p)
const TAG_H := 26.0  ## key tag height

var shown := false
var tab := "controls"
var focus := 0
var _sure := false                         ## the chosen row asked once: the next press does it
var _done := ""                            ## what the chosen row just did ("save"), so that it can say so
var _unsaved := false                      ## ... or that it could not be saved
var _full := ""                            ## full screen: "on", "off", or "" where the browser can't
var _look := 0.0                           ## seconds until it looks at that again
var _last_ms := 0
var _canvas: Control
var _back: ColorRect
var _font: Font
var _tex := {}
var _map: MapPage                          ## the big map, while its tab is open
var _hits: Array[Dictionary] = []          ## what a click or tap can hit, from the last drawing: {"r", "do"}


## One menu for the whole game, kept across level changes (hidden until opened).
static func ensure(tree: SceneTree) -> void:
	if is_instance_valid(_instance):
		return
	_instance = PauseMenu.new()
	_instance.name = "PauseMenu"
	tree.root.add_child.call_deferred(_instance)


static func instance() -> PauseMenu:
	return _instance if is_instance_valid(_instance) else null


## `at` = the tab to open on; without it the first one.
static func open(tree: SceneTree, at := "") -> void:
	if not live:
		return
	if not is_instance_valid(_instance):
		_instance = PauseMenu.new()
		_instance.name = "PauseMenu"
		tree.root.add_child(_instance)
	_instance._show(at)


static func is_open() -> bool:
	return is_instance_valid(_instance) and _instance.shown or is_instance_valid(trading) and trading.shown


func _init() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_font = load(StoryHud.FONT)
	for n in ["plate_cap_l", "plate_mid", "plate_cap_r", "bullet", "button", "button_attack", "icon_slash", "icon_dash",
			"icon_roll", "icon_flask", "icon_sprint", "icon_talk", "icon_pause", "icon_mouse", "icon_mouse_right", "icon_move", "stick_knob", "portrait_lofi", "track_flash_plain"]:
		_tex[n] = load(StoryHud.KIT + n + ".png")
	if ResourceLoader.exists(StoryHud.KIT + "icon_vine.png"):
		_tex["icon_vine"] = load(StoryHud.KIT + "icon_vine.png")
	_tex["icon_tornado"] = load(StoryHud.KIT + "icon_tornado.png")
	_tex["icon_golem"] = load(StoryHud.KIT + "icon_golem.png")
	_back = ColorRect.new()
	_back.name = "Backdrop"
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.color = DIM
	_back.visible = false
	add_child(_back)
	_canvas = Control.new()
	_canvas.name = "Menu"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_canvas.draw.connect(_draw_menu)
	_canvas.visible = false
	add_child(_canvas)


# --- Tabs, rows, opening and closing -----------------------------------------------------------------------------

func tabs() -> PackedStringArray:
	var t := PackedStringArray()
	if not TitleScreen.is_open(get_tree()):
		t.append("game")
		if MapPage.here(get_tree()):
			t.append("map")
		if get_tree().get_first_node_in_group("player") is Lofi:
			t.append("lofi")
	t.append("controls")
	if not _settings_rows().is_empty():
		t.append("settings")
	return t


func set_tab(t: String) -> void:
	if t in tabs():
		tab = t
		focus = 0
		_forget()


func _forget() -> void:
	_sure = false
	_done = ""
	_unsaved = false


func _choose(i: int) -> void:
	if i != focus:
		focus = i
		Sound.menu("ui_move")
		_forget()                                # he went on to something else


func next_tab(step: int) -> void:
	var t := tabs()
	if t.size() > 1:
		set_tab(t[posmod(t.find(tab) + step, t.size())])


## The rows of the open tab.
func items() -> Array:
	match tab:
		"game":
			return _game_rows()
		"settings":
			return _settings_rows()
		"map":
			return []
		"lofi":
			return _lofi_rows()
	return controls_list()


## What a player may want when he stops for a moment. A row with "ask" needs a second press; one with "off" can't be done now.
func _game_rows() -> Array:
	var rows := [_line("Resume", "resume", "Go on where you stopped.", "Go on")]
	var story := get_tree().get_first_node_in_group("story") as Story
	if get_tree().current_scene is Hunt:
		rows.append(_line("Start again", "again", "A new hunt, somewhere else. This one is lost.", "Start again", "Start again?  Press once more"))
		rows.append(_line("Main menu", "leave", "Leave this hunt. It is lost.", "Leave", "Leave?  Press once more"))
	elif get_tree().current_scene is Survival:
		rows.append(_line("Start again", "again", "A new run from wave 1. This run and its score are lost.", "Start again", "Start again?  Press once more"))
		rows.append(_line("Main menu", "leave", "Leave this run. The run and its score are lost.", "Leave", "Leave?  Press once more"))
	elif story and Judge.stop != "":                     # the lent Lofi of the judges' link: there is nothing to save
		if Judge.stop == "map":
			var out := story.can_save()
			rows.append(_line("Back to the last fire", "fire", "You wake at the fire you rested at last. Everyone you beat is back." if out else "Not while you are hunted. Beat them or get away first.", "Go back", "Go back?  Press once more"))
			rows[-1]["off"] = not out
		rows.append(_line("Main menu", "leave", "Back to the page for judges.", "Leave"))
	elif story:
		var free := story.can_save()
		var why := "Not while you are hunted. Beat them or get away first."
		if SaveLink.look() == "take":                  # this page was left open, and he has played on elsewhere since
			rows.append(_line("Go to your newer game", "newer", "You have played on another device since you were here. This brings you to the main menu. Continue goes on from there.", "Go there"))
		rows.append(_line("Save", "save", "Keeps the game exactly as it is now. It also saves by itself, as long as nobody hunts you." if free else why, "Save"))
		rows.append(_line("Back to the last fire", "fire", "You wake at the fire you rested at last. Everyone you beat is back." if free else why, "Go back", "Go back?  Press once more"))
		if free:
			rows.append(_line("Main menu", "leave", "Saves the game and leaves.", "Leave"))
		else:
			rows.append(_line("Main menu", "leave", "You are hunted, so this can't be saved. Continue will bring you back to your last save.", "Leave", "Leave?  Press once more"))
		for r: Dictionary in rows:
			r["off"] = not free and r["do"] in ["save", "fire"]
	else:
		rows.append(_line("Main menu", "leave", "Leave the game.", "Leave"))
	var on: Dictionary = rows[clampi(focus, 0, rows.size() - 1)]
	if _sure and on["ask"] != "":
		on["name"] = on["ask"]
	elif _done != "" and _done == on["do"]:
		on["name"] = "Saved"
		on["text"] = "Continue in the main menu brings you back to this spot."
	elif _unsaved and on["do"] == "save":
		on["name"] = "Not saved"
		on["text"] = "Your browser has no room for it. Free some space on this device, then try again."
	return rows


static func _line(name: String, what: String, text: String, tag: String, ask := "") -> Dictionary:
	return {"icon": "", "name": name, "keys": [], "do": what, "text": text, "tag": {"text": tag}, "ask": ask}


## Seconds as one reads them: 3, or 3.1
static func secs(s: float) -> String:
	return ("%.1f" % s).trim_suffix(".0")


## What he is worth by now. Blows are shown ten times as large as the game counts them, so that every level shows on them.
func _lofi_rows() -> Array:
	var lofi := get_tree().get_first_node_in_group("player") as Lofi
	if lofi == null:
		return []
	var out := []
	var add := func(icon: String, name: String, value: String, text: String) -> void: out.append(_row(icon, name, ["~" + value], text, {}))
	var hit := func(points: float, more := 0.0) -> int: return roundi(points * Growth.SHOWN * (Growth.lofi_blow() + more))
	var moves: Array = lofi._moves
	var light := float(moves[0]["damage"])
	var spin := float(moves[-2]["damage"])
	var slam := float(moves[-1]["damage"])
	var top := Growth.level >= Growth.TOP
	var story := get_tree().get_first_node_in_group("story") is Story
	add.call("", "Level", str(Growth.level), "There is nobody stronger." if top else "The next one costs %d mork at a fire. It gives you more health and harder blows." % Growth.needed())
	add.call("", "Health", "%d of %d" % [lofi.hp, lofi.max_hp], "At a rest it is full again." if top else "At the next level it is %d." % roundi(lofi.tuning.max_hp * (1.0 + Growth.LOFI_HEALTH * Growth.level)))
	add.call("icon_slash", "Swing", str(hit.call(light)), "What each of the first swings of the combo takes. Less from a thick hide, and less from somebody far above your level." + ("" if top else " At the next level: %d." % hit.call(light, Growth.LOFI_BLOW)))
	if spin > light:
		add.call("icon_slash", "Spin", str(hit.call(spin)), "The fourth blow, all the way round: everyone near you." + ("" if top else " At the next level: %d." % hit.call(spin, Growth.LOFI_BLOW)))
	add.call("icon_slash", "Slam", str(hit.call(slam)), "The fifth blow, for everyone round the spot where it lands." + ("" if top else " At the next level: %d." % hit.call(slam, Growth.LOFI_BLOW)))
	if Vines.known():
		add.call("icon_vine", "Vines", "%d x %d" % [Vines.blows(), hit.call(1.0)], "They hurt everyone they reach and hold them for %s seconds. Big animals tear themselves free and go on bleeding. Ready again after %s seconds." % [secs(Vines.holds()), secs(lofi.vines_wait())])
	if Tornado.known():
		add.call("icon_tornado", "Tornado", "%d x %d" % [Tornado.blows(), hit.call(1.0)], "It picks everyone up and hurts them for %s seconds. A big animal it can't lift loses up to %d percent of its health to one of them. Ready again after %s seconds." % [secs(Tornado.lasts()), roundi(Tornado.tears(Growth.level) * 100.0), secs(lofi.tornado_wait())])
	if Golem.known():
		var him := Golem.one(get_tree())
		add.call("icon_golem", "Hrungnir", ("%d of %d" % [him.hp, him.max_hp]) if him else str(Golem.health(lofi.max_hp)), "His health. Each of his blows takes %d, his slam %d. Send him away and he rests in the ground and heals. If he falls, you can call him again after %s seconds." % [hit.call(Golem.BLOW), hit.call(Golem.BLOW * float(Golem.MOVES["blow_4"]["worth"])), secs(lofi.golem_wait())])
	if Lofi.flasks_full > 0:
		add.call("icon_flask", "Flask", "%d of %d" % [lofi.flasks, Lofi.flasks_full], "One drink gives you %d health. A rest at a fire fills them." % roundi(lofi.max_hp * lofi.tuning.flask_heal))
	if story:
		add.call("", "Mork", str(Growth.learned), "Everyone you beat gives you some. Spend it on a level at a fire, or at the merchant's workshop in the village.")
	return out


func _settings_rows() -> Array:
	var out := []
	if Sound.here():
		out.append({"icon": "", "name": "Sounds", "keys": ["~" + Sound.says()], "do": "sounds",
			"text": "Steps, strikes, wolves, the wind. Press again and again to turn them down, and after Off they are loud once more.", "tag": {"text": "Change"}})
	if Music.here():
		out.append({"icon": "", "name": "Music", "keys": ["~" + Music.says()], "do": "music",
			"text": "How loud the music is. Press again and again to turn it down, and after Off it is loud once more.", "tag": {"text": "Change"}})
	if _full != "":
		var text := "The game fills the whole screen."
		if _full == "off" and OS.has_feature("web") and InputDevice.scheme() == "pad":
			text += " Browsers don't allow this from a controller. Press Enter, or click here."
		out.append({"icon": "", "name": "Full screen", "keys": ["~On" if _full == "on" else "~Off"], "do": "full",
			"text": text, "tag": {"text": "Turn it off" if _full == "on" else "Turn it on"}})
	if TouchControls.active:
		out.append({"icon": "icon_move", "name": "Edit controls", "keys": [], "do": "edit",
			"text": "Move each phone control where you want it, make it bigger or smaller, or more see-through.",
			"tag": {"text": "Open"}})
	out.append({"icon": "", "name": "Damage numbers", "keys": ["~" + HitNumber.says()], "do": "numbers",
		"text": "What every blow of yours takes, as a number over whoever you hit.", "tag": {"text": "Turn them off" if HitNumber.on else "Turn them on"}})
	return out


## Full screen is the page's job in the browser (tools/web/index.loader.js), so that a wallet's window can still lie on top.
static func full_screen() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("window.LofiLoader ? LofiLoader.full() : ''", true))
	return "on" if DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN] else "off"


static func set_full_screen(on: bool) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("LofiLoader.setFull(%s)" % ("true" if on else "false"), true)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


func _show(at := "") -> void:
	if _canvas == null:
		await ready
	_full = full_screen()
	tab = at if at in tabs() else tabs()[0]
	focus = 0
	_forget()
	Sound.menu("ui_open")
	shown = true
	_back.visible = true
	_canvas.visible = true
	get_tree().paused = true


func close(resume := true) -> void:
	if shown:
		Sound.menu("ui_close")
	shown = false
	_page()
	if _canvas:
		_canvas.visible = false
		_back.visible = false
	if resume:
		get_tree().paused = false


func back() -> void:
	close()


## The map's own sheet is only there while it is looked at (it is a big picture).
func _page() -> void:
	var on := shown and tab == "map"
	if on and _map == null:
		_map = MapPage.put_into(self)
	elif not on and _map:
		_map.queue_free()
		_map = null


## Does what the chosen row does (the Controls rows only explain).
func activate() -> void:
	if tab == "map":
		if _map:
			_map.toggle()
		return
	var list := items()
	if focus < 0 or focus >= list.size() or list[focus].get("off", false):
		return
	Sound.menu("ui_choose")
	if str(list[focus].get("ask", "")) != "" and not _sure:
		_sure = true
		return
	_forget()
	var story := get_tree().get_first_node_in_group("story") as Story
	match str(list[focus].get("do", "")):
		"resume":
			close()
		"save":
			if story and story.save_here():
				_done = "save"
				Sound.menu("save")
			else:
				_unsaved = true
		"fire":
			close()
			if story:
				story.back_to_fire()
		"again":
			close()
			get_tree().current_scene.call("restart")
		"leave":
			if story:
				story.save_here()                # (not in the middle of a hunt: then the last save counts)
			close(false)
			TitleScreen.back_to_menu(get_tree())
		"newer":                                     # (nothing is saved here: that would make two games of it)
			close(false)
			TitleScreen.back_to_menu(get_tree())
		"music":
			Music.turn()
		"sounds":
			Sound.turn()
		"numbers":
			HitNumber.turn()
		"full":
			set_full_screen(_full != "on")
			_look = 0.15
		"edit":
			close(false)                         # stays paused: the editor takes the screen
			TouchEditor.open(get_tree())


func _process(delta: float) -> void:
	_page()
	if shown and _canvas:
		_canvas.queue_redraw()                   # the list follows the device as it changes
		_look -= delta
		if _look <= 0.0:
			_look = 0.3
			_full = full_screen()                # Esc or the browser may have ended it
	if shown and visible and live and tab != "map":
		var by := MenuSteps.held(delta).y        # the stick, and what is held down
		if by != 0:
			_choose(MenuSteps.along(focus, by, maxi(items().size(), 1)))
	var now := Time.get_ticks_msec()
	if now - _last_ms > 1000 and OS.has_feature("web") and str(JavaScriptBridge.eval("window.LofiLoader ? LofiLoader.away() : ''", true)) == "yes":
		if live and not shown and not get_tree().paused and not DialogueBox.active:
			open(get_tree())                     # he was in another tab or the phone was locked: nobody bites him as he comes back
	_last_ms = now


# --- What each device's controls are ---------------------------------------------------------------------------

## The controls for the device in use, one row each: {"icon", "name", "keys" (tokens, see _token), "text", "tag"}.
static func controls_list() -> Array:
	var rows := _controls()
	if Vines.known():
		var how := InputDevice.scheme()
		rows.insert(3 if how in ["pad", "touch"] else 2, _row("icon_vine", "Vines", ["@vine"] if how == "touch" else ["K:" + InputDevice.key_name("vine")],
			"They burst out of the ground in front of you and hold whoever they catch. Big animals tear themselves free, but the thorns go on hurting them.",
			{"button": "vine"} if how == "touch" else {"text": InputDevice.key_name("vine")}))
	if Tornado.known():
		var how := InputDevice.scheme()
		rows.insert((4 if how in ["pad", "touch"] else 3) - int(not Vines.known()), _row("icon_tornado", "Tornado", ["@tornado"] if how == "touch" else ["K:" + InputDevice.key_name("tornado")],
			"Spin, and a tornado goes after your enemies. It picks them up and hurts them, and it runs after big animals it can't lift.",
			{"button": "tornado"} if how == "touch" else {"text": InputDevice.key_name("tornado")}))
	if Golem.known():
		var how := InputDevice.scheme()
		rows.insert((5 if how in ["pad", "touch"] else 4) - int(not Vines.known()) - int(not Tornado.known()), _row("icon_golem", "Hrungnir", ["@golem"] if how == "touch" else ["K:" + InputDevice.key_name("golem")],
			"Plant your sword, and the stone golem climbs out of the ground. Your enemies go for him first. Press it again to send him away: he rests in the ground and heals.",
			{"button": "golem"} if how == "touch" else {"text": InputDevice.key_name("golem")}))
	if Lofi.flasks_full > 0:
		var how := InputDevice.scheme()
		rows.insert(rows.find_custom(func(r: Dictionary) -> bool: return r["name"] == "Attack") + 1, _row("icon_flask", "Flask", ["@flask"] if how == "touch" else ["K:" + InputDevice.key_name("flask")],
			"Drink to get almost half of your health back. You can run while you do it. A rest at a fire fills your flasks again.",
			{"button": "flask"} if how == "touch" else {"text": InputDevice.key_name("flask")}))
	if not InputDevice.has_roll():
		return rows
	# the dodge roll sits on Space / B; the flash step moves over to Q
	for i in rows.size():
		if rows[i]["name"] != "Flash step":
			continue
		var s := InputDevice.scheme()
		rows[i]["text"] = "A quick dash nothing can hit, straight through enemies. It takes some stamina."
		if s != "pad" and s != "touch":
			rows[i]["keys"] = ["K:Q", "~or", "K:K"]
			rows[i]["tag"] = {"text": "Q"}
		rows.insert(i, _row("icon_roll", "Dodge roll", {"pad": ["K:B"], "touch": ["@roll"]}.get(s, ["K:Space"]),
			"Roll out of the way. Nothing can hit you in the middle of it, and you can swing straight out of it. It takes some stamina.",
			{"button": "roll"} if s == "touch" else {"text": "B" if s == "pad" else "Space"}))
		break
	return rows


static func _controls() -> Array:
	var space := {"text": "Space"}
	match InputDevice.scheme():
		"keys":
			return [
				_row("icon_move", "Move", ["K:W", "K:A", "K:S", "K:D"], "Run in the direction you press.", {"text": "W A S D"}),
				_row("icon_slash", "Attack", ["K:J"], "Swing the way Lofi faces. Keep pressing to carry the combo on.", {"text": "J"}),
				_row("icon_dash", "Flash step", ["K:Space", "~or", "K:K"], "A quick dash nothing can hit. It takes some stamina.", space),
				_row("icon_sprint", "Sprint", ["K:Shift"], "Hold to run faster for as long as your stamina lasts: the small bar under your health.", {"text": "Shift"}),
				_row("icon_talk", "Talk", ["K:E"], "Speak to someone close by. Press again to move the talk on.", {"text": "E"}),
				_row("icon_pause", "Menu", ["K:Esc"], "Pause the game and open this menu.", {"text": "Esc"}),
			]
		"pad":
			return [
				_row("icon_move", "Move", ["~Left stick"], "Push to run. Any push runs at full pace.", {"text": "Left stick"}),
				_row("stick_knob", "Aim", ["~Right stick"], "Turns Lofi as he runs. The next swing goes that way.", {"text": "Right stick"}),
				_row("icon_slash", "Attack", ["K:X"], "Swing where you aim, or the way Lofi faces. Keep pressing to carry the combo on.", {"text": "X"}),
				_row("icon_dash", "Flash step", ["K:A", "~or", "K:RB"], "A quick dash nothing can hit. It takes some stamina.", {"text": "A"}),
				_row("icon_sprint", "Sprint", ["K:L3"], "Click the left stick to sprint until you stop or your stamina is gone: the small bar under your health.", {"text": "L3"}),
				_row("icon_talk", "Talk", ["K:Y"], "Speak to someone close by. Press again to move the talk on.", {"text": "Y"}),
				_row("icon_pause", "Menu", ["K:Start"], "Pause the game and open this menu.", {"text": "Start"}),
			]
		"touch":
			return [
				_row("icon_move", "Move", ["~Thumbstick"], "Put a thumb down on the stick's side of the screen and push.", {"text": "Thumbstick"}),
				_row("stick_knob", "Aim", ["~Slide off Attack"], "Slide your thumb off the Attack button to swing that way.", {"button": "attack"}),
				_row("icon_slash", "Attack", ["@attack"], "Tap to swing. Keep tapping to carry the combo on.", {"button": "attack"}),
				_row("icon_dash", "Flash step", ["@dash"], "A quick dash nothing can hit. It takes some stamina.", {"button": "dash"}),
				_row("icon_sprint", "Sprint", ["@sprint"], "Tap to sprint until you stop or your stamina is gone: the small bar under your health.", {"button": "sprint"}),
				_row("icon_talk", "Talk", ["@talk"], "Shows up next to someone who talks.", {"button": "talk"}),
				_row("icon_pause", "Menu", ["@pause"], "Pause the game and open this menu.", {"button": "pause"}),
			]
	return [
		_row("icon_move", "Move", ["#icon_mouse", "~Hold left mouse", "~or", "K:W", "K:A", "K:S", "K:D"],
			"Hold to run toward the cursor, or click a spot to run there. W A S D also move.", {"icon": "icon_mouse", "text": "Hold left mouse"}),
		_row("icon_slash", "Attack", ["#icon_mouse_right"], "Swing toward the cursor. Keep pressing to carry the combo on.", {"icon": "icon_mouse_right", "text": "Right mouse"}),
		_row("icon_dash", "Flash step", ["K:Space"], "A quick dash nothing can hit. It takes some stamina.", space),
		_row("icon_sprint", "Sprint", ["K:Shift"], "Hold to run faster for as long as your stamina lasts: the small bar under your health.", {"text": "Shift"}),
		_row("icon_talk", "Talk", ["K:E"], "Speak to someone close by. Press again to move the talk on.", {"text": "E"}),
		_row("icon_pause", "Menu", ["K:Esc"], "Pause the game and open this menu.", {"text": "Esc"}),
	]


static func _row(icon: String, name: String, keys: Array, text: String, tag: Dictionary) -> Dictionary:
	return {"icon": icon, "name": name, "keys": keys, "text": text, "tag": tag}


## The button hints at the bottom right: [words, key] pairs.
func hints() -> Array:
	var s := InputDevice.scheme()
	var out := []
	if tab == "map":
		out.append(["Whole map" if _map and _map.closer else "Closer", "A" if s == "pad" else "Enter"])
	if tab in ["game", "settings", "trade", "fire", "hunt", "saves"]:
		out.append(["Select", "A" if s == "pad" else ("Tap" if s == "touch" else "Enter")])
	if s != "touch":
		out.append(["Back", "B" if s == "pad" else "Esc"])
	return out


# --- Input -------------------------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not live:
		return
	if not shown:
		if event.is_action_pressed("pause") and not get_tree().paused and not DialogueBox.active:
			open(get_tree())
			get_viewport().set_input_as_handled()
		elif is_map(event) and self == _instance and not get_tree().paused and not DialogueBox.active and MapPage.here(get_tree()):
			open(get_tree(), "map")
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	var n := maxi(items().size(), 1)
	var by := MenuSteps.pressed(event).y
	if event.is_action_pressed("pause") or is_back(event) or tab == "map" and is_map(event):
		back()
	elif _tab_step(event) != 0:
		next_tab(_tab_step(event))
	elif _map and not ((event is InputEventMouseButton or event is InputEventScreenTouch) and _hit_at(event.position) != "") and _map.takes(event):
		pass
	elif by != 0:
		_choose(MenuSteps.along(focus, by, n))
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("attack"):
		activate()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var hit := _hit_at(event.position)
		if hit.begins_with("row:"):
			_choose(int(hit.get_slice(":", 1)))
	else:
		var at := Vector2.INF
		if event is InputEventScreenTouch and event.pressed:
			at = event.position
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
				and event.device != InputEvent.DEVICE_ID_EMULATION:
			at = event.position
		if at != Vector2.INF:
			press_at(at)


## A click or tap: a tab opens it, a row is chosen (and done, where there is something to do), the Back hint closes the menu.
func press_at(at: Vector2) -> void:
	var hit := _hit_at(at)
	if hit.begins_with("tab:"):
		set_tab(hit.get_slice(":", 1))
	elif hit.begins_with("row:"):
		_choose(int(hit.get_slice(":", 1)))
		activate()
	elif hit == "back":
		back()
	elif hit == "select":
		activate()


func _hit_at(at: Vector2) -> String:
	for h in _hits:
		if (h["r"] as Rect2).has_point(at):
			return h["do"]
	return ""


## Q / E or the controller's LB / RB switch tabs.
static func _tab_step(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).physical_keycode:
			KEY_Q:
				return -1
			KEY_E:
				return 1
	if event is InputEventJoypadButton and event.pressed:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				return -1
			JOY_BUTTON_RIGHT_SHOULDER:
				return 1
	return 0


## M, or the controller's View button: the map, without the way through the menu.
static func is_map(event: InputEvent) -> bool:
	return event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_M \
		or event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_BACK


## Back out: Esc or the controller's B (Godot's ui_cancel has only the key).
static func is_back(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_cancel"):
		return true
	return event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B


# --- Drawing (positions from the design at 1920 x 1080, here on the game's 720-high screen) -------------------------

## The title, list and detail panel sit as one block centred on the screen's height; the tab bar stays at the top and the hints at the bottom.
func block_height() -> float:
	return 96.0 + (items().size() - 1) * ROW_H


func block_top(s: Vector2) -> float:
	return roundf((s.y - block_height()) * 0.5)


func _draw_menu() -> void:
	_hits.clear()
	var s := get_viewport().get_visible_rect().size
	_draw_tabs(s)
	if tab == "map":
		_draw_hints(s)
		return
	if tab == "lofi":
		_draw_him(s)
	var list := items()
	focus = clampi(focus, 0, maxi(list.size() - 1, 0))
	# the page title and its rule
	var c := _canvas
	var top := block_top(s)
	c.draw_string(_font, Vector2(75, top + 35), str(TAB_NAMES.get(tab, "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, CREAM)
	c.draw_line(Vector2(75, top + 44), Vector2(497, top + 44), Color(CREAM, 0.22), 1.0)
	var y := top + 78.0
	for i in list.size():
		_draw_row(list[i], i, Rect2(63, y - 18, 444, 36), i == focus)
		y += ROW_H
	if not list.is_empty():
		_draw_detail(list[focus], s)
	_draw_hints(s)


## His badge in the middle, his level, and how far the next one is.
func _draw_him(s: Vector2) -> void:
	var c := _canvas
	var at := Vector2(s.x * 0.5 + 66.0, s.y * 0.5 - 40.0)
	var badge: Texture2D = _tex["portrait_lofi"]
	var h := 236.0
	var w := h * badge.get_width() / badge.get_height()
	c.draw_texture_rect(badge, Rect2(at - Vector2(w, h) * 0.5, Vector2(w, h)), false)
	var words := "Level %d" % Growth.level
	c.draw_string(_font, Vector2(at.x - _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x * 0.5, at.y + h * 0.5 + 40.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, GOLD)
	if Growth.level >= Growth.TOP:
		return
	var r := Rect2(at.x - 95.0, at.y + h * 0.5 + 58.0, 190.0, 13.0)
	c.draw_texture_rect(_tex["track_flash_plain"], r, false)
	var part := clampf(float(Growth.learned) / Growth.needed(), 0.0, 1.0)
	if part > 0.0:
		c.draw_rect(Rect2(r.position + Vector2(2.5, 3.0), Vector2((r.size.x - 5.0) * part, r.size.y - 6.0)), GOLD)
	var left := "%d of %d mork" % [Growth.learned, Growth.needed()]
	c.draw_string(_font, Vector2(at.x - _font.get_string_size(left, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x * 0.5, r.end.y + 24.0), left, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(CREAM, 0.85))


func _draw_tabs(s: Vector2) -> void:
	var c := _canvas
	var t := tabs()
	var fs := 20
	var gap := 44.0
	var widths: Array[float] = []
	var total := 0.0
	for tab_name in t:
		var w: float = _font.get_string_size(str(TAB_NAMES[tab_name]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		widths.append(w)
		total += w
	total += gap * (t.size() - 1)
	var x := s.x * 0.5 - total * 0.5
	var y := 44.0
	if t.size() > 1 and InputDevice.scheme() != "touch":
		var pad := InputDevice.scheme() == "pad"
		var lk := "LB" if pad else "Q"
		var rk := "RB" if pad else "E"
		_key_tag(Rect2(Vector2(x - 40 - _tag_w(lk), y - TAG_H * 0.5), Vector2(_tag_w(lk), TAG_H)), lk)
		_key_tag(Rect2(Vector2(x + total + 40, y - TAG_H * 0.5), Vector2(_tag_w(rk), TAG_H)), rk)
	for i in t.size():
		var tab_name: String = t[i]
		var w: float = widths[i]
		var r := Rect2(Vector2(x - 18, y - 15), Vector2(w + 36, 30))
		_hits.append({"r": r.grow(4), "do": "tab:" + tab_name})
		if tab_name == tab:
			_plate(r, Color.WHITE)
			var b := 9.0
			c.draw_texture_rect(_tex["bullet"], Rect2(Vector2(x + w * 0.5 - b * 0.5, y - 30), Vector2(b, b)), false)
		c.draw_string(_font, Vector2(x, y + fs * 0.34), str(TAB_NAMES[tab_name]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			GOLD if tab_name == tab else Color(CREAM, 0.85))
		x += w + gap
	var half := maxf(total * 0.5 + 110.0, 210.0)
	c.draw_line(Vector2(s.x * 0.5 - half, 64), Vector2(s.x * 0.5 + half, 64), Color(CREAM, 0.16), 1.0)


func _draw_row(row: Dictionary, i: int, r: Rect2, on: bool) -> void:
	var c := _canvas
	_hits.append({"r": r, "do": "row:%d" % i})
	if on:
		_plate(r.grow(2), Color(GOLD, 0.95))             # the gold rim
		_plate(r, Color.WHITE)
		var b := 9.0
		c.draw_texture_rect(_tex["bullet"], Rect2(Vector2(r.position.x + 12, r.get_center().y - b * 0.5), Vector2(b, b)), false)
	_icon(str(row["icon"]), Vector2(97, r.get_center().y), 22.0, GOLD if on else Color(CREAM, 0.9))
	var fs := 21
	var ink := Color(GOLD if on else Color(CREAM, 0.9), 0.45 if row.get("off", false) else (1.0 if on else 0.9))
	c.draw_string(_font, Vector2(123 if row["icon"] != "" else 97, r.get_center().y + fs * 0.34), str(row["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	# the buttons, right-aligned
	var x := r.end.x - 14.0
	var toks: Array = row["keys"]
	for k in range(toks.size() - 1, -1, -1):
		x -= _token(str(toks[k]), Vector2(x, r.get_center().y), on) + 5.0


## Draws one button token right-aligned at `right` (x) and returns its width:
##   "K:Space" a key tag, "~or" plain words, "#icon_mouse" a kit icon, "@attack" a small touch button.
func _token(tok: String, right: Vector2, on: bool) -> float:
	var c := _canvas
	var kind := tok.substr(0, 1)
	var body := tok.substr(1).trim_prefix(":")
	match kind:
		"K":
			var w := _tag_w(body)
			_key_tag(Rect2(Vector2(right.x - w, right.y - TAG_H * 0.5), Vector2(w, TAG_H)), body)
			return w
		"~":
			var fs := 16
			var w := _font.get_string_size(body, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			c.draw_string(_font, Vector2(right.x - w, right.y + fs * 0.34), body, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				Color(CREAM, 0.95 if on else 0.75))
			return w
		"#":
			var tex: Texture2D = _tex[body]
			var h := 20.0
			var w := h * tex.get_width() / tex.get_height()
			c.draw_texture_rect(tex, Rect2(Vector2(right.x - w, right.y - h * 0.5), Vector2(w, h)), false, Color(CREAM, 0.95))
			return w
		"@":
			var rr := 14.0
			TouchControls.draw_kit_button(c, body, Vector2(right.x - rr, right.y), rr, false, 1.0)
			return rr * 2.0
	return 0.0


func _tag_w(text: String) -> float:
	return maxf(_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 18.0, TAG_H)


## A key tag: a small slanted plate with the key's name.
func _key_tag(r: Rect2, text: String) -> void:
	_plate(r, Color.WHITE)
	var fs := 16
	_canvas.draw_string(_font, Vector2(r.position.x, r.get_center().y + fs * 0.34), text, HORIZONTAL_ALIGNMENT_CENTER,
		r.size.x, fs, CREAM)


func _draw_detail(row: Dictionary, s: Vector2) -> void:
	var c := _canvas
	var x0 := s.x - 358.0                       # the design's 1383 px at 1920, kept to the right edge on wide phones
	var top := block_top(s)
	var words_x := x0
	if row["icon"] != "":
		words_x += 74.0
		var disc_c := Vector2(x0 + 27, top + 70)
		var rr := 28.0
		var disc: String = "button_attack" if row["icon"] == "icon_slash" else "button"
		c.draw_texture_rect(_tex[disc], Rect2(disc_c - Vector2(rr, rr), Vector2(rr, rr) * 2.0), false)
		_icon(str(row["icon"]), disc_c, 30.0, CREAM)
	var title := str(row["name"]).get_slice("  ", 0)             # (without the "press once more")
	c.draw_string(_font, Vector2(words_x, top + 82), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, CREAM)
	c.draw_line(Vector2(words_x, top + 97), Vector2(minf(x0 + 290, s.x - 40), top + 97), Color(CREAM, 0.22), 1.0)
	var tw_max := minf(s.x - x0 - 40.0, 320.0)
	var text := str(row["text"]).replace(". ", ".\n")       # one sentence a line, as in the design
	c.draw_multiline_string(_font, Vector2(x0, top + 136), text, HORIZONTAL_ALIGNMENT_LEFT, tw_max, 19, 8, CREAM)
	var lines := _font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, tw_max, 19, 8).y
	# its key tag, bigger, under the words
	if row.get("off", false) or (row["tag"] as Dictionary).is_empty():
		return
	var tag: Dictionary = row["tag"]
	var ty := top + 136.0 - 14.0 + lines + 30.0
	if tag.has("button"):
		TouchControls.draw_kit_button(c, str(tag["button"]), Vector2(x0 + 26, ty), 22.0, false, 1.0)
		return
	var fs := 18
	var words := str(tag.get("text", ""))
	var tw := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var icon_w := 24.0 if tag.has("icon") else 0.0
	var r := Rect2(Vector2(x0 + 4, ty - 16), Vector2(tw + icon_w + 40, 32))
	_plate(r, Color.WHITE)
	var tx := r.position.x + 20
	if tag.has("icon"):
		var tex: Texture2D = _tex[str(tag["icon"])]
		var h := 20.0
		var w := h * tex.get_width() / tex.get_height()
		c.draw_texture_rect(tex, Rect2(Vector2(tx, ty - h * 0.5), Vector2(w, h)), false, CREAM)
		tx += icon_w
	c.draw_string(_font, Vector2(tx, ty + fs * 0.34), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, CREAM)
	if tab in ["game", "settings", "trade", "fire", "hunt", "saves", "judge"]:
		_hits.append({"r": r, "do": "select"})


func _draw_hints(s: Vector2) -> void:
	var c := _canvas
	var y := s.y - 62.0                          # kept to the bottom edge, whatever the window's shape
	if InputDevice.scheme() == "touch":
		# phones: a Back tag to tap, at the bottom right (the touch buttons are hidden while the menu is open)
		var bw := 96.0
		var br := Rect2(Vector2(s.x - 40 - bw, y - 18), Vector2(bw, 36))
		_plate(br, Color.WHITE)
		c.draw_string(_font, Vector2(br.position.x, y + 19 * 0.34), "Back", HORIZONTAL_ALIGNMENT_CENTER, bw, 19, CREAM)
		_hits.append({"r": br.grow(8), "do": "back"})
		return
	var x := s.x - 220.0
	var list := hints()
	for k in range(list.size() - 1, -1, -1):
		var pair: Array = list[k]
		var key_name: String = pair[1]
		var words: String = pair[0]
		var w := _tag_w(key_name)
		_key_tag(Rect2(Vector2(x - w, y - TAG_H * 0.5), Vector2(w, TAG_H)), key_name)
		x -= w + 8
		var fs := 19
		var lw := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		c.draw_string(_font, Vector2(x - lw, y + fs * 0.34), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, CREAM)
		_hits.append({"r": Rect2(Vector2(x - lw, y - 16), Vector2(lw + w + 8, 32)), "do": "back" if words == "Back" else "select"})
		x -= lw + 30


## A kit icon centred at `at`, fitting a `size` box.
func _icon(icon_name: String, at: Vector2, size: float, tint: Color) -> void:
	var tex: Texture2D = _tex.get(icon_name)
	if tex == null:
		return
	var asp := float(tex.get_width()) / float(tex.get_height())
	var w := size if asp >= 1.0 else size * asp
	var h := w / asp
	_canvas.draw_texture_rect(tex, Rect2(at - Vector2(w, h) * 0.5, Vector2(w, h)), false, tint)


## The kit's slanted plate, any width (the main menu's: the pieces' own see-through edges are left out, or seams show).
func _plate(r: Rect2, tint: Color) -> void:
	TitleScreen.draw_plate(_canvas, _tex["plate_cap_l"], _tex["plate_mid"], _tex["plate_cap_r"], r, tint)
