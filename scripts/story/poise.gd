class_name Poise
extends RefCounted
## How steady somebody stands. Every blow of Lofi's goes into it; as long as it holds, whoever is hit feels
## the blow but goes on with what he is doing. When it has had enough he flinches, and it is whole again. `most` = so many points it holds: Growth.poise, more with every
## level, and not the same for every kind. At 0 every blow makes him flinch.

const CALM := 90                                ## steps without a blow until it is whole again by itself (a second and a half)
const HEAVY := 2.0                              ## a slam weighs twice what it takes off his health

var most := 0.0
var _taken := 0.0
var _at := -CALM


## A blow of so many points. True: that was too much, he flinches (whoever then really does says so: rest()).
func gives(points: int) -> bool:
	var now := Engine.get_physics_frames()
	if now - _at > CALM:
		_taken = 0.0
	_at = now
	_taken += points * (HEAVY if points >= 3 else 1.0)
	return _taken > most


func rest() -> void:
	_taken = 0.0
