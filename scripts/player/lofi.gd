class_name Lofi
extends CharacterBody2D
## Lofi's controller for the isometric, Hades-style view.
## - Input is screen-relative: up moves up the screen, like Hades.
## - Lofi faces 8 directions with 2 drawn views: SE = front
##   three-quarter, NE = back three-quarter. Facings that point down or sideways use SE, facings
##   that point up use NE; facings on the left are mirrors. Each view has its own AnimationPlayer
##   with the same animation names.
## - Attacks land on the ground in front of Lofi (the hitbox is placed on the floor, squashed to half
##   height like the camera sees it). The swing itself is shown by the blade smear in cutout_view.gd.
## All numbers live in PlayerTuning (data/tuning/player_tuning.tres).

signal attacked
signal flash_stepped
signal rolled
signal hit_landed(target: Node)
signal health_changed(hp: int, max_hp: int)
signal died
signal drank
signal poisoned                                  ## the assassin has got his poison into him
signal out_of_breath                             ## he has sprinted until nothing was left
signal turned_down(why: String)                  ## something can't be done here (Story says why)

enum State { IDLE, RUN, ATTACK, FLASH_STEP, DEAD, ROLL, VINE, TORNADO }

const BLOCKED_BY := 1 | 4  ## world + enemy bodies; the flash step goes through enemies (world only)
const ISO_Y := 0.5  ## Ground-to-screen squash: a circle on the floor looks this flat on screen.
## The 8 facings in screen-angle order (0 = east, then clockwise since y points down).
const SECTORS := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
## Which drawn view each facing uses, and whether it is mirrored.
const VIEW_FOR := {
	"E": ["SE", false], "SE": ["SE", false], "S": ["SE", false], "SW": ["SE", true],
	"W": ["SE", true], "NW": ["NE", true], "N": ["NE", false], "NE": ["NE", false],
}
## The 3D Lofi has nine rendered views, evenly spaced every 22.5 degrees ON SCREEN from E (0) through S (90) to N (-90); the left half is mirrored. That
## gives 16 facings, so a stick at any angle shows him within about 11 degrees of where he is going. Index k = screen angle / 22.5 (y down), k 5..11 are
## mirrored. Standing, running and sprinting he has the eight directions between them too: 32 in all.
const FINE_VIEW := ["D11", "D34", "D56", "D79", "D79", "D56", "D34", "D11", "U11", "U34", "U56", "U79", "U79", "U56", "U34", "U11"]
const DIR16_VIEW := ["E", "ESE", "SE", "SSE", "S", "SSE", "SE", "ESE", "E", "ENE", "NE", "NNE", "N", "NNE", "NE", "ENE"]
const LOCOMOTION := ["run", "sprint", "strafe_l", "strafe_r", "run_back"]
const MOVE_TR := {"start": "run_start", "stop": "run_stop", "turn": "run_turn"}  ## transition clips, used when the views have them
## The combo: one attack button. Tapping plays moves 1-3 (the 3-hit combo); keep pressing
## and it carries on into 4 and 5. Stop pressing and it resets. Frames are the rendered sprite frames at
## 30 per second (before tuning.combo_speed). hits: [first, last] frame of each strike; next: from this
## frame a buffered press starts the next move; lunge: metres he travels forward, spread over the strikes;
## reach / size: the hit area on the floor in front of him (px).
const COMBO_1 := [
	{"anim": "atk_1", "hits": [[4, 11], [14, 18]], "next": 19, "end": 21, "lunge": 0.6, "reach": 64.0, "size": Vector2(130, 76), "damage": 1},   # B: forehand + backhand
	{"anim": "atk_2", "hits": [[6, 15]], "next": 16, "end": 18, "lunge": 0.15, "reach": 10.0, "size": Vector2(170, 90), "damage": 1},            # K2: low spin kick, all round
	{"anim": "atk_3", "hits": [[9, 20]], "next": 21, "end": 23, "lunge": 1.0, "reach": 40.0, "size": Vector2(190, 100), "damage": 1},  # G: one-handed spin sweep, leaning in
	{"anim": "atk_4", "hits": [[12, 18]], "next": 19, "end": 21, "lunge": 0.15, "reach": 90.0, "size": Vector2(140, 60), "damage": 1},            # E: crouch slash
	{"anim": "atk_5", "hits": [[23, 27]], "next": 40, "end": 40, "lunge": 0.8, "reach": 120.0, "size": Vector2(240, 120), "damage": 3, "slam": true},  # teleport, hang, slam dunk
]
## The second one, the showman's: art_3d/show_keys.py and show_moves.py in the CLAY folder. Drawn at its final speed, every move begins where the last one
## ended. path: metres forward at each drawing, he goes exactly that far. areas: where each strike hits, as big as its arc is drawn. land: the drawing he
## comes down on. The drawings decide which combo the game plays (second_combo()).
const COMBO_2 := [
	{"anim": "atk_1", "hits": [[6, 8]], "next": 13, "end": 13, "damage": 1, "sounds": ["swing"],                 # turns his back, sinks, flings the blade all the way round
		"areas": [[70.0, Vector2(270, 150)]], "path": [0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.061, 0.301, 0.402, 0.410, 0.415, 0.419, 0.425, 0.438]},
	{"anim": "atk_2", "hits": [[6, 8]], "next": 12, "end": 12, "damage": 1, "sounds": ["swing"],                 # folds low, cuts up to his full height
		"areas": [[100.0, Vector2(196, 104)]], "path": [0.000, 0.017, 0.030, 0.033, 0.035, 0.037, 0.077, 0.130, 0.171, 0.174, 0.176, 0.177, 0.177]},
	{"anim": "atk_3", "hits": [[5, 7]], "next": 12, "end": 12, "damage": 1, "sounds": ["swing"],                 # bends back like a bow, steps through, down into the snow
		"areas": [[128.0, Vector2(200, 104)]], "path": [0.000, 0.000, 0.000, 0.000, 0.000, 0.020, 0.209, 0.306, 0.311, 0.313, 0.316, 0.320, 0.334]},
	{"anim": "atk_4", "hits": [[6, 13]], "next": 17, "end": 19, "damage": 2, "sounds": ["spin"], "land": 14,     # leaps, once all the way round with both arms stretched
		"areas": [[0.0, Vector2(420, 215)]], "path": [0.000, 0.022, 0.042, 0.052, 0.055, 0.097, 0.210, 0.296, 0.379, 0.465, 0.558, 0.659, 0.754, 0.848, 0.892, 0.894, 0.895, 0.896, 0.896, 0.896]},
	{"anim": "atk_5", "hits": [[11, 13]], "next": 24, "end": 24, "lunge": 0.8, "reach": 250.0, "size": Vector2(760, 380), "damage": 3, "slam": true, "drop": [9, 12]},  # gone, hanging above, down: hits as wide as its fire goes
]
const SLASH := preload("res://scripts/fx/slash.gd")
const BLAST := preload("res://scripts/fx/blast.gd")
const HEAL := preload("res://scripts/fx/heal_aura.gd")
const VENOM := preload("res://scripts/fx/venom.gd")
const MEANT := preload("res://scripts/player/soft_target.gd")
const VENOM_FOR := 10.0  ## seconds the poison goes on after a cut
const SLAM_DROP_1 := [15, 23]  ## move 5 of the first combo: the hang (the coil) ends at frame 15, the blade lands on frame 23
const SLAM_IMPACT_M := 1.15   ## move 5: how far ahead of his feet the blade strikes the ground (metres)
const TURNS_IN := ["idle", "run", "sprint"]   ## the moves drawn in all 32 directions
## Older 3D build with five views (kept so the scene can be rebuilt either way).
const VIEW_FOR_5 := {
	"E": ["E", false], "SE": ["SE", false], "S": ["S", false], "SW": ["SE", true],
	"W": ["E", true], "NW": ["NE", true], "N": ["N", false], "NE": ["NE", false],
}

@export var tuning: PlayerTuning

var state: State = State.IDLE
var aim := Vector2.RIGHT        ## Facing direction on screen (unit vector).
var facing := "E"               ## One of SECTORS.
var invincible := false         ## True during the flash step: enemy attacks pass through.
var hp := 100                   ## Health (tuning.max_hp when full).
var max_hp := 100
var _invuln := 0.0              ## seconds left of safety after a hit (he blinks)
var _hurt_flash := 0.0          ## 1 right after a hit, fading: the red flash on his body

var _view: Node2D
var _anim_name := "idle"
var _flash_cooldown := 0.0
var _flash_time := 0.0
var _flash_dir := Vector2.RIGHT
var _afterimage_timer := 0.0
var _roll_time := 0.0           ## seconds into the roll's drawings
var _roll_cooldown := 0.0
var _roll_then := ""            ## pressed during the roll: "attack" or "roll" follows as soon as it allows
var _roll_print := 0.0
var _attack_time := 0.0         ## seconds into the current combo move (sprite time, after combo_speed)
var _hit_this_swing: Array[Node] = []
var combo_index := -1           ## the move playing now (0..4), -1 when not attacking
var _combo_next := 0            ## the move the next press starts
var _combo_grace := 0.0         ## time left to carry on the combo after a move ended
var _combo_queued := false      ## attack was pressed during the move: go on to the next one
var _queued_way := Vector2.ZERO  ## the way that was meant when it was pressed, or since then
var _strike_wait := 0.0         ## he has run off out of a blow: seconds until the next one could have begun without that (so nobody strikes faster by it)
var _pushed := Vector2.ZERO     ## the last way the stick was pushed ...
var _pushed_ago := INF          ## ... and how long ago
var _spin := false              ## a sharp turn: he goes the new way at once, and his body comes round as fast as it can
var _hit_window := -1           ## index of the strike in progress (each strike can hit a target again)
var _atk_step_dist := 0.0       ## ground covered since the last footprint during an attack
var _atk_left_foot := true      ## which foot steps next during an attack
var _atk_last_pos := Vector2.ZERO
var _lunge := Vector2.ZERO
var _longer := 1.0              ## how far this move carries him against the drawn way (more, when whoever he means stands a little too far off)
var meant: MEANT                ## whom his blows are for (soft_target.gd)
var _moves: Array = COMBO_1                ## COMBO_1 or COMBO_2, whichever is drawn (_ready)
var _drop: Array = SLAM_DROP_1             ## move 5: [the hang ends, the blade lands], in drawings
var _slam_carry := 1.0                     ## move 5: the share of its way forward that he takes (less when somebody stands close ahead)
var _slam_hidden := 0.0         ## move 5: time left gone in the smoke
var _slam_landed := false
var _slam_glint := false
var _hold_left := 0.0           ## time left frozen on a strike pose
var _holds_done: Array[int] = []  ## the strikes of this move that have had their freeze
var _antic_done: Array[int] = []  ## the strikes of this move that have had their anticipation hold
var _cam_base_y := 0.0           ## the camera's normal height over his feet
var _was_running := false
var sword_drawn := false        ## greatsword in both hands (true) or on his back (false)
## Moving, Path of Exile 2's way: - Mouse: hold the left button and he runs to the cursor, following it while held; let go (or just click) and he runs
##   on to that spot and stops there. Right
##   click swings toward the cursor; Space flash steps; Shift sprints.
## - Keys (WASD) and the left stick move in screen directions. He faces where he runs and turns into a new direction
##   like a body does (through every direction he is drawn in, running the way he faces; a reversal at speed plays the turn clip).
## - Controller: twin-stick, the right stick aims (holding it while moving he faces it and side steps or backs off).
## Whatever aims (the cursor, the right stick, the phone's aim stick) points his swings and dashes; standing still only
## the right stick turns him (tuning.face_cursor_at_rest brings the cursor back for that).
## With a stick or the keys his blows find whoever the player means by themselves (soft_target.gd). Only his blows: he runs, rolls and dashes where he is told.
var mouse_aim := false          ## the mouse is the aim device (it moved; a controller or a touch takes over again)
var touch_mode := false         ## a touch screen is in use: the mouse events browsers make from taps must not steer him
var mouse_enabled := true       ## false in recorded demos, so the desktop cursor over the window cannot steer him
var fake_cursor := Vector2.INF  ## tests and demos: a world point that stands in for the mouse cursor
var sprinting := false          ## Shift held (or L3 clicked on a controller) while moving at full pace
var _sprint_latch := false      ## L3 turns the sprint on until Lofi stops
var _sprint_trail := 0.0
var _sprint_streak := 0.0
var _view_for := VIEW_FOR
var _dir16_views := false       ## the rig has the nine 16-facing views
var _dir32 := -1                ## the direction he is drawn in, 0..31 (0 = east, then clockwise; odd ones only where the move has them)
var _playing := false            ## set up and in the game
var _attacks_in := false         ## his strikes' drawings are in
var _menu_press := false         ## a menu closed just now: the button that did it does nothing here until it is let go
var calm := 0.0                  ## seconds since he last fought (nobody hunting him either): then he heals little by little
var _healing := 0.0
var aura: Node2D                 ## the green light round him while he gets health back (heal_aura.gd)
static var flasks_full := 0      ## how many flasks he carries after a rest (the level's data; none in survival) ...
var flasks := 0                  ## ... and how many are left
var _thirst := 0.0               ## he has pressed for one in the middle of something: as soon as that is over
var drinking := false            ## the flask is at his lips. He may run meanwhile
var _drink_time := 0.0
var _swing_after := false        ## he has pressed for a strike while he drank: right after it
var _pour := 0.0                 ## health that is still on its way out of the flask
var resting := false             ## he rests at a fire or wakes up: nothing moves him (Story)
var stamina := 100.0             ## what sprints, rolls and flash steps take (tuning.stamina when full)
var _stamina_wait := 0.0         ## seconds until it begins to come back
var winded := false              ## he has sprinted himself out: he runs until he has let go and has some of it back, or has all of it
var refused := 0.0               ## he has just tried something he hadn't the stamina for (the bar flashes)
var _venom := 0.0                ## seconds the assassin's poison is still in him ...
var _venom_bite := 0             ## ... what it takes of his health every second ...
var _venom_next := 0.0           ## ... and how long until it does
var _venom_show: Node2D
var _fine_views := false        ## the rig has the eight in-between views
var _aim_stick := Vector2.ZERO  ## right stick: aims facing and attacks
var face := ""                  ## expression on the rig's head (see _update_face)
var _forced_face := ""
var _face_hold := 0.0
var _idle_time := 0.0
var _next_smirk := 8.0
var _sheathe_timer := 0.0
var _move_tr := ""              ## movement transition playing: "start", "stop", "turn" or ""
var _move_tr_time := 0.0
var _turn_to := Vector2.ZERO    ## the direction a turn ends facing
var _slash: Node2D = null       ## the light of the blow he is on (SLASH; the second combo's drawings carry none)
var _after := ""                ## after the combo: "rec" (easing into the guard), "guard", "sheathe" or ""
var _after_anim := ""
var _after_time := 0.0

