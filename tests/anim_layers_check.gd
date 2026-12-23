extends SceneTree
## Headless check of the three animation layers (L lower body / U upper body /
## F full body) wired in game/soldier_visual.gd:
##  1. Structure: the L library keys only lower-body bones, the U library keys
##     only upper-body + finger bones, the two bone sets do not overlap, and the
##     F one-shots key both layers (so they really override them).
##  2. No conflict: every L clip x every U clip played at the same time on the
##     two players gives each layer the exact local pose it has when played alone.
##  3. F overrides: during an F one-shot (melee, grenade, death, spawn) the pose
##     is the F clip and the L/U players are frozen; when it ends the L/U layers
##     resume the right clips.
##  4. Coverage: which of the 79 clips the state machine selects across every
##     reachable state; the rest are printed as "not wired".
## Run: godot --headless --path . -s res://tests/anim_layers_check.gd

const DT := 1.0 / 60.0

var _fails: int = 0
var _v: SoldierVisual
var _sk: Skeleton3D
var _lower_idx: Array[int] = []
var _upper_idx: Array[int] = []
var _other_bones: Array[String] = []
var _seen: Dictionary = {}


func _initialize() -> void:
	_run()


func _run() -> void:
	_v = SoldierVisual.new()
	root.add_child(_v)
	_v.setup("Tester", Color(0.2, 0.4, 0.9))
	_v.set_process(false)
	await process_frame
	_v.set_process(false)   # _ready fires on the first frame and re-enables _process
	_sk = _v._sk
	_check("rig bound (55 bones)", _v._has_rig and _sk != null and _sk.get_bone_count() == 55)
	if _sk == null:
		_finish()
		return
	var src := SoldierVisual._animation_library()
	var lib_l := SoldierVisual._layer_library("L")
	var lib_u := SoldierVisual._layer_library("U")
	var n_all := src.get_animation_list().size()
	_check("source library has 79 clips", n_all == 79)
	# --- 1. Bone sets ---------------------------------------------------------
	for i in _sk.get_bone_count():
		var bn := _sk.get_bone_name(i)
		if SoldierVisual.LOWER_BONES.has(bn):
			_lower_idx.append(i)
		elif _is_upper_bone(bn):
			_upper_idx.append(i)
		else:
			_other_bones.append(bn)
	print("   bones: lower=%d upper=%d other=%s" % [_lower_idx.size(), _upper_idx.size(), str(_other_bones)])
	_check("lower and upper bone sets are disjoint", _disjoint(SoldierVisual.LOWER_BONES, _upper_names()))
	_check("every clip bone is in L, U or F", _lower_idx.size() + _upper_idx.size() + _other_bones.size() == 55)
	var lb := _tracks_outside(lib_l, "L")
	_check("L library (27 clips) keys only lower-body bones", lib_l.get_animation_list().size() == 27 and lb.is_empty())
	var ub := _tracks_outside(lib_u, "U")
	_check("U library (43 clips) keys only upper-body + finger bones", lib_u.get_animation_list().size() == 43 and ub.is_empty())
	var l_names := lib_l.get_animation_list()
	var u_names := lib_u.get_animation_list()
	# F clips must key every bone the L or U layers move, except the bones no F
	# clip keys (Root, ball_l, ball_r): the game resets those to rest when a
	# full-body clip starts (SoldierVisual._f_unkeyed_bones()), so they cannot
	# keep a stale locomotion pose under the F clip.
	var unkeyed := SoldierVisual._f_unkeyed_bones()
	var f_names: Array[String] = []
	var f_bad: Array[String] = []
	for n in src.get_animation_list():
		if str(n).begins_with("F_"):
			f_names.append(str(n))
	f_names.sort()
	for n in f_names:
		var anim := src.get_animation(n)
		var bones := {}
		for t in anim.get_track_count():
			var path := str(anim.track_get_path(t))
			bones[path.get_slice(":", path.get_slice_count(":") - 1)] = true
		var missing: Array[String] = []
		for b in SoldierVisual.LOWER_BONES:
			if not bones.has(b) and not unkeyed.has(b):
				missing.append(b)
		for b in _upper_names():
			if not bones.has(b) and not unkeyed.has(b):
				missing.append(b)
		if not missing.is_empty():
			f_bad.append("%s missing %s" % [n, str(missing)])
	print("   F clips leave these bones at rest (reset by the game): %s" % str(unkeyed))
	_check("F clips (%d) key every L/U bone except %s" % [f_names.size(), str(unkeyed)],
		f_names.size() == 9 and f_bad.is_empty())
	if not f_bad.is_empty():
		print("   F gaps: %s" % str(f_bad))

	# --- 2. No conflict: 27 L clips x 43 U clips ------------------------------
	var conflicts := 0
	var pairs := 0
	for lname in l_names:
		var dl := lib_l.get_animation(lname).length
		for uname in u_names:
			var du := lib_u.get_animation(uname).length
			for frac in [0.25, 0.75]:
				var solo_l := _pose_lower(lname, frac * dl, "")
				var solo_u := _pose_upper("", 0.0, uname, frac * du)
				var both_l := _pose_lower(lname, frac * dl, uname, frac * du)
				var both_u := _pose_upper(lname, frac * dl, uname, frac * du)
				pairs += 1
				if not _same_pose(solo_l, both_l) or not _same_pose(solo_u, both_u):
					conflicts += 1
					if conflicts <= 5:
						print("   CONFLICT %s + %s frac=%.2f" % [lname, uname, frac])
	print("   played %d (L, U) clip pairs at 2 times each; conflicts=%d" % [pairs / 2, conflicts])
	_check("no L/U conflict: both layers played together equal each layer played alone", conflicts == 0)

	# --- 3. F overrides the L/U layers in the state machine -------------------
	var st := _fresh(&"ak47")
	_reset_sm(st)
	st.velocity = Vector3(0.0, 0.0, -4.2)
	_steps(st, 0.40)
	_check("walking picks L_WALK_F + U_RIFLE_MOVE", _v._cur_lower == "L_WALK_F" and _v._cur_upper == "U_RIFLE_MOVE")
	var low_before := _v._lower_ap.current_animation_position
	var up_before := _v._upper_ap.current_animation_position
	st.melee_cooldown = 48
	_steps(st, 0.12)   # past the 0.06 s full-layer blend
	_check("melee starts the F_MELEE_SLASH_R full-body clip", _v._full_active and str(_v._full_ap.current_animation) == "F_MELEE_SLASH_R")
	_check("L/U players are frozen while F plays", is_equal_approx(low_before, _v._lower_ap.current_animation_position) \
		and is_equal_approx(up_before, _v._upper_ap.current_animation_position))
	var f_t := _v._full_ap.current_animation_position
	_steps(st, 0.30)
	f_t = _v._full_ap.current_animation_position
	var pose_sm := _snap_all()
	var pose_f := _pose_f("F_MELEE_SLASH_R", f_t)
	var diff := _pose_diff(pose_sm, pose_f)
	print("   during melee: F t=%.3f pose diff vs clip = %.5f" % [f_t, diff])
	_check("melee pose equals the F clip (overrides both layers)", diff < 0.002)
	_steps(st, 0.50)
	_check("after the melee clip the L/U layers resume", not _v._full_active and _v._cur_lower == "L_WALK_F" \
		and _v._cur_upper == "U_RIFLE_MOVE")
	_steps(st, 0.40)
	_check("walking keeps alternating legs after the full-body clip", absf(_v._lower_ap.current_animation_position - low_before) > 0.01)

	# Death -> stays on the last frame -> respawn -> spawn -> layers resume.
	st.melee_cooldown = 0
	_steps(st, 0.05)
	st.alive = false
	st.velocity = Vector3.ZERO
	_steps(st, 0.30)
	var death_clip := str(_v._full_ap.current_animation)
	_check("death starts a F_DEATH_* clip", _v._full_active and death_clip in ["F_DEATH_BACK", "F_DEATH_FRONT"])
	_steps(st, 1.80)
	var death_t := _v._full_ap.current_animation_position
	_check("dead fighter holds the last frame of the collapse", _v._full_active and death_t >= _v._full_ap.get_animation(death_clip).length - 0.05 \
		and _bone_y("head") < 0.75)
	st.alive = true
	st.life_gen += 1
	_steps(st, 0.30)
	_check("respawn plays F_SPAWN", _v._full_active and str(_v._full_ap.current_animation) == "F_SPAWN")
	_steps(st, 1.10)
	_check("after F_SPAWN the L/U layers resume (idle)", not _v._full_active and _v._cur_lower == "L_IDLE" \
		and _v._cur_upper == "U_RIFLE_IDLE")

	# --- 3b. The clips wired in v0.3: aim, crouch transitions, shotgun reload, stab, headshot --
	# Aim held -> U_RIFLE_AIM, released -> back to idle.
	st.aiming = true
	_steps(st, 0.30)
	_check("aim held picks U_RIFLE_AIM", _v._cur_upper == "U_RIFLE_AIM")
	st.aiming = false
	_steps(st, 0.30)
	_check("aim released returns to U_RIFLE_IDLE", _v._cur_upper == "U_RIFLE_IDLE")
	# Aiming while walking keeps the shouldered aim clip (a step must not drop it to U_RIFLE_MOVE).
	st.velocity = Vector3(0.0, 0.0, -4.2)
	st.aiming = true
	_steps(st, 0.35)
	_check("aiming while walking keeps U_RIFLE_AIM (not U_RIFLE_MOVE)", _v._cur_lower == "L_WALK_F" and _v._cur_upper == "U_RIFLE_AIM")
	st.velocity = Vector3.ZERO
	st.aiming = false
	_steps(st, 0.30)
	# Crouch down / stand up from rest -> L_TO_CROUCH / L_TO_STAND, then the target pose.
	st = _fresh(&"ak47")
	_reset_sm(st)
	_steps(st, 0.15)
	st.stance = PlayerSimState.Stance.CROUCH
	_steps(st, 0.15)
	_check("crouching from rest plays L_TO_CROUCH", _v._cur_lower == "L_TO_CROUCH" and _v._lower_lock > 0.0)
	_steps(st, 0.45)
	_check("after L_TO_CROUCH the crouch idle holds", _v._cur_lower == "L_CROUCH_IDLE")
	st.stance = PlayerSimState.Stance.STAND
	_steps(st, 0.15)
	_check("standing up from rest plays L_TO_STAND", _v._cur_lower == "L_TO_STAND" and _v._lower_lock > 0.0)
	_steps(st, 0.45)
	_check("after L_TO_STAND the standing idle holds", _v._cur_lower == "L_IDLE")
	# Shotgun reload: START -> SHELL loop -> END.
	st = _fresh(&"shotgun")
	_reset_sm(st)
	_steps(st, 0.15)
	st.reload[0] = 200
	_steps(st, 0.15)
	_check("shotgun reload starts with U_SHOTGUN_RELOAD_START", _v._cur_upper == "U_SHOTGUN_RELOAD_START")
	_steps(st, 0.30)
	_check("shotgun reload loops U_SHOTGUN_RELOAD_SHELL", _v._cur_upper == "U_SHOTGUN_RELOAD_SHELL")
	st.reload[0] = 0
	_steps(st, 0.10)
	_check("shotgun reload ends with U_SHOTGUN_RELOAD_END", _v._cur_upper == "U_SHOTGUN_RELOAD_END")
	_steps(st, 0.45)
	_check("after the shotgun reload the idle resumes", _v._cur_upper == "U_SHOTGUN_IDLE")
	# Sprinting melee -> F_MELEE_STAB.
	st = _fresh(&"ak47")
	_reset_sm(st)
	_steps(st, 0.15)
	st.sprinting = true
	st.velocity = Vector3(0.0, 0.0, -6.2)
	_steps(st, 0.25)
	st.melee_cooldown = 48
	_steps(st, 0.15)
	_check("sprint + melee plays F_MELEE_STAB", _v._full_active and str(_v._full_ap.current_animation) == "F_MELEE_STAB")
	_steps(st, 1.00)
	st.melee_cooldown = 0
	st.sprinting = false
	st.velocity = Vector3.ZERO
	# Headshot death -> F_DEATH_HEAD.
	st = _fresh(&"ak47")
	_reset_sm(st)
	_steps(st, 0.15)
	st.alive = false
	st.headshot_death = true
	_steps(st, 0.30)
	_check("headshot death plays F_DEATH_HEAD", _v._full_active and str(_v._full_ap.current_animation) == "F_DEATH_HEAD")
	_steps(st, 1.20)

	# --- 4. Coverage: which clips can the state machine select? ---------------
	_coverage()
	var all := _all_clips()
	var unseen: Array[String] = []
	for n in all:
		if not _seen.has(n):
			unseen.append(n)
	unseen.sort()
	var wired := all.size() - unseen.size()
	print("   state-machine coverage: %d of %d clips selected" % [wired, all.size()])
	print("   NOT WIRED (%d): %s" % [unseen.size(), str(unseen)])
	_check("all 79 clips are reachable through the state machine", wired == 79)
	_finish()


