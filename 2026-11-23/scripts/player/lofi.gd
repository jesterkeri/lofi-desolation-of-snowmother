class_name Lofi
extends CharacterBody2D
## Lofi's controller for the isometric, Hades-style view.
## - Input is screen-relative: up moves up the screen, like Hades.
## - Lofi faces 8 directions. The rig holds 5 drawn views (S, SE, E, NE, N); the other 3
##   (SW, W, NW) are mirrors. Each view has its own AnimationPlayer with the same animation names.
## - Attacks and the slash arc lie flat on the ground, which the camera sees squashed to half height.
## All numbers live in PlayerTuning (data/tuning/player_tuning.tres).

signal attacked
signal flash_stepped
signal hit_landed(target: Node)

enum State { IDLE, RUN, ATTACK, FLASH_STEP }

const ISO_Y := 0.5  ## Ground-to-screen squash: a circle on the floor looks this flat on screen.
## The 8 facings in screen-angle order (0 = east, then clockwise since y points down).
const SECTORS := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
## Which drawn view each facing uses, and whether it is mirrored.
const VIEW_FOR := {
	"E": ["E", false], "SE": ["SE", false], "S": ["S", false], "SW": ["SE", true],
	"W": ["E", true], "NW": ["NE", true], "N": ["N", false], "NE": ["NE", false],
}

@export var tuning: PlayerTuning

var state: State = State.IDLE
var aim := Vector2.RIGHT        ## Facing direction on screen (unit vector).
var facing := "E"               ## One of SECTORS.
var invincible := false         ## True during the flash step: enemy attacks pass through.

var _view: Node2D
var _anim_name := "idle"
var _flash_cooldown := 0.0
var _flash_time := 0.0
var _flash_dir := Vector2.RIGHT
var _afterimage_timer := 0.0
var _attack_time := 0.0
var _hit_this_swing: Array[Node] = []

@onready var rig: Node2D = $Rig
@onready var hurtbox: Area2D = $Hurtbox
@onready var hitbox: Area2D = $Aim/Hitbox
@onready var hit_shape: CollisionShape2D = $Aim/Hitbox/CollisionShape2D
@onready var slash: Polygon2D = $Aim/SlashGround/Slash
@onready var camera: Camera2D = $Camera2D


func _ready() -> void:
	if tuning == null:
		tuning = PlayerTuning.new()
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	hitbox.area_entered.connect(_on_hitbox_area_entered)
	hit_shape.disabled = true
	slash.visible = false
	_set_aim(Vector2.RIGHT, true)
	_play("idle")


func _physics_process(delta: float) -> void:
	_flash_cooldown = maxf(_flash_cooldown - delta, 0.0)
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")

	if Input.is_action_just_pressed("flash_step") and _can_flash_step():
		_start_flash_step(input)
	elif Input.is_action_just_pressed("attack") and state != State.ATTACK and state != State.FLASH_STEP:
		_start_attack(input)

	match state:
		State.FLASH_STEP:
			_process_flash_step(delta)
		State.ATTACK:
			_process_attack(delta, input)
		_:
			_process_move(delta, input)

	move_and_slide()
	_update_state_and_animation()


# --- Facing -------------------------------------------------------------------------------

## Screen direction -> velocity with the floor's foreshortening (up/down a little slower).
func _screen_velocity(dir: Vector2, speed: float) -> Vector2:
	return Vector2(dir.x, dir.y * tuning.vertical_speed_scale) * speed


func _set_aim(dir: Vector2, force := false) -> void:
	if dir == Vector2.ZERO:
		return
	aim = dir.normalized()
	# Direction on the floor (undo the squash), used to place the hit and the slash arc.
	var ground := Vector2(aim.x, aim.y / ISO_Y).normalized()
	hitbox.position = Vector2(ground.x, ground.y * ISO_Y) * tuning.attack_reach
	slash.rotation = ground.angle()
	var sector: String = SECTORS[posmod(roundi(aim.angle() / (PI / 4.0)), 8)]
	if sector != facing or force:
		facing = sector
		_show_view(VIEW_FOR[sector][0], VIEW_FOR[sector][1])


func _show_view(view_name: String, mirrored: bool) -> void:
	rig.scale.x = -1.0 if mirrored else 1.0
	var new_view: Node2D = rig.get_node(view_name)
	if new_view == _view:
		return
	var pos := 0.0
	if _view:
		var old_anim: AnimationPlayer = _view.get_node("Anim")
		pos = old_anim.current_animation_position if old_anim.is_playing() else 0.0
		old_anim.stop()
	for v in rig.get_children():
		v.visible = v == new_view
	_view = new_view
	var anim: AnimationPlayer = _view.get_node("Anim")
	anim.play(_anim_name)
	anim.seek(minf(pos, anim.current_animation_length), true)


