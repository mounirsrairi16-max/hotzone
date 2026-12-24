class_name SoldierVisual
extends Node3D
## Another fighter as seen in the world: the realistic HOTZONE soldier
## (assets/models/characters/hotzone_soldier.glb) animated by the baked clip
## library (assets/models/characters/hotzone_anims.glb). The library is split
## into layers that key disjoint bone sets and therefore stack on one skeleton:
##   L_*  lower body (idle, 8-way walk / crouch / sprint, jump, fall, land)
##   U_*  upper body per weapon class (idle, move, sprint, aim, air, raise,
##        reload, bolt / lever / pump cycle)
##   F_*  full body one-shots (melee, grenade, spawn, death)
## Each layer has its own AnimationPlayer stepped manually from `_advance`.
## The name tag carries the team colour.

const SCENE_PATH := "res://assets/models/characters/hotzone_soldier.glb"
const ANIMS_PATH := "res://assets/models/characters/hotzone_anims.glb"
const TEAM_COLORS: Array[Color] = [Color(0.10, 0.30, 0.80), Color(0.72, 0.12, 0.08)]
## The GLB faces +Z; the simulation's yaw 0 looks along -Z.
const MODEL_YAW := PI
## Third-person weapon models (assets/models/weapons/<id>.glb); the knife and the
## grenade are shown in the hand during the melee / grenade full-body clips.
const WEAPON_PATH := "res://assets/models/weapons/%s.glb"

const WALK_SPEED := 4.2
const SPRINT_SPEED := 6.2
const CROUCH_SPEED := 2.2
const DIR8: Array[String] = ["F", "FL", "L", "BL", "B", "BR", "R", "FR"]

# --- Upper-body aim / recoil / flinch (procedural offsets on spine_03) --------
## The clips carry the weapon at combat-ready (barrel along the look line for
## yaw 0); these offsets make the torso, arms and weapon follow the fighter's
## look pitch and react to shots and hits.
const AIM_PITCH_LIMIT := 0.75  ## rad the torso tilt follows the look pitch
const RECOIL_PITCH := 0.050  ## rad muzzle-up kick that decays over RECOIL_TIME
const RECOIL_TIME := 0.12
const FLINCH_PITCH := 0.045
const FLINCH_ROLL := 0.075
const FLINCH_TIME := 0.25
## Muzzle flash shown at the muzzle of the third-person weapon on each shot.
const FLASH_TIME_MS := 55
## Weapon leaves the hand of a falling fighter once the hand is this low (m):
## it is then dropped flat on the ground beside the body.
const DROP_HAND_Y := 0.42

## Clips that repeat (the same list the Blender builder reports as loop = true).
const LOOP_CLIPS := {
	"L_IDLE": true, "L_FALL": true,
	"L_WALK_F": true, "L_WALK_FL": true, "L_WALK_FR": true, "L_WALK_L": true, "L_WALK_R": true,
	"L_WALK_B": true, "L_WALK_BL": true, "L_WALK_BR": true,
	"L_SPRINT_F": true, "L_SPRINT_FL": true, "L_SPRINT_FR": true,
	"L_CROUCH_IDLE": true, "L_CROUCH_F": true, "L_CROUCH_FL": true, "L_CROUCH_FR": true,
	"L_CROUCH_L": true, "L_CROUCH_R": true, "L_CROUCH_B": true, "L_CROUCH_BL": true, "L_CROUCH_BR": true,
	"U_RIFLE_IDLE": true, "U_RIFLE_MOVE": true, "U_RIFLE_SPRINT": true, "U_RIFLE_AIM": true, "U_RIFLE_AIR": true,
	"U_SHOTGUN_IDLE": true, "U_SHOTGUN_MOVE": true, "U_SHOTGUN_SPRINT": true, "U_SHOTGUN_AIM": true, "U_SHOTGUN_AIR": true,
	"U_BOLT_IDLE": true, "U_BOLT_MOVE": true, "U_BOLT_SPRINT": true, "U_BOLT_AIM": true, "U_BOLT_AIR": true,
	"U_LEVER_IDLE": true, "U_LEVER_MOVE": true, "U_LEVER_SPRINT": true, "U_LEVER_AIM": true, "U_LEVER_AIR": true,
	"U_PISTOL_IDLE": true, "U_PISTOL_MOVE": true, "U_PISTOL_SPRINT": true, "U_PISTOL_AIM": true, "U_PISTOL_AIR": true,
	"U_SHOTGUN_RELOAD_SHELL": true,
}

## Weapon id -> upper-body class.
const WEAPON_CLASS := {
	&"ak47": "RIFLE", &"mp5": "RIFLE", &"m14": "RIFLE", &"suomi": "RIFLE",
	&"shotgun": "SHOTGUN", &"m700": "BOLT", &"lever": "LEVER", &"m1911": "PISTOL",
}

