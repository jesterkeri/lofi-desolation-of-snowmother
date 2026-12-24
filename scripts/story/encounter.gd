class_name Encounter
extends Node2D
## Some enemies and the place they keep. They stand there until Lofi comes near (or hits one), then hunt him together, over a long way. They let him go
## when they have lost him, when it gets too far from home, and where nobody follows him: into the village, into the mammoth's clearing. Then they are
## back at their place when he returns. Beaten ones lie where they fell until he rests at a fire, also when he falls in between. Built by Story from
## data/story/*.json.

const APPEAR := 1900.0                         ## px from Lofi when they are put there, well out of his sight
const GONE := 2300.0                           ## ... and taken away again
const LOST := 1200.0                           ## px between him and the nearest of them, a good bit outside his picture ...
const SHAKEN := 3.0                            ## ... for so many seconds: he has shaken them off
const CLOSE := 400.0                           ## px: one of them has caught up with him
const TIRED := 15.0                            ## seconds without that: they give up (sprinting he gets away anywhere, running he doesn't)
const VILLAGE := Rect2(0, -960, 4960, 3776)    ## nobody follows him in there
const DEFENDS := 5.0                           ## seconds they go for him again when he hits one of them after they had let him go
const MOST := 2                                ## enemies after him at once, when they come from several places; one more with every four levels he has gained

const PACKS := {"wolf": "wolves", "yeti": "yeti", "shield": "yeti_shield", "dagger": "yeti_dagger", "clubber": "hunters", "spearman": "hunters"}      ## whose drawings are in which file (LateArt)
const HUMANS := ["clubber", "spearman"]
const HAIL := 640.0                            ## px from one of them: those who have something to say stop him here (a little further than `wake`)
const FETCH := 5200.0                          ## px: so far away the drawings only a few places need begin to come

signal all_beaten                              ## the last of them has fallen
signal fell(kind: String)                      ## one of them has

var who: Array = []                            ## {"kind": "wolf" | "yeti" (the club) | "shield" | "dagger", "at": Vector2, "coat": -1..1}
var first: Array = []                          ## ... as it is written in the level's data
var mix := ""                                  ## others every time: see Shuffle; "" = always these
var dealt := false
var humans := false                            ## do human hunters walk this land? ("humans" in the level's data)
var wake := 560.0                              ## screen px from one of them: he is noticed
var says := ""                                 ## what they say to him before they go for him, the first time he comes (data/dialogue/*.json)
var leash := 0.0                               ## px from their place that they follow him at least; how far they do: follows()
var place_level := 1
var pack := "wolves"                           ## wolves only, or yetis too

var awake := false
var living: Array[Node2D] = []
var beaten := {}                               ## index in `who` -> true
var fallen := {}                               ## index in `who` -> the body (23 Dec:)
var _world: Node2D
var _lofi: Lofi
var _here := false
var _calm_t := 0.0
var _way_t := 0.0
var _far := 0.0                                ## px between him and their place just now
var _health := 0                               ## of all of them together
var _sore := 0.0
var _behind := false                           ## others hunt him now
var _lost_t := 0.0
var _cold_t := 0.0
var _asked := false
var _held := false

static var talking := false                    ## somebody speaks to him: nobody anywhere bites him meanwhile


func setup(world: Node2D, lofi: Lofi) -> void:
	_world = world
	_lofi = lofi


## How far from home they follow him, more the later on the trail: the first ones 3,000 px (some six seconds at a run), from level 3 on
## 6,000: from everywhere in the open land he can lead them over the frozen lake.
func follows() -> float:
	return maxf(leash, clampf(1500.0 + 1500.0 * place_level, 3000.0, 6000.0))


func cleared() -> bool:
	return beaten.size() >= members().size()


## From now on these stand here (Shuffle, or a saved game).
func take(new: Array) -> void:
	who = new
	dealt = true
	pack = "wolves" if who.all(func(w: Dictionary) -> bool: return w["kind"] == "wolf") else "yeti"
	_asked = false


## The same for the save, and back again. Whatever makes no sense any more is left out. False: they don't belong to this land (human hunters, from
## a game saved while they still walked here), and nobody is taken over.
func hand() -> Array:
	return who.map(func(w: Dictionary) -> Array: return [w["kind"], roundf(w["at"].x), roundf(w["at"].y), int(w.get("coat", -1))])


