class_name VillagePath
extends Node
## What sets Lofi on his way at the beginning of every new game: the chief calls him as he wakes and sends him up to the training ground; when the straw
## dummy lies there the hunter sends him back down to the chief, who tells him what Ullr is after and why; then the sick child beside the chief's hut, the
## merchant at his workshop, and off after Ullr, by the road at the end of the street or through the gate he froze. The words are in
## data/dialogue/village.json. What he has heard is kept in the save (Progress.told). FirstSteps shows each step with a line and the blue light, the HUD's
## plate names it. Until the chief has spoken to him nobody leaves the village: the ice in the gate holds, and so does the road. A game from before this,
## or one that starts somewhere else (?at=, survival, the hunt), has not "begun" here: then everybody can be spoken to, and nothing holds him.

const WORDS := "res://data/dialogue/village.json"
const STEPS := ["training", "chief", "child", "merchant", "leave"]      ## the last one is over once he is out on the snowfield
const PLATE := {
	"training": "Go to the training ground",
	"chief": "Speak to the chief",
	"child": "See the sick child",
	"merchant": "Visit the merchant",
	"leave": "Follow Ullr's trail",
}
const ROAD := Rect2(4940, 1500, 60, 200)           ## the way out of the street, where it is narrowest, between its low walls
const GATE := Vector2(4870, -1690)                 ## where he stands to smash the ice in it
const ELDER := "Elder"
const CHILD := "SleepyChild"
const TRAINER := "Trainer"
const MERCHANT := "RoundOne"

var _story: Story
var _lofi: Lofi
var _words := {}
var _shop: TalkSpot                                ## the merchant's
var _wall: StaticBody2D
var _t := 0.0                                      ## seconds that nothing else is going on
var _thought := false                              ## he has just told himself why he can't leave yet
var _shown := ""                                   ## the step that the plate names


## A new game: the chief is about to call him.
static func begin() -> void:
	Progress.told = {"begun": true}


## What he is to do now; "" = the village has nothing more to ask of him (or never had: see above).
static func step() -> String:
	if not Progress.told.has("begun") or Progress.told.has("out"):
		return ""
	for id: String in STEPS:
		if not Progress.told.has(id):
			return id
	return ""


## Nobody leaves before the chief has spoken to him.
static func holds() -> bool:
	return Progress.told.has("begun") and not Progress.told.has("chief") and not Progress.told.has("out")


func _init() -> void:
	name = "VillagePath"


func setup(story: Story, shop: TalkSpot) -> void:
	_story = story
	_lofi = story.lofi
	_shop = shop
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(WORDS))
	_words = d if d is Dictionary else {}
	_talk(ELDER, _to_the_chief)
	_talk(CHILD, _to_the_child)
	var dummy := _story.world.find_child("TrainingDummy", true, false)
	if dummy and dummy.has_signal("toppled"):
		dummy.connect("toppled", did.bind("training"))
	_wall = StaticBody2D.new()                        # over the road out, as long as he is held
	_wall.name = "NotYet"
	var block := CollisionShape2D.new()
	var s := RectangleShape2D.new()
	s.size = ROAD.size
	block.shape = s
	block.position = ROAD.get_center()
	_wall.add_child(block)
	_wall.collision_layer = 0
	_wall.collision_mask = 0
	_story.world.add_child.call_deferred(_wall)


func _talk(who: String, what: Callable) -> void:
	var v := _who(who)
	if v == null:
		return
	var spot := TalkSpot.new()
	spot.name = "Talk"
	spot.radius = 190.0
	spot.prompt_offset = Vector2(0, -230 if who == ELDER else -170)
	spot.used.connect(what)
	v.add_child(spot)


## He has done or heard that: it is kept, and the plate says what comes next.
func did(id: String) -> void:
	if Progress.told.has(id):
		return
	Progress.told[id] = true
	_t = 0.0
	if is_instance_valid(_story):
		_story.save_here()


## Opens the talk box with one of the village's talks; `after` runs when it is over.
func say(about: String, toward: Node2D = null, after := Callable()) -> void:
	var lines: Array = _words.get(about, [])
	if lines.is_empty() or DialogueBox.active or not is_instance_valid(_lofi):
		return
	if toward:
		_lofi.face_toward(toward.global_position - _lofi.global_position)
	var me := get_instance_id()                       # (the level may be gone by the time it is over)
	DialogueBox.open(get_tree(), lines).finished.connect(func() -> void:
		if is_instance_id_valid(me) and not after.is_null():
			after.call())


func _who(n: String) -> Node2D:
	return _story.world.get_node_or_null(n) as Node2D


func _to_the_chief() -> void:
	if Progress.told.has("chief"):
		say("chief_again", _who(ELDER))
	elif step() == "training":
		say("not_yet", _who(ELDER))
	else:
		say("chief", _who(ELDER), did.bind("chief"))


func _to_the_child() -> void:
	if Progress.told.has("child"):
		say("child_again", _who(CHILD))
	elif holds():
		say("child_before", _who(CHILD))
	else:
		say("child", _who(CHILD), did.bind("child"))


## The merchant has something to say before he trades. True = he is talking now.
func at_the_merchant(who: Node2D) -> bool:
	if not Progress.told.has("begun") or Progress.told.has("merchant"):
		return false
	if holds():
		say("merchant_before", who)
	else:
		say("merchant", who, did.bind("merchant"))
	return true


func _process(delta: float) -> void:
	if _story == null or not is_instance_valid(_lofi):
		return
	if is_instance_valid(_shop):
		_shop.word = "Talk" if Progress.told.has("begun") and not Progress.told.has("merchant") else "Trade"
	if is_instance_valid(_wall):
		_wall.collision_layer = 1 if holds() else 0
	if _shown != step():
		_shown = step()
		_story.show_objective()
	if not Progress.told.has("begun") or Progress.told.has("out"):
		return
	var here := _lofi.global_position
	if here.x > 5200.0 and here.y > 880.0 or here.x > 7000.0:      # out on the snowfield: the village is behind him
		did("out")
		return
	if TitleScreen.is_open(get_tree()) or PictureStory.is_open(get_tree()) or DialogueBox.active or _story.busy or _lofi.state == Lofi.State.DEAD \
			or get_tree().paused or get_tree().get_first_node_in_group("sparring") != null:
		_t = 0.0
		return
	_t += delta
	if not Progress.told.has("called"):               # he has just woken up: the chief calls down to him
		if _t > 1.5:
			say("wakes", _who(ELDER), did.bind("called"))
		return
	if step() == "chief" and not Progress.told.has("sent") and _t > 0.9 and _who(TRAINER) and here.distance_to(_who(TRAINER).global_position) < 900.0 and _learned():
		say("trained", _who(TRAINER), did.bind("sent"))
		return
	if holds():
		var out := here.distance_to(GATE) < 330.0 or here.x > ROAD.position.x - 90.0 and here.y > ROAD.position.y - 60.0
		if out and not _thought:
			_thought = true
			say("hold_training" if step() == "training" else "hold_chief")
		elif not out and here.distance_to(GATE) > 600.0 and here.x < ROAD.position.x - 420.0:
			_thought = false


## The yard's other lessons, the roll and the flash step, come before the hunter sends him off.
func _learned() -> bool:
	var steps := _story.get_node_or_null("FirstSteps") as FirstSteps
	return steps == null or not (steps.now in ["attack", "roll", "flash"])
