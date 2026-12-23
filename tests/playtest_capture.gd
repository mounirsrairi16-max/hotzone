extends SceneTree
## Practical playtest harness for the animation audit (needs a renderer, NOT --headless).
## Loads the real game scene res://game/match.tscn (map, HUD, first-person view,
## offline session with bots) and plays it:
##   --mode fpv : drives the LOCAL player through input (walk, sprint, diagonal,
##                strafe, crouch, jump, aim, fire, reload, melee, grenade) with the
##                real first-person camera and saves frames + measured values
##                (muzzle flash / kick on melee and grenade, FPV reload motion...).
##   --mode tpp : free camera next to the bots in the real match, saves frames of
##                fights, fires, reloads, melee and deaths, and measures for every
##                bot shot: where the simulation says the shot starts (eye), where
##                the visible weapon muzzle is, the angle between the weapon barrel
##                and the shot direction, and where the drawn tracer really starts.
## Usage:
##   godot --path . --display-driver x11 --rendering-driver vulkan --rendering-method mobile \
##     --audio-driver Dummy --resolution 640x480 -s res://tests/playtest_capture.gd -- \
##     --out /tmp/hz_play --mode fpv --seed 11 [--secs 150]

const Action := PlayerCommand.Action
const Held := PlayerCommand.Held

var _out := "/tmp/hz_play"
var _mode := "fpv"
var _secs := 160.0
var _map := "outpost"
var _team := 3
var _seed := 11

var _match: Node3D
var _cam: Camera3D
var _session: OfflineSession
var _t0 := 0
var _log: Array[String] = []
var _shots := 0
var _max_shots := 60


func _initialize() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var k: String = args[i]
		var v := args[i + 1] if i + 1 < args.size() else ""
		if k == "--out":
			_out = v
		elif k == "--mode":
			_mode = v
		elif k == "--secs":
			_secs = float(v)
		elif k == "--map":
			_map = v
		elif k == "--team":
			_team = int(v)
		elif k == "--seed":
			_seed = int(v)
		i += 2
	DirAccess.make_dir_recursive_absolute(_out)
	root.get_node("Game").set_match({"team_size": _team, "minutes": 8, "map": _map, "primary": 0,
		"difficulty": BotBrain.Difficulty.NORMAL, "seed": _seed, "name": "Tester"})
	var ps: PackedScene = load("res://game/match.tscn")
	_match = ps.instantiate()
	root.add_child(_match)
	_t0 = Time.get_ticks_msec()
	while not _match._started:
		await process_frame
		if Time.get_ticks_msec() - _t0 > 120000:
			print("PLAYTEST FAIL match did not start")
			quit(1)
			return
	_session = _match.session
	print("PLAYTEST_START mode=%s map=%s players=%d bots=%d renderer=%s viewport=%s" % [
		_mode, _map, _session.world.players.size(), _session.bots.size(),
		str(RenderingServer.get_video_adapter_name()), str(root.size)])
	var w := 0
	while _session.phase != MatchPhase.PLAYING and w < 600:
		w += 1
		await process_frame
	if _mode == "fpv":
		await _run_fpv()
	else:
		await _run_tpp()
	_finish()