func take_hand(kept: Variant) -> bool:
	var new := []
	for w: Variant in kept if kept is Array else []:
		if w is Array and (w as Array).size() == 4 and PACKS.has(str(w[0])):
			new.append({"kind": str(w[0]), "at": Vector2(w[1], w[2]), "coat": clampi(int(w[3]), -1, 1)})
	if not humans and new.any(func(w: Dictionary) -> bool: return w["kind"] in HUMANS):
		return false
	if not new.is_empty():
		take(new)
	return true


## Who stands here now. In the woods a second wolf joins the first when he has gained some levels; where they are shuffled the hand itself gets stronger.
func members() -> Array:
	if mix in ["any", "many", "camp"]:
		return who
	var out := who.duplicate()
	var kinds := who.filter(func(w: Dictionary) -> bool: return w["kind"] == "wolf")
	if not kinds.is_empty():
		for i in mini(Growth.more(), 1):
			var w: Dictionary = (kinds[i % kinds.size()] as Dictionary).duplicate()
			w["at"] = (w["at"] as Vector2) + Vector2(110, 0).rotated(2.1 * i + 0.8) * Vector2(1.0, 0.5)
			w["coat"] = (i % 3) - 1
			out.append(w)
	return out


## The files their drawings come in.
func packs() -> Array:
	var out := []
	for w: Dictionary in members():
		if not out.has(PACKS[w["kind"]]):
			out.append(PACKS[w["kind"]])
	return out


static func drawn_as(kind: String) -> String:
	return YetiMob.KINDS[kind][0] if YetiMob.KINDS.has(kind) else "dire_wolf"


## In the browser: he is on his way here, so whoever isn't in yet is sent for, and unpacked page by page.
func _fetch() -> void:
	_asked = true
	for w: Dictionary in members():
		var kind: String = w["kind"]
		LateArt.want(PACKS[kind])
		if OS.has_feature("web"):
			LateArt.when(PACKS[kind], func() -> void: BeastView.warm_slowly(drawn_as(kind), get_tree()))


func _at_hand() -> bool:
	return packs().all(func(p: String) -> bool: return LateArt.has(p)) and members().all(func(m: Dictionary) -> bool: return BeastView.at_hand(drawn_as(m["kind"])))


## He is nearly there, and the drawings of one of them are still on their way (a slow line): somebody who is here already takes his place.
func _make_do() -> void:
	var here := PACKS.keys().filter(func(k: String) -> bool: return (mix != "camp" or k != "wolf") and (mix != "camp" and humans or not k in HUMANS) and LateArt.has(PACKS[k]) and BeastView.at_hand(drawn_as(k)))
	if here.is_empty() or not beaten.is_empty():
		return
	for w: Dictionary in who:
		if not here.has(w["kind"]):
			w["kind"] = here.pick_random()
			w["coat"] = -1
	take(who)


## What it still takes to beat one: his shield counts too.
func _life(e: Node2D) -> int:
	return int(e.get("hp")) + (int(e.get("shield")) if e is YetiMob and (e as YetiMob).guards() else 0)


## Everyone is back, rested, at their place.
func reset() -> void:
	beaten.clear()
	for body: Node2D in fallen.values():
		if is_instance_valid(body):
			body.queue_free()
	fallen.clear()
	_leave()


## The ones still alive go home and are whole again when he comes back; the beaten ones stay where they are (he fell, or went back to a fire).
func calm() -> void:
	_leave()


## Where the beaten ones lie, for the save: {index: [x, y, which way]}.
func bodies() -> Dictionary:
	var out := {}
	for i: int in fallen:
		var b: Node2D = fallen[i]
		if is_instance_valid(b):
			out[str(i)] = [roundf(b.global_position.x), roundf(b.global_position.y), snappedf((b.get("_face") as Vector2).angle(), 0.01)]
	return out


## Lays them there again when that game goes on.
func lay(where: Dictionary) -> void:
	for p in packs():
		if not LateArt.has(p):
			_fetch()
			LateArt.when(p, func() -> void: lay(where))
			return
	var all := members()
	for k: String in where:
		var i := int(k)
		var at: Array = where[k]
		if i >= all.size() or fallen.has(i) or not beaten.has(i) or at.size() < 3:
			continue
		var e: Node2D = YetiMob.make(all[i]["kind"]) if YetiMob.KINDS.has(all[i]["kind"]) else DireWolf.new()
		e.set("coat", int((all[i] as Dictionary).get("coat", -1)))
		e.position = Vector2(at[0], at[1])
		_world.add_child(e)
		e.call("lie_dead", Vector2.from_angle(float(at[2])))
		fallen[i] = e


