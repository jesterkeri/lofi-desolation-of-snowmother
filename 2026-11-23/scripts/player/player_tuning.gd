class_name PlayerTuning
extends Resource
## Every movement and combat number for Lofi, in one place.
## Edit data/tuning/player_tuning.tres (in the editor's Inspector or as text) to change how Lofi feels.
## Isometric game (Hades-style view): no gravity; input is screen-relative (up = up on screen).

@export_group("Move")
@export var run_speed := 360.0          ## Top speed across the screen, pixels per second.
@export var vertical_speed_scale := 0.8 ## Up/down on screen is slower: the floor is seen at an angle.
@export var accel := 3200.0             ## How fast Lofi reaches top speed.
@export var decel := 3800.0             ## How fast Lofi stops when the keys are released.

@export_group("Flash step")
@export var flash_step_speed := 1500.0
@export var flash_step_duration := 0.14 ## Distance = speed * duration (about 210 px sideways).
@export var flash_step_cooldown := 0.6
@export var flash_step_exit_speed_scale := 0.35 ## Momentum kept when the dash ends.
@export var afterimage_interval := 0.03
@export var afterimage_life := 0.28

@export_group("Attack")
@export var attack_duration := 0.32
@export var attack_active_start := 0.08 ## Hitbox switches on (seconds into the swing).
@export var attack_active_end := 0.19   ## Hitbox switches off.
@export var attack_reach := 60.0        ## Distance from Lofi to the centre of the hit, on the ground.
@export var attack_move_scale := 0.25   ## Lofi slows to this share of run speed while swinging.
@export var attack_lunge_speed := 320.0 ## Small step toward the aim direction at the start of a swing.
@export var attack_damage := 1

@export_group("Hit feel")
@export var hitstop_time := 0.06        ## The world freezes this long when a hit lands.
@export var shake_strength := 6.0
