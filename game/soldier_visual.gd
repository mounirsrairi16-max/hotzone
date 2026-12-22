class_name SoldierVisual
extends Node3D
## Another fighter as seen in the world: the realistic HOTZONE soldier
## (assets/models/characters/hotzone_soldier.glb: 53-bone rig, ~52k tris,
## baked textures). The GLB ships without animation clips, so the Idle, Run
## and Crouch poses are driven here: every frame the bones are rotated around
## model-space axes on top of their rest pose (see _apply_pose). The name tag
## carries the team colour.

const SCENE_PATH := "res://assets/models/characters/hotzone_soldier.glb"
const TEAM_COLORS: Array[Color] = [Color(0.10, 0.30, 0.80), Color(0.72, 0.12, 0.08)]
## The GLB faces +Z; the simulation's yaw 0 looks along -Z.
const MODEL_YAW := PI

# --- Procedural animation (radians, metres) ---
const RUN_LEG_SWING := 0.50     # hip swing amplitude at a run
const RUN_ARM_SWING := 0.55     # arm swing (opposite to the same-side leg)
const RUN_CADENCE_MIN := 0.85   # gait cycles per second (each = 2 steps)
const RUN_CADENCE_MAX := 1.50
const ARM_TUCK := 0.50          # A-pose arms brought down to the sides
const ELBOW_IDLE := 0.55
const ELBOW_RUN := -1.15
const CROUCH_DROP := 0.325
const CROUCH_THIGH_L := 0.98
const CROUCH_THIGH_R := 0.90
const CROUCH_CALF_L := 1.55
const CROUCH_CALF_R := 1.60

const ANIM_BONES: Array[String] = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
		"upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r",
		"thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"]
const AXIS_X := Vector3(1.0, 0.0, 0.0)
const AXIS_Y := Vector3(0.0, 1.0, 0.0)
const AXIS_Z := Vector3(0.0, 0.0, 1.0)

static var _scene: PackedScene

var _prev_pos := Vector3.ZERO
var _curr_pos := Vector3.ZERO
var _prev_yaw: float = 0.0
var _curr_yaw: float = 0.0
var _snap: bool = true
var _last_life: int = -1
var _tag: Label3D
var _model: Node3D

# Rig + animation state.
var _sk: Skeleton3D
var _has_rig: bool = false
var _idx: Dictionary = {}        ## bone name -> bone index
var _rest_basis: Dictionary = {} ## bone name -> global rest basis (G)
var _rest_inv: Dictionary = {}   ## bone name -> inverse global rest basis (G^-1)
var _rest_local: Dictionary = {} ## bone name -> local rest basis
var _pelvis_rest := Vector3.ZERO
var _pelvis_inv := Basis.IDENTITY
var _speed: float = 0.0
var _moving: bool = false
var _crouching: bool = false
var _move_blend: float = 0.0
var _crouch_blend: float = 0.0
var _phase: float = 0.0
var _time: float = 0.0


func setup(display_name: String, color: Color) -> void:
	if _scene == null and ResourceLoader.exists(SCENE_PATH):
		_scene = load(SCENE_PATH)
	if _scene != null:
		_model = _scene.instantiate()
		_model.rotation.y = MODEL_YAW
		add_child(_model)
		_bind_rig()
	_tag = Label3D.new()
	_tag.text = display_name
	_tag.position = Vector3(0, 2.12, 0)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.font_size = 30
	_tag.pixel_size = 0.0035
	_tag.outline_size = 8
	_tag.modulate = color.lightened(0.45)
	_tag.no_depth_test = false
	add_child(_tag)


## Caches the bones used by the procedural pose. A bone-local pose rotation
## rest_local * G^-1 * R * G turns the model-space rotation R into that bone's
## pose (pose is the absolute local transform, equal to rest when unposed).
func _bind_rig() -> void:
	var skels := _model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	_sk = skels[0] as Skeleton3D
	for bn in ANIM_BONES:
		var i := _sk.find_bone(bn)
		if i < 0:
			continue
		var g := _sk.get_bone_global_rest(i).basis
		_idx[bn] = i
		_rest_basis[bn] = g
		_rest_inv[bn] = g.inverse()
		_rest_local[bn] = _sk.get_bone_rest(i).basis
	if _idx.has("pelvis"):
		var pi: int = _idx["pelvis"]
		_pelvis_rest = _sk.get_bone_pose_position(pi)
		var parent := _sk.get_bone_parent(pi)
		_pelvis_inv = _sk.get_bone_global_rest(parent).basis.inverse() if parent >= 0 else Basis.IDENTITY
	_has_rig = _idx.size() == ANIM_BONES.size()
	_apply_pose()


## `prev` null: `curr` is already at its place (immediate).
func update_from(prev: PlayerSimState, curr: PlayerSimState, alpha: float) -> void:
	if prev == null:
		_snap = true
	elif prev.life_gen != _last_life or prev.discontinuity_gen != curr.discontinuity_gen:
		_snap = true
	_prev_pos = prev.position if prev != null and not _snap else curr.position
	_prev_yaw = prev.yaw if prev != null and not _snap else curr.yaw
	_curr_pos = curr.position
	_curr_yaw = curr.yaw
	_last_life = curr.life_gen
	_snap = false
	global_position = _prev_pos.lerp(_curr_pos, alpha)
	rotation.y = lerp_angle(_prev_yaw, _curr_yaw, alpha)
	visible = curr.alive
	_speed = Vector2(curr.velocity.x, curr.velocity.z).length()
	_moving = curr.alive and curr.is_on_floor() and _speed > 0.5
	_crouching = curr.alive and curr.stance != PlayerSimState.Stance.STAND


