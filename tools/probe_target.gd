extends Node
## Pictures of whom Lofi means (soft_target.gd, the gold corners in foe_tags.gd).
##   godot --path. res://tools/ProbeTarget.tscn -- <hour> <Lofi's level> <name> <x,y where he stands> <push> <kind:level:right:down[:still]> ...
## A kind with ! behind it has not seen him yet. push = right,down of the left stick from the first picture on ("0,0" = let go; "aim:1,0" = the right stick). Three pictures, build/clips/<name>_<n>.png: before the push, and
## 0.12 and 0.6 seconds after it.

const MOVES := ["move_left", "move_right", "move_up", "move_down"]
const AIMS := ["aim_left", "aim_right", "aim_up", "aim_down"]


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Progress.file = "user://probe_target_%d.json" % OS.get_process_id()
	Progress.reset()
	FirstSteps.live = false
	TitleScreen.shown_once = true
	DayNight.hour = float(a[0])
	DayNight.held = true
	Growth.level = int(a[1])
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	preload("res://tools/no_pad.gd").off()
	await get_tree().process_frame
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	lofi.invincible = true
	lofi.global_position = Vector2(float(a[3].get_slice(",", 0)), float(a[3].get_slice(",", 1)))
	var story := get_tree().get_first_node_in_group("story") as Story
	for e in story.encounters:
		e.set_physics_process(false)
	await get_tree().create_timer(1.5).timeout
	for w in a.slice(5):
		var p := w.split(":")
		var e := Encounter.enemy(p[0].trim_suffix("!"), int(p[1]))
		e.position = lofi.global_position + Vector2(float(p[2]), float(p[3]))
		story.world.add_child(e)
		if p[0].ends_with("!"):
			e.set("target", null)
		if p.size() > 4:
			get_tree().create_timer(0.6).timeout.connect(e.set_physics_process.bind(false))
	await get_tree().create_timer(1.0).timeout
	await _picture(a[2], 0)
	var names := AIMS if a[4].begins_with("aim:") else MOVES
	var v := Vector2(float(a[4].trim_prefix("aim:").get_slice(",", 0)), float(a[4].get_slice(",", 1)))
	for k: Array in [[0, -v.x], [1, v.x], [2, -v.y], [3, v.y]]:
		if k[1] > 0.0:
			Input.action_press(names[k[0]], k[1])
	await get_tree().create_timer(0.12).timeout
	await _picture(a[2], 1)
	await get_tree().create_timer(0.48).timeout
	await _picture(a[2], 2)
	Progress.forget()
	get_tree().quit()


func _picture(called: String, n: int) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/clips/%s_%d.png" % [called, n])
