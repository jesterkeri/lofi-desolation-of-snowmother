class_name InputSetup
## Controller and mouse bindings, added to the input map at startup (the keyboard ones live in
## project.godot). Kept in code so they are easy to read and change.
##
## Controller: left stick or d-pad moves (any push runs at full pace, like Hades; no walk),
##   L3 (click the stick) sprints until you stop, X attacks, B rolls, A or RB flash steps, LB calls the vines, LT the tornado, R3 (click the right stick) the golem, RT drinks from the flask. In menus A chooses and B goes back.
## Keyboard extra: hold Shift to sprint. Space rolls, Q (or K) flash steps, R calls the vines, T the tornado, G the golem, F drinks from the flask.
## Talk: E (controller Y) next to someone; the same press, J/X/A, Space, Enter or a click moves the talk box on.
## Mouse: hold the left button to run to the cursor (a click runs to that spot),
##   the right button swings toward it. Space rolls, Q (or K) flash steps, Shift sprints, WASD moves in screen directions.
##   Until 18 Dec: W ran toward the cursor, left click swung, right click flash stepped.
## Controller: twin-stick. The left stick moves; the right stick aims (he faces it while it is pushed).


static func ensure() -> void:
	if InputMap.has_action("move_mouse"):
		return  # already done (one Lofi per scene, but tests build many)
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)
	_button("move_left", JOY_BUTTON_DPAD_LEFT)
	_button("move_right", JOY_BUTTON_DPAD_RIGHT)
	_button("move_up", JOY_BUTTON_DPAD_UP)
	_button("move_down", JOY_BUTTON_DPAD_DOWN)
	_button("attack", JOY_BUTTON_X)
	_button("flash_step", JOY_BUTTON_A)
	_button("flash_step", JOY_BUTTON_RIGHT_SHOULDER)
	_key("flash_step", KEY_Q)
	for e in InputMap.action_get_events("flash_step"):          # Space is the dodge roll's now (Path of Exile 2's way)
		if e is InputEventKey and (e as InputEventKey).physical_keycode == KEY_SPACE:
			InputMap.action_erase_event("flash_step", e)
	_key("roll", KEY_SPACE)                       # until the roll's drawings are in, this is still a flash step (lofi.gd)
	_button("roll", JOY_BUTTON_B)
	_key("vine", KEY_R)                           # the vine attack, once he has bought it (Vines)
	_button("vine", JOY_BUTTON_LEFT_SHOULDER)
	_key("tornado", KEY_T)                        # the tornado, once he has bought it (Tornado)
	_axis("tornado", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_key("golem", KEY_G)                          # the golem, once he has bought him (Golem)
	_button("golem", JOY_BUTTON_RIGHT_STICK)
	_key("flask", KEY_F)                          # a drink from his flask (Lofi.flasks)
	_axis("flask", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_mouse("move_mouse", MOUSE_BUTTON_LEFT)       # hold: run to the cursor; a click: run to that spot
	_mouse("attack_mouse", MOUSE_BUTTON_RIGHT)    # swing toward the cursor
	_axis("aim_left", JOY_AXIS_RIGHT_X, -1.0)     # right stick aims (facing while standing, and attacks)
	_axis("aim_right", JOY_AXIS_RIGHT_X, 1.0)
	_axis("aim_up", JOY_AXIS_RIGHT_Y, -1.0)
	_axis("aim_down", JOY_AXIS_RIGHT_Y, 1.0)
	_key("sprint", KEY_SHIFT)                     # hold to sprint
	_button("sprint_toggle", JOY_BUTTON_LEFT_STICK)  # click L3: sprint until you stop
	_key("interact", KEY_E)                       # talk to someone close by (and move a talk box on)
	_button("interact", JOY_BUTTON_Y)
	_button("pause", JOY_BUTTON_START)            # the pause menu (Esc on the keyboard, in project.godot)
	_button("ui_accept", JOY_BUTTON_A)            # "Select A" in every menu: Godot's own ui_accept has only keys


static func _add(action: String, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		event.device = -1                         # any controller: with two paired, the one in hand can sit in the second slot
	InputMap.action_add_event(action, event)


static func _axis(action: String, axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	_add(action, e)


static func _button(action: String, button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	_add(action, e)


static func _key(action: String, key: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	_add(action, e)


static func _mouse(action: String, button: MouseButton) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	_add(action, e)
