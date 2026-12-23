class_name FirstPersonView
extends Node3D
## Local player's camera and weapon viewmodel (first person). The camera's
## rotation comes straight from the input's look angles every render frame;
## its position is interpolated between simulation ticks. The weapon model is
## a placeholder built from boxes until the real (Blender) models are in;
## muzzle flash, kick, bob, sway, sprint pose and the scope zoom are already
## wired so the real models only have to replace `_build_model`.

const BASE_FOV := 80.0
const VIEWMODEL_POS := Vector3(0.20, -0.21, -0.40)
const SPRINT_POS := Vector3(0.17, -0.25, -0.36)
const SCOPED_POS := Vector3(0.0, -0.13, -0.30)

# --- Reload / melee / grenade / arms (first-person viewmodel) -----------------
const RELOAD_LOWER := Vector3(-0.05, -0.10, 0.02)
const RELOAD_ROT := Vector3(0.30, -0.40, 0.55)
## Knife in hand: 24-frame F_MELEE_* clip at 30 fps, 48 ticks at 60 Hz.
const MELEE_TIME := 0.80
## Grenade leaves the hand at ~0.30 s (F_GRENADE_* release point).
const THROW_TIME := 0.30
const ARMS_PATH := "res://assets/models/weapons/fp_arms.glb"
## Left-hand grip on the weapon model: metres along the barrel (weapon-local -Z).
const ARM_ALONG := {&"ak47": 0.235, &"mp5": 0.235, &"m14": 0.235, &"suomi": 0.235,
	&"shotgun": 0.30, &"m700": 0.25, &"lever": 0.24, &"m1911": 0.0}

var camera: Camera3D
var scope_amount: float = 0.0  ## 0 = hip, 1 = fully scoped (smoothed)

var _weapon_root: Node3D
var _muzzle: Node3D
var _flash: MeshInstance3D
var _flash_light: OmniLight3D
var _models: Dictionary = {}  ## weapon id -> Node3D
var _current_id: StringName = &""  ## weapon in hand (state.weapon())
var _display_id: StringName = &""  ## model shown this frame (weapon, melee or frag_grenade)
var _arm_r: Node3D
var _arm_l: Node3D
var _arms_ready: bool = false
var _reload_blend: float = 0.0
var _reload_p: float = 0.0
var _melee_t: float = -1.0
var _throw_t: float = -1.0
var _p_melee: int = 0
var _p_throw: int = 0
var _kick: float = 0.0
var _bob_t: float = 0.0
var _bob_amp: float = 0.0
var _sway := Vector2.ZERO
var _last_yaw: float = 0.0
var _last_pitch: float = 0.0
var _scoped: bool = false
var _zoom: float = 1.0
var _overlay: bool = false
var _sprinting: bool = false
var _alive: bool = true
var _hip_speed: float = 0.0
var _flash_until_ms: int = 0


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = BASE_FOV
	camera.near = 0.05
	camera.far = 700.0
	camera.current = true
	add_child(camera)
	_weapon_root = Node3D.new()
	_weapon_root.position = VIEWMODEL_POS
	camera.add_child(_weapon_root)
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0.0, 0.03, -0.55)
	_weapon_root.add_child(_muzzle)
	# Muzzle flash: a small unshaded billboard quad and a short light pulse.
	_flash = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.26, 0.26)
	_flash.mesh = quad
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.82, 0.45)
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.no_depth_test = true
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash.material_override = fm
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	_muzzle.add_child(_flash)
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.8, 0.5)
	_flash_light.omni_range = 9.0
	_flash_light.light_energy = 0.0
	_muzzle.add_child(_flash_light)


func _process(_delta: float) -> void:
	var on := Time.get_ticks_msec() < _flash_until_ms
	if _flash.visible != on:
		_flash.visible = on
	if not on and _flash_light.light_energy > 0.0:
		_flash_light.light_energy = 0.0


