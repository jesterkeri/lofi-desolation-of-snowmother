extends Node
## Takes one screenshot of the village with Lofi at a given spot (checks art in place). Writes build/clips/probe_<x>_<y>.png
##   godot --path. res://tools/ProbeShot.tscn -- 1450 1520 [look preset] [clean | hud | hudphone] "clean" hides the controls line (for mock-ups). "hud" /
##     "hudphone" switch on the kit HUD for the approval shots, on the desktop or as on a phone (touch controls showing). "hud:keys" / "hud:pad" / "hud:mouse"
##     also set the controls in use (InputDevice). "hud:controls" opens the menu's Controls tab (with the mouse; "hud:controls-keys", "hud:controls-pad",
##     "hud:controls-mouse-1" chooses row 1; "hudphone:controls" for the phone list, "hudphone:settings" the phone's Settings tab, "hud:game" the Game tab,
##     "hud:game-mouse-1" with row 1 chosen, pressed once), "hud:drink" / "hudphone:drink" a drink from the flask, "hud:trade" the round yeti's trade page
##     (170 mork), "hud:offer" his prompt. "hud:spar" the hunter in the yard with his prompt, "hud:spartalk" what he says first, "hud:spar1" / "hud:spar2" a
##     bout with the spear / with spear and shield, in the middle of a blow (Lofi beside him: 3720 -190). "hudphone:pause" opens the pause menu,
##     "hudphone:edit" the control editor, "hudphone:edited" the editor with a changed layout (bigger attack, flash step moved, more see-through),
##     "hudphone:play" plain play with the pause button showing; "hud:tall" opens the menu and then makes the window tall (the camera must refit while
##     paused); nothing is saved.
var _t := 0.0
var _out := ""
var _mode := ""
var _lofi: Lofi
var _phone_screen := ""
var _opened := false
var _focus_row := -1


func _ready() -> void:
	preload("res://tools/no_pad.gd").out_of_sight()
	(func() -> void: preload("res://tools/no_pad.gd").off()).call_deferred()       # (somebody may be playing with the controller meanwhile)
	var a := OS.get_cmdline_user_args()
	var at := Vector2(float(a[0]), float(a[1])) if a.size() >= 2 else Vector2(1450, 1520)
	var tag := ""
	if a.size() >= 3:                          # third argument: the villagers' look preset
		Villager.look_preset = int(a[2])
		tag = "_look%s" % a[2]
	_mode = a[3] if a.size() >= 4 else ""
	var device := ""
	if _mode.contains(":"):
		device = _mode.get_slice(":", 1)
		_mode = _mode.get_slice(":", 0)
	if device.begins_with("spar"):
		Progress.file = "user://probe_shot.json"
		Progress.sparred = 1 if device == "spar2" else 0
		FirstSteps.live = false
		DayNight.held = true
	if device in ["trade", "offer"]:
		Vines.live = true
		Progress.file = "user://probe_shot.json"
		Growth.learned = 170
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	if _mode.begins_with("hud"):
		StoryHud.live = true
		tag += "_" + _mode + ("_" + device if device != "" else "")
	process_mode = Node.PROCESS_MODE_ALWAYS     # keeps counting to the shot while the pause menu pauses the game
	village.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(village)
	if _mode == "clean":
		tag += "_clean"
	_lofi = village.find_child("Lofi", true, false) as Lofi
	InputDevice.reset()
	_phone_screen = device
	if device.begins_with("controls") or device.begins_with("game") or device == "settings":
		_phone_screen = device.get_slice("-", 0)
		if device.get_slice_count("-") >= 3:
			_focus_row = int(device.get_slice("-", 2))
		device = device.get_slice("-", 1) if device.contains("-") else ""
	if _phone_screen in ["play", "pause", "edit", "edited", "game", "controls", "settings", "tall"]:
		PauseMenu.live = true
		TouchLayout._loaded = true
		TouchLayout.reset()                    # the starting layout, whatever this PC has saved
	match device:
		"keys":
			InputDevice.attack_by = "key"
		"pad":
			InputDevice.family = "pad"
	_lofi.mouse_enabled = false
	_lofi.global_position = at
	_out = "res://build/clips/probe_%d_%d%s.png" % [int(at.x), int(at.y), tag]


