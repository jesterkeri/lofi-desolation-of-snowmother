class_name PlayerTuning
extends Resource
## Every movement and combat number for Lofi, in one place.
## Edit data/tuning/player_tuning.tres (in the editor's Inspector or as text) to change how Lofi feels.
## Isometric game (Hades-style view): no gravity; input is screen-relative (up = up on screen).

@export_group("Move")
@export var run_speed := 470.0          ## Top speed across the screen, pixels per second.
@export var sprint_speed_scale := 1.3   ## Sprinting (hold Shift, or L3) moves at this share of run speed.
@export var facing_deadband := 4.0      ## Degrees past a facing's edge before he turns to the next one.
@export var sprint_trail_interval := 0.045 ## Seconds between the sprint's blur afterimages.
@export var sprint_trail_life := 0.16   ## How long each blur afterimage takes to fade.
@export var steer_deadzone := 90.0      ## (old W-toward-the-cursor scheme, unused since 18 Dec)
@export var steer_stick := 0.5          ## A controller's right stick pushed past this sets where he faces (twin-stick).
@export var aim_hold := 0.25            ## Seconds the right stick's aim holds after you let go (it springs back past the centre).
@export var strafe_speed_scale := 0.8   ## Stepping sideways (facing the aim) runs at this share of run speed.
@export var back_speed_scale := 0.65    ## Backing off (facing the aim) runs at this share of run speed.
@export var strafe_angle := 55.0        ## Moving more than this many degrees off his facing plays the side step.
@export var back_angle := 125.0         ## Moving more than this many degrees off his facing plays the backpedal.
@export var mouse_aim_deadzone := 24.0  ## Cursor closer than this (px) to his feet: he keeps the facing he has.
@export var click_arrive := 14.0        ## Left-click move: he has arrived when his feet are this close (floor px) to the spot.
@export var click_give_up := 0.35       ## Left-click move: seconds without getting closer to the spot (a wall, a cliff) before he stops trying.
@export var face_cursor_at_rest := false  ## Standing still, the cursor turns him. Off = Path of Exile 2's way: he keeps the way he faced until he moves or swings.
@export var turn_rate := 1100.0          ## Degrees a second he turns while running.
@export var turn_rate_still := 1300.0   ## And from a standstill: quick, but still a turn, not a jump.
@export var turn_arc := true            ## He runs the way he faces while turning (a small arc), not sideways into the new way.
@export var stick_start := 0.18         ## A thumbstick push (past its dead zone, 0..1) needed to start him running.
@export var stick_keep := 0.08          ## Once running, he keeps going down to this push (no stutter at the edge).
@export var camera_zoom := 0.62  ## How far the camera sits back: below 1 shows more of the world.
@export var vertical_speed_scale := 0.6 ## Up/down on screen is slower: the floor is seen at an angle (true iso would be 0.5).
@export var accel := 7000.0             ## How fast Lofi reaches top speed.
@export var decel := 7000.0             ## How fast Lofi stops when the keys are released.
@export var move_transitions := true  ## Play the start / stop / turn clips when the views have them.
@export var stop_slide_time := 0.15      ## Stopping from a run: seconds he slides to a halt while the stop clip plants and settles.
@export var turn_angle := 135.0          ## A change of direction at least this sharp while running plays the turn clip.
@export var turn_pivot := 0.45           ## Share of the turn clip spent braking along the old direction before pushing off the new way.
@export var start_run_phase := 0.0       ## Where in the run loop (0..1) the start clip hands over to the run.

@export_group("Flash step")
@export var flash_step_speed := 1500.0
@export var flash_step_duration := 0.14 ## Distance = speed * duration (about 210 px sideways).
@export var flash_step_cooldown := 0.6
@export var flash_step_exit_speed_scale := 0.35 ## Momentum kept when the dash ends.
@export var afterimage_interval := 0.03
@export var afterimage_life := 0.28

@export_group("Dodge roll")
## The everyday dodge. Enemies' bodies stop him (the flash step goes through them).
@export var roll_distance := 375.0      ## floor px from the leap to standing: running on, he is then where a flash step would have taken him (_test_roll)
@export var roll_rate := 1.4           ## how fast the 0.67 s of drawings play
@export var roll_safe := Vector2(0.04, 0.42) ## from / to, in seconds of the drawings: nothing can hit him then
@export var roll_cancel := 0.80         ## share of the roll after which running on, a swing or another dodge may take over (his feet are under him)
@export var roll_cooldown := 0.10       ## seconds before the next one

@export_group("Vines")
## The vine attack he buys at the workshop (Vines). His own drawings say when the sword goes in and when he is free again.
@export var vine_cooldown := 10.0       ## seconds before the next one
@export var vine_safe := Vector2(0.25, 0.70) ## from / to, in seconds of the move: in the air nothing can hit him

