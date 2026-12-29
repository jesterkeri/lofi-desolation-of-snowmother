class_name MammothScene
extends Node2D
## What Lofi sees when he comes to the last clearing. Seven of them circle it, stab it, throw their spears and jump back from its tusks. It plays in the
## game itself, with the same drawings, about thirteen seconds, once. B / Esc / Skip ends it at any time. Everything hangs on one clock (_plan), so it can
## be cut off at every moment. Without the hunters' drawings the mammoth is alone: it staggers, bleeds, sees Lofi, and roars.

const BAND := ["human_spearman", "human_clubber"]
## What the scene shows of the mammoth, and from which sides: enough to begin with (BeastView.warm_first). A few drawings of its turns are missing, those come as they are needed.
const SEEN := {"idle": ["ese"], "tusk": ["ese"], "flinch": ["ese"], "brace": ["d11"], "charge": ["d11"], "skid": ["e"], "walk": ["d34"]}
const PX := BeastView.PX_PER_M
const LOOK := Vector2(-110, -175)               ## where the camera looks, from its feet: its back and the hunters before it are both in the picture
const BARS := 0.105                              ## the dark bars at the top and the bottom, as a share of the screen

signal over

static var playing := false                      ## (the phone's controls and the first lessons step aside meanwhile)

## One of the hunters: he stands, strikes, is thrown through the air, or runs for his life.
class Extra:
	extends Node2D
	var who := "human_spearman"
	var view: BeastView
	var down := false                               ## thrown: he stays where he lands
	var _dir := Vector2.LEFT                         ## on the floor
	var _pace := 0.0
	var _then := PackedVector2Array()                ## where he runs after that
	var _goal := Vector2.INF
	var _from := Vector2.ZERO
	var _to := Vector2.ZERO
	var _high := 0.0
	var _air := 0.0
	var _air_t := -1.0
	var _lands := -1.0                               ## when he comes down (thrown), by his drawings
	var _flight := ""
	var _once := ""
	var _clock := 0.0                                ## seconds since this move began
	var _steps := NAN                                ## how far it had stepped forward by then (floor px)
	var _round: Node2D
	var _swing := 0.0
	var _left := 0.0
	var fear := false

	func _ready() -> void:
		if MammothScene.drawn(who):
			view = BeastView.new()
			view.who = who
			add_child(view)

	func look_at_spot(p: Vector2) -> void:
		var d := Mammoth._floor(p - global_position)
		if d != Vector2.ZERO:
			_dir = d.normalized()

	## The first of these moves that is drawn.
	func _one_of(moves: Array) -> String:
		for m: String in moves:
			if view and view.has(m):
				return m
		return "idle"

	func once(moves: Array) -> void:
		if not down:
			_once = _one_of(moves)
			_clock = 0.0
			_steps = Mammoth.path_of(view, _once, 0.0)
			if view:
				view.play(_once, 0.0, true)

	func strike() -> void:
		once(["swing"] if who == "human_clubber" else ["thrust"])
		Sound.at("yeti_swing", self, 0.7, 1.25)

	## He throws himself back as the tusks come past.
	func dodge(from: Vector2) -> void:
		if down:
			return
		look_at_spot(from)
		once(["dodge"])
		if is_nan(_steps):                                # (his own drawings say how far he throws himself)
			var to := global_position + (global_position - from).normalized() * Vector2(1.0, 0.5) * 230.0
			create_tween().tween_property(self, "global_position", to, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		Fx.dust(get_parent(), global_position, (global_position - from).normalized(), 4, 1.2, 0.4)

	## Round it, always facing it: `turn` radians in `seconds`.
	func circle(round_: Node2D, turn: float, seconds: float) -> void:
		_round = round_
		_swing = turn / seconds
		_left = seconds

	func run_to(p: Vector2, pace: float) -> void:
		if not down:
			_goal = p
			_pace = pace
			_once = ""

	## Through all these spots, one after the other.
	func run_along(way: PackedVector2Array, pace: float) -> void:
		run_to(way[0], pace)
		_then = way.slice(1)

	func thrown(to: Vector2, high: float, seconds: float, how := "thrown") -> void:
		down = true
		_goal = Vector2.INF
		_from = global_position
		_to = to
		_high = high
		_air = seconds
		_air_t = 0.0
		look_at_spot(global_position * 2.0 - to)
		_round = null
		if view:
			var m := _one_of([how, "thrown", "fall"])
			view.play(m, 0.0, true)
			_flight = m
			var lift: Array = view.about(m).get("lift", [])
			if not lift.is_empty():                       # his drawings know how high he flies, and how long
				_high = 0.0
				var times: Array = view.about(m)["at"]
				for i in lift.size():
					if float(lift[i]) > 0.08:
						_lands = maxf(float(times[mini(i + 1, times.size() - 1)]), 0.2)
				_air = _lands
				var way: Array = view.about(m).get("path", [])
				for i in way.size():                        # ... and he goes on rolling after that
					if absf(float(way[i]) - float(way[-1])) > 0.03:
						_air = maxf(_air, float(times[mini(i + 1, times.size() - 1)]))
		Sound.at("yeti_hurt", self, 0.9, 1.5)

	func _physics_process(delta: float) -> void:
		if _air_t >= 0.0 and _air_t < _air:
			var before := _air_t
			_air_t = minf(_air_t + delta, _air)
			var k := _air_t / _air
			var gone := Mammoth.path_of(view, _flight, _air_t) / Mammoth.path_of(view, _flight, 99.0)
			global_position = _from.lerp(_to, k if is_nan(gone) else gone)
			if view:
				view.position.y = -_high * 4.0 * k * (1.0 - k)
			var falls := _lands if _lands > 0.0 else _air
			if before < falls and _air_t >= falls:
				Fx.dust(get_parent(), global_position, Vector2.ZERO, 7, 1.8, 0.5)
				Blood.spot(get_parent(), global_position + Vector2(randf_range(-20, 20), 6), 1.25)
				Sound.at("fall", self, 0.9, 1.1)
				z_index = -1
		if _goal.is_finite():
			var left := Mammoth._floor(_goal - global_position)
			if left.length() < (20.0 if _then.is_empty() else 70.0):
				_goal = Vector2.INF
				if not _then.is_empty():
					_goal = _then[0]
					_then = _then.slice(1)
			else:
				_dir = _dir.slerp(left.normalized(), minf(10.0 * delta, 1.0)).normalized() if _dir.dot(left.normalized()) > -0.95 else left.normalized()
				global_position += Mammoth._screen(left.normalized()) * minf(_pace * delta, left.length())
		var steps := 0.0
		if _left > 0.0 and not down and _once == "" and is_instance_valid(_round):
			_left -= delta
			var from := Mammoth._floor(global_position - _round.global_position).rotated(_swing * delta)
			global_position = _round.global_position + Mammoth._screen(from)
			_dir = -from.normalized()
			steps = absf(_swing) * from.length()
		if view == null:
			return
		view.face(Mammoth._screen(_dir))
		if down or _once != "":
			view.advance(delta)
			if _once != "":
				_clock += delta
				var now := Mammoth.path_of(view, _once, _clock)
				if not is_nan(now):
					global_position += Mammoth._screen(_dir) * (now - _steps)
					_steps = now
				if view.done:
					_once = ""
			return
		if _goal.is_finite():
			view.play(_one_of(["flee", "run"] if fear else ["run"]))
		else:
			view.play(_one_of(["circle", "run"]) if steps > 0.0 else "idle")
		view.advance(delta, _pace if _goal.is_finite() else steps)


## A hunter's weapon on its own: a spear that is thrown (a low, fast flight into its side, then it drops), or whatever he lets go of when he is
## hit or runs for his life.
class Loose:
	extends Node2D
	const PICS := {"human_spearman": "res://art/fx/hunter_spear.png", "human_clubber": "res://art/fx/hunter_club.png"}
	const PPM := 192.0                               ## pixels a metre in those pictures (art_3d/spear_picture.py: level, the point to the right)
	var whose := "human_spearman"
	var _pic: Sprite2D
	var _shade: Sprite2D
	var _high := 1.5                                 ## metres over the ground
	var _way := Vector2.RIGHT                        ## where it points, on the floor
	var _up := 0.0                                   ## and how steeply up (metres a metre)

	static func here(who_ := "human_spearman") -> bool:
		return ResourceLoader.exists(PICS[who_])

	## Out of his hand, from where he is.
	static func of(x: Extra, high: float) -> Loose:
		var it := Loose.new()
		it.whose = x.who
		it.position = x.global_position + Mammoth._screen(x._dir) * 40.0
		it._way = x._dir
		it._high = high
		x.get_parent().add_child(it)
		return it

	func _ready() -> void:
		_shade = _part()
		_shade.material = CastShadow.material_for("sprite")
		_shade.z_as_relative = false
		_shade.z_index = -1
		_pic = _part()
		add_to_group("ice_fall")                       # (cleared away with the ice when the fight is over)
		_draw_it()

	func _part() -> Sprite2D:
		var s := Sprite2D.new()
		s.texture = load(PICS[whose])
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(s)
		return s

	func _draw_it() -> void:
		_lay(_pic, Vector2(_way.x, _way.y * 0.5 - _up * 0.866), Vector2(0, -_high * PX * 0.866))
		_lay(_shade, Vector2(_way.x, _way.y * 0.5), CastShadow.slide(_high * PX * 0.866))

	## Turned and shortened the way a level stick looks from up here.
	func _lay(s: Sprite2D, seen: Vector2, at: Vector2) -> void:
		s.position = at
		s.rotation = seen.angle()
		s.scale = Vector2(maxf(seen.length() / sqrt(1.0 + _up * _up), 0.25), -1.0 if seen.x < 0.0 else 1.0) * PX / PPM

	## Through the air from one height to another (metres), then `hit`, then down.
	func fly(to: Vector2, from_high: float, to_high: float, seconds: float, hit: Callable) -> void:
		var from := global_position
		var way := Mammoth._floor(to - from)
		_way = way.normalized()
		var steep := (to_high - from_high) * PX / maxf(way.length(), 1.0)
		var tw := create_tween()
		tw.tween_method(func(k: float) -> void:
			global_position = from.lerp(to, k)
			_high = lerpf(from_high, to_high, k) + 0.35 * 4.0 * k * (1.0 - k)
			_up = steep + 1.4 * (1.0 - 2.0 * k) * PX / maxf(way.length(), 1.0)
			_draw_it(), 0.0, 1.0, seconds)
		tw.tween_callback(hit)
		tw.tween_callback(func() -> void: drop(-_way, 90.0))

	## Down to the ground, where it stays.
	func drop(toward: Vector2, far: float) -> void:
		var from := global_position
		var high := _high
		var up := _up
		var turned := _way.rotated(randf_range(-0.9, 0.9))
		var was := _way
		var tw := create_tween()
		tw.tween_method(func(k: float) -> void:
			global_position = from + Mammoth._screen(toward.normalized()) * far * k
			_high = lerpf(high, 0.04, k * k)
			_up = lerpf(up, 0.0, k)
			_way = was.slerp(turned, k)
			_draw_it(), 0.0, 1.0, 0.2 + 0.22 * high)
		tw.tween_callback(func() -> void:
			z_index = -1
			Sound.at("step_snow", self, 0.8, 0.8)
			Fx.dust(get_parent(), global_position, Vector2.ZERO, 2, 0.8, 0.35))


var fight: BossFight
var t := 0.0
var band: Array[Extra] = []
var _plan: Array = []                            ## [seconds, what happens], in order
var _ending := false
var _layer: CanvasLayer
var _canvas: Control
var _skip := Rect2()
var _shut := 0.0                                 ## how far the dark bars are in


static func drawn(h: String) -> bool:
	return ResourceLoader.exists("res://art/characters/%s/%s_0.png" % [h, h]) and FileAccess.file_exists("res://art/characters/%s/%s.json" % [h, h])


static func play(of: BossFight) -> MammothScene:
	var it := MammothScene.new()
	it.name = "MammothScene"
	it.fight = of
	of.add_child(it)
	return it


func _ready() -> void:
	var story := fight.story
	playing = true
	story.busy = true
	story.lofi.resting = true
	story.lofi.velocity = Vector2.ZERO
	story.lofi.invincible = true
	if story.room.hud:
		story.room.hud.aside = true
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_bars)
	_layer.add_child(_canvas)
	var m := fight.who
	m.perform("idle")
	m.face(Vector2(-1.0, 0.42))
	story.lofi.face_toward(m.global_position - story.lofi.global_position)
	story.room.guest = m.global_position + LOOK
	if BAND.all(func(h: String) -> bool: return drawn(h) and BeastView.at_hand(h)) or BossFight.blind:
		_with_the_band()
	else:
		_alone()


