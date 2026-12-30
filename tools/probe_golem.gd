extends Node
## Pictures of Lofi's golem in the game and of everything in the interface that knows him. godot --path. --resolution 1920x1080 res://tools/ProbeGolem.tscn -- <page> [pad|keys|mouse|phone] [mork=1200] [hour=14] [at=x,y] [name=...]
##   page: play (with enemies) | beside (only the two of them) | canyon | trade | controls | lofi | fire | edit -> build/clips/golem_<page>_<device>.png
const NO_PAD := preload("res://tools/no_pad.gd")
var _page := "play"
var _device := "mouse"
var _name := ""
var _at := Vector2(6950, 1180)
var _t := 0.0
var _done := false
var _lofi: Lofi
var _golem: Golem


func _ready() -> void:
	NO_PAD.out_of_sight()
	process_mode = Node.PROCESS_MODE_ALWAYS
	Progress.file = "user://probe_golem.json"
	Progress.reset()
	FirstSteps.live = false
	Shuffle.live = false
	Golem.live = true
	Golem.blind = not Golem.drawn()
	DayNight.hour = 13.0
	DayNight.held = true
	Growth.level = 12
	Growth.learned = 1200
	for a in OS.get_cmdline_user_args():
		if a.begins_with("mork="):
			Growth.learned = int(a.substr(5))
		elif a.begins_with("hour="):
			DayNight.hour = float(a.substr(5))
		elif a.begins_with("at="):
			_at = Vector2(float(a.substr(3).get_slice(",", 0)), float(a.substr(3).get_slice(",", 1)))
		elif a.begins_with("name="):
			_name = a.substr(5)
		elif a in ["pad", "keys", "mouse", "phone"]:
			_device = a
		else:
			_page = a
	Progress.owned["vine"] = true
	Progress.owned["tornado"] = true
	if _page != "trade":
		Progress.owned["golem"] = true
	var land: Node = load("res://scenes/levels/VillageSquare.tscn" if _page != "canyon" else "res://scenes/survival/Survival.tscn").instantiate()
	land.process_mode = Node.PROCESS_MODE_PAUSABLE
	if _page == "canyon":
		Progress.save()
	add_child(land)
	_lofi = land.find_child("Lofi", true, false) as Lofi if _page != "canyon" else (land as Survival).lofi
	_lofi.mouse_enabled = false
	NO_PAD.off.call_deferred()
	if _page != "canyon":
		_lofi.global_position = _at if _page in ["play", "beside"] else (Vector2(3560, 170) if _page != "trade" else Vector2(3570, 2440))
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
	if _t > 1.4 and _golem == null and _page in ["play", "beside", "canyon"]:
		_lofi.max_hp = Growth.lofi_health(_lofi.tuning.max_hp)
		_lofi.hp = _lofi.max_hp
		_lofi._set_aim(Vector2(1.0, 0.45).normalized(), true)
		_golem = Golem.rise(_lofi)
		_golem._again = true                                      # (no roar: the picture must stand still)
		_golem._come_up()
		_golem._yaw = Vector2(1.0, 0.9).angle()
		_golem.global_position = _lofi.global_position + Vector2(190, -60)
		if _page == "play":
			_golem.hp = roundi(_golem.max_hp * 0.72)
			for f: Array in [["wolf", Vector2(430, 40)], ["yeti", Vector2(520, -130)], ["wolf", Vector2(360, 170)]]:
				var e := Encounter.enemy(f[0], 12)
				e.position = _lofi.global_position + f[1]
				e.set("target", _golem)
				e.set("run_speed", 1.0)
				e.set("walk_speed", 1.0)
				_lofi.get_parent().add_child(e)
				e.set("_cool", 99.0)
				e.set("_face", -(f[1] as Vector2) + Vector2(190, -60))
	if _golem and is_instance_valid(_golem):
		_golem._rest = 9.0
	if _t > (3.4 if _page in ["play", "beside", "canyon"] else 1.4) and not _done:
		_done = true
		match _page:
			"trade":
				(get_tree().root.find_child("Trade", true, false) as TalkSpot).used.emit()
				await get_tree().process_frame
				if PauseMenu.trading:
					PauseMenu.trading.focus = 2
			"controls", "lofi":
				PauseMenu.open(get_tree(), _page)
				await get_tree().process_frame
				var m := PauseMenu.instance()
				m.focus = m.items().find_custom(func(r: Dictionary) -> bool: return r["name"] == "Hrungnir")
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
		get_viewport().get_texture().get_image().save_png("res://build/clips/golem_%s_%s.png" % [_page if _name == "" else _name, _device])
		get_tree().quit()