@export_group("Healing")
@export var calm_after := 4.0           ## seconds after the last blow, given or taken, with nobody hunting him
@export var calm_heal := 0.02           ## then this share of his health comes back every second (50 s from nothing to full)
@export var kill_heal := 0.05           ## share of his health for every enemy he beats
## The flask. How many he carries is in the level's data.
@export var flask_heal := 0.45          ## share of his health in one of them
@export var flask_time := 0.95          ## seconds he stands still to drink ...
@export var flask_sip := 0.4            ## ... after so many he has drunk: until then a blow interrupts him and the flask stays full
@export var flask_free := 0.65          ## ... and after so many he can move and strike again
@export var flask_pour := 0.55          ## seconds until all of it has gone into his health

@export_group("Attack")
@export var attack_duration := 0.32
@export var attack_active_start := 0.08 ## Hitbox switches on (seconds into the swing).
@export var attack_active_end := 0.19   ## Hitbox switches off.
@export var attack_reach := 60.0        ## Distance from Lofi to the centre of the hit, on the ground.
@export var attack_move_scale := 0.25   ## Lofi slows to this share of run speed while swinging.
@export var attack_lunge_speed := 320.0 ## Small step toward the aim direction at the start of a swing.
@export var attack_damage := 1
@export var sheathe_delay := 2.0        ## Seconds out of combat before the greatsword goes back on his back.

@export_group("Combo")
@export var combo_speed := 1.7  ## Plays the combo frames this much faster (1 = as rendered, already 1.5x Mixamo). 1.2 until 23 Dec; then
@export var sword_speed := 1.0          ## The second combo (23 Dec) is drawn at its final speed: 1 = as drawn. combo_speed only drives the first one.
@export var combo_window := 0.35        ## After a move ends, pressing attack within this many seconds carries on the combo.
@export var windup_rate := 1.0  ## The coil before each strike plays at this share of combo_speed. 1 = the motion capture's own timing.
@export var strike_rate := 1.0         ## The strike frames play at this multiple of combo_speed. 1 = as captured.
@export var strike_hold := 0.0         ## Seconds frozen on the strike pose after each strike, hit or miss. 0 = none (the hit-stop on a landed blow stays).
@export var recover_rate := 1.5        ## The recovery after a strike plays at this share of combo_speed.
@export var recover_cancel := 0.25      ## Share of a move's recovery into the guard after which moving cuts it short (he gets up first).
@export var recover_steer := 0.0       ## Share of attack_move_scale he may steer during a move's recovery. 0 = feet planted until the move ends (no gliding with the sword down).
@export var attack_step := 1  ## Drawings per N frames in wind-ups/recoveries. 1 = every frame.
@export var strike_step := 1           ## The strikes and the slam's dive show a new drawing every N frames (1 = every frame: the swing itself stays fluid).
@export var anticipation_hold := 0.0   ## Seconds frozen on the coiled pose before each strike (0 = none; a freeze read as robotic).
@export var combo_lunge_scale := 1.3    ## Scales how far each move carries Lofi forward.
@export var lunge_stop := 110.0         ## A move's lunge stops when an enemy is this close ahead (floor px), so the combo stays on it.
@export var seek_range := 260.0         ## A strike turns to the nearest enemy this close (floor px) ...
@export var seek_angle := 65.0          ## ... and no further off his way than this (degrees).
@export var seek_angle_aimed := 22.0    ## The same while the player aims with the mouse or the right stick: his aim comes first.
@export var slam_height := 200.0        ## Move 5: how high (px) Lofi reappears above the floor after the teleport.
@export var slam_camera_follow := 0.5   ## Move 5: the camera rises this share of his height, so the raised blade stays on screen.
@export var slam_vanish := 0.12         ## Move 5: seconds he is gone in the smoke before reappearing in the air.
@export var slam_hang := 0.3            ## Move 5: seconds he hangs in the air, blade cocked, before the drop (not sped up by combo_speed).
@export var slam_dive := 0.15            ## Move 5: seconds for the swing over the top and the dive onto the target (8 frames).
@export var slam_hold := 0.28            ## Move 5: seconds he holds the landing crouch after the impact.
@export var slam_hop := 0.35            ## Move 5: metres the teleport carries him forward.
@export var slam_drift := 0.1           ## Move 5: metres he drifts forward while hanging in the air.
@export var slam_dive_forward := 0.45   ## Move 5: metres the dive carries him forward (it lands ahead, at an angle).
@export var slam_radius := 120.0        ## Move 5: the landing hits everything this far around the impact (px, on the floor).

@export_group("Health")
@export var max_hp := 100               ## Lofi's health.
@export var hurt_invuln := 0.8          ## Seconds he can't be hit again after a hit (he blinks).
@export var hurt_knockback := 260.0     ## A hit nudges him this fast (px/s) away from the blow, unless he is mid-swing.
@export var revive_invuln := 1.5        ## Seconds of safety after getting back up.

@export_group("Hit feel")
@export var hitstop_time := 0.06        ## The world freezes this long when a hit lands.
@export var shake_strength := 6.0
