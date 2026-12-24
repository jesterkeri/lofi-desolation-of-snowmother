extends Node
## Clip of the animals of the open land (scripts/world/wildlife.gd), where they live. A small bot plays Lofi.
## Run: godot --path <project> --position 7000,4000 --write-movie build/clips/wild.avi --fixed-fps 60 --quit-after 1500 res://tools/DemoWild.tscn -- elk
##   elk: he walks past them, then strikes one and fights it. fox: he goes after the one at the lake. pond... at the pond outside the village. hunter: the hunter in the village street tells him about them. raven: one flies over, one comes down beside him.
##   seed=3: another luck. rests=3: seconds until he does anything.
const WILD := preload("res://scripts/world/wildlife.gd")
const ELK := preload("res://scripts/enemies/elk.gd")
const MOVES := ["move_left", "move_right", "move_up", "move_down"]
var lofi: Lofi
var wild: Node2D
var what := "elk"
var rests := 3.0
var _t := 0.0
var _beat := 0.0


func _ready() -> void:
	var luck := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seed="):
			luck = int(a.substr(5))
		elif a.begins_with("rests="):
			rests = float(a.substr(6))
		else:
			what = a
	seed(luck)
	Progress.file = "user://demo_wild_%s_%d.json" % [what, luck]
	Progress.reset()
	Growth.level = 8                           # (as strong as the place asks for)
	FirstSteps.live = false
	WILD.foxes_in = true
	DayNight.hour = 12.0
	DayNight.held = true
	var village: Node2D = load("res://scenes/levels/VillageSquare.tscn").instantiate()
	add_child(village)
	await get_tree().process_frame
	lofi = village.find_child("Lofi", true, false) as Lofi
	lofi.mouse_enabled = false
	preload("res://tools/no_pad.gd").off()
	await get_tree().process_frame
	var story := get_tree().get_first_node_in_group("story") as Story
	for e in story.encounters:
		e.set_physics_process(false)
	lofi.global_position = {"elk": Vector2(15400, -3900), "fox": Vector2(13040, 330), "pond": Vector2(5080, 1560), "hunter": Vector2(3320, 1840), "raven": Vector2(14700, -1050)}[what]
	for c in village.find_children("*", "Camera2D", true, false):
		(c as Camera2D).reset_smoothing()
	wild = story.get_node_or_null("Wildlife")
	if wild == null:
		wild = WILD.put_into(story)
	wild.again()                               # (he has only just been put here)
	wild._next = 2.0 if what == "raven" else 9999.0


func _physics_process(delta: float) -> void:
	if wild == null:
		return
	_t += delta
	_beat -= delta
	lofi.hp = maxi(lofi.hp, 30)
	for a in ["flash_step", "attack", "interact"]:
		if Input.is_action_pressed(a):
			Input.action_release(a)
	if what == "raven" and _t > 6.0 and _t - delta <= 6.0:
		wild.send_raven(Ways.free_near(lofi.global_position + Vector2(560, 90)))
	if _t < rests:
		return
	if what == "elk":
		_with_elks()
	elif what in ["fox", "pond"]:
		_with_foxes()
	elif what == "hunter":
		_with_hunter()
	elif _t > 17.0:                            # up to the raven that sits there
		for r: Variant in wild.ravens:
			if is_instance_valid(r) and r.state == 2:
				_steer((r.global_position - lofi.global_position).normalized() * 0.6)
				return
		_steer(Vector2.ZERO)


func _with_elks() -> void:
	var here: Array = (wild.herds[0]["here"] as Dictionary).values().filter(func(e: Variant) -> bool: return is_instance_valid(e))
	var mad: Array = here.filter(func(e: Node2D) -> bool: return e.angry())
	var e: Node2D = mad[0] if mad else null
	if e == null:
		if here.size() < 3:
			_steer(Vector2.ZERO)
			return
		e = here[0]
		var to: Vector2 = e.near_point(lofi.global_position) - lofi.global_position
		_steer(to.normalized() if YetiMob._floor(to).length() > 120.0 else Vector2.ZERO)
		if YetiMob._floor(to).length() < 130.0 and _beat <= 0.0:
			lofi._set_aim(to.normalized(), true)
			Input.action_press("attack")
			_beat = 0.3
		return
	var to: Vector2 = YetiMob._floor(lofi.global_position - e.global_position)
	if e.state in [ELK.S.CHARGE, ELK.S.GORE] and to.length() < 800.0 and to.dot(e._dir) > 0.0:
		var side: Vector2 = e._dir.orthogonal() * (-1.0 if e._dir.cross(to) >= 0.0 else 1.0)
		_steer(YetiMob._screen(side).normalized())
		if e.state == ELK.S.GORE and e._clip > 0.1 and lofi._can_flash_step():
			Input.action_press("flash_step")
	elif e.state in [ELK.S.OPEN, ELK.S.FLINCH]:
		var at: Vector2 = e.near_point(lofi.global_position) - lofi.global_position
		_steer(at.normalized() * (1.0 if YetiMob._floor(at).length() > 100.0 else 0.3))
		if YetiMob._floor(at).length() < 180.0 and _beat <= 0.0:
			Input.action_press("attack")
			_beat = 0.25
	else:
		_steer(Vector2.ZERO)


func _with_foxes() -> void:
	var here: Array = wild.dens.map(func(f: Dictionary) -> Variant: return f["fox"]).filter(func(f: Variant) -> bool: return is_instance_valid(f))
	if here.is_empty():                        # caught, and nobody else is about
		_steer(Vector2.ZERO)
		Input.action_release("sprint")
		return
	if _rest > _t:                              # he has just caught one
		_steer(Vector2.ZERO)
		Input.action_release("sprint")
		return
	if _prey == null or not is_instance_valid(_prey) or _prey.hp <= 0:
		if _prey != null:
			_prey = null
			_rest = _t + 2.6
			return
		here.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.distance_to(lofi.global_position) < b.global_position.distance_to(lofi.global_position))
		_prey = here[0]
	var to: Vector2 = _prey.global_position - lofi.global_position
	Input.action_press("sprint")
	_steer(to.normalized())
	if YetiMob._floor(to).length() < 190.0 and _beat <= 0.0:
		Input.action_press("attack")
		_beat = 0.25


var _prey: Node2D
var _rest := 0.0


func _with_hunter() -> void:
	var who := lofi.get_parent().find_child("Hunter", true, false) as Node2D
	if DialogueBox.active:
		_steer(Vector2.ZERO)
		if _beat <= 0.0:
			Input.action_press("interact")
			_beat = 3.6
		return
	var to := who.global_position - lofi.global_position
	_steer(to.normalized() if to.length() > 140.0 and not _told else Vector2.ZERO)
	if to.length() < 150.0 and not _told and _beat <= 0.0:
		_told = true
		Input.action_press("interact")
		_beat = 4.0


var _told := false


func _steer(v: Vector2) -> void:
	var parts := [maxf(-v.x, 0.0), maxf(v.x, 0.0), maxf(-v.y, 0.0), maxf(v.y, 0.0)]
	for j in 4:
		if parts[j] > 0.05:
			Input.action_press(MOVES[j], parts[j])
		elif Input.is_action_pressed(MOVES[j]):
			Input.action_release(MOVES[j])
