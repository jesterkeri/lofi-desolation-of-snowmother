class_name FoeTags
extends CanvasLayer
## Over every enemy's head stands how strong it is, and while it fights Lofi a bar with what is left of its health. Red numbers are the map's: far
## stronger than he is. A shield that still holds has a grey bar of its own over the red one. Whom Lofi's next blow is meant for has gold corners round
## all that (Lofi.meant, soft_target.gd): they close in on it, and open again when it is somebody else's turn. One painter for all of them; it only reads
## what the enemies say about themselves: hp, max_hp, target (Lofi = it is after him), and the level that whoever made them has told: FoeTags.mark(enemy,
## level). It lies over the world and the night and under the HUD, so it is as easy to read in the dark.
##   FoeTags.put_into(room, lofi)

const PX := 186.0                              ## a metre of somebody's height on the screen, before the camera's zoom
const WIDE := 86.0                             ## the bar
const HIGH := 8.0
const SEEN := 1150.0                           ## px from Lofi: further away nothing stands over them
const LAG := 0.55                              ## how fast the pale part behind a blow catches up (whole bars a second)
const CREAM := Color("efe4cf")
const STRONG := Color("ff8f78")                ## more than two levels above him, as on the map
const INK := Color(0.055, 0.05, 0.07)
const EMPTY := Color(0.30, 0.13, 0.11)         ## the kit's health bar, empty and full (art/ui/hud/kit)
const FULL := Color(0.93, 0.38, 0.27)
const PALE := Color(1.0, 0.86, 0.74)
const SHIELD := Color(0.72, 0.76, 0.83)
const HIS := Color(0.36, 0.86, 0.56)            ## the green of Lofi's blade, for his golem
const GOLD := TitleScreen.GOLD                 ## what the menus show with it is chosen, too

var lofi: Lofi
var _canvas: Control
var _font: Font
var _know := {}                                ## enemy's id -> {"bar": how much of its bar is there, "lag", "most", "shield", "meant": how much of the corners}


static func mark(e: Node, level: int) -> void:
	e.set_meta("level", maxi(level, 1))


static func put_into(room: Node, who: Lofi) -> FoeTags:
	var t := FoeTags.new()
	t.lofi = who
	room.add_child(t)
	return t


func _init() -> void:
	name = "FoeTags"
	layer = 18


func _ready() -> void:
	_font = load(StoryHud.FONT)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_paint)
	add_child(_canvas)


## What stands over somebody now: {} = nothing, else {"level", "red", "bar": it fights him, "health": 0..1, "shield": 0..1 or -1, "at": the top of its head}.
func tag(e: Node2D) -> Dictionary:
	if not is_instance_valid(e) or not e.is_inside_tree() or not ("target" in e) or int(e.get("hp")) <= 0 or not e.is_visible_in_tree():      # (a fox is nobody's enemy)
		return {}
	var body: Variant = e.get("view")                  # the assassin between two portals, and whoever only just comes
	if body is CanvasItem and not (body as CanvasItem).visible:
		return {}
	var n: int = e.get_meta("level") if e.has_meta("level") else Growth.level
	var k: Dictionary = _know.get(e.get_instance_id(), {})
	var most := maxf(float(e.get("max_hp")) if "max_hp" in e else float(k.get("most", 1.0)), 1.0)
	var out := {"level": n, "red": n > Growth.level + 2, "bar": fights(e), "health": clampf(float(e.get("hp")) / most, 0.0, 1.0), "shield": -1.0, "at": e.global_position - Vector2(0, tall(e))}
	if e.has_method("guards") and "shield" in e and e.call("guards"):
		out["shield"] = clampf(float(e.get("shield")) / maxf(float(k.get("shield", 1.0)), 1.0), 0.0, 1.0)
	return out


## Is it after him, or in a bout with him? The mammoth has the big bar at the top of the screen, except in the hunt, where there may be several.
func fights(e: Node2D) -> bool:
	return is_instance_valid(lofi) and lofi.state != Lofi.State.DEAD and not (e is Mammoth and (e as Mammoth).land == null) and Golem.hunts(e, lofi)


## How high over its feet the number stands (px).
static func tall(e: Node2D) -> float:
	var its := e.get("view") as BeastView
	if its and its.flies > 0.0:                                          # Lofi's tornado has him
		return its.flies + 0.42 * PX
	if e is Mammoth:
		return 3.3 * PX + 14.0
	if e is DireWolf:
		return 0.72 * PX
	if "body_height" in e:
		return float(e.get("body_height")) * 0.82 * PX + 22.0
	return (1.95 if e.has_method("prick") else 1.05) * PX + 30.0          # (an elk; the sparring hunter)


func _process(delta: float) -> void:
	var still := {}
	var one := lofi.meant.foe() if is_instance_valid(lofi) else null
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		if not ("hp" in e) or not ("target" in e):
			continue
		var id := e.get_instance_id()
		var k: Dictionary = _know.get(id, {"bar": 0.0, "lag": 1.0, "most": 1.0, "shield": 1.0, "meant": 0.0})
		k["most"] = maxf(k["most"], float(e.get("hp")))
		if "shield" in e:
			k["shield"] = maxf(k["shield"], float(e.get("shield")))
		var most := maxf(float(e.get("max_hp")) if "max_hp" in e else float(k["most"]), 1.0)
		k["lag"] = maxf(move_toward(float(k["lag"]), 0.0, LAG * delta), clampf(float(e.get("hp")) / most, 0.0, 1.0))
		k["bar"] = move_toward(float(k["bar"]), 1.0 if fights(e) else 0.0, delta * 5.0)
		k["meant"] = move_toward(float(k["meant"]), 1.0 if is_same(e, one) else 0.0, delta * 7.0)
		still[id] = k
	_know = still
	_canvas.visible = not (DialogueBox.active or MammothScene.playing or TitleScreen.is_open(get_tree()) or PictureStory.is_open(get_tree()))
	if _canvas.visible and not (_know.is_empty() and _shown == 0 and Golem.one(get_tree()) == null):
		_canvas.queue_redraw()