## Weapon id -> reload clip (empty = generic class loop).
const RELOAD_CLIP := {
	&"ak47": "U_ak47_RELOAD", &"mp5": "U_mp5_RELOAD", &"m14": "U_m14_RELOAD", &"suomi": "U_suomi_RELOAD",
	&"m700": "U_m700_RELOAD", &"lever": "U_lever_RELOAD", &"m1911": "U_m1911_RELOAD",
	&"shotgun": "U_SHOTGUN_RELOAD_SHELL",
}

const LOWER_BONES: Array[String] = ["Root", "pelvis", "spine_01", "spine_02", "spine_03", "thigh_l", "calf_l", "foot_l", "ball_l",
	"thigh_r", "calf_r", "foot_r", "ball_r"]
const UPPER_BONES: Array[String] = ["clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r",
	"hand_l", "hand_r", "neck_01", "head"]

static var _scene: PackedScene
static var _lib: AnimationLibrary
static var _layer_libs: Dictionary = {}
static var _f_unkeyed: Array[String] = []
static var _weapon_scenes: Dictionary = {}  ## weapon model id -> PackedScene (or null)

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
var _speed: float = 0.0
var _moving: bool = false
var _crouching: bool = false
var _move_blend: float = 0.0
var _crouch_blend: float = 0.0
var _phase: float = 0.0
var _time: float = 0.0

# One player per layer (stepped by hand so headless checks are deterministic).
var _lower_ap: AnimationPlayer
var _upper_ap: AnimationPlayer
var _full_ap: AnimationPlayer
var _cur_lower: String = ""
var _cur_upper: String = ""
var _lower_lock: float = 0.0   ## seconds left in a lower one-shot (jump / land)
var _upper_lock: float = 0.0   ## seconds left in an upper one-shot (cycle / pump)
var _full_active: bool = false
var _full_left: float = 0.0
var _air_time: float = 0.0
var _slash_toggle: bool = false
var _melee_count: int = 0
var _was_crouched: bool = false
var _sg_reload: bool = false
var _inited: bool = false

# Third-person weapon in the right hand.
var _weapons: Dictionary = {}   ## model id -> Node3D holder (child of _model)
var _weapon_show: String = ""   ## model id currently visible ("" = none)
var _grip_x := Transform3D.IDENTITY
var _grip_conv := Basis.IDENTITY
var _grip_ready: bool = false

# Aim tilt, recoil, hit flinch and muzzle flash.
var _spine_idx: int = -1
var _recoil: float = 0.0      ## 1 -> 0 over RECOIL_TIME after a shot
var _fire_recent: float = 0.0  ## s left of "this fighter is shooting" (full aim lock)
var _flinch: float = 0.0      ## 1 -> 0 over FLINCH_TIME after a hit
var _flinch_side: float = 0.0  ## +1 hit pushes the body to its right, -1 left
var _flash_quad: MeshInstance3D
var _flash_kind: String = ""
var _flash_until_ms: int = 0

# Weapon dropped on death (kept on the ground until the next spawn).
var _dropped: bool = false
var _drop_node: Node3D

# Snapshot of the simulation state used by the animation rules.
var _c_alive: bool = true
var _c_vel := Vector3.ZERO
var _c_yaw: float = 0.0
var _c_pitch: float = 0.0
var _c_move_state: int = 0
var _c_stance: int = 0
var _c_sprinting: bool = false
var _c_aiming: bool = false
var _c_headshot: bool = false
var _c_life: int = 0
var _c_weapon_id: StringName = &""
var _c_reload: int = 0
var _c_switch: int = 0
var _c_melee: int = 0
var _c_throw: int = 0
var _c_seq: int = 0
var _p_reload: int = 0
var _p_melee: int = 0
var _p_throw: int = 0
var _p_seq: int = 0
var _p_alive: bool = true
var _p_life: int = 0
var _tr_death: bool = false
var _tr_spawn: bool = false
var _tr_melee: bool = false
var _tr_throw: bool = false
var _tr_fire: bool = false


static func _animation_library() -> AnimationLibrary:
	if _lib != null:
		return _lib
	if not ResourceLoader.exists(ANIMS_PATH):
		return null
	var ps: PackedScene = load(ANIMS_PATH)
	if ps == null:
		return null
	var inst := ps.instantiate()
	var aps := inst.find_children("*", "AnimationPlayer", true, false)
	if aps.is_empty():
		inst.free()
		return null
	var ap := aps[0] as AnimationPlayer
	_lib = ap.get_animation_library("")
	inst.free()
	if _lib != null:
		for n in _lib.get_animation_list():
			var anim: Animation = _lib.get_animation(n)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR if LOOP_CLIPS.has(n) else Animation.LOOP_NONE
	return _lib