@onready var rig: Node2D = $Rig
@onready var hurtbox: Area2D = $Hurtbox
@onready var hitbox: Area2D = $Aim/Hitbox
@onready var hit_shape: CollisionShape2D = $Aim/Hitbox/CollisionShape2D
@onready var camera: Camera2D = $Camera2D


func _ready() -> void:
	InputSetup.ensure()
	TouchControls.ensure(get_tree())        # on-screen sticks and buttons for phones
	InputDevice.ensure(get_tree())          # which controls are in use (button tags, help lines)
	PauseMenu.ensure(get_tree())            # Esc / Start / the phone's pause button
	add_to_group("player")                 # props check whether they hide him (SeeThrough)
	if tuning == null:
		tuning = PlayerTuning.new()
	meant = MEANT.new(self)
	if second_combo():
		_moves = COMBO_2
		SLASH.load_up()
		BLAST.load_up()
		Vines.SHOW.load_up()
		_drop = COMBO_2[-1]["drop"]
	max_hp = tuning.max_hp
	hp = max_hp
	flasks_full = 0
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_mask = BLOCKED_BY                     # walls, and enemies' bodies (his swings stop at them, Hades way)
	hitbox.area_entered.connect(_on_hitbox_area_entered)
	hit_shape.disabled = true
	hit_shape.shape = hit_shape.shape.duplicate()  # each move resizes it: keep it to this Lofi
	camera.zoom = Vector2.ONE * tuning.camera_zoom   # sit back: Lofi about a seventh of the screen height, more of the world round him
	_cam_base_y = camera.position.y
	for v in rig.get_children():
		if v.has_signal("stepped"):
			v.stepped.connect(_on_step)
	_dir16_views = rig.has_node("ESE")
	LateArt.when("turns", _add_turns)
	LateArt.when("attacks", _add_attacks)
	LateArt.when("ends", func() -> void: _add_moves("ends", _playing))
	LateArt.when("vine", func() -> void: _add_moves("vine", _playing))      # (comes once he has bought it: Vines.fetch)
	if SpriteView.ROLL_LIVE:
		LateArt.when("roll", func() -> void: _add_moves("roll", _playing))
	if rig.has_node("S"):
		_view_for = VIEW_FOR_5
	_set_aim(Vector2.RIGHT, true)
	_play("idle")
	_playing = true
	add_child(LofiShadow.new())             # his own shape on the ground, frame by frame
	aura = HEAL.new()
	add_child(aura)


## The rest of his drawings, once their file is in (LateArt; at once in the editor and the tests): the eight in-between
## directions with the side steps, the strikes (on the web they are in before the game starts), and what follows a strike
## (the recoveries, the guard, putting the sword away).
func _add_turns() -> void:
	var late := _playing                          # arriving in the middle of play: a picture every few frames, so nothing hitches
	for key in SpriteView.info()["views"]:
		if SpriteView.info()["views"][key].has("only") and not rig.has_node(String(key).to_upper()):
			if late:
				await SpriteView.fetch_sheet(str(SpriteView.info()["views"][key]["sheet"]), get_tree())
				if not is_inside_tree():
					return                    # the level was left meanwhile
			var v := SpriteView.make(key)
			v.visible = false
			v.stepped.connect(_on_step)
			rig.add_child(v)
	await _add_moves("side", late)
	_fine_views = rig.has_node("D11")


func _add_attacks() -> void:
	await _add_moves("atk", _playing)
	_attacks_in = true


func _add_moves(group: String, late: bool) -> void:
	var views := rig.get_children()
	views.sort_custom(func(a: Node, b: Node) -> bool: return a.name != &"E" and b.name == &"E")   # _has_anim looks at E: it comes last
	for v in views:
		if v is SpriteView and v.view_key != "" and not SpriteView.info()["views"][v.view_key].has("only"):
			if late:
				await v.fetch(group, get_tree())
				if not is_instance_valid(self) or not is_inside_tree():
					return                    # the level was left meanwhile
			v.add_moves(group)


## The player whose moves count for "can he do this": the in-between directions only hold standing, running and sprinting.
func _full_anim() -> AnimationPlayer:
	return (rig.get_node("E") if _dir16_views else _view).get_node("Anim")


# --- Hidden behind props. Each prop draws that outline itself, clipped to its own pixels (SeeThrough); Lofi only says which sprite is his body right
# now.
var xray_amount := 0.0                   ## 0..1: how strongly any prop is showing his hidden outline (for tests)


## The body sprite on screen right now (the frame sheet, or the attack atlas during attacks), or null.
func body_sprite() -> Sprite2D:
	if _view == null:
		return null
	for n in ["BodyAtk", "Body"]:
		var s := _view.get_node_or_null(n) as Sprite2D
		if s and s.is_visible_in_tree():
			return s
	return null


func _process(_delta: float) -> void:
	xray_amount = SeeThrough.max_amount()


## "Resume" on X must not swing, B out of the menu must not roll, and the click on "New Game" is not a spot to run to.
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_menu_press = true


## Pressed just now, and meant for him?
func _pressed(action: String) -> bool:
	return not _menu_press and InputMap.has_action(action) and Input.is_action_just_pressed(action)


## Which device aims: moving the mouse hands aiming to the cursor; a controller or a finger takes it back. Keys never
## change it (W A S D go with the mouse).
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		touch_mode = true
		mouse_aim = false
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION or Time.get_ticks_msec() - TouchControls.last_touch_ms < 800:
			return                                      # a finger on a phone, seen as a mouse by the browser
		if (event as InputEventMouseMotion).relative.length() > 2.0:
			touch_mode = false
			if mouse_enabled:
				mouse_aim = true
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		# the click itself, not just the button's state at the next physics step: a quick click (a trackpad tap) can go
		# down and up inside one frame and would be missed
		if event.device == InputEvent.DEVICE_ID_EMULATION or Time.get_ticks_msec() - TouchControls.last_touch_ms < 800:
			return                                      # a finger on a phone, seen as a mouse by the browser
		if event.pressed and _mouse_ok() and not DialogueBox.active:
			mouse_aim = true
			_click_armed = true
			_set_goal(get_global_mouse_position() if not fake_cursor.is_finite() else fake_cursor)
		elif not event.pressed:
			_click_armed = false
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.4:
			mouse_aim = false
	elif event is InputEventJoypadButton and event.pressed:
		mouse_aim = false


## The real mouse may steer him (not in recorded demos, not on a phone).
func _mouse_ok() -> bool:
	return (mouse_enabled or fake_cursor.is_finite()) and not touch_mode


## The cursor is what turns him right now.
func _cursor_aims() -> bool:
	return mouse_aim and _mouse_ok()


## The cursor is the boss: no stick aims just now. (Whom he means is then only shown.)
func cursor_rules() -> bool:
	return _aim_stick == Vector2.ZERO and _cursor_aims()


## Where the aim device points (screen direction), or ZERO when nothing aims and he faces where he runs. The cursor
## right on top of him keeps the facing he has.
func _aim_device_dir() -> Vector2:
	if _aim_stick != Vector2.ZERO:
		return _aim_stick
	if _cursor_aims():
		var to := _to_cursor()
		return to if to.length() > tuning.mouse_aim_deadzone else aim
	return Vector2.ZERO


## A thumbstick, read like a person means it. Keys come through as full
## pushes and pass unchanged.
## - Barely off centre is not a push: he starts running only past tuning.stick_start, and keeps running down to the
##   smaller tuning.stick_keep (so a thumb resting near the edge of the dead zone doesn't make him stutter).
## - Letting go of a stick flicks it past the centre for a frame or two: a sudden reversal while the push is fading
##   is that flick, not a turn, so it is ignored.
var _stick_prev := Vector2.ZERO
var _stick_moving := false
var _goal := Vector2.INF            ## left-click move: the floor spot he is running to (INF = none)
var _click_armed := false           ## the left button went down in play (not the click that closed a talk box)
var _goal_best := INF               ## closest he has come to the click spot (floor px)
var _goal_stall := 0.0              ## seconds without getting closer: a spot he can't reach (behind a wall, up a cliff)
var _pad_heading := Vector2.RIGHT   ## where the right stick last pointed
var _pad_hold := 0.0                ## seconds the right stick's aim is kept after it is let go


func _stick_filter(raw: Vector2) -> Vector2:
	var mag := raw.length()
	var prev := _stick_prev
	_stick_prev = raw
	if mag >= 0.999:
		_stick_moving = true
		return raw                                   # keys, or the stick pushed all the way
	var need := tuning.stick_keep if _stick_moving else tuning.stick_start
	if mag < need:
		_stick_moving = false
		return Vector2.ZERO
	if prev.length() > mag + 0.05 and mag < 0.7 and prev != Vector2.ZERO and raw.normalized().dot(prev.normalized()) < -0.2:
		return Vector2.ZERO                          # the stick springing back past the centre
	_stick_moving = true
	return raw


## Turns him toward a screen direction like a body turns: through every direction he is drawn in, never a jump
## (tuning.turn_rate degrees a second running, turn_rate_still from a standstill).
func _turn_toward(dir: Vector2, delta: float) -> void:
	if dir == Vector2.ZERO:
		return
	var diff := angle_difference(aim.angle(), dir.angle())
	var still := velocity.length() < tuning.run_speed * 0.35
	if absf(diff) >= deg_to_rad(tuning.turn_sharp_from):
		if not _spin and velocity.length() > tuning.run_speed * 0.6:
			Fx.dust(get_parent(), global_position + aim * 14.0, aim, 6, 1.5, 0.5)      # his foot stops him: snow flies on the old way
		_spin = true
	elif absf(diff) < deg_to_rad(8.0):
		_spin = false
	var step := deg_to_rad(tuning.turn_sharp if _spin else (tuning.turn_rate_still if still else tuning.turn_rate)) * delta
	if absf(diff) <= step:
		_set_aim(dir)
	else:
		_set_aim(Vector2.from_angle(aim.angle() + signf(diff) * step))


