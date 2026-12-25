class_name Growth
extends RefCounted
## How strong Lofi has become, and how strong his enemies are. Everyone he beats gives him mork (the green lights: fx/points_flow.gd), and that is the
## only money there is: he spends it on levels at a fire (ui/fire_page.gd) or on what is for sale (ui/trade_page.gd).
##   Levels count. Two things make an enemy strong: its own level, which every kind makes something else of (KINDS), and how far that is above Lofi's (GAP),
##     which multiplies. The same rules hold on the trail, in survival and in the hunt: Encounter.enemy makes everyone there is.

const TOP := 30
const LOFI_HEALTH := 0.12                      ## a level's gain, as a share of what he starts with
const LOFI_BLOW := 0.10
const SHOWN := 10.0                             ## one point of a blow as the player reads it: Lofi's first swing is 10 (the menu's page about him)

## What every level after the first adds to an enemy, kind by kind.
##   health, guard, blow so much of what it has at level 1. Guard is its hide, its furs, its armour: Lofi's blows take that much less from it, and the numbers show it
##   poise what it takes of his blows without flinching: at level 1, and what a level adds (his first light swing is 1, a slam 6: poise.gd)
const KINDS := {
	"dagger": {"health": 0.06, "guard": 0.010, "blow": 0.10, "poise": [0.0, 0.10]},      # the assassin: there is nothing to him, but his blades are poisoned (venom)
	"spearman": {"health": 0.08, "guard": 0.015, "blow": 0.11, "poise": [0.0, 0.15]},
	"wolf": {"health": 0.09, "guard": 0.015, "blow": 0.11, "poise": [0.0, 0.25]},
	"clubber": {"health": 0.10, "guard": 0.020, "blow": 0.12, "poise": [0.0, 0.30]},
	"elk": {"health": 0.10, "guard": 0.020, "blow": 0.11, "poise": [0.0, 0.0]},          # (it has ways of its own: elk.gd)
	"yeti": {"health": 0.11, "guard": 0.030, "blow": 0.13, "poise": [0.0, 0.40]},        # the two tusks: nobody hits harder
	"shield": {"health": 0.12, "guard": 0.045, "blow": 0.11, "poise": [0.5, 0.55]},      # the shield: nobody lasts longer, and his shield grows with him
	"mammoth": {"health": 0.08, "guard": 0.020, "blow": 0.10, "poise": [12.0, 2.6]},     # (what its wounds take before it rears back)
}
## Every level that one of them is above him, past the first: his blows glance off it, and its own go through his fur, so much more each time: [guard, blow]. Four levels above
## him an enemy takes nearly twice as many blows, and two or three of its own are his end; at ten one is enough. (Static only so that tests/soak_trail.gd can try others: with 1.13
## and 1.25 even a robot that sees only every third blow never fell, as long as it levelled up.)
static var GAP := Vector2(1.15, 1.33)
const OUTGROWN := 3                             ## places he has outgrown follow him, but stay so many levels behind: he is to feel that he has become stronger
## The very first enemies are weaker still, so that somebody who has never played can learn on them (23 Dec, after a first-time player's
## game). [health, blow] for enemies of level 1 and 2.
const GENTLE := {1: [0.7, 0.6], 2: [0.85, 0.8]}
const WORTH := {"wolf": 15, "fox": 20, "clubber": 20, "spearman": 20, "yeti": 30, "dagger": 40, "shield": 45, "elk": 30, "mammoth": 200}        ## mork for beating one of level 1 (24 Dec: more for each, since there are fewer of them) ...
const WORTH_MORE := 0.15                        ## ... and so much more of it with every level (not for the mammoth: there is only the one)

static var first := 1                           ## localhost/?level=9: a game begins with that level, for trying the later places out (Boot)
static var level := 1
static var learned := 0                        ## his mork


static func reset() -> void:
	level = first
	learned = 0


## What the next level takes: for the second one the three wolves in the woods, so he can take it at the camp's fire; a little more each time. Whoever beats everybody on the
## trail once and spends all of it on levels stands before the mammoth at about 15; with the vines and the tornado it is some 11 or 12.
static func needed(at := level) -> int:
	return 45 + 10 * (at - 1)