# --- what happens, and when -----------------------------------------------------------------------------------------------

func _with_the_band() -> void:
	var m := fight.who
	var h := m.global_position
	var d := m._floor_dir()
	var s := d.orthogonal()
	var front := Mammoth.TUSKS
	# three before its tusks, one at each flank, one behind it, one with a spear to throw further off
	for e: Array in [["human_spearman", d * (front + 60.0) + s * 140.0], ["human_clubber", d * (front - 40.0) - s * 330.0], ["human_clubber", d * (front + 190.0) - s * 60.0],
			["human_spearman", s * (Mammoth.WIDE + 290.0) - d * 60.0], ["human_spearman", -s * (Mammoth.WIDE + 280.0) + d * 40.0],
			["human_clubber", -d * (Mammoth.LONG + 210.0) + s * 120.0], ["human_spearman", s * 760.0 + d * 330.0]]:
		var x := Extra.new()
		x.who = e[0]
		x.position = h + Mammoth._screen(e[1])
		fight.story.world.add_child(x)
		x.look_at_spot(h)
		band.append(x)
	for c: Array in [[0, 0.32, 1.7], [1, -0.4, 1.7], [2, 0.3, 1.7], [4, -0.3, 1.2], [5, 0.5, 2.4]]:
		band[c[0]].circle(m, c[1], c[2])
	var strike := 2.1 + _when("tusk")
	_plan = [
		[0.45, func() -> void: _hit_it(3)],
		[1.25, func() -> void: _hit_it(4)],
		[2.1, func() -> void:
			m.perform("tusk")
			Sound.at("yeti_roar", m, 1.2, 0.65)],
		[strike - 0.05, func() -> void: band[1].dodge(h)],
		[strike, func() -> void: _throw(band[0], d.rotated(-0.85) * 760.0, 300.0, 1.0)],
		[strike + 0.08, func() -> void: band[2].dodge(h)],
		[4.0, func() -> void: _hurl(6)],
		[4.5, func() -> void: _hit_it(5)],
		[5.6, func() -> void:
			_turn_at = band[2]
			m.perform("brace")
			Sound.at("yeti_roar", m, 1.3, 0.55)],
		[6.5, func() -> void:
			_turn_at = null
			m.perform("charge", 1000.0)
			m._shake(2.2)],
		[6.72, func() -> void: _throw(band[2], m._floor_dir() * 520.0 + m._floor_dir().orthogonal() * 260.0, 60.0, 0.7, "trampled")],
		[6.9, func() -> void: _flee(3, 0)],
		[7.05, func() -> void: _flee(1, 1)],
		[7.25, func() -> void: m.perform("skid", 420.0)],
		[5.25, func() -> void: _flee(6, 2)],
		[7.6, func() -> void: _flee(4, 3)],
		[7.9, func() -> void: _flee(5, 4)],
		[8.1, func() -> void: _turn_to_lofi()],
		[10.6, func() -> void: _end()],
	]