var _shown := 0
var _golem_lag := 1.0

func _paint() -> void:
	_shown = 0
	if not is_instance_valid(lofi):
		return
	var view := get_viewport().get_canvas_transform()
	var zoom := view.get_scale().x
	var s := _canvas.size
	var size := clampf(zoom * 1.12, 0.82, 1.0) * (1.18 if TouchControls.active else 1.0)
	var hud := get_parent().get("hud") as StoryHud if "hud" in get_parent() else null
	var top := hud.boss_place() if hud else Rect2()
	for e: Node2D in get_tree().get_nodes_in_group("enemies"):
		var far := e.global_position.distance_to(lofi.global_position)
		if far > SEEN:
			continue
		var t := tag(e)
		if t.is_empty():
			continue
		var feet := view * e.global_position
		var p := view * (t["at"] as Vector2)
		if feet.x < -60.0 or feet.x > s.x + 60.0 or feet.y < 0.0 or p.y > s.y:
			continue
		p.y = maxf(p.y, 46.0)                             # (somebody very tall: it stays on the screen)
		if top.has_area() and absf(p.x - top.get_center().x) < top.size.x * 0.5 + WIDE * 0.6:
			p.y = maxf(p.y, top.end.y + 34.0 * size)       # ... and under the boss's name and bar
		_shown += 1
		var a := 1.0 - smoothstep(SEEN - 250.0, SEEN, far)
		var k: Dictionary = _know.get(e.get_instance_id(), {"bar": 0.0, "lag": 1.0, "meant": 0.0})
		var there: float = float(k["bar"]) * a
		var w := WIDE * size
		var h := HIGH * size
		var low := p.y
		if there > 0.01:
			var r := Rect2(p.x - w * 0.5, p.y - h, w, h).abs()
			_bar(r, t["health"], k["lag"], FULL, EMPTY, there)
			if float(t["shield"]) >= 0.0:
				_bar(Rect2(r.position - Vector2(0, h * 0.72 + 3.0), Vector2(w, h * 0.72)), t["shield"], t["shield"], SHIELD, Color(0.20, 0.22, 0.27), there)
				p.y -= (h * 0.72 + 3.0) * float(k["bar"])
			p.y -= (h + 6.0) * float(k["bar"])
		var fs := roundi(24.0 * size)
		var text := "Lv %d" % int(t["level"])
		var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := Vector2(p.x - tw * 0.5, p.y)
		_canvas.draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(INK, 0.92 * a))
		_canvas.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(STRONG if t["red"] else CREAM, a))
		if float(k["meant"]) > 0.0:
			var wide := lerpf(tw, maxf(tw, w), float(k["bar"]))
			_corners(Rect2(p.x - wide * 0.5, at.y - fs * 0.68, wide, low - at.y + fs * 0.68), smoothstep(0.0, 1.0, float(k["meant"])), size, a)
	_his_golem(view, size)


## What is left of Lofi's golem: the same bar, in his green. No number, he is as strong as Lofi.
func _his_golem(view: Transform2D, size: float) -> void:
	var g := Golem.one(get_tree())
	if g == null or not g.up():
		_golem_lag = 1.0
		return
	var left := float(g.hp) / maxi(g.max_hp, 1)
	_golem_lag = maxf(_golem_lag - LAG * get_process_delta_time(), left)
	var p := view * (g.global_position - Vector2(0, Golem.TALL * PX * 0.9 + 14.0))
	var s := _canvas.size
	if p.x < -80.0 or p.x > s.x + 80.0 or (view * g.global_position).y < 0.0 or p.y > s.y:
		return
	_shown += 1
	var w := WIDE * 1.35 * size
	_bar(Rect2(p.x - w * 0.5, maxf(p.y, 40.0), w, HIGH * size), left, _golem_lag, HIS, Color(0.07, 0.20, 0.14), 1.0)


## Four thin gold corners round it, with an ink edge as everything here. there: 0..1, they come in from a little further out.
func _corners(r: Rect2, there: float, size: float, a: float) -> void:
	r = r.grow_individual(8.0 * size, 6.0 * size, 8.0 * size, 6.0 * size).grow(9.0 * size * (1.0 - there))
	var long := 8.0 * size
	for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var at := r.position + r.size * c
		var line := PackedVector2Array([at + Vector2(long * (1.0 - 2.0 * c.x), 0), at, at + Vector2(0, long * (1.0 - 2.0 * c.y))])
		_canvas.draw_polyline(line, Color(INK, 0.8 * a * there), 5.0 * size, true)
		_canvas.draw_polyline(line, Color(GOLD, a * there), 2.2 * size, true)


## A small bar with an ink edge: what is left, and pale what the last blow has taken.
func _bar(r: Rect2, left: float, lag: float, full: Color, empty: Color, a: float) -> void:
	_canvas.draw_rect(r.grow(2.0), Color(INK, 0.92 * a))
	_canvas.draw_rect(r, Color(empty, a))
	if lag > left:
		_canvas.draw_rect(Rect2(r.position + Vector2(r.size.x * left, 0), Vector2(r.size.x * (lag - left), r.size.y)), Color(PALE, 0.8 * a))
	if left > 0.0:
		var f := Rect2(r.position, Vector2(maxf(r.size.x * left, 1.5), r.size.y))
		_canvas.draw_rect(f, Color(full, a))
		_canvas.draw_rect(Rect2(f.position, Vector2(f.size.x, f.size.y * 0.36)), Color(full.lightened(0.22), a))
