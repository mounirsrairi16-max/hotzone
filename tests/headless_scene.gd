extends SceneTree
## Headless check of the presentation flow: main menu -> match scene with the
## touch layout built -> simulated touch input (move, look, fire, jump, aim,
## crouch) -> results screen. No rendering happens headless; this catches
## script errors and checks the game logic still runs through the real scene.
## Usage: godot --headless --path projects/hotzone -s res://tests/headless_scene.gd -- --touch

func _initialize() -> void:
	_run()

func _run() -> void:
	change_scene_to_file("res://ui/main_menu.tscn")
	await process_frame
	await process_frame
	var menu := current_scene
	print("MENU_OK script=%s" % menu.get_script().resource_path)
	var game: Node = root.get_node("Game")
	game.opts["team_size"] = 2
	game.opts["minutes"] = 1
	game.opts["primary"] = 0
	game.opts["difficulty"] = 0
	menu._on_start()
	await process_frame
	await process_frame
	var m := current_scene
	for i in 600:
		await process_frame
		if m._started:
			break
	print("MATCH_STARTED=%s phase=%d touch_mode=%s touch_visible=%s bots=%d" % [m._started, m.session.phase, m._touch_mode, m.touch.visible, m.session.bots.size()])
	var input: InputAdapter = m.input
	var me: SimPlayer = m.session.local_player()
	input.look_yaw = me.state.yaw
	var t0 := Time.get_ticks_msec()
	var did_play := false
	var pos_before := me.state.position
	var aimed := false
	var jumped := false
	while not m._finished and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
		if m.session.phase == MatchPhase.PLAYING and not did_play:
			did_play = true
			# Shorten the remaining playing time so the test ends fast.
			m.session.phase_ends_tick = m.session.world.tick + 420
			input.touch_move = Vector2(0.0, 1.0)   # joystick pushed forward (sprint)
			input.set_touch_bit(PlayerCommand.Held.SPRINT, true)
			input.press(PlayerCommand.Action.FIRE)
			input.set_touch_bit(PlayerCommand.Held.FIRE, true)
			m.touch._toggle_aim()
			m.touch._toggle_crouch()
			m.touch._add_look(Vector2(12.0, 0.0))
			m.touch._update_joy(m.touch._joy_zone.size * 0.5 + Vector2(0.0, -80.0))
			print("PLAY tick=%d player_pos=%s aim=%s crouch=%s" % [m.session.world.tick, str(pos_before), str(input.aim_held()), str((input.touch_held & PlayerCommand.Held.CROUCH) != 0)])
		if did_play and not jumped and m.session.world.tick % 40 == 0:
			input.press(PlayerCommand.Action.JUMP)
			input.press(PlayerCommand.Action.RELOAD)
			input.press(PlayerCommand.Action.SWITCH)
			jumped = true
		if did_play and not aimed and m.session.world.tick % 90 == 0:
			input.select_slot(1)
			aimed = true
		if did_play and aimed and m.session.world.tick % 150 == 0:
			input.press(PlayerCommand.Action.SWITCH)
	print("AFTER_PLAY tick=%d finished=%s results_visible=%s player_pos=%s health=%.0f alive=%s" % [m.session.world.tick, m._finished, m.hud._results.visible, str(me.state.position), me.state.health, me.state.alive])
	print("TEAM_SCORES=%s" % str(m.session.results.get("team_scores", [])))
	var ok: bool = m._finished and m.hud._results.visible and m.session.results.get("team_scores", []).size() == 2 and m.touch != null
	# Back to the menu through the results button handler.
	m._on_menu()
	await process_frame
	await process_frame
	print("BACK_TO_MENU=%s" % current_scene.get_script().resource_path)
	print("SCENE_CHECK %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)
