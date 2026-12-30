class_name StoryHud
extends CanvasLayer
## The HUD, built from the director's HUD kit (18 Dec: art_3d/hud/kit/snowmother_hud_atlas.png, cut into art/ui/hud/kit/)
## and laid out after his two approved designs (art_3d/hud/hud_design_desktop_v1.webp, hud_design_phone_v1.webp).
##   Desktop: round ink minimap top left with the objective plate under it, the area plate top right, Lofi's badge
##   portrait bottom left with the segmented health bar (5 slots) and stamina bar (4 slots), the flash step and attack
##   buttons bottom right with their key tags. The tags follow the controls in use (InputDevice, 20 Dec): mouse = the
##   kit's mouse with the RIGHT button lit (mirrored; the kit lights the left one, which read as "move") and the space
##   bar; keyboard only = J and the space bar (K if he flashes with K); controller = X and A; phone = no tags.
##   Phone: badge and bars top left, minimap top right with the two plates under it; the touch controls (thumbstick,
##   attack / flash / sprint / talk) draw the kit's buttons themselves (TouchControls).
## Live since 18 Dec. Levels switch it on through Room.hud_area;
## `live` also gives the touch controls the kit's look.
## Text: Crimson Pro (OFL), close to the design's old-style serif.

signal retry

static var live := true                                    ## the kit's look (also on the touch controls)
const KIT := "res://art/ui/hud/kit/"
const FONT := "res://art/fonts/CrimsonPro-SemiBold.ttf"
const CREAM := Color("efe4cf")
const EMPTY := Color(1.9, 0.62, 0.5)                       ## ... and over the blue of his stamina when there is not enough of it
const VENOM := Color(0.62, 0.9, 3.2)                       ## laid over the red of his health bar it makes the violet of the assassin's poison
const FRESH := Color(0.55, 1.0, 0.70)                        ## points that have just come in (the lights that brought them are green)
const FLOW := preload("res://scripts/fx/points_flow.gd")
const INK := Color("1c1e22")
const GREEN := Color("4fd688")
const ICE := Color("7fe3f0")
## slot edges inside the bar art (measured from the kit): 5 health slots, 4 flash slots
const HEALTH_SLOTS := [5.0, 281.0, 552.0, 818.0, 1083.0, 1350.0]
const HEALTH_ART := Vector2(1355, 106)
const FLASH_SLOTS := [4.0, 212.0, 416.0, 621.0, 825.0]
const FLASH_ART := Vector2(831, 64)

var lofi: Lofi
var phone := false
var area := ""
var objective := ""
var map_texture: Texture2D
var map_rect := Rect2()
var map_marks: Array[Dictionary] = []
var minimap_reach := 650.0
var teammates: Array[Dictionary] = []
var show_points := false                                   ## his mork under the bars (the story; survival has its score)
var aside := false                                         ## a scene plays (MammothScene): the HUD is gone meanwhile
var boss := ""                                             ## the boss's name while Lofi fights it: its health shows at the top
var boss_health := 1.0
var _boss_lag := 1.0
var _boss_there := 0.0
var _boss_name := ""
var _counted := 0.0                                        ## they run up to the new number, as the green lights reach him (points_flow.gd)
var _gain := 0.0                                           ## what has just come in: "+10" beside the number
var _gain_t := 0.0
var _pulse := 0.0
var _went_in := 0
var _had := 0.0

var _tex := {}
var _font: Font
const HERE := Color(0.62, 1.0, 0.74)                       ## Lofi's golem is there: its button is as green as he glows

var _root: Control
var _canvas: Control                                       ## draws every piece (one _draw, laid out per frame)
var _map: ColorRect
var _feed: Array[Dictionary] = []                          ## {"text", "t"}
var _lag := 1.0
var _laid_out := Vector3(-1, -1, -1)
var _L := {}                                               ## the current layout: name -> Rect2


func _init() -> void:
	layer = 20
	name = "StoryHud"
	process_mode = Node.PROCESS_MODE_ALWAYS    # fades out while the (pausing) menu is open


