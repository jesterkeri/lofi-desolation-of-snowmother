extends Node2D
## What the golem's blows look like: light in Lofi's green behind his fists, and the ground bursts where they come down. Painted by the same hands as Lofi's own (slash.gd, blast.gd),
## because he is Lofi's, and the colour belongs to the weapon. It sits in him and is told
## what happens. (No class_name: golem.gd preloads it.)

const SLASH := preload("res://scripts/fx/slash.gd")
const BLAST := preload("res://scripts/fx/blast.gd")
const PX := 186.0
const CUTS := {"blow_1": ["golem_1_r"], "blow_2": ["golem_2_l"], "blow_3": ["golem_3_l"], "blow_4": ["golem_4_l", "golem_4_r"]}

var who: Node2D                          ## the golem
var view: BeastView
var _cuts: Array = []


static func put_on(golem: Node2D, its_view: BeastView) -> Node2D:
	SLASH.load_up()
	BLAST.load_up()
	var f = new()
	f.name = "Effects"
	f.who = golem
	f.view = its_view
	golem.add_child(f)
	return f


## A blow begins: ahead = the way he faces, on the floor.
func swing(move: String, ahead: Vector2) -> void:
	_cuts.clear()
	for n: String in CUTS.get(move, []):
		var c: Node2D = SLASH.cut(who.get_parent(), n, who.global_position, ahead, view.mirrored() if view else false, PX)
		if c:
			_cuts.append(c)


## Every step of it: how far he is in the move (seconds).
func follow(clip: float) -> void:
	for c in _cuts:
		if is_instance_valid(c):
			c.feed(clip * 30.0, who.global_position, who.global_position)


## One fist is in the ground.
func punch(at: Vector2, ahead: Vector2) -> void:
	BLAST.strike(who.get_parent(), at, ahead, PX, 1.05, {}, Vector3(1.45, 1.25, 0.95))
	_clods(at, ahead, 2, 1.6)


## Both of them: as wide as it hits, a second wave runs out behind the first.
func slam(at: Vector2, ahead: Vector2) -> void:
	var world := who.get_parent()
	BLAST.strike(world, at, ahead, PX, 1.4, {}, Vector3(2.1, 2.0, 1.7))
	get_tree().create_timer(0.07).timeout.connect(func() -> void:
		if is_instance_valid(world):
			BLAST.strike(world, at, ahead, PX, 1.4, {}, Vector3(3.0, 2.9, 2.6), true))
	_clods(at, ahead, 4, 2.4)


func _clods(at: Vector2, ahead: Vector2, n: int, big: float) -> void:
	for k in n:
		Fx.rocks(who.get_parent(), at + Vector2(randf_range(-45, 45), randf_range(-20, 25)) * big, Vector2(ahead.x, ahead.y * 0.5) + Vector2.from_angle(randf() * TAU) * 0.8, big * 0.75)
	for k in n * 3:
		var a := Vector2.from_angle(TAU * k / (n * 3.0) + randf() * 0.5)
		Fx.dust(who.get_parent(), at + Vector2(a.x, a.y * 0.5) * 50.0 * big, Vector2(a.x, a.y * 0.5) * 2.0, 3, 1.2 * big, 0.6)
