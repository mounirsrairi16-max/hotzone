extends SceneTree
## In-engine visual capture of the character animation set (needs a renderer,
## NOT --headless): renders every one of the 79 clips of hotzone_anims.glb on a
## SoldierVisual, plus a set of state-machine transition sequences (idle -> walk
## -> sprint -> stop, crouch, jump / land, fire cycles, reload, weapon switch,
## melee, grenade, death -> spawn).
##
## Usage:
##   godot --path . --resolution 480x360 -s res://tests/anim_capture.gd -- --out DIR [--only clips|trans] [--group L|U|R|F]
##
## Writes PNG frames to DIR/<group>/<CLIP>_<k>.png and DIR/tr/<row>_<k>.png and
## prints the clip the state machine picks over time (TR lines).

const CLS := ["RIFLE", "SHOTGUN", "BOLT", "LEVER", "PISTOL"]
const CLS_ID := {"RIFLE": &"ak47", "SHOTGUN": &"shotgun", "BOLT": &"m700", "LEVER": &"lever", "PISTOL": &"m1911"}
const L_BASE := ["L_IDLE", "L_WALK_F", "L_SPRINT_F", "L_CROUCH_IDLE", "L_CROUCH_F", "L_FALL", "L_JUMP", "L_LAND",
	"L_LAND_HARD", "L_TO_CROUCH", "L_TO_STAND"]
const L_DIRS := ["L_WALK_FL", "L_WALK_FR", "L_WALK_L", "L_WALK_R", "L_WALK_B", "L_WALK_BL", "L_WALK_BR",
	"L_SPRINT_FL", "L_SPRINT_FR", "L_CROUCH_FL", "L_CROUCH_FR", "L_CROUCH_L", "L_CROUCH_R", "L_CROUCH_B",
	"L_CROUCH_BL", "L_CROUCH_BR"]
const R_CLIPS := ["U_ak47_RELOAD", "U_mp5_RELOAD", "U_m14_RELOAD", "U_suomi_RELOAD", "U_m700_RELOAD", "U_lever_RELOAD",
	"U_m1911_RELOAD", "U_SHOTGUN_RELOAD_START", "U_SHOTGUN_RELOAD_SHELL", "U_SHOTGUN_RELOAD_END",
	"U_BOLT_RACK", "U_LEVER_RACK", "U_SHOTGUN_PUMP"]
const F_CLIPS := ["F_MELEE_SLASH_R", "F_MELEE_SLASH_L", "F_MELEE_STAB", "F_GRENADE_OVER", "F_GRENADE_UNDER",
	"F_DEATH_FRONT", "F_DEATH_BACK", "F_DEATH_HEAD", "F_SPAWN"]
const NFR := 5

var _v: SoldierVisual
var _cam: Camera3D
var _out := "/tmp/hz_anim_caps"
var _only := "all"
var _group := ""


func _initialize() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--out" and i + 1 < args.size():
			_out = args[i + 1]
		elif args[i] == "--only" and i + 1 < args.size():
			_only = args[i + 1]
		elif args[i] == "--group" and i + 1 < args.size():
			_group = args[i + 1]
	DirAccess.make_dir_recursive_absolute(_out)
	_build_stage()
	await process_frame
	_v.set_process(false)   # _ready fires on the first frame and re-enables _process
	print("CAPTURE viewport=%s renderer=%s processing=%s" % [str(root.size), str(RenderingServer.get_video_adapter_name()), str(_v.is_processing())])
	var missing := []
	for name in _all_clips():
		if _dur(name) <= 0.0:
			missing.append(name)
	if not missing.is_empty():
		print("CAPTURE FAIL missing clips in the soldier layers: %s" % str(missing))
		quit(1)
		return
	if _only in ["all", "clips"]:
		for name in _all_clips():
			var g := _group_of(name)
			if _group != "" and _group != g:
				continue
			await _capture_clip(name, g)
	if _only in ["all", "trans"]:
		await _capture_transitions()
	print("CAPTURE_DONE")
	quit(0)


