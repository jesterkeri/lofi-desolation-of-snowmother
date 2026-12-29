class_name BossFight
extends Node2D
## The end of the trail: the wounded mammoth. The first time Lofi gets there he sees how the hunters fight it (MammothScene); then it turns on him. When
## he falls, or leaves the clearing, it is whole again and waits where it was, and from then on the fight begins at once. Beaten, it stays beaten for
## good, also after a rest (Progress.done), and Story closes the chapter. Built by Story from "boss" in data/story/level1.json, once its drawings are in
## the game: here().

const APPEAR := 2300.0                          ## px from Lofi when it is put there, well out of his sight
const GONE := 2800.0                            ## ... and taken away again
const FETCH := 9000.0                           ## from here on its drawings are fetched (the whole open land)
const UNPACK := 7500.0                          ## ... and from here on made ready, a page every few frames (220 of them: a quarter of a minute)

signal won

static var blind := false                       ## tests without the drawings
static var weak := false                        ## one blow is enough (localhost/?at=...&weak=1, for looking at the end)

var story: Story
var id := "mammoth"
var title := "The Wounded Mammoth"
var level := 5
var wake := 900.0                               ## px: he has come into the clearing
var arena := Rect2()                            ## the clearing itself: it stays in there
const PULL_BACK := 0.8                          ## the camera sits further back meanwhile, or it wouldn't fit into the picture
const LEAN := 0.36                              ## the camera leans towards it by this share of the way, so that both are in the picture ...
const LEAN_MOST := Vector2(330, 250)            ## ... but never so far that Lofi stands at the edge (px)
const AWAY := 5.0                               ## seconds he may stand outside before the fight is off
var _away := 0.0
var _lean := Vector2.ZERO
var who: Mammoth
var scene: MammothScene
var fighting := false
var _asked := false
var gate: BossGate                              ## the way into its own canyon; null = it stands in the open land and begins when he comes near
var _open := false                              ## he has been let in
var _tips: SurvivalTips                         ## only with the judges' link


## Is it in this game at all? (Its moves are Astra's; until they are drawn two yetis stand at the end of the trail.)
static func here() -> bool:
	return blind or Mammoth.live and (Mammoth.drawn() or OS.has_feature("web") and LateArt.PACKS.has(Mammoth.WHO) and FileAccess.file_exists("res://art/characters/%s/%s.json" % [Mammoth.WHO, Mammoth.WHO]))


static func make(of: Story, d: Dictionary) -> BossFight:
	var it := BossFight.new()
	it.name = "BossFight"
	it.story = of
	it.id = d.get("id", it.id)
	it.title = d.get("name", it.title)
	it.level = int(d.get("level", it.level))
	it.wake = float(d.get("wake", it.wake))
	if d.has("arena"):
		it.arena = Rect2(d["arena"][0], d["arena"][1], d["arena"][2], d["arena"][3])
	it.position = Vector2(d["at"][0], d["at"][1])
	return it


func beaten() -> bool:
	return Progress.done.has(id)


func drawings() -> bool:
	return blind or LateArt.has(Mammoth.WHO) and (BeastView.at_hand(Mammoth.WHO) or Judge.stop == "mammoth" and BeastView.begun(Mammoth.WHO))


## Are the hunters of the scene unpacked? (If their file cannot be had, the mammoth fights alone: better than a shut door.)
func hunters_here() -> bool:
	return blind or LateArt.lost("band") or LateArt.has("band") and MammothScene.BAND.all(func(h: String) -> bool: return MammothScene.drawn(h) and BeastView.at_hand(h))


var _look_t := 0.0

func _physics_process(delta: float) -> void:
	if who == null:                                 # nothing of it is there yet: a few looks a second
		_look_t -= delta
		if _look_t > 0.0:
			return
		_look_t = 0.1
	var lofi := story.lofi
	if lofi == null or not is_instance_valid(lofi):
		return
	var far := lofi.global_position.distance_to(global_position)
	var soon := minf(far, lofi.global_position.distance_to(gate.global_position)) if gate else far
	if soon < FETCH and not blind and not beaten():
		LateArt.want(Mammoth.WHO)
		LateArt.want("band")
	if not _asked and soon < UNPACK and not blind and LateArt.has(Mammoth.WHO):
		_asked = true
		_unpack()
	if who == null:
		if far < APPEAR and drawings() and lofi.state != Lofi.State.DEAD:
			_appear()
		return
	if beaten():
		return
	if scene:
		return
	if fighting:
		_bar()
		_look(delta)
		_away = _away + delta if arena.has_area() and not arena.grow(260.0).has_point(lofi.global_position) else 0.0
		if _away > AWAY and lofi.state != Lofi.State.DEAD:
			calm()
		return
	if far > GONE:
		_leave()
	elif lofi.state != Lofi.State.DEAD and not story.busy and (_open if gate else far < wake):
		if Progress.met.has(id):
			fight()
		else:
			_play()