## The mork for one of them.
static func worth(kind: String, foe := 1) -> int:
	return roundi(int(WORTH.get(kind, 10)) * (1.0 + (WORTH_MORE * (foe - 1) if kind != "mammoth" else 0.0)))


static func learn(kind: String, foe := 1) -> void:
	learned += worth(kind, foe)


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


## An enemy's level: the place's own, or a little under Lofi's when he is far past that.
## The places climb from 1 in the woods to 12 under the last spire (24 Dec; the followers' camp is 11, the mammoth 15 since 25 Dec).
static func foe_level(place: int) -> int:
	return maxi(place, level - OUTGROWN)


## How many levels it is above him, those that count.
static func gap(foe: int) -> int:
	return maxi(foe - level - 1, 0)


## By how much Lofi's blows are weakened by one of this kind and level.
static func guard(kind: String, foe: int) -> float:
	return (1.0 + float(KINDS[kind]["guard"]) * (foe - 1)) * pow(GAP.x, gap(foe))


## Its health, counted in Lofi's light blows. His own blows count whole numbers (a slam is known by its 3), so his strength and its guard are both worked in here.
static func foe_health(kind: String, start: float, foe: int) -> int:
	return maxi(1, roundi(start * float(GENTLE.get(foe, [1.0, 1.0])[0]) * (1.0 + float(KINDS[kind]["health"]) * (foe - 1)) * guard(kind, foe) / lofi_blow()))


## So many times as hard as it is made it hits, and such a blow.
static func blows(kind: String, foe: int) -> float:
	return float(GENTLE.get(foe, [1.0, 1.0])[1]) * (1.0 + float(KINDS[kind]["blow"]) * (foe - 1)) * pow(GAP.y, gap(foe))


static func foe_blow(kind: String, start: float, foe: int) -> int:
	return roundi(start * blows(kind, foe))


## What it takes without flinching (poise.gd). The stronger Lofi is, the easier he throws them off.
static func poise(kind: String, foe: int) -> float:
	var p: Array = KINDS[kind]["poise"]
	return (float(p[0]) + float(p[1]) * (foe - 1)) / lofi_blow()


## And how often in a row it flinches at all before it has had enough and strikes back whatever he does (24 Dec: hammering one button beat everybody). 0 = always.
static func grit(kind: String, foe: int) -> int:
	if kind == "wolf":
		return 0 if foe < 4 else 3 if foe < 7 else 2
	return 2 if foe < 7 else 1


## The assassin's poison takes so much of his health every second: 1 at first, one more with every four levels of the assassin's.
static func venom(foe: int) -> int:
	@warning_ignore("integer_division")
	return 1 + (foe - 1) / 4


## What one point of his blow takes from this one, as the player reads it: 10 at the start, more with his level, less through a thick hide or from somebody far above him.
static func shown(e: Object = null) -> float:
	var kind: Variant = e.get("kind") if e else null
	return SHOWN * lofi_blow() / (guard(kind, int(e.get_meta("level"))) if kind is String and KINDS.has(kind) and e.has_meta("level") else 1.0)


## With every four levels he has gained the places get stronger ones (Shuffle.HANDS), and one more may be after him at once (Encounter.MOST): two steps at most.
static func more() -> int:
	@warning_ignore("integer_division")
	return clampi((level - 1) / 4, 0, 2)


## His abilities grow with him: what something of the vines or the tornado is worth at level 1 and at the top
## level, and evenly between the two. (Vines, Tornado; how long he waits for the next one: Lofi.vines_wait(), tornado_wait().)
static func grows(first: float, top: float, at := level) -> float:
	return lerpf(first, top, clampf(float(at - 1) / (TOP - 1), 0.0, 1.0))


## How sure of themselves enemies of this level are. At 0.8 they warn longer, wait longer and come one at a time; at level 3 it is the usual fight (1.0);
## from level 7 they are quicker and more of them come at once (1.4).
static func nerve(foe: float) -> float:
	return clampf(0.8 + 0.1 * (foe - 1.0), 0.8, 1.4)