func _alone() -> void:
	var m := fight.who
	_plan = [
		[1.3, func() -> void:
			m.perform("flinch")
			Blood.splash(m.get_parent(), m.near_point(m.global_position + Vector2(40, 300)), Vector2(0.4, 1.0), 1.2)
			Sound.at("yeti_hurt", m, 1.2, 0.5)],
		[2.1, func() -> void: m.perform("idle")],
		[2.7, func() -> void: _turn_to_lofi()],
		[4.6, func() -> void: _end()],
	]


## One of them drives his spear in.
func _hit_it(i: int) -> void:
	band[i].strike()
	var m := fight.who
	var at := m.near_point(band[i].global_position)
	var dir := m.global_position - band[i].global_position
	_later(0.42, func() -> void:
		Blood.splash(m.get_parent(), at, -dir, 0.9)
		Sound.at("hit", m, 0.9, 0.8))


func _throw(who: Extra, by: Vector2, high: float, seconds: float, how := "thrown") -> void:
	Blood.splash(who.get_parent(), who.global_position, Mammoth._screen(by), 1.6)
	Fx.hit_burst(who.get_parent(), who.global_position + Vector2(0, -80), by)
	Sound.at("yeti_hit", who, 1.2, 0.8)
	fight.who._shake(1.8)
	if Loose.here(who.who):                                # his drawings let go of it on the fifth frame
		_later(0.12, func() -> void:
			if is_instance_valid(who):
				Loose.of(who, 1.2).drop(by + by.orthogonal() * 0.7, 170.0))
	who.thrown(who.global_position + Mammoth._screen(by), high, seconds, how)


