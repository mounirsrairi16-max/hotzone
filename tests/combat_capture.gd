extends SceneTree
## Real-match combat capture (needs a renderer, NOT --headless).
## Loads the real game scene res://game/match.tscn (map, HUD, first-person view,
## offline session with bots) and lets it play. A free camera is put next to the
## closest pair of enemies in a fight and saves frames; every frame the script
## also records which animation clips (L / U / F) and which weapon model each
## fighter shows, plus fire / melee / grenade / death / aim actions read from
## the simulation state. This is the end-to-end check that the third-person
## soldier (animations + weapon in the hand) works inside the actual game.
##
## Usage:
##   godot --path . --resolution 480x360 -s res://tests/combat_capture.gd -- --out DIR [--secs 100] [--frames 16] [--map outpost] [--team 3] [--seed 7]

var _out := "/tmp/hz_combat"
var _secs := 100.0
var _want := 16
var _map := "outpost"
var _team := 3
var _seed := 7

var _match: Node3D
var _cam: Camera3D
var _session: OfflineSession
var _prev: Dictionary = {}
var _clips_all := {}
var _clips_close := {}
var _weapons := {}
var _actions := {}
var _shots := 0
var _fights := 0
var _shot_log: Array = []
var _last_shot_ms := -100000
var _t0 := 0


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
		elif k == "--secs":
			_secs = float(v)
		elif k == "--frames":
			_want = int(v)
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
			print("COMBAT FAIL match did not start")
			quit(1)
			return
	_session = _match.session
	print("COMBAT_START map=%s players=%d bots=%d local=%d renderer=%s viewport=%s" % [
		_map, _session.world.players.size(), _session.bots.size(), OfflineSession.LOCAL_ID,
		str(RenderingServer.get_video_adapter_name()), str(root.size)])
	# Keep the game's own first-person frame before the free camera takes over.
	for k in 2:
		await process_frame
	_save("fpv_game.png")
	_match.hud.visible = false
	_match.view.camera.current = false
	_cam = Camera3D.new()
	_cam.fov = 52.0
	_cam.near = 0.05
	_cam.far = 500.0
	_match.add_child(_cam)
	_cam.current = true
	var wait_play := 0
	while _session.phase != MatchPhase.PLAYING and wait_play < 400:
		wait_play += 1
		await process_frame
	var last_save_ms := 0
	while Time.get_ticks_msec() - _t0 < int(_secs * 1000.0) and _shots < _want and not _match._finished:
		await process_frame
		_sample()
		if Time.get_ticks_msec() - _t0 < 1500:
			continue
		var pair := _closest_enemy_pair()
		var d: float = pair[0]
		if d < 9.5 and Time.get_ticks_msec() - _last_shot_ms > 300:
			if not _frame_camera(pair[1], pair[2]):
				continue
			_fights += 1
			await process_frame
			if not _frame_camera(pair[1], pair[2]):
				continue
			# The game's first-person view may re-activate its own camera every frame.
			_cam.make_current()
			_frame_camera(pair[1], pair[2])
			var name := "fight_%02d.png" % _shots
			_save(name)
			_shot_log.append("%s  dist=%.1f m  a=%s [%s]  b=%s [%s]" % [name, d, pair[1].display_name,
				_clip_of(pair[1].net_id), pair[2].display_name, _clip_of(pair[2].net_id)])
			print("COMBAT_SHOT %s" % _shot_log[-1])
			_shots += 1
			_last_shot_ms = Time.get_ticks_msec()
	# Summary.
	var wall := (Time.get_ticks_msec() - _t0) / 1000.0
	var res := []
	res.append("COMBAT_DONE shots=%d wall_s=%.1f ticks=%d phase=%d" % [_shots, wall, _session.world.tick, _session.phase])
	res.append("COMBAT_CLIPS_ALL %s" % _fmt(_clips_all))
	res.append("COMBAT_CLIPS_COMBAT %s" % _fmt(_clips_close))
	res.append("COMBAT_WEAPONS %s" % _fmt(_weapons))
	res.append("COMBAT_ACTIONS %s" % _fmt(_actions))
	for line in _shot_log:
		res.append("  " + line)
	var txt := "\n".join(res) + "\n"
	var f := FileAccess.open(_out + "/summary.txt", FileAccess.WRITE)
	if f != null:
		f.store_string(txt)
		f.close()
	print(txt)
	var ok: bool = _shots >= mini(_want, 4) and _clips_close.size() >= 6 and _match._visuals.size() > 0
	print("COMBAT_CHECK %s (shots=%d, clips in combat=%d, fighters rendered=%d)" % [
		"PASS" if ok else "FAIL", _shots, _clips_close.size(), _match._visuals.size()])
	quit(0 if ok else 1)


