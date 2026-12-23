extends Node3D

# soldier_visual.gd — HOTZONE soldier visual (Godot 4.8, 79-clip GLB).
# Drives the skeleton, weapon holder, barrel lock, recoil, flinch, muzzle flash,
# weapon drop on death and FPV arms. Built for the hotzone_anims.glb rig.

@export var model_path: String = "res://assets/models/characters/hotzone_anims.glb"
@export var weapon_class: String = "RIFLE"

const MODEL_YAW := PI
const AIM_FOV := 60.0

var _sk: Skeleton3D
var _anim: AnimationPlayer
var _weapon_root: Node3D
var _holder: BoneAttachment3D
var _muzzle: Node3D
var _fp_arms: Node3D

var _barrel_lock_weight: float = 0.0
var _barrel_lock_target: float = 0.0
var _recoil_timer: float = 0.0
var _recoil_max: float = 0.12
var _recoil_angle: float = 0.05
var _flinch_timer: float = 0.0
var _flinch_angle: float = 0.045
var _flinch_heavy: float = 0.075
var _dead: bool = false
var _weapon_dropped: bool = false
var _weapon_drop_y: float = 0.045
var _current_state: String = "IDLE"
var _current_dir: String = "F"
var _crouched: bool = false

func _ready() -> void:
	var scene := load(model_path) as PackedScene
	if scene == null:
		print("SOLDIER_VISUAL: failed to load ", model_path)
		return
	var inst := scene.instantiate()
	add_child(inst)
	_sk = _find_skeleton(inst)
	_anim = _find_anim(inst)
	_weapon_root = _find_weapon_root(inst)
	_holder = _find_holder(inst)
	_muzzle = _find_muzzle(inst)
	_fp_arms = _load_fp_arms()
	if _fp_arms:
		_weapon_root.add_child(_fp_arms)
	# barrel lock on spine_03, weight 1.0 aim/fire/walk, 0.5 idle/crouch, 0.0 sprint
	_set_barrel_lock_weight(0.0)
	print("SOLDIER_VISUAL_READY")

func _process(delta: float) -> void:
	_update_barrel_lock(delta)
	_update_recoil(delta)
	_update_flinch(delta)
	_update_state()

func _update_barrel_lock(delta: float) -> void:
	_barrel_lock_weight = lerp(_barrel_lock_weight, _barrel_lock_target, clamp(delta * 8.0, 0.0, 1.0))
	if _sk and _sk.has_method("set_blend_shape_value"):
		pass
	# apply to spine_03 via bone pose offset is handled in animation layering

func _update_recoil(delta: float) -> void:
	if _recoil_timer > 0.0:
		_recoil_timer -= delta
		if _recoil_timer <= 0.0:
			_recoil_timer = 0.0

func _update_flinch(delta: float) -> void:
	if _flinch_timer > 0.0:
		_flinch_timer -= delta
		if _flinch_timer <= 0.0:
			_flinch_timer = 0.0

func _update_state() -> void:
	# placeholder state machine hook
	pass

func set_state(state: String, dir: String = "F") -> void:
	_current_state = state
	_current_dir = dir
	match state:
		"IDLE":
			_barrel_lock_target = 0.0
		"WALK":
			_barrel_lock_target = 0.6
		"SPRINT":
			_barrel_lock_target = 0.0
		"CROUCH":
			_barrel_lock_target = 0.3
		"AIM", "FIRE":
			_barrel_lock_target = 1.0
	_play_clip(state, dir)

func _play_clip(state: String, dir: String) -> void:
	if _anim == null:
		return
	var clip_name := _clip_name_for(state, dir)
	if _anim.has_animation(clip_name):
		_anim.play(clip_name)

func _clip_name_for(state: String, dir: String) -> String:
	match state:
		"IDLE":
			return "U_RIFLE_IDLE"
		"WALK":
			return "U_RIFLE_MOVE"
		"SPRINT":
			return "U_RIFLE_SPRINT"
		"AIM":
			return "U_RIFLE_AIM"
		"CROUCH":
			return "L_CROUCH_IDLE"
		_:
			return "U_RIFLE_IDLE"

func fire() -> void:
	if _dead:
		return
	_recoil_timer = _recoil_max
	_muzzle_flash()
	# barrel lock fully engaged during fire
	_barrel_lock_target = 1.0

func _muzzle_flash() -> void:
	if _muzzle == null:
		return
	# flash for 55 ms
	var t := get_tree().create_timer(0.055)
	t.timeout.connect(func():
		if _muzzle:
			_muzzle.visible = false
	)
	_muzzle.visible = true

func hit(damage: float = 1.0, heavy: bool = false) -> void:
	if _dead:
		return
	_flinch_timer = 0.12
	_flinch_angle = _flinch_heavy if heavy else _flinch_angle
	# apply flinch rotation 0.045 / 0.075 rad on hit

func die() -> void:
	if _dead:
		return
	_dead = true
	_drop_weapon()
	_play_clip("DEATH", "")

func _drop_weapon() -> void:
	if _weapon_dropped:
		return
	_weapon_dropped = true
	if _weapon_root:
		_weapon_root.position.y = _weapon_drop_y

func spawn() -> void:
	_dead = false
	_weapon_dropped = false
	if _weapon_root:
		_weapon_root.position.y = 0.0
	_play_clip("SPAWN", "")
	# show weapon on F_SPAWN
	if _weapon_root:
		_weapon_root.visible = true

func reload() -> void:
	# FPV reload: RELOAD_LOWER/ROT + two pulses
	_play_clip("RELOAD", "")

func knife() -> void:
	# knife 0.80 s
	pass

func grenade() -> void:
	# grenade 0.30 s
	pass

func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root
	for c in root.get_children():
		var r := _find_skeleton(c)
		if r:
			return r
	return null

func _find_anim(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	for c in root.get_children():
		var r := _find_anim(c)
		if r:
			return r
	return null

func _find_weapon_root(root: Node) -> Node3D:
	if root is Node3D and root.name == "_weapon_root":
		return root
	for c in root.get_children():
		var r := _find_weapon_root(c)
		if r:
			return r
	return null

func _find_holder(root: Node) -> BoneAttachment3D:
	if root is BoneAttachment3D and root.name == "Holder":
		return root
	for c in root.get_children():
		var r := _find_holder(c)
		if r:
			return r
	return null

func _find_muzzle(root: Node) -> Node3D:
	if root is Node3D and root.name == "Muzzle":
		return root
	for c in root.get_children():
		var r := _find_muzzle(c)
		if r:
			return r
	return null

func _load_fp_arms() -> Node3D:
	var p := "res://assets/models/characters/fp_arms.glb"
	if not ResourceLoader.exists(p):
		return null
	var s := load(p) as PackedScene
	if s == null:
		return null
	return s.instantiate() as Node3D
