extends SceneTree
## Headless check for the in-game fighter (game/soldier_visual.gd): the
## realistic HOTZONE soldier GLB loads, faces the way the simulation expects,
## and the procedural Idle / Run / Crouch poses keep the feet on the ground
## with smooth motion. Also writes docs/character/work/pose_dump.json so the
## same poses can be rendered in Blender (docs/character/work/render_poses.py).
## Run: tools/bin/godot --headless --path projects/hotzone -s res://tests/soldier_visual_check.gd

const DT := 1.0 / 60.0
const DUMP_PATH := "res://docs/character/work/pose_dump.json"

var _fails: int = 0
var _v: SoldierVisual
var _sk: Skeleton3D
var _mi: MeshInstance3D
var _dumps: Array = []
var _dumped := {}
var _probes: Array = []


func _initialize() -> void:
	_run()


func _run() -> void:
	_v = SoldierVisual.new()
	root.add_child(_v)
	_v.setup("Tester", Color(0.2, 0.4, 0.9))
	_v.set_process(false)
	await process_frame
	_sk = _v._sk
	var meshes := _v.find_children("*", "MeshInstance3D", true, false)
	_mi = meshes[0] as MeshInstance3D if not meshes.is_empty() else null
	var tris := 0
	if _mi != null:
		for s in _mi.mesh.get_surface_count():
			var idx = _mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			tris += idx.size() / 3 if idx != null else 0
	_check("rig bound (55 bones)", _v._has_rig and _sk != null and _sk.get_bone_count() == 55)
	_build_probes()
	print("   probes=%d rest min_y=%.4f" % [_probes.size(), _mesh_min_y()])
	_check("mesh loads (>= 40k tris)", _mi != null and tris >= 40000)
	print("   bones=%d surfaces=%d tris=%d" % [_sk.get_bone_count() if _sk != null else 0,
			_mi.mesh.get_surface_count() if _mi != null else 0, tris])

	# The simulation's forward is -Z (yaw 0). The model must face it.
	var toes := _bone("ball_l") - _bone("foot_l")
	_check("model faces -Z (toes forward)", toes.z < -0.05 and absf(toes.x) < 0.05)
	_check("model faces -Z (left foot on -X side)", _bone("foot_l").x < 0.0 and _bone("foot_r").x > 0.0)

	# --- Idle ---------------------------------------------------------------
	var st := _state()
	_v.update_from(null, st, 0.0)
	_step(180)
	var idle_min := _mesh_min_y()
	var idle_hand := _bone("hand_l")
	print("   idle: min_y=%.3f hand_l=%s head_y=%.3f foot_l=%s foot_r=%s" % [idle_min, str(idle_hand.snapped(Vector3(0.001, 0.001, 0.001))), _bone("head").y, str(_bone("foot_l").snapped(Vector3(0.001, 0.001, 0.001))), str(_bone("foot_r").snapped(Vector3(0.001, 0.001, 0.001)))])
	_check("idle: feet on the ground", absf(idle_min) < 0.03)
	_check("idle: hands hold the weapon in front", absf(idle_hand.x) < 0.42 and idle_hand.y > 0.70 and idle_hand.y < 1.15 and idle_hand.z < -0.15)
	_dump("idle")

	# --- Run ------------------------------------------------------------------
	var head_stand := _bone("head").y
	st.velocity = Vector3(0.0, 0.0, -4.6)
	st.move_state = PlayerSimState.Move.GROUND
	_v.update_from(st, st, 0.0)
	var lowest_min := 9.0
	var highest_min := -9.0
	var worst_floor := 9.0
	var lowest_feet: Array[float] = []
	var step_smooth := 0.0
	var prev_hand := _bone("hand_l")
	var prev_foot := _bone("foot_l")
	var seen_left_lead := false
	var seen_right_lead := false
	for i in 240:
		_step(1)
		var hand := _bone("hand_l")
		step_smooth = maxf(step_smooth, hand.distance_to(prev_hand))
		prev_hand = hand
		var fl := _bone("foot_l")
		if i % 3 == 0:
			var my := _mesh_min_y()
			lowest_min = minf(lowest_min, my)
			highest_min = maxf(highest_min, my)
			worst_floor = minf(worst_floor, my)
			lowest_feet.append(minf(fl.y, _bone("foot_r").y))
			if fl.z < _bone("foot_r").z - 0.08:
				seen_left_lead = true
			if _bone("foot_r").z < fl.z - 0.08:
				seen_right_lead = true
		if _v._move_blend >= 1.0:
			for target in [0.0, PI * 0.5, PI, PI * 1.5]:
				var label := "run_%d" % int(round(target / (PI * 0.5)))
				if not _dumped.has(label) and absf(wrapf(_v._phase - target, -PI, PI)) < 0.12:
					_dump(label)
	var avg_low := 0.0
	for f in lowest_feet:
		avg_low += f
	avg_low /= maxf(1.0, float(lowest_feet.size()))
	print("   run: mesh min_y in [%.3f, %.3f]  avg lowest foot bone y=%.3f  max hand step=%.3f  cadence=%.2f Hz" % [lowest_min, highest_min, avg_low, step_smooth, _v._speed])
	_check("run: stride alternates both legs", seen_left_lead and seen_right_lead)
	_check("run: feet do not sink in the ground", worst_floor > -0.06)
	_check("run: feet stay near the ground", avg_low < 0.16 and highest_min < 0.20)
	_check("run: limbs move smoothly (no pops)", step_smooth < 0.06 and _v._phase >= 0.0)

	# --- Crouch ---------------------------------------------------------------
	st.velocity = Vector3.ZERO
	st.move_state = PlayerSimState.Move.GROUND
	st.stance = PlayerSimState.Stance.CROUCH
	_v.update_from(st, st, 0.0)
	_step(120)
	var crouch_min := _mesh_min_y()
	var crouch_head := _bone("head").y
	print("   crouch: min_y=%.3f head_y=%.3f (stand %.3f)" % [crouch_min, crouch_head, head_stand])
	_check("crouch: body lowers to the hitbox head height (1.05 m)", head_stand - crouch_head > 0.45 and head_stand - crouch_head < 0.70)
	_check("crouch: feet on the ground", absf(crouch_min) < 0.04)
	_dump("crouch")
	# Crouch-walk: crouch blend and run blend together.
	st.velocity = Vector3(-2.2, 0.0, 0.0)
	_v.update_from(st, st, 0.0)
	var cw_floor := 9.0
	for i in 90:
		_step(1)
		if i % 3 == 0:
			cw_floor = minf(cw_floor, _mesh_min_y())
	print("   crouch-walk: mesh min_y=%.3f" % cw_floor)
	_check("crouch-walk: feet do not sink in the ground", cw_floor > -0.06)

	# --- Third-person weapon: the muzzle used to start tracers -----------------
	st = _state()
	st.init_weapons([Weapons.by_id(&"ak47")])
	_v.update_from(null, st, 0.0)
	_step(30)
	_sk.force_update_all_bone_transforms()
	_v._update_weapon()
	var mz := _v.muzzle_position()
	var hand := _bone("hand_r")
	var holder: Node3D = _v._weapons.get("ak47") if _v._weapons.has("ak47") else null
	var mz_node: Node3D = null
	if holder != null:
		mz_node = holder.find_child("Muzzle", true, false) as Node3D
	print("   weapon: shown=%s muzzle=%s hand_r=%s" % [_v._weapon_show, str(mz), str(hand)])
	_check("third-person AK-47 is shown in the hand", holder != null and holder.is_visible_in_tree() and _v._weapon_show == "ak47")
	_check("muzzle_position() returns the barrel tip of the shown weapon (not the eye)", mz_node != null and mz.distance_to(mz_node.global_position) < 0.002 and mz.distance_to(hand) > 0.25)

	# --- Visibility / position ------------------------------------------------
	st.stance = PlayerSimState.Stance.STAND
	st.velocity = Vector3.ZERO
	_v.update_from(st, st, 0.0)
	_step(30)
	st.alive = false
	_v.update_from(st, st, 0.0)
	_step(60)
	var death_head := _bone("head").y
	print("   death: head_y=%.3f visible=%s" % [death_head, str(_v.visible)])
	_check("dead fighter plays the collapse (stays visible, body on the floor)", _v.visible and death_head < 0.75)
	st.alive = true
	_v.update_from(st, st, 0.0)
	_step(15)
	_check("respawned fighter is visible and rising", _v.visible and _bone("head").y > 0.5)

	# Save the captured poses for the Blender render.
	var dump_abs := ProjectSettings.globalize_path(DUMP_PATH)
	DirAccess.make_dir_recursive_absolute(dump_abs.get_base_dir())
	var f := FileAccess.open(dump_abs, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"poses": _dumps}))
		f.close()
		print("   poses written: %d -> %s" % [_dumps.size(), DUMP_PATH])
	else:
		_check("pose dump written", false)

	print("SOLDIER_VISUAL_CHECK %s" % ("PASS" if _fails == 0 else "FAIL"))
	_v.queue_free()
	quit(0 if _fails == 0 else 1)