## One of them throws his spear from further off. It goes in deep, and hurts.
func _hurl(i: int) -> void:
	var who := band[i]
	var m := fight.who
	who.look_at_spot(m.global_position)
	who.once(["throw_spear", "thrust"])
	Sound.at("yeti_swing", who, 0.9, 1.3)
	var his := who.get_instance_id()                      # (whoever skips the scene sends him away while his spear still flies)
	var hurts := func() -> void:
		if _ending or not is_instance_valid(m):
			return
		var he := instance_from_id(his) as Node2D if is_instance_id_valid(his) else null
		var from := he.global_position if he else m.global_position + Vector2(0, 300)
		m.perform("flinch")
		Blood.splash(m.get_parent(), m.near_point(from), from - m.global_position, 1.4)
		Sound.at("yeti_hurt", m, 1.4, 0.5)
	if not Loose.here():
		_later(0.9, hurts)
		return
	_later(0.43, func() -> void:                          # (Astra's frame 14: it leaves his hand)
		if not is_instance_valid(who):
			return
		Loose.of(who, 1.55).fly(m.near_point(who.global_position), 1.55, 1.9, 0.27, hurts))


## Something that happens a moment from now.
func _later(seconds: float, what: Callable) -> void:
	_plan.append([t + seconds, what])
	_plan.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