func _ready() -> void:
	for n in ["portrait_lofi", "portrait_frame", "ring_bone", "ring_thin", "button", "button_attack", "button_pressed",
			"bullet", "plate_cap_l", "plate_mid", "plate_cap_r", "track_health", "fill_health", "track_flash", "fill_flash",
			"icon_slash", "icon_dash", "icon_roll", "icon_flask", "icon_space", "icon_mouse_right"]:
		_tex[n] = load(KIT + n + ".png")
	if ResourceLoader.exists(KIT + "icon_vine.png"):
		_tex["icon_vine"] = load(KIT + "icon_vine.png")
	_tex["icon_tornado"] = load(KIT + "icon_tornado.png")
	_tex["icon_golem"] = load(KIT + "icon_golem.png")
	_font = load(FONT)
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # the kit is drawn large and shown small
	add_child(_root)
	_map = ColorRect.new()
	_map.name = "Minimap"
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/fx/minimap.gdshader")
	mat.set_shader_parameter("ink", 1.0)
	_map.material = mat
	_map.visible = false
	_root.add_child(_map)
	_canvas = Control.new()
	_canvas.name = "Pieces"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	_root.add_child(_canvas)


func bind(who: Lofi) -> void:
	lofi = who
	if not who.poisoned.is_connected(_on_poisoned):
		who.poisoned.connect(_on_poisoned)
		who.out_of_breath.connect(func() -> void:
			if not Progress.met.has("winded"):
				Progress.met["winded"] = true
				pickup("Out of stamina. Run for a moment and it comes back"))


## The first time he hears what it is.
func _on_poisoned() -> void:
	if not Progress.met.has("poison"):
		Progress.met["poison"] = true
		pickup("Poisoned! A flask washes it out" if lofi.flasks > 0 else "Poisoned! It wears off after a while")


func set_objective(text: String) -> void:
	objective = text


func set_area(text: String) -> void:
	area = text


func set_map(tex: Texture2D, rect: Rect2, marks: Array[Dictionary] = []) -> void:
	map_texture = tex
	map_rect = rect
	map_marks = marks
	(_map.material as ShaderMaterial).set_shader_parameter("map_tex", tex)
	_map.visible = tex != null


func pickup(text: String) -> void:
	_feed.append({"text": text, "t": 3.6})
	while _feed.size() > 3:
		_feed.pop_front()


func set_teammates(list: Array[Dictionary]) -> void:
	teammates = list


func _process(delta: float) -> void:
	phone = TouchControls.active
	var s := get_viewport().get_visible_rect().size
	var key := Vector3(s.x, s.y, 1.0 if phone else 0.0)
	if key != _laid_out:
		_layout(s)
		_laid_out = key
	var away := aside or DialogueBox.active or PauseMenu.is_open()  # steps aside for talks and the menu
	_root.modulate.a = move_toward(_root.modulate.a, 0.0 if away else 1.0, delta * (8.0 if PauseMenu.is_open() else 4.0))
	for f in _feed:
		f["t"] -= delta
	_feed = _feed.filter(func(f): return f["t"] > 0.0)
	_boss_there = move_toward(_boss_there, 1.0 if boss != "" else 0.0, delta * 1.6)
	_boss_name = boss if boss != "" else _boss_name
	_boss_lag = maxf(move_toward(_boss_lag, boss_health, delta * 0.35), boss_health)
	if lofi:
		var hp := float(lofi.hp) / float(maxi(lofi.max_hp, 1))
		_lag = move_toward(_lag, hp, delta * (0.0 if _lag - hp < 0.001 else 0.6))
		if _lag < hp:
			_lag = hp
		if _map.visible:
			var m := _map.material as ShaderMaterial
			m.set_shader_parameter("centre", (lofi.global_position - map_rect.position) / map_rect.size)
			m.set_shader_parameter("span", Vector2(minimap_reach * 2.0, minimap_reach * 2.0) / map_rect.size)
	_still += 1
	var now := _on_it()
	if now != _was_on_it or _still > 20 or not _feed.is_empty() or _pulse > 0.0 or _gain_t > 0.0 or FLOW.coming > 0.0 or FLOW.arrived != _went_in or roundi(_counted) != Growth.learned:
		_was_on_it = now
		_still = 0
		_canvas.queue_redraw()


