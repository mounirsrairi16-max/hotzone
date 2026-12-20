class_name MovementConfig
extends Resource
## Realistic infantry movement tuning (adapted from IONFALL's MovementConfig).
## No slide, no double jump and no mantle: walk, sprint, crouch, jump.

@export_group("Speeds (m/s)")
@export var walk_speed: float = 4.2
@export var sprint_speed: float = 6.2
@export var crouch_speed: float = 2.2
@export var air_wish_speed_cap: float = 0.9

@export_group("Acceleration")
@export var ground_accel: float = 14.0
@export var air_accel: float = 20.0
@export var friction: float = 9.0
@export var stop_speed: float = 3.0
@export var gravity: float = 18.0

@export_group("Jumping")
@export var jump_velocity: float = 5.0
## Kept for state compatibility; unused (no air jump).
@export var double_jump_velocity: float = 0.0
@export_range(0.0, 1.0) var double_jump_redirect: float = 0.0
@export var coyote_ticks: int = 6
@export var jump_buffer_ticks: int = 6

@export_group("Body")
@export var capsule_radius: float = 0.35
@export var stand_height: float = 1.8
@export var crouch_height: float = 1.15
@export var eye_stand: float = 1.62
@export var eye_crouch: float = 1.02
@export var eye_slide: float = 0.8
@export var max_floor_angle_deg: float = 46.0
@export var snap_length: float = 0.3


func height_for(stance: PlayerSimState.Stance) -> float:
	return stand_height if stance == PlayerSimState.Stance.STAND else crouch_height


func eye_for(stance: PlayerSimState.Stance) -> float:
	match stance:
		PlayerSimState.Stance.CROUCH:
			return eye_crouch
		PlayerSimState.Stance.SLIDE:
			return eye_slide
	return eye_stand
