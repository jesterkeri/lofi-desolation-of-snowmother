class_name HuntPage
extends PauseMenu
## The end of a hunt (scripts/modes/hunt.gd): how long he held out, his best, and once more or back to the menu. A page in the game menu's style, like the
## fire's and the workshop's.

var run := {}
var hunt: Node


static func show_run(h: Node, r: Dictionary) -> HuntPage:
	var p := HuntPage.new()
	p.name = "HuntPage"
	p.run = r
	p.hunt = h
	PauseMenu.trading = p
	h.get_tree().root.add_child(p)
	p._show("hunt")
	return p


func tabs() -> PackedStringArray:
	return PackedStringArray(["hunt"])


func items() -> Array:
	var beaten := "You beat nobody." if int(run["kills"]) == 0 else ("You beat one of them." if int(run["kills"]) == 1 else "You beat %d of them." % run["kills"])
	var says := "%s Your best is %s." % [beaten, Hunt.clock(run["best_ms"] / 1000.0)] if not run["record"] else "%s That is your best so far." % beaten
	return [_line("Once more", "again", says, "Run again"), _line("Main menu", "leave", says, "Leave")]


func activate() -> void:
	var what := str(items()[clampi(focus, 0, 1)]["do"])
	Sound.menu("ui_choose")
	var tree := get_tree()
	var h := hunt
	close()
	if what == "again" and is_instance_valid(h):
		h.call("restart")
	else:
		TitleScreen.back_to_menu(tree)


## Nothing to go back to: the run is over.
func back() -> void:
	focus = 1


func close(resume := true) -> void:
	super.close(resume)
	queue_free()


func _draw_menu() -> void:
	super._draw_menu()
	var s := get_viewport().get_visible_rect().size
	var c := _canvas
	var at := Vector2(s.x * 0.5 + 66.0, s.y * 0.5 - 60.0)
	var badge: Texture2D = _tex["portrait_lofi"]
	var h := 190.0
	var w := h * badge.get_width() / badge.get_height()
	c.draw_texture_rect(badge, Rect2(at - Vector2(w, h) * 0.5, Vector2(w, h)), false, Color(0.72, 0.74, 0.8))
	for l: Array in [["You held out", 21, CREAM, 36.0], [Hunt.clock(run["time_ms"] / 1000.0), 58, GOLD, 90.0], ["until wave %d%s" % [run["wave"], ", a new best" if run["record"] else ""], 21, GOLD if run["record"] else CREAM, 122.0]]:
		c.draw_string(_font, Vector2(at.x - _font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[1]).x * 0.5, at.y + h * 0.5 + float(l[3])), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[1], l[2])
