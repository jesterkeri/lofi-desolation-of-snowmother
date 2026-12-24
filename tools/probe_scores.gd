extends Node
## Pictures of the end-of-run card, the sign-in list and the leaderboard (ScoreScreens), with the stand-in wallet.
##   godot --path. res://tools/ProbeScores.tscn -- [phone|pad] -> build/clips/scores_<name>[_phone].png
const SHOTS := ["guest", "sign_in", "sending", "sent", "error", "board", "board_guest", "account", "setup", "challenge", "beaten", "tip_attack", "tip_roll", "tip_flash"]

var surv: Survival
var phone := false
var pad := false


static func _pad(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	return e


static func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return e


func _ready() -> void:
	SurvivalTips.file = "user://probe_tips.json"
	process_mode = Node.PROCESS_MODE_ALWAYS
	phone = "phone" in OS.get_cmdline_user_args()
	pad = "pad" in OS.get_cmdline_user_args()
	surv = load("res://scenes/survival/Survival.tscn").instantiate()
	surv.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(surv)
	surv.lofi.mouse_enabled = false
	SuiLink.pretend().delay = 0.05
	await get_tree().create_timer(3.0).timeout
	if phone:
		var tc := TouchControls.instance()
		tc.mobile = true
		tc._set_shown(true)
	var s: ScoreScreens = surv.hud._over
	surv.hud.show_game_over({"score": 6850, "wave": 5, "waves": 4, "kills": 14, "time_ms": 143_000})
	for shot: String in SHOTS:
		match shot:
			"guest":
				s.focus = 1
			"sign_in":
				await get_tree().create_timer(0.8).timeout
				s.activate()
			"sending":
				s.activate()
				await get_tree().create_timer(0.3).timeout
				s.rank = -1
				s.busy = "Sending your run"
			"sent":
				s.busy = ""
				s.rank = 7
				s.focus = 0
			"error":
				s.rank = -1
				s.focus = 1
				s.note = SuiLink.words("popup_blocked")
			"board":
				var sui := SuiLink.pretend()
				for i in 9:
					sui.entries.append({"player": "0x%064x" % (0xcafe000 + i * 104729), "score": 1400 - i * 130, "waves": maxi(2 - i / 3, 0)})
				var names := ["Snow Tusk", "Kike", "", "Wadé J7", "Moon Howler", "", "Ṣadé", "Ice Drifter", "Chukwuemeka"]
				for i in sui.entries.size():
					if names[i % 9] != "":
						sui.profiles[sui.entries[i]["player"]] = {"name": names[i % 9], "face": (i * 4 + 1) % 15}
				sui.profiles[sui.address] = {"name": "Jester", "face": 4}
				sui.entries.insert(4, {"player": sui.address, "score": 8400, "waves": 6})
				s.note = ""
				s.show_board()
				await get_tree().create_timer(0.3).timeout
			"board_guest":
				await SuiLink.sign_out()
			"account":
				s.close()
				await SuiLink.sign_in("google")
				ScoreScreens.open_sign_in(get_tree())
				await get_tree().create_timer(0.5).timeout
			"setup":
				var p := get_tree().root.get_child(-1) as ScoreScreens
				p._setup = true
				p.draft_name = "Snow Tusk"
				p.draft_face = 9
				p.focus = 2
			"challenge":
				(get_tree().root.get_child(-1) as ScoreScreens).close()
				Challenge.pretend = {"target": {"score": 11950.0, "name": "Jester", "face": 11.0}, "answer": "copied"}
				ScoreScreens.open_challenge(get_tree())
			"beaten":
				(get_tree().root.get_child(-1) as ScoreScreens).close()
				surv.hud.show_game_over({"score": 9200, "wave": 7, "waves": 6, "kills": 21, "time_ms": 189_000})
				await get_tree().create_timer(0.8).timeout
				if pad:
					InputDevice.note(_pad(JOY_BUTTON_X))
				s.focus = s.rows().find_custom(func(r: Dictionary) -> bool: return r["do"] == "share")
				s.activate(pad)
			"tip_attack", "tip_roll", "tip_flash":
				s.close()
				surv.hud.story.visible = true
				surv.hud.show_survival(350, 2)
				if pad:
					InputDevice.note(_pad(JOY_BUTTON_X))
				elif not phone:
					InputDevice.note(_key(KEY_J))
				surv.hud.tips.tip = shot.trim_prefix("tip_")
				surv.hud.tips._t = 0.0
				await get_tree().create_timer(0.6).timeout
		await get_tree().create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/clips/scores_%s%s.png" % [shot, "_phone" if phone else ("_pad" if pad else "")])
	get_tree().quit()
