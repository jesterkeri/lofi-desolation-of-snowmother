extends Node
## Pictures of the page that asks which of two saved games shall count (SavesPage), and of what the sign-in and the profile say about the saved game.
##   godot --path. --resolution 1600x900 res://tools/ProbeSaves.tscn -- [phone|pad] -> build/clips/saves_<name>[_phone].png

class Copies extends RefCounted:
	var owner := ""
	var state := ""
	var two := {}
	func meet(_t: String) -> String: return ""
	func keep(_t: String, _anew: bool) -> void: pass
	func look() -> String: return state
	func offer() -> String: return JSON.stringify(two)
	func choose(_w: String) -> String: return ""
	func server() -> String: return "yes"
	func whose() -> String: return owner

var how := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args()
	how = "_phone" if a.has("phone") else ("_pad" if a.has("pad") else "")
	Progress.file = "user://probe_saves.json"
	SaveLink.folder = "user://probe_saves_"
	var c := Copies.new()
	SaveLink.pretend = c
	Progress.forget()
	add_child(load("res://scenes/levels/VillageSquare.tscn").instantiate())
	await get_tree().create_timer(1.5).timeout
	if a.has("phone"):
		var tc := TouchControls.instance()
		tc.mobile = true
		tc._set_shown(true)
		TouchControls.last_touch_ms = Time.get_ticks_msec()
	Growth.level = 3
	Progress.save()
	var game := func(level: int, mork: int, at: Array) -> String: return JSON.stringify({"level": level, "learned": mork, "last_fire": "camp", "here": {"at": at}})
	c.two = {"here": {"all": {"game": game.call(3, 25, [2400, 1700]), "more": {}}, "ago": 3.0 * 24 * 3600000}, "there": {"all": {"game": game.call(12, 340, [15400, -600]), "more": {}}, "ago": 40.0 * 60000}, "profile": true}
	c.state = "ask"
	TitleScreen.open(get_tree())
	await _wait(2.6)
	_device(a)
	await _shot("ask")
	var p := PauseMenu.trading as SavesPage
	p.activate()
	_device(a)
	await _shot("sure")
	p._forget()
	p.focus = 1
	_device(a)
	await _shot("here")
	p.focus = 2
	_device(a)
	await _shot("later")
	p.close()
	c.state = ""
	await _wait(0.6)
	var s := ScoreScreens.open_sign_in(get_tree())
	_device(a)
	await _shot("sign_in")
	s.busy = "Your wallet asks you to sign, so that your game goes with this profile"
	_device(a)
	await _shot("sign_in_wallet")
	s.close()
	SuiLink.pretend().profiles["0x%064x" % 0xa11ce] = {"name": "Jester", "face": 11}
	await SuiLink.sign_in("google")
	await SuiLink.profile()
	s = ScoreScreens.open_sign_in(get_tree())
	await _wait(1.0)
	for what: Array in [["profile_not_yet", "", ""], ["profile", SuiLink.address(), ""], ["profile_take", SuiLink.address(), "take"], ["profile_ask", SuiLink.address(), "ask"]]:
		c.owner = what[1]
		c.state = what[2]
		_device(a)
		await _shot(what[0])
	Progress.forget()
	get_tree().quit()


func _device(a: PackedStringArray) -> void:
	if a.has("pad"):
		var e := InputEventJoypadButton.new()
		e.button_index = JOY_BUTTON_LEFT_STICK
		e.pressed = true
		InputDevice.note(e)
	elif a.has("phone"):
		var e := InputEventScreenTouch.new()
		e.pressed = true
		InputDevice.note(e)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _shot(name: String) -> void:
	await _wait(0.4)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/clips/saves_%s%s.png" % [name, how])