func setup(display_name: String, color: Color) -> void:
	if _scene == null and ResourceLoader.exists(SCENE_PATH):
		_scene = load(SCENE_PATH)
	if _scene != null:
		_model = _scene.instantiate()
		_model.rotation.y = MODEL_YAW
		add_child(_model)
		_bind_rig()
		_setup_players()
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


func _bind_rig() -> void:
	var skels := _model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	_sk = skels[0] as Skeleton3D
	_has_rig = _sk != null and _sk.get_bone_count() == 55
	if _has_rig:
		_spine_idx = _sk.find_bone("spine_03")
		_compute_weapon_grip()


## The GLB writes every one of the 55 joints for every clip (constant keys on
## bones the clip does not animate). Playing an L_* and a U_* clip on two
## players would let the constant tracks reset the other layer. So each layer
## gets a filtered copy of the library that only holds its own bones.
static func _layer_library(layer: String) -> AnimationLibrary:
	if _layer_libs.has(layer):
		return _layer_libs[layer]
	var src := _animation_library()
	if src == null:
		return null
	if layer == "F":
		_layer_libs[layer] = src
		return src
	var keep := {}
	if layer == "L":
		for b in LOWER_BONES:
			keep[b] = true
	else:
		for b in UPPER_BONES:
			keep[b] = true
		for f in ["thumb", "index", "middle", "ring", "pinky"]:
			for j in [1, 2, 3]:
				for side in ["l", "r"]:
					keep["%s_0%d_%s" % [f, j, side]] = true
	var lib := AnimationLibrary.new()
	for n in src.get_animation_list():
		var prefix := str(n).substr(0, 1)
		if (layer == "L" and prefix != "L") or (layer == "U" and prefix != "U"):
			continue
		lib.add_animation(n, _filtered(src.get_animation(n), keep))
	_layer_libs[layer] = lib
	return lib


static func _filtered(anim: Animation, keep: Dictionary) -> Animation:
	var out: Animation = anim.duplicate(true)
	for t in range(out.get_track_count() - 1, -1, -1):
		var path := str(out.track_get_path(t))
		var bone := path.get_slice(":", path.get_slice_count(":") - 1)
		if not keep.has(bone):
			out.remove_track(t)
	return out


func _setup_players() -> void:
	if not _has_rig:
		return
	var lib_l := _layer_library("L")
	var lib_u := _layer_library("U")
	var lib_f := _layer_library("F")
	if lib_l == null or lib_u == null or lib_f == null:
		return
	_lower_ap = _make_player(lib_l, "AnimLower")
	_upper_ap = _make_player(lib_u, "AnimUpper")
	_full_ap = _make_player(lib_f, "AnimFull")


## One manual-step AnimationPlayer under the model: track paths in the library
## are "HZ_Soldier_rig/Skeleton3D:<bone>", the same layout the soldier GLB has.
func _make_player(lib: AnimationLibrary, pname: String) -> AnimationPlayer:
	var ap := AnimationPlayer.new()
	ap.name = pname
	ap.root_node = NodePath("..")
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_model.add_child(ap)
	ap.add_animation_library("", lib)
	return ap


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
	visible = true
	_speed = Vector2(curr.velocity.x, curr.velocity.z).length()
	_moving = curr.alive and curr.is_on_floor() and _speed > 0.5
	_crouching = curr.alive and curr.stance != PlayerSimState.Stance.STAND
	# Snapshot the simulation fields that pick the clips.
	_c_alive = curr.alive
	_c_vel = curr.velocity
	_c_yaw = curr.yaw
	_c_pitch = curr.pitch
	_c_move_state = curr.move_state
	_c_stance = curr.stance
	_c_sprinting = curr.sprinting
	_c_aiming = curr.aiming
	_c_headshot = curr.headshot_death
	_c_life = curr.life_gen
	var w := curr.weapon()
	_c_weapon_id = w.id if w != null else &""
	_c_reload = curr.reload[curr.weapon_slot] if curr.weapon_slot >= 0 and curr.weapon_slot < curr.reload.size() else 0
	_c_switch = curr.switch_ticks
	_c_melee = curr.melee_cooldown
	_c_throw = curr.throw_cooldown
	_c_seq = curr.action_seq
	if _inited:
		_tr_death = not _c_alive and _p_alive
		_tr_spawn = _c_alive and (not _p_alive or _c_life != _p_life)
		_tr_melee = _c_melee > 0 and _p_melee == 0
		_tr_throw = _c_throw > 0 and _p_throw == 0
		_tr_fire = _c_seq > _p_seq
	_p_reload = _c_reload
	_p_melee = _c_melee
	_p_throw = _c_throw
	_p_seq = _c_seq
	_p_alive = _c_alive
	_p_life = _c_life
	_inited = true