func _exit_tree() -> void:
	talking = false


func _leave() -> void:
	for e in living:
		if is_instance_valid(e):
			e.queue_free()
	living.clear()
	awake = false
	_here = false


func _physics_process(delta: float) -> void:
	if _lofi == null or not is_instance_valid(_lofi):
		return
	var far := _lofi.global_position.distance_to(global_position)
	_far = far
	var story := get_parent() as Story
	var boss := story.boss if story else null
	var alone := boss != null and (boss.fighting or boss.scene != null)      # the mammoth has him: only the two of them
	if talking:                                           # whoever was after him stands and listens
		if awake and not _held:
			_held = true
			_hunt(null)
		return
	if _held:
		_held = false
		if awake:
			_hunt(_lofi)
	if not _here:
		if not _asked and far < FETCH:
			_fetch()
		if far < APPEAR and not alone and not cleared():
			if mix != "" and not _at_hand():
				_make_do()
			if _at_hand():
				_appear()
		return
	living = living.filter(func(e: Variant) -> bool: return is_instance_valid(e) and int(e.get("hp")) > 0)      # (Variant: one that is gone already may be in it)
	if awake and living.is_empty():                       # (the last one may have fallen a long way from here)
		awake = false
		all_beaten.emit()
		return
	if alone and boss.scene != null and boss.scene.t > 2.0:                  # whoever came along is gone while the picture is on the mammoth
		_leave()
		return
	if not awake:
		if far > GONE:
			_leave()                                      # nobody sees them go home
		elif not living.is_empty() and _lofi.state != Lofi.State.DEAD and not alone:
			if says != "" and not Progress.met.has(_words()):
				if _struck():
					rouse()                               # he has struck first: nobody talks any more
				elif _closest() < HAIL and not DialogueBox.active and not (story and story.busy):
					_speak()
			elif _noticed():
				rouse()
		return
	var near := INF
	var health := 0
	for e in living:
		near = minf(near, e.global_position.distance_to(_lofi.global_position))
		health += _life(e)
	_sore = DEFENDS if health < _health else maxf(_sore - delta, 0.0)
	_health = health
	_cold_t = _cold_t + delta if near > CLOSE else 0.0
	if near > LOST or _cold_t > TIRED:
		_lost_t = SHAKEN if _cold_t > TIRED else _lost_t + delta
	elif _lost_t < SHAKEN or near < wake:                 # (once shaken off, they only go for him again when he comes near)
		_lost_t = 0.0
	_way_t -= delta
	var look := _way_t <= 0.0
	if look:
		_way_t = 0.25
		_behind = story != null and _too_many(story)
	if alone or _sore <= 0.0 and (_lost_t >= SHAKEN or far > follows() or _behind or _nobody_follows(boss)):
		_calm_t += delta                                  # they let him go: stand, watch, and be home when he is out of sight
		_hunt(null)
		if _calm_t > 2.0 and near > 1250.0:
			_leave()
		return
	if _calm_t > 0.0:
		_calm_t = 0.0
		_hunt(_lofi)
	if look:                                              # round the rocks, not against them
		Ways.show(living, _lofi)


## Are more after him than he can fight? Then the ones who have come the longest way stay behind, and only come again when there is room.
## (Without this, somebody who runs from place to place and never strikes would have sixteen behind him.)
func _too_many(story: Story) -> bool:
	var all := 0
	var longest := true
	for e in story.encounters:
		if e != self and e.awake and e._calm_t == 0.0 and not e.living.is_empty():
			all += e.living.size()
			longest = longest and e._far <= _far
	return all > 0 and all + living.size() > MOST + Growth.more() and (longest or _calm_t > 0.0)


## Is he where they don't go? In the village, and near the mammoth: whoever comes along from elsewhere stays behind before its scene begins.
func _nobody_follows(boss: BossFight) -> bool:
	if VILLAGE.has_point(_lofi.global_position):
		return true
	if boss == null or boss.beaten():
		return false
	var its := boss.wake + 900.0
	return _lofi.global_position.distance_to(boss.global_position) < its and global_position.distance_to(boss.global_position) > its


