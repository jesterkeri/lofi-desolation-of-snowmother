class_name InputDevice
extends Node
## Which controls the player is using right now, so the HUD's key tags, the help line and the talk prompt show the
## right buttons.
##   scheme() is one of:
##     "mouse" keyboard and mouse, swinging with the right mouse button (Path of Exile 2's way; the default)
##     "keys" keyboard only, swinging with J
##     "pad" a controller
##     "touch" the phone buttons are showing (TouchControls.active); the buttons are the prompts, no tags
## The last device pressed wins: a key or a mouse click means keyboard and mouse, a controller button or a stick pushed
## past half way means the controller. Mouse movement alone changes nothing (a nudged mouse must not flip a controller
## player's prompts). Mouse or keys: how he last swung (right mouse or J). Before the first swing, the keys if only keys
## have been used, so a keyboard-only player sees J from the first step. WASD never flips a mouse player to "keys"
## (Path of Exile 2 players move with WASD and swing with the mouse), so the tags do not flicker while both are in use.

static var family := "kbm"              ## "kbm" or "pad" (touch comes from TouchControls.active)
static var attack_by := "mouse"         ## keyboard and mouse: "mouse" (right button) or "key" (J)
static var flash_by := "space"          ## keyboard: "space" or "k"
static var _mouse_used := false         ## a real mouse button has been pressed this session

const PAD_PUSH := 0.5                   ## stick travel that counts as using the controller
const MOVE_KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]

static var _instance: InputDevice


## One watcher for the whole game, kept across level changes (like TouchControls).
static func ensure(tree: SceneTree) -> void:
	if is_instance_valid(_instance):
		return
	_instance = InputDevice.new()
	_instance.name = "InputDevice"
	_instance.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child.call_deferred(_instance)


static func reset() -> void:
	family = "kbm"
	attack_by = "mouse"
	flash_by = "space"
	_mouse_used = false


## Is the dodge roll in the game? Then Space (B on a controller) rolls and the flash step sits on Q.
static func has_roll() -> bool:
	return SpriteView.ROLL_LIVE and (SpriteView.info().get("anims", {}) as Dictionary).has("roll")


static func scheme() -> String:
	if TouchControls.active:
		return "touch"
	if family == "pad":
		return "pad"
	return "mouse" if attack_by == "mouse" else "keys"


## The button for an action under the current scheme, as words for help lines and prompts.
static func key_name(action: String) -> String:
	var s := scheme()
	match action:
		"move":
			return {"mouse": "Hold left mouse", "keys": "WASD", "pad": "Left stick"}.get(s, "")
		"aim":
			return {"pad": "Right stick"}.get(s, "")     # the mouse aims the swing itself; no line for it
		"attack":
			return {"mouse": "Right mouse", "keys": "J", "pad": "X"}.get(s, "")
		"flash":
			if s == "pad":
				return "A"
			return "K" if flash_by == "k" else ("Q" if has_roll() else "Space")
		"roll":
			return "B" if s == "pad" else "Space"
		"vine":
			return "LB" if s == "pad" else "R"
		"tornado":
			return "LT" if s == "pad" else "T"
		"golem":
			return "R3" if s == "pad" else "G"
		"flask":
			return "RT" if s == "pad" else "F"
		"sprint":
			return "L3" if s == "pad" else "Shift"
		"talk":
			return "Y" if s == "pad" else "E"
		"confirm":
			return {"mouse": "Enter / click", "keys": "Enter / J", "pad": "X"}.get(s, "")
	return ""


func _input(event: InputEvent) -> void:
	note(event)


## Reads one input event (the watcher calls it; tests can too).
static func note(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed or mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if Time.get_ticks_msec() - TouchControls.last_touch_ms < 800:
			return                               # browsers add a mouse click after a tap
		if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
			return
		family = "kbm"
		attack_by = "mouse"
		_mouse_used = true
	elif event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		family = "kbm"
		var code := k.physical_keycode
		if code == KEY_J:
			attack_by = "key"
		elif code in MOVE_KEYS and not _mouse_used:
			attack_by = "key"                    # moving with the keys and never clicked: a keyboard-only player
		if code == KEY_K:
			flash_by = "k"
		elif code == KEY_SPACE:
			flash_by = "space"
	elif event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			family = "pad"
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) >= PAD_PUSH:
			family = "pad"
