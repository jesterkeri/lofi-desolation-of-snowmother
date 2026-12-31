class_name Story
extends Node2D
## What happens in a level: who waits where, the fires, the people to talk to, the names of the places, and what follows when
## Lofi falls. Read from data/story/<level>.json, so the level itself stays a painted map (tools/build_village_b.gd puts this node
## in). Survival's canyon is a level of its own, without any of it.

@export_file("*.json") var data_path := ""

static var hunting := false                    ## a hunt (scripts/modes/hunt.gd): the land without its people, its enemies, the boss and the save
const BLACK := Color(0.02, 0.03, 0.05)
const FLOW := preload("res://scripts/fx/points_flow.gd")
const BURNING := "res://data/levels/road_fires.json"
const KEEP_EVERY := 20.0                       ## seconds between two quiet saves

var room: Room
var lofi: Lofi
var world: Node2D
var fires := {}                                ## id -> SaveFire
var stones := {}                               ## id -> RuneStone
var encounters: Array[Encounter] = []
var boss: BossFight                            ## at the end of the trail; null while it isn't drawn yet
var path: VillagePath                          ## what the village asks of him at the beginning; null in a hunt
var busy := false                              ## the screen is dark: resting, or waking after a fall
var going := false                             ## he plays: Continue or New Game was chosen (so not the village behind the menu, nor a place that is being tried out)
var _keep_t := KEEP_EVERY
var _places: Array = []
var _place := ""
var _start := Vector2.ZERO


func _ready() -> void:
	room = get_parent() as Room
	add_to_group("story")
	world = room.get_node("World")
	y_sort_enabled = false
	_begin.call_deferred()


