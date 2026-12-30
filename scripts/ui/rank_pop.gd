class_name RankPop
extends CanvasLayer
## A run has just got its place on the leaderboard: this springs up over the last card, the canyon's (ScoreScreens) and the hunt's (HuntPage), with his picture, the place and what he
## did, and a chime.
##   It goes by itself after a few seconds, or as soon as he goes on. It takes no key, no click and no tap: whatever he was about to press still works.
##   Drawn from the HUD kit, like the cards: the slanted plate with the gold rim, the diamonds, Crimson Pro.

const COMES := 0.36                                ## seconds until it stands
const STAYS := 5.0                                 ## until it goes
const GOES := 0.4
const HIGH := 114.0                                ## the plate; it is as wide as its words need
const TOP := 72.0                                  ## px from the top edge (the screen is 720 high): both cards have that strip free
const FACE := 130.0                                ## his picture sits on the plate's left end and is bigger than it
const INDENT := FACE * 0.5 + 26.0                  ## where the words begin
const UNDER_FACE := Color("15191c")                ## the plate's own dark, so that its rim doesn't show between the picture and its ring
const SPARKS := 14

static var _now: RankPop                           ## the one that shows

var place := 0
var what := ""                                     ## "Jester, 3,550 points"
var _t := 0.0
var _wide := 0.0
var _canvas: Control
var _font: Font
var _tex := {}
var _sparks: Array = []                            ## of each: [direction, how far, how big, when]


## place = 1, 2, 3 ...; did = "3,550 points" or "8:50".
static func show_place(tree: SceneTree, at: int, did: String) -> RankPop:
	if is_instance_valid(_now):
		_now.queue_free()
	var p := RankPop.new()
	p.place = at
	p.what = "%s, %s" % [SuiLink.me["name"] if SuiLink.known() and SuiLink.me["name"] != "" else SuiLink.short_address(), did]
	_now = p
	tree.root.add_child(p)
	Sound.menu("level_up")
	return p


## The one that shows, or null.
static func showing() -> RankPop:
	return _now if is_instance_valid(_now) and not _now.is_queued_for_deletion() else null


## He goes on to something else: it makes way.
static func away() -> void:
	if showing() and _now._t < COMES + STAYS:
		_now._t = COMES + STAYS


func _init() -> void:
	name = "RankPop"
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_font = load(StoryHud.FONT)
	_tex["faces"] = load("res://art/ui/faces/faces.png")
	for n: String in ["plate_cap_l", "plate_mid", "plate_cap_r", "bullet"]:
		_tex[n] = load(StoryHud.KIT + n + ".png")
	for l: Array in _lines():
		_wide = maxf(_wide, _font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[1]).x)
	_wide = clampf(INDENT + _wide + 74.0, 360.0, 620.0)
	for i in SPARKS:
		var a := TAU * (i + randf_range(-0.3, 0.3)) / SPARKS
		_sparks.append([Vector2.from_angle(a), randf_range(46.0, 120.0), randf_range(7.0, 14.0), randf_range(0.0, 0.12)])
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_canvas.draw.connect(_draw_it)
	add_child(_canvas)


func _process(delta: float) -> void:
	_t += delta / maxf(Engine.time_scale, 0.01)        # (the world may still stand in slow motion behind the card)
	if not get_tree().paused:                          # the next run has begun
		away()
	if _t > COMES + STAYS + GOES:
		queue_free()
	_canvas.queue_redraw()


## [words, size, colour, how far down]
func _lines() -> Array:
	return [["You are on the leaderboard", 19, Color(PauseMenu.CREAM, 0.8), 30.0], ["Number %d" % place, 42, PauseMenu.GOLD, 70.0], [what, 20, PauseMenu.CREAM, 97.0]]


## 0 to 1 and a little beyond: it comes with a spring.
static func spring(x: float) -> float:
	x = clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + x * x * (2.7 * x + 1.7)


