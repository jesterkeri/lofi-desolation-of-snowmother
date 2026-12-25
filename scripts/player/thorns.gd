extends Node
## Whoever is too big for Lofi's vines to hold bleeds instead. Some of the vines tear off and stay tied round its legs: it walks and charges on with them,
## and the thorns bite once a second, and what they take together depends on his level (Vines.bleeds). A second burst starts the time again, it doesn't
## add up. Such an animal has prick(damage, at); it says false while nothing can hurt it. (No class_name: Vines preloads it.)

const SHOW := preload("res://scripts/fx/vine_legs.gd")

var beast: Node2D
var bites := 0
var _t := 0.0
var _owed := 0.0
var _show: Node2D


## They have caught this one.
static func into(who: Node2D) -> Node:
	var here := who.get_node_or_null("Thorns")
	if here and not here.is_queued_for_deletion():
		here.again()
		return here
	var th = new()
	th.name = "Thorns"
	th.beast = who
	who.add_child(th)
	th._show = SHOW.tie(who, Vines.BLEED_FOR)
	return th


func again() -> void:
	_t = maxf(_t - Vines.BLEED_EVERY * bites, 0.0)
	bites = 0
	if is_instance_valid(_show):
		_show.again(Vines.BLEED_FOR - _t)


func _physics_process(delta: float) -> void:
	_t += delta
	if int(beast.get("hp")) <= 0:
		_let_go()
		return
	if _t < Vines.BLEED_EVERY * (bites + 1) - 0.0001:
		return
	bites += 1
	_owed += float(beast.get("max_hp")) * Vines.bleeds(Growth.level) * Vines.BLEED_EVERY / Vines.BLEED_FOR      # (whole points as they come together)
	var now := int(_owed + 0.0001)
	_owed -= now
	if beast.call("prick", now, _show.spot() if is_instance_valid(_show) else beast.global_position):
		HitNumber.pop(beast.get_parent(), beast.global_position + Vector2(0, -60), now * Growth.shown(beast))
		if is_instance_valid(_show):
			_show.bite()
	if _t >= Vines.BLEED_FOR - 0.0001 or int(beast.get("hp")) <= 0:
		_let_go()


func _let_go() -> void:
	if is_instance_valid(_show):
		_show.let_go()
	queue_free()