func _process(delta: float) -> void:
	_t += delta
	if _mode == "hudphone" and _t > 0.3:
		var tc := TouchControls.instance()
		if tc and not tc.shown:
			tc.mobile = true
			tc._set_shown(true)
	if _phone_screen != "" and _t > 1.2 and not _opened:
		_opened = true
		match _phone_screen:
			"pause":
				PauseMenu.open(get_tree())
			"tall":                              # open the menu, then the window turns tall while paused
				PauseMenu.open(get_tree())
				await get_tree().create_timer(0.3).timeout
				get_window().size = Vector2i(860, 1180)
			"trade":
				(get_tree().root.find_child("Trade", true, false) as TalkSpot).used.emit()
			"spartalk":
				(get_tree().root.find_child("Spar", true, false) as TalkSpot).used.emit()
			"spar1", "spar2":
				var him := SparPartner.begin(get_tree().root.find_child("Trainer", true, false) as Villager)
				him.pause = Vector2(99, 99)
				await get_tree().create_timer(1.25).timeout      # (the bow)
				him._cool = 99.0
				him._hop_cool = 99.0
				him._begin_blow("shield_thrust" if _phone_screen == "spar2" else "thrust", SparPartner._floor(_lofi.global_position - him.global_position))
				while is_instance_valid(him) and him.state == SparPartner.S.STRIKE and him._clip < float(him._strikes()[0][1]) - 0.02:
					await get_tree().physics_frame
				_t = 99.0
				_mode = "now"
			"drink", "sip":                      # hurt, he drinks from his flask ("sip": on the phone)
				_lofi.hp = 38
				_lofi._start_drink()
				_t = 1.75                          # (the picture comes 0.75 s later: the light is at its brightest)
			"fire":                              # the page at a burning fire, with points for a level
				Progress.file = "user://probe_shot.json"
				Growth.learned = 64
				var story := get_tree().get_first_node_in_group("story") as Story
				var fires: Array = story.fires.values()
				fires.sort_custom(func(a: SaveFire, b: SaveFire) -> bool: return a.global_position.distance_to(_lofi.global_position) < b.global_position.distance_to(_lofi.global_position))
				(fires[0] as SaveFire).kindle()
				FirePage.sit(story, fires[0]).focus = 1
			"travel", "stone":                   # the travel page at the nearest fire or stone, with everything lit and awake
				Progress.file = "user://probe_shot.json"
				var tale := get_tree().get_first_node_in_group("story") as Story
				for f: SaveFire in tale.fires.values():
					f.kindle()
				for s: String in tale.stones:
					Progress.stones[s] = true
				var from: Array = tale.stones.values() if _phone_screen == "stone" else tale.fires.values()
				from.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.distance_to(_lofi.global_position) < b.global_position.distance_to(_lofi.global_position))
				TravelPage.choose(tale, tale.other_stones(from[0]) if _phone_screen == "stone" else tale.other_fires(from[0]))
			"map", "mapnear":                    # the big map, as it looks after the way to the rock spires; "mapnear": closer
				Progress.file = "user://probe_shot.json"
				var land := get_tree().get_first_node_in_group("story") as Story
				for p: Vector2 in [Vector2(1500, 1500), Vector2(3400, 200), Vector2(4800, -1500), Vector2(5600, -900), Vector2(6000, 1500), Vector2(8200, 900), Vector2(9600, 600), Vector2(11200, 200), Vector2(12800, -1200), Vector2(14000, -2100), Vector2(14300, -3400), Vector2(12600, -3900), Vector2(16000, -4300)]:
					Seen.look_round(p)
				Progress.met["talk followers"] = true
				land.fires["snowfield"].kindle()
				land.fires["valley"].kindle()
				Progress.stones["village_street"] = true
				PauseMenu.open(get_tree(), "map")
				if _phone_screen == "mapnear":
					await get_tree().process_frame
					await get_tree().process_frame
					PauseMenu.instance().activate()
			"lofi":
				Progress.file = "user://probe_shot.json"
				Growth.level = 4
				Growth.learned = 64
				Progress.owned["vine"] = true
				(get_tree().get_first_node_in_group("story") as Story).grow()
				PauseMenu.open(get_tree(), "lofi")
				await get_tree().process_frame
				PauseMenu.instance().focus = 2
			"game", "controls", "settings":
				Progress.file = "user://probe_shot.json"     # nobody's real save
				PauseMenu.open(get_tree(), _phone_screen)
				await get_tree().process_frame
				if _focus_row >= 0:
					PauseMenu.instance().focus = _focus_row
					if _phone_screen == "game":
						PauseMenu.instance().activate()
			"edit", "edited":
				if _phone_screen == "edited":
					var s := get_viewport().get_visible_rect().size
					TouchLayout.set_scale("attack", 1.35, s)
					TouchLayout.place("dash", TouchLayout.centre("dash", s) + Vector2(-40, -70), s)
					TouchLayout.set_opacity(0.7)
				get_tree().paused = true
				TouchEditor.open(get_tree())
	if _t > (98.0 if _phone_screen in ["spar1", "spar2"] else 2.5):
		get_viewport().get_texture().get_image().save_png(_out)
		get_tree().quit()
