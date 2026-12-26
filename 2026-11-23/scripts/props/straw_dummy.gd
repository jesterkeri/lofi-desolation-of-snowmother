class_name StrawDummy
extends Node2D
## Training dummy. It never dies; it flashes, wobbles away from the hit and counts hits.

signal was_hit(total_hits: int)

var hits := 0

@onready var body: Node2D = $Body
@onready var counter: Label = $Counter


func take_hit(_damage: int, _from_position: Vector2, direction: Vector2) -> void:
	hits += 1
	counter.text = "Hits: %d" % hits
	was_hit.emit(hits)
	_flash()
	_wobble(direction)


func _flash() -> void:
	body.modulate = Color(3.0, 3.0, 3.0)
	var tween := create_tween()
	tween.tween_property(body, "modulate", Color.WHITE, 0.15)


func _wobble(direction: Vector2) -> void:
	var side := signf(direction.x) if absf(direction.x) > 0.2 else 1.0
	var push := direction.normalized() * 8.0
	var tween := create_tween()
	tween.tween_property(body, "rotation", 0.3 * side, 0.06)
	tween.parallel().tween_property(body, "position", push, 0.06)
	tween.tween_property(body, "rotation", -0.12 * side, 0.12)
	tween.tween_property(body, "rotation", 0.0, 0.18)
	tween.parallel().tween_property(body, "position", Vector2.ZERO, 0.18)