func _state() -> PlayerSimState:
	var s := PlayerSimState.new()
	s.move_state = PlayerSimState.Move.GROUND
	s.position = Vector3.ZERO
	return s


func _step(n: int = 1) -> void:
	for i in n:
		_v._advance(DT)


func _bone(bn: String) -> Vector3:
	_sk.force_update_all_bone_transforms()
	var i := _sk.find_bone(bn)
	return _sk.global_transform * _sk.get_bone_global_pose(i).origin


## Lowest point of the deformed mesh (own linear-blend skinning: the engine's
## bake helper needs a live render-server skeleton, which headless lacks).
func _mesh_min_y() -> float:
	_sk.force_update_all_bone_transforms()
	var n := _sk.get_bone_count()
	var poses: Array[Transform3D] = []
	poses.resize(n)
	for i in n:
		poses[i] = _sk.get_bone_global_pose(i)
	var xf := _mi.global_transform
	var lo := 9.0
	for pr in _probes:
		var v: Vector3 = pr[0]
		var acc := Vector3.ZERO
		for k in pr[1]:
			acc += ((poses[k[0]] * (k[1] as Transform3D)) * v) * k[2]
		lo = minf(lo, (xf * acc).y)
	return lo


## Reads every mesh vertex with its skin influences (bone index in the
## skeleton, inverse bind transform and weight).
func _build_probes() -> void:
	_probes.clear()
	var skin := _mi.skin
	for s in _mi.mesh.get_surface_count():
		var arr := _mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / verts.size()
		for vi in verts.size():
			var infl := []
			for k in per:
				var w := weights[vi * per + k]
				if w < 0.0001:
					continue
				var bind := bones[vi * per + k]
				var bone := skin.get_bind_bone(bind)
				if bone < 0:
					bone = bind
				infl.append([bone, skin.get_bind_pose(bind), w])
			_probes.append([verts[vi], infl])


## Stores the armature-space deform matrix of every bone (pose * rest^-1):
## deformed vertex = matrix * rest vertex, the same formula the game uses.
func _dump(label: String) -> void:
	_dumped[label] = true
	_sk.force_update_all_bone_transforms()
	var mats := {}
	for i in _sk.get_bone_count():
		var m: Transform3D = _sk.get_bone_global_pose(i) * _sk.get_bone_global_rest(i).affine_inverse()
		var b := m.basis
		var o := m.origin
		mats[_sk.get_bone_name(i)] = [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, o.x, o.y, o.z]
	_dumps.append({"label": label, "phase": _v._phase, "move": _v._move_blend, "crouch": _v._crouch_blend,
			"mats": mats})


func _check(text: String, ok: bool) -> void:
	print("  %s %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		_fails += 1
