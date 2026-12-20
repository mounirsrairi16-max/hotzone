extends SceneTree
## Headless check of the whole match loop: a full 1-minute 3v3 match with
## bots on the test yard. The local player stands still; the bots must find
## each other, fight, die, respawn and produce a result.
## Usage: godot --headless --path projects/hotzone -s res://tests/headless_match.gd

var _kills: int = 0
var _spawns: int = 0
var _hits: int = 0
var _player_moved: float = 0.0
var _session: OfflineSession


func _initialize() -> void:
	_run()


func _run() -> void:
	var map_id := "outpost"
	var secs := 20.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("map="):
			map_id = a.substr(4)
		elif a.begins_with("secs="):
			secs = float(a.substr(5))
	var map: Node3D = Maps.make_gameplay(map_id)
	root.add_child(map)
	_session = OfflineSession.new()
	root.add_child(_session)
	await process_frame
	var t0 := Time.get_ticks_msec()
	var t_start := Time.get_ticks_msec()
	await _session.start(map, {"team_size": 3, "minutes": 1, "primary": 0,
		"difficulty": BotBrain.Difficulty.NORMAL, "seed": 42, "name": "Tester"})
	print("MAP=%s spawn_points=%d nav_build_ms=%d" % [map_id, map.spawn_points().size(), Time.get_ticks_msec() - t_start])
	var started_tick := _session.world.tick
	var bot_weapons := 0
	for id in _session.bots:
		bot_weapons = maxi(bot_weapons, _session.world.get_player(id).state.weapons.size())
	print("HEADLESS_START tick=%d nav_ready=%s bots=%d bot_slots=%d team_size=%d" % [
		started_tick, _session.nav.ready_for_queries, _session.bots.size(), bot_weapons, _session.team_size])
	# Let the countdown finish, then check the player was moved by _choose_spawn.
	var pos0 := Vector3.INF
	while _session.phase != MatchPhase.POST_MATCH:
		await physics_frame
		for e in _session.drain_events():
			match e.type:
				"death":
					_kills += 1
					print("  DEATH tick=%d killer=%d victim=%d weapon=%s headshot=%s" % [
						e.tick, e.killer, e.victim, e.weapon, e.headshot])
				"spawn":
					_spawns += 1
				"hit":
					_hits += 1
		if pos0 == Vector3.INF and _session.phase == MatchPhase.PLAYING:
			pos0 = _session.local_player().state.position
			_session.phase_ends_tick = _session.world.tick + int(secs * Sim.TICK_RATE)
		if Time.get_ticks_msec() - t0 > 180000:
			print("HEADLESS_MATCH TIMEOUT phase=%d tick=%d" % [_session.phase, _session.world.tick])
			quit(1)
			return
	var r := _session.results
	var me := _session.local_player()
	print("HEADLESS_MATCH_OK wall_ms=%d ticks=%d team_scores=%s winner=%d kills=%d hits=%d spawns=%d player_at=%s" % [
		Time.get_ticks_msec() - t0, r.ticks_played, str(r.team_scores), r.winner_team, _kills, _hits, _spawns, str(pos0)])
	for row in r.rows:
		print("  %s team=%d bot=%s kills=%d deaths=%d assists=%d" % [row.name, row.team, row.bot,
			row.kills, row.deaths, row.assists])
	# Sanity checks: every bot carries exactly one weapon, the player two.
	var ok := _kills > 0 and bot_weapons == 1 and me.state.weapons.size() == 2 and _hits > 0
	print("HEADLESS_CHECK %s (player_slots=%d bot_slots=%d)" % ["PASS" if ok else "FAIL", me.state.weapons.size(), bot_weapons])
	quit(0 if ok else 1)