func _process(delta: float) -> void:
	_advance(delta)
	if _flash_quad != null and _flash_quad.visible and Time.get_ticks_msec() >= _flash_until_ms:
		_flash_quad.visible = false


func _advance(delta: float) -> void:
	if not _has_rig or _lower_ap == null:
		return
	_time += delta
	_recoil = maxf(0.0, _recoil - delta / RECOIL_TIME)
	_flinch = maxf(0.0, _flinch - delta / FLINCH_TIME)
	_fire_recent = maxf(0.0, _fire_recent - delta)
	_move_blend = move_toward(_move_blend, 1.0 if _moving else 0.0, delta * 6.0)
	_crouch_blend = move_toward(_crouch_blend, 1.0 if _crouching else 0.0, delta * 7.0)
	if _move_blend > 0.0:
		var hz := clampf(0.85 + (_speed - 1.0) * 0.11, 0.85, 1.50)
		_phase = fmod(_phase + delta * TAU * hz * _move_blend, TAU)
	_consume_triggers()
	if _full_active:
		if _full_left > 0.0:
			_full_left -= delta
			_full_ap.advance(delta)
		elif _c_alive:
			_full_ap.stop()
			_full_active = false
			_cur_lower = ""
			_cur_upper = ""
			_update_weapon()
			return
		_update_weapon()
		return
	_update_lower(delta)
	_update_upper(delta)
	_apply_upper_tilt()
	_update_weapon()


func _consume_triggers() -> void:
	if _tr_death:
		_tr_death = false
		if _c_headshot:
			_start_full("F_DEATH_HEAD")
		else:
			_start_full("F_DEATH_BACK" if (_c_life % 2) == 0 else "F_DEATH_FRONT")
		return
	if _tr_spawn:
		_tr_spawn = false
		_clear_dropped()
		_start_full("F_SPAWN")
		return
	if _full_active:
		_tr_fire = false
		return
	if _tr_melee:
		_tr_melee = false
		_slash_toggle = not _slash_toggle
		_melee_count += 1
		# Charging forward (sprint) -> knife thrust; otherwise alternate R / L slashes.
		var fwd_speed := -(_c_vel.x * sin(_c_yaw) + _c_vel.z * cos(_c_yaw))
		if _c_sprinting and fwd_speed > 4.5:
			_start_full("F_MELEE_STAB")
		else:
			_start_full("F_MELEE_SLASH_R" if _slash_toggle else "F_MELEE_SLASH_L")
		return
	if _tr_throw:
		_tr_throw = false
		_start_full("F_GRENADE_UNDER" if _c_pitch < -0.35 else "F_GRENADE_OVER")
		return
	if _tr_fire:
		_tr_fire = false
		# Every firearm kicks the torso back a little (the recoil of a machine
		# gun burst): the knife and the grenade throw raise the same event.
		if WEAPON_CLASS.has(_c_weapon_id):
			_recoil = 1.0
			_fire_recent = 0.35
		match _weapon_class():
			"BOLT":
				_play_upper_once("U_BOLT_RACK")
			"LEVER":
				_play_upper_once("U_LEVER_RACK")
			"SHOTGUN":
				_play_upper_once("U_SHOTGUN_PUMP")


## Bones of the L/U layers that no F_* clip keys (Root, ball_l, ball_r). The F
## clips leave those bones at rest, so they are set to rest when a full-body
## clip starts; otherwise they would keep the last locomotion pose under it.
static func _f_unkeyed_bones() -> Array[String]:
	if not _f_unkeyed.is_empty():
		return _f_unkeyed
	var keys := {}
	var src := _animation_library()
	if src != null:
		for n in src.get_animation_list():
			if not str(n).begins_with("F_"):
				continue
			var anim := src.get_animation(n)
			for t in anim.get_track_count():
				var path := str(anim.track_get_path(t))
				keys[path.get_slice(":", path.get_slice_count(":") - 1)] = true
	for b in LOWER_BONES:
		if not keys.has(b):
			_f_unkeyed.append(b)
	for b in UPPER_BONES:
		if not keys.has(b):
			_f_unkeyed.append(b)
	return _f_unkeyed


func _reset_f_unkeyed() -> void:
	for bn in _f_unkeyed_bones():
		var i := _sk.find_bone(bn)
		if i < 0:
			continue
		var rest := _sk.get_bone_rest(i)
		_sk.set_bone_pose_position(i, rest.origin)
		_sk.set_bone_pose_rotation(i, rest.basis.get_rotation_quaternion())
		_sk.set_bone_pose_scale(i, rest.basis.get_scale())


func _start_full(clip: String) -> void:
	if _full_ap == null or not _full_ap.has_animation(clip):
		return
	_reset_f_unkeyed()
	_full_ap.play(clip, 0.06)
	_full_active = true
	_full_left = maxf(_full_ap.get_animation(clip).length - 0.02, 0.05)


