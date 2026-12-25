extends Node
## Pictures of everything in the interface that knows Lofi's tornado. godot --path. res://tools/ProbeTornadoUi.tscn -- <page> [pad|keys|mouse|phone] [mork=750]
##   page: play | trade | controls | lofi | vines (Lofi's page, on them) | fire | edit -> build/clips/tornado_ui_<page>_<device>.png
const NO_PAD := preload("res://tools/no_pad.gd")
var _page := "play"
var _device := "mouse"
var _t := 0.0
var _done := false
var _lofi: Lofi


func _ready() -> void:
	NO_PAD.out_of_sight()
	process_mode = Node.PROCESS_MODE_ALWAYS
	Progress.file = "user://probe_tornado_ui.json"
	Progress.reset()
	FirstSteps.live = false
	Shuffle.live = false
	DayNight.hour = 12.0
	DayNight.held = true
	Growth.level = 4
	Growth.learned = 750
	for a in OS.get_cmdline_user_args():
		if a.begins_with("mork="):
			Growth.learned = int(a.substr(5))
		elif a in ["pad", "keys", "mouse", "phone"]:
			_device = a
		else:
			_page = a
	Progress.owned["vine"] = true
	if _page != "trade":
		Progress.owned["tornado"] = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	village.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(village)
	_lofi = village.find_child("Lofi", true, false) as Lofi
	_lofi.mouse_enabled = false
	NO_PAD.off.call_deferred()
	_lofi.global_position = Vector2(3560, 170) if _page != "trade" else Vector2(3570, 2440)
	InputDevice.reset()
	TouchLayout._loaded = true
	TouchLayout.reset()
	match _device:
		"keys":
			InputDevice.attack_by = "key"
		"pad":
			InputDevice.family = "pad"


func _process(delta: float) -> void:
	_t += delta
	if _device == "phone" and _t > 0.3:
		var tc := TouchControls.instance()
		if tc and not tc.shown:
			tc.mobile = true
			tc._set_shown(true)
	if _t > 1.2 and not _done:
		_done = true
		match _page:
			"play":
				_lofi._tornado_wait = 9.0
			"trade":
				(get_tree().root.find_child("Trade", true, false) as TalkSpot).used.emit()
				await get_tree().process_frame
				if PauseMenu.trading:
					PauseMenu.trading.focus = 1
			"controls", "lofi":
				PauseMenu.open(get_tree(), _page)
				await get_tree().process_frame
				var m := PauseMenu.instance()
				m.focus = m.items().find_custom(func(r: Dictionary) -> bool: return r["name"] == "Tornado")
			"vines":
				PauseMenu.open(get_tree(), "lofi")
				await get_tree().process_frame
				var v := PauseMenu.instance()
				v.focus = v.items().find_custom(func(r: Dictionary) -> bool: return r["name"] == "Vines")
			"fire":
				var story := get_tree().get_first_node_in_group("story") as Story
				var page := FirePage.sit(story, story.fires.values()[0])
				await get_tree().process_frame
				page.focus = 1
			"edit":
				get_tree().paused = true
				TouchEditor.open(get_tree())
		await get_tree().create_timer(0.7, true, false, true).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/clips/tornado_ui_%s_%s.png" % [_page, _device])
		get_tree().quit()