func _physics_process(delta: float) -> void:
	_flash_cooldown = maxf(_flash_cooldown - delta, 0.0)
	_roll_cooldown = maxf(_roll_cooldown - delta, 0.0)
	_vine_wait = maxf(_vine_wait - delta, 0.0)
	_tornado_wait = maxf(_tornado_wait - delta, 0.0)
	_golem_wait = maxf(_golem_wait - delta, 0.0)
	golem_life = minf(golem_life + Golem.RESTS * delta, 1.0)
	_update_hurt_look(delta)
	_recover(delta)
	_drink(delta)
	_pour_in(delta)
	_suffer(delta)
	_breathe(delta)
	if state == State.DEAD:
		velocity = velocity.move_toward(Vector2.ZERO, tuning.decel * 0.5 * delta)
		Ground.step(self)
		return
	if sword_drawn and state != State.ATTACK:
		_sheathe_timer -= delta
		if _sheathe_timer <= 0.0:
			_set_sword_drawn(false)  # out of combat for a moment: back on his back
	# Keyboard and stick share the move actions. Like Hades there is no walk: any push past the stick's
	# deadzone runs at full pace, and the stick only sets the direction.
	var input := _stick_filter(Input.get_vector("move_left", "move_right", "move_up", "move_down"))
	if input != Vector2.ZERO:
		input = input.normalized()
	if _menu_press and not ["attack", "attack_mouse", "move_mouse", "roll", "flash_step", "vine", "tornado", "golem", "flask", "sprint_toggle"].any(
			func(a: String) -> bool: return InputMap.has_action(a) and Input.is_action_pressed(a)):
		_menu_press = false
	_aim_stick = Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down") if InputMap.has_action("aim_left") else Vector2.ZERO
	_pad_hold = maxf(_pad_hold - delta, 0.0)
	if _aim_stick != Vector2.ZERO:
		mouse_aim = false                   # the right stick (or the phone's aim stick) took over
	input = _click_move(input)              # left button held / clicked: run to the cursor (keys and sticks win)
	_strike_wait = maxf(_strike_wait - delta, 0.0)
	_pushed_ago += delta
	if input != Vector2.ZERO:
		_pushed = input
		_pushed_ago = 0.0
	meant.step(input, delta)
	if _pressed("sprint_toggle"):
		_sprint_latch = not _sprint_latch
	if input == Vector2.ZERO:
		_sprint_latch = false  # stopping ends a controller sprint

	if (DialogueBox.active or resting) and state not in [State.ATTACK, State.FLASH_STEP, State.ROLL, State.VINE, State.TORNADO]:
		# talking: stand still (ease to a stop), no attacks or dashes; the idle keeps breathing
		_swing_after = false
		velocity = velocity.move_toward(Vector2.ZERO, tuning.decel * delta)
		Ground.step(self)
		_update_state_and_animation()
		_update_face(delta)
		return
	var can_act := state not in [State.ATTACK, State.FLASH_STEP, State.ROLL, State.VINE, State.TORNADO]
	_thirst = maxf(_thirst - delta, 0.0)
	if _pressed("flask") and flasks_full > 0 and not drinking and _pour <= 0.0:      # (twice in a row is once)
		_thirst = 0.6
	if state != State.ATTACK:
		_combo_grace -= delta
		if _combo_grace <= 0.0:
			_combo_next = 0  # waited too long: the combo starts over
	var mouse_attack := _mouse_ok() and _pressed("attack_mouse")   # right click
	var attack_pressed := (_pressed("attack") or mouse_attack) and _attacks_in
	# the roll's button; until its drawings are in, the same press is a flash step, as it was before there was a roll
	var dodge := _pressed("roll")
	if _pressed("golem") and Golem.one(get_tree()) != null:
		Golem.one(get_tree()).leave()            # (it costs him nothing: he can go on with whatever he is doing)
	if state == State.VINE or state == State.TORNADO:
		pass                                 # the sword is on its way into the ground, or he is whirling: _process_vines, _process_tornado say when he is free again
	elif _pressed("tornado") and state != State.ROLL and state != State.FLASH_STEP and knows_tornado() and _tornado_wait <= 0.0:
		if mouse_attack or _cursor_aims():
			mouse_aim = true
		_goal = Vector2.INF
		_start_tornado(_at_foe(_attack_dir(input), true))
	elif _pressed("golem") and state != State.ROLL and state != State.FLASH_STEP and can_call_golem():
		_goal = Vector2.INF
		_start_vines(_attack_dir(input), true)
	elif _pressed("vine") and state != State.ROLL and state != State.FLASH_STEP and knows_vines() and _vine_wait <= 0.0:
		if mouse_attack or _cursor_aims():
			mouse_aim = true
		_goal = Vector2.INF
		_start_vines(_at_foe(_attack_dir(input), true))
	elif dodge and can_roll():
		if state == State.ROLL and _roll_time < _anim_length("roll") * tuning.roll_cancel:
			_roll_then = "roll"
		elif state != State.FLASH_STEP and _roll_cooldown <= 0.0 and _has_stamina(tuning.roll_stamina):
			_goal = Vector2.INF
			_start_roll(input)
	elif (_pressed("flash_step") or (dodge and not can_roll())) and _can_flash_step() and _has_stamina(tuning.flash_stamina):
		var dir := input
		if dir == Vector2.ZERO and _cursor_aims():
			dir = _to_cursor().normalized()  # standing still: dash toward the cursor
		_goal = Vector2.INF                  # a dash ends a click-move; holding the button picks it up again
		_start_flash_step(dir)
	elif _thirst > 0.0 and can_act and not drinking and hp < max_hp and _pour <= 0.0:
		_thirst = 0.0
		if flasks > 0:
			_start_drink()
		else:
			drank.emit()                     # (there is nothing left: Story says where to fill them)
	elif attack_pressed and state == State.ROLL:
		_roll_then = "attack"
	elif attack_pressed and state == State.ATTACK:
		_combo_queued = true  # buffered: the next move starts when this one allows it
		_queued_way = _attack_dir(input)
	elif (attack_pressed or _swing_after) and can_act:
		if mouse_attack:
			mouse_aim = true
		_swing_after = drinking or _strike_wait > 0.0      # first he drinks, then he swings
		if not _swing_after:
			_goal = Vector2.INF              # swinging stops a click-move (PoE2: you plant and swing)
			_start_attack(_attack_dir(input))
	if state not in [State.IDLE, State.RUN]:
		drinking = false                     # a roll, a flash step, the vines or the tornado: nothing has gone out of the flask yet
		_swing_after = false

	match state:
		State.FLASH_STEP:
			_process_flash_step(delta)
		State.ROLL:
			_process_roll(delta, input)
		State.VINE:
			_process_vines(delta, input)
		State.TORNADO:
			_process_tornado(delta, input)
		State.ATTACK:
			_process_attack(delta, input)
		_:
			_process_move(delta, input)

	Ground.step(self)
	if state == State.ATTACK:
		_attack_steps()
	_update_state_and_animation()
	_update_face(delta)


# --- Facing -------------------------------------------------------------------------------

## Screen direction -> velocity with the floor's foreshortening (up/down a little slower).
func _screen_velocity(dir: Vector2, speed: float) -> Vector2:
	return Vector2(dir.x, dir.y * tuning.vertical_speed_scale) * speed


## Turn to face a screen direction (used when someone talks to him).
func face_toward(dir: Vector2) -> void:
	_set_aim(dir, true)


func _set_aim(dir: Vector2, force := false) -> void:
	if dir == Vector2.ZERO:
		return
	aim = dir.normalized()
	# Direction on the floor (undo the squash), used to place the hit.
	var ground := Vector2(aim.x, aim.y / ISO_Y).normalized()
	hitbox.position = Vector2(ground.x, ground.y * ISO_Y) * tuning.attack_reach
	var sector: String = SECTORS[posmod(roundi(aim.angle() / (PI / 4.0)), 8)]
	var changed := sector != facing
	facing = sector
	if _dir16_views:
		# Stay on the current facing until the aim is clearly past its edge, so a stick held on a
		# boundary does not flicker between two facings.
		var a := aim.angle()
		var step := 1 if _fine_views and _anim_name in TURNS_IN else 2
		var half := 5.625 * step
		var on_step := _dir32 >= 0 and _dir32 % step == 0
		var keep := on_step and absf(angle_difference(a, deg_to_rad(_dir32 * 11.25))) <= deg_to_rad(half + tuning.facing_deadband * half / 11.25)
		if force or not keep:
			var k := posmod(roundi(rad_to_deg(a) / (11.25 * step)) * step, 32)
			if force or k != _dir32:
				_dir32 = k
				@warning_ignore("integer_division")
				_show_view(DIR16_VIEW[k / 2] if k % 2 == 0 else FINE_VIEW[k / 2], k > 8 and k < 24)
	elif changed or force:
		_show_view(_view_for[sector][0], _view_for[sector][1])


func _show_view(view_name: String, mirrored: bool) -> void:
	rig.scale.x = -1.0 if mirrored else 1.0
	var new_view: Node2D = rig.get_node(view_name)
	if new_view == _view:
		return
	var pos := 0.0
	var speed := 1.0
	if _view:
		var old_anim: AnimationPlayer = _view.get_node("Anim")
		pos = old_anim.current_animation_position if old_anim.is_playing() else 0.0
		speed = old_anim.speed_scale
		old_anim.stop()
	for v in rig.get_children():
		v.visible = v == new_view
	_view = new_view
	var anim: AnimationPlayer = _view.get_node("Anim")
	anim.speed_scale = speed
	anim.play(_anim_name)
	anim.seek(minf(pos, anim.current_animation_length), true)
	_sync_sheet(_anim_name)


func _play(anim_name: String, blend := -1.0) -> void:
	if _dir32 % 2 == 1 and not anim_name in TURNS_IN:       # this move is only drawn in 16 directions: the nearest of them
		(_view.get_node("Anim") as AnimationPlayer).stop()
		_anim_name = anim_name
		_set_aim(aim, true)
	_anim_name = anim_name
	var anim: AnimationPlayer = _view.get_node("Anim")
	if anim_name == "attack" or anim_name == "flash_step" or anim_name == "roll" or anim_name.begins_with("atk_") or anim_name.begins_with("run_"):
		anim.stop()  # one-shots always start from their first frame
		var move_frames := anim_name.begins_with("atk_") and not anim_name.begins_with("atk_rec") and anim_name != "atk_guard" and anim_name != "atk_sheathe"
		anim.speed_scale = tuning.combo_speed if move_frames else 1.0
	anim.play(anim_name, blend)
	_sync_sheet(anim_name)


# --- Moving ---------------------------------------------------------------------------------

func _process_move(delta: float, input: Vector2) -> void:
	var want_sprint := (Input.is_action_pressed("sprint") or _sprint_latch) and not winded
	var heading := _heading()
	var forward := heading == Vector2.ZERO or input == Vector2.ZERO or input.normalized().dot(heading) > 0.7
	sprinting = want_sprint and input != Vector2.ZERO and _has_anim("sprint") and forward
	if sprinting:
		_spend(tuning.sprint_stamina * delta)
		if stamina <= 0.0:                          # out of breath: he runs on
			winded = true
			sprinting = false
			_sprint_latch = false
			out_of_breath.emit()
	if _update_after(delta, input):
		velocity = velocity.move_toward(Vector2.ZERO, tuning.decel * delta)  # planted while he recovers, guards or sheathes
		if _after == "guard" or _after == "sheathe":
			_turn_toward(_aim_device_dir(), delta)   # on guard he turns to face what he aims at
		return
	_update_move_transition(delta, input)
	match _move_tr:
		"stop":
			var along := _travel_speed("run_stop")
			if along >= 0.0:
				# carried exactly as the clip travelled, so the planted foot stays put
				var ground := Vector2(aim.x, aim.y / ISO_Y).normalized()
				velocity = Vector2(ground.x, ground.y * ISO_Y) * along * _px_per_m()
			else:
				# no travel data: slide to a halt over stop_slide_time while the clip settles him
				velocity = velocity.move_toward(Vector2.ZERO, tuning.run_speed / maxf(tuning.stop_slide_time, 0.05) * delta)
		"turn":
			_turn_move(delta)
		_:
			var go := input
			var push := 1.0
			if input != Vector2.ZERO and heading == Vector2.ZERO and tuning.turn_arc:
				var still := velocity.length() < tuning.run_speed * 0.35
				_turn_toward(input, delta)               # turn first, then run the way he faces: feet and body go together
				if _spin:                                    # back, or nearly: he goes there from the first step, and is round a moment later
					pass
				elif still:                                  # setting off: he pivots, and only pushes off once he faces that way
					push = smoothstep(0.1, 0.6, aim.dot(input))
				else:
					go = aim
			_steer(delta, go, (tuning.sprint_speed_scale if sprinting else 1.0) * _facing_speed(input, heading) * push)
	_sprint_blur(delta, input)
	if _move_tr == "turn":
		if input != Vector2.ZERO:
			_turn_to = input  # the clip turns him; the facing switches when it ends
	elif input != Vector2.ZERO:
		var h := _heading()
		if h != Vector2.ZERO or not tuning.turn_arc:
			_turn_toward(h if h != Vector2.ZERO else input, delta)  # he faces what aims, else where he runs
	else:
		_turn_toward(_rest_aim_dir(), delta)      # standing: the right stick turns him (the cursor only if tuned to)


## After the combo: the move's recovery eases him into the guard (planted; moving only cuts it short once he is mostly up), he holds the guard, and after
## sheathe_delay puts the katana on his back. Returns true while it holds him in place.
func _update_after(delta: float, input: Vector2) -> bool:
	if _after == "":
		return false
	_after_time += delta
	match _after:
		"rec":
			var length := _anim_length(_after_anim)
			if input != Vector2.ZERO and _after_time >= length * tuning.recover_cancel:
				_after = ""
				return false
			if _after_time >= length:
				_after = "guard" if _has_anim("atk_guard") else ""
				_after_time = 0.0
		"guard":
			if input != Vector2.ZERO:
				_after = ""
				return false
			if _after_time >= tuning.sheathe_delay and _has_anim("atk_sheathe"):
				_after = "sheathe"
				_after_time = 0.0
		"sheathe":
			if input != Vector2.ZERO:
				_after = ""
				return false
			if _after_time >= _anim_length("atk_sheathe"):
				_after = ""
				_set_sword_drawn(false)
	return _after != ""


## Show the sheet this animation draws from: the attack atlas (atk_*) or the body sheet. Each animation also
## switches them with a key at its start, but a blended start skips that key, so the last attack frame stayed on
## screen for a whole idle or run cycle.
func _sync_sheet(anim_name: String) -> void:
	var body := _view.get_node_or_null("Body") as CanvasItem
	var atk := _view.get_node_or_null("BodyAtk") as CanvasItem
	if body and atk:
		var on_atk := SpriteView.on_packed_sheet(anim_name)
		atk.visible = on_atk
		body.visible = not on_atk


## Movement transitions (start, stop, turn): one-shot clips between standing and running, so a change of
## movement reads as a change of weight instead of an instant switch. Input that goes against a clip cancels it
## (letting go during a start, pushing a direction during a stop). No clip rendered: no change.
func _update_move_transition(delta: float, input: Vector2) -> void:
	var speed := velocity.length()
	if _move_tr != "":
		_move_tr_time += delta
		var cancel := (_move_tr == "start" and input == Vector2.ZERO) or (_move_tr == "stop" and input != Vector2.ZERO)
		if not cancel and _move_tr_time < _anim_length(MOVE_TR[_move_tr]):
			return
		if _move_tr == "turn":
			_set_aim(_turn_to, true)
		_move_tr = ""
	if not tuning.move_transitions:
		return
	if _heading() != Vector2.ZERO and not (input == Vector2.ZERO and _anim_name in ["run", "sprint"]):
		return                     # facing what aims he backs off or steps aside instead of turning round
	if input == Vector2.ZERO:
		if state == State.RUN and speed > tuning.run_speed * 0.6 and _has_anim("run_stop"):
			_begin_move_tr("stop")
	elif state == State.IDLE and speed < 20.0:
		if _has_anim("run_start"):
			_begin_move_tr("start")
	elif speed > tuning.run_speed * 0.6 and _has_anim("run_turn"):
		var want := _screen_velocity(input, 1.0)
		if absf(rad_to_deg(want.angle_to(velocity))) >= tuning.turn_angle:
			_turn_to = input
			_begin_move_tr("turn")


