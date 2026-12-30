class_name FirePage
extends PauseMenu
## What Lofi can do at a burning fire: rest, spend his mork on a level, or travel to another fire he has lit (TravelPage). The game menu's page, like the
## round yeti's (TradePage).
##   FirePage.sit(story, fire)

var story: Story
var fire: SaveFire


static func sit(s: Story, f: SaveFire) -> FirePage:
	var p := FirePage.new()
	p.name = "FirePage"
	p.story = s
	p.fire = f
	PauseMenu.trading = p
	s.get_tree().root.add_child(p)
	p._show("fire")
	return p


func tabs() -> PackedStringArray:
	return PackedStringArray(["fire"])


func items() -> Array:
	var rest := _line("Rest", "rest", "At least six hours go by. You are whole again, your flasks are full and the game is saved. Everyone you have beaten is back.", "Rest")
	var up := _line("Level up", "level", "", "Spend %d mork" % Growth.needed())
	var go := _line("Travel", "travel", "To another fire you have lit. Everyone you have beaten is back.", "Choose a fire")
	if story.other_fires(fire).is_empty():
		go["text"] = "Light more fires on your way. Then you can travel from one to the other."
		go["off"] = true
	if Growth.level >= Growth.TOP:
		up["text"] = "You are level %d. There is nobody stronger." % Growth.level
		up["off"] = true
		return [rest, up, go]
	up["keys"] = ["~%d mork" % Growth.needed()]
	var full: int = story.lofi.tuning.max_hp
	var now := Growth.lofi_health(full)
	Growth.level += 1
	var then := Growth.lofi_health(full)
	Growth.level -= 1
	up["text"] = "From level %d to level %d: health %d instead of %d, and harder blows. " % [Growth.level, Growth.level + 1, then, now] + _abilities()
	up["text"] += "You have %d mork." % Growth.learned if Growth.ready() else "You have %d of the %d mork. Everyone you beat gives you some." % [Growth.learned, Growth.needed()]
	up["text"] += " When you level up, everyone you have beaten is back."
	up["off"] = not Growth.ready()
	return [rest, up, go]


## What the next level does for those he has bought.
func _abilities() -> String:
	var out := ""
	var next := Growth.level + 1
	if Vines.known():
		out += "Vines hold %s seconds, ready after %s. " % [secs(Vines.holds(next)), secs(story.lofi.vines_wait(next))]
	if Tornado.known():
		out += "The tornado lasts %s seconds, ready after %s. " % [secs(Tornado.lasts(next)), secs(story.lofi.tornado_wait(next))]
	if Golem.known():
		out += "The golem has %d health, and the next one comes after %s seconds. " % [Golem.health(roundi(story.lofi.tuning.max_hp * (1.0 + Growth.LOFI_HEALTH * Growth.level))), secs(story.lofi.golem_wait(next))]
	return out


func activate() -> void:
	var list := items()
	if focus < 0 or focus >= list.size() or list[focus].get("off", false):
		return
	if str(list[focus]["do"]) == "rest":
		var s := story
		var f := fire
		close()
		s.rest(f)
		return
	if str(list[focus]["do"]) == "travel":
		var s := story
		var f := fire
		Sound.menu("ui_choose")
		close()
		TravelPage.choose(s, s.other_fires(f), func() -> void: FirePage.sit(s, f))
		return
	if Growth.level_up():
		Sound.menu("level_up")
		story.grow()
		story.lofi.heal(story.lofi.max_hp)
		story.lofi.fill_flasks()
		story.everyone_back()
		story.save_here()
		if story.room.hud:
			story.room.hud.pickup("Level %d" % Growth.level)


func close(resume := true) -> void:
	super.close(resume)
	queue_free()
