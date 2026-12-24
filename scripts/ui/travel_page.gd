class_name TravelPage
extends PauseMenu
## Where Lofi can go from here: from a burning fire to every other fire he has lit, from a rune stone to every other stone he has woken. The game menu's
## page, like the fire's (FirePage). Story says what the places are (other_fires, other_stones).
##   TravelPage.choose(story, places, back) places: [{"name", "where", "text", "off", "go": Callable}], back: the page before, if any

var places: Array = []
var before := Callable()


static func choose(s: Story, list: Array, back_to := Callable()) -> TravelPage:
	var p := TravelPage.new()
	p.name = "TravelPage"
	p.places = list
	p.before = back_to
	PauseMenu.trading = p
	s.get_tree().root.add_child(p)
	p._show("travel")
	return p


func tabs() -> PackedStringArray:
	return PackedStringArray(["travel"])


func items() -> Array:
	var out := []
	for p: Dictionary in places:
		var row := _line(str(p["name"]), "go", str(p["text"]), "Travel")
		row["keys"] = ["~" + str(p["where"])] if str(p.get("where", "")) != "" else []
		row["off"] = p.get("off", false)
		out.append(row)
	return out


func activate() -> void:
	if focus < 0 or focus >= places.size() or places[focus].get("off", false):
		return
	Sound.menu("ui_choose")
	var go: Callable = places[focus]["go"]
	close()
	go.call()


func back() -> void:
	close()
	if before.is_valid():
		before.call()


func close(resume := true) -> void:
	super.close(resume)
	queue_free()