func _weapon_class() -> String:
	return WEAPON_CLASS.get(_c_weapon_id, "RIFLE")


## Torso tilt (up, roll) in radians: look pitch + shot recoil + hit flinch.
func upper_tilt() -> Vector2:
	var up := clampf(_c_pitch, -AIM_PITCH_LIMIT, AIM_PITCH_LIMIT) + RECOIL_PITCH * _recoil - FLINCH_PITCH * _flinch
	var roll := FLINCH_ROLL * _flinch * _flinch_side
	return Vector2(up, roll)


## Aim offset on spine_03 (and with it the arms, the weapon and the head).
## Runs after the layer players advance. It rotates the upper body about the
## skeleton's right-left / forward axes so that the visible barrel ends up on
## the fighter's aim line (look pitch + recoil - flinch, plus the flinch roll).
## Because the rotation is computed from the barrel direction of the current
## clip pose, the torso lean of the lower-body clips (walk, crouch, landing)
## and the carry offset of the U clips are compensated in the same step.
func _apply_upper_tilt() -> void:
	if _spine_idx < 0:
		return
	var tr := upper_tilt()
	var g := _sk.get_bone_global_pose(_spine_idx)
	var target := Vector3(0.0, sin(tr.x), cos(tr.x))
	var r := Basis.IDENTITY
	var hb := _sk.find_bone("hand_r")
	if _grip_ready and hb >= 0:
		var pose := _sk.get_bone_global_pose(hb)
		var barrel := (pose.basis * _grip_x.basis * _grip_conv * Vector3(0.0, 0.0, -1.0)).normalized()
		if barrel.dot(target) < 0.99999:
			# Aiming or shooting: the barrel is locked to the aim line. Otherwise
			# (walking / crouching carry) half of the correction keeps the clip
			# pose (the hunched crouch, the ready carry) while staying close.
			var w := 1.0
			if not (_c_aiming or _fire_recent > 0.0):
				if _c_sprinting:
					w = 0.0  # keep the authored sprint carry (weapon high across the chest)
				elif _speed > 0.6 and not _crouching:
					w = 1.0  # walking carry: barrel on the look line
				else:
					w = 0.5  # idle / crouch: keep half of the clip pose (hunched crouch)
			r = Basis(Quaternion.IDENTITY.slerp(Quaternion(barrel, target), w))
	else:
		r = Basis(Vector3(1.0, 0.0, 0.0), -tr.x)
	if absf(tr.y) > 0.0001:
		r = Basis(Vector3(0.0, 0.0, 1.0), tr.y) * r
	_sk.set_bone_global_pose(_spine_idx, Transform3D(r * g.basis, g.origin))


## Called by the match when this fighter takes damage. `from_dir` is the
## world-space travel direction of the bullet (attacker -> target).
func on_hit(from_dir: Vector3) -> void:
	_flinch = 1.0
	var d := Vector2(from_dir.x, from_dir.z)
	if d.length() > 0.001:
		var right := Vector2(cos(_c_yaw), -sin(_c_yaw))
		_flinch_side = 1.0 if d.normalized().dot(right) >= 0.0 else -1.0


## Shows the muzzle flash at the Muzzle node of the visible weapon.
func flash() -> void:
	if _weapon_show == "":
		return
	var holder: Node3D = _weapons.get(_weapon_show)
	if holder == null or not holder.visible:
		return
	_ensure_flash(holder)
	if _flash_quad == null:
		return
	_flash_until_ms = Time.get_ticks_msec() + FLASH_TIME_MS
	_flash_quad.rotation.z = randf() * TAU
	_flash_quad.scale = Vector3.ONE * randf_range(0.8, 1.3)
	_flash_quad.visible = true


func flash_shown() -> bool:
	return _flash_quad != null and _flash_quad.visible


func _ensure_flash(holder: Node3D) -> void:
	if _flash_quad != null and _flash_kind == _weapon_show and is_instance_valid(_flash_quad) and _flash_quad.get_parent() != null:
		return
	if _flash_quad != null and is_instance_valid(_flash_quad):
		_flash_quad.queue_free()
	_flash_quad = null
	var mz := holder.find_child("Muzzle", true, false) as Node3D
	if mz == null:
		return
	var q := MeshInstance3D.new()
	q.name = "MuzzleFlash"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.55)
	q.mesh = quad
	# Additive star-shaped flash (was a flat opaque square).
	q.material_override = Effects.flash_material()
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.visible = false
	mz.add_child(q)
	_flash_quad = q
	_flash_kind = _weapon_show


func _play_lower(clip: String, blend: float, speed_scale: float) -> void:
	if _cur_lower != clip:
		if not _lower_ap.has_animation(clip):
			return
		_lower_ap.play(clip, blend)
		_cur_lower = clip
	_lower_ap.speed_scale = speed_scale


