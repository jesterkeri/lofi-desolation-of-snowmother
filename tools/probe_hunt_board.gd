extends Node
## Pictures of the leaderboard's two tabs, and of the end of a run in both kinds of survival: for a guest, for somebody who is signed in, and when it can't be ranked.
##   godot --path. --resolution 1280x720 res://tools/ProbeHuntBoard.tscn -- [phone|pad] -> build/clips/hunt_board_<name>[_phone|_pad].png

const NAMES := ["Snow Tusk", "Jester", "Bone Walker", "Ṣadé", "Winter Howler", "Pine Drifter", "mammothmia", "Ash Claw", "Yeti McYetface", "Frost Paw", "", "Ice Mane"]
var how := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	preload("res://tools/no_pad.gd").out_of_sight()
	for a in OS.get_cmdline_user_args():
		how = a
	await get_tree().process_frame
	var sui := SuiLink.pretend()
	sui.delay = 0.05
	for i in 9:
		sui.hunts.append({"address": "0x%064x" % (0xabc123 + i * 7919), "score": 0, "wave": 6 - i / 2, "ms": 140_000 - i * 9_300, "kills": 20 - i, "level": 9 - i % 6})
	var k := 0
	for h in sui.hunts:
		if NAMES[k % NAMES.size()] != "":
			sui.profiles[h["address"]] = {"name": NAMES[k % NAMES.size()], "face": (k * 4 + 1) % SuiLink.FACES}
		k += 1
	sui.profiles["0x%064x" % 0xa11ce] = {"name": "Jester Keri", "face": 0}
	var hud := ColorRect.new()
	hud.color = Color("26324a")
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(hud)
	var bg := TextureRect.new()
	bg.texture = load("res://art/ui/title/title.png")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg)
	_hand()
	var run := {"time_ms": 341_000, "kills": 58, "level": 14, "wave": 14, "best_ms": 341_000, "record": true}
	var ran := func(ms: int) -> void: sui.ran("hunt", {"wave": 1 + floori(ms / 25_000.0), "kills": 58, "ms": ms})
	ran.call(341_000)
	var page := HuntPage.show_run(self, run)
	page.focus = 1
	await _shot("1_guest")
	page.close()
	await SuiLink.sign_in("google")
	await SuiLink.profile()
	ran.call(341_000)
	page = HuntPage.show_run(self, run)
	await get_tree().create_timer(0.5).timeout
	await _shot("2_sent")
	page.close()
	ran.call(88_000)
	page = HuntPage.show_run(self, run.merged({"time_ms": 88_000, "wave": 4, "kills": 9, "record": false}, true))
	await get_tree().create_timer(0.5).timeout
	await _shot("3_shorter")
	page.close()
	sui.fail = "offline"
	ran.call(341_000)
	page = HuntPage.show_run(self, run)
	await get_tree().create_timer(0.5).timeout
	await _shot("4_no_connection")
	page.close()
	var card := ScoreScreens.new()
	add_child(card)
	var canyon := {"score": 13_450, "wave": 10, "waves": 9, "kills": 37, "time_ms": 243_000}
	sui.ran("canyon", {"score": 13_450, "wave": 10, "kills": 37, "ms": 243_000})
	card.show_run(canyon)
	await _shot("8_canyon")
	card._send()
	await get_tree().create_timer(0.5).timeout
	await _shot("9_canyon_sent")
	sui.fail = "offline"
	sui.ran("canyon", {"score": 13_450})
	card.show_run(canyon)
	await _shot("10_canyon_no_connection")
	card.close()
	var s := ScoreScreens.open_board(get_tree(), "hunt")
	await _shot("5_board_hunt")
	s._turn_to("canyon")
	await _shot("6_board_canyon")
	s.close()
	for i in 30:
		sui.hunts.push_front({"address": "0x%064x" % (0xcafe00 + i), "score": 0, "wave": 21, "ms": 500_000 + i * 1000, "kills": 60, "level": 15})
	s = ScoreScreens.open_board(get_tree(), "hunt")
	await _shot("7_far_down")
	s.close()
	await SuiLink.sign_out()
	s = ScoreScreens.open_board(get_tree(), "canyon")
	await _shot("11_guest")
	get_tree().quit()


func _hand() -> void:
	var e: InputEvent
	if how == "phone":
		TouchControls.active = true
		e = InputEventScreenTouch.new()
		(e as InputEventScreenTouch).pressed = true
	elif how == "pad":
		e = InputEventJoypadButton.new()
		(e as InputEventJoypadButton).button_index = JOY_BUTTON_X
		(e as InputEventJoypadButton).pressed = true
	else:
		e = InputEventKey.new()
		(e as InputEventKey).physical_keycode = KEY_W
		(e as InputEventKey).pressed = true
	InputDevice.note(e)


func _shot(what: String) -> void:
	await get_tree().create_timer(0.7).timeout
	_hand()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/clips/hunt_board_%s%s.png" % [what, "_" + how if how != "" else ""])
