class_name LevelExit
extends Area2D
## Walking into it takes Lofi to the next level (the village's bridge leads to the training yard and back). He arrives
## at the Marker2D named `arrive_at` in the new level, facing the way it says (its "face" metadata). A target that
## doesn't exist yet (the gate) does nothing.

static var arrival := ""                     ## the marker the next level should put Lofi on ("" = its own spawn)

@export_file("*.tscn") var target := ""
@export var arrive_at := ""


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2                        # Lofi's body
	monitorable = false
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player") or target == "" or not ResourceLoader.exists(target):
		return
	LevelExit.arrival = arrive_at
	get_tree().change_scene_to_file.call_deferred(target)