func _finish() -> void:
	if not _shot_rows.is_empty():
		var n_aim := 0
		var n_aim_clip := 0
		var ang_all := 0.0
		var ang_aim := 0.0
		var eye_ok := 0
		var mz_ok := 0
		for r in _shot_rows:
			ang_all += float(r.ang)
			var is_aim_clip: bool = str(r.clip).contains("_AIM")
			if r.aiming:
				n_aim += 1
				ang_aim += float(r.ang)
				if is_aim_clip:
					n_aim_clip += 1
			if float(r.to_eye) < 0.5:
				eye_ok += 1
			if float(r.to_muzzle) < 0.35:
				mz_ok += 1
		_log.append("TPP_SUMMARY shots=%d barrel_vs_aim_mean=%.1f | aiming_while_firing=%d of which shown U_*_AIM=%d (aim shots mean angle=%.1f) | tracer_within_0.5m_of_eye=%d tracer_within_0.35m_of_muzzle=%d" % [
			_shot_rows.size(), ang_all / _shot_rows.size(), n_aim, n_aim_clip, (ang_aim / n_aim) if n_aim > 0 else 0.0, eye_ok, mz_ok])
	var txt := "\n".join(_log) + "\n"
	var f := FileAccess.open(_out + "/playtest_" + _mode + ".txt", FileAccess.WRITE)
	if f != null:
		f.store_string(txt)
		f.close()
	print(txt)
	print("PLAYTEST_DONE mode=%s shots=%d wall_s=%.1f ticks=%d" % [_mode, _shots, (Time.get_ticks_msec() - _t0) / 1000.0, _session.world.tick])
	quit(0)


func _note(s: String) -> void:
	_log.append(s)
	print(s)