## Every clip in the library in sheet order: L base, L directions, U base
## (5 classes x 6 states), R (reloads + fire cycles), F (full-body one-shots).
func _all_clips() -> Array[String]:
	var out: Array[String] = []
	out.append_array(L_BASE)
	out.append_array(L_DIRS)
	for c in CLS:
		for st in ["IDLE", "MOVE", "SPRINT", "AIM", "AIR", "RAISE"]:
			out.append("U_%s_%s" % [c, st])
	out.append_array(R_CLIPS)
	out.append_array(F_CLIPS)
	return out


func _group_of(name: String) -> String:
	if name.begins_with("L_"):
		return "L"
	if R_CLIPS.has(name):
		return "R"
	if name.begins_with("U_"):
		return "U"
	return "F"


func _group_clips(group: String) -> Array[String]:
	var out: Array[String] = []
	for n in _all_clips():
		if _group_of(n) == group:
			out.append(n)
	return out


func _dur(name: String) -> float:
	for ap in [_v._lower_ap, _v._upper_ap, _v._full_ap]:
		if ap != null and ap.has_animation(name):
			return ap.get_animation(name).length
	return 0.0


func _lower_pair(upper: String) -> String:
	if upper.ends_with("_MOVE"):
		return "L_WALK_F"
	if upper.ends_with("_SPRINT"):
		return "L_SPRINT_F"
	if upper.ends_with("_AIR"):
		return "L_FALL"
	return "L_IDLE"


func _build_stage() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var skm := ProceduralSkyMaterial.new()
	skm.sky_top_color = Color(0.32, 0.42, 0.55)
	skm.sky_horizon_color = Color(0.62, 0.66, 0.70)
	skm.ground_bottom_color = Color(0.18, 0.19, 0.20)
	skm.ground_horizon_color = Color(0.50, 0.52, 0.54)
	sky.sky_material = skm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -38.0, 0.0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	world.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30.0, 140.0, 0.0)
	fill.light_energy = 0.45
	fill.shadow_enabled = false
	world.add_child(fill)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30.0, 30.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.34, 0.35, 0.36)
	gm.roughness = 0.95
	ground.material_override = gm
	world.add_child(ground)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_cam.near = 0.05
	_cam.far = 60.0
	world.add_child(_cam)
	_cam.current = true
	_cam_full()
	_v = SoldierVisual.new()
	world.add_child(_v)
	_v.setup("A", Color(0.2, 0.4, 0.9))
	_v.set_process(false)
	if not _v._has_rig or _v._lower_ap == null or _v._upper_ap == null or _v._full_ap == null:
		print("CAPTURE FAIL SoldierVisual rig/players missing")
		quit(1)


func _cam_full() -> void:
	_cam.global_position = Vector3(2.10, 1.36, -3.05)
	_cam.look_at(Vector3(0.0, 0.93, 0.0), Vector3.UP)


func _cam_upper() -> void:
	_cam.global_position = Vector3(1.30, 1.55, -1.80)
	_cam.look_at(Vector3(0.0, 1.18, -0.12), Vector3.UP)