## Everything that can be seen on it, as one number. (Painting it anew costs a slow phone two milliseconds; most of the time nothing changes.)
var _was_on_it := 0
var _still := 0

func _on_it() -> int:
	var all := [_laid_out, objective, area, boss, snappedf(boss_health, 0.002), snappedf(_boss_lag, 0.002), snappedf(_boss_there, 0.02), show_points, Growth.learned, Growth.level,
		InputDevice.scheme(), InputDevice.has_roll(), key_tag("attack"), key_tag("flash"), key_tag("roll")]
	if lofi:
		all.append_array([lofi.hp, lofi.max_hp, snappedf(_lag, 0.003), roundi(lofi.aim.angle() * 20.0), roundi(lofi._flash_cooldown * 40.0), roundi(lofi.stamina * 2.0), lofi.winded, lofi.refused > 0.0, lofi.knows_vines(), roundi(lofi.vines_ready() * 60.0), lofi.knows_tornado(), roundi(lofi.tornado_ready() * 60.0), lofi.knows_golem(), roundi(lofi.golem_ready() * 60.0), Golem.one(get_tree()) != null, roundi(lofi.golem_share() * 60.0), lofi.flasks, Lofi.flasks_full, lofi.is_poisoned()])
		if not map_marks.is_empty():
			all.append((lofi.global_position / 12.0).round())
	return hash(all)


## Positions and sizes from the two designs (measured on their 1920 x 1080 pictures, here on the game's 720-high screen).
func _layout(s: Vector2) -> void:
	var L := {}
	if not phone:
		L["map"] = Rect2(30, 26, 134, 134)
		L["objective"] = Rect2(26, 168, 190, 27)
		L["area"] = Rect2(s.x - 26 - 190, 26, 190, 28)
		L["portrait"] = Rect2(26, s.y - 26 - 107, 94, 107)
		L["health"] = Rect2(134, s.y - 116, 224, 17)
		L["flash"] = Rect2(134, s.y - 92, 122, 9)
		L["points"] = Rect2(134, s.y - 78, 200, 26)
		L["dash"] = Rect2(s.x - 190, s.y - 100, 58, 58)
		L["roll"] = Rect2(s.x - 262, s.y - 100, 58, 58)
		L["vine"] = Rect2(s.x - 334, s.y - 100, 58, 58)
		L["flask"] = Rect2(s.x - 406, s.y - 100, 58, 58)
		L["tornado"] = Rect2(s.x - 478, s.y - 100, 58, 58)
		L["golem"] = Rect2(s.x - 550, s.y - 100, 58, 58)
		L["attack"] = Rect2(s.x - 106, s.y - 120, 78, 78)
		L["feed"] = Rect2(s.x - 26 - 190, s.y * 0.38, 190, 26)
		L["boss"] = Rect2((s.x - 520) * 0.5, 62, 520, 22)
	else:
		L["portrait"] = Rect2(22, 20, 80, 91)
		L["health"] = Rect2(114, 44, 170, 15)
		L["flash"] = Rect2(114, 64, 112, 8)
		L["points"] = Rect2(114, 77, 200, 26)
		L["map"] = phone_map(s)
		L["objective"] = Rect2(s.x - 22 - 190, 140, 190, 25)
		L["area"] = Rect2(s.x - 22 - 190, 170, 190, 25)
		L["feed"] = Rect2(22, 126, 190, 24)
		var room := s.x - 300.0 - 190.0                     # between his own bars and the map
		L["boss"] = Rect2(300.0 + maxf(room - 460.0, 0.0) * 0.5, 50, minf(room, 460.0), 19)
	_L = L
	var r: Rect2 = L["map"]
	_map.position = r.position + r.size * 0.06
	_map.size = r.size * 0.88