func _play_upper(clip: String, blend: float, speed_scale: float) -> void:
	if _cur_upper != clip:
		if not _upper_ap.has_animation(clip):
			return
		_upper_ap.play(clip, blend)
		_cur_upper = clip
	_upper_ap.speed_scale = speed_scale


func _play_upper_once(clip: String) -> void:
	if not _upper_ap.has_animation(clip):
		return
	if _cur_upper != clip:
		_upper_ap.play(clip, 0.06)
		_cur_upper = clip
	else:
		_upper_ap.seek(0.0, true)
	_upper_ap.speed_scale = 1.0
	_upper_lock = maxf(_upper_ap.get_animation(clip).length - 0.02, 0.05)


## 8-way travel direction of the velocity relative to the facing yaw.
func _travel_dir() -> String:
	var vx := _c_vel.x
	var vz := _c_vel.z
	if absf(vx) + absf(vz) < 0.05:
		return "F"
	var sy := sin(_c_yaw)
	var cy := cos(_c_yaw)
	var df := vx * (-sy) + vz * (-cy)      # along forward (-sin yaw, -cos yaw)
	var dl := vx * (-cy) + vz * (sy)       # along the character's left
	var angle := atan2(dl, df)
	var idx := posmod(int(round(angle / (PI * 0.25))), 8)
	return DIR8[idx]


func _update_lower(delta: float) -> void:
	if _lower_lock > 0.0:
		_lower_lock -= delta
		# The L_JUMP lock happens in the air: count it in the air time so the
		# soft / hard landing split sees the whole fall, not just its tail.
		if _c_move_state != PlayerSimState.Move.GROUND and _c_move_state != PlayerSimState.Move.SLIDE:
			_air_time += delta
		_lower_ap.advance(delta)
		return
	var on_floor := _c_move_state == PlayerSimState.Move.GROUND or _c_move_state == PlayerSimState.Move.SLIDE
	if not on_floor:
		_air_time += delta
		if _c_vel.y > 1.2 and _air_time < 0.45:
			_play_lower("L_JUMP", 0.08, 1.0)
			_lower_lock = 10.0 / 30.0
		else:
			_play_lower("L_FALL", 0.12, 1.0)
		_lower_ap.advance(delta)
		return
	if _air_time > 0.0:
		var hard := _air_time > 0.75
		_air_time = 0.0
		_play_lower("L_LAND_HARD" if hard else "L_LAND", 0.05, 1.0)
		_lower_lock = (20.0 if hard else 12.0) / 30.0
		_lower_ap.advance(delta)
		return
	var dname := _travel_dir()
	var spd := _speed
	# Crouching down / standing up from rest: play the transition once.
	var crouched := _c_stance != PlayerSimState.Stance.STAND
	if crouched != _was_crouched:
		_was_crouched = crouched
		if spd < 0.8:
			var tc := "L_TO_CROUCH" if crouched else "L_TO_STAND"
			_play_lower(tc, 0.08, 1.0)
			_lower_lock = maxf(_lower_ap.get_animation(tc).length - 0.04, 0.05)
			_lower_ap.advance(delta)
			return
	if _c_stance != PlayerSimState.Stance.STAND:
		if spd < 0.6:
			_play_lower("L_CROUCH_IDLE", 0.15, 1.0)
		else:
			_play_lower("L_CROUCH_" + dname, 0.15, clampf(spd / CROUCH_SPEED, 0.55, 1.6))
	elif spd < 0.6:
		_play_lower("L_IDLE", 0.18, 1.0)
	elif _c_sprinting:
		var sname := dname
		if dname == "F" or dname == "FL" or dname == "FR":
			sname = dname
		else:
			var sy := sin(_c_yaw)
			var cy := cos(_c_yaw)
			var dl := _c_vel.x * (-cy) + _c_vel.z * sy
			sname = "FL" if dl >= 0.0 else "FR"
		_play_lower("L_SPRINT_" + sname, 0.12, clampf(spd / SPRINT_SPEED, 0.55, 1.6))
	else:
		_play_lower("L_WALK_" + dname, 0.15, clampf(spd / WALK_SPEED, 0.55, 1.6))
	_lower_ap.advance(delta)


