extends "res://tools/demo_pace.gd"
## Lofi's flash step beside the hunter's, to compare them (23 Dec). Run like DemoPace.

var him: SparPartner


func _ready() -> void:
	super._ready()
	lofi.global_position += Vector2(260, -40)
	SparPartner.live = true
	(room.find_child("Trainer", true, false) as Villager).visible = true
	him = SparPartner.begin(room.find_child("Trainer", true, false) as Villager)
	him.global_position = lofi.global_position + Vector2(170, -70)
	_steps = [[[], 1.5, ""]]
	for i in 4:
		_steps += [[["move_right" if i % 2 else "move_left"], 0.06, "flash_step"], [[], 0.9, ""]]


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	him._cool = 99.0
	him.velocity = Vector2.ZERO if him.state == SparPartner.S.STALK else him.velocity
	if _step_t < delta * 1.5 and _step > 0 and _step < _steps.size() and _steps[_step][2] == "flash_step":
		him._begin_hop(Vector2(-215, 0))
	elif him.state == SparPartner.S.STALK:
		him._hop_cool = 99.0
