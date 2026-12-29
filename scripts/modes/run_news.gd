class_name RunNews
extends RefCounted
## What a run of survival tells Sui while it is played: that it begins, who has fallen in each wave, and that Lofi has. The page passes it on (web/sui_bridge.js), Sui keeps the time and adds
## up the points itself (move/sources/runs.move), and so everybody can see how a place on the leaderboard came about. The canyon and the hunt both have one.
## Nothing in the game ever waits for it, and nothing goes wrong without a connection: then this run just can't be ranked.

const KINDS: Array[String] = ["wolf", "yeti", "dagger", "shield", "clubber", "spearman", "mammoth"]      ## the order in which Sui counts them (Rules.points in the contract)

var waves := 0                                    ## so many have been told
var over := false
var _fallen: Array[int] = []                      ## in the wave that goes on: how many of each kind
var _slams := 0


func _init(mode: String) -> void:
	_new_wave()
	SuiLink.run_begins(mode, Growth.level)


## Somebody has fallen, just now.
func fell(kind: String, by_slam := false) -> void:
	_fallen[KINDS.find(kind)] += 1
	_slams += int(by_slam)


## This wave is over, `seconds` into the run.
func wave_over(seconds: float) -> void:
	_tell(seconds, false)


## Lofi has fallen.
func run_over(seconds: float) -> void:
	_tell(seconds, true)


func _tell(seconds: float, end: bool) -> void:
	if over:
		return
	waves += 1
	over = end
	SuiLink.run_wave(_fallen, _slams, roundi(seconds * 1000.0), end)
	_new_wave()


func _new_wave() -> void:
	_fallen.clear()
	_fallen.resize(KINDS.size())
	_fallen.fill(0)
	_slams = 0