## The rest run, past Lofi and out the way he came.
func _flee(i: int, n: int) -> void:
	var lofi := fight.story.lofi.global_position
	var out := (lofi - fight.who.global_position).normalized()
	var beside: Vector2 = Vector2(-out.y, out.x) * float([150.0, -140.0, 230.0, -210.0, 80.0][n])
	var x := band[i]
	if x.who == "human_spearman" and i != 6 and Loose.here():      # he lets go of it and runs
		Loose.of(x, 1.0).drop(x._dir, 40.0)
	x.fear = true
	if fight.gate and not fight.gate.way_out.is_empty():             # past him and out through the cleft
		var way := PackedVector2Array([lofi + beside])
		way.append_array(fight.gate.way_out.slice(1))
		x.run_along(way, 560.0)
		return
	x.run_to(lofi + beside, 560.0)
	x.create_tween().tween_callback(func() -> void: x.run_to(lofi + beside * 1.3 + out * 1500.0, 560.0)).set_delay(lofi.distance_to(x.global_position) / 430.0)


func _turn_to_lofi() -> void:
	fight.who.perform("walk", 70.0)
	_turning = true

var _turning := false
var _turn_at: Node2D                             ## it turns to this one before it charges


## Seconds from the start of a move until it strikes.
func _when(move: String) -> float:
	return fight.who._strike(move).x