## An attack or a dash ends a start/stop/turn; a turn first switches his facing to where he was turning.
func _cancel_move_tr() -> void:
	if _move_tr == "turn" and _turn_to != Vector2.ZERO:
		_set_aim(_turn_to, true)
	_move_tr = ""


func _begin_move_tr(kind: String) -> void:
	_move_tr = kind
	_move_tr_time = 0.0
	if kind == "stop" or kind == "turn":
		Fx.dust(get_parent(), global_position + aim * 14.0, aim, 6, 1.5, 0.5)  # the planted foot kicks up snow


## A turn: brake along the old direction for the first part of the clip, then push off the new way.
func _turn_move(delta: float) -> void:
	var travels = _view.get("travels")
	if travels is Dictionary and travels.has("run_turn"):
		# carried exactly as the clip travelled: on along his first facing, then back the other way
		var t: Array = travels["run_turn"]
		var i := clampi(int(_move_tr_time * 30.0), 0, t.size() - 2)
		var ground := Vector2(aim.x, aim.y / ISO_Y).normalized()
		velocity = Vector2(ground.x, ground.y * ISO_Y) * (float(t[i + 1]) - float(t[i])) * 30.0 * _px_per_m()
		return
	var length := _anim_length("run_turn")
	var brake := length * tuning.turn_pivot
	if _move_tr_time < brake:
		velocity = velocity.move_toward(Vector2.ZERO, tuning.run_speed / maxf(brake, 0.05) * delta)
	else:
		var target := _screen_velocity(_turn_to, tuning.run_speed * (tuning.sprint_speed_scale if sprinting else 1.0))
		velocity = velocity.move_toward(target, tuning.run_speed / maxf(length - brake, 0.05) * delta)


## Metres per second the transition clip travels at this moment (from its per-frame travel), or -1 without data.
func _travel_speed(anim_name: String) -> float:
	var travels = _view.get("travels")
	if not (travels is Dictionary) or not travels.has(anim_name):
		return -1.0
	var t: Array = travels[anim_name]
	var i := clampi(int(_move_tr_time * 30.0), 0, t.size() - 2)
	return maxf(float(t[i + 1]) - float(t[i]), 0.0) * 30.0


func _anim_length(anim_name: String) -> float:
	var anim := _full_anim()
	return anim.get_animation(anim_name).length if anim.has_animation(anim_name) else 0.0


## The sprint's speed blur: faint cool afterimages streaming behind him, and wind streaks now and then.
func _sprint_blur(delta: float, input: Vector2) -> void:
	if not sprinting or velocity.length() < tuning.run_speed * 1.1:
		_sprint_trail = 0.0
		return
	_sprint_trail -= delta
	if _sprint_trail <= 0.0:
		_sprint_trail = tuning.sprint_trail_interval
		_spawn_afterimage(Color(0.82, 0.9, 1.0, 0.3), tuning.sprint_trail_life, false)
	_sprint_streak -= delta
	if _sprint_streak <= 0.0:
		_sprint_streak = 0.12
		Fx.streaks(get_parent(), global_position, input.normalized())


## Screen direction from Lofi's feet to the mouse cursor.
func _to_cursor() -> Vector2:
	if fake_cursor.is_finite():
		return fake_cursor - global_position
	return get_global_mouse_position() - global_position


## Where he faces while he moves: the controller's right stick when it is pushed (twin-stick: he faces it and side steps
## or backs off). ZERO otherwise (the mouse, keys, the left stick, phones): he faces where he runs. Until 18 Dec the
## cursor did this too (W ran toward it); the director swapped that for PoE2's left-click move.
func _heading() -> Vector2:
	if _aim_stick.length() > tuning.steer_stick and not touch_mode:
		_pad_heading = _aim_stick.normalized()
		_pad_hold = tuning.aim_hold
		return _pad_heading
	if _pad_hold > 0.0:
		return _pad_heading                                 # the stick springing back to centre is not a new aim
	return Vector2.ZERO


## What turns him while he stands: the right stick (or the phone's aim stick); the cursor only with
## tuning.face_cursor_at_rest (PoE2 leaves him facing the way he last ran or swung).
func _rest_aim_dir() -> Vector2:
	if _aim_stick != Vector2.ZERO or tuning.face_cursor_at_rest:
		return _aim_device_dir()
	return Vector2.ZERO


## Left-click move, Path of Exile 2's way: while the left button is held he runs toward the cursor and follows it; let
## go (or just click) and he carries on to that spot and stops there. Keys or a stick take over at once. Returns the
## move input.
func _click_move(input: Vector2) -> Vector2:
	var held := _mouse_ok() and InputMap.has_action("move_mouse") and Input.is_action_pressed("move_mouse")
	if held and _pressed("move_mouse") and not DialogueBox.active:
		_click_armed = true                   # (tests and demos press the action; real clicks also arrive in _input)
	if not held:
		_click_armed = false
	if input != Vector2.ZERO:
		_goal = Vector2.INF
		return input
	if _click_armed:
		mouse_aim = true
		if state != State.ATTACK and state != State.FLASH_STEP:
			_set_goal(global_position + _to_cursor())
	if not _goal.is_finite():
		_round = Vector2.INF
		return Vector2.ZERO
	var to := _goal - global_position
	var floor_dist := Vector2(to.x, to.y / ISO_Y).length()
	if floor_dist <= _arrive_floor_px():
		if not _click_armed:
			_goal = Vector2.INF               # arrived
		return Vector2.ZERO
	var by := _way_round(to)
	if by.is_finite():
		_goal_stall = 0.0
		_goal_best = INF
		return Vector2(by.x, by.y / tuning.vertical_speed_scale).normalized()
	# No pathfinding beyond that one corner: a spot he stops getting closer to is out of reach, so he gives up on it
	# instead of running on the spot against a wall or a cliff. Held, the button keeps him pushing like a key would.
	if floor_dist < _goal_best - 2.0:
		_goal_best = floor_dist
		_goal_stall = 0.0
	elif (state == State.RUN or state == State.IDLE) and _move_tr != "turn":      # (a sharp turn first brakes for 0.4 s: until 29 Dec that alone lost him the click)
		_goal_stall += get_physics_process_delta_time()
		if _goal_stall > tuning.click_give_up and not _click_armed:
			_goal = Vector2.INF
			return Vector2.ZERO
	# undo the up/down slow-down so he heads straight at the spot (keys bend the same way, see _screen_velocity)
	return Vector2(to.x, to.y / tuning.vertical_speed_scale).normalized()


## Something small lies between him and the spot, and he stands against it: he goes to one corner beside it, on the shorter side, and on from
## there. Only the mouse does this (keys and sticks mean a direction, not a place), and only once he really stands still. INF = straight on.
const ROUND_AFTER := 0.1                ## seconds he has to stand there first
const ROUND_MOST := 1.8                 ## seconds one corner may take
const ROUND_FAR := 480.0                ## px: a corner further away than that belongs to a wall of the world
const ROUND_LOOK := 240.0               ## px that have to be free behind the corner while the button is held
var _round := Vector2.INF               ## the corner he is on his way to
var _round_t := 0.0
var _round_want := Vector2.ZERO         ## the way he wanted when he set out
var _round_side := 0.0                  ## which side he took; kept for a moment, so he never goes to and fro
var _round_side_t := 0.0
var _stands := 0.0                      ## seconds he has been standing against something


func _way_round(to: Vector2) -> Vector2:
	var delta := get_physics_process_delta_time()
	_round_side_t = maxf(_round_side_t - delta, 0.0)
	if state != State.RUN and state != State.IDLE:
		_round = Vector2.INF
		_stands = 0.0
		return Vector2.INF
	var no_nearer := get_real_velocity().length() < 60.0 or not _click_armed and _goal_stall > 0.1
	_stands = _stands + delta if get_slide_collision_count() > 0 and no_nearer else 0.0
	var on := to.limit_length(ROUND_LOOK) if _click_armed else to.limit_length(maxf(to.length() - 12.0, 1.0))
	if _round.is_finite():
		_round_t += delta
		var left := _round - global_position
		if left.length() > 14.0 and _round_t < ROUND_MOST and _stands < 0.15 and (not _click_armed or absf(_round_want.angle_to(to)) < 0.7) and not _free(global_position, on, 4.0):
			return left
		_round = Vector2.INF
		_stands = 0.0
		return Vector2.INF
	if _stands < ROUND_AFTER:
		return Vector2.INF
	_stands = -0.25                       # nothing found: not again in the next quarter of a second
	if _free(global_position, on, -1.5):  # it is an enemy he stands against
		return Vector2.INF
	if not _ground_behind(to.normalized(), 40.0 if _click_armed else on.length(), 420.0 if _click_armed else on.length()):      # a wall of the world: he stays there, like with a key
		return Vector2.INF
	var most := 15 if _click_armed else 19                        # (held: never back the way he came)
	var reach := 340.0 if _click_armed else ROUND_FAR
	var keep := _round_side if _round_side_t > 0.0 else 0.0
	var best := INF
	for n in range(2, 2 * most + 2):      # 1, -1, 2, -2 and so on: small turns first
		@warning_ignore("integer_division")
		var i := n / 2 * (1 if n % 2 == 0 else -1)
		if keep * i < 0.0:
			continue
		var way := to.normalized().rotated(deg_to_rad(7.0 * i))
		var room := _room(global_position, way * reach, -1.5) * reach
		var far := 30.0
		while far <= room:
			var rest := on if _click_armed else on - way * far
			var length := _on_floor(way * far) + _on_floor(rest)
			if length < best and _free(global_position + way * far, rest, 2.0):
				best = length
				_round = global_position + way * far
				_round_side = signf(i)
			far += 30.0
	if not _round.is_finite():
		return Vector2.INF
	_stands = 0.0
	_round_t = 0.0
	_round_want = to
	_round_side_t = 2.5
	return _round - global_position


## Is there ground again behind what he stands against, or does the world end here? The edge of the ground is made of lines: an odd number of them on the way
## means beyond it. (Solid things are whole shapes and don't count.) Looks from `far` to `last` px away.
func _ground_behind(dir: Vector2, far: float, last: float) -> bool:
	var space := get_world_2d().direct_space_state
	var from := global_position + Ground.FEET
	var lines := 0
	var at := 0.0
	while far <= last:
		while at < far:
			var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(from + dir * at, from + dir * far, 1))
			if hit.is_empty():
				break
			var who := hit["collider"] as CollisionObject2D
			if who and who.shape_owner_get_shape(who.shape_find_owner(hit["shape"]), 0) is ConcavePolygonShape2D:
				lines += 1
			at = from.distance_to(hit["position"]) + 0.5
		at = far
		if lines % 2 == 0 and _free(global_position + dir * far, Vector2.ZERO):
			return true
		far += 20.0
	return false


static func _on_floor(v: Vector2) -> float:
	return Vector2(v.x, v.y / ISO_Y).length()


## How much of this way his body has free (0 to 1); walls only, not enemies.
func _room(from: Vector2, way: Vector2, wider := 0.0) -> float:
	var own := $CollisionShape2D as CollisionShape2D
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = own.shape
	if wider != 0.0:
		var c := CapsuleShape2D.new()
		c.radius = (own.shape as CapsuleShape2D).radius + wider
		c.height = (own.shape as CapsuleShape2D).height + 2.0 * wider
		q.shape = c
	q.collision_mask = 1
	q.transform = Transform2D(own.rotation, from + own.position)
	var space := get_world_2d().direct_space_state
	if not space.intersect_shape(q, 1).is_empty():      # (asked before the way is set: with it, it means the whole way)
		return 0.0
	q.motion = way
	return space.cast_motion(q)[0]


func _free(from: Vector2, way: Vector2, wider := 0.0) -> bool:
	return _room(from, way, wider) >= 1.0


func _set_goal(p: Vector2) -> void:
	if not _goal.is_finite() or p.distance_to(_goal) > 24.0:
		_goal_best = INF                      # a new spot: count his progress afresh
		_goal_stall = 0.0
		_round = Vector2.INF
		_round_side_t = 0.0
	_goal = p


## How close counts as there: at a full run he lets go early by as far as the stop clip carries him, so he plants on
## the spot instead of sliding past it.
func _arrive_floor_px() -> float:
	var r := tuning.click_arrive
	if state == State.RUN and velocity.length() > tuning.run_speed * 0.6 and tuning.move_transitions and _has_anim("run_stop"):
		var travels = _view.get("travels")
		if travels is Dictionary and travels.has("run_stop"):
			var t: Array = travels["run_stop"]
			r = maxf(r, (float(t[t.size() - 1]) - float(t[0])) * _px_per_m())
		else:
			r = maxf(r, tuning.run_speed * tuning.stop_slide_time * 0.5)
	return r


## Moving against the way he faces: forward runs at full pace, side steps and backing off a little
## slower, as people do (and as the strafe / backpedal clips travel).
func _facing_speed(input: Vector2, heading: Vector2) -> float:
	if heading == Vector2.ZERO or input == Vector2.ZERO:
		return 1.0
	var c := input.normalized().dot(heading)              # 1 forward, 0 sideways, -1 backward
	if c >= 0.0:
		return lerpf(tuning.strafe_speed_scale, 1.0, c)
	return lerpf(tuning.strafe_speed_scale, tuning.back_speed_scale, -c)


func _steer(delta: float, input: Vector2, speed_scale: float) -> void:
	var target := _screen_velocity(input, tuning.run_speed * speed_scale)
	var rate := tuning.accel if input != Vector2.ZERO else tuning.decel
	if velocity.dot(target) < 0.0:
		rate *= tuning.turn_grip
	velocity = velocity.move_toward(target, rate * delta)


# --- Sword combo ----------------------------------------------------------------------------