## Where a phone has the small map (a tap on it opens the big one: TouchControls).
static func phone_map(s: Vector2) -> Rect2:
	return Rect2(s.x - 22 - 112, 18, 112, 112)


func _draw_all() -> void:
	if _L.is_empty():
		return                                                # (the first draw can come before the first layout)
	var c := _canvas
	# minimap: the ink map is the ColorRect under this; here its ring and the marks
	var mr: Rect2 = _L.get("map", Rect2())
	if _map.visible and lofi:
		var centre := mr.position + mr.size * 0.5
		var rad := mr.size.x * 0.44
		var k := rad / minimap_reach
		for mk in map_marks:
			var p: Vector2 = centre + (Vector2(mk["at"]) - lofi.global_position) * k
			if p.distance_to(centre) < rad - 6.0:
				c.draw_circle(p, 3.5, Color("f2a65a"))
		var a := lofi.aim.angle()
		c.draw_colored_polygon(PackedVector2Array([centre + Vector2(7, 0).rotated(a), centre + Vector2(-5, 4.5).rotated(a),
			centre + Vector2(-5, -4.5).rotated(a)]), CREAM)
		c.draw_texture_rect(_tex["ring_bone"], mr, false)
	# plates with words
	if objective != "":
		_plate(_wide_enough(_L["objective"], objective, true), objective, true)
	if area != "":
		_plate(_wide_enough(_L["area"], area, false), area, false)
	var fr: Rect2 = _L["feed"]
	for f in _feed:
		var col := Color(1, 1, 1, clampf(f["t"] / 0.6, 0.0, 1.0))
		_plate(_wide_enough(fr, f["text"], false), f["text"], false, col)
		fr.position.y += fr.size.y + 6
	# Lofi: badge, health (5 slots), stamina (4 slots)
	c.draw_texture_rect(_tex["portrait_lofi"], _L["portrait"], false)
	var hp := 1.0
	var stamina := 1.0
	var dash := 1.0
	var roll := 1.0
	if lofi:
		hp = float(lofi.hp) / float(maxi(lofi.max_hp, 1))
		stamina = lofi.stamina / lofi.tuning.stamina
		dash = minf(1.0 - clampf(lofi._flash_cooldown / maxf(lofi.tuning.flash_step_cooldown, 0.01), 0.0, 1.0), minf(lofi.stamina / lofi.tuning.flash_stamina, 1.0))
		roll = minf(lofi.stamina / lofi.tuning.roll_stamina, 1.0)
	_bar(_L["health"], _tex["track_health"], HEALTH_ART, HEALTH_SLOTS, _tex["fill_health"], hp, _lag, 1.0, VENOM if lofi and lofi.is_poisoned() else Color.WHITE)
	_bar(_L["flash"], _tex["track_flash"], FLASH_ART, FLASH_SLOTS, _tex["fill_flash"], stamina, stamina, 1.0, EMPTY if lofi and (lofi.winded or lofi.refused > 0.0) else Color.WHITE)
	if show_points:
		_points(_L["points"])
	if _boss_there > 0.0:
		_boss(_L["boss"])
	# desktop buttons (on phones the touch controls draw them)
	if not phone:
		var places: Array = [_L["vine"], _L["flask"], _L["tornado"], _L["golem"]]      # what he has bought, one beside the other, and his flasks after that
		if lofi and lofi.knows_vines():
			_button(places.pop_front(), _tex["button"], _tex.get("icon_vine", _tex["bullet"]), lofi.vines_ready(), key_tag("vine"))
		if lofi and lofi.knows_tornado():
			_button(places.pop_front(), _tex["button"], _tex["icon_tornado"], lofi.tornado_ready(), key_tag("tornado"))
		if lofi and lofi.knows_golem():                                 # (green while he is there)
			_button(places.pop_front(), _tex["button"], _tex["icon_golem"], lofi.golem_ready(), key_tag("golem"), HERE if Golem.one(get_tree()) else Color.WHITE, lofi.golem_share() if lofi.golem_about() else -1.0)
		if lofi and Lofi.flasks_full > 0:
			_button(places[0], _tex["button"], _tex["icon_flask"], 1.0 if lofi.flasks > 0 else 0.0, key_tag("flask"))
			draw_count(c, _font, places[0], lofi.flasks)
		if InputDevice.has_roll():
			_button(_L["roll"], _tex["button"], _tex["icon_roll"], roll, key_tag("roll"))
		_button(_L["dash"], _tex["button"], _tex["icon_dash"], dash, key_tag("flash"))
		_button(_L["attack"], _tex["button_attack"], _tex["icon_slash"], 1.0, key_tag("attack"))


