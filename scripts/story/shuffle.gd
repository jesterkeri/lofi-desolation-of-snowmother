class_name Shuffle
extends RefCounted
## Who stands where, dealt anew every time everybody comes back: after a rest, a journey, a new level, when he wakes at his fire, and in a new game. A
## place never has the same ones twice in a row, and they stand somewhere else round it. How many and how strong they are goes by its level. What was
## dealt is kept in the save (Story._world_now), so a game that goes on finds the same ones.
##   "mix" of a place in data/story/level1.json:
##     "any" a hand from HANDS (and BANDS): one or two
##     "many" a hand from CROWDS: three, and only where the land says so
##     "camp" Ullr's followers, as many as there are spots, every kind among them, each time in another order
##     "woods" the wolves that are written there, with other coats and a few steps further on

static var live := true                        ## tests that are about something else switch it off

## Two levels of the place are one step here (up to 4 the first row, 5 and 6 the second), and one step more for every four levels that Lofi has gained (Growth.more).
## Never more than two together: he is not strong enough for a crowd. The later places are harder by who
## stands there and by their level. Crowds only wait where one can see that they would: at the followers' tents, and under the last spire.
const HANDS := {
	2: [["wolf"], ["yeti"], ["dagger"]],
	3: [["wolf"], ["yeti"], ["shield"], ["dagger"], ["wolf", "wolf"]],
	4: [["yeti"], ["shield"], ["dagger"], ["wolf", "wolf"], ["yeti", "wolf"], ["dagger", "wolf"]],
	5: [["shield"], ["shield", "wolf"], ["yeti", "yeti"], ["dagger", "wolf"], ["yeti", "dagger"], ["wolf", "wolf"]],
	6: [["shield", "yeti"], ["shield", "dagger"], ["yeti", "yeti"], ["dagger", "dagger"], ["yeti", "dagger"], ["shield", "wolf"]],
}
const CROWDS := [["shield", "yeti", "dagger"], ["yeti", "yeti", "dagger"], ["shield", "wolf", "wolf"], ["yeti", "wolf", "wolf"], ["dagger", "dagger", "yeti"]]
## The human hunters: a band of their own, never with Ullr's yetis or the wolves, and only in a land that has them ("humans" in its data). The story
## meets them from Level 2 on; in Level 1 they only fight the mammoth. The hunt and survival have them too.
const BANDS := {
	2: [["clubber"], ["spearman"]],
	3: [["clubber", "spearman"]],
	4: [["clubber", "spearman"], ["spearman", "spearman"]],
	5: [["clubber", "spearman"], ["clubber", "clubber"]],
	6: [["clubber", "spearman"], ["clubber", "clubber"]],
}
const FOLLOWERS := ["yeti", "shield", "dagger"]
const ROAM := 300.0                            ## px round the middle of the place where they may stand ...
const ROAM_WOODS := 150.0
const FIRE := 1300.0                           ## ... but never this close to a save fire,
const STONE := 900.0                           ## to a rune stone,
const OTHERS := 1000.0  ## or to the middle of another place
const APART := Vector2(105.0, 250.0)           ## px between two who stand together


## all = false: only where nobody has been beaten since his last rest (he fell, and the beaten ones stay beaten).
static func deal(story: Story, all := true) -> void:
	if not live:
		return
	var left := {}                             # level -> the hands that are still to be given out: so every kind turns up somewhere
	var places := story.encounters.duplicate()
	places.shuffle()
	for e: Encounter in places:
		if e.mix == "" or not all and not e.beaten.is_empty():
			continue
		var out := []
		if e.mix == "woods":
			for w: Dictionary in e.first:
				var at := _spots(story, e, w["at"], ROAM_WOODS, 1)
				out.append({"kind": w["kind"], "at": at[0] if at else w["at"], "coat": randi_range(-1, 1)})
			e.take(out)
			continue
		var kinds := _camp(e.first.size()) if e.mix == "camp" else _hand(e, left)
		var spots := e.first.map(func(w: Dictionary) -> Vector2: return w["at"])
		if e.mix == "camp":
			spots.shuffle()
		else:
			var free := _spots(story, e, e.global_position, ROAM, kinds.size())
			while spots.size() < kinds.size():         # (no room found: close together, where the place is)
				var by := Ways.free_near(e.global_position + Vector2(120, 0).rotated(2.1 * spots.size() + 0.8) * Vector2(1.0, 0.5))
				spots.append(by if by.is_finite() else e.global_position)
			spots = free if free else spots
		for i in kinds.size():
			out.append({"kind": kinds[i], "at": spots[i], "coat": randi_range(-1, 1) if kinds[i] == "wolf" else -1})
		e.take(out)