## Where a move aims: whatever aims (the cursor, the right stick, the phone's aim stick), else the way he is
## running or was pushed a moment ago (a flick of the thumb is over sooner than the blow begins), else the way he already faces.
func _attack_dir(input: Vector2) -> Vector2:
	var a := _aim_device_dir()
	if a != Vector2.ZERO:
		return a
	return input if input != Vector2.ZERO or _pushed_ago > tuning.push_memory else _pushed


func _start_attack(dir: Vector2) -> void:
	_set_sword_drawn(true)
	_begin_move(_combo_next if _combo_grace > 0.0 else 0, dir)


## The way to whoever he means (soft_target.gd) for a blow that begins now; when that is nobody, or the cursor aims, the way he has been given.
## further: the vines and the tornado. With the stick let go and nobody marked they look all round him, as far as they get.
func _at_foe(dir: Vector2, further := false) -> Vector2:
	if cursor_rules():
		return dir
	var e := meant.look(dir)
	if e == null and further and dir == Vector2.ZERO:
		e = meant.look(dir, true)
	return _nearest_of(e) - global_position if e else dir


## The way to the enemy a strike is meant for: the nearest one roughly where he is going. (23 Dec: pushed a little aside, an enemy
## slipped out of the combo and the last strikes went past him.) Aimed with the mouse or the right stick it only corrects a little.
## foes = false: only a fox or the straw dummy. The enemies have had their turn already (_at_foe), and it was none of them.
func _seek(way: Vector2, foes := true) -> Vector2:
	var fwd := Vector2(way.x, way.y / ISO_Y)
	var give := deg_to_rad(tuning.seek_angle if _aim_device_dir() == Vector2.ZERO else tuning.seek_angle_aimed)
	var best := INF
	var found := Vector2.ZERO
	for group in ["enemies", "stops_lunge"]:
		for e in get_tree().get_nodes_in_group(group):
			if not (e is Node2D) or e == self or not foes and "target" in e:
				continue
			var d := _nearest_of(e) - global_position
			var fd := Vector2(d.x, d.y / ISO_Y)
			var l := fd.length()
			if l < 1.0 or l > tuning.seek_range:
				continue
			var off := absf(fwd.angle_to(fd))
			var worth := off / give + l / tuning.seek_range
			if off < give and worth < best:
				best = worth
				found = d.normalized()
		if found != Vector2.ZERO:
			break                                  # whoever fights back comes before the straw dummy beside him
	return found


## Where a blade meets it: somebody as long as the mammoth says himself which spot is nearest, everyone else is where he stands.
func _nearest_of(e: Node2D) -> Vector2:
	return e.near_point(global_position) if e.has_method("near_point") else e.global_position


## The combo that goes with the drawings that are there.
static func second_combo() -> bool:
	return int((SpriteView.info().get("anims", {}) as Dictionary).get("atk_1", {}).get("frames", 0)) == 13


func _begin_move(index: int, dir: Vector2) -> void:
	_end_move_visuals()
	_after = ""
	_cancel_move_tr()  # attacking mid-turn faces the way he was turning
	var to := _at_foe(dir)
	_set_aim(to)  # every move can turn: at whoever the player means, or where he is pushing
	_longer = 1.0
	if cursor_rules() or meant.foe() == null:
		_set_aim(_seek(aim, cursor_rules() or tuning.target_range <= 0.0))      # and the cut finds whoever stands there
	else:
		_longer = lerpf(1.0, tuning.target_lunge, clampf(inverse_lerp(tuning.seek_range, tuning.target_near, Vector2(to.x, to.y / ISO_Y).length()), 0.0, 1.0))
	state = State.ATTACK
	_was_running = false
	combo_index = index
	_combo_queued = false
	_attack_time = 0.0
	_hit_window = -1
	_hold_left = 0.0
	_holds_done.clear()
	_antic_done.clear()
	_hit_this_swing.clear()
	hit_shape.set_deferred("disabled", true)  # off until this move's first strike
	_sheathe_timer = tuning.sheathe_delay
	var move: Dictionary = _moves[index]
	# this move's hit area, on the floor in front of him
	if move.has("areas"):
		_set_area(move["areas"][0][0], move["areas"][0][1])
	else:
		_set_area(move["reach"], move["size"])
	# the lunge: his forward travel, spread over the strikes
	var px := float(move.get("lunge", 0.0)) * _px_per_m() * tuning.combo_lunge_scale      # (the second combo follows its drawn path instead)
	var t := float(move["hits"][-1][1]) / 30.0 / tuning.combo_speed
	_lunge = _screen_velocity(aim, px / t) * _longer if not move.get("slam", false) else Vector2.ZERO
	velocity = _lunge
	_play(move["anim"] if _has_anim(move["anim"]) else "attack")
	if _moves == COMBO_2 and _dir16_views:
		var a := deg_to_rad(_dir32 * 11.25)            # the way he is drawn, which can be a few degrees beside his aim
		_slash = SLASH.cut(get_parent(), move["anim"], global_position, Vector2(cos(a), sin(a) / ISO_Y), rig.scale.x < 0.0, _px_per_m())
	_atk_step_dist = 0.0
	_atk_last_pos = global_position
	if move.get("slam", false):
		_slam_start()
	else:
		_attack_prints_stance(0.75)                   # he plants his feet for the swing
	attacked.emit()


## Where a strike hits: a patch of floor, so far ahead of him and so big (px on the screen).
func _set_area(reach: float, size: Vector2) -> void:
	(hit_shape.shape as RectangleShape2D).size = size
	var ground := Vector2(aim.x, aim.y / ISO_Y).normalized()
	hitbox.position = Vector2(ground.x, ground.y * ISO_Y) * reach


## Metres he has gone forward at drawing f of a move with a drawn path.
static func _way(path: Array, f: float) -> float:
	var k := clampi(int(f), 0, path.size() - 1)
	return lerpf(float(path[k]), float(path[mini(k + 1, path.size() - 1)]), clampf(f - k, 0.0, 1.0))


func _process_attack(delta: float, input: Vector2) -> void:
	var move: Dictionary = _moves[combo_index]
	if _slam_hidden > 0.0:
		_slam_hidden -= delta
		velocity = Vector2.ZERO
		if _slam_hidden <= 0.0:
			_slam_appear()
		return
	var rate := tuning.combo_speed
	if move.get("slam", false):
		# the slam's three beats each have their own length (not sped up): hang, dive, the held landing
		var f0 := _attack_time * 30.0
		if f0 < float(_drop[0]):
			rate = float(_drop[0]) / 30.0 / tuning.slam_hang
		elif f0 < float(_drop[1]):
			rate = float(_drop[1] - _drop[0]) / 30.0 / tuning.slam_dive
		else:
			rate = float(int(move["end"]) - _drop[1]) / 30.0 / tuning.slam_hold
	elif move.has("path"):
		rate = tuning.sword_speed                # drawn at its final speed, beats and all
	else:
		# a human swing has a beat: a slower coil into the
		# strike, a fast snap through it, a short freeze on the strike pose, then the recovery
		var f1 := _attack_time * 30.0
		var hs: Array = move["hits"]
		if _hold_left > 0.0:
			_hold_left -= delta
			rate = 0.0
		elif f1 < float(hs[0][0]):
			rate *= tuning.windup_rate
		elif hs.any(func(w): return f1 >= float(w[0]) and f1 < float(w[1]) + 1.0):
			rate *= tuning.strike_rate
		else:
			rate *= tuning.recover_rate
	var anim: AnimationPlayer = _view.get_node("Anim")
	if anim.speed_scale != 0.0:
		anim.speed_scale = 0.0  # the move's clock picks the drawing (pose to pose, below), not the player
	var f_was := _attack_time * 30.0
	_attack_time += delta * rate
	var f := _attack_time * 30.0
	if anim.current_animation != "":
		anim.seek((_pose_frame(move, f) + 0.01) / 30.0, true)
	var hits: Array = move["hits"]
	# travel: the lunge carries him through the strikes, then he slows (a little steering allowed)
	if _hold_left > 0.0:
		velocity = velocity.move_toward(Vector2.ZERO, tuning.decel * delta)
	elif move.get("slam", false) and f < float(_drop[1]):
		# the hang drifts toward the target, the dive comes down on it at an angle
		var px := tuning.slam_drift / tuning.slam_hang if f < float(_drop[0]) else tuning.slam_dive_forward / tuning.slam_dive
		velocity = _screen_velocity(aim, px * _slam_carry * _px_per_m() * tuning.combo_lunge_scale)
	elif move.has("path"):
		velocity = Vector2.ZERO if _enemy_ahead() else _screen_velocity(aim, (_way(move["path"], f) - _way(move["path"], f_was)) * _longer * _px_per_m() / delta)
	elif f < float(hits[-1][1]) and _lunge != Vector2.ZERO:
		velocity = Vector2.ZERO if _enemy_ahead() else _lunge
	else:
		# recovery: planted; recover_steer > 0 allows a little drift
		velocity = velocity.move_toward(_screen_velocity(input, tuning.run_speed * tuning.attack_move_scale * tuning.recover_steer), tuning.decel * delta)
	if move.get("slam", false):
		_slam_update(f)
	if is_instance_valid(_slash):
		_slash.feed(f, global_position + Vector2(0, rig.position.y), global_position)
	if move.has("land") and f_was < float(move["land"]) and f >= float(move["land"]):      # down again, deep in the snow
		_attack_prints_stance(1.0)
		Fx.dust(get_parent(), global_position, Vector2.ZERO, 6, 1.2)
		_shake(0.5)
	# strikes: each one can hit a target once, so the double swing can hit twice
	var w := -1
	for i in hits.size():
		if f >= float(hits[i][0]) and f < float(hits[i][1]) + 1.0:
			w = i
	if w != _hit_window:
		_hit_window = w
		if w >= 0:
			_hit_this_swing.clear()
			if move.has("areas"):
				_set_area(move["areas"][w][0], move["areas"][w][1])
				Sound.at(move["sounds"][w], self, 1.0, 1.08)
				if move.has("land"):                                   # off the ground, forward
					Fx.streaks(get_parent(), global_position, aim)
					Fx.dust(get_parent(), global_position, -aim, 4)
				_attack_print(global_position + _ground_dir() * 10.0, _atk_left_foot, 1.0)
				_atk_left_foot = not _atk_left_foot
			elif not move.get("slam", false):
				Sound.at(["swing", "kick", "spin", "swing"][combo_index], self, 1.0, [1.0, 1.0, 1.0, 0.9][combo_index])
				_attack_print(global_position + _ground_dir() * 10.0, _atk_left_foot, 1.0)   # the strike: front foot drives in
				_atk_left_foot = not _atk_left_foot
		hit_shape.set_deferred("disabled", w < 0)
	if not move.get("slam", false):
		for i in hits.size():
			# the coil: a beat on the drawn-back pose right before the blade comes through
			if f >= float(hits[i][0]) - 1.0 and not i in _antic_done:
				_antic_done.append(i)
				_hold_left = maxf(_hold_left, tuning.anticipation_hold)
			if f >= float(hits[i][1]) + 1.0 and not i in _holds_done:
				_holds_done.append(i)
				_hold_left = tuning.strike_hold   # freeze on the strike pose
	if _combo_queued and input != Vector2.ZERO:
		_queued_way = input                    # (the thumb's last word before it begins)
	if _combo_queued and combo_index < _moves.size() - 1 and f >= float(move["next"]) and _hold_left <= 0.0:
		var way := _attack_dir(input)
		_begin_move(combo_index + 1, way if way != Vector2.ZERO else _queued_way)
		return
	if f >= float(move["end"]):
		_finish_combo_move()
		return
	# the blade has come through, no further blow is asked for, and the thumb says go: he goes, instead of standing through the rest of it
	var slam: bool = move.get("slam", false)
	if input != Vector2.ZERO and not _combo_queued and (_slam_landed or not slam) and f >= float(hits[-1][1]) + 1.0 + 30.0 * rate * (tuning.recover_run_slam if slam else tuning.recover_run):
		_strike_wait = (float(move["next"]) - f) / 30.0 / maxf(rate, 0.1)
		_finish_combo_move()
		_after = ""
		_process_move(delta, input)


## The drawing to show at move-clock frame f. Hand-drawn fights are pose to pose: the wind-up and recovery
## change drawing every `attack_step` frames (on threes), the strikes and the slam's dive every `strike_step`
## frames (on twos), so the snap through the blow reads against the held poses around it.
func _pose_frame(move: Dictionary, f: float) -> float:
	var step := maxi(tuning.attack_step, 1)
	var fast := maxi(tuning.strike_step, 1)
	if move.get("slam", false):
		if f >= float(_drop[0]) and f < float(_drop[1]) + 1.0:
			step = fast
	else:
		for w in move["hits"]:
			if f >= float(w[0]) and f < float(w[1]) + 1.0:
				step = fast
	return floorf(f / step) * step


func _finish_combo_move() -> void:
	_end_move_visuals()
	hit_shape.set_deferred("disabled", true)
	state = State.IDLE
	var rec := "atk_rec%d" % (combo_index + 1)
	if _has_anim(rec):
		_after = "rec"
		_after_anim = rec
		_after_time = 0.0
	var last := combo_index >= _moves.size() - 1
	_combo_next = 0 if last else combo_index + 1
	_combo_grace = 0.0 if last else tuning.combo_window
	combo_index = -1


## Undo what a move did to the rig (the slam hides him and lifts him into the air).
func _end_move_visuals() -> void:
	rig.visible = true
	rig.position.y = 0.0
	camera.position.y = _cam_base_y
	if _slam_hidden > 0.0 or (combo_index == _moves.size() - 1 and not _slam_landed):
		invincible = false
		hurtbox.set_deferred("monitorable", true)
	_slam_hidden = 0.0


