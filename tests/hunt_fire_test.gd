extends "res://tests/run_tests.gd"
## The hunt's fires burn only once, so a press doesn't waste one on a Lofi who has everything already (a review from outside, 31 Dec). In the story he lights them as he likes.
##   godot --headless --fixed-fps 60 --path. --script res://tests/hunt_fire_test.gd

const KEEP := "You are unhurt and your flasks are full. Keep this fire for later"


func _run() -> void:
	FirstSteps.live = false
	Shuffle.live = false
	FirstSteps.file = "user://test_first_steps_%d.json" % OS.get_process_id()
	seed(1)
	await _test_hunt_fire()
	await _test_story_fire()
	await _test_dead_mammoth()
	print("\n%d passed, %d failed" % [_passes, _failures])
	quit(1 if _failures > 0 else 0)


func _press() -> void:
	Input.action_press("interact")
	await process_frame
	Input.action_release("interact")
	await process_frame


func _start_hunt() -> Hunt:
	_release_all()
	Growth.reset()
	Progress.file = "user://test_progress_%d.json" % OS.get_process_id()
	Progress.forget()
	if _world:
		_world.queue_free()
		await process_frame
		await process_frame
	_world = Node2D.new()
	root.add_child(_world)
	var hunt := Hunt.new()
	_world.add_child(hunt)
	await _frames(10)
	hunt.lofi.mouse_enabled = false
	hunt.lofi.invincible = true
	hunt._gap = 99999.0                              # nobody comes in between
	return hunt


## Walks him to the fire, with so much health and so many flasks, and presses.
func _press_at(hunt: Hunt, id: String, hp: int, flasks: int, venom := false) -> SaveFire:
	var fire: SaveFire = hunt.story.fires[id]
	var lofi := hunt.lofi
	lofi.global_position = fire.global_position + Vector2(0, 90)
	await _idle(3)
	_check(fire.spot != null and fire.spot.near, "he stands at the fire (%s)" % id)
	hunt.room.hud._feed.clear()
	lofi.cure()
	if venom:
		lofi.poison(1)
	lofi.hp = hp
	lofi.flasks = flasks
	await _press()
	return fire


func _said(hunt: Hunt) -> Array:
	return hunt.room.hud._feed.map(func(f: Dictionary) -> String: return str(f["text"]))


func _test_hunt_fire() -> void:
	print("A fire in the hunt")
	var hunt := await _start_hunt()
	var lofi := hunt.lofi
	var full := lofi.max_hp
	_check(Lofi.flasks_full == 2 and hunt.cold().size() == 3, "two flasks, three cold fires")
	var fire := await _press_at(hunt, "snowfield", full, 2)
	_check(not fire.lit and not fire.spent and fire.spot != null and hunt.cold().size() == 3, "unhurt with full flasks: the fire stays cold and is not spent")
	_check(_said(hunt) == [KEEP], "and he is told why (%s)" % [_said(hunt)])
	await _press_at(hunt, "snowfield", full, 1)
	_check(fire.lit and fire.spent and lofi.flasks == 2 and hunt.cold().size() == 2, "unhurt with one flask empty: the same fire burns, and the flask is full again")
	_check(not _said(hunt).has(KEEP), "without that line")
	fire = await _press_at(hunt, "camp", 10, 2)
	_check(fire.lit and fire.spent and lofi.hp >= 10 + ceili(full * Hunt.FIRE_HEALS) and hunt.cold().size() == 1, "hurt with full flasks: it burns and heals him (%d)" % lofi.hp)
	fire = await _press_at(hunt, "valley", full, 2, true)
	_check(fire.lit and fire.spent and hunt.cold().is_empty(), "poisoned: he may light it")


func _test_story_fire() -> void:
	print("A fire in the story")
	var lofi := await _on_road(Vector2(6215, 1590))
	var story := _story()
	for e in story.encounters:
		e.beaten = {0: true, 1: true, 2: true, 3: true}
		e._leave()
	await _idle(3)
	var fire: SaveFire = story.fires["snowfield"]
	lofi.fill_flasks()
	_check(lofi.hp == lofi.max_hp and lofi.flasks == Lofi.flasks_full and fire.spot.near and not fire.lit, "he is unhurt, his flasks are full, the fire is cold")
	await _press()
	_check(fire.lit and not fire.spent and Progress.lit.has("snowfield"), "he lights it all the same")


func _test_dead_mammoth() -> void:
	print("A mammoth that is dead is forgotten")
	Mammoth.live = true
	Hunt.blind = true
	var hunt := await _start_hunt()
	hunt.t = 14.0 * Hunt.WAVE + 0.1
	hunt.lofi.global_position = Vector2(14000, -2010)
	hunt._giant_t = 99999.0
	hunt._bring_a_giant(Ways.room_near(Vector2(15400, 640)), 0)
	await _frames(40)
	var m: Mammoth = hunt.the_giants()[0]
	var id := m.get_instance_id()
	_check(hunt._behind.has(id), "while it lives the hunt keeps an eye on how far away it is")
	m.hp = 1
	m.take_hit(99, hunt.lofi.global_position, Vector2.RIGHT)
	await _frames(40)
	_check(hunt.kills == 1 and hunt.the_giants().is_empty() and not hunt._behind.has(id), "dead, nothing of it is left there")