func _draw_it() -> void:
	var s := _canvas.get_viewport_rect().size
	var going := clampf((_t - COMES - STAYS) / GOES, 0.0, 1.0)
	var a := clampf(_t / (COMES * 0.5), 0.0, 1.0) * (1.0 - going)
	var big := lerpf(0.72, 1.0, spring(_t / COMES)) * (1.0 - 0.04 * going)
	var mid := Vector2(s.x * 0.5 + FACE * 0.22, TOP + HIGH * 0.5 - 14.0 * going)
	_canvas.draw_set_transform(mid, 0.0, Vector2(big, big))
	var r := Rect2(Vector2(_wide, HIGH) * -0.5, Vector2(_wide, HIGH))
	var face := Vector2(r.position.x + 8.0, 0.0)
	# the diamonds fly out from behind his picture
	for k: Array in _sparks:
		var x := clampf((_t - COMES * 0.45 - float(k[3])) / 0.75, 0.0, 1.0)
		if x <= 0.0 or x >= 1.0:
			continue
		var far := FACE * 0.42 + float(k[1]) * (1.0 - pow(1.0 - x, 3.0))
		var d := float(k[2]) * (1.0 - x * 0.6)
		_canvas.draw_texture_rect(_tex["bullet"], Rect2(face + (k[0] as Vector2) * far - Vector2(d, d) * 0.5, Vector2(d, d)), false, Color(1, 1, 1, a * (1.0 - x)))
	TitleScreen.draw_plate(_canvas, _tex["plate_cap_l"], _tex["plate_mid"], _tex["plate_cap_r"], r.grow(2.5), Color(PauseMenu.GOLD, a))
	TitleScreen.draw_plate(_canvas, _tex["plate_cap_l"], _tex["plate_mid"], _tex["plate_cap_r"], r, Color(1, 1, 1, a))
	_gleam(r, a)
	_canvas.draw_circle(face, FACE * 0.485, Color(UNDER_FACE, a), true, -1.0, true)
	_picture(Rect2(face - Vector2(FACE, FACE) * 0.5, Vector2(FACE, FACE)), a)
	for l: Array in _lines():
		_canvas.draw_string(_font, r.position + Vector2(INDENT, l[3]), l[0], HORIZONTAL_ALIGNMENT_LEFT, _wide - INDENT - 40.0, l[1], (l[2] as Color) * Color(1, 1, 1, a))
	_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## One strip of light runs over the plate as it lands, slanted like its ends.
func _gleam(r: Rect2, a: float) -> void:
	var x := (_t - COMES * 0.8) / 0.55
	if x <= 0.0 or x >= 1.0:
		return
	const WIDE := 74.0
	var slant := r.size.y * 0.3
	var from := r.position.x + slant + 14.0
	var to := r.end.x - slant - 14.0 - WIDE
	var at := lerpf(from, to, x)
	var none := Color(1, 1, 1, 0.0)
	var light := Color(1, 1, 1, 0.2 * a * sin(PI * x))
	var y0 := r.position.y + 3.0
	var y1 := r.end.y - 3.0
	_canvas.draw_polygon(PackedVector2Array([Vector2(at + slant, y0), Vector2(at + slant + WIDE * 0.5, y0), Vector2(at + WIDE * 0.5, y1), Vector2(at, y1)]), PackedColorArray([none, light, light, none]))
	_canvas.draw_polygon(PackedVector2Array([Vector2(at + slant + WIDE * 0.5, y0), Vector2(at + slant + WIDE, y0), Vector2(at + WIDE, y1), Vector2(at + WIDE * 0.5, y1)]), PackedColorArray([light, none, none, light]))


## As on the leaderboard: one of the fifteen faces, or his own Mystic Yeti once its picture is there.
func _picture(r: Rect2, a: float) -> void:
	var own := YetiFaces.of(SuiLink.me["yeti"] if SuiLink.known() else "")
	if own:
		_canvas.draw_texture_rect(own, r, false, Color(1, 1, 1, a))
		return
	var face: int = SuiLink.me["face"] if SuiLink.known() else SuiLink._face(-1, SuiLink.address())
	var size: float = _tex["faces"].get_width() / 4.0
	@warning_ignore("integer_division")
	_canvas.draw_texture_rect_region(_tex["faces"], r, Rect2((face % 4) * size, (face / 4) * size, size, size), Color(1, 1, 1, a))