## Move 5: he vanishes in smoke, reappears high above the spot ahead of him and hangs with the blade
## cocked behind his head, then drops straight down and slams it into the ground.
func _slam_start() -> void:
	Sound.at("vanish", self)
	Fx.smoke_poof(get_parent(), global_position + Vector2(0, -55))
	rig.visible = false
	invincible = true
	hurtbox.set_deferred("monitorable", false)
	_slam_hidden = tuning.slam_vanish
	# He comes down ON whoever stands in front of him: the nearer that is, the less the move carries him. (It used to carry him its
	# full way every time, over the head of the one he was fighting, and the blade came down behind it.)
	var way := (tuning.slam_hop + tuning.slam_drift + tuning.slam_dive_forward) * _px_per_m() * tuning.combo_lunge_scale
	_slam_carry = clampf((_target_ahead(way + tuning.lunge_stop * 2.0) - tuning.lunge_stop) / maxf(way, 1.0), 0.0, 1.0)
	_slam_landed = false
	_slam_glint = false
	velocity = Vector2.ZERO
	(_view.get_node("Anim") as AnimationPlayer).pause()


func _slam_appear() -> void:
	var ground := Vector2(aim.x, aim.y / ISO_Y).normalized()
	var hop := Vector2(ground.x, ground.y * ISO_Y) * tuning.slam_hop * _slam_carry * _px_per_m() * tuning.combo_lunge_scale
	var was := global_position
	move_and_collide(hop)  # the teleport still stops at walls
	Ground.hold(self, was)
	rig.visible = true
	rig.position.y = -tuning.slam_height
	camera.position.y = _cam_base_y + rig.position.y * tuning.slam_camera_follow
	Fx.smoke_poof(get_parent(), global_position + Vector2(0, -tuning.slam_height - 55.0), 0.8)
	(_view.get_node("Anim") as AnimationPlayer).play()


func _slam_update(f: float) -> void:
	var a := float(_drop[0])
	var b := float(_drop[1])
	if f < a:
		rig.position.y = -tuning.slam_height - 6.0 * (f / a)   # the hang: drifting up a touch
		if f >= a - 2.0 and not _slam_glint:
			_slam_glint = true   # a glint on the raised blade, then he drops
			Sound.at("dive", self)
			Fx.glint(get_parent(), global_position + Vector2(0, rig.position.y - 165.0))
	elif f < b:
		var t := (f - a) / (b - a)
		rig.position.y = lerpf(-tuning.slam_height - 6.0, 0.0, t * t)  # the drop, accelerating
	else:
		rig.position.y = 0.0
		if not _slam_landed:
			_slam_landed = true
			Sound.at("slam", self)
			Music.dip(0.45, 0.5)
			invincible = false
			hurtbox.set_deferred("monitorable", true)
			var ground := Vector2(aim.x, aim.y / ISO_Y).normalized()
			var strike := global_position + Vector2(ground.x, ground.y * ISO_Y) * SLAM_IMPACT_M * _px_per_m()
			Fx.slam_impact(get_parent(), global_position, strike, aim, 1.0, false)
			var trail := _snow()
			if trail:
				trail.crater(strike, 120.0, 1.0)                       # the blade punches a crater in the snow
				var side := Vector2(-ground.y, ground.x * ISO_Y) * 26.0  # and he lands in a wide stance
				_attack_print(global_position + side, true, 1.0)
				_attack_print(global_position - side, false, 1.0)
			BLAST.strike(get_parent(), strike, ground, _px_per_m())
			_shake(2.5)  # no impact frame or flash any more
	camera.position.y = _cam_base_y + rig.position.y * tuning.slam_camera_follow  # keep the raised blade on screen


func _px_per_m() -> float:
	var v = _view.get("px_per_m") if _view else null
	return float(v) if v != null else 186.0


## The slam's impact frame: a single frame of stark black-and-white ink over the whole screen
## (it used to hold 0.07 s: "quite long"), then a quick white flash that fades.
func _impact_ink() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/fx/impact_frame.gdshader")
	rect.material = mat
	layer.add_child(rect)
	get_parent().add_child(layer)
	await get_tree().process_frame  # ONE frame
	await get_tree().process_frame
	layer.queue_free()
	_impact_flash()


## A white flash that fades (after the ink frame).
func _impact_flash() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	var rect := ColorRect.new()
	rect.color = Color(1, 1, 1, 0.55)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	get_parent().add_child(layer)
	var tween := rect.create_tween()
	tween.tween_property(rect, "color:a", 0.0, 0.08)
	tween.tween_callback(layer.queue_free)


func _on_hitbox_area_entered(area: Area2D) -> void:
	var target := area.get_parent()
	if target == null or target in _hit_this_swing or not target.has_method("take_hit"):
		return
	_hit_this_swing.append(target)
	var move: Dictionary = _moves[maxi(combo_index, 0)]
	var before := HitNumber.life(target)
	var met := _nearest_of(target as Node2D)
	target.take_hit(tuning.attack_damage * int(move["damage"]), global_position, aim)
	HitNumber.from_blow(get_parent(), target as Node2D, met, before, tuning.attack_damage * int(move["damage"]))
	calm = 0.0
	hit_landed.emit(target)
	if target is DireWolf or target is YetiMob:                    # (things that break have their own sound)
		Sound.at("hit_hard" if move.get("slam", false) or int(target.get("hp")) <= 0 else "hit", target as Node2D)
	Fx.hit_burst(get_parent(), _nearest_of(target as Node2D) + Vector2(0, -70), aim)
	_hitstop()
	_shake(1.6 if move.get("slam", false) else 1.0)


## The Hades way: a lunge stops at the enemy right in front of him instead of carrying him past it (or sliding him
## round its body), so the rest of the combo lands. True when an enemy stands within tuning.lunge_stop px ahead on the
## floor, inside a 120 degree cone.
func _enemy_ahead() -> bool:
	return _target_ahead(tuning.lunge_stop) < INF


## How far ahead of him (floor px) the nearest enemy stands, or something else his blows are meant for (the straw dummy, group
## "stops_lunge"). INF = nobody that near.
func _target_ahead(within: float) -> float:
	var fwd := Vector2(aim.x, aim.y / ISO_Y).normalized()
	var best := INF
	for group in ["enemies", "stops_lunge"]:
		for e in get_tree().get_nodes_in_group(group):
			if not (e is Node2D):
				continue
			var d := _nearest_of(e) - global_position
			var fd := Vector2(d.x, d.y / ISO_Y)
			var l := fd.length()
			if l < minf(within, best) and (l < 1.0 or fd.dot(fwd) / l > 0.5):
				best = l
	return best


# --- Health (Hades way: a hit doesn't stun him or stop his swing; he flashes red, gets a moment's safety and a nudge)

## Enemies call this through his Hurtbox (layer 32). Ignored while he is flash stepping, slamming, just hit or down.
func take_hit(damage: int, from_position: Vector2, direction: Vector2) -> void:
	if state == State.DEAD or invincible or _invuln > 0.0 or damage <= 0:
		return
	calm = 0.0
	hp = maxi(hp - damage, 0)
	health_changed.emit(hp, max_hp)
	_invuln = tuning.hurt_invuln
	_hurt_flash = 1.0
	var push := direction if direction != Vector2.ZERO else global_position - from_position
	push = push.normalized() if push != Vector2.ZERO else -aim
	Fx.hit_burst(get_parent(), global_position + Vector2(0, -70), push)
	show_hurt()
	_shake(1.3)
	if hp > 0:
		Sound.at("hurt", self)
	if hp == 0:
		_die(push)
		return
	drinking = false                         # it isn't out of the flask yet, so nothing is lost
	_swing_after = false
	if state != State.ATTACK:
		velocity += _screen_velocity(push, tuning.hurt_knockback)
	_hitstop()


## Out of a fight his wounds close by themselves, slowly.
func _recover(delta: float) -> void:
	if state == State.DEAD:
		calm = 0.0
		return
	for e in get_tree().get_nodes_in_group("enemies"):
		if Golem.hunts(e, self) and (e as Node2D).global_position.distance_to(global_position) < 1600.0:      # (whoever fights his golem is after him, too)
			calm = 0.0
			return
	calm += delta
	if calm < tuning.calm_after or hp >= max_hp:
		_healing = 0.0
		return
	_healing += max_hp * tuning.calm_heal * delta
	if _healing >= 1.0:
		heal(int(_healing))
		_healing -= int(_healing)


# --- The flask ------------------------------------------------------------------------------ Two of them, filled again by a rest at a fire or when he
# wakes there. He drinks as he runs: only a blow, a roll or a dash in the first moment comes between.

func fill_flasks() -> void:
	flasks = flasks_full


func _start_drink() -> void:
	_after = ""                              # (the guard after a combo would hold him in place)
	_combo_next = 0
	_set_sword_drawn(false)
	drinking = true
	_drink_time = 0.0
	_swing_after = false


func _drink(delta: float) -> void:
	if not drinking:
		return
	if state == State.DEAD:
		drinking = false
		return
	_drink_time += delta
	if _drink_time < tuning.flask_sip:
		return
	drinking = false
	flasks -= 1
	_pour = max_hp * tuning.flask_heal
	cure()
	Sound.play("heal")
	aura.drink()
	drank.emit()


## It goes into his health within half a second, whatever he does meanwhile.
func _pour_in(delta: float) -> void:
	if _pour <= 0.0:
		return
	if state == State.DEAD or hp >= max_hp:
		_pour = 0.0
		return
	var was := ceili(_pour)
	_pour = maxf(_pour - max_hp * tuning.flask_heal / tuning.flask_pour * delta, 0.0)
	if was > ceili(_pour):
		heal(was - ceili(_pour))


# --- The assassin's poison --------------------------------------------------------------------
# It works on after a cut, whatever he does;
# another cut starts its time again (it doesn't add up, the stronger poison counts). It neither stops him nor gives him a moment's safety, and as long as it is in him
# no wound closes by itself. A flask washes it out, and so does a rest.

func poison(a_second: int) -> void:
	if state == State.DEAD or resting or a_second <= 0:
		return
	if _venom <= 0.0:
		_venom_next = 1.0
		_venom_bite = 0
	_venom = VENOM_FOR
	_venom_bite = maxi(_venom_bite, a_second)
	if _venom_show == null:
		_venom_show = VENOM.new()
		add_child(_venom_show)
	poisoned.emit()


func is_poisoned() -> bool:
	return _venom > 0.0


func cure() -> void:
	_venom = 0.0


func _suffer(delta: float) -> void:
	if _venom <= 0.0 or DialogueBox.active:
		return
	if state == State.DEAD or resting:
		cure()
		return
	calm = 0.0
	_venom -= delta
	_venom_next -= delta
	if _venom_next > 0.0001:
		return
	_venom_next += 1.0
	hp = maxi(hp - _venom_bite, 0)
	health_changed.emit(hp, max_hp)
	_venom_show.call("bite")
	HitNumber.pop(get_parent(), global_position, _venom_bite, false, HitNumber.VENOM)
	if hp == 0:
		_die(Vector2.ZERO)


## Enemies call this as they fall.
func on_enemy_beaten() -> void:
	if state == State.DEAD or hp >= max_hp:
		return
	heal(ceili(max_hp * tuning.kill_heal))
	Sound.play("heal")
	aura.burst()


func heal(amount: int) -> void:
	if state == State.DEAD:
		return
	hp = mini(hp + amount, max_hp)
	health_changed.emit(hp, max_hp)


## Down: whatever he was doing stops, he is knocked back, freezes, and sinks into the snow in a puff.
func _die(push: Vector2) -> void:
	_end_move_visuals()
	_after = ""
	_cancel_move_tr()
	combo_index = -1
	_combo_next = 0
	_combo_queued = false
	hit_shape.set_deferred("disabled", true)
	state = State.DEAD
	invincible = true
	collision_mask = 1
	hurtbox.set_deferred("monitorable", false)
	velocity = _screen_velocity(push, tuning.hurt_knockback * 1.6)
	(_view.get_node("Anim") as AnimationPlayer).pause()
	Engine.time_scale = 0.35                                  # the blow lands in slow motion
	Sound.at("fall", self, 1.0, 1.0, 0.0)
	var slow := get_tree().create_tween()                    # on the tree: it ends even if this scene is reloaded
	slow.set_ignore_time_scale(true)
	slow.tween_interval(0.45)
	slow.tween_callback(Engine.set.bind("time_scale", 1.0))
	var tween := create_tween()
	tween.tween_interval(0.5)
	tween.tween_callback(func() -> void:
		Fx.smoke_poof(get_parent(), global_position + Vector2(0, -40), 1.3, false)
		Fx.dust(get_parent(), global_position, push, 10, 2.0, 0.7))
	tween.tween_property(rig, "modulate:a", 0.0, 0.45)
	died.emit()


## Back on his feet at `at` with full health and a moment's safety.
func revive(at: Vector2) -> void:
	global_position = at
	velocity = Vector2.ZERO
	hp = max_hp
	cure()
	stamina = tuning.stamina
	winded = false
	state = State.IDLE
	invincible = false
	collision_mask = BLOCKED_BY
	hurtbox.set_deferred("monitorable", true)
	_invuln = tuning.revive_invuln
	_hurt_flash = 0.0
	rig.modulate = Color.WHITE
	_anim_name = ""
	_play("idle")
	health_changed.emit(hp, max_hp)
	Fx.smoke_poof(get_parent(), global_position + Vector2(0, -50), 1.0, true)


