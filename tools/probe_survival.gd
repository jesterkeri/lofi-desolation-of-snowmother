extends Node
## Pictures of the survival arena: Lofi put at given spots of the fenced yard, one shot each.
##   godot --path. res://tools/ProbeSurvival.tscn -- 3820,150 4400,-690 -> build/clips/arena_<x>_<y>.png
var spots: Array[Vector2] = []
var surv: Survival
var _k := 0
var _t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		spots.append(Vector2(float(a.get_slice(",", 0)), float(a.get_slice(",", 1))))
	surv = load("res://scenes/survival/Survival.tscn").instantiate()
	add_child(surv)
	surv.lofi.mouse_enabled = false
	surv.lofi.max_hp = 100000
	surv.lofi.hp = 100000
	surv.lofi.global_position = spots[0]


func _process(delta: float) -> void:
	_t += delta
	if _t < (6.0 if _k == 0 else 1.6):
		return
	var at := spots[_k]
	get_viewport().get_texture().get_image().save_png("res://build/clips/arena_%d_%d.png" % [int(at.x), int(at.y)])
	print("SHOT ", at, " lofi ", surv.lofi.global_position, " enemies ", surv.alive())
	_k += 1
	_t = 0.0
	if _k >= spots.size():
		get_tree().quit()
		return
	surv.lofi.global_position = spots[_k]