func _save(name: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img.is_compressed():
		img.decompress()
	img.save_png("%s/%s" % [_out, name])
	_shots += 1


func _vision_shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	_save(name)


func _ticks(n: int) -> void:
	var start := _session.world.tick
	while _session.world.tick - start < n:
		await process_frame


func _wait_reload_end() -> void:
	var me := _session.local_player()
	while me.state.reload[me.state.weapon_slot] > 0 and _session.world.tick < 20000:
		await process_frame


func _wait_alive(me: SimPlayer) -> void:
	while not me.state.alive:
		await process_frame


# --- FPV: drive the local player through real input ---------------------------

func _run_fpv() -> void:
	var input: InputAdapter = _match.input
	var view: FirstPersonView = _match.view
	var me := _session.local_player()
	await _wait_alive(me)
	input.touch_move = Vector2.ZERO
	input.touch_held = 0
	await _ticks(40)
	_note("FPV_START tick=%d weapon=%s muzzle_local=%s" % [_session.world.tick, str(view._current_id), str(view._muzzle.position)])
	await _vision_shot("fpv_01_idle.png")
	# Walk forward.
	input.touch_move = Vector2(0.0, 1.0)
	await _ticks(30)
	await _vision_shot("fpv_02_walk.png")
	_note("FPV_WALK tick=%d speed=%.2f" % [_session.world.tick, Vector2(me.state.velocity.x, me.state.velocity.z).length()])
	# Sprint (forward + diagonal).
	input.touch_held = Held.SPRINT
	await _ticks(35)
	await _vision_shot("fpv_03_sprint.png")
	_note("FPV_SPRINT tick=%d sprinting=%s speed=%.2f" % [_session.world.tick, str(me.state.sprinting), Vector2(me.state.velocity.x, me.state.velocity.z).length()])
	input.touch_move = Vector2(0.7, 0.7)
	await _ticks(25)
	await _vision_shot("fpv_04_sprint_diag.png")
	# Strafe right, then back.
	input.touch_held = 0
	input.touch_move = Vector2(1.0, 0.0)
	await _ticks(25)
	await _vision_shot("fpv_05_strafe_r.png")
	input.touch_move = Vector2(0.0, -1.0)
	await _ticks(25)
	await _vision_shot("fpv_06_back.png")
	input.touch_move = Vector2.ZERO
	await _ticks(20)
	# Crouch.
	input.touch_held = Held.CROUCH
	await _ticks(30)
	await _vision_shot("fpv_07_crouch.png")
	input.touch_held = 0
	await _ticks(30)
	# Jump.
	input.press(Action.JUMP)
	await _ticks(6)
	await _vision_shot("fpv_08_jump.png")
	await _ticks(30)
	await _vision_shot("fpv_09_land.png")
	# Aim (hold right mouse).
	input.touch_held = Held.AIM
	await _ticks(25)
	await _vision_shot("fpv_10_aim.png")
	_note("FPV_AIM aiming=%s" % str(me.state.aiming))
	input.touch_held = 0
	await _ticks(15)
	# Fire: capture the frame with the muzzle flash.
	var flash_before := view._flash_until_ms
	input.touch_held = Held.FIRE
	input.press(Action.FIRE)
	var got_fire := false
	for k in 12:
		await process_frame
		if view._flash_until_ms > flash_before and view._flash.visible:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			_save("fpv_11_fire.png")
			got_fire = true
			break
	_note("FPV_FIRE frame_flash_seen=%s flash=%s kick=%.3f mag=%d weapon=%s" % [str(got_fire), str(view._flash.visible), view._kick, me.state.mag[me.state.weapon_slot], str(view._current_id)])
	input.touch_held = 0
	await _ticks(15)
	# Reload: measure the viewmodel motion while the magazine refills.
	await _wait_alive(me)
	var pos_idle: Vector3 = view._weapon_root.position
	input.press(Action.RELOAD)
	await _ticks(3)
	while me.state.reload[me.state.weapon_slot] <= 0 and _session.world.tick < 20000:
		await process_frame
	await _ticks(40)
	await _vision_shot("fpv_12_reload.png")
	var rl := me.state.reload[me.state.weapon_slot]
	var pos_rl: Vector3 = view._weapon_root.position
	_note("FPV_RELOAD reload_ticks_left=%d weapon_root_idle=%s weapon_root_mid_reload=%s delta=%.4f mag=%d" % [rl, str(pos_idle), str(pos_rl), pos_idle.distance_to(pos_rl), me.state.mag[me.state.weapon_slot]])
	await _wait_reload_end()
	await _ticks(10)
	# Melee: check the muzzle flash / kick that the viewmodel gets on a knife swing.
	await _wait_alive(me)
	var fb2 := view._flash_until_ms
	var kb2 := view._kick
	var seq0 := me.state.action_seq
	input.press(Action.MELEE)
	var melee_flash := false
	var melee_kick := 0.0
	for k in 6:
		await process_frame
		if me.state.action_seq > seq0:
			melee_flash = melee_flash or view._flash_until_ms > fb2
			melee_kick = maxf(melee_kick, view._kick)
	_note("FPV_MELEE flash_started=%s flash_until_after=%d kick_after=%.3f kick_before=%.3f weapon=%s" % [str(melee_flash), view._flash_until_ms, melee_kick, kb2, str(view._current_id)])
	await _vision_shot("fpv_13_melee.png")
	await _ticks(50)
	# Grenade: same check.
	await _wait_alive(me)
	var fb3 := view._flash_until_ms
	var kb3 := view._kick
	var seq1 := me.state.action_seq
	input.press(Action.GRENADE)
	var nade_flash := false
	var nade_kick := 0.0
	for k in 6:
		await process_frame
		if me.state.action_seq > seq1:
			nade_flash = nade_flash or view._flash_until_ms > fb3
			nade_kick = maxf(nade_kick, view._kick)
	_note("FPV_GRENADE flash_started=%s flash_until_after=%d kick_after=%.3f kick_before=%.3f weapon=%s" % [str(nade_flash), view._flash_until_ms, nade_kick, kb3, str(view._current_id)])
	await _vision_shot("fpv_14_grenade.png")
	await _ticks(40)
	# Switch to the sidearm and fire: muzzle must follow the new model.
	input.select_slot(1)
	await _ticks(40)
	await _vision_shot("fpv_15_pistol.png")
	var fb4 := view._flash_until_ms
	input.touch_held = Held.FIRE
	input.press(Action.FIRE)
	var got_p := false
	for k in 12:
		await process_frame
		if view._flash_until_ms > fb4 and view._flash.visible:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			_save("fpv_16_pistol_fire.png")
			got_p = true
			break
	input.touch_held = 0
	_note("FPV_PISTOL_SWITCH weapon=%s flash_seen=%s muzzle_local=%s" % [str(view._current_id), str(got_p), str(view._muzzle.position)])


# --- TPP: free camera next to the bots ----------------------------------------

var _shot_rows: Array = []
var _death_late: Array = []
var _prev: Dictionary = {}      ## net id -> {seq, mag, weapon, alive, reload, lower, upper, full}
var _pending_shot: Dictionary = {}
var _fire_measured := 0
var _death_seen: Dictionary = {}
var _reload_shots := 0
var _melee_shots := 0
var _last_shot_ms := -100000
var _last_save_tick := -1000


func _run_tpp() -> void:
	_match.hud.visible = false
	_match.view.camera.current = false
	_cam = Camera3D.new()
	_cam.fov = 50.0
	_cam.near = 0.05
	_cam.far = 400.0
	_match.add_child(_cam)
	_cam.current = true
	while Time.get_ticks_msec() - _t0 < int(_secs * 1000.0):
		await process_frame
		_sample_edges()
		await RenderingServer.frame_post_draw
		_finish_pending()
		if _fire_measured >= 10 and _death_seen.size() >= 3 and _reload_shots >= 2 and _melee_shots >= 1:
			break


func _visual_of(id: int) -> SoldierVisual:
	return _match._visuals.get(id) as SoldierVisual


func _weapon_info(v: SoldierVisual) -> Dictionary:
	var out := {"shown": v._weapon_show, "muzzle": Vector3.INF, "fwd": Vector3.ZERO, "pos": Vector3.INF}
	if v._weapon_show == "" or not v._weapons.has(v._weapon_show):
		return out
	var holder: Node3D = v._weapons[v._weapon_show]
	if holder == null or not holder.is_visible_in_tree():
		return out
	var xf := holder.global_transform
	out.fwd = -xf.basis.z.normalized()
	out.pos = xf.origin
	var mz := holder.find_child("Muzzle", true, false) as Node3D
	if mz != null:
		out.muzzle = mz.global_position
	else:
		out.muzzle = xf.origin
	return out


func _sample_edges() -> void:
	var ps := _session.world.players
	for id in ps:
		var p: SimPlayer = ps[id]
		if id == OfflineSession.LOCAL_ID:
			continue
		var s := p.state
		var rec := {"seq": s.action_seq, "mag": s.mag[s.weapon_slot] if s.weapon_slot >= 0 and s.weapon_slot < s.mag.size() else 0,
			"weapon": s.weapon().id if s.weapon() != null else &"", "alive": s.alive,
			"reload": s.reload[s.weapon_slot] if s.weapon_slot >= 0 and s.weapon_slot < s.reload.size() else 0}
		var prev: Dictionary = _prev.get(id, {})
		if prev.is_empty():
			_prev[id] = rec
			continue
		var v := _visual_of(id)
		if s.action_seq != int(prev.seq):
			# A shot / melee / grenade was issued this tick.
			if s.mag[0] < int(prev.mag) and s.weapon() != null and s.weapon().id not in [&"melee", &"frag_grenade"]:
				if _pending_shot.is_empty():
					_pending_shot = {"id": id, "eye": p.eye_position(), "yaw": s.yaw, "pitch": s.pitch,
						"aim_yaw": s.aim_yaw(), "aim_pitch": s.aim_pitch(), "weapon": s.weapon().id,
						"moving": Vector2(s.velocity.x, s.velocity.z).length(), "aiming": s.aiming}
			elif v != null and v._full_active and str(v._full_ap.current_animation).begins_with("F_MELEE") and _melee_shots < 3:
				if _try_frame_one(p, 2.6, true):
					_melee_shots += 1
					_note("TPP_MELEE id=%d name=%s clip=%s full_t=%.2f weapon_shown=%s" % [id, p.display_name, str(v._full_ap.current_animation), v._full_ap.current_animation_position, v._weapon_show])
					_save("tpp_melee_%02d.png" % _melee_shots)
					_pending_shot = {}
		if v != null and v._full_active and str(v._full_ap.current_animation).begins_with("F_DEATH") and not _death_seen.has(id):
			if _try_frame_one(p, 3.0, false):
				_death_seen[id] = true
				_save("tpp_death_%02d_start.png" % _death_seen.size())
				_death_late.append([id, _session.world.tick + 150, _death_seen.size()])
				_note("TPP_DEATH id=%d name=%s clip=%s tick=%d pos=%s" % [id, p.display_name, str(v._full_ap.current_animation), _session.world.tick, str(s.position)])
		if s.alive and int(prev.reload) == 0 and int(rec.reload) > 0 and _reload_shots < 4:
			if _try_frame_one(p, 3.0, true):
				_reload_shots += 1
				_note("TPP_RELOAD id=%d name=%s weapon=%s reload_ticks=%d clip_upper=%s" % [id, p.display_name, str(s.weapon().id), int(rec.reload), v._cur_upper if v != null else "?"])
				_save("tpp_reload_%02d.png" % _reload_shots)
		_prev[id] = rec
	# Second death picture: the collapsed body on the ground.
	for i in range(_death_late.size() - 1, -1, -1):
		var dl: Array = _death_late[i]
		if _session.world.tick >= int(dl[1]):
			_death_late.remove_at(i)
			var dp: SimPlayer = ps.get(dl[0])
			if dp != null and _try_frame_one(dp, 3.0, false):
				_save("tpp_death_%02d_end.png" % int(dl[2]))


func _finish_pending() -> void:
	if _pending_shot.is_empty():
		return
	var id: int = _pending_shot.id
	var ps := _session.world.players
	if not ps.has(id):
		_pending_shot = {}
		return
	var p: SimPlayer = ps[id]
	var v := _visual_of(id)
	if v == null:
		_pending_shot = {}
		return
	var wi := _weapon_info(v)
	if wi.muzzle == Vector3.INF or not _pending_shot.has("eye"):
		_pending_shot = {}
		return
	var eye: Vector3 = _pending_shot.eye
	var muzzle: Vector3 = wi.muzzle
	var aim_dir := WeaponSim.aim_direction(_pending_shot.aim_yaw, _pending_shot.aim_pitch)
	var ang_barrel := rad_to_deg(acos(clampf((wi.fwd as Vector3).dot(aim_dir), -1.0, 1.0)))
	# Tracers drawn this frame (Effects._items: BoxMesh length along local Z, -Z towards `to`).
	var tracer_from_eye := INF
	var tracer_from_muzzle := INF
	var tracer_len := 0.0
	for it in _match.effects._items:
		var node: Variant = it.get("node")
		if node == null or not is_instance_valid(node) or it.get("light") != null:
			continue
		var mi := node as MeshInstance3D
		if mi == null or not (mi.mesh is BoxMesh):
			continue
		var bm := mi.mesh as BoxMesh
		if bm.size.z < 0.6 or absf(bm.size.x - 0.022) > 0.001:
			continue
		var dir := -mi.global_transform.basis.z.normalized()
		var start := mi.global_position - dir * bm.size.z * 0.5
		tracer_len = bm.size.z
		tracer_from_eye = eye.distance_to(start)
		tracer_from_muzzle = muzzle.distance_to(start)
		break
	_fire_measured += 1
	var shown_clip: String = ("F:" + str(v._full_ap.current_animation)) if v._full_active else (str(v._cur_lower) + "+" + str(v._cur_upper))
	_shot_rows.append({"aiming": bool(_pending_shot.get("aiming", false)), "moving": float(_pending_shot.moving),
		"clip": shown_clip, "ang": ang_barrel, "to_eye": tracer_from_eye, "to_muzzle": tracer_from_muzzle})
	_note("TPP_FIRE n=%d id=%d name=%s weapon=%s tick=%d pitch=%.1f moving=%.1f | eye=%s visual_muzzle=%s | eye_to_muzzle=%.2f m | barrel_vs_aim=%.1f deg | tracer_len=%.1f m, tracer_start_to_eye=%.2f m, tracer_start_to_muzzle=%.2f m | clip=%s" % [
		_fire_measured, id, p.display_name, str(_pending_shot.weapon), _session.world.tick, rad_to_deg(_pending_shot.pitch),
		_pending_shot.moving, str(eye), str(muzzle), eye.distance_to(muzzle), ang_barrel, tracer_len,
		tracer_from_eye, tracer_from_muzzle, shown_clip])
	# Frame the shooter and save a picture of the shot for the first few shots.
	if _fire_measured <= 8 and _session.world.tick - _last_save_tick > 5 and Time.get_ticks_msec() - _last_shot_ms > 250:
		if _try_frame_one(p, 3.2, true):
			_save("tpp_fire_%02d.png" % _fire_measured)
			_last_shot_ms = Time.get_ticks_msec()
			_last_save_tick = _session.world.tick
	_pending_shot = {}


## Puts the free camera next to `p` (side / front quarter) and checks it sees the
## fighter from knee to head without a wall in between.
var _frame_one_why := ""
var _frame_one_dbg := 0

func _try_frame_one(p: SimPlayer, dist: float, side: bool) -> bool:
	var pos := p.state.position
	var yaw := p.state.yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var space := _cam.get_world_3d().direct_space_state
	var target := pos + Vector3(0.0, 1.05, 0.0)
	var pts: Array[Vector3] = [pos + Vector3(0.0, 0.35, 0.0), pos + Vector3(0.0, 1.1, 0.0), pos + Vector3(0.0, 1.65, 0.0)]
	var degs: Array = [35.0, -35.0, 60.0, -60.0, 90.0, -90.0, 150.0, -150.0] if side else [0.0, 25.0, -25.0, 50.0, -50.0, 90.0, -90.0]
	var wall := 0
	var out_frame := 0
	var blocked := 0
	for h in [0.45, 1.1, 1.6]:
		for deg in degs:
			var off := (right * cos(deg_to_rad(deg)) + fwd * sin(deg_to_rad(deg))) * dist
			var eye := pos + off + Vector3(0.0, h, 0.0)
			# Do not put the camera inside a wall or container.
			var q := PhysicsRayQueryParameters3D.create(target, eye)
			q.collision_mask = Sim.LAYER_WORLD
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and eye.distance_to(hit["position"]) < eye.distance_to(target) - 0.1:
				wall += 1
				continue
			_cam.global_position = eye
			_cam.look_at(target, Vector3.UP)
			_cam.force_update_transform()
			var ok := true
			for qp in pts:
				if not _in_view(qp):
					out_frame += 1
					ok = false
					break
				var rq := PhysicsRayQueryParameters3D.create(eye, qp)
				rq.collision_mask = Sim.LAYER_WORLD
				var rh := space.intersect_ray(rq)
				if not rh.is_empty() and eye.distance_to(rh["position"]) < eye.distance_to(qp) - 0.35:
					blocked += 1
					ok = false
					break
			if ok:
				return true
	_frame_one_dbg += 1
	if _frame_one_dbg <= 3:
		_note("TPP_FRAME_FAIL n=%d id=%d pos=%s wall=%d out_frame=%d blocked=%d cam=%s target=%s" % [_frame_one_dbg, p.net_id, str(pos), wall, out_frame, blocked, str(_cam.global_position), str(target)])
	return false


func _in_view(p: Vector3) -> bool:
	var rel := p - _cam.global_position
	var z := -rel.dot(_cam.global_transform.basis.z)
	if z < 0.4:
		return false
	var t := tan(deg_to_rad(_cam.fov * 0.5))
	var asp: float = float(root.size.x) / maxf(1.0, float(root.size.y))
	return absf(rel.dot(_cam.global_transform.basis.x)) / z < t * asp * 0.9 and absf(rel.dot(_cam.global_transform.basis.y)) / z < t * 0.9
