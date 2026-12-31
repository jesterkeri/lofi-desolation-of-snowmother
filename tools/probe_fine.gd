extends SceneTree
## Are the characters' drawings read as well as before (scripts/fx/fine.gdshaderinc)? The same people, standing still, at the size they have in windows of several sizes: the way it was
## until 31 Dec 2026 (with the sheets' shrunken copies), the way it is now, and perfect (four times as large; tools/probe_fine.py brings it down and compares).
##   godot --path. --script res://tools/probe_fine.gd [-- --out=build/clips] in a test copy, not headless
const ZOOM := 0.62                              ## the camera's (player_tuning.gd)
const WINDOWS := {"his": 1.94, "1080p": 1.5, "1080p_browser": 1.32, "1366x768": 0.9, "small": 0.7, "1080p_boss": 1.14}      ## how much larger than 1280 x 720 the game is drawn there
const SIZE := Vector2i(1500, 330)
const PEOPLE := ["lofi", "dire_wolf", "yeti_club", "hunter_spear", "yeti_shield", "stone_golem", "mother", "round"]
var _out := "res://build/clips"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	_go.call_deferred()


func _go() -> void:
	for w: String in WINDOWS:
		var k := ZOOM * float(WINDOWS[w])
		var views := {}
		for how: String in ["was", "now", "perfect"]:
			views[how] = _stage(k, how)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		for how: String in views:
			(views[how] as SubViewport).get_texture().get_image().save_png("%s/fine_%s_%s.png" % [_out, w, how])
			(views[how] as SubViewport).queue_free()
	print("drawn")
	quit()


func _stage(k: float, how: String) -> SubViewport:
	var by := 4 if how == "perfect" else 1
	var v := SubViewport.new()
	v.size = SIZE * by
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	var snow := ColorRect.new()
	snow.color = Color(0.80, 0.85, 0.93)
	snow.size = SIZE * by
	v.add_child(snow)
	var stage := Node2D.new()
	stage.scale = Vector2.ONE * k * by
	v.add_child(stage)
	var x := 0.0
	for who: String in PEOPLE:
		var n := _one(who)
		stage.add_child(n)
		n.position = Vector2((90.37 + x) / k, (300.61) / k)
		x += 185.0
		n.process_mode = Node.PROCESS_MODE_DISABLED
		if how == "was":
			_as_before(n)
	return v


func _one(who: String) -> Node2D:
	seed(11)                                    # (the villagers breathe out of step: here all three of each have to stand alike)
	if who == "lofi":
		var s := SpriteView.make("se")
		(s.get_node("Body") as Sprite2D).frame = 19
		return s
	if who in ["mother", "round"]:
		var p: Node2D = load("res://scripts/world/villager.gd").new()
		p.set("who", who)
		return p
	var holder := Node2D.new()
	var b := BeastView.new()
	b.who = who
	b.coat = 1 if who == "dire_wolf" else -1
	holder.add_child(b)
	b.ready.connect(func() -> void:
		b.play("run" if b.has("run") else "walk")
		b.face(Vector2(1, 0.6))
		b.at(0.21))
	return holder


## The shaders as they were: one look at the sheet, with its shrunken copies.
func _as_before(n: Node) -> void:
	for c in n.find_children("*", "Sprite2D", true, false):
		var s := c as Sprite2D
		if not Fine.reads(s):
			continue
		var m := s.material.duplicate() as ShaderMaterial
		var old := Shader.new()
		old.code = m.shader.code.replace("FINE(c, UV)", "c = texture(TEXTURE, UV);")
		m.shader = old
		s.material = m
