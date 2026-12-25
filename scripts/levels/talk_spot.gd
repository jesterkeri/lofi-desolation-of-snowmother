class_name TalkSpot
extends Node2D
## Walk up to it and press E (controller Y) to talk: a small "E Talk" prompt shows while Lofi is close, and the
## press opens the DialogueBox with the lines in `dialogue` (a JSON list of {name, portrait, text}). Lofi turns to
## face the spot. Put one on any character who speaks (the yeti mother, the arguing villagers, Ullr at the gate).

@export_file("*.json") var dialogue := ""
@export var radius := 120.0                    ## screen pixels from Lofi's feet
@export var prompt_offset := Vector2(0, -170)
@export var word := "Talk"                     ## what the prompt says (a fire says "Rest")

signal used                                    ## pressed while he is near

const BREATH := 0.45                           ## seconds after a talk in which a press starts nothing: whoever hammers through one would begin it again

var near := false                              ## Lofi is close enough to talk (the phone's Talk button shows)
var _lofi: Node2D
var _prompt: PanelContainer
var _label: Label
var _breath := 0.0


func _ready() -> void:
	add_to_group("talk_spot")
	_prompt = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.06, 0.075, 0.85)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10; sb.content_margin_right = 10
	sb.content_margin_top = 4; sb.content_margin_bottom = 4
	_prompt.add_theme_stylebox_override("panel", sb)
	var label := Label.new()
	_label = label
	label.text = "E  " + word
	label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.93))
	label.add_theme_font_size_override("font_size", 16)
	_prompt.add_child(label)
	_prompt.position = prompt_offset - Vector2(36, 0)
	_prompt.z_index = 50
	_prompt.visible = false
	add_child(_prompt)


func _process(delta: float) -> void:
	_breath = BREATH if DialogueBox.active else maxf(_breath - delta, 0.0)
	if _lofi == null or not is_instance_valid(_lofi):
		_lofi = get_tree().root.find_child("Lofi", true, false) as Node2D
		if _lofi == null:
			return
	var away := _lofi.global_position.distance_to(global_position)
	if away > radius:
		if near or _prompt.visible:
			near = false
			_prompt.visible = false
		return
	near = away <= radius and not _lofi.get("resting") and not (dialogue != "" and _hunted())
	if near:                                       # two in reach (the hunter beside his fire): only the nearer one answers
		for s: TalkSpot in get_tree().get_nodes_in_group("talk_spot"):
			var d := _lofi.global_position.distance_to(s.global_position)
			if s != self and d <= s.radius and (d < away or (d == away and s.get_index() < get_index())):
				near = false
	_prompt.visible = near and not DialogueBox.active
	_label.text = word if TouchControls.active else InputDevice.key_name("talk") + "  " + word   # phone: the Talk button
	var pressed := _breath <= 0.0 and InputMap.has_action("interact") and Input.is_action_just_pressed("interact")
	if near and not DialogueBox.active and pressed:
		used.emit()
	if near and not DialogueBox.active and pressed and dialogue != "":
		var lines := DialogueBox.load_lines(dialogue)
		if lines.is_empty():
			return
		if _lofi.has_method("face_toward"):
			_lofi.face_toward(global_position - _lofi.global_position)
		DialogueBox.open(get_tree(), lines)


## Nobody chats with a wolf at his heels (they follow him a long way, also into the hunter's camp).
func _hunted() -> bool:
	var story := get_tree().get_first_node_in_group("story")
	return story != null and story.has_method("hunted") and story.call("hunted")
