extends SceneTree
## Headless check for the first-person viewmodel (game/first_person_view.gd):
## reload motion, knife swing, grenade throw, first-person arms and the weapon
## models (audit ANIM-004, ANIM-005, ANIM-011).
## Run: tools/bin/godot --headless --path . -s res://tests/fpv_view_check.gd

const DT := 1.0 / 60.0

var _fails: int = 0
var _view: FirstPersonView
var _ak: WeaponData
var _pistol: WeaponData


func _initialize() -> void:
	_run()


func _run() -> void:
	_view = FirstPersonView.new()
	root.add_child(_view)
	await process_frame
	_ak = Weapons.by_id(&"ak47")
	_pistol = Weapons.by_id(&"m1911")
	var st := _state()
	# --- idle + arms ---------------------------------------------------------
	_drive(st, _ak, 30)
	var idle_pos: Vector3 = _view._weapon_root.position
	var idle_rot: Vector3 = _view._weapon_root.rotation
	_check("weapon id shown in the viewmodel", _view._display_id == &"ak47" and _view._models.has(&"ak47"))
	var ak_model: Node3D = _view._models.get(&"ak47")
	_check("weapon model is visible under the weapon root", ak_model != null and ak_model.visible and ak_model.is_visible_in_tree())
	_check("first-person arms load (ArmR + ArmL from fp_arms.glb)", _view.arms_loaded() and _view._arm_r.is_visible_in_tree() and _view._arm_l.is_visible_in_tree())
	_check("left hand sits on the AK fore-end (0.235 m along the barrel)", _view._arm_l.position.distance_to(Vector3(0.0, 0.04, -0.235)) < 0.001)
	_check("right hand sits on the weapon grip", _view._arm_r.position.length() < 0.001)
	var muzzle: Vector3 = _view.muzzle_position()
	_check("muzzle sits ahead of the camera at the barrel tip", muzzle.distance_to(_view.camera.global_position) > 0.6)
	print("   idle: pos=%s rot=%s muzzle=%s arm_l=%s" % [str(idle_pos), str(idle_rot), str(muzzle.snapped(Vector3(0.001, 0.001, 0.001))), str(_view._arm_l.position)])

	# --- reload (ANIM-004) ---------------------------------------------------
	st.reload[0] = 138 - 40  # 40 of 138 ticks done
	_drive(st, _ak, 20)
	st.reload[0] = 30
	_drive(st, _ak, 1)
	var rl_pos: Vector3 = _view._weapon_root.position
	var rl_rot: Vector3 = _view._weapon_root.rotation
	var dpos := rl_pos.distance_to(idle_pos)
	var drot := rad_to_deg(Vector3(rl_rot - idle_rot).length())
	print("   reload: pos=%s rot=%s dpos=%.3f m drot=%.1f deg" % [str(rl_pos), str(rl_rot), dpos, drot])
	_check("reload moves the weapon (>= 3 cm and >= 10 deg, audit ANIM-004)", dpos >= 0.03 and drot >= 10.0)
	st.reload[0] = 0
	_drive(st, _ak, 40)
	print("   reload done: pos=%s rot=%s" % [str(_view._weapon_root.position), str(_view._weapon_root.rotation)])
	_check("weapon returns to the carry pose when the reload ends", _view._weapon_root.position.distance_to(idle_pos) < 0.01 and Vector3(_view._weapon_root.rotation - idle_rot).length() < 0.05)
	_check("the rifle model stays shown after the reload", _view._display_id == &"ak47" and _view._arm_r.visible and _view._arm_l.visible)

	# --- melee (ANIM-005) ----------------------------------------------------
	st.melee_cooldown = 47
	_drive(st, _ak, 1)
	var knife_ok := _view._display_id == &"melee" and _view._models.has(&"melee") and (_view._models[&"melee"] as Node3D).is_visible_in_tree() and ak_model.visible == false
	var swing_pos: Vector3 = _view._weapon_root.position
	_check("knife replaces the rifle during the melee clip, right hand only", knife_ok and _view._arm_r.visible and not _view._arm_l.visible)
	st.melee_cooldown = 30
	_drive(st, _ak, 20)
	var swung_pos: Vector3 = _view._weapon_root.position
	var swing_move := swing_pos.distance_to(idle_pos)
	print("   melee: swing_pos=%s moved=%.3f m display=%s" % [str(swung_pos.snapped(Vector3(0.001, 0.001, 0.001))), swing_move, str(_view._display_id)])
	_check("knife swings across the view (weapon root leaves the rifle pose)", swing_move > 0.10 and _view._display_id == &"melee")
	st.melee_cooldown = 0
	_drive(st, _ak, 60)
	_check("rifle and both hands come back when the swing ends", _view._display_id == &"ak47" and ak_model.visible and _view._arm_l.visible)
	_check("carry pose restored after the swing", _view._weapon_root.position.distance_to(idle_pos) < 0.01)

	# --- grenade (ANIM-005) --------------------------------------------------
	st.throw_cooldown = 25
	_drive(st, _ak, 1)
	var nade_ok := _view._display_id == &"frag_grenade" and _view._models.has(&"frag_grenade") and (_view._models[&"frag_grenade"] as Node3D).is_visible_in_tree()
	var nade_pos0: Vector3 = _view._weapon_root.position
	_check("grenade replaces the rifle while the arm winds up", nade_ok and _view._arm_r.visible and not _view._arm_l.visible)
	st.throw_cooldown = 20
	_drive(st, _ak, 12)
	var nade_pos1: Vector3 = _view._weapon_root.position
	print("   grenade: start=%s at_release=%s display=%s" % [str(nade_pos0.snapped(Vector3(0.001, 0.001, 0.001))), str(nade_pos1.snapped(Vector3(0.001, 0.001, 0.001))), str(_view._display_id)])
	_check("grenade is thrown forward (weapon root travels > 0.15 m)", nade_pos1.distance_to(nade_pos0) > 0.15)
	st.throw_cooldown = 1
	_drive(st, _ak, 12)
	_check("grenade leaves the hand after ~0.30 s and the rifle comes back", _view._display_id == &"ak47" and ak_model.visible)

	# --- pistol + knife swap (models + arms) ---------------------------------
	_drive(st, _pistol, 5)
	_check("pistol model shown after switching weapons", _view._display_id == &"m1911" and (_view._models[&"m1911"] as Node3D).visible and ak_model.visible == false)
	_check("left hand moves to the pistol grip (along = 0)", _view._arm_l.position.distance_to(Vector3(-0.02, -0.015, 0.03)) < 0.001)
	var pistol_muzzle: Vector3 = _view.muzzle_position()
	_check("pistol muzzle position comes from its own Muzzle node", pistol_muzzle.distance_to(muzzle) > 0.3)

	print("FPV_VIEW_CHECK %s" % ("PASS" if _fails == 0 else "FAIL"))
	_view.queue_free()
	quit(0 if _fails == 0 else 1)


func _state() -> PlayerSimState:
	var s := PlayerSimState.new()
	s.move_state = PlayerSimState.Move.GROUND
	s.position = Vector3.ZERO
	s.init_weapons([_ak, _pistol])
	return s


func _drive(st: PlayerSimState, w: WeaponData, n: int) -> void:
	for i in n:
		_view.update_view(st.position, 1.62, 0.0, 0.0, st, w, DT)


func _check(text: String, ok: bool) -> void:
	print("  %s %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		_fails += 1