func _update_upper(delta: float) -> void:
	if not _c_alive:
		return
	var cls := _weapon_class()
	# Shotgun reload is per shell: START -> SHELL loop -> END.
	if _sg_reload and _c_reload <= 0:
		_sg_reload = false
		_play_upper_once("U_SHOTGUN_RELOAD_END")
	if _c_reload > 0:
		if _c_weapon_id == &"shotgun":
			if not _sg_reload:
				_sg_reload = true
				_play_upper_once("U_SHOTGUN_RELOAD_START")
			elif _upper_lock > 0.0:
				_upper_lock -= delta
				_upper_ap.advance(delta)
				return
			else:
				_play_upper("U_SHOTGUN_RELOAD_SHELL", 0.10, 1.0)
			_upper_ap.advance(delta)
			return
		var rc: String = RELOAD_CLIP.get(_c_weapon_id, "")
		if rc != "":
			_play_upper(rc, 0.10, 1.0)
			_upper_ap.advance(delta)
			return
	if _c_switch > 0:
		_play_upper("U_%s_RAISE" % cls, 0.08, 1.0)
		_upper_ap.advance(delta)
		return
	if _upper_lock > 0.0:
		_upper_lock -= delta
		_upper_ap.advance(delta)
		return
	var clip := "U_%s_IDLE" % cls
	if _c_move_state == PlayerSimState.Move.AIR:
		# Aiming or shooting in the air still shoulders the weapon (U_*_AIM):
		# the one-hand carry (U_*_AIR) is for moving through the air only.
		clip = "U_%s_AIM" % cls if (_c_aiming or _fire_recent > 0.0) else "U_%s_AIR" % cls
	elif _c_sprinting and _speed > 1.0 and _c_move_state == PlayerSimState.Move.GROUND:
		clip = "U_%s_SPRINT" % cls
	elif _c_aiming and _c_move_state == PlayerSimState.Move.GROUND:
		# Aiming holds the shouldered pose while walking / crouch-walking too:
		# before, a single step (speed >= 2 m/s) dropped the rifle back to the
		# hip pose (U_*_MOVE) between shots.
		clip = "U_%s_AIM" % cls
	elif _speed > 0.6:
		clip = "U_%s_MOVE" % cls
	_play_upper(clip, 0.15, 1.0)
	_upper_ap.advance(delta)


# --- Third-person weapon in the right hand -----------------------------------
# The clip builder (docs/character/work/hz_anim_core.py) drives the right hand
# from a weapon frame W (W.pos = right palm, W.f = forward / barrel, W.u = up):
# the hand rotation is G = W.rot * GRIP_R * HF^T with HF the hand frame from the
# finger rest pose. The weapon's transform relative to the hand_r bone is then
#   X.basis  = L^T * HF * GRIP_R^T        (L = hand_r rest basis)
#   X.origin = L^T * palm_dir             (palm = weapon_r bone, child of hand_r)
# which does not depend on W, so the weapon follows every clip exactly where the
# animation puts it (hip, sprint, aim, reload, knife slash, grenade throw).

static func _frame_from(a: Vector3, n: Vector3) -> Basis:
	var e1 := a.normalized()
	var e2 := (n - e1 * n.dot(e1)).normalized()
	var e3 := e1.cross(e2)
	return Basis(e1, e2, e3)


func _compute_weapon_grip() -> void:
	var hb := _sk.find_bone("hand_r")
	var pr := _sk.find_bone("weapon_r")
	var i0 := _sk.find_bone("index_01_r")
	var i3 := _sk.find_bone("pinky_01_r")
	var m1 := _sk.find_bone("middle_01_r")
	var m2 := _sk.find_bone("middle_02_r")
	if hb < 0 or pr < 0 or i0 < 0 or i3 < 0 or m1 < 0 or m2 < 0:
		return
	var rest_hand := _sk.get_bone_global_rest(hb)
	var palm_dir := _sk.get_bone_global_rest(pr).origin - rest_hand.origin
	var a := (_sk.get_bone_global_rest(i3).origin - _sk.get_bone_global_rest(i0).origin).normalized()
	var fd := (_sk.get_bone_global_rest(m2).origin - _sk.get_bone_global_rest(m1).origin).normalized()
	var hf := _frame_from(a, fd.cross(a))
	# GRIP_R = frame_from((0, 0.30, -1.0), (-1, 0.22, 0.08)): the right hand axes in
	# weapon-frame coordinates (right, forward, up), so the numbers are the same
	# in Blender and Godot (no axis conversion).
	var grip_r := _frame_from(Vector3(0.0, 0.30, -1.0), Vector3(-1.0, 0.22, 0.08))
	var l := rest_hand.basis.orthonormalized()
	var lt := l.transposed()
	_grip_x = Transform3D(lt * hf * grip_r.transposed(), lt * palm_dir)
	# The weapon GLBs point the barrel along -Z with +Y up and +X = shooter's
	# right (tools/blender/build_weapons.py): map that into the (right, forward,
	# up) weapon frame (columns r, f, u).
	_grip_conv = Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, -1.0, 0.0))
	_grip_ready = true


