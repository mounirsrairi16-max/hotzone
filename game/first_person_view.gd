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

var camera: Camera3D
var scope_amount: float = 0.0  ## 0 = hip, 1 = fully scoped (smoothed)

var _weapon_root: Node3D
var _muzzle: Node3D
var _flash: MeshInstance3D
var _flash_light: OmniLight3D
var _models: Dictionary = {}  ## weapon id -> Node3D
var _current_id: StringName = &""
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
		for m: Node3D in _models.values():
			m.visible = false
		var model: Node3D = _models[weapon.id]
		if model.get_parent() == null:
			_weapon_root.add_child(model)
		model.visible = true
		if model.has_meta("muzzle"):
			_muzzle.position = model.get_meta("muzzle")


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
	_weapon_root.position = base + bob + sway + Vector3(0.0, _kick * 0.25, _kick)
	_weapon_root.rotation = Vector3(_kick * 2.2, -_sway.x * 0.02 * (1.0 - scope_amount), _sway.x * 0.03 * (1.0 - scope_amount))
	_weapon_root.visible = _alive and not scope_overlay_visible()


# --- Weapon models: Blender GLBs, with a box placeholder as fallback ---

const METAL := Color(0.13, 0.14, 0.15)
const DARK := Color(0.07, 0.07, 0.08)
const WOOD := Color(0.28, 0.2, 0.13)


## Real Blender-built weapon GLB (assets/models/weapons/<id>.glb). Its
## "Muzzle" node gives the muzzle position; the box placeholder is the fallback.
func _build_model(id: StringName) -> Node3D:
	var root := Node3D.new()
	var path := "res://assets/models/weapons/%s.glb" % String(id)
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path)
		if ps != null:
			var inst: Node3D = ps.instantiate()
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
		&"pistol":
			_box(root, Vector3(0.035, 0.05, 0.21), Vector3(0, 0.03, -0.06), METAL)
			_box(root, Vector3(0.032, 0.11, 0.045), Vector3(0, -0.045, 0.02), DARK)
			length = 0.17
		&"launcher":
			_cyl(root, 0.045, 0.95, Vector3(0, 0.02, -0.18), Color(0.24, 0.27, 0.18))
			_box(root, Vector3(0.05, 0.12, 0.06), Vector3(0, -0.06, 0.05), DARK)
			_cyl(root, 0.07, 0.16, Vector3(0, 0.02, -0.62), Color(0.3, 0.32, 0.22))
			length = 0.82
		&"sniper":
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
		&"smg":
			_box(root, Vector3(0.045, 0.085, 0.36), Vector3(0, 0.02, -0.1), METAL)
			_box(root, Vector3(0.03, 0.15, 0.04), Vector3(0, -0.085, -0.1), DARK)
			_box(root, Vector3(0.03, 0.06, 0.16), Vector3(0, -0.03, 0.1), DARK)
			length = 0.36
		&"marksman":
			_box(root, Vector3(0.045, 0.075, 0.74), Vector3(0, 0.02, -0.18), Color(0.18, 0.17, 0.14))
			_cyl(root, 0.02, 0.28, Vector3(0, 0.09, -0.14), DARK)
			_box(root, Vector3(0.032, 0.13, 0.045), Vector3(0, -0.07, -0.06), DARK)
			_box(root, Vector3(0.04, 0.09, 0.22), Vector3(0, 0.0, 0.22), Color(0.18, 0.17, 0.14))
			length = 0.68
		&"lmg":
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