func _begin() -> void:
	lofi = world.get_node("Lofi") as Lofi
	_start = lofi.global_position
	lofi.drank.connect(func() -> void:
		if lofi.flasks <= 0 and lofi._pour <= 0.0 and room.hud:      # (he has pressed, and there was nothing left)
			room.hud.pickup("Your flasks are empty. Rest at a fire"))
	lofi.turned_down.connect(func(why: String) -> void:
		if room.hud:
			room.hud.pickup(why))
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data_path))
	if hunting:
		for what in ["boss", "trade", "encounters", "people"]:
			d.erase(what)
	_places = d.get("places", [])
	Lofi.flasks_full = int(d.get("flasks", 0))
	lofi.fill_flasks()
	var burning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BURNING)) if FileAccess.file_exists(BURNING) else {}
	for f: Dictionary in d.get("fires", []):
		var fire := SaveFire.new()
		fire.name = "Fire_" + str(f["id"])
		fire.id = f["id"]
		fire.title = f.get("title", "")
		fire.painted = f.get("painted", false)
		fire.lit = f.get("lit", false) or Progress.lit.has(f["id"])
		fire.burning = burning.get(f["id"], {})
		if f.has("like"):                            # a ring of stones that is not in the painting: the same as at another fire
			fire.ring_like(d["fires"].filter(func(o: Dictionary) -> bool: return o["id"] == f["like"])[0], burning[f["like"]], _v(f["at"]))
		fire.position = _v(f["at"])
		fire.stand = _v(f["stand"])
		fire.kindled.connect(_on_kindled)
		fire.rested.connect(at_the_fire)
		world.add_child(fire)
		fires[fire.id] = fire
	for s: Dictionary in d.get("stones", []):
		_add_stone(s)
	if d.has("boss") and BossFight.here():
		boss = BossFight.make(self, d["boss"])
		boss.won.connect(_on_boss_beaten)
		add_child(boss)
		if (d["boss"] as Dictionary).has("gate"):              # it has a place of its own, and this is the way in
			add_child(BossGate.make(self, d["boss"], boss))
	for e: Dictionary in d.get("encounters", []):
		if boss and e.get("until", "") == "boss":        # they only stand there as long as there is no boss
			continue
		var en := Encounter.new()
		en.name = str(e["name"]).to_pascal_case()
		var middle := Vector2.ZERO
		for w: Dictionary in e["who"]:
			en.who.append({"kind": w["kind"], "at": _v(w["at"]), "coat": int(w.get("coat", -1))})
			middle += _v(w["at"])
		en.first = en.who.duplicate(true)
		en.mix = e.get("mix", "")
		en.humans = bool(d.get("humans", false))
		en.position = middle / maxi((e["who"] as Array).size(), 1)
		en.place_level = int(e.get("level", 1))
		en.wake = float(e.get("wake", en.wake))
		en.leash = float(e.get("leash", en.leash))
		en.says = e.get("says", "")
		en.pack = "yeti" if (e["who"] as Array).any(func(w: Dictionary) -> bool: return w["kind"] != "wolf") else "wolves"
		en.setup(world, lofi)
		en.all_beaten.connect(save_here)
		en.fell.connect(_on_fell.bind(en))
		add_child(en)
		encounters.append(en)
	Shuffle.deal(self)
	for p: Dictionary in d.get("people", []):
		_add_person(p)
	if SparPartner.live and not hunting:                # the hunter in the training yard takes him on
		var trainer := world.get_node_or_null("Trainer") as Villager
		if trainer:
			SparPartner.offer(trainer, func(text: String) -> void:
				if room.hud:
					room.hud.pickup(text), func(won: bool) -> void:
				if won:
					if path:                                  # whoever beats him has trained enough
						path.did("training")
					save_here())
	var shop: TalkSpot = _open_shop(d["trade"]) if Vines.live and d.has("trade") else null
	if not hunting and not data_path.is_empty():
		path = VillagePath.new()
		add_child(path)
		path.setup(self, shop)
	for land: Outland in get_tree().get_nodes_in_group("outland"):
		if room.is_ancestor_of(land):
			land.broke.connect(_on_broke)
	things_again()
	lofi.died.connect(_on_lofi_died)
	if room.hud:
		room.hud.show_points = true
	grow()
	DayNight.put_into(room, lofi)
	Weather.kind = "snow"
	Weather.put_into(room)
	FoeTags.put_into(room, lofi)                       # how strong everybody is, over their heads
	if FirstSteps.live and not data_path.is_empty() and not hunting:
		var steps := FirstSteps.new()
		add_child(steps)
		steps.setup(self)
	if OS.has_feature("web"):                          # their drawings page by page, long before he meets the first of them
		LateArt.when("wolves", func() -> void: BeastView.warm_slowly("dire_wolf", get_tree()))
		LateArt.when("yeti", func() -> void: BeastView.warm_slowly("yeti_club", get_tree()))
	preload("res://scripts/world/wildlife.gd").put_into(self)          # elk, foxes, ravens: each kind comes as soon as it is drawn


func _add_person(p: Dictionary) -> void:
	var v := Villager.new()
	v.name = p["name"]
	v.who = p["who"]
	v.idle = p.get("idle", "relax")
	v.view = p.get("view", "se")
	v.mirrored = p.get("mirrored", false)
	v.girth = float(p.get("girth", 1.0))
	v.coat = Color(p["coat"]) if p.has("coat") else Color.WHITE
	v.position = _v(p["at"])
	world.add_child(v)
	if p.has("says"):
		var spot := TalkSpot.new()
		spot.name = "Spot"
		spot.dialogue = p["says"]
		spot.radius = float(p.get("near", 170.0))
		spot.prompt_offset = Vector2(0, -230)
		v.add_child(spot)


## The merchant at his workshop trades: walk up to him and press.
func _open_shop(t: Dictionary) -> TalkSpot:
	var who := world.find_child(str(t["who"]), true, false) as Node2D
	if who == null:
		return null
	var spot := TalkSpot.new()
	spot.name = "Trade"
	spot.word = "Trade"
	spot.radius = float(t.get("near", 190.0))
	spot.prompt_offset = Vector2(0, -250)
	spot.used.connect(func() -> void:
		if not busy and not hunted() and not (path and path.at_the_merchant(who)):
			lofi.face_toward(who.global_position - lofi.global_position)
			TradePage.trade(get_tree(), t["goods"]))
	who.add_child(spot)
	return spot