func _noticed() -> bool:
	return _closest() < wake or _struck()


func _closest() -> float:
	var least := INF
	for e in living:
		least = minf(least, e.global_position.distance_to(_lofi.global_position))
	return least


## Has he hit one of them?
func _struck() -> bool:
	return living.any(func(e: Node2D) -> bool: return _life(e) < int(e.get_meta("whole", 0)))


## Under this name the save remembers that they have said it.
func _words() -> String:
	return "talk " + says.get_file().get_basename()


## They stop him and say what they think of him; everything else stands still. Then they go for him.
func _speak() -> void:
	talking = true
	var story := get_parent() as Story
	var middle := Vector2.ZERO
	for e in living:
		middle += e.global_position / living.size()
		e.set("_face", (_lofi.global_position - e.global_position).normalized())
	_lofi.velocity = Vector2.ZERO
	_lofi.face_toward(middle - _lofi.global_position)
	if story:                                             # both sides in the picture, above the words
		story.room.guest = _lofi.global_position.lerp(middle, 0.5) + Vector2(0, 70)
	Sound.at("yeti_breath", living[0], 1.2, 0.8)
	var box := DialogueBox.open(get_tree(), DialogueBox.load_lines(says))
	box.finished.connect(_said.bind(story))
	box.tree_exited.connect(func() -> void: talking = false)      # (however it ends)


func _said(story: Story) -> void:
	talking = false
	Progress.met[_words()] = true
	Progress.save()
	if story and is_instance_valid(story):
		story.room.guest = Vector2.INF
	if not living.is_empty() and _here:
		rouse()


func rouse() -> void:
	awake = true
	if not living.is_empty():
		var calls := "wolf_howl" if who.any(func(w: Dictionary) -> bool: return w["kind"] == "wolf") else ("talk_deep" if who.all(func(w: Dictionary) -> bool: return w["kind"] in HUMANS) else "yeti_roar")
		Sound.at(calls, living[0], 1.0, 1.25 if calls == "talk_deep" else 1.0, 0.04)
	_calm_t = 0.0
	_way_t = 0.0
	_sore = 0.0
	_health = 0
	_lost_t = 0.0
	_cold_t = 0.0
	_behind = false
	_hunt(_lofi)


func _hunt(whom: Node2D) -> void:
	for e in living:
		e.set("target", whom)


## One of these, as strong as this level makes them (Growth). Also for the hunt.
static func enemy(kind: String, foe: int) -> Node2D:
	if YetiMob.KINDS.has(kind):
		var y := YetiMob.make(kind)
		y.strengthen(foe)
		return y
	var d := DireWolf.new()
	d.bite_damage = Growth.foe_blow(d.bite_damage, foe)
	d.max_hp = Growth.foe_health(d.max_hp, foe)
	d.nerve = Growth.nerve(foe)
	return d


func _appear() -> void:
	_here = true
	awake = false
	_calm_t = 0.0
	var all := members()
	var foe := Growth.foe_level(place_level)
	for i in all.size():
		if beaten.has(i):
			continue
		var w: Dictionary = all[i]
		var e := enemy(w["kind"], foe)
		var too := Growth.ahead(place_level)              # he is still too weak for this place
		if e is DireWolf:
			(e as DireWolf).grit = 0 if foe < 4 else 3 if foe < 7 else 2      # the stronger ones don't flinch for ever: hammering one button beat everybody
			(e as DireWolf).max_hp = roundi((e as DireWolf).max_hp * too.x)
			(e as DireWolf).bite_damage = roundi((e as DireWolf).bite_damage * too.y)
		else:
			(e as YetiMob).grit = 2 if foe < 7 else 1
			if too != Vector2.ONE:
				(e as YetiMob).toughen(too.x, too.y)
		e.set("coat", int(w.get("coat", -1)))
		e.set("stays", true)
		e.position = w["at"]
		var kind: String = w["kind"]
		e.connect("died", func(who_fell: Node2D, _by_slam: bool) -> void:
			beaten[i] = true
			fallen[i] = who_fell
			Growth.learn(kind)
			fell.emit(kind))
		_world.add_child(e)
		e.set_meta("whole", _life(e))
		e.set("target", null)                             # they only stand there; each looks its own way
		e.set("_face", Vector2.LEFT.rotated(0.9 * sin(i * 2.4)))
		living.append(e)