## The red flash after a hit, and the blink while he can't be hit.
func _update_hurt_look(delta: float) -> void:
	_invuln = maxf(_invuln - delta, 0.0)
	_hurt_flash = maxf(_hurt_flash - delta / 0.25, 0.0)
	if state == State.DEAD:
		return
	var c := (Color(0.88, 0.78, 1.08) if _venom > 0.0 else Color.WHITE).lerp(Color(2.0, 0.55, 0.5), _hurt_flash)
	c.a = 0.45 if _invuln > 0.0 and fmod(_invuln, 0.14) < 0.07 else 1.0
	rig.modulate = c


# --- Stamina --------------------------------------------------------------------------------

func _spend(what: float) -> void:
	stamina = maxf(stamina - what, 0.0)
	_stamina_wait = tuning.stamina_wait


## Has he enough for this? (He has tried: if not, the bar says why nothing happens.)
func _has_stamina(what: float) -> bool:
	if stamina >= what:
		return true
	refused = 0.35
	return false


## A moment after the last sprint, roll or flash step it comes back.
func _breathe(delta: float) -> void:
	refused = maxf(refused - delta, 0.0)
	if state != State.ROLL and state != State.FLASH_STEP:
		_stamina_wait = maxf(_stamina_wait - delta, 0.0)
		if _stamina_wait <= 0.0:
			stamina = minf(stamina + tuning.stamina_back * delta, tuning.stamina)
	if winded and (stamina >= tuning.stamina or stamina >= tuning.stamina_again and not Input.is_action_pressed("sprint")):
		winded = false


# --- Dodge roll -----------------------------------------------------------------------------

## True once the roll's drawings are in (they come with the other late moves on the web).
func can_roll() -> bool:
	return _has_anim("roll")


## Over the shoulder and back on his feet, the way he is pushing (or facing). Ends a swing, like the flash step does.
func _start_roll(input: Vector2) -> void:
	_spend(tuning.roll_stamina)
	_end_move_visuals()
	_after = ""
	_cancel_move_tr()
	combo_index = -1
	_combo_next = 0
	_combo_queued = false
	hit_shape.set_deferred("disabled", true)
	_set_sword_drawn(false)
	state = State.ROLL
	_was_running = false
	_roll_time = 0.0
	_roll_then = ""
	_roll_print = 0.0
	_play("roll")
	Sound.at("roll", self)
	_set_aim(input if input != Vector2.ZERO else aim, true)
	(_view.get_node("Anim") as AnimationPlayer).speed_scale = tuning.roll_rate
	Fx.dust(get_parent(), global_position, -aim, 6, 1.8, 0.45)
	rolled.emit()


## How fast the roll carries him, in twenty steps from the leap to standing (tuning.roll_distance is the whole way, so only their
## proportions count). The leap and the tumble do most of it; in the last six his feet are down and he is back to a run's pace.
const ROLL_PACE := [2.2, 4.0, 6.0, 6.8, 6.8, 6.5, 6.2, 5.8, 5.3, 4.8, 4.3, 3.8, 3.4, 3.1, 2.8, 2.6, 2.6, 2.6, 2.4, 2.2]


func _process_roll(delta: float, input: Vector2) -> void:
	var length := _anim_length("roll")
	_roll_time += delta * tuning.roll_rate
	var safe := _roll_time >= tuning.roll_safe.x and _roll_time <= tuning.roll_safe.y
	if safe != invincible:
		invincible = safe
		hurtbox.set_deferred("monitorable", not safe)
	var steps := ROLL_PACE.size()
	var share: float = ROLL_PACE[clampi(int(_roll_time / length * steps), 0, steps - 1)] / ROLL_PACE.reduce(func(a: float, b: float) -> float: return a + b)
	var ground := Vector2(aim.x, aim.y / ISO_Y).normalized()
	velocity = Vector2(ground.x, ground.y * ISO_Y) * tuning.roll_distance * share * steps / length * tuning.roll_rate
	_roll_print += velocity.length() * delta
	if _roll_print > 26.0:                               # his whole body presses a furrow into the snow
		_roll_print = 0.0
		var trail := _snow()
		if trail:
			trail.stamp(global_position, aim, 46.0, 0.7, 1.6)
	if _roll_time >= length * tuning.roll_cancel and (_roll_then != "" or input != Vector2.ZERO or _roll_time >= length):
		var next := _roll_then
		_end_roll()
		if next == "attack" and _attacks_in:
			_start_attack(_attack_dir(input))
		elif next == "roll" and _has_stamina(tuning.roll_stamina):
			_start_roll(input)


func _end_roll() -> void:
	Fx.dust(get_parent(), global_position, aim, 5, 1.4, 0.4)
	invincible = false
	hurtbox.set_deferred("monitorable", true)
	_roll_cooldown = tuning.roll_cooldown
	_roll_then = ""
	state = State.IDLE


# --- The vine attack ------------------------------------------------------------------------

var _vine_wait := 0.0            ## seconds until the next one
var _vine_time := 0.0
var _vine_out := false           ## the sword is in the ground and the vines are out


## Bought, and drawn. In survival too.
func knows_vines() -> bool:
	return Vines.known() and _has_anim("atk_vine")


## 0 = just used, 1 = ready (the ring on its button).
func vines_ready() -> float:
	return 1.0 - clampf(_vine_wait / maxf(vines_wait(), 0.01), 0.0, 1.0)


## Seconds from one to the next at his level.
func vines_wait(at := Growth.level) -> float:
	return minf(tuning.vine_cooldown, Growth.grows(tuning.vine_cooldown, Vines.WAIT_LEAST, at))


## He leaps, turns the sword point down and plants it. Ends a swing, like the roll does. calls = this time it is the golem that comes out of the ground, not the vines.
func _start_vines(dir: Vector2, calls := false) -> void:
	_calls = calls
	_end_move_visuals()
	_after = ""
	_cancel_move_tr()
	combo_index = -1
	_combo_next = 0
	_combo_queued = false
	hit_shape.set_deferred("disabled", true)
	_set_sword_drawn(true)
	state = State.VINE
	_was_running = false
	_vine_time = 0.0
	_vine_out = false
	if not calls:
		_vine_wait = vines_wait()
	_play("atk_vine")
	_set_aim(dir if dir != Vector2.ZERO else aim, true)
	(_view.get_node("Anim") as AnimationPlayer).speed_scale = 1.0
	var a := deg_to_rad(_dir32 * 11.25)                # the way he is drawn, which can be a few degrees beside his aim
	_slash = SLASH.cut(get_parent(), "atk_vine", global_position, Vector2(cos(a), sin(a) / ISO_Y), rig.scale.x < 0.0, _px_per_m())
	if not calls:
		Vines.ready_up(self)


func _process_vines(delta: float, input: Vector2) -> void:
	var about: Dictionary = SpriteView.info()["anims"].get("atk_vine", {})
	var length := _anim_length("atk_vine")
	var was := _vine_time
	_vine_time += delta
	var safe := _vine_time >= tuning.vine_safe.x and _vine_time <= tuning.vine_safe.y
	if safe != invincible:
		invincible = safe
		hurtbox.set_deferred("monitorable", not safe)
	# forward as far as his drawings step, so a planted foot stays where it is
	velocity = Vector2.ZERO
	var path: Array = about.get("travel", [])
	if path.size() > 1:
		var at := func(t: float) -> float:
			var k := clampf(t / length, 0.0, 1.0) * (path.size() - 1)
			return lerpf(path[int(k)], path[mini(int(k) + 1, path.size() - 1)], fmod(k, 1.0))
		var ground := Vector2(aim.x, aim.y / ISO_Y).normalized()
		velocity = Vector2(ground.x, ground.y * ISO_Y) * (at.call(_vine_time) - at.call(was)) * _px_per_m() / delta
	if is_instance_valid(_slash):
		_slash.feed(_vine_time * 30.0, global_position, global_position)
	if not _vine_out and _vine_time >= float(about.get("strike", 0.867)):
		_vine_out = true
		_attack_prints_stance(1.0)
		Fx.dust(get_parent(), global_position + _ground_dir() * 60.0, Vector2.ZERO, 6, 1.3)
		Sound.at("slam", self, 0.9)
		if _calls:
			Golem.rise(self)
		else:
			Sound.at("break_wood", self, 0.7, 0.55)
			Vines.burst(self)
		_shake(1.6)
		_hitstop()
	if _vine_time >= length or (_vine_time >= float(about.get("free", 1.4)) and input != Vector2.ZERO):
		invincible = false
		hurtbox.set_deferred("monitorable", true)
		state = State.IDLE
		_after = "guard" if _has_anim("atk_guard") and input == Vector2.ZERO else ""       # the sword stays on his shoulder for a while, as after a combo
		_after_time = 0.0


# --- The golem ------------------------------------------------------------------------------
# He plants his sword as he does for the vines, and out of the ground comes somebody of stone (Golem). There is only ever one. The same button sends him away again: then he rests in the ground and
# recovers there, and can be called back almost at once. After he has fallen it takes long until the next one.

var _golem_wait := 0.0           ## seconds until he can call the next one ...
var _golem_waits := 1.0          ## ... of so many
var golem_life := 1.0            ## how much of his health the golem has when he is called (1 = all of it). It grows while he is away
var golem_rests := false         ## he has only been sent away: he comes back quicker, and without a roar
var _calls := false              ## the sword is on its way into the ground for him, not for the vines


## Bought. In the story, in survival and in the hunt.
func knows_golem() -> bool:
	return Golem.known() and _has_anim("atk_vine")


## 0 = he has just fallen, 1 = he can be called, or is there (the ring on its button). In the browser his drawings come some time after the start: until then the ring fills with them.
func golem_ready() -> float:
	return minf(1.0 - clampf(_golem_wait / maxf(_golem_waits, 0.01), 0.0, 1.0), 1.0 if Golem.blind else BeastView.share(Golem.WHO))


## Is he there, or resting and not whole yet? (Then his health shows as a green ring round his button.)
func golem_about() -> bool:
	return golem_life < 1.0 or Golem.one(get_tree()) != null


## How much of his health the golem has, there or resting.
func golem_share() -> float:
	var g := Golem.one(get_tree())
	return float(g.hp) / maxi(g.max_hp, 1) if g else golem_life


## Seconds from his fall to the next one at Lofi's level.
func golem_wait(at := Growth.level) -> float:
	return Growth.grows(Golem.WAIT[0], Golem.WAIT[1], at)


func golem_fell() -> void:
	_golem_waits = golem_wait()
	_golem_wait = _golem_waits
	golem_life = 1.0
	golem_rests = false


## He has gone into the ground because Lofi sent him away, with so much of his health.
func golem_left(share: float) -> void:
	_golem_waits = Golem.AWAY
	_golem_wait = _golem_waits
	golem_life = clampf(share, 0.0, 1.0)
	golem_rests = true


## Is it time for him, and is this the place? (In the village he hears why not.)
func can_call_golem() -> bool:
	if not knows_golem() or _golem_wait > 0.0 or not Golem.at_hand() or Golem.one(get_tree()) != null:
		return false
	if Golem.barred(get_tree(), global_position):
		turned_down.emit("Hrungnir stays out of the village")
		return false
	return true


# --- The tornado ----------------------------------------------------------------------------

## The drawings of it: the combo's spin (atk_4), but twice round before he lands. (Drawings 6 to 12 are the turn itself, and 12 runs into 6 again.)
const TORNADO_DRAWN := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18]
const TORNADO_AGAIN := 13        ## here the second turn begins
const TORNADO_LANDS := 20        ## and here he is down, his blade points ahead, and it rises there
const TORNADO_FREE := 24         ## from here on he can run again

var _tornado_wait := 0.0         ## seconds until the next one
var _tornado_time := 0.0
var _tornado_out := false


## Bought. In survival and in the hunt too.
func knows_tornado() -> bool:
	return Tornado.known() and _has_anim("atk_4")


## 0 = just used, 1 = ready (the ring on its button).
func tornado_ready() -> float:
	return 1.0 - clampf(_tornado_wait / maxf(tornado_wait(), 0.01), 0.0, 1.0)


## Seconds from one to the next at his level.
func tornado_wait(at := Growth.level) -> float:
	return minf(tuning.tornado_cooldown, Growth.grows(tuning.tornado_cooldown, Tornado.WAIT_LEAST, at))


## He coils, whirls round twice in the air with both arms stretched, and flings it out where his blade points as he lands. Ends a swing, like the vines do.
func _start_tornado(dir: Vector2) -> void:
	_end_move_visuals()
	_after = ""
	_cancel_move_tr()
	combo_index = -1
	_combo_next = 0
	_combo_queued = false
	hit_shape.set_deferred("disabled", true)
	_set_sword_drawn(true)
	state = State.TORNADO
	_was_running = false
	_tornado_time = 0.0
	_tornado_out = false
	_tornado_wait = tornado_wait()
	_play("atk_4")
	_set_aim(dir if dir != Vector2.ZERO else aim, true)
	(_view.get_node("Anim") as AnimationPlayer).speed_scale = 0.0      # (the move's own clock picks the drawing)
	_attack_prints_stance(0.9)
	_tornado_light()
	Tornado.ready_up(self)


## The light behind his blade, for one turn.
func _tornado_light() -> void:
	if _dir16_views:
		var a := deg_to_rad(_dir32 * 11.25)            # the way he is drawn, which can be a few degrees beside his aim
		_slash = SLASH.cut(get_parent(), "atk_4", global_position, Vector2(cos(a), sin(a) / ISO_Y), rig.scale.x < 0.0, _px_per_m())


