extends SceneTree
## Headless check for the in-game fighter (game/soldier_visual.gd): the
## realistic HOTZONE soldier GLB loads, faces the way the simulation expects,
## and the two-layer animation state machine (hotzone_anims.glb clips: L_*
## lower body + U_* upper body) picks the right clip for every sim state while
## keeping the feet on the ground and the head at the hitbox height.
## Also writes docs/character/work/pose_dump.json so the same poses can be
## rendered in Blender (docs/character/work/render_poses.py).
## Run: tools/bin/godot --headless --path . -s res://tests/soldier_visual_check.gd

const DT := 1.0 / 60.0
const DUMP_PATH := "res://docs/character/work/pose_dump.json"
const AK47 := 0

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
	_check("two animation layers loaded", _v._ap_lower != null and _v._ap_upper != null
			and _v._ap_lower.get_animation_list().size() == 10 and _v._ap_upper.get_animation_list().size() == 10)
	_check("layers carry only their own bones", _layer_tracks_ok())
	_build_probes()
	print("   probes=%d rest min_y=%.4f" % [_probes.size(), _mesh_min_y()])
	_check("mesh loads (>= 40k tris)", _mi != null and tris >= 40000)
	print("   bones=%d surfaces=%d tris=%d" % [_sk.get_bone_count() if _sk != null else 0,
			_mi.mesh.get_surface_count() if _mi != null else 0, tris])

	# The simulation's forward is -Z (yaw 0). The model must face it.
	var toes := _bone("ball_l") - _bone("foot_l")
	_check("model faces -Z (toes forward)", toes.z < -0.05 and absf(toes.x) < 0.05)
	_check("model faces -Z (left foot on -X side)", _bone("foot_l").x < 0.0 and _bone("foot_r").x > 0.0)

	# --- Idle: low-ready rifle hold + breathing ---------------------------------
	var st := _state()
	var prev := _state()
	_v.update_from(null, st, 0.0)
	_step(60)
	var idle_min := _mesh_min_y()
	var idle_head := _bone("head").y
	var hl := _bone("hand_l")
	var hr := _bone("hand_r")
	print("   idle: min_y=%.3f head_y=%.3f hand_l=%s hand_r=%s clip=%s/%s" % [idle_min, idle_head,
			str(hl.snapped(Vector3(0.001, 0.001, 0.001))), str(hr.snapped(Vector3(0.001, 0.001, 0.001))),
			_v._lower_clip, _v._upper_clip])
	_check("idle clip: L_IDLE + U_RIFLE_IDLE", _v._lower_clip == "L_IDLE" and _v._upper_clip == "U_RIFLE_IDLE")
	_check("idle: feet on the ground", absf(idle_min) < 0.03)
	_check("idle: head at the stand hitbox height (1.62 m)", absf(idle_head + 0.047 - 1.62) < 0.05)
	_check("idle: hands hold the rifle in front of the chest", hl.z < -0.20 and hl.y > 0.90 and hl.y < 1.35
			and hr.z < -0.05 and hr.y > 0.85 and hr.y < 1.30)
	_dump("idle")

	# --- Run (walk clip at 4.2 m/s) ---------------------------------------------
	prev = st.copy()
	st.velocity = Vector3(0.0, 0.0, -4.2)
	st.sprinting = false
	_apply(prev, st)
	_check("walk clip: L_WALK_F + U_RIFLE_MOVE", _v._lower_clip == "L_WALK_F" and _v._upper_clip == "U_RIFLE_MOVE")
	var lowest_min := 9.0
	var highest_min := -9.0
	var worst_floor := 9.0
	var lowest_feet: Array[float] = []
	var step_smooth := 0.0
	var prev_hand := _bone("hand_l")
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
	var avg_low := 0.0
	for f in lowest_feet:
		avg_low += f
	avg_low /= maxf(1.0, float(lowest_feet.size()))
	print("   walk: mesh min_y in [%.3f, %.3f]  avg lowest foot bone y=%.3f  max hand step=%.3f  rate=%.2f" % [
			lowest_min, highest_min, avg_low, step_smooth, _v._ap_lower.speed_scale])
	_check("walk: stride alternates both legs", seen_left_lead and seen_right_lead)
	_check("walk: feet do not sink in the ground", worst_floor > -0.03)
	_check("walk: feet stay near the ground", avg_low < 0.16 and highest_min < 0.20)
	_check("walk: limbs move smoothly (no pops)", step_smooth < 0.05)
	_check("walk: clip speed follows the ground speed", absf(_v._ap_lower.speed_scale - 1.0) < 0.02)
	_dump("walk")

	# --- Sprint (6.2 m/s) --------------------------------------------------------
	prev = st.copy()
	st.velocity = Vector3(0.0, 0.0, -6.2)
	st.sprinting = true
	_apply(prev, st)
	_check("sprint clip: L_SPRINT_F + U_RIFLE_SPRINT", _v._lower_clip == "L_SPRINT_F" and _v._upper_clip == "U_RIFLE_SPRINT")
	var sprint_floor := 9.0
	var sprint_steady := 9.0
	for i in 90:
		_step(1)
		var my := _mesh_min_y()
		sprint_floor = minf(sprint_floor, my)
		if i >= 12:  # after the 0.15 s cross-fade from L_WALK_F
			sprint_steady = minf(sprint_steady, my)
	print("   sprint: mesh min_y=%.3f (steady %.3f) rate=%.2f" % [sprint_floor, sprint_steady, _v._ap_lower.speed_scale])
	_check("sprint: feet do not sink in the ground (blend dip < 6 cm)", sprint_floor > -0.06)
	_check("sprint: clip itself stays on the ground", sprint_steady > -0.025)
	_check("sprint: clip speed follows the ground speed", absf(_v._ap_lower.speed_scale - 1.0) < 0.02)
	_dump("sprint")

	# --- Crouch: transition clip, then crouch idle ------------------------------
	prev = st.copy()
	st.velocity = Vector3.ZERO
	st.sprinting = false
	st.stance = PlayerSimState.Stance.CROUCH
	_apply(prev, st)
	_step(5)
	_check("crouch: L_TO_CROUCH transition clip first", _v._lower_clip == "L_TO_CROUCH")
	_step(30)
	_check("crouch: L_CROUCH_IDLE after the transition", _v._lower_clip == "L_CROUCH_IDLE")
	var crouch_min := _mesh_min_y()
	var crouch_head := _bone("head").y
	print("   crouch: min_y=%.3f head_y=%.3f (stand %.3f) clip=%s/%s" % [crouch_min, crouch_head, idle_head,
			_v._lower_clip, _v._upper_clip])
	_check("crouch: body lowers", idle_head - crouch_head > 0.45 and idle_head - crouch_head < 0.70)
	_check("crouch: head at the crouch hitbox height (1.05 m)", absf(crouch_head + 0.047 - 1.05) < 0.06)
	_check("crouch: feet on the ground", absf(crouch_min) < 0.04)
	_check("crouch: weapon stays held (U_RIFLE_IDLE)", _v._upper_clip == "U_RIFLE_IDLE")
	_dump("crouch")

	# Crouch-walk: L_CROUCH_F at 2.2 m/s.
	prev = st.copy()
	st.velocity = Vector3(-2.2, 0.0, 0.0)
	_apply(prev, st)
	_check("crouch-walk clip: L_CROUCH_F + U_RIFLE_MOVE", _v._lower_clip == "L_CROUCH_F" and _v._upper_clip == "U_RIFLE_MOVE")
	var cw_floor := 9.0
	var cw_steady := 9.0
	for i in 90:
		_step(1)
		var my := _mesh_min_y()
		cw_floor = minf(cw_floor, my)
		if i >= 12:  # after the 0.15 s cross-fade from L_CROUCH_IDLE
			cw_steady = minf(cw_steady, my)
	print("   crouch-walk: mesh min_y=%.3f (steady %.3f) clip=%s/%s" % [cw_floor, cw_steady, _v._lower_clip, _v._upper_clip])
	_check("crouch-walk: feet do not sink in the ground (blend dip < 6 cm)", cw_floor > -0.06)
	_check("crouch-walk: clip itself stays on the ground", cw_steady > -0.02)
	_dump("crouch_walk")

	# --- Stand up: transition clip ----------------------------------------------
	prev = st.copy()
	st.velocity = Vector3.ZERO
	st.stance = PlayerSimState.Stance.STAND
	_apply(prev, st)
	_step(5)
	_check("stand-up: L_TO_STAND transition clip first", _v._lower_clip == "L_TO_STAND")
	_step(90)
	_check("stand-up: back to L_IDLE", _v._lower_clip == "L_IDLE")

	# --- Jump / fall / land -------------------------------------------------------
	prev = st.copy()
	var air := st.copy()
	air.move_state = PlayerSimState.Move.AIR
	air.velocity = Vector3(0.0, 5.0, 0.0)
	_apply(prev, air)
	_check("jump: L_JUMP at take-off + U_RIFLE_AIR", _v._lower_clip == "L_JUMP" and _v._upper_clip == "U_RIFLE_AIR")
	_dump("jump")
	_step(40)
	_check("air: L_FALL after the take-off clip", _v._lower_clip == "L_FALL" and _v._upper_clip == "U_RIFLE_AIR")
	_dump("fall")
	prev = air.copy()
	var grounded := air.copy()
	grounded.move_state = PlayerSimState.Move.GROUND
	grounded.velocity = Vector3.ZERO
	_apply(prev, grounded)
	_step(3)
	_check("landing: L_LAND after touch-down", _v._lower_clip == "L_LAND")
	_dump("land")
	_step(40)
	_check("landing: back to L_IDLE after the land clip", _v._lower_clip == "L_IDLE")

	# --- Reload: clip position follows the sim reload countdown ------------------
	st = grounded.copy()
	prev = st.copy()
	st.reload[AK47] = 138
	_apply(prev, st)
	_check("reload: U_ak47_RELOAD clip", _v._upper_clip == "U_ak47_RELOAD" and _v._ap_upper.current_animation == "U_ak47_RELOAD")
	_dump("reload")
	for i in 29:
		st.reload[AK47] -= 1
	prev = st.copy()
	st.reload[AK47] -= 1
	_apply(prev, st)
	var rpos := _v._ap_upper.current_animation_position
	print("   reload: clip pos=%.3f s after 30 ticks (sim 0.500 s)" % rpos)
	_check("reload: clip position tracks the sim countdown", absf(rpos - 0.5) < 0.02)
	prev = st.copy()
	st.reload[AK47] = 0
	_apply(prev, st)
	_check("reload end: back to U_RIFLE_IDLE", _v._upper_clip == "U_RIFLE_IDLE")

	# --- Weapon raise after a switch ---------------------------------------------
	prev = st.copy()
	st.switch_ticks = 24
	_apply(prev, st)
	_check("switch: U_RIFLE_RAISE clip", _v._upper_clip == "U_RIFLE_RAISE")
	for i in 10:
		st.switch_ticks -= 1
		_step(1)
	prev = st.copy()
	st.switch_ticks -= 1
	_apply(prev, st)
	rpos = _v._ap_upper.current_animation_position
	print("   raise: clip pos=%.3f s after 12 of 24 ticks" % rpos)
	_check("switch: raise clip position tracks switch_ticks", absf(rpos - 0.2) < 0.02)
	prev = st.copy()
	st.switch_ticks = 0
	_apply(prev, st)
	_check("switch end: back to U_RIFLE_IDLE", _v._upper_clip == "U_RIFLE_IDLE")

	# --- Visibility / position ------------------------------------------------
	prev = st.copy()
	st.alive = false
	_apply(prev, st)
	_check("dead fighter is hidden", not _v.visible)
	prev = st.copy()
	st.alive = true
	_apply(prev, st)
	_check("alive fighter is visible", _v.visible)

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
	s.weapons = PackedInt32Array([AK47])
	s.reload = PackedInt32Array([0])
	s.weapon_slot = 0
	return s


