extends SceneTree
## Headless check of the presentation flow: main menu -> match scene with the
## touch layout built -> real touch events (stick push to sprint, FIRE held
## and dragged, AIM and CROUCH toggles, then action presses) -> results
## screen. No rendering happens headless; this catches script errors and
## checks the game logic still runs through the real scene.
## Usage: godot --headless --path projects/hotzone -s res://tests/headless_scene.gd -- --touch

func _initialize() -> void:
	_run()

func _run() -> void:
	# Headless starts with a square window; use a phone-shaped 16:9 one.
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await process_frame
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
	var play_ok := false
	while not m._finished and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
		if m.session.phase == MatchPhase.PLAYING and not did_play:
			did_play = true
			# Shorten the remaining playing time so the test ends fast.
			m.session.phase_ends_tick = m.session.world.tick + 420
			# Real touch events: the left finger pushes the floating stick to the
			# top edge (sprint), another finger holds FIRE and drags (turn), and
			# two more fingers tap AIM (scope) and CROUCH.
			var hint: Vector2 = m.touch.stick_hint()
			_touch(0, hint, true)
			await process_frame
			_drag(0, hint + Vector2(0.0, -m.touch.joystick_radius_px()), Vector2(0.0, -90.0))
			await process_frame
			var fire_pos: Vector2 = m.touch.button_center("fire")
			_touch(1, fire_pos, true)
			await process_frame
			_drag(1, fire_pos + Vector2(24.0, 0.0), Vector2(24.0, 0.0))
			await process_frame
			_touch(2, m.touch.button_center("aim"), true)
			await process_frame
			_touch(2, m.touch.button_center("aim"), false)
			await process_frame
			_touch(3, m.touch.button_center("crouch"), true)
			await process_frame
			_touch(3, m.touch.button_center("crouch"), false)
			await process_frame
			play_ok = input.touch_move.y > 0.95 and (input.touch_held & PlayerCommand.Held.SPRINT) != 0 \
					and (input.touch_held & PlayerCommand.Held.FIRE) != 0 and input.aim_held() \
					and (input.touch_held & PlayerCommand.Held.CROUCH) != 0 and m.touch.finger_count() == 2
			print("PLAY tick=%d player_pos=%s move=%s sprint=%s fire=%s aim=%s crouch=%s fingers=%d" % [m.session.world.tick, str(pos_before), str(input.touch_move), str((input.touch_held & PlayerCommand.Held.SPRINT) != 0), str((input.touch_held & PlayerCommand.Held.FIRE) != 0), str(input.aim_held()), str((input.touch_held & PlayerCommand.Held.CROUCH) != 0), m.touch.finger_count()])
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
	var ok: bool = m._finished and m.hud._results.visible and m.session.results.get("team_scores", []).size() == 2 and m.touch != null and play_ok
	# Back to the menu through the results button handler.
	m._on_menu()
	await process_frame
	await process_frame
	print("BACK_TO_MENU=%s" % current_scene.get_script().resource_path)
	print("SCENE_CHECK %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	root.push_input(ev)


func _drag(index: int, pos: Vector2, relative: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	ev.relative = relative
	root.push_input(ev)