func _process_tornado(delta: float, input: Vector2) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, tuning.decel * delta)
	var was := int(_tornado_time * 30.0)
	_tornado_time += delta
	var f := _tornado_time * 30.0
	var i := int(f)
	var safe := _tornado_time >= tuning.tornado_safe.x and _tornado_time <= tuning.tornado_safe.y
	if safe != invincible:
		invincible = safe
		hurtbox.set_deferred("monitorable", not safe)
	var anim: AnimationPlayer = _view.get_node("Anim")
	if anim.current_animation != "":
		anim.speed_scale = 0.0
		anim.seek((TORNADO_DRAWN[mini(i, TORNADO_DRAWN.size() - 1)] + 0.01) / 30.0, true)
	if was < 6 and i >= 6:
		Sound.at("spin", self)
		Fx.dust(get_parent(), global_position, Vector2.ZERO, 5, 1.2)
	if was < TORNADO_AGAIN and i >= TORNADO_AGAIN:
		_tornado_light()
		Sound.at("spin", self, 1.0, 1.16)
	if is_instance_valid(_slash):
		_slash.feed(f - (TORNADO_AGAIN - 6 if i >= TORNADO_AGAIN else 0), global_position, global_position)
	if not _tornado_out and i >= TORNADO_LANDS:
		_tornado_out = true
		_attack_prints_stance(1.0)
		Fx.dust(get_parent(), global_position, Vector2.ZERO, 6, 1.2)
		Sound.at("tornado", self, 1.0, 1.0, 0.02)
		Tornado.release(self)
		_shake(2.0)
	if i >= TORNADO_DRAWN.size() or (i >= TORNADO_FREE and input != Vector2.ZERO):
		invincible = false
		hurtbox.set_deferred("monitorable", true)
		state = State.IDLE
		_after = "guard" if _has_anim("atk_guard") and input == Vector2.ZERO else ""       # the sword stays on his shoulder for a while, as after a combo
		_after_time = 0.0


# --- Flash step -----------------------------------------------------------------------------

func _can_flash_step() -> bool:
	return _flash_cooldown <= 0.0 and state != State.FLASH_STEP


func _start_flash_step(input: Vector2) -> void:
	_spend(tuning.flash_stamina)
	if state == State.ROLL:
		_end_roll()
	_end_move_visuals()  # a dash cancels the combo
	_after = ""          # and any recovery, guard or sheathe
	_cancel_move_tr()
	combo_index = -1
	_combo_next = 0
	_flash_dir = input.normalized() if input != Vector2.ZERO else aim
	_set_aim(_flash_dir)
	state = State.FLASH_STEP
	_was_running = false
	_flash_time = tuning.flash_step_duration
	_afterimage_timer = 0.0
	velocity = _screen_velocity(_flash_dir, tuning.flash_step_speed)
	invincible = true
	collision_mask = 1                               # through enemies, not through walls
	hurtbox.set_deferred("monitorable", false)
	hit_shape.set_deferred("disabled", true)
	_view.set("trail_active", false)
	Fx.dust(get_parent(), global_position, -_flash_dir, 9, 2.2, 0.55)
	var trail := _snow()
	if trail:
		trail.stamp(global_position, _flash_dir, 50.0, 0.9, 2.4)    # pushing off gouges a skid
	_play("flash_step")
	Sound.at("flash", self)
	_spawn_afterimage()
	flash_stepped.emit()


func _process_flash_step(delta: float) -> void:
	velocity = _screen_velocity(_flash_dir, tuning.flash_step_speed)
	_afterimage_timer -= delta
	if _afterimage_timer <= 0.0:
		_afterimage_timer = tuning.afterimage_interval
		_spawn_afterimage()
	_flash_time -= delta
	if _flash_time <= 0.0:
		_end_flash_step()


func _end_flash_step() -> void:
	Fx.dust(get_parent(), global_position, _flash_dir, 7, 1.8, 0.5)
	var trail := _snow()
	if trail:
		trail.stamp(global_position, _flash_dir, 50.0, 0.85, 2.0)    # and landing skids too
	velocity *= tuning.flash_step_exit_speed_scale
	invincible = false
	collision_mask = BLOCKED_BY
	hurtbox.set_deferred("monitorable", true)
	_flash_cooldown = tuning.flash_step_cooldown
	state = State.IDLE


## A still, tinted copy of Lofi that fades where he was: green for the flash step, pale blue for the sprint.
func _spawn_afterimage(tint := Color(0.55, 1.0, 0.7, 0.45), life := -1.0, streaks := true) -> void:
	var parent := get_parent()
	if parent == null or _view == null:
		return
	var ghost := _view.duplicate() as Node2D
	ghost.get_node("Anim").free()  # a still copy, no animation
	ghost.set("is_ghost", true)
	parent.add_child(ghost)
	ghost.global_transform = _view.global_transform  # same size, facing and mirror as Lofi
	if streaks:
		Fx.streaks(parent, global_position, _flash_dir)
	ghost.modulate = tint
	ghost.z_index = -1
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, tuning.afterimage_life if life < 0.0 else life)
	tween.tween_callback(ghost.queue_free)


# --- Hit feel -------------------------------------------------------------------------------

func _hitstop() -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(tuning.hitstop_time, true, false, true).timeout
	Engine.time_scale = 1.0


func _shake(strength := 1.0) -> void:
	var tween := camera.create_tween()
	for i in 4:
		var offset := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * tuning.shake_strength * strength
		tween.tween_property(camera, "offset", offset, 0.025)
	tween.tween_property(camera, "offset", Vector2.ZERO, 0.04)


# --- Animation ------------------------------------------------------------------------------

func _update_state_and_animation() -> void:
	if state in [State.ATTACK, State.FLASH_STEP, State.ROLL, State.VINE, State.TORNADO]:
		return
	state = State.RUN if velocity.length() > 20.0 else State.IDLE
	if _was_running and state == State.IDLE:
		Fx.dust(get_parent(), global_position + aim * 14.0, aim, 6, 1.5, 0.5)  # skid to a stop
	_was_running = state == State.RUN
	var wanted := "idle"
	if state == State.RUN:
		wanted = "sprint" if sprinting else _run_anim()
	if _move_tr != "":
		wanted = MOVE_TR[_move_tr]
	if _after != "" and state == State.IDLE:
		wanted = {"rec": _after_anim, "guard": "atk_guard", "sheathe": "atk_sheathe"}[_after]
	if _anim_name != wanted:
		if wanted.begins_with("run_"):
			_play(wanted)  # a transition: one-shot from its first frame
		elif _anim_name.begins_with("run_") and wanted in LOCOMOTION:
			# after a transition the stride carries on where the clip ends (start_run_phase for a start)
			var hv = _view.get("handovers")
			var phase := tuning.start_run_phase
			if hv is Dictionary and hv.has(_anim_name):
				phase = float(hv[_anim_name])
			_play(wanted)
			var nxt: AnimationPlayer = _view.get_node("Anim")
			nxt.seek(phase * nxt.current_animation_length, true)
		elif _anim_name in LOCOMOTION and wanted in LOCOMOTION:
			# run / sprint: carry on from the same point in the stride instead of restarting
			var cur: AnimationPlayer = _view.get_node("Anim")
			var phase := 0.0
			if cur.is_playing() and cur.current_animation_length > 0.0:
				phase = cur.current_animation_position / cur.current_animation_length
			_play(wanted)
			cur = _view.get_node("Anim")               # playing it may have changed the view
			cur.seek(phase * cur.current_animation_length, true)
		else:
			_play(wanted, 0.08)
	# Match the stride to the real speed (speeding up, slowing down, the cursor close), so the feet don't slide.
	var anim: AnimationPlayer = _view.get_node("Anim")
	var strides = _view.get("strides")
	if _anim_name.begins_with("run_"):
		anim.speed_scale = 1.0  # transitions play as rendered
	elif state == State.RUN and strides is Dictionary and float(strides.get(_anim_name, 0.0)) > 0.0:
		# Play the stride at the speed his feet actually cover the floor (screen y is the floor squashed
		# by ISO_Y), so the planted foot stays planted in every direction.
		var floor_mps := Vector2(velocity.x, velocity.y / ISO_Y).length() / float(_view.get("px_per_m"))
		anim.speed_scale = clampf(floor_mps / float(strides[_anim_name]), 0.5, 1.8)
	elif state == State.RUN:
		var expect := tuning.run_speed * (tuning.sprint_speed_scale if sprinting else 1.0)
		anim.speed_scale = clampf(velocity.length() / expect, 0.6, 1.4)
	else:
		anim.speed_scale = 1.0


## Which run clip fits the way he moves against the way he faces: forward, a side step (left or right of his facing;
## swapped on the mirrored views, where his left is drawn as the right) or backing off. Until those clips are rendered
## the forward run plays.
func _run_anim() -> String:
	var floor_v := Vector2(velocity.x, velocity.y / ISO_Y)
	var floor_f := Vector2(aim.x, aim.y / ISO_Y)
	if floor_v.length() < 1.0:
		return "run"
	var ang := rad_to_deg(absf(floor_f.angle_to(floor_v)))
	if _heading() == Vector2.ZERO:                    # nothing else aims him: he is only turning into his run
		return "run"
	var pick := "run"
	if ang >= tuning.back_angle:
		pick = "run_back"
	elif ang > tuning.strafe_angle:
		var to_right := floor_f.cross(floor_v) > 0.0        # screen y points down: positive = to his right
		if rig.scale.x < 0.0:
			to_right = not to_right
		pick = "strafe_r" if to_right else "strafe_l"
	return pick if _has_anim(pick) and _fine_views else "run"


## The 3D views have a sprint; the cut-out views only run.
func _has_anim(anim_name: String) -> bool:
	return _view != null and _full_anim().has_animation(anim_name)


## Called by the run animation on each foot contact: a footprint pressed into the snow and a puff kicked backwards.
func _on_step(foot: String) -> void:
	var trail := _snow()
	if state != State.RUN or foot == "left":  # running, one hears every second step: all of them are four to five a second, and that is a horse
		Sound.at(Sound.ground(global_position, trail == null or trail.surface_at(global_position) > 0.5), self, 1.0, 1.0, 0.05)
	if trail:
		var side := Vector2(-aim.y, aim.x) * (7.0 if foot == "left" else -7.0)
		if sprinting and state == State.RUN:
			trail.stamp(global_position + side, aim, 57.0, 1.0, 1.3, foot == "left")    # sprinting digs in and slides a little
		else:
			trail.stamp(global_position + side, aim, 50.0, 0.9, 1.0, foot == "left")
	if state == State.RUN:
		var going := velocity.normalized() if velocity.length() > 1.0 else aim   # snow kicks back against his travel
		if sprinting:
			Fx.dust(get_parent(), global_position, -going, 7, 1.8, 0.5)  # snow thrown up hard
			Fx.air(get_parent(), global_position, going)
		else:
			Fx.dust(get_parent(), global_position, -going, 4, 1.4, 0.45)
			Fx.air(get_parent(), global_position, going)


## Footprints during attacks: the swings have no foot contacts,
## so he plants a stance at each move, drives the front foot in on each strike, and steps every stride of
## ground the lunge carries him over.
func _attack_steps() -> void:
	var move: Dictionary = _moves[combo_index]
	var moved := global_position.distance_to(_atk_last_pos)
	_atk_last_pos = global_position
	if move.get("slam", false) and not _slam_landed:
		return                                            # in the air
	_atk_step_dist += moved
	if _atk_step_dist >= 30.0:
		_atk_step_dist = 0.0
		_attack_print(global_position, _atk_left_foot, 0.85)
		_atk_left_foot = not _atk_left_foot


func _attack_prints_stance(depth: float) -> void:
	var g := _ground_dir()
	_attack_print(global_position + g * 8.0, false, depth)    # front foot
	_attack_print(global_position - g * 8.0, true, depth)     # back foot


func _attack_print(at: Vector2, left: bool, depth: float) -> void:
	var trail := _snow()
	if trail == null:
		return
	var side := Vector2(-aim.y, aim.x) * (7.0 if left else -7.0)
	trail.stamp(at + side, aim, 50.0, depth, 1.0, left)


## His facing as a step on the floor (screen space, squashed by the camera tilt).
func _ground_dir() -> Vector2:
	var g := Vector2(aim.x, aim.y / ISO_Y).normalized()
	return Vector2(g.x, g.y * ISO_Y)


## The room's snow simulation (scripts/world/snow_trail.gd), if this room has snow.
func _snow() -> Node:
	if not is_inside_tree():
		return null
	var first: Node = null
	for t in get_tree().get_nodes_in_group("snow_trail"):     # one per painting: the one under his feet
		if first == null:
			first = t
		var area = t.get("area")
		if area is Vector2 and Rect2((t as Node2D).global_position, area).has_point(global_position):
			return t
	return first


func _set_sword_drawn(drawn: bool) -> void:
	if drawn != sword_drawn and _playing:
		Sound.at("draw" if drawn else "sheathe", self, 0.8)
	sword_drawn = drawn
	for v in rig.get_children():
		if v.has_method("set_sword_drawn"):
			v.set_sword_drawn(drawn)


## Lofi's face follows what he is doing: a shout on the strike, determined while the sword is out or
## dashing, his usual sleepy look at rest with the odd smirk, a wince when hurt (show_hurt).
func _update_face(delta: float) -> void:
	var want := "sleepy"
	if _face_hold > 0.0:
		_face_hold -= delta
		want = _forced_face
	elif state == State.ATTACK:
		want = "shout" if _attack_time < tuning.attack_active_end + 0.06 else "determined"
	elif state == State.FLASH_STEP or sword_drawn or state == State.RUN:
		want = "determined"
	if state == State.IDLE and not sword_drawn and _face_hold <= 0.0:
		_idle_time += delta
		if _idle_time > _next_smirk:
			_forced_face = "smirk"
			_face_hold = 1.6
			_idle_time = 0.0
			_next_smirk = randf_range(7.0, 12.0)
	else:
		_idle_time = 0.0
	if want != face:
		face = want
		for v in rig.get_children():
			if v.has_method("set_expression"):
				v.set_expression(want)


## For the damage system: a short wince.
func show_hurt() -> void:
	_forced_face = "hurt"
	_face_hold = 0.45