## Hands the new state to the visual and steps one frame (what the game does
## every rendered frame: update_from, then _process → _advance).
func _apply(prev: PlayerSimState, curr: PlayerSimState) -> void:
	_v.update_from(prev, curr, 0.0)
	_step(1)


func _step(n: int = 1) -> void:
	for i in n:
		_v._advance(DT)


func _layer_tracks_ok() -> bool:
	var lower := {}
	for b in SoldierVisual.LOWER_BONES:
		lower[b] = true
	var upper := {}
	for b in SoldierVisual.UPPER_BONES:
		upper[b] = true
	for fn in ["thumb", "index", "middle", "ring", "pinky"]:
		for j in [1, 2, 3]:
			for s in ["l", "r"]:
				upper["%s_0%d_%s" % [fn, j, s]] = true
	for ap in [_v._ap_lower, _v._ap_upper]:
		if ap == null:
			return false
		var is_lower: bool = ap == _v._ap_lower
		for cn in ap.get_animation_list():
			var a: Animation = ap.get_animation(cn)
			for t in a.get_track_count():
				var path := String(a.track_get_path(t))
				var bone := path.get_slice(":", path.get_slice_count(":") - 1)
				if (is_lower and not lower.has(bone)) or (not is_lower and not upper.has(bone)):
					print("   bad track ", cn, " ", bone)
					return false
	return true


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
		mats[_sk.get_bone_name(i)] = [b.x.x, b.x.y, b.z.x, b.y.x, b.y.y, b.z.y, b.z.x, b.z.y, b.z.z, o.x, o.y, o.z]
	_dumps.append({"label": label, "lower": _v._lower_clip, "upper": _v._upper_clip,
			"lower_pos": _v._ap_lower.current_animation_position, "upper_pos": _v._ap_upper.current_animation_position,
			"mats": mats})


func _check(text: String, ok: bool) -> void:
	print("  %s %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		_fails += 1
