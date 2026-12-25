class_name SavesPage
extends PauseMenu
## He has played on two devices, and neither game has grown out of the other: which one shall count (SaveLink)? It comes up over the main menu, once
## each time that opens. The one he doesn't take is put aside, in his browser and on our server. A page in the game menu's style, like the fire's.
##   SavesPage.ask(tree, SaveLink.offer(), func(p: Dictionary) -> String..., func() -> void...)

var two := {}                                  ## as SaveLink.offer() gives it
var where := Callable()                        ## says the name of the place where a saved game goes on
var after := Callable()                        ## when he has chosen


static func ask(tree: SceneTree, offer: Dictionary, name_of: Callable, then: Callable) -> SavesPage:
	var p := SavesPage.new()
	p.name = "SavesPage"
	p.two = offer
	p.where = name_of
	p.after = then
	PauseMenu.trading = p
	tree.root.add_child(p)
	p._show("saves")
	return p


func tabs() -> PackedStringArray:
	return PackedStringArray(["saves"])


## The one he played last stands first.
func items() -> Array:
	var rows := [_game("This device", "here"), _game("Your profile" if two.get("profile") == true else "Saved online", "there")]
	if _ago("there") < _ago("here"):
		rows.reverse()
	rows.append(_line("Decide later", "later", "Nothing changes for now. The game on this device stays as it is, and you are asked again.", "Later"))
	if _sure and focus < rows.size() and rows[focus]["ask"] != "":
		rows[focus]["name"] = rows[focus]["ask"]
	return rows


func _game(name: String, which: String) -> Dictionary:
	var d := Progress.read(str(((two.get(which, {}) as Dictionary).get("all", {}) as Dictionary).get("game", "")))
	var place: String = where.call(d) if where.is_valid() else ""
	var out := _line(name, which, "%s%d mork. Played %s. The other game is put aside, not deleted." % [place + ". " if place != "" else "", maxi(int(d.get("learned", 0)), 0), ago(_ago(which))],
		"Go on with this one", "This one?  Press once more")
	out["keys"] = ["~Level %d" % clampi(int(d.get("level", 1)), 1, Growth.TOP)]
	return out


func _ago(which: String) -> float:
	return maxf(float((two.get(which, {}) as Dictionary).get("ago", 0.0)), 0.0)


static func ago(ms: float) -> String:
	var m := ms / 60000.0
	if m < 2.0:
		return "just now"
	if m < 60.0:
		return "%d minutes ago" % int(m)
	if m < 120.0:
		return "an hour ago"
	if m < 60.0 * 24:
		return "%d hours ago" % int(m / 60.0)
	var days := int(m / 60.0 / 24.0)
	return "yesterday" if days == 1 else ("%d days ago" % days if days < 4000 else "some time ago")


func activate() -> void:
	var list := items()
	focus = clampi(focus, 0, list.size() - 1)
	var what := str(list[focus]["do"])
	Sound.menu("ui_choose")
	if what != "later" and not _sure:
		_sure = true
		return
	var then := after
	close()
	if what != "later":
		SaveLink.choose(what == "there")
		Sound.menu("save")
	if then.is_valid():
		then.call()


func _draw_menu() -> void:
	super._draw_menu()
	var at := block_top(get_viewport().get_visible_rect().size) + 78.0 + items().size() * ROW_H + 18.0
	_canvas.draw_multiline_string(_font, Vector2(97, at), "You have played on two devices.\nWhich game do you want to go on with?", HORIZONTAL_ALIGNMENT_LEFT, 400, 19, 3, Color(CREAM, 0.75))


func close(resume := true) -> void:
	super.close(resume)
	queue_free()
