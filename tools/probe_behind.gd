extends Node
## Pictures of Lofi and enemies behind things, to judge the outline (scripts/world/see_through.gd).
##   godot --path. --resolution 1920x1080 res://tools/ProbeBehind.tscn -- <x> <y> [hour] [name] -> build/clips/behind_<name>.png
## A wolf stands to his left, a club yeti to his right, all behind the same thing if it is wide enough.

var _t := 0.0
var _name := "a"


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var at := Vector2(float(a[0]), float(a[1]))
	if a.size() > 2:
		DayNight.hour = float(a[2])
	if a.size() > 3:
		_name = a[3]
	FirstSteps.live = false
	var village: Room = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	var lofi := village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	lofi.global_position = at
	for land: String in ["Road", "OpenLand", "VillageGate"]:
		(village.get_node(land) as Outland).look(at, true)
	for e: Node in get_tree().get_nodes_in_group("story"):
		e.process_mode = Node.PROCESS_MODE_DISABLED            # nobody else comes
	var w := DireWolf.new()
	w.position = at + Vector2(float(a[4]) if a.size() > 4 else -230.0, 10)
	w.coat = 1
	var y := YetiMob.new()
	y.position = at + Vector2(200, -20)
	for e: Node2D in [w, y]:
		village.get_node("World").add_child(e)
		e.set_physics_process(false)
		(e.get("view") as BeastView).face(Vector2(1, 0.3))
		(e.get("view") as BeastView).advance(0.01)


func _process(delta: float) -> void:
	_t += delta
	if _t > 2.2:
		get_viewport().get_texture().get_image().save_png("res://build/clips/behind_%s.png" % _name)
		var said := []
		for id: int in SeeThrough._busy:
			said.append((SeeThrough._busy[id] as Node).get_parent().name)
		print("outlines on: ", said, "  Lofi ", SeeThrough.max_amount())
		get_tree().quit()