func _grab(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img.is_compressed():
		img.decompress()
	img.save_png(path)


## Weapon model shown for an upper-body clip (the soldier's held weapon).
func _weapon_for_clip(name: String) -> StringName:
	for w in ["ak47", "mp5", "m14", "suomi", "shotgun", "m700", "lever", "m1911"]:
		if name.find(String(w)) >= 0:
			return StringName(w)
	if name.find("SHOTGUN") >= 0:
		return &"shotgun"
	if name.find("BOLT") >= 0:
		return &"m700"
	if name.find("LEVER") >= 0:
		return &"lever"
	if name.find("PISTOL") >= 0:
		return &"m1911"
	return &"ak47"


func _capture_clip(name: String, group: String) -> void:
	var dir := "%s/%s" % [_out, group]
	DirAccess.make_dir_recursive_absolute(dir)
	if group == "U" or group == "R":
		_cam_upper()
	else:
		_cam_full()
	var lower := "L_IDLE"
	var upper := "U_RIFLE_IDLE"
	var full := ""
	if group == "L":
		lower = name
	elif group == "U" or group == "R":
		upper = name
		lower = _lower_pair(name)
	else:
		full = name
	_v._full_active = false
	_v._full_ap.stop()
	_v._lower_ap.stop()
	_v._upper_ap.stop()
	_v._lower_ap.play(lower, 0.0)
	_v._upper_ap.play(upper, 0.0)
	if full != "":
		_v._full_ap.play(full, 0.0)
	var dl := _dur(lower)
	var du := _dur(upper)
	var df := _dur(full) if full != "" else 0.0
	var looped := SoldierVisual.LOOP_CLIPS.has(name)
	# U clips are looped upper-body motion unless they are one-shot reloads/cycles.
	if group == "R" and not SoldierVisual.LOOP_CLIPS.has(name):
		looped = false
	for k in NFR:
		var f: float = (float(k) / float(NFR)) if looped else (float(k) / float(NFR - 1))
		_v._lower_ap.seek(f * dl, true)
		_v._upper_ap.seek(f * du, true)
		if full != "":
			_v._full_ap.seek(f * df, true)
		_v._c_alive = true
		_v._c_weapon_id = _weapon_for_clip(name)
		_v._full_active = full != ""
		_v._update_weapon()
		await _grab("%s/%s_%02d.png" % [dir, name, k])
	print("CAP %-24s group=%s" % [name, group])


func _fresh() -> PlayerSimState:
	var s := PlayerSimState.new()
	s.move_state = PlayerSimState.Move.GROUND
	s.position = Vector3.ZERO
	s.init_weapons([Weapons.by_id(&"ak47"), Weapons.by_id(&"mp5")])
	return s


func _use_weapon(s: PlayerSimState, id: StringName) -> void:
	var w: WeaponData = Weapons.by_id(id)
	s.init_weapons([w])


var _last_clips := ""
var _tr_row := ""
var _tr_idx := 0
var _tr_time := 0.0
var _tr_shots := {}


func _tr_begin(row: String, st: PlayerSimState, shots: Array) -> void:
	_tr_row = row
	_tr_idx = 0
	_tr_time = 0.0
	_tr_shots = {}
	for t in shots:
		_tr_shots[int(round(float(t) * 60.0))] = true
	_last_clips = ""
	DirAccess.make_dir_recursive_absolute("%s/tr" % _out)
	_v._full_active = false
	_v._lower_ap.stop()
	_v._upper_ap.stop()
	_v._full_ap.stop()
	_v._cur_lower = ""
	_v._cur_upper = ""
	_v._inited = false
	_v._lower_lock = 0.0
	_v._upper_lock = 0.0
	_v._air_time = 0.0
	_v._move_blend = 0.0
	_v._crouch_blend = 0.0
	_v._slash_toggle = false
	_v._melee_count = 0
	_v._was_crouched = st.stance != PlayerSimState.Stance.STAND
	_v._sg_reload = false
	_v._p_reload = 0
	_v._p_melee = 0
	_v._p_throw = 0
	_v._p_seq = 0
	_v._p_alive = true
	_v._p_life = 0
	_v._full_left = 0.0
	_v.update_from(null, st, 0.0)


## Steps the state machine for `secs` seconds (60 Hz), captures the listed
## sample frames and logs every clip change as "TR <row> t=.. lower=.. upper=.. full=..".
func _tr_run(st: PlayerSimState, secs: float) -> void:
	var n := int(round(secs * 60.0))
	for i in n:
		_tr_time += 1.0 / 60.0
		_v.update_from(st, st, 0.0)
		_v._advance(1.0 / 60.0)
		if OS.has_environment("HZ_DBG"):
			print("DBG %s t=%.3f air=%.3f lock=%.3f clip=%s move=%d vel=%s" % [_tr_row, _tr_time, _v._air_time, _v._lower_lock, _v._cur_lower, _v._c_move_state, str(st.velocity)])
		var full: String = str(_v._full_ap.current_animation) if _v._full_active else ""
		var key := "%s|%s|%s" % [_v._cur_lower, _v._cur_upper, full]
		if key != _last_clips:
			_last_clips = key
			print("TR %-16s t=%.2f lower=%s upper=%s full=%s" % [_tr_row, _tr_time, _v._cur_lower, _v._cur_upper,
				full if full != "" else "-"])
		if _tr_shots.has(int(round(_tr_time * 60.0))):
			await _grab("%s/tr/%s_%02d.png" % [_out, _tr_row, _tr_idx])
			_tr_idx += 1


func _tr_end() -> void:
	print("TR_ROW %s frames=%d" % [_tr_row, _tr_idx])


func _capture_transitions() -> void:
	_cam_full()
	# 1) idle -> walk -> sprint -> stop -> idle
	var s := _fresh()
	_tr_begin("move_fwd", s, [0.25, 0.50, 0.75, 1.05, 1.45, 1.80, 2.25, 2.45, 2.65, 3.00])
	await _tr_run(s, 0.45)
	s.velocity = Vector3(0.0, 0.0, -4.2)
	await _tr_run(s, 1.05)
	s.sprinting = true
	s.velocity = Vector3(0.0, 0.0, -6.2)
	await _tr_run(s, 1.0)
	s.sprinting = false
	s.velocity = Vector3.ZERO
	await _tr_run(s, 0.60)
	_tr_end()

	# 2) idle -> strafe right -> strafe back-left -> stop
	s = _fresh()
	_tr_begin("strafe", s, [0.20, 0.55, 0.80, 1.15, 1.50, 2.05, 2.25, 2.50])
	await _tr_run(s, 0.30)
	s.velocity = Vector3(4.2, 0.0, 0.0)
	await _tr_run(s, 0.90)
	s.velocity = Vector3(-2.97, 0.0, 2.97)
	await _tr_run(s, 0.80)
	s.velocity = Vector3.ZERO
	await _tr_run(s, 0.45)
	_tr_end()

	# 3) stand -> crouch -> crouch walk -> stop -> stand
	s = _fresh()
	_tr_begin("crouch", s, [0.30, 0.65, 0.95, 1.25, 1.60, 1.95, 2.25, 2.55])
	await _tr_run(s, 0.40)
	s.stance = PlayerSimState.Stance.CROUCH
	await _tr_run(s, 0.50)
	s.velocity = Vector3(-2.2, 0.0, 0.0)
	await _tr_run(s, 1.00)
	s.velocity = Vector3.ZERO
	await _tr_run(s, 0.30)
	s.stance = PlayerSimState.Stance.STAND
	await _tr_run(s, 0.40)
	_tr_end()

	# 4) jump -> fall -> land (hard land: air time > 0.75 s)
	s = _fresh()
	_tr_begin("jump_land", s, [0.15, 0.30, 0.45, 0.65, 0.90, 1.05, 1.20, 1.45])
	s.move_state = PlayerSimState.Move.AIR
	s.velocity = Vector3(0.0, 4.0, -3.0)
	await _tr_run(s, 0.30)
	s.velocity = Vector3(0.0, -5.0, -3.0)
	await _tr_run(s, 0.62)
	s.move_state = PlayerSimState.Move.GROUND
	s.velocity = Vector3.ZERO
	await _tr_run(s, 0.60)
	_tr_end()

	# 5) short hop -> normal land
	s = _fresh()
	_tr_begin("hop_land", s, [0.05, 0.20, 0.45, 0.60, 0.75, 0.95])
	s.move_state = PlayerSimState.Move.AIR
	s.velocity = Vector3(0.0, 2.0, 0.0)
	await _tr_run(s, 0.10)
	s.velocity = Vector3(0.0, -4.0, 0.0)
	await _tr_run(s, 0.38)
	s.move_state = PlayerSimState.Move.GROUND
	s.velocity = Vector3.ZERO
	await _tr_run(s, 0.55)
	_tr_end()

	# 6..8) fire cycles: bolt (m700), lever, shotgun pump
	for wid in [&"m700", &"lever", &"shotgun"]:
		s = _fresh()
		_use_weapon(s, wid)
		var row := "fire_%s" % str(wid)
		_tr_begin(row, s, [0.10, 0.25, 0.42, 0.60, 0.80, 1.00])
		await _tr_run(s, 0.15)
		s.action_seq += 1
		await _tr_run(s, 1.00)
		_tr_end()

	# 9) reload ak47 (138 ticks)
	s = _fresh()
	_tr_begin("reload_ak47", s, [0.10, 0.45, 0.85, 1.25, 1.65, 2.05, 2.35, 2.65])
	s.reload[0] = 138
	for i in 6:
		await _tr_run(s, 0.40)
		s.reload[0] = maxi(s.reload[0] - 24, 0)
	await _tr_run(s, 0.35)
	_tr_end()

	# 10) weapon switch: mp5 raise (switch_ticks 24)
	s = _fresh()
	s.weapon_slot = 1
	_tr_begin("switch_mp5", s, [0.05, 0.15, 0.25, 0.35, 0.50, 0.75])
	s.switch_ticks = 24
	for i in 4:
		await _tr_run(s, 0.10)
		s.switch_ticks = maxi(s.switch_ticks - 6, 0)
	await _tr_run(s, 0.35)
	_tr_end()

	# 11) melee slash (melee_cooldown 48 ticks)
	s = _fresh()
	_tr_begin("melee", s, [0.05, 0.14, 0.24, 0.38, 0.58, 0.85, 1.05])
	await _tr_run(s, 0.10)
	s.melee_cooldown = 48
	await _tr_run(s, 0.95)
	_tr_end()

	# 12) grenade over (pitch 0) and under (pitch -0.6)
	s = _fresh()
	_tr_begin("grenade_over", s, [0.05, 0.16, 0.28, 0.42, 0.56, 0.85])
	await _tr_run(s, 0.10)
	s.throw_cooldown = 40
	await _tr_run(s, 0.80)
	_tr_end()
	s = _fresh()
	s.pitch = -0.6
	_tr_begin("grenade_under", s, [0.05, 0.16, 0.28, 0.42, 0.56, 0.85])
	await _tr_run(s, 0.10)
	s.throw_cooldown = 40
	await _tr_run(s, 0.80)
	_tr_end()

	# 13) death (back) -> respawn -> spawn -> idle
	s = _fresh()
	_tr_begin("death_spawn", s, [0.15, 0.45, 0.75, 1.05, 1.35, 1.75, 1.90, 2.10, 2.35, 2.80])
	await _tr_run(s, 0.20)
	s.alive = false
	await _tr_run(s, 1.60)
	s.alive = true
	s.life_gen += 1
	await _tr_run(s, 0.30)
	await _tr_run(s, 0.50)
	await _tr_run(s, 0.45)
	_tr_end()

	# 14) aiming (AIM held): U_*_AIM
	s = _fresh()
	_tr_begin("aim_rifle", s, [0.10, 0.25, 0.45, 0.65])
	await _tr_run(s, 0.15)
	s.aiming = true
	await _tr_run(s, 0.60)
	s.aiming = false
	await _tr_run(s, 0.35)
	_tr_end()

	# 15) shotgun reload: START -> SHELL loop -> END
	s = _fresh()
	_use_weapon(s, &"shotgun")
	_tr_begin("reload_shotgun", s, [0.12, 0.30, 0.55, 0.85, 1.05, 1.50])
	await _tr_run(s, 0.15)
	s.reload[0] = 200
	await _tr_run(s, 0.75)
	s.reload[0] = 0
	await _tr_run(s, 0.50)
	_tr_end()

	# 16) sprinting melee -> F_MELEE_STAB
	s = _fresh()
	_tr_begin("melee_stab", s, [0.10, 0.22, 0.34, 0.46, 0.62, 0.90])
	await _tr_run(s, 0.10)
	s.sprinting = true
	s.velocity = Vector3(0.0, 0.0, -6.2)
	await _tr_run(s, 0.25)
	s.melee_cooldown = 48
	await _tr_run(s, 0.90)
	s.melee_cooldown = 0
	s.sprinting = false
	s.velocity = Vector3.ZERO
	await _tr_run(s, 0.20)
	_tr_end()

	# 17) headshot death -> F_DEATH_HEAD
	s = _fresh()
	_tr_begin("death_head", s, [0.15, 0.40, 0.70, 1.00, 1.30])
	await _tr_run(s, 0.20)
	s.alive = false
	s.headshot_death = true
	await _tr_run(s, 1.40)
	_tr_end()