func _weapon_node(kind: String) -> Node3D:
	if _weapons.has(kind):
		return _weapons[kind]
	if not _weapon_scenes.has(kind):
		var path := WEAPON_PATH % kind
		_weapon_scenes[kind] = load(path) if ResourceLoader.exists(path) else null
	var ps: PackedScene = _weapon_scenes[kind]
	if ps == null:
		_weapons[kind] = null
		return null
	var holder := Node3D.new()
	holder.name = "Weapon_" + kind
	var inst: Node3D = ps.instantiate()
	# The knife model's origin is at the guard; move it so the fist is on the handle.
	if kind == "knife":
		inst.position = Vector3(0.0, 0.0, -0.05)
	holder.add_child(inst)
	holder.visible = false
	_model.add_child(holder)
	_weapons[kind] = holder
	return holder


func _set_weapon(kind: String) -> void:
	if kind != "" and _weapon_node(kind) == null:
		kind = ""
	if kind == _weapon_show:
		return
	_weapon_show = kind
	if _flash_quad != null and is_instance_valid(_flash_quad):
		_flash_quad.visible = false
	for k in _weapons:
		var n: Node3D = _weapons[k]
		if n != null:
			n.visible = (k == kind)


## World position of the muzzle of the weapon model shown right now (the
## "Muzzle" node of the weapon GLB), used by the match to start the tracer of a
## third-person shot at the visible barrel tip. Falls back to chest height when
## no model is shown.
func muzzle_position() -> Vector3:
	if _weapon_show != "" and _weapons.has(_weapon_show):
		var holder: Node3D = _weapons[_weapon_show]
		if holder != null and holder.is_visible_in_tree():
			var mz := holder.find_child("Muzzle", true, false) as Node3D
			if mz != null:
				return mz.global_position
			return holder.global_position
	return global_position + Vector3(0.0, 1.3, 0.0)


## Picks the model shown this frame and places it on the right hand.
func _update_weapon() -> void:
	if not _grip_ready or _sk == null:
		return
	var kind := ""
	var death_clip := false
	if _full_active:
		var clip := str(_full_ap.current_animation)
		if clip.begins_with("F_MELEE"):
			kind = "knife"
		elif clip.begins_with("F_GRENADE"):
			# The grenade leaves the hand at the release frame (t ~ 0.30 of the clip).
			if _c_alive:
				var dur := _full_ap.get_animation(clip).length
				if dur > 0.0 and _full_ap.current_animation_position < 0.31 * dur:
					kind = "frag_grenade"
		elif clip.begins_with("F_DEATH"):
			# The weapon stays in the hand during the fall and is then dropped
			# flat on the ground beside the body (audit ANIM-009).
			death_clip = true
			if not _dropped:
				kind = String(_c_weapon_id) if _c_weapon_id != &"" else ""
		elif clip.begins_with("F_SPAWN"):
			# The respawned fighter rises with the weapon already in hand.
			kind = String(_c_weapon_id) if _c_weapon_id != &"" else ""
	elif _c_alive and _c_weapon_id != &"":
		kind = String(_c_weapon_id)
	_set_weapon(kind)
	if kind == "":
		return
	var hb := _sk.find_bone("hand_r")
	if hb < 0:
		return
	var holder: Node3D = _weapons.get(kind)
	if holder == null:
		return
	var pose := _sk.get_bone_global_pose(hb)
	holder.transform = _sk.transform * pose * _grip_x * Transform3D(_grip_conv, Vector3.ZERO)
	if death_clip and _full_ap.current_animation_position > 0.15 and holder.global_position.y < DROP_HAND_Y:
		_drop_weapon(kind, holder.global_position)


## Lays a copy of the weapon flat on the ground at `at` (world) and hides the
## one in the hand.
func _drop_weapon(kind: String, at: Vector3) -> void:
	_dropped = true
	_set_weapon("")
	if not _weapon_scenes.has(kind):
		var path := WEAPON_PATH % kind
		_weapon_scenes[kind] = load(path) if ResourceLoader.exists(path) else null
	var ps: PackedScene = _weapon_scenes[kind]
	if ps == null:
		return
	if _drop_node == null:
		_drop_node = Node3D.new()
		_drop_node.name = "DroppedWeapon"
		add_child(_drop_node)
	var inst: Node3D = ps.instantiate()
	_drop_node.add_child(inst)
	# Barrel horizontal and the receiver on its side: roll 90 deg, yaw like the body.
	var yaw := _c_yaw + randf_range(-0.6, 0.6)
	var flat := Basis(Vector3(0.0, 1.0, 0.0), yaw) * Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5)
	inst.global_transform = Transform3D(flat, Vector3(at.x, 0.045, at.z))


func _clear_dropped() -> void:
	_dropped = false
	if _drop_node != null and is_instance_valid(_drop_node):
		for c in _drop_node.get_children():
			c.queue_free()


## World position of the dropped weapon model (Vector3.ZERO when none).
func dropped_position() -> Vector3:
	if _drop_node == null or _drop_node.get_child_count() == 0:
		return Vector3.ZERO
	return (_drop_node.get_child(0) as Node3D).global_position