static func hand_level(e: Encounter) -> int:
	return clampi(ceili(e.place_level / 2.0) + Growth.more(), 2, 6)


static func _hand(e: Encounter, left: Dictionary) -> Array:
	var lv := hand_level(e) if e.mix != "many" else 0
	var was := _sorted(e.who.map(func(w: Dictionary) -> String: return w["kind"])) if e.dealt else []
	for tries in 2:
		var bag: Array = left.get(lv, [])
		for i in bag.size():
			if _sorted(bag[i]) != was:
				return bag.pop_at(i)
		left[lv] = bag + _mixed(CROWDS if lv == 0 else HANDS[lv] + (BANDS[lv] if e.humans else []))
	return left[lv].pop_back()


static func _camp(many: int) -> Array:
	var out := FOLLOWERS.duplicate()
	while out.size() < many:
		out.append(FOLLOWERS.pick_random() if out.size() < 4 else FOLLOWERS.filter(func(k: String) -> bool: return out.count(k) < 2).pick_random())
	return _mixed(out)


static func _mixed(a: Array) -> Array:
	var b := a.duplicate(true)
	b.shuffle()
	return b


static func _sorted(a: Array) -> Array:
	var b := a.duplicate()
	b.sort()
	return b


## So many spots on open ground round this one, close to each other. Empty = there is no room.
static func _spots(story: Story, e: Encounter, round_: Vector2, far: float, many: int) -> Array:
	var free := Ways.open_round(round_, far).filter(func(p: Vector2) -> bool: return allowed(story, e, p))
	free.shuffle()
	for first: Vector2 in free.slice(0, 12):
		var out := [first]
		for p: Vector2 in free:
			if out.size() >= many:
				break
			if out.all(func(o: Vector2) -> bool: return o.distance_to(p) >= APART.x) and first.distance_to(p) <= APART.y:
				out.append(p)
		if out.size() >= many:
			return out.map(func(p: Vector2) -> Vector2:           # (not in rows: the net's spots are 80 px apart)
				var q := p + Vector2(randf_range(-22, 22), randf_range(-16, 16))
				return q if story.on_floor(q) and allowed(story, e, q) else p)
	return []


## May somebody wait there? Not near a fire or a stone, not on the ice, not among the ones of another place. (In the woods the fires and the
## places are closer to each other: there they only move a few steps.)
static func allowed(story: Story, e: Encounter, p: Vector2) -> bool:
	for ice in story.get_tree().get_nodes_in_group("ice"):
		if ice is IcePatch and (ice as IcePatch).box.grow(90.0).has_point(p):
			var edge: PackedVector2Array = (ice as IcePatch).ice
			if edge.size() > 2 and (Geometry2D.is_point_in_polygon(p, edge) or (ice as IcePatch)._edge(p).distance_to(p) < 80.0):
				return false
	if e.mix == "woods":
		return true
	return story.fires.values().all(func(f: Node2D) -> bool: return f.global_position.distance_to(p) >= FIRE) \
		and story.stones.values().all(func(s: Node2D) -> bool: return s.global_position.distance_to(p) >= STONE) \
		and story.encounters.all(func(o: Encounter) -> bool: return o == e or o.global_position.distance_to(p) >= OTHERS)
