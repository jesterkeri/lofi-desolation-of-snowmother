class_name GameHud
extends CanvasLayer
## On-screen game info: Lofi's health (top left; a pale "just lost" strip catches up after each hit), and in survival
## the score and wave (top right), the wave banner. The card at the end of a run is ScoreScreens. Built in code; bind() it to Lofi.

signal retry

const GREEN := Color("4fd688")      ## Lofi's blade green
const ICE := Color("7fe3f0")        ## ice cyan, the other accent
const PANEL := Color(0.04, 0.05, 0.07, 0.78)

var lofi: Lofi
var story: StoryHud                 ## set: its plates show health, wave and score, and this only does the banner
var _hp_fill: ColorRect
var _hp_lag: ColorRect
var _hp_text: Label
var _hp_w := 300.0
var _lag := 1.0
var _score: Label
var _wave: Label
var _banner: Label
var _over: ScoreScreens             ## the end of the run, sign-in and the leaderboard
var _root: Control
var tips: SurvivalTips
var _say_next := ""                ## waits until the wave's own banner is gone
var _beaten := false               ## he has passed the friend's score in this run


func _init() -> void:
	layer = 20
	name = "GameHud"


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var bar := Panel.new()
	bar.name = "Health"
	bar.position = Vector2(24, 48)
	bar.size = Vector2(_hp_w + 8, 26)
	bar.add_theme_stylebox_override("panel", _box(PANEL, 6))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bar)
	bar.visible = story == null
	_hp_lag = _rect(Color(1.0, 0.92, 0.85, 0.85), Vector2(4, 4), Vector2(_hp_w, 18))
	bar.add_child(_hp_lag)
	_hp_fill = _rect(GREEN, Vector2(4, 4), Vector2(_hp_w, 18))
	bar.add_child(_hp_fill)
	_hp_text = _label("", 14, Color(0.04, 0.06, 0.08))
	_hp_text.position = Vector2(12, 3)
	bar.add_child(_hp_text)
	_score = _label("", 26, Color.WHITE)
	_score.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score.offset_left = -360
	_score.offset_right = -24
	_score.offset_top = 40
	_root.add_child(_score)
	_wave = _label("", 18, ICE)
	_wave.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_wave.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wave.offset_left = -360
	_wave.offset_right = -24
	_wave.offset_top = 76
	_root.add_child(_wave)
	_banner = _label("", 54, Color.WHITE)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.offset_left = -400
	_banner.offset_right = 400
	_banner.offset_top = 150
	_banner.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06))
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.modulate.a = 0.0
	_root.add_child(_banner)
	if story:
		_banner.add_theme_font_override("font", load(StoryHud.FONT))
	tips = SurvivalTips.new()
	_root.add_child(tips)
	_over = ScoreScreens.new()
	_over.retry.connect(func() -> void: retry.emit())
	add_child(_over)


func bind(who: Lofi) -> void:
	lofi = who
	lofi.health_changed.connect(_on_health)
	tips.bind(lofi)
	_on_health(lofi.hp, lofi.max_hp)


func show_survival(score: int, wave: int) -> void:
	var to_beat := int(Challenge.target().get("score", 0))
	if to_beat > 0 and score > to_beat and not _beaten:
		_beaten = true
		_say_next = "You beat %s!" % (Challenge.who() if Challenge.target()["name"] != "" else "your friend")
	if story:
		var words := "Hold out against the waves"
		if wave > 0:
			words = "Wave %d    Score %s" % [wave, ScoreScreens.commas(score)]
			if to_beat > 0 and not _beaten:
				words += "    Beat %s" % ScoreScreens.commas(to_beat)
		story.set_objective(words)
		return
	_score.text = "%d" % score
	_wave.text = "Wave %d" % wave if wave > 0 else ""


func banner(text: String, color := Color.WHITE) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	var tween := create_tween()
	_banner.modulate.a = 0.0
	tween.tween_property(_banner, "modulate:a", 1.0, 0.2)
	tween.tween_interval(1.1)
	tween.tween_property(_banner, "modulate:a", 0.0, 0.4)


## `run` is Survival.result().
func show_game_over(run: Dictionary) -> void:
	if story:
		story.visible = false
	_banner.visible = false
	tips.stop()
	_over.show_run(run)


func is_game_over_showing() -> bool:
	return _over.view != ""


func _process(delta: float) -> void:
	if lofi == null:
		return
	if _say_next != "" and _banner.modulate.a <= 0.0:
		banner(_say_next, GREEN)
		_say_next = ""
	var f := float(lofi.hp) / float(maxi(lofi.max_hp, 1))
	_lag = move_toward(_lag, f, delta * (0.0 if _lag - f < 0.001 else 0.6))
	if _lag < f:
		_lag = f
	_hp_fill.size.x = _hp_w * f
	_hp_lag.size.x = _hp_w * _lag
	_hp_fill.color = GREEN if f > 0.3 else GREEN.lerp(Color(1.0, 0.45, 0.4), 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0))


func _on_health(hp: int, max_hp: int) -> void:
	_hp_text.text = "%d / %d" % [hp, max_hp]


static func _box(color: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	return sb


static func _rect(color: Color, pos: Vector2, size: Vector2) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.position = pos
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