## Called by the match when this player's shot leaves the muzzle.
func on_fire(weapon_id: StringName, strength: float) -> void:
	_kick = minf(_kick + 0.05 * strength, 0.16)
	_flash_until_ms = Time.get_ticks_msec() + 55
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(0.8, 1.25)
	_flash_light.light_energy = 2.2 * strength


func set_weapon(weapon: WeaponData) -> void:
	if weapon == null:
		return
	if weapon.id != _current_id:
		_current_id = weapon.id
		_hip_speed = 0.0
		if not _models.has(weapon.id):
			_models[weapon.id] = _build_model(weapon.id)


## Makes `id` the only model visible under the weapon root (weapon, knife or
## grenade). The models are built lazily and kept for switching back.
func _show_model(id: StringName) -> void:
	if id == _display_id:
		return
	_display_id = id
	if id == &"":
		for m: Node3D in _models.values():
			m.visible = false
		return
	if not _models.has(id):
		_models[id] = _build_model(id)
	for m: Node3D in _models.values():
		m.visible = false
	var model: Node3D = _models[id]
	if model.get_parent() == null:
		_weapon_root.add_child(model)
	model.visible = true
	if model.has_meta("muzzle"):
		_muzzle.position = model.get_meta("muzzle")


## Loads the first-person arms (gloved hands + forearms from the soldier rig);
## ArmR sits on the right grip (weapon origin), ArmL on the left grip.
func _ensure_arms() -> void:
	if _arms_ready:
		return
	_arms_ready = true
	if not ResourceLoader.exists(ARMS_PATH):
		return
	var ps: PackedScene = load(ARMS_PATH)
	if ps == null:
		return
	var inst: Node3D = ps.instantiate()
	_weapon_root.add_child(inst)
	_arm_r = inst.find_child("ArmR", true, false) as Node3D
	_arm_l = inst.find_child("ArmL", true, false) as Node3D
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func arms_loaded() -> bool:
	_ensure_arms()
	return _arm_r != null and _arm_l != null


## Puts the arms on the shown model: right hand at the weapon origin (knife
## handle / grenade body), left hand at the weapon's fore-grip.
func _update_arms(shown: StringName, hidden: bool) -> void:
	if _arm_r == null and _arm_l == null:
		return
	if _arm_r != null:
		_arm_r.visible = not hidden
		if shown == &"melee":
			_arm_r.position = Vector3(0.0, 0.0, 0.05)
		elif shown == &"frag_grenade":
			_arm_r.position = Vector3(0.0, -0.03, 0.03)
		else:
			_arm_r.position = Vector3.ZERO
	if _arm_l != null:
		var left_on := not hidden and shown != &"melee" and shown != &"frag_grenade"
		_arm_l.visible = left_on
		if shown == &"m1911":
			_arm_l.position = Vector3(-0.02, -0.015, 0.03)
		else:
			var along: float = ARM_ALONG.get(shown, 0.235)
			_arm_l.position = Vector3(0.0, 0.04, -along)