func _unpack() -> void:
	await BeastView.warm_slowly(Mammoth.WHO, get_tree())
	for h: String in MammothScene.BAND:
		if MammothScene.drawn(h) and is_inside_tree():
			await BeastView.warm_slowly(h, get_tree())


func _appear() -> void:
	var foe := Growth.foe_level(level)
	who = Mammoth.new()
	who.name = "Mammoth"
	who.strengthen(foe)
	FoeTags.mark(who, foe)
	if weak:
		who.max_hp = 1
	who.target = story.lofi
	who.position = position
	who.clearing = arena
	if gate:
		who.ring = Mammoth.inwards(gate.walls, gate.stones)
	elif arena.has_area():
		var a := Rect2(arena.position + Vector2(330, 130), arena.size - Vector2(680, 250))
		who.ring = PackedVector2Array([a.position, Vector2(a.end.x, a.position.y), a.end, Vector2(a.position.x, a.end.y)])
	who.home = position
	var lies: Array = Progress.done.get(id, []) if Progress.done.get(id) is Array else []
	if beaten() and lies.size() == 3:
		who.position = Vector2(lies[0], lies[1])
	story.world.add_child(who)
	who.face(Vector2(-1.0, 0.35))
	if beaten():
		who.lie_dead(Vector2.from_angle(float(lies[2])) if lies.size() == 3 else Vector2(-1.0, 0.35))
		return
	who.died.connect(_on_died)


func _play() -> void:
	story.room.wide = PULL_BACK
	scene = MammothScene.play(self)
	scene.over.connect(func() -> void:
		scene = null
		Progress.met[id] = true
		Progress.save()
		fight())


## It roars, its bar comes up, and Lofi is on his own.
func fight() -> void:
	if fighting or who == null:
		return
	fighting = true
	story.room.wide = PULL_BACK
	who.begin()
	_bar()
	if Judge.stop != "":
		_tell()


## Whoever comes here with the judges' link hasn't had a single lesson: he gets the tips of survival's first run.
func _tell() -> void:
	if _tips == null:
		var layer := CanvasLayer.new()
		layer.layer = 19                             # over the world and the night, under the HUD
		add_child(layer)
		_tips = SurvivalTips.new()
		layer.add_child(_tips)
		_tips.bind(story.lofi)
	_tips.start()


## Between the two of them, a little towards Lofi: something this big would keep running out of the picture.
func _look(delta: float) -> void:
	var to := (who.global_position + Vector2(0, -260) - story.lofi.global_position) * LEAN
	_lean = _lean.lerp(to.clamp(-LEAN_MOST, LEAN_MOST), 1.0 - exp(-delta * 2.4))
	story.room.guest = story.lofi.global_position + _lean


## Back to Lofi, gently.
func _look_away() -> void:
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void: story.room.guest = story.lofi.global_position + _lean * k, 1.0, 0.0, 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void:
		_lean = Vector2.ZERO
		story.room.guest = Vector2.INF)


func _bar() -> void:
	if story.room.hud == null:
		return
	story.room.hud.boss = title if fighting else ""
	if who:
		story.room.hud.boss_health = float(who.hp) / float(maxi(who.max_hp, 1))


## He has fallen, or got away: it goes back to where it was, whole again.
func calm() -> void:
	if beaten():
		return
	if scene:
		scene.cut()
		scene = null
	_leave()


## Through the cleft (BossGate): now it may begin.
func let_in() -> void:
	_open = true


func _leave() -> void:
	if fighting:
		_lean = Vector2.ZERO
		story.room.guest = Vector2.INF
	fighting = false
	_open = false
	if _tips:
		_tips.stop()
	story.room.wide = 1.0
	_away = 0.0
	_bar()
	Blood.clear()
	for piece in get_tree().get_nodes_in_group("ice_fall"):
		piece.queue_free()
	if who and is_instance_valid(who):
		who.queue_free()
	who = null


func _on_died(_who: Mammoth, _by_slam: bool) -> void:
	Progress.done[id] = [roundf(who.global_position.x), roundf(who.global_position.y), snappedf(Mammoth._screen(who._floor_dir()).angle(), 0.01)]
	fighting = false
	if _tips:
		_tips.stop()
	if story.room.hud:
		story.room.hud.boss_health = 0.0
	won.emit()
	_look_away()
	await get_tree().create_timer(1.4).timeout
	_bar()
	await get_tree().create_timer(2.5).timeout
	story.room.wide = 1.0