## Where the boss's name and bar lie just now, so that nobody else draws there (FoeTags). Without area = there is no boss.
func boss_place() -> Rect2:
	return (_L["boss"] as Rect2).grow_individual(12.0, 36.0, 12.0, 8.0) if _boss_there > 0.0 and _L.has("boss") else Rect2()


## The boss at the top of the screen: its name over the same bar as Lofi's, only wider.
func _boss(r: Rect2) -> void:
	var c := _canvas
	c.draw_set_transform(Vector2(0, (1.0 - _boss_there) * -18.0))
	var fs := 25 if not phone else 21
	var w := _font.get_string_size(_boss_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := Vector2(r.get_center().x - w * 0.5, r.position.y - 9.0)
	c.draw_string_outline(_font, p, _boss_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0.03, 0.05, 0.09, 0.75 * _boss_there))
	c.draw_string(_font, p, _boss_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(CREAM, _boss_there))
	_bar(r, _tex["track_health"], HEALTH_ART, HEALTH_SLOTS, _tex["fill_health"], boss_health, _boss_lag, _boss_there)
	c.draw_set_transform(Vector2.ZERO)


## His mork and how much the next level costs (Growth); gold as soon as he has enough.
func _points(r: Rect2) -> void:
	var c := _canvas
	var has := float(Growth.learned) - FLOW.coming             # (what still flies is not his yet)
	_counted = move_toward(_counted, has, maxf(absf(has - _counted) * 0.12, 0.35))
	if FLOW.arrived != _went_in:
		_went_in = FLOW.arrived
		_pulse = 1.0
		if has > _had:
			_gain = (_gain if _gain_t > 0.0 else 0.0) + has - _had
			_gain_t = 1.7
	_had = has
	var dt := get_process_delta_time()
	_pulse = move_toward(_pulse, 0.0, dt * 5.0)
	_gain_t = maxf(_gain_t - dt, 0.0)
	var full := Growth.ready()
	var b := 13.0
	var y := r.position.y + r.size.y * 0.5
	c.draw_texture_rect(_tex["bullet"], Rect2(r.position.x + 1, y - b * 0.5, b, b), false)
	var x := r.position.x + b + 8.0
	var now := str(roundi(_counted))
	var big := 20 + roundi(4.0 * _pulse)
	var own: Color = PauseMenu.GOLD if full else CREAM
	c.draw_string_outline(_font, Vector2(x, y + 6.5 + 1.4 * _pulse), now, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 5, Color(0.03, 0.05, 0.09, 0.7))
	c.draw_string(_font, Vector2(x, y + 6.5 + 1.4 * _pulse), now, HORIZONTAL_ALIGNMENT_LEFT, -1, big, own.lerp(FRESH, _pulse))
	x += _font.get_string_size(now, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 7.0
	var words := "mork   Level up at a fire" if full else ("/ %d mork" % Growth.needed() if Growth.level < Growth.TOP else "mork")
	c.draw_string_outline(_font, Vector2(x, y + 5.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color(0.03, 0.05, 0.09, 0.6))
	c.draw_string(_font, Vector2(x, y + 5.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(PauseMenu.GOLD if full else CREAM, 0.95 if full else 0.6))
	if _gain_t > 0.0 and roundi(_gain) > 0:
		x += _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 12.0
		var a := minf(_gain_t / 0.5, 1.0)
		c.draw_string_outline(_font, Vector2(x, y + 6.0), "+%d" % roundi(_gain), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, 5, Color(0.03, 0.05, 0.09, 0.7 * a))
		c.draw_string(_font, Vector2(x, y + 6.0), "+%d" % roundi(_gain), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(FRESH, a))


## What the tag under a button shows for the controls in use: a kit icon (Texture2D) or a letter (String).
func key_tag(action: String) -> Variant:
	var s := InputDevice.scheme()
	if action == "attack":
		match s:
			"keys": return "J"
			"pad": return "X"
		return _tex["icon_mouse_right"]
	if action == "roll":
		return "B" if s == "pad" else _tex["icon_space"]
	if action in ["vine", "tornado", "golem", "flask"]:
		return InputDevice.key_name(action)
	if s == "pad":
		return "A"
	if InputDevice.flash_by == "k":
		return "K"
	return "Q" if InputDevice.has_roll() else _tex["icon_space"]


## A plate grows with a long line ("Hold out against the waves"), away from the screen's edge it sits at.
func _wide_enough(r: Rect2, text: String, bullet: bool) -> Rect2:
	var need := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(r.size.y * 0.66)).x + r.size.y * (1.04 + (0.32 if bullet else 0.0)) + (13.0 if bullet else 6.0)
	if need <= r.size.x:
		return r
	var right := r.get_center().x > _canvas.get_viewport_rect().size.x * 0.5
	return Rect2(r.end.x - need if right else r.position.x, r.position.y, need, r.size.y)


## A slanted plate (left cap, stretched middle, right cap) with a line of text, the objective with the gold bullet.
func _plate(r: Rect2, text: String, bullet: bool, tint := Color.WHITE) -> void:
	var c := _canvas
	var cap := r.size.y * 84.0 / 162.0
	TitleScreen.draw_plate(c, _tex["plate_cap_l"], _tex["plate_mid"], _tex["plate_cap_r"], r, tint)
	var x := r.position.x + cap + 2
	if bullet:
		var b := r.size.y * 0.32
		c.draw_texture_rect(_tex["bullet"], Rect2(Vector2(x, r.position.y + (r.size.y - b) * 0.5), Vector2(b, b)), false, tint)
		x += b + 7
	var fs := int(r.size.y * 0.66)
	var w := r.size.x - (x - r.position.x) - cap
	c.draw_string(_font, Vector2(x, r.position.y + r.size.y * 0.5 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER if not bullet else HORIZONTAL_ALIGNMENT_LEFT,
		w, fs, Color(CREAM, tint.a))


## A segmented bar: the track art, then the fill art in each slot up to `f` (the last one cut short); the part lost a
## moment ago shows pale until `lag` catches up.
func _bar(r: Rect2, track: Texture2D, art: Vector2, slots: Array, fill: Texture2D, f: float, lag: float, strong := 1.0, tint := Color.WHITE) -> void:
	var c := _canvas
	c.draw_texture_rect(track, r, false, Color(1, 1, 1, strong))
	var n := slots.size() - 1
	var sx := r.size.x / art.x
	var inset_y := r.size.y * 0.16
	for i in n:
		var x0: float = r.position.x + float(slots[i]) * sx + r.size.x * 0.006
		var x1: float = r.position.x + float(slots[i + 1]) * sx - r.size.x * 0.006
		var seg := Rect2(x0, r.position.y + inset_y, x1 - x0, r.size.y - inset_y * 2)
		var lo := float(i) / n
		var part := clampf((f - lo) * n, 0.0, 1.0)
		var lag_part := clampf((lag - lo) * n, 0.0, 1.0)
		if lag_part > part:
			c.draw_rect(Rect2(seg.position.x + seg.size.x * part, seg.position.y, seg.size.x * (lag_part - part), seg.size.y), Color(1, 0.9, 0.8, 0.55 * strong))
		if part > 0.0:
			var src := Rect2(Vector2.ZERO, Vector2(fill.get_width() * part, fill.get_height()))
			c.draw_texture_rect_region(fill, Rect2(seg.position, Vector2(seg.size.x * part, seg.size.y)), src, Color(tint, strong))


## How many are left, at the lower right of a round button (the flask; also on the phone: TouchControls).
static func draw_count(c: CanvasItem, font: Font, r: Rect2, n: int, strong := 1.0) -> void:
	var fs := int(r.size.x * 0.40)
	var p := Vector2(r.position.x + r.size.x * 0.68, r.end.y - r.size.y * 0.09)
	c.draw_string_outline(font, p, str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(0.03, 0.04, 0.06, 0.95 * strong))
	c.draw_string(font, p, str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(CREAM if n > 0 else Color(0.72, 0.68, 0.62), strong))


## The part of a button that is still recharging, as a dark slice running out clockwise.
static func draw_wait(c: CanvasItem, at: Vector2, radius: float, ready: float) -> void:
	if ready > 0.995:                              # (a sliver so thin has no inside, and the engine complains)
		return
	var pts := PackedVector2Array([at])
	var steps := 24
	for i in steps + 1:
		pts.append(at + Vector2(0, -radius).rotated(TAU * (ready + (1.0 - ready) * i / steps)))
	c.draw_colored_polygon(pts, Color(0, 0, 0, 0.45))


## The golem's health, a green ring round his button: while he is there, and while he rests in the ground and recovers.
static func draw_life(c: CanvasItem, at: Vector2, radius: float, share: float) -> void:
	c.draw_arc(at, radius, 0.0, TAU, 40, Color(0, 0, 0, 0.5), radius * 0.16, true)
	if share > 0.01:
		c.draw_arc(at, radius, -PI * 0.5, -PI * 0.5 + TAU * minf(share, 1.0), 40, HERE, radius * 0.11, true)


## A round button with its icon, dark while it recharges (ready < 1), and its key tag under it (a kit icon or a letter).
func _button(r: Rect2, disc: Texture2D, icon: Texture2D, ready: float, key: Variant, tint := Color.WHITE, life := -1.0) -> void:
	var c := _canvas
	c.draw_texture_rect(disc, r, false)
	var isz := r.size * 0.56
	var asp := float(icon.get_width()) / float(icon.get_height())
	var iw := isz.x if asp >= 1.0 else isz.y * asp
	var ih := iw / asp
	var ic := r.position + r.size * 0.5
	c.draw_texture_rect(icon, Rect2(ic - Vector2(iw, ih) * 0.5, Vector2(iw, ih)), false, Color(tint, 0.95 if ready >= 1.0 else 0.4))
	if ready < 1.0:
		draw_wait(c, ic, r.size.x * 0.43, ready)
	if life >= 0.0:
		draw_life(c, ic, r.size.x * 0.47, life)
	var tag := Rect2(ic.x - 20, r.end.y + 2, 40, 15)
	_plate(tag, "", false)
	if key is String:
		var fs := int(tag.size.y * 0.86)
		c.draw_string(_font, Vector2(tag.position.x, tag.position.y + tag.size.y * 0.5 + fs * 0.34), key,
			HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, fs, CREAM)
		return
	var key_icon := key as Texture2D
	var kasp := float(key_icon.get_width()) / float(key_icon.get_height())
	var kh := minf(tag.size.y - 3.0, (tag.size.x - 16.0) / kasp)   # the mouse fills the tag's height; the bar its width
	var kw := kh * kasp
	c.draw_texture_rect(key_icon, Rect2(Vector2(ic.x - kw * 0.5, tag.position.y + (tag.size.y - kh) * 0.5), Vector2(kw, kh)), false)