func _process(delta: float) -> void:
	_advance(delta)


## Steps the animation by `delta` seconds (also called directly by checks).
func _advance(delta: float) -> void:
	if not _has_rig:
		return
	_time += delta
	_move_blend = move_toward(_move_blend, 1.0 if _moving else 0.0, delta * 6.0)
	_crouch_blend = move_toward(_crouch_blend, 1.0 if _crouching else 0.0, delta * 7.0)
	if _move_blend > 0.0:
		# Faster cadence at higher speed; each cycle is two steps.
		var hz := clampf(RUN_CADENCE_MIN + (_speed - 1.0) * 0.11, RUN_CADENCE_MIN, RUN_CADENCE_MAX)
		_phase = fmod(_phase + delta * TAU * hz * _move_blend, TAU)
	_apply_pose()


## Rotates `bone` around the model-space X, Y and Z axes (R = Rx * Ry * Rz)
## relative to its rest pose.
func _set_rot(bone: String, rx: float, ry: float, rz: float) -> void:
	var i: int = _idx[bone]
	var r: Basis = _rest_inv[bone]
	if rx != 0.0:
		r = r * Basis(AXIS_X, rx)
	if ry != 0.0:
		r = r * Basis(AXIS_Y, ry)
	if rz != 0.0:
		r = r * Basis(AXIS_Z, rz)
	_sk.set_bone_pose_rotation(i, (_rest_local[bone] * r * _rest_basis[bone]).get_rotation_quaternion())


func _apply_pose() -> void:
	if not _has_rig:
		return
	var run := _move_blend
	var cr := _crouch_blend
	var rest := 1.0 - run
	var t := _time
	var p := _phase
	var breathe := sin(t * 1.7)
	var lean := 0.12 * run + 0.26 * cr + 0.016 * breathe * rest
	# Torso: leans forward while running / crouching, breathes at rest and
	# counter-twists the shoulders against the legs.
	_set_rot("spine_01", lean * 0.55, 0.0, 0.0)
	_set_rot("spine_02", lean * 0.30 + 0.018 * breathe * rest, 0.10 * run * sin(p), 0.0)
	_set_rot("spine_03", lean * 0.20 + 0.010 * sin(t * 1.7 + 0.6) * rest, 0.07 * run * sin(p), 0.0)
	_set_rot("neck_01", -lean * 0.55, -0.05 * run * sin(p), 0.0)
	_set_rot("head", -lean * 0.35 + 0.015 * sin(t * 0.9) * rest, 0.04 * sin(t * 0.37 + 1.0) * rest, 0.0)
	# Legs. q is this leg's gait phase (+PI for the other leg): the leg is
	# forward when sin(q) = +1, the knee folds mid-swing and dips mid-stance,
	# the heel lifts at toe-off and the foot stays mostly level.
	var hip_pitch := 0.03 * run + 0.12 * cr
	for side in ["l", "r"]:
		var q := p if side == "l" else p + PI
		var thigh: float = -RUN_LEG_SWING * sin(q) * run \
				- (CROUCH_THIGH_L if side == "l" else CROUCH_THIGH_R) * cr
		var fold := pow(maxf(0.0, cos(q + 0.20)), 1.5)
		var dip := pow(maxf(0.0, cos(q - PI)), 2.0)
		var calf: float = run * (0.20 + 1.05 * fold + 0.25 * dip) \
				+ (CROUCH_CALF_L if side == "l" else CROUCH_CALF_R) * cr
		var push := run * 0.30 * pow(maxf(0.0, -sin(q)), 2.0)
		_set_rot("thigh_" + side, thigh, 0.0, 0.0)
		_set_rot("calf_" + side, calf, 0.0, 0.0)
		_set_rot("foot_" + side, -(0.85 + 0.15 * cr) * (hip_pitch + thigh + calf) + push, 0.0, 0.0)
		_set_rot("ball_" + side, -push * 0.85, 0.0, 0.0)
	# Arms: tucked in from the A-pose, swinging against the same-side leg,
	# elbows relaxed at rest and bent about 90 degrees at a run.
	var arm := RUN_ARM_SWING * run + 0.04 * rest * sin(t * 1.7)
	_set_rot("upperarm_l", arm * sin(p), 0.0, -ARM_TUCK)
	_set_rot("upperarm_r", -arm * sin(p), 0.0, ARM_TUCK)
	var elbow := lerpf(ELBOW_IDLE, ELBOW_RUN, run) - 0.25 * cr
	_set_rot("lowerarm_l", elbow, 0.0, 0.0)
	_set_rot("lowerarm_r", elbow, 0.0, 0.0)
	# Pelvis: bobs with the stride (lowest at mid-stance), drops in a crouch
	# and rolls with the supporting leg.
	if _idx.has("pelvis"):
		var bob := run * (-0.044 + 0.020 * cos(2.0 * p)) - CROUCH_DROP * cr
		var shift := 0.010 * run * sin(p) + 0.008 * rest * sin(t * 0.7)
		_sk.set_bone_pose_position(_idx["pelvis"], _pelvis_rest + _pelvis_inv * Vector3(shift, bob, 0.0))
		var roll := 0.035 * run * sin(p) + 0.012 * rest * sin(t * 0.7)
		_set_rot("pelvis", hip_pitch, -0.09 * run * sin(p), roll)