func _play(anim_name: String, blend := -1.0) -> void:
	_anim_name = anim_name
	var anim: AnimationPlayer = _view.get_node("Anim")
	if anim_name == "attack" or anim_name == "flash_step":
		anim.stop()
	anim.play(anim_name, blend)


# --- Moving ---------------------------------------------------------------------------------

func _process_move(delta: float, input: Vector2) -> void:
	_steer(delta, input, 1.0)
	if input != Vector2.ZERO:
		_set_aim(input)


func _steer(delta: float, input: Vector2, speed_scale: float) -> void:
	var target := _screen_velocity(input, tuning.run_speed * speed_scale)
	var rate := tuning.accel if input != Vector2.ZERO else tuning.decel
	velocity = velocity.move_toward(target, rate * delta)


# --- Sword attack ---------------------------------------------------------------------------

func _start_attack(input: Vector2) -> void:
	if input != Vector2.ZERO:
		_set_aim(input)  # attack where the player is pushing, so it feels responsive
	state = State.ATTACK
	_attack_time = 0.0
	_hit_this_swing.clear()
	velocity = _screen_velocity(aim, tuning.attack_lunge_speed)
	_play("attack")
	_show_slash()
	attacked.emit()


func _process_attack(delta: float, input: Vector2) -> void:
	_steer(delta, input, tuning.attack_move_scale)
	_attack_time += delta
	var active := _attack_time >= tuning.attack_active_start and _attack_time < tuning.attack_active_end
	if hit_shape.disabled == active:
		hit_shape.set_deferred("disabled", not active)
	if _attack_time >= tuning.attack_duration:
		hit_shape.set_deferred("disabled", true)
		state = State.IDLE


func _show_slash() -> void:
	slash.visible = true
	slash.modulate = Color(1, 1, 1, 0.9)
	slash.scale = Vector2(0.6, 0.6)
	var tween := slash.create_tween()
	tween.tween_property(slash, "scale", Vector2.ONE, 0.08)
	tween.parallel().tween_property(slash, "modulate:a", 0.0, 0.18)
	tween.tween_callback(func(): slash.visible = false)


func _on_hitbox_area_entered(area: Area2D) -> void:
	var target := area.get_parent()
	if target == null or target in _hit_this_swing or not target.has_method("take_hit"):
		return
	_hit_this_swing.append(target)
	target.take_hit(tuning.attack_damage, global_position, aim)
	hit_landed.emit(target)
	_hitstop()
	_shake()


# --- Flash step -----------------------------------------------------------------------------

func _can_flash_step() -> bool:
	return _flash_cooldown <= 0.0 and state != State.FLASH_STEP


func _start_flash_step(input: Vector2) -> void:
	_flash_dir = input.normalized() if input != Vector2.ZERO else aim
	_set_aim(_flash_dir)
	state = State.FLASH_STEP
	_flash_time = tuning.flash_step_duration
	_afterimage_timer = 0.0
	velocity = _screen_velocity(_flash_dir, tuning.flash_step_speed)
	invincible = true
	hurtbox.set_deferred("monitorable", false)
	hit_shape.set_deferred("disabled", true)
	_play("flash_step")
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
	velocity *= tuning.flash_step_exit_speed_scale
	invincible = false
	hurtbox.set_deferred("monitorable", true)
	_flash_cooldown = tuning.flash_step_cooldown
	state = State.IDLE


func _spawn_afterimage() -> void:
	var parent := get_parent()
	if parent == null or _view == null:
		return
	var ghost := _view.duplicate() as Node2D
	ghost.get_node("Anim").free()  # a still copy, no animation
	parent.add_child(ghost)
	ghost.global_position = _view.global_position
	ghost.scale = rig.scale
	ghost.modulate = Color(0.30, 1.0, 0.50, 0.55)
	ghost.z_index = -1
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, tuning.afterimage_life)
	tween.tween_callback(ghost.queue_free)


# --- Hit feel -------------------------------------------------------------------------------

func _hitstop() -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(tuning.hitstop_time, true, false, true).timeout
	Engine.time_scale = 1.0


func _shake() -> void:
	var tween := camera.create_tween()
	for i in 4:
		var offset := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * tuning.shake_strength
		tween.tween_property(camera, "offset", offset, 0.025)
	tween.tween_property(camera, "offset", Vector2.ZERO, 0.04)


# --- Animation ------------------------------------------------------------------------------

func _update_state_and_animation() -> void:
	if state == State.ATTACK or state == State.FLASH_STEP:
		return
	state = State.RUN if velocity.length() > 20.0 else State.IDLE
	var wanted := "run" if state == State.RUN else "idle"
	if _anim_name != wanted:
		_play(wanted, 0.08)