## Piecewise smooth keys over t in [0, 1]; pts = [[t, Vector3], ...] sorted.
func _kf(t: float, pts: Array) -> Vector3:
	if t <= float(pts[0][0]):
		return pts[0][1]
	for i in pts.size() - 1:
		var t0: float = pts[i][0]
		var t1: float = pts[i + 1][0]
		if t <= t1:
			var k := clampf((t - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			return (pts[i][1] as Vector3).lerp(pts[i + 1][1], k)
	return pts[pts.size() - 1][1]


## Knife swing: raise from lower right, slash across to the left, back down.
func _melee_pose(t: float) -> Array:
	var pos := _kf(t, [[0.0, Vector3(0.26, -0.34, -0.34)], [0.20, Vector3(0.17, -0.15, -0.32)],
		[0.48, Vector3(0.07, -0.14, -0.44)], [0.62, Vector3(0.00, -0.15, -0.47)],
		[0.84, Vector3(0.12, -0.22, -0.40)], [1.0, Vector3(0.26, -0.34, -0.34)]])
	var rot := _kf(t, [[0.0, Vector3(0.55, -0.70, 0.20)], [0.20, Vector3(0.28, -0.60, 0.15)],
		[0.48, Vector3(0.12, 0.55, -0.35)], [0.62, Vector3(0.08, 0.85, -0.45)],
		[0.84, Vector3(0.30, 0.55, -0.25)], [1.0, Vector3(0.55, -0.70, 0.20)]])
	return [pos, rot]


## Grenade throw: pull the arm back, then flick the grenade forward and up.
func _throw_pose(t: float) -> Array:
	var pos := _kf(t, [[0.0, Vector3(0.24, -0.32, -0.32)], [0.42, Vector3(0.21, -0.20, -0.26)],
		[0.74, Vector3(0.14, -0.13, -0.46)], [1.0, Vector3(0.08, -0.05, -0.70)]])
	var rot := _kf(t, [[0.0, Vector3(0.20, -0.30, 0.30)], [0.42, Vector3(-0.25, -0.20, 0.20)],
		[0.74, Vector3(0.35, -0.20, -0.15)], [1.0, Vector3(0.75, -0.20, -0.30)]])
	return [pos, rot]


## Scope (ADS): smooth zoom; full-screen overlay weapons (sniper) hide the gun.
func set_scoped(weapon: WeaponData, scoped: bool) -> void:
	_scoped = scoped
	if scoped and weapon != null:
		_zoom = weapon.scope_zoom if weapon.scope_zoom > 1.0 else 1.2
		_overlay = weapon.scope_overlay
	elif not scoped:
		_overlay = false


func scope_overlay_visible() -> bool:
	return _scoped and _overlay and scope_amount > 0.65


func muzzle_position() -> Vector3:
	return _muzzle.global_position


func update_view(feet: Vector3, eye_height: float, yaw: float, pitch: float,
		state: PlayerSimState, weapon: WeaponData, delta: float) -> void:
	camera.global_position = feet + Vector3(0.0, eye_height, 0.0)
	camera.rotation = Vector3(pitch, yaw, 0.0)
	_alive = state.alive
	_sprinting = state.sprinting
	if weapon != null:
		set_weapon(weapon)
	_ensure_arms()
	# Melee / grenade viewmodel timers: start when the cooldown jumps from 0.
	var melee_cd := state.melee_cooldown
	var throw_cd := state.throw_cooldown
	if melee_cd > 0 and _p_melee == 0:
		_melee_t = 0.0
	if throw_cd > 0 and _p_throw == 0:
		_throw_t = 0.0
	_p_melee = melee_cd
	_p_throw = throw_cd
	if _melee_t >= 0.0:
		_melee_t += delta
		if _melee_t >= MELEE_TIME:
			_melee_t = -1.0
	if _throw_t >= 0.0:
		_throw_t += delta
		if _throw_t >= THROW_TIME:
			_throw_t = -1.0
	# Reload progress from the simulation (0 at the start, 1 when done).
	var slot := state.weapon_slot
	if slot >= 0 and slot < state.reload.size() and weapon != null and weapon.reload_ticks > 0 and state.reload[slot] > 0:
		_reload_p = clampf(1.0 - float(state.reload[slot]) / float(weapon.reload_ticks), 0.0, 1.0)
		_reload_blend = move_toward(_reload_blend, 1.0, delta * 9.0)
	else:
		_reload_blend = move_toward(_reload_blend, 0.0, delta * 9.0)
	var shown: StringName = _current_id
	if _melee_t >= 0.0:
		shown = &"melee"
	elif _throw_t >= 0.0:
		shown = &"frag_grenade"
	_show_model(shown)
	scope_amount = move_toward(scope_amount, 1.0 if _scoped else 0.0, delta * 7.5)
	camera.fov = BASE_FOV / lerpf(1.0, _zoom, scope_amount)
	# Look sway from the turning speed (not while scoped: the scope holds still).
	var d := maxf(delta, 0.0001)
	var turn := Vector2(wrapf(yaw - _last_yaw, -PI, PI) / d, (pitch - _last_pitch) / d)
	_last_yaw = yaw
	_last_pitch = pitch
	if _scoped:
		turn = Vector2.ZERO
	_sway = _sway.lerp(Vector2(clampf(turn.x, -6.0, 6.0), clampf(turn.y, -6.0, 6.0)), clampf(delta * 9.0, 0.0, 1.0))
	# Walk bob.
	var hs := Vector2(state.velocity.x, state.velocity.z).length()
	_bob_t += delta * hs * 1.7
	_bob_amp = lerpf(_bob_amp, clampf(hs / 4.2, 0.0, 1.3) if state.is_on_floor() else 0.15, clampf(delta * 8.0, 0.0, 1.0))
	_kick = lerpf(_kick, 0.0, clampf(delta * 11.0, 0.0, 1.0))
	_hip_speed = lerpf(_hip_speed, 1.0 if _sprinting and not _scoped else 0.0, clampf(delta * 9.0, 0.0, 1.0))
	var base := VIEWMODEL_POS.lerp(SPRINT_POS, _hip_speed).lerp(SCOPED_POS, scope_amount)
	var bob := Vector3(sin(_bob_t * 0.5) * 0.012, -absf(sin(_bob_t)) * 0.014, 0.0) * (_bob_amp * (1.0 - scope_amount))
	var sway := Vector3(-_sway.x * 0.004, _sway.y * 0.003, 0.0) * (1.0 - scope_amount * 0.7)
	var pos := base + bob + sway + Vector3(0.0, _kick * 0.25, _kick)
	var rot := Vector3(_kick * 2.2, -_sway.x * 0.02 * (1.0 - scope_amount), _sway.x * 0.03 * (1.0 - scope_amount))
	# Reload: drop and cant the weapon toward the player, with the two magazine
	# beats (mag out, new mag in) from the progress curve.
	if _reload_blend > 0.001:
		var dip := sin(_reload_p * TAU * 2.0)
		pos += (RELOAD_LOWER + Vector3(0.0, -0.010 * dip, 0.0)) * _reload_blend
		rot += (RELOAD_ROT + Vector3(0.06 * dip, 0.0, 0.0)) * _reload_blend
	# Knife swing and grenade throw replace the carry pose while they run.
	if _melee_t >= 0.0:
		var mk := _melee_pose(_melee_t / MELEE_TIME)
		pos = mk[0]
		rot = mk[1]
	elif _throw_t >= 0.0:
		var gk := _throw_pose(_throw_t / THROW_TIME)
		pos = gk[0]
		rot = gk[1]
	_weapon_root.position = pos
	_weapon_root.rotation = rot
	var hidden := not _alive or scope_overlay_visible()
	_weapon_root.visible = not hidden
	_update_arms(shown, hidden)


# --- Weapon models: Blender GLBs, with a box placeholder as fallback ---

const METAL := Color(0.13, 0.14, 0.15)
const DARK := Color(0.07, 0.07, 0.08)
const WOOD := Color(0.28, 0.2, 0.13)


## Real weapon GLB (assets/models/weapons/<id>.glb; the knife file is
## knife.glb for the "melee" id). Its "Muzzle" node gives the muzzle
## position; the box placeholder is the fallback.
func _build_model(id: StringName) -> Node3D:
	var root := Node3D.new()
	var file := "knife" if id == &"melee" else String(id)
	var path := "res://assets/models/weapons/%s.glb" % file
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path)
		if ps != null:
			var inst: Node3D = ps.instantiate()
			# The knife model's origin is at the guard; the fist is on the handle.
			if id == &"melee":
				inst.position = Vector3(0.0, 0.0, 0.05)
			root.add_child(inst)
			var mz := inst.find_child("Muzzle", true, false) as Node3D
			if mz != null:
				root.set_meta("muzzle", mz.position)
			for n in inst.find_children("*", "MeshInstance3D", true, false):
				(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			return root
	return _build_placeholder(id)


func _build_placeholder(id: StringName) -> Node3D:
	var root := Node3D.new()
	var length := 0.55
	match id:
		&"m1911":
			_box(root, Vector3(0.035, 0.05, 0.21), Vector3(0, 0.03, -0.06), METAL)
			_box(root, Vector3(0.032, 0.11, 0.045), Vector3(0, -0.045, 0.02), DARK)
			length = 0.17
		&"m700":
			_box(root, Vector3(0.045, 0.07, 0.95), Vector3(0, 0.02, -0.22), Color(0.16, 0.19, 0.15))
			_box(root, Vector3(0.04, 0.1, 0.26), Vector3(0, -0.01, 0.22), Color(0.16, 0.19, 0.15))
			_cyl(root, 0.022, 0.34, Vector3(0, 0.095, -0.16), DARK)
			_box(root, Vector3(0.03, 0.07, 0.06), Vector3(0, -0.06, -0.05), DARK)
			length = 0.86
		&"shotgun":
			_box(root, Vector3(0.05, 0.06, 0.66), Vector3(0, 0.02, -0.16), Color(0.12, 0.11, 0.1))
			_box(root, Vector3(0.045, 0.045, 0.24), Vector3(0, -0.012, -0.34), WOOD)
			_box(root, Vector3(0.045, 0.09, 0.24), Vector3(0, -0.025, 0.22), WOOD)
			length = 0.60
		&"mp5":
			_box(root, Vector3(0.045, 0.085, 0.36), Vector3(0, 0.02, -0.1), METAL)
			_box(root, Vector3(0.03, 0.15, 0.04), Vector3(0, -0.085, -0.1), DARK)
			_box(root, Vector3(0.03, 0.06, 0.16), Vector3(0, -0.03, 0.1), DARK)
			length = 0.36
		&"m14":
			_box(root, Vector3(0.045, 0.075, 0.74), Vector3(0, 0.02, -0.18), Color(0.18, 0.17, 0.14))
			_cyl(root, 0.02, 0.28, Vector3(0, 0.09, -0.14), DARK)
			_box(root, Vector3(0.032, 0.13, 0.045), Vector3(0, -0.07, -0.06), DARK)
			_box(root, Vector3(0.04, 0.09, 0.22), Vector3(0, 0.0, 0.22), Color(0.18, 0.17, 0.14))
			length = 0.68
		&"suomi":
			_box(root, Vector3(0.06, 0.09, 0.62), Vector3(0, 0.02, -0.14), Color(0.14, 0.14, 0.13))
			_cyl(root, 0.02, 0.36, Vector3(0, 0.03, -0.6), DARK)
			_box(root, Vector3(0.07, 0.13, 0.12), Vector3(0, -0.1, -0.08), Color(0.2, 0.22, 0.16))
			_box(root, Vector3(0.04, 0.08, 0.2), Vector3(0, 0.0, 0.22), DARK)
			length = 0.74
		&"knife":
			_box(root, Vector3(0.016, 0.036, 0.2), Vector3(0, 0.03, -0.1), Color(0.62, 0.64, 0.66))
			_box(root, Vector3(0.026, 0.04, 0.1), Vector3(0, 0.01, 0.04), DARK)
			length = 0.2
		_:
			_box(root, Vector3(0.045, 0.085, 0.52), Vector3(0, 0.02, -0.12), METAL)
			_box(root, Vector3(0.032, 0.15, 0.05), Vector3(0, -0.085, -0.1), DARK)
			_box(root, Vector3(0.04, 0.09, 0.22), Vector3(0, 0.0, 0.2), Color(0.17, 0.17, 0.16))
			_cyl(root, 0.017, 0.2, Vector3(0, 0.025, -0.45), DARK)
			length = 0.52
	root.set_meta("muzzle", Vector3(0.0, 0.04, -length))
	return root


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.55
	m.roughness = 0.45
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = _mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _cyl(parent: Node3D, radius: float, length: float, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 12
	mi.mesh = cm
	mi.position = pos
	mi.rotation.x = PI * 0.5
	mi.material_override = _mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