## Someone he has beaten gives him mork: the green lights carry it to him.
func _on_fell(kind: String, there: Encounter = null) -> void:
	if there and not there.fallen.is_empty():
		var lies: Node2D = there.fallen.values()[-1]
		FLOW.send(world, lies.global_position, Growth.worth(kind, there.foe), lofi)


static func _v(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


## A new game: he is as strong as at the very beginning, and the village gate is frozen again. (Static, so it belongs to nobody: the main menu that asks for
## it is long gone when the opening has been told.)
static func begin_anew(tree: SceneTree) -> void:
	var story := tree.get_first_node_in_group("story") as Story
	VillagePath.begin()
	if story:
		story.grow()
		story.things_again()
		story._go()


## His health for his level. (His blows are counted on the enemies' side: Growth.foe_health.)
func grow() -> void:
	var full := lofi.hp >= lofi.max_hp
	lofi.max_hp = Growth.lofi_health(lofi.tuning.max_hp)
	if full:
		lofi.hp = lofi.max_hp
	lofi.health_changed.emit(lofi.hp, lofi.max_hp)
	var golem := Golem.one(get_tree())
	if golem:                                             # he grows with him, and keeps his wounds
		golem.hp += Golem.health(lofi.max_hp) - golem.max_hp
		golem.max_hp = Golem.health(lofi.max_hp)


var _look_t := 0.0

func _process(delta: float) -> void:
	if room.hud == null or lofi == null:
		return
	_keep_t -= delta
	if _keep_t <= 0.0:
		_keep_t = KEEP_EVERY if keep_quietly() else 2.0
	_look_t -= delta
	if _look_t <= 0.0:                                 # what he sees of the land stays on his map
		_look_t = 0.3
		Seen.look_round(lofi.global_position)
	for p: Dictionary in _places:                      # the name of the place he is in, on the HUD's plate
		var r: Array = p["rect"]
		if Rect2(r[0], r[1], r[2], r[3]).has_point(lofi.global_position):
			if p["name"] != _place:
				_place = p["name"]
				Weather.kind = p.get("weather", "snow")
				room.hud.set_area(_place)
				show_objective()
			return


## What the HUD's plate says he is after: in the village what it asks of him, elsewhere what belongs to the place.
func show_objective() -> void:
	if room == null or room.hud == null:
		return
	for p: Dictionary in _places:
		if p["name"] == _place and p.has("objective"):
			room.hud.set_objective(VillagePath.PLATE.get(VillagePath.step(), p["objective"]) if _place in ["Snowmother Village", "The Glacier Pass"] else p["objective"])
			return


## Ice that he has smashed has grown back, only the gate stays open.
func things_again() -> void:
	for land: Outland in get_tree().get_nodes_in_group("outland"):
		if room.is_ancestor_of(land):
			land.again(Progress.opened)
	get_tree().call_group("ice", "again")            # lake and pond have frozen over


## The frozen gate stays open once he has smashed it; the crystals grow back.
func _on_broke(what: String) -> void:
	if what != "gate_ice":
		return
	Progress.opened[what] = true
	save_here()
	Sound.play("save", 0.8)
	if room.hud:
		room.hud.pickup("The gate is open")


# --- travelling ----------------------------------------------------------------------------------------------------------

## A rune stone he can wake and travel by. The first one stands in the street's painting; one with "at" is another like it.
func _add_stone(s: Dictionary) -> void:
	var stone: RuneStone = null
	for n in world.get_children():
		if n is RuneStone and (n as RuneStone).stone_id == s["id"]:
			stone = n
	if stone == null:
		if stones.is_empty() or not s.has("at"):
			return
		stone = (stones.values()[0] as RuneStone).like(s["id"], _v(s["at"]))
		world.add_child(stone)
	stone.title = s.get("title", "")
	stone.stand = _v(s["stand"])
	stone.woke.connect(_on_woke)
	var spot := TalkSpot.new()
	spot.name = "Travel"
	spot.word = "Travel"
	spot.radius = 135.0
	spot.position = stone.ring_offset
	spot.prompt_offset = Vector2(0, -345)
	spot.used.connect(func() -> void: at_the_stone(stone))
	stone.add_child(spot)
	stones[stone.stone_id] = stone


func _on_woke(_stone: RuneStone) -> void:
	save_here()
	if room.hud:
		room.hud.pickup("The stone is awake" if Progress.stones.size() < 2 else "The stone is awake. You can travel between the stones")


## He presses at a rune stone that is awake.
func at_the_stone(stone: RuneStone) -> void:
	if hunting or busy or lofi.state == Lofi.State.DEAD or PauseMenu.is_open() or not stone.is_awake():
		return
	if hunted():
		if room.hud:
			room.hud.pickup("Not while you are hunted")
		return
	lofi.face_toward(stone.global_position - lofi.global_position)
	var list := other_stones(stone)
	if list.is_empty():
		list = [{"name": "Nowhere yet", "where": "", "text": "No other stone is awake. Find another one and walk up to it, then you can travel from stone to stone.", "off": true}]
	TravelPage.choose(self, list)


## Every other fire he has lit, for the travel page.
func other_fires(from: SaveFire) -> Array:
	var out := []
	for f: SaveFire in fires.values():
		if f != from and f.lit:
			out.append(_place_to_go(f.title, f.stand, "You arrive beside the fire. Everyone you have beaten is back.", func() -> void:
				Progress.last_fire = f.id
				_travel(f.stand, f.global_position, f.title)))
	return out


func other_stones(from: RuneStone) -> Array:
	var out := []
	for s: RuneStone in stones.values():
		if s != from and s.is_awake():
			out.append(_place_to_go(s.title, s.stand, "The stones carry you there, and everyone you have beaten is back. You can rest and level up only at a fire.", func() -> void:
				from.flare()
				_travel(s.stand, s.global_position, s.title, s.flare)))
	return out


func _place_to_go(title: String, at: Vector2, text: String, go: Callable) -> Dictionary:
	var here := _pictures_in(at)
	return {"name": title, "where": _name_of(at), "text": text if here else "The way there is still loading. Try again in a moment.", "off": not here, "go": go}


## What the place around a spot is called.
func _name_of(at: Vector2) -> String:
	for p: Dictionary in _places:
		var r: Array = p["rect"]
		if Rect2(r[0], r[1], r[2], r[3]).has_point(at):
			return p["name"]
	return ""


## Are the pictures of the land there in yet? (In the browser they come in one after another.)
func _pictures_in(at: Vector2) -> bool:
	for land: Outland in get_tree().get_nodes_in_group("outland"):
		if room.is_ancestor_of(land) and not land.ready_to_load and land.tiles.any(func(t: Dictionary) -> bool: return (t["rect"] as Rect2).has_point(at)):
			return false
	return true


## Dark, and he stands somewhere else. No time goes by, but everyone he has beaten is back.
func _travel(stand: Vector2, toward: Vector2, title: String, there := Callable()) -> void:
	if busy or lofi.state == Lofi.State.DEAD or hunted():
		return
	busy = true
	lofi.resting = true
	var dark := _curtain()
	Sound.play("vanish", 0.7)
	await _fade(dark, 1.0, 0.45)
	everyone_back()
	lofi.velocity = Vector2.ZERO
	lofi.global_position = stand
	lofi.face_toward(toward - stand)
	Golem.with_him(lofi)
	Progress.here = _world_now()
	Progress.here.merge({"at": [stand.x, stand.y], "hp": lofi.hp})
	Progress.save()
	await get_tree().create_timer(0.45).timeout               # the land there comes in behind the dark (Outland)
	if there.is_valid():
		there.call()
	await _fade(dark, 0.0, 0.6)
	dark.queue_free()
	lofi.resting = false
	busy = false
	if room.hud:
		room.hud.pickup(title)


func _on_kindled(fire: SaveFire) -> void:
	Progress.lit[fire.id] = true
	save_here()
	if room.hud:
		room.hud.pickup("Fire lit")


# --- resting and falling -------------------------------------------------------------------------------------------------

## He presses at a burning fire: rest, or spend his mork (FirePage).
func at_the_fire(fire: SaveFire) -> void:
	if hunting or busy or lofi.state == Lofi.State.DEAD or PauseMenu.is_open():
		return
	if hunted():
		if room.hud:
			room.hud.pickup("Not while you are hunted")
		return
	lofi.face_toward(fire.global_position - lofi.global_position)
	FirePage.sit(self, fire)


## He sits down by the fire for some hours: rested, and everyone he beat is back.
func rest(fire: SaveFire) -> void:
	if busy or lofi.state == Lofi.State.DEAD:
		return
	if hunted():
		if room.hud:
			room.hud.pickup("Not while you are hunted")
		return
	busy = true
	lofi.resting = true
	var dark := _curtain()
	await _fade(dark, 1.0, 0.45)
	Progress.last_fire = fire.id
	Progress.lit[fire.id] = true
	Progress.here = {}
	DayNight.sleep()
	Sound.play("rest")
	everyone_back()
	lofi.global_position = fire.stand
	lofi.face_toward(fire.global_position - fire.stand)
	grow()
	lofi.heal(lofi.max_hp)
	lofi.fill_flasks()
	Golem.with_him(lofi, true)
	Progress.here = {"hour": snappedf(DayNight.hour, 0.1)}
	Progress.save()
	await get_tree().create_timer(0.9).timeout
	lofi.aura.rest()                                   # he stands in the healing light as the picture comes back
	await _fade(dark, 0.0, 0.7)
	dark.queue_free()
	lofi.resting = false
	busy = false
	if room.hud:
		room.hud.pickup("Rested. It is %s" % DayNight.word())


## Is someone after him right now? Then a fire is no way out of the fight.
func hunted() -> bool:
	return boss != null and boss.fighting or encounters.any(func(e: Encounter) -> bool: return e.awake and e.living.any(func(w: Variant) -> bool:
		return is_instance_valid(w) and Golem.hunts(w, lofi) and w.global_position.distance_to(lofi.global_position) < 1500.0))


## May the game be saved as it is? Not in the middle of a hunt, or that would be the way out of every fight.
func can_save() -> bool:
	return not hunting and not busy and lofi != null and lofi.state != Lofi.State.DEAD and not hunted()


## Saves everything exactly as it is: "Continue" puts him back on this spot, and whoever he has beaten stays beaten. (Resting
## does more: it heals, and everyone is back.)
func save_here() -> bool:
	if not can_save():
		return false
	Progress.here = _world_now()
	Progress.here.merge({"at": [lofi.global_position.x, lofi.global_position.y], "hp": lofi.hp})
	return Progress.save()


## From here on it is his game that runs here.
func _go() -> void:
	going = true
	SaveLink.play_here()
	var steps := get_node_or_null("FirstSteps") as FirstSteps
	if steps:
		steps.read()                                   # (they may have come from another device while the menu was open)


## Every now and then, and as he leaves the page, the game saves by itself. Nothing is seen or heard of it. Not while somebody hunts him, speaks or fights
## a bout with him, and not in the mammoth's canyon.
func keep_quietly() -> bool:
	if not going or lofi == null or DialogueBox.active or get_tree().get_first_node_in_group("sparring") != null \
			or boss and (boss.scene or boss.gate and boss.gate.here(lofi.global_position)):
		return false
	return save_here()


## Where a saved game goes on: the name of the place (SavesPage).
func where(d: Dictionary) -> String:
	var h: Variant = d.get("here")
	if h is Dictionary and h.get("at") is Array and (h["at"] as Array).size() == 2:
		return _name_of(_v(h["at"]))
	var fire: SaveFire = fires.get(str(d.get("last_fire", "")))
	return _name_of(fire.stand if fire else _start)


## Who is beaten and where they lie, and what time it is.
func _world_now() -> Dictionary:
	var gone := {}
	var lying := {}
	for e in encounters:
		if not e.beaten.is_empty():
			gone[str(e.name)] = e.beaten.keys()
			lying[str(e.name)] = e.bodies()
	var hands := {}                                    # who stands where: they are shuffled every time they come back
	for e in encounters:
		if e.mix != "":
			hands[str(e.name)] = e.hand()
	return {"beaten": gone, "bodies": lying, "hands": hands, "flasks": lofi.flasks, "hour": snappedf(DayNight.hour, 0.1)}


## Can he stand there? (A save may come from an older map.)
func on_floor(p: Vector2) -> bool:
	for c in room.find_child("Walls", true, false).get_children():
		if c is CollisionPolygon2D and Geometry2D.is_point_in_polygon(p, (c as CollisionPolygon2D).polygon) != (c.name == "WalkOutline"):
			return false
	return true


## "Continue": he is back on the spot he was saved on, as he was, or at the fire he rested at last.
func carry_on() -> void:
	_go()
	for id: String in fires:
		if Progress.lit.has(id):
			var f: SaveFire = fires[id]
			if not f.lit:
				f.lit = true
				f.spot.word = "Rest"
				f.burn(false)
	everyone_back()
	grow()
	lofi.heal(lofi.max_hp)
	if not Seen.cells.has(1):                          # a game from before there was a map: the village, and wherever he has lit a fire or woken a stone
		Seen.look_round(_start, Vector2(3000, 2200))
		for f: SaveFire in fires.values():
			if f.lit:
				Seen.look_round(f.global_position, Seen.FAR * 1.9)
		for s: RuneStone in stones.values():
			if s.is_awake():
				Seen.look_round(s.global_position, Seen.FAR * 1.9)
	var h := Progress.here
	lofi.flasks = clampi(int(h.get("flasks", Lofi.flasks_full)), 0, Lofi.flasks_full)
	DayNight.hour = float(h.get("hour", DayNight.START))
	var gone: Dictionary = h["beaten"] if h.get("beaten") is Dictionary else {}
	var hands: Dictionary = h["hands"] if h.get("hands") is Dictionary else {}
	var other := {}                                    # places where somebody else stands now: how many there were
	for e in encounters:                               # the same ones as when he left (a game from before they were shuffled: the ones of then)
		if e.mix != "" and hands.has(str(e.name)):
			if not e.take_hand(hands[str(e.name)]):
				other[e] = (hands[str(e.name)] as Array).size()
		elif e.mix != "" and gone.has(str(e.name)):
			e.take(e.first.duplicate(true))
	for e in encounters:                               # whoever he has beaten since his last rest stays beaten
		if other.has(e):                               # (all of them: then the new ones wait for his next rest as well)
			for i in e.members().size() if (gone.get(str(e.name), []) as Array).size() >= int(other[e]) else 0:
				e.beaten[i] = true
			continue
		for i in gone.get(str(e.name), []):
			e.beaten[int(i)] = true
		var lying: Variant = (h.get("bodies", {}) as Dictionary).get(str(e.name), {}) if h.get("bodies") is Dictionary else {}
		if lying is Dictionary:
			e.lay(lying)
	if h.has("at") and on_floor(_v(h["at"])):
		lofi.global_position = _v(h["at"])
		lofi.hp = clampi(int(h.get("hp", lofi.max_hp)), 1, lofi.max_hp)
		lofi.health_changed.emit(lofi.hp, lofi.max_hp)
		return
	var fire: SaveFire = fires.get(Progress.last_fire)
	if fire:
		lofi.global_position = fire.stand
		lofi.face_toward(fire.global_position - fire.stand)


func everyone_back() -> void:
	things_again()
	if boss:
		boss.calm()
	for e in encounters:
		e.reset()
	Shuffle.deal(self)
	get_tree().call_group("wildlife", "again")


## "You died", then he wakes at the last fire he rested at.
func _on_lofi_died() -> void:
	if hunting or busy:
		return
	busy = true
	var by := 0                                           # the level of those who beat him
	for e in encounters:
		if e.awake:
			by = maxi(by, e.place_level)
	lofi.fill_flasks()
	Progress.here = _world_now()                          # it counts at once, whatever he does with the game now
	Progress.save()
	await get_tree().create_timer(1.3).timeout
	var dark := _curtain()
	var words := Label.new()
	words.text = "You died"
	words.add_theme_font_override("font", load(StoryHud.FONT))
	words.add_theme_font_size_override("font_size", 64)
	words.add_theme_color_override("font_color", StoryHud.CREAM)
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.modulate.a = 0.0
	(dark.get_child(0) as Control).add_child(words)
	create_tween().tween_property(words, "modulate:a", 1.0, 0.9)
	Sound.play("you_died")
	await _fade(dark, 1.0, 0.8)
	await _wake(dark, 1.1)
	if Growth.gap(by) > 0 and room.hud:                   # he went too far too soon: beside his fire he hears why
		room.hud.pickup("They were level %d, you are level %d" % [by, Growth.level])


## "Back to the last fire" in the pause menu (also the way out if he is ever stuck): the same waking, only nobody beat him; and as with every
## travelling the ones he has beaten are back.
func back_to_fire() -> void:
	if not can_save():
		return
	busy = true
	lofi.resting = true
	var dark := _curtain()
	await _fade(dark, 1.0, 0.45)
	everyone_back()
	await _wake(dark, 0.5)


## The mammoth is down: the trail ends here for now. He gets his points and a
## moment beside it, then the picture goes dark and the last page comes up (EndingPage), and from there it is the main menu.
func _on_boss_beaten() -> void:
	Growth.learn("mammoth")
	FirstSteps.remember("finished")                       # survival opens (Progress.finished)
	if boss.who:
		FLOW.send(world, boss.who.global_position, Growth.worth("mammoth"), lofi)
	lofi.heal(lofi.max_hp)
	lofi.aura.rest()
	save_here()
	var id := get_instance_id()
	await get_tree().create_timer(6.0).timeout
	if not is_instance_id_valid(id) or not is_inside_tree() or busy or lofi.state == Lofi.State.DEAD:
		return
	busy = true
	lofi.resting = true
	Progress.here = _world_now()
	Progress.here.merge({"at": [lofi.global_position.x, lofi.global_position.y], "hp": lofi.hp})
	Progress.save()
	var dark := _curtain()
	await _fade(dark, 1.0, 1.6)
	EndingPage.open(get_tree())
	dark.queue_free()                                     # it lies over everything, the page too, and that brings a dark of its own


## Behind the dark sheet: at the last fire, whole again. The ones he has beaten stay beaten until he rests, the
## others are back at their places.
func _wake(dark: CanvasLayer, wait: float) -> void:
	if boss:
		boss.calm()
	for e in encounters:
		e.calm()
	Shuffle.deal(self, false)
	var fire: SaveFire = fires.get(Progress.last_fire)
	var at := fire.stand if fire else _start
	if Judge.stop == "mammoth" and boss and boss.gate:      # whoever has only come for the fight wakes in front of the canyon
		at = boss.gate.back
	lofi.revive(at)
	lofi.fill_flasks()
	Golem.with_him(lofi, true)
	if boss and boss.gate:
		boss.gate.gone()
	Progress.here = _world_now()
	Progress.save()
	lofi.resting = true
	await get_tree().create_timer(wait).timeout
	await _fade(dark, 0.0, 0.8)
	dark.queue_free()
	lofi.resting = false
	busy = false


## A dark sheet over everything but the menu.
func _curtain() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "Curtain"
	layer.layer = 40
	var sheet := ColorRect.new()
	sheet.color = BLACK
	sheet.modulate.a = 0.0
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(sheet)
	add_child(layer)
	return layer


func _fade(layer: CanvasLayer, to: float, seconds: float) -> void:
	var t := create_tween()
	t.tween_property(layer.get_child(0), "modulate:a", to, seconds)
	await t.finished
