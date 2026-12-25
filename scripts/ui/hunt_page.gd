class_name HuntPage
extends PauseMenu
## The end of a hunt (scripts/modes/hunt.gd): how long he held out, his best, and once more or back to the menu. A page in the game menu's style, like the
## fire's and the workshop's. Whoever is signed in has his hunt on the leaderboard by then: it is sent by itself (SuiLink.send_hunt), and only his best one
## counts there. A guest is asked once, in a row of the list, and can play on without it.

const NO_USE := ["no_ticket", "old_ticket", "used_ticket", "bad_ticket", "bad_run", "impossible_run", "daily_limit", "month_full", "not_set_up", "off"]      ## trying again would not help

var run := {}
var hunt: Node
var place := -1                            ## on the leaderboard: -1 = not sent, 0 = sent, but it keeps only the best ones
var best := false                          ## this one is his best there
var sending := false
var error := ""                            ## why it isn't on it (SuiLink.words)


static func show_run(h: Node, r: Dictionary) -> HuntPage:
	var p := HuntPage.new()
	p.name = "HuntPage"
	p.run = r
	p.hunt = h
	PauseMenu.trading = p
	h.get_tree().root.add_child(p)
	p._show("hunt")
	if counts() and SuiLink.ranked_as() != "":
		p.send()
	return p


## Is there a leaderboard for it? Not where nobody can sign in, and not for a hunt that was begun further on to try it out (localhost/?wave=15): its clock was ahead.
static func counts() -> bool:
	return SuiLink.available() and Hunt.from_wave == 1


func tabs() -> PackedStringArray:
	return PackedStringArray(["hunt"])


func items() -> Array:
	var beaten := "You beat nobody." if int(run["kills"]) == 0 else ("You beat one of them." if int(run["kills"]) == 1 else "You beat %d of them." % run["kills"])
	var says := "%s Your best is %s." % [beaten, Hunt.clock(run["best_ms"] / 1000.0)] if not run["record"] else "%s That is your best so far." % beaten
	var out := [_line("Once more", "again", says, "Run again")]
	if counts():
		if place < 0 and not sending and not error in NO_USE:
			if error == "sign_in" or SuiLink.ranked_as() == "":
				out.append(_line("Put it on the leaderboard", "sign_in", "Sign in once, and your best hunt has its place there. It costs nothing.", "Sign in"))
			elif error != "":
				out.append(_line("Put it on the leaderboard", "send", SuiLink.words(error), "Go on" if error == "prove" else "Try again"))
		out.append(_line("See the leaderboard", "board", "Who has held out the longest.", "Look"))
	out.append(_line("Main menu", "leave", says, "Leave"))
	return out


func activate() -> void:
	var list := items()
	var what := str(list[clampi(focus, 0, list.size() - 1)]["do"])
	Sound.menu("ui_choose")
	match what:
		"send":
			send(true)
		"sign_in":
			_over_this(ScoreScreens.open_sign_in(get_tree(), true))
		"board":
			_over_this(ScoreScreens.open_board(get_tree(), "hunt"))
		_:
			var tree := get_tree()
			var h := hunt
			close()
			if what == "again" and is_instance_valid(h):
				h.call("restart")
			else:
				TitleScreen.back_to_menu(tree)


## pressed: he has asked for it just now, so his wallet may ask him something.
func send(pressed := false) -> void:
	_change(func() -> void:
		sending = true
		error = "")
	var answer := await SuiLink.send_hunt(run, pressed)
	if not is_inside_tree():
		return
	_change(func() -> void:
		sending = false
		if answer["ok"]:
			place = answer["data"]["rank"]
			best = answer["data"]["best"]
		else:
			error = answer["error"])
	if answer["ok"]:
		Sound.menu("save")


## Rows come and go with it, and the one he has chosen stays the chosen one.
func _change(what: Callable) -> void:
	var on := str(items()[clampi(focus, 0, items().size() - 1)]["do"])
	what.call()
	var list := items()
	focus = maxi(list.find_custom(func(r: Dictionary) -> bool: return r["do"] == on), 0)


## Another page lies over this one for a while. If he has signed in there, the hunt goes on its way.
func _over_this(other: ScoreScreens) -> void:
	visible = false
	other.closed.connect(func() -> void:
		visible = true
		get_tree().paused = true
		if place < 0 and not sending and not error in NO_USE and SuiLink.ranked_as() != "":
			send(true))


## Nothing to go back to: the run is over.
func back() -> void:
	focus = items().size() - 1


func close(resume := true) -> void:
	super.close(resume)
	queue_free()


## What has become of it on the leaderboard: [words, colour].
func about() -> Array:
	if sending:
		return ["Sending it to the leaderboard" + ".".repeat(1 + int(Time.get_ticks_msec() / 500.0) % 3), CREAM]
	if place > 0:
		return ["Number %d on the leaderboard" % place if best else "Your best hunt is number %d on the leaderboard" % place, GOLD]
	if place == 0:
		return ["The leaderboard keeps the %d best. This one was not long enough yet." % SuiLink.HUNTS_KEPT, CREAM]
	return [SuiLink.words(error) if error != "" else "", CREAM]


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
	var say := about()
	if say[0] != "":
		var wide := 330.0
		c.draw_multiline_string(_font, Vector2(at.x - wide * 0.5, at.y + h * 0.5 + 152.0), say[0], HORIZONTAL_ALIGNMENT_CENTER, wide, 19, 3, say[1])
