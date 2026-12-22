class_name SoldierVisual
extends Node3D
## Another fighter as seen in the world: the realistic HOTZONE soldier
## (assets/models/characters/hotzone_soldier.glb: 55-bone rig, ~52k tris,
## baked textures, 1.80 m) plus the baked animation library
## (assets/models/characters/hotzone_anims.glb, 30 fps clips).
##
## The clips are split into two layers that play at the same time on two
## AnimationPlayer nodes attached to the same skeleton:
##   - lower body (L_*): legs, pelvis, spine — picked from the movement state;
##   - upper body (U_*): arms, hands, fingers, head — weapon hold, reload, raise.
## Constant tracks of the other layer are stripped once at load, so the two
## players never overwrite each other. Both players run in MANUAL mode and are
## stepped from _advance(delta), so the same code drives the game and checks.
## The name tag carries the team colour.

const SCENE_PATH := "res://assets/models/characters/hotzone_soldier.glb"
const ANIMS_PATH := "res://assets/models/characters/hotzone_anims.glb"
## The GLB faces +Z; the simulation's yaw 0 looks along -Z.
const MODEL_YAW := PI
const FPS := 30.0
const TICK := 1.0 / 60.0
const FADE := 0.15

## Layers of the animation library (bone names from the hotzone_anims.glb test).
const LOWER_BONES: Array[String] = ["Root", "pelvis", "spine_01", "spine_02", "spine_03",
		"thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"]
const UPPER_BONES: Array[String] = ["clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r",
		"lowerarm_l", "lowerarm_r", "hand_l", "hand_r", "neck_01", "head"]
const LOOP_CLIPS: Array[String] = ["L_IDLE", "L_WALK_F", "L_SPRINT_F", "L_CROUCH_IDLE", "L_CROUCH_F",
		"L_FALL", "U_RIFLE_IDLE", "U_RIFLE_MOVE", "U_RIFLE_SPRINT", "U_RIFLE_AIM", "U_RIFLE_AIR"]
## Rifle-class reload clips, matched to the simulation's reload_ticks.
const RELOAD_CLIPS := {"ak47": "U_ak47_RELOAD", "mp5": "U_mp5_RELOAD", "m14": "U_m14_RELOAD",
		"suomi": "U_suomi_RELOAD"}
## Nominal ground speed of each locomotion clip (m/s): the clip plays at
## speed / nominal so the feet keep up with the body.
const WALK_SPEED := 4.2
const SPRINT_SPEED := 6.2
const CROUCH_SPEED := 2.2
const JUMP_TIME := 10.0 / FPS   ## L_JUMP length: after it the body is in L_FALL

static var _libs_ready: bool = false
static var _lower_lib: AnimationLibrary
static var _upper_lib: AnimationLibrary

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
var _ap_lower: AnimationPlayer
var _ap_upper: AnimationPlayer
var _state: PlayerSimState
var _speed: float = 0.0
var _moving: bool = false
var _crouching: bool = false
var _sprinting: bool = false
var _in_air: bool = false
var _air_time: float = 0.0
var _land_timer: float = 0.0
var _trans_timer: float = 0.0
var _trans_clip: String = ""
var _lower_clip: String = ""
var _upper_clip: String = ""
var _upper_started: bool = false
var _time: float = 0.0


func setup(display_name: String, color: Color) -> void:
	var ps: PackedScene = load(SCENE_PATH) if ResourceLoader.exists(SCENE_PATH) else null
	if ps != null:
		_model = ps.instantiate()
		_model.rotation.y = MODEL_YAW
		add_child(_model)
		_bind_rig()
	_tag = Label3D.new()
	_tag.text = display_name
	_tag.position = Vector3(0, 1.98, 0)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.font_size = 30
	_tag.pixel_size = 0.0035
	_tag.outline_size = 8
	_tag.modulate = color.lightened(0.45)
	_tag.no_depth_test = false
	add_child(_tag)