func _save(name: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img.is_compressed():
		img.decompress()
	img.save_png("%s/%s" % [_out, name])


func _fmt(d: Dictionary) -> String:
	var ks := d.keys()
	ks.sort()
	var parts: Array[String] = []
	for k in ks:
		parts.append("%s=%d" % [str(k), d[k]])
	return " ".join(parts)


func _clip_of(id: int) -> String:
	var v: SoldierVisual = _match._visuals.get(id)
	if v == null:
		return "?"
	var full := str(v._full_ap.current_animation) if v._full_active else ""
	var w := v._weapon_show if v._weapon_show != "" else "-"
	if full != "":
		return "%s (%s)" % [full, w]
	return "%s+%s (%s)" % [v._cur_lower, v._cur_upper, w]


## Closest alive pair of enemies: [distance, a, b] (a, b are SimPlayer or null).
func _closest_enemy_pair() -> Array:
	var best: Array = [1e9, null, null]
	var ps := _session.world.players
	for ia in ps:
		var a: SimPlayer = ps[ia]
		if not a.state.alive or a.net_id == OfflineSession.LOCAL_ID:
			continue
		for ib in ps:
			if ib <= ia:
				continue
			var b: SimPlayer = ps[ib]
			if not b.state.alive or b.team == a.team:
				continue
			var d := a.state.position.distance_to(b.state.position)
			if d < best[0]:
				best = [d, a, b]
	return best


## Puts the camera where both fighters are visible: tries several spots around
## the pair and keeps the first one that sees both from chest to head and is
## not behind a wall / container. Returns false when no spot works.
func _frame_camera(a: SimPlayer, b: SimPlayer) -> bool:
	var pa := a.state.position
	var pb := b.state.position
	var mid := (pa + pb) * 0.5
	var dir := pb - pa
	dir.y = 0.0
	var sep: float = dir.length()
	if sep < 0.05:
		return false
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var space := _cam.get_world_3d().direct_space_state
	var target := mid + Vector3(0.0, 1.0, 0.0)
	# The pair, from chest to head; a ray that stops well before one of these
	# points is a wall, container or another fighter standing in the way.
	var pts: Array[Vector3] = [pa + Vector3(0.0, 1.1, 0.0), pa + Vector3(0.0, 1.65, 0.0),
		pb + Vector3(0.0, 1.1, 0.0), pb + Vector3(0.0, 1.65, 0.0)]
	var base_dist: float = maxf(2.8, sep * 0.9)
	for mult in [1.0, 1.3, 1.6]:
		var dist: float = base_dist * mult
		for deg in [100.0, -100.0, 75.0, -75.0, 130.0, -130.0, 50.0, -50.0, 165.0, -165.0]:
			for h in [0.3, 1.2]:
				var eye: Vector3 = mid + side.rotated(Vector3.UP, deg_to_rad(deg)) * dist - dir * 0.5 + Vector3(0.0, h, 0.0)
				if _blocked_before(space, eye, target, 0.8):
					continue
				_cam.global_position = eye
				_cam.look_at(target, Vector3.UP)
				_cam.force_update_transform()
				var ok := true
				for q in pts:
					if _blocked_before(space, eye, q, 1.0) or not _in_view(q):
						ok = false
						break
				if ok:
					return true
	return false


## True when a point is inside the camera frame with a small margin.
func _in_view(p: Vector3) -> bool:
	var rel := p - _cam.global_position
	var z := -rel.dot(_cam.global_transform.basis.z)
	if z < 0.4:
		return false
	var t := tan(deg_to_rad(_cam.fov * 0.5))
	var asp: float = float(root.size.x) / maxf(1.0, float(root.size.y))
	return absf(rel.dot(_cam.global_transform.basis.x)) / z < t * asp * 0.86 and absf(rel.dot(_cam.global_transform.basis.y)) / z < t * 0.86


## True when something solid sits between eye and p, more than `margin` metres
## before p (so a hit on the target's own body count is ignored).
func _blocked_before(space: PhysicsDirectSpaceState3D, eye: Vector3, p: Vector3, margin: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(eye, p)
	q.hit_from_inside = false
	var hit := space.intersect_ray(q)
	return not hit.is_empty() and eye.distance_to(hit["position"]) < eye.distance_to(p) - margin


## Samples animations, weapons and simulation actions of every fighter.
func _sample() -> void:
	var ps := _session.world.players
	for id in _match._visuals:
		var v: SoldierVisual = _match._visuals[id]
		var p: SimPlayer = ps.get(id)
		if p == null:
			continue
		var close := false
		if p.state.alive:
			for oid in ps:
				if oid != id and ps[oid].state.alive and ps[oid].team != p.team \
						and ps[oid].state.position.distance_to(p.state.position) < 16.0:
					close = true
					break
		var names: Array[String] = []
		if v._full_active:
			names.append(str(v._full_ap.current_animation))
		else:
			if v._cur_lower != "":
				names.append(v._cur_lower)
			if v._cur_upper != "":
				names.append(v._cur_upper)
		for n in names:
			_clips_all[n] = int(_clips_all.get(n, 0)) + 1
			if close:
				_clips_close[n] = int(_clips_close.get(n, 0)) + 1
		if v._weapon_show != "":
			_weapons[v._weapon_show] = int(_weapons.get(v._weapon_show, 0)) + 1
		# Simulation actions (edge detection against the previous frame).
		var s := p.state
		var prev: Dictionary = _prev.get(id, {})
		if not prev.is_empty():
			if s.action_seq > int(prev["seq"]):
				_bump("fire")
			if s.melee_cooldown > int(prev["melee"]) and int(prev["melee"]) == 0:
				_bump("melee")
			if s.throw_cooldown > int(prev["throw"]) and int(prev["throw"]) == 0:
				_bump("grenade")
			if int(prev["alive"]) == 1 and not s.alive:
				_bump("death")
				if s.headshot_death:
					_bump("headshot_death")
			if s.aiming and int(prev["aim"]) == 0:
				_bump("aim_start")
			if s.reload.size() > s.weapon_slot and s.weapon_slot >= 0 and s.reload[s.weapon_slot] > 0 and int(prev["reload"]) == 0:
				_bump("reload_start")
			if s.sprinting and int(prev["sprint"]) == 0:
				_bump("sprint_start")
		_prev[id] = {"seq": s.action_seq, "melee": s.melee_cooldown, "throw": s.throw_cooldown,
			"alive": 1 if s.alive else 0, "aim": 1 if s.aiming else 0,
			"reload": s.reload[s.weapon_slot] if s.weapon_slot >= 0 and s.weapon_slot < s.reload.size() else 0,
			"sprint": 1 if s.sprinting else 0}


func _bump(k: String) -> void:
	_actions[k] = int(_actions.get(k, 0)) + 1
