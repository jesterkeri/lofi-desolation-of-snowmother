extends RefCounted
## For the picture and film tools: the controller somebody is playing the browser game with must not steer Lofi in here too.
##   preload("res://tools/no_pad.gd").off() after the level is in (InputSetup has bound the buttons by then)

## Swallows whatever still comes from it: some places ask for a button itself (B skips the mammoth's scene).
class Wall extends Node:
	func _ready() -> void:
		name = "NoPad"
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_delta: float) -> void:
		get_parent().move_child(self, -1)             # the last one in the tree is asked first

	func _input(event: InputEvent) -> void:
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()


## The window goes where nobody sees it (he may be playing in the browser meanwhile). It goes on drawing there.
static func out_of_sight() -> void:
	if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
		DisplayServer.window_set_position(Vector2i(-30000, -30000))


static func off() -> void:
	out_of_sight()
	for a in InputMap.get_actions():
		for e in InputMap.action_get_events(a):
			if e is InputEventJoypadButton or e is InputEventJoypadMotion:
				InputMap.action_erase_event(a, e)
	Input.flush_buffered_events()
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(Wall.new())