## Loads the animation library once (shared by every fighter) and strips every
## clip down to its own layer's bones.
static func _ensure_libs() -> void:
	if _libs_ready:
		return
	_libs_ready = true
	_lower_lib = AnimationLibrary.new()
	_upper_lib = AnimationLibrary.new()
	if not ResourceLoader.exists(ANIMS_PATH):
		return
	var ps: PackedScene = load(ANIMS_PATH)
	if ps == null:
		return
	var root: Node = ps.instantiate()
	var aps := root.find_children("*", "AnimationPlayer", true, false)
	if aps.is_empty():
		root.free()
		return
	var src: AnimationPlayer = aps[0] as AnimationPlayer
	var lower_set := {}
	for b in LOWER_BONES:
		lower_set[b] = true
	for clip_name in src.get_animation_list():
		var cn := String(clip_name)
		var is_lower := cn.begins_with("L_")
		if not is_lower and not cn.begins_with("U_"):
			continue
		var a: Animation = src.get_animation(cn).duplicate(true)
		var keep: Dictionary = lower_set if is_lower else _upper_set()
		for t in range(a.get_track_count() - 1, -1, -1):
			var path := String(a.track_get_path(t))
			var bone := path.get_slice(":", path.get_slice_count(":") - 1)
			if not keep.has(bone):
				a.remove_track(t)
		a.loop_mode = Animation.LOOP_LINEAR if LOOP_CLIPS.has(cn) else Animation.LOOP_NONE
		if is_lower:
			_lower_lib.add_animation(cn, a)
		else:
			_upper_lib.add_animation(cn, a)
	root.free()


static func _upper_set() -> Dictionary:
	var d := {}
	for b in UPPER_BONES:
		d[b] = true
	for fn in ["thumb", "index", "middle", "ring", "pinky"]:
		for j in [1, 2, 3]:
			for s in ["l", "r"]:
				d["%s_0%d_%s" % [fn, j, s]] = true
	return d


func _bind_rig() -> void:
	var skels := _model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	_sk = skels[0] as Skeleton3D
	_ensure_libs()
	_ap_lower = _make_player("LowerAnim", _lower_lib)
	_ap_upper = _make_player("UpperAnim", _upper_lib)
	_has_rig = _sk != null and _ap_lower != null and _ap_upper != null


func _make_player(node_name: String, lib: AnimationLibrary) -> AnimationPlayer:
	var ap := AnimationPlayer.new()
	ap.name = node_name
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_model.add_child(ap)
	ap.root_node = NodePath("..")
	if lib != null:
		ap.add_animation_library(&"", lib)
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
	global_position = _prev_pos.lerp(_curr_pos, alpha)
	rotation.y = lerp_angle(_prev_yaw, _curr_yaw, alpha)
	visible = curr.alive
	_state = curr
	_speed = Vector2(curr.velocity.x, curr.velocity.z).length()
	_moving = curr.alive and curr.is_on_floor() and _speed > 0.6
	_crouching = curr.alive and curr.stance != PlayerSimState.Stance.STAND
	_sprinting = curr.alive and curr.sprinting
	_in_air = curr.alive and curr.move_state == PlayerSimState.Move.AIR
	if _snap:
		_snap = false
		_air_time = 0.0
		_land_timer = 0.0
		_trans_timer = 0.0
		_lower_clip = ""
		_upper_clip = ""
		if _ap_lower != null:
			_ap_lower.stop()
			_ap_upper.stop()
		return
	if prev == null:
		return
	# Take-off → landing: play L_LAND once.
	if prev.move_state == PlayerSimState.Move.AIR and curr.move_state != PlayerSimState.Move.AIR:
		_air_time = 0.0
		if curr.alive:
			_land_timer = _clip_len("L_LAND")
	# Crouch ↔ stand transition clip.
	var was_crouch := prev.stance != PlayerSimState.Stance.STAND
	if was_crouch != _crouching:
		_trans_clip = "L_TO_CROUCH" if _crouching else "L_TO_STAND"
		_trans_timer = _clip_len(_trans_clip)


func _process(delta: float) -> void:
	_advance(delta)


