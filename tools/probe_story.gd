extends Node
## Pictures of a picture story at chosen seconds, without the game around it.
##   godot --path. res://tools/ProbeStory.tscn --resolution 1280x720 -- intro 2,7,12,20 [phone]
## "test" instead of a name: a made-up story on the title picture (while the paintings are not in yet). Writes build/clips/story_<second>.png
var _at: Array = []
var _t := 0.0
var _phone := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args()
	var name := a[0] if a.size() > 0 else "intro"
	_at = Array((a[1] if a.size() > 1 else "2,7").split(",")).map(func(s: String) -> float: return float(s))
	_phone = a.size() > 2 and a[2] == "phone"
	InputSetup.ensure()
	InputDevice.reset()
	TouchControls.active = _phone
	if name == "test":
		PictureStory.folder = "user://"
		var pic := "res://art/ui/title/title.png"
		var f := FileAccess.open("user://probe_story.json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"pictures": [
			{"picture": pic, "voice": "", "dark": 4.6, "stay": 14.0, "snow": 1.0, "look": [[0.25, 0.55, 1.5], [0.4, 0.5, 1.15]], "parts": [{"at": 0.0, "text": "Sit down, little ones."}, {"at": 1.6, "text": "Closer."}, {"at": 2.6, "text": "Not on my foot."},
				{"at": 4.4, "fresh": true, "text": "Once, when the world was mostly white, there lived a yeti named Lofi."}, {"at": 8.6, "fresh": true, "text": "He liked three things."}, {"at": 10.2, "text": "Snow."}, {"at": 11.0, "text": "Naps."}, {"at": 11.8, "text": "And not being woken up."}]},
			{"picture": pic, "voice": "", "stay": 9.0, "look": [[0.75, 0.45, 1.6], [0.7, 0.5, 1.3]], "parts": [{"at": 0.0, "text": "Then, one morning, the icicles began to drip."}, {"at": 3.0, "text": "Drip."}, {"at": 3.8, "text": "Drop."}]}]}))
		f.close()
		name = "probe_story"
	await get_tree().process_frame
	PictureStory.play(get_tree(), name, func() -> void: get_tree().quit())


func _process(delta: float) -> void:
	_t += delta
	if not _at.is_empty() and _t >= float(_at[0]):
		var s: float = _at.pop_front()
		get_viewport().get_texture().get_image().save_png("res://build/clips/story_%s%s.png" % [str(s), "_phone" if _phone else ""])
		if _at.is_empty():
			get_tree().quit()
