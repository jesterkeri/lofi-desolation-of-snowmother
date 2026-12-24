class_name Growth
extends RefCounted
## How strong Lofi has become, and how the enemies keep up with him. Everyone he beats gives him mork (the green lights: fx/points_flow.gd), and that is
## the only money there is: he spends it on levels at a fire (ui/fire_page.gd) or on what is for sale (ui/trade_page.gd). Every level gives him a little
## more than it gives them, so he does get stronger, but nobody ever becomes harmless. In survival his level counts as well; there it is the waves that
## keep up with him.

const TOP := 30
const LOFI_HEALTH := 0.12                      ## a level's gain, as a share of what he starts with
const LOFI_BLOW := 0.10
const FOE_HEALTH := 0.09
const SHOWN := 10.0                             ## one point of a blow as the player reads it: Lofi's first swing is 10 (the menu's page about him)
const FOE_BLOW := 0.08
static var AHEAD := Vector2(0.12, 0.2)          ## (static only so that tests/soak_trail.gd can try others)
const AHEAD_MOST := 5                           ## levels: more than that count no more, so no blow ever takes all his health at once
## The very first enemies are weaker still, so that somebody who has never played can learn on them (23 Dec, after a first-time player's
## game). [health, blow] for enemies of level 1 and 2.
const GENTLE := {1: [0.7, 0.6], 2: [0.85, 0.8]}
const WORTH := {"wolf": 15, "fox": 20, "clubber": 20, "spearman": 20, "yeti": 30, "dagger": 40, "shield": 45, "elk": 30, "mammoth": 200}        ## mork for beating one (24 Dec: more for each, since there are fewer of them)

static var level := 1
static var learned := 0                        ## his mork


static func reset() -> void:
	level = 1
	learned = 0


## What the next level takes: for the second one the three wolves in the woods, so he can take it at the camp's fire; a little more each time.
static func needed(at := level) -> int:
	return 45 + 20 * (at - 1)


static func learn(kind: String) -> void:
	learned += int(WORTH.get(kind, 10))


## Has he the mork for the next level?
static func ready() -> bool:
	return level < TOP and learned >= needed()


## He spends them. False when they are not enough.
static func level_up() -> bool:
	if not ready():
		return false
	learned -= needed()
	level += 1
	return true


## How much harder he hits than at the start. (Taken off his enemies' health: his blows count whole numbers.)
static func lofi_blow() -> float:
	return 1.0 + LOFI_BLOW * (level - 1)


static func lofi_health(start: int) -> int:
	return roundi(start * (1.0 + LOFI_HEALTH * (level - 1)))


## An enemy's level: the place's own, or Lofi's when he is past that. The places climb from 1 in the woods to 12 under the last spire.
static func foe_level(place: int) -> int:
	return maxi(place, level)


## How many blows it takes, against what it takes at the start. Lofi's own blows count whole numbers (a slam is known by its
## 3), so his growing strength is taken off here.
static func foe_health(start: int, foe: int) -> int:
	return maxi(1, roundi(start * float(GENTLE.get(foe, [1.0, 1.0])[0]) * (1.0 + FOE_HEALTH * (foe - 1)) / lofi_blow()))


static func foe_blow(start: int, foe: int) -> int:
	return roundi(start * float(GENTLE.get(foe, [1.0, 1.0])[1]) * (1.0 + FOE_BLOW * (foe - 1)))


## Too weak for a place: every level that it is ahead of him, past the first, lets its enemies last longer and hit harder on top of their own level: [health, blow].
## Once he has caught up nothing of it is left. (24 Dec: robots that never took a level still came through the whole trail without a single fall; with this they
## fall six times and more, and those who level up at the fires two or three times. The map shows such places in red.)
static func ahead(place: int) -> Vector2:
	return Vector2.ONE + AHEAD * clampi(place - level - 1, 0, AHEAD_MOST)


## With every four levels he has gained the places get stronger ones (Shuffle.HANDS), and one more may be after him at once (Encounter.MOST): two steps at most.
static func more() -> int:
	@warning_ignore("integer_division")
	return clampi((level - 1) / 4, 0, 2)


## How sure of themselves enemies of this level are. At 0.8 they warn longer, wait longer and come one at a time; at level 3 it is the usual fight (1.0);
## from level 7 they are quicker and more of them come at once (1.4).
static func nerve(foe: float) -> float:
	return clampf(0.8 + 0.1 * (foe - 1.0), 0.8, 1.4)