## Steps the animation by `delta` seconds (also called directly by checks).
func _advance(delta: float) -> void:
	if not _has_rig or not visible or _state == null:
		return
	_time += delta
	if _land_timer > 0.0:
		_land_timer = maxf(0.0, _land_timer - delta)
	if _trans_timer > 0.0:
		_trans_timer = maxf(0.0, _trans_timer - delta)
	if _in_air:
		_air_time += delta
	else:
		_air_time = 0.0
	var rate := _apply_lower()
	_apply_upper(rate)
	_ap_lower.advance(delta)
	_ap_upper.advance(delta)


func _apply_lower() -> float:
	var clip := "L_IDLE"
	var rate := 1.0
	if _in_air:
		clip = "L_JUMP" if _air_time < JUMP_TIME else "L_FALL"
	elif _land_timer > 0.0:
		clip = "L_LAND"
	elif _trans_timer > 0.0 and _trans_clip != "":
		clip = _trans_clip
	elif _crouching:
		if _moving:
			clip = "L_CROUCH_F"
			rate = clampf(_speed / CROUCH_SPEED, 0.55, 1.6)
		else:
			clip = "L_CROUCH_IDLE"
	elif _moving:
		if _sprinting:
			clip = "L_SPRINT_F"
			rate = clampf(_speed / SPRINT_SPEED, 0.6, 1.4)
		else:
			clip = "L_WALK_F"
			rate = clampf(_speed / WALK_SPEED, 0.55, 1.6)
	_play_loop(_ap_lower, clip, rate)
	_lower_clip = clip
	return rate


func _apply_upper(rate: float) -> void:
	var s := _state
	var clip := "U_RIFLE_IDLE"
	var slot := s.weapon_slot
	var w: WeaponData = s.weapon(slot) if slot >= 0 and slot < s.weapons.size() else null
	var reload_left: int = s.reload[slot] if slot >= 0 and slot < s.reload.size() else 0
	# Reload: the clip position follows the simulation's reload countdown.
	if reload_left > 0 and w != null and RELOAD_CLIPS.has(String(w.id)):
		var rclip: String = RELOAD_CLIPS[String(w.id)]
		var elapsed := float(w.reload_ticks - reload_left) * TICK
		_play_at(_ap_upper, rclip, elapsed)
		_upper_clip = rclip
		return
	# Weapon switch: raise over raise_ticks.
	if s.switch_ticks > 0 and w != null and w.raise_ticks > 0:
		var total := float(w.raise_ticks) * TICK
		var done := float(w.raise_ticks - s.switch_ticks) * TICK
		_play_at(_ap_upper, "U_RIFLE_RAISE", done / total * _clip_len("U_RIFLE_RAISE"))
		_upper_clip = "U_RIFLE_RAISE"
		return
	if _in_air:
		clip = "U_RIFLE_AIR"
	elif _moving:
		if _sprinting and not _crouching:
			clip = "U_RIFLE_SPRINT"
		else:
			clip = "U_RIFLE_MOVE"
	_play_loop(_ap_upper, clip, rate)
	_upper_clip = clip


## Plays a looping / state clip on `ap`; restarts only when the clip changes.
func _play_loop(ap: AnimationPlayer, clip: String, rate: float) -> void:
	if ap.current_animation != clip:
		ap.play(clip, FADE)
	ap.speed_scale = rate


## Holds `ap` at `pos` seconds of `clip` (time driven by the simulation).
func _play_at(ap: AnimationPlayer, clip: String, pos: float) -> void:
	if ap.current_animation != clip:
		ap.play(clip, FADE)
	ap.speed_scale = 0.0
	ap.seek(clampf(pos, 0.0, maxf(0.0, _clip_len(clip) - 0.001)), true)


func _clip_len(clip: String) -> float:
	if _lower_lib != null and _lower_lib.has_animation(clip):
		return _lower_lib.get_animation(clip).length
	if _upper_lib != null and _upper_lib.has_animation(clip):
		return _upper_lib.get_animation(clip).length
	return 0.4