func _physics_process(delta: float) -> void:
	if _ending:
		return
	t += delta
	_shut = move_toward(_shut, 1.0, delta * 2.2)
	_canvas.queue_redraw()
	if _turning:
		fight.who._turn(fight.who._to(), 1.3, delta)
	elif is_instance_valid(_turn_at):
		fight.who._turn(Mammoth._floor(_turn_at.global_position - fight.who.global_position), 1.6, delta)
	if fight.who and is_instance_valid(fight.who) and not _turning:
		fight.story.room.guest = fight.story.room.guest.lerp(fight.who.global_position + LOOK, minf(delta * 1.6, 1.0))
	while not _plan.is_empty() and t >= float(_plan[0][0]) and not _ending:
		var next: Array = _plan.pop_front()
		(next[1] as Callable).call()


# --- the end of it --------------------------------------------------------------------------------------------------------

## The camera goes back to Lofi, and it is his fight.
func _end() -> void:
	if _ending:
		return
	_ending = true
	_give_back()
	for x in band:                                 # whoever still runs keeps running, out of the picture; the dead lie there until the fight is over
		if not x.down:
			var gone := x.create_tween()
			gone.tween_interval(3.0)
			gone.tween_property(x, "modulate:a", 0.0, 0.5)
			gone.tween_callback(x.queue_free)
		else:
			x.reparent(fight.who.get_parent())
			x.add_to_group("ice_fall")                 # (cleared away with the ice when the fight is over)
	var bars := _layer.create_tween()
	bars.tween_method(func(k: float) -> void:
		_shut = k
		_canvas.queue_redraw(), _shut, 0.0, 0.45)
	bars.tween_callback(queue_free)
	over.emit()


## Cut off from outside (the level is left, Lofi fell): nothing of it stays.
func cut() -> void:
	if not _ending:
		_ending = true
		_give_back()
	for x in band:
		if is_instance_valid(x):
			x.queue_free()
	queue_free()


func _give_back() -> void:
	playing = false
	var story := fight.story
	story.busy = false
	story.room.guest = Vector2.INF
	if is_instance_valid(story.lofi):
		story.lofi.resting = false
		story.lofi.invincible = false
	if story.room.hud:
		story.room.hud.aside = false


func _exit_tree() -> void:
	if not _ending:
		_ending = true
		_give_back()


func _draw_bars() -> void:
	var s := _canvas.get_viewport_rect().size
	var h := s.y * BARS * _shut
	_canvas.draw_rect(Rect2(0, 0, s.x, h), Color.BLACK)
	_canvas.draw_rect(Rect2(0, s.y - h, s.x, h), Color.BLACK)
	if t > 0.9 and not _ending:
		_skip = PictureStory.draw_skip(_canvas, clampf((t - 0.9) * 2.0, 0.0, 1.0))


func _input(event: InputEvent) -> void:
	if _ending or t < 0.5:
		return
	InputDevice.note(event)
	var tapped := Vector2.INF
	if event is InputEventScreenTouch and event.pressed:
		TouchControls.last_touch_ms = Time.get_ticks_msec()
		tapped = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tapped = event.position
	if event.is_action_pressed("pause") or PauseMenu.is_back(event) or tapped.is_finite() and _skip.grow(12.0).has_point(tapped):
		get_viewport().set_input_as_handled()
		Sound.menu("ui_back")
		_skip_it()


func _skip_it() -> void:
	for x in band:
		if not x.down:
			x.queue_free()
	band = band.filter(func(x: Extra) -> bool: return x.down)
	fight.who._yaw = fight.who._to().angle()
	_end()