func _finish() -> void:
	print("ANIM_LAYERS_CHECK %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	_v.queue_free()
	quit(0 if _fails == 0 else 1)


func _check(text: String, ok: bool) -> void:
	print("  %s %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		_fails += 1


func _is_upper_bone(bn: String) -> bool:
	if SoldierVisual.UPPER_BONES.has(bn):
		return true
	for f in ["thumb", "index", "middle", "ring", "pinky"]:
		if bn.begins_with(f + "_"):
			return true
	return false


func _upper_names() -> Array[String]:
	var out: Array[String] = []
	for b in SoldierVisual.UPPER_BONES:
		out.append(b)
	for f in ["thumb", "index", "middle", "ring", "pinky"]:
		for j in [1, 2, 3]:
			for side in ["l", "r"]:
				out.append("%s_0%d_%s" % [f, j, side])
	return out


func _disjoint(a: Array[String], b: Array[String]) -> bool:
	for x in a:
		if b.has(x):
			return false
	return true


## Track bone names in `lib` that are not allowed for the layer ("L"/"U").
func _tracks_outside(lib: AnimationLibrary, layer: String) -> Array[String]:
	var bad: Array[String] = []
	var allowed_l := SoldierVisual.LOWER_BONES
	var allowed_u := _upper_names()
	for n in lib.get_animation_list():
		var anim := lib.get_animation(n)
		if str(n).substr(0, 1) != layer:
			bad.append("clip %s in %s library" % [str(n), layer])
		for t in anim.get_track_count():
			var path := str(anim.track_get_path(t))
			var bone := path.get_slice(":", path.get_slice_count(":") - 1)
			var ok := allowed_l.has(bone) if layer == "L" else allowed_u.has(bone)
			if not ok and not bad.has(bone):
				bad.append(bone)
	return bad


func _all_clips() -> Array[String]:
	var out: Array[String] = []
	var src := SoldierVisual._animation_library()
	for n in src.get_animation_list():
		out.append(str(n))
	return out


# --- Pose evaluation ---------------------------------------------------------

func _clear_players() -> void:
	_v._full_ap.stop()
	_v._lower_ap.stop()
	_v._upper_ap.stop()
	_sk.reset_bone_poses()


## Lower-body local pose with an optional U clip played on the other player.
func _pose_lower(lclip: String, lt: float, uclip: String, ut: float = 0.0) -> Array:
	_clear_players()
	_v._lower_ap.play(lclip, 0.0)
	_v._lower_ap.seek(lt, true)
	if uclip != "":
		_v._upper_ap.play(uclip, 0.0)
		_v._upper_ap.seek(ut, true)
	return _local_pose(_lower_idx)


func _pose_upper(lclip: String, lt: float, uclip: String, ut: float) -> Array:
	_clear_players()
	if lclip != "":
		_v._lower_ap.play(lclip, 0.0)
		_v._lower_ap.seek(lt, true)
	_v._upper_ap.play(uclip, 0.0)
	_v._upper_ap.seek(ut, true)
	return _local_pose(_upper_idx)


func _local_pose(idx: Array[int]) -> Array:
	var out: Array = []
	for i in idx:
		out.append([_sk.get_bone_pose_rotation(i), _sk.get_bone_pose_position(i)])
	return out


func _same_pose(a: Array, b: Array) -> bool:
	for i in a.size():
		var qa: Quaternion = a[i][0]
		var qb: Quaternion = b[i][0]
		var pa: Vector3 = a[i][1]
		var pb: Vector3 = b[i][1]
		if absf(qa.dot(qb)) < 0.999999 or pa.distance_to(pb) > 0.0005:
			return false
	return true


func _snap_all() -> Array:
	_sk.force_update_all_bone_transforms()
	var out: Array = []
	for i in _sk.get_bone_count():
		out.append(_sk.get_bone_global_pose(i))
	return out


func _pose_f(clip: String, t: float) -> Array:
	_clear_players()
	_v._full_ap.play(clip, 0.0)
	_v._full_ap.seek(t, true)
	return _snap_all()


func _pose_diff(a: Array, b: Array) -> float:
	var worst := 0.0
	for i in a.size():
		var ta: Transform3D = a[i]
		var tb: Transform3D = b[i]
		worst = maxf(worst, ta.origin.distance_to(tb.origin))
		var qa := ta.basis.get_rotation_quaternion()
		var qb := tb.basis.get_rotation_quaternion()
		worst = maxf(worst, 1.0 - absf(qa.dot(qb)))
	return worst


func _bone_y(bn: String) -> float:
	_sk.force_update_all_bone_transforms()
	return _sk.get_bone_global_pose(_sk.find_bone(bn)).origin.y


# --- State machine driving ---------------------------------------------------

func _fresh(weapon: StringName) -> PlayerSimState:
	var s := PlayerSimState.new()
	s.move_state = PlayerSimState.Move.GROUND
	s.position = Vector3.ZERO
	s.init_weapons([Weapons.by_id(weapon), Weapons.by_id(&"mp5")])
	return s


func _reset_sm(s: PlayerSimState) -> void:
	_v._full_active = false
	_v._full_left = 0.0
	_v._full_ap.stop()
	_v._lower_ap.stop()
	_v._upper_ap.stop()
	_v._cur_lower = ""
	_v._cur_upper = ""
	_v._lower_lock = 0.0
	_v._upper_lock = 0.0
	_v._air_time = 0.0
	_v._move_blend = 0.0
	_v._crouch_blend = 0.0
	_v._slash_toggle = false
	_v._melee_count = 0
	_v._was_crouched = false
	_v._sg_reload = false
	_v._inited = false
	_v._tr_death = false
	_v._tr_spawn = false
	_v._tr_melee = false
	_v._tr_throw = false
	_v._tr_fire = false
	_sk.reset_bone_poses()
	_v.update_from(null, s, 0.0)


func _track() -> void:
	if _v._cur_lower != "":
		_seen[_v._cur_lower] = true
	if _v._cur_upper != "":
		_seen[_v._cur_upper] = true
	if _v._full_active:
		var a := str(_v._full_ap.current_animation)
		if a != "":
			_seen[a] = true


func _steps(s: PlayerSimState, secs: float) -> void:
	var n := int(round(secs / DT))
	for i in n:
		_v.update_from(s, s, 0.0)
		_v._advance(DT)
		_track()


func _coverage() -> void:
	# Lower: idle, 8 walk dirs, sprint dirs, crouch idle + 8 dirs, jump, fall, land, hard land.
	var s := _fresh(&"ak47")
	_reset_sm(s)
	_steps(s, 0.30)
	for v in [Vector3(0, 0, -4.2), Vector3(-2.97, 0, -2.97), Vector3(-4.2, 0, 0), Vector3(-2.97, 0, 2.97),
			Vector3(0, 0, 4.2), Vector3(2.97, 0, 2.97), Vector3(4.2, 0, 0), Vector3(2.97, 0, -2.97)]:
		s.velocity = v
		_steps(s, 0.30)
	s.sprinting = true
	for v in [Vector3(0, 0, -6.2), Vector3(-4.38, 0, -4.38), Vector3(4.38, 0, -4.38), Vector3(-6.2, 0, 0), Vector3(0, 0, 6.2)]:
		s.velocity = v
		_steps(s, 0.25)
	s.sprinting = false
	s.stance = PlayerSimState.Stance.CROUCH
	s.velocity = Vector3.ZERO
	_steps(s, 0.50)
	for v in [Vector3(0, 0, -2.2), Vector3(-1.56, 0, -1.56), Vector3(-2.2, 0, 0), Vector3(-1.56, 0, 1.56),
			Vector3(0, 0, 2.2), Vector3(1.56, 0, 1.56), Vector3(2.2, 0, 0), Vector3(1.56, 0, -1.56)]:
		s.velocity = v
		_steps(s, 0.25)
	s.stance = PlayerSimState.Stance.STAND
	s.velocity = Vector3.ZERO
	_steps(s, 0.50)
	s.move_state = PlayerSimState.Move.AIR
	s.velocity = Vector3(0, 4.0, 0)
	_steps(s, 0.20)
	s.velocity = Vector3(0, -4.0, 0)
	_steps(s, 0.25)
	s.move_state = PlayerSimState.Move.GROUND
	s.velocity = Vector3.ZERO
	_steps(s, 0.50)      # normal land (air time 0.45 s)
	s.move_state = PlayerSimState.Move.AIR
	s.velocity = Vector3(0, 4.0, 0)
	_steps(s, 0.20)
	s.velocity = Vector3(0, -4.0, 0)
	_steps(s, 0.65)
	s.move_state = PlayerSimState.Move.GROUND
	_steps(s, 0.60)      # hard land (air time 0.85 s)
	# Upper per class: idle, move, sprint, air, raise, fire cycle.
	for wid in [&"ak47", &"shotgun", &"m700", &"lever", &"m1911"]:
		s = _fresh(wid)
		_reset_sm(s)
		_steps(s, 0.20)
		s.velocity = Vector3(0, 0, -4.2)
		_steps(s, 0.25)
		s.sprinting = true
		s.velocity = Vector3(0, 0, -6.2)
		_steps(s, 0.25)
		s.sprinting = false
		s.move_state = PlayerSimState.Move.AIR
		_steps(s, 0.20)
		s.move_state = PlayerSimState.Move.GROUND
		s.velocity = Vector3.ZERO
		_steps(s, 0.30)
		s.switch_ticks = 20
		_steps(s, 0.25)
		s.switch_ticks = 0
		_steps(s, 0.20)
		s.aiming = true
		_steps(s, 0.30)
		s.aiming = false
		_steps(s, 0.10)
		s.action_seq += 1
		_steps(s, 0.90)
	# Reload per weapon.
	for wid in [&"ak47", &"mp5", &"m14", &"suomi", &"m700", &"lever", &"m1911", &"shotgun"]:
		s = _fresh(wid)
		_reset_sm(s)
		_steps(s, 0.15)
		s.reload[0] = 200
		_steps(s, 0.30)
		s.reload[0] = 0
		_steps(s, 0.30)
	# Full-body one-shots.
	s = _fresh(&"ak47")
	_reset_sm(s)
	_steps(s, 0.15)
	s.melee_cooldown = 48
	_steps(s, 1.00)
	s.melee_cooldown = 0
	_steps(s, 0.10)
	s.melee_cooldown = 48
	_steps(s, 0.10)
	s.melee_cooldown = 0
	_steps(s, 0.95)
	s.throw_cooldown = 40
	_steps(s, 0.80)
	s.throw_cooldown = 0
	_steps(s, 0.10)
	s.pitch = -0.6
	s.throw_cooldown = 40
	_steps(s, 0.80)
	s.throw_cooldown = 0
	s.pitch = 0.0
	_steps(s, 0.10)
	s.alive = false
	_steps(s, 1.70)       # life 0 -> F_DEATH_BACK
	s.alive = true
	s.life_gen += 1
	_steps(s, 1.20)
	s.alive = false
	_steps(s, 0.30)       # life 1 -> F_DEATH_FRONT
	s.alive = true
	s.life_gen += 1
	_steps(s, 1.20)
	s.alive = false
	s.headshot_death = true
	_steps(s, 0.30)       # headshot -> F_DEATH_HEAD
	s.alive = true
	s.headshot_death = false
	s.life_gen += 1
	_steps(s, 1.20)
	s = _fresh(&"ak47")
	_reset_sm(s)
	_steps(s, 0.15)
	s.sprinting = true
	s.velocity = Vector3(0.0, 0.0, -6.2)
	_steps(s, 0.25)
	s.melee_cooldown = 48
	_steps(s, 0.25)       # charging -> F_MELEE_STAB
	s.melee_cooldown = 0
	s.sprinting = false
	s.velocity = Vector3.ZERO
	_steps(s, 0.90)
