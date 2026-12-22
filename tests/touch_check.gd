extends SceneTree
## Headless check of the touch controls with real input events.
## Part A drives TouchControls + InputAdapter alone: layout geometry, floating
## joystick (dead zone, response curve, sprint latch, auto sprint), look
## sensitivity and zoom scaling, finger ownership under multi-touch, FIRE with
## drag-to-turn, toggles, action buttons, hit slop, reset, layout editor.
## Part B runs a real touch match (`-- --touch`): weapon chips, firing, scope
## zoom, the pause button passing through to the HUD, the touch settings in
## the pause panel, the layout editor while paused, and resume.
## Usage: godot --headless --path projects/hotzone -s res://tests/touch_check.gd -- --touch

const Action := PlayerCommand.Action
const Held := PlayerCommand.Held
const SENS := TouchControls.LOOK_RADIANS_PER_PIXEL

var _ok: int = 0
var _fail: int = 0


func _initialize() -> void:
	_run()


func check(cond: bool, name: String) -> void:
	if cond:
		_ok += 1
	else:
		_fail += 1
		print("  FAIL: %s" % name)


func near(a: float, b: float, eps: float = 0.002) -> bool:
	return absf(a - b) <= eps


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


func _frames(n: int = 1) -> void:
	for i in n:
		await process_frame


## Layout problems for a screen size: overlaps, off-screen buttons, buttons on
## the wrong side (fire_l is the second fire button, on the other side), FIRE
## not the largest. Follows the handedness of the control.
func _layout_problem(touch: TouchControls, sz: Vector2) -> String:
	var h := sz.y
	var bs: Array = touch._buttons
	var lefty: bool = touch.left_handed()
	var centers: Array = []
	for b: Dictionary in bs:
		var p: Vector2 = b.pos
		centers.append(Vector2(p.x * h, sz.y - p.y * h) if lefty else sz - p * h)
	for i in bs.size():
		var b: Dictionary = bs[i]
		var c: Vector2 = centers[i]
		var r: float = float(b.radius) * h
		if c.x - r < 2.0 or c.x + r > sz.x - 2.0 or c.y - r < 2.0 or c.y + r > sz.y - 2.0:
			return "outside the screen: %s" % b.id
		var other_side: bool = (c.x > sz.x * 0.54) if str(b.id) == "fire_l" else (c.x < sz.x * 0.46)
		if lefty:
			other_side = not other_side
		if other_side:
			return "wrong side: %s" % b.id
		if str(b.id) != "fire" and float(b.radius) >= float(bs[0].radius):
			return "FIRE is not the largest button: %s" % b.id
	for i in bs.size():
		for j in range(i + 1, bs.size()):
			var a: Dictionary = bs[i]
			var b: Dictionary = bs[j]
			if (centers[i] as Vector2).distance_to(centers[j]) < float(a.radius) * h + float(b.radius) * h + 6.0:
				return "overlap: %s %s" % [a.id, b.id]
	return ""


func _run() -> void:
	var game: Node = root.get_node("Game")
	game.touch = game.TOUCH_DEFAULTS.duplicate(true)
	game.save()
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _frames(2)
	var adapter := InputAdapter.new()
	root.add_child(adapter)
	adapter.touch_mode = true
	var layer := CanvasLayer.new()
	layer.layer = 3
	root.add_child(layer)
	var touch := TouchControls.new()
	touch.input = adapter
	layer.add_child(touch)
	touch.set_active(true)
	await _frames(2)

	var sz := touch.screen_size()
	var h := sz.y
	check(near(sz.x / sz.y, 16.0 / 9.0, 0.01), "test viewport is 16:9 (%s)" % str(sz))
	print("VIEWPORT %s window=%s" % [str(sz), str(DisplayServer.window_get_size())])

	# --- Layout geometry on common phone shapes ---
	check(touch._buttons.size() == 9, "nine touch buttons (two fire buttons)")
	for size: Vector2 in [Vector2(1280, 720), Vector2(1600, 720), Vector2(2400, 1080), Vector2(1280, 768)]:
		var problem := _layout_problem(touch, size)
		check(problem.is_empty(), "layout fits %s: %s" % [str(size), problem])
	check(touch.button_center("fire").x > sz.x * 0.65 and touch.button_center("fire").y > h * 0.5, "FIRE sits where the right thumb rests")
	check(touch.button_center("aim").distance_to(touch.button_center("fire")) < 0.25 * h, "AIM is next to FIRE")

	# --- Floating joystick ---
	var hint := touch.stick_hint()
	check(near(hint.x, 0.30 * h, 0.5) and near(hint.y, 0.70 * h, 0.5), "stick hint sits bottom-left")
	var radius := touch.joystick_radius_px()
	check(near(radius, 0.17 * h, 0.01), "joystick radius is 0.17 screen heights")
	var start := Vector2(sz.x * 0.18, sz.y * 0.72)
	_touch(0, start, true)
	await _frames()
	check(touch.finger_kind(0) == TouchControls.Kind.MOVE, "a left-side touch starts the joystick")
	check(adapter.touch_move == Vector2.ZERO, "no movement before the stick moves")
	_drag(0, start + Vector2(0.0, -radius * 0.08), Vector2(0.0, -radius * 0.08))
	await _frames()
	check(adapter.touch_move == Vector2.ZERO, "dead zone: a tiny push does not move")
	_drag(0, start + Vector2(0.0, -radius * 0.56), Vector2(0.0, -radius * 0.48))
	await _frames()
	var expect_half := (0.56 - 0.12) / (1.0 - 0.12)
	check(near(adapter.touch_move.y, expect_half, 0.02) and near(adapter.touch_move.x, 0.0), "half push gives a smooth speed (y=%.3f)" % adapter.touch_move.y)
	check((adapter.touch_held & Held.SPRINT) == 0, "no sprint at half push")
	_drag(0, start + Vector2(0.0, -radius * 1.20), Vector2(0.0, -radius * 0.64))
	await _frames()
	check(adapter.touch_move.is_equal_approx(Vector2(0.0, 1.0)), "full push clamps to full speed")
	check((adapter.touch_held & Held.SPRINT) != 0, "full forward push sprints")
	_drag(0, start + Vector2(0.0, -radius * 0.70), Vector2(0.0, radius * 0.50))
	await _frames()
	check((adapter.touch_held & Held.SPRINT) != 0, "sprint latches while the stick stays forward")
	_drag(0, start + Vector2(0.0, -radius * 0.30), Vector2(0.0, radius * 0.40))
	await _frames()
	check((adapter.touch_held & Held.SPRINT) == 0, "sprint stops when the stick is pulled back")
	_drag(0, start + Vector2(radius * 0.60, -radius * 0.60), Vector2(radius * 0.60, -radius * 0.30))
	await _frames()
	check(adapter.touch_move.x > 0.5 and adapter.touch_move.y > 0.5 and near(adapter.touch_move.x, adapter.touch_move.y, 0.01), "diagonal push moves both ways evenly")
	_touch(0, start, false)
	await _frames()
	check(adapter.touch_move == Vector2.ZERO and touch.finger_kind(0) == -1 and adapter.touch_held == 0, "lifting the finger stops movement and sprint")
	# Auto sprint off: sprint needs a push to the top edge.
	touch.set_auto_sprint(false)
	_touch(0, start, true)
	await _frames()
	_drag(0, start + Vector2(0.0, -radius * 0.70), Vector2(0.0, -radius * 0.70))
	await _frames()
	check((adapter.touch_held & Held.SPRINT) == 0 and adapter.touch_move.y > 0.6, "auto sprint off: a 70% push walks")
	_drag(0, start + Vector2(0.0, -radius * 0.92), Vector2(0.0, -radius * 0.22))
	await _frames()
	check((adapter.touch_held & Held.SPRINT) != 0 and adapter.touch_move.y > 0.9, "auto sprint off: a 92% push sprints")
	_touch(0, start, false)
	await _frames()
	touch.set_auto_sprint(true)

	# --- Look ---
	adapter.look_yaw = 0.0
	adapter.look_pitch = 0.0
	var look0 := Vector2(sz.x * 0.55, sz.y * 0.40)
	_touch(1, look0, true)
	await _frames()
	check(touch.finger_kind(1) == TouchControls.Kind.LOOK, "a right-side touch is a look finger")
	_drag(1, look0 + Vector2(100.0, 0.0), Vector2(100.0, 0.0))
	await _frames()
	check(near(wrapf(adapter.look_yaw, -PI, PI), -100.0 * SENS, 0.0005), "horizontal drag turns the view (yaw=%.4f)" % adapter.look_yaw)
	_drag(1, look0 + Vector2(100.0, 50.0), Vector2(0.0, 50.0))
	await _frames()
	check(near(adapter.look_pitch, -50.0 * SENS, 0.0005), "downward drag looks down (pitch=%.4f)" % adapter.look_pitch)
	touch.set_sensitivity(1.5)
	var yaw_before := adapter.look_yaw
	_drag(1, look0 + Vector2(200.0, 50.0), Vector2(100.0, 0.0))
	await _frames()
	check(near(wrapf(adapter.look_yaw - yaw_before, -PI, PI), -100.0 * SENS * 1.5, 0.0005), "150% sensitivity turns 1.5x")
	touch.assist_scale = 0.5
	yaw_before = adapter.look_yaw
	_drag(1, look0 + Vector2(300.0, 50.0), Vector2(100.0, 0.0))
	await _frames()
	check(near(wrapf(adapter.look_yaw - yaw_before, -PI, PI), -100.0 * SENS * 1.5 * 0.5, 0.0005), "aim assist slowdown scales the look")
	touch.assist_scale = 1.0
	adapter.look_scale = 0.5
	yaw_before = adapter.look_yaw
	_drag(1, look0 + Vector2(400.0, 50.0), Vector2(100.0, 0.0))
	await _frames()
	check(near(wrapf(adapter.look_yaw - yaw_before, -PI, PI), -100.0 * SENS * 1.5 * 0.5, 0.0005), "the look slows down with scope zoom")
	adapter.look_scale = 1.0
	_touch(1, look0, false)
	await _frames()
	touch.set_sensitivity(1.0)

	# --- Finger ownership: move + fire + look + buttons at the same time ---
	var fire_c := touch.button_center("fire")
	_touch(0, start, true)
	await _frames()
	_drag(0, start + Vector2(0.0, -radius), Vector2(0.0, -radius))
	await _frames()
	var fire_presses: int = adapter._presses[Action.FIRE]
	_touch(2, fire_c, true)
	await _frames()
	check(touch.finger_kind(2) == TouchControls.Kind.FIRE, "a FIRE touch is a fire finger")
	check((adapter.touch_held & Held.FIRE) != 0 and (adapter.touch_held & Held.SPRINT) != 0 and adapter.touch_move.y > 0.98, "move and fire work together")
	check(adapter._presses[Action.FIRE] == ((fire_presses + 1) & 0xFF), "a FIRE press is counted once")
	yaw_before = adapter.look_yaw
	_drag(2, fire_c + Vector2(40.0, 0.0), Vector2(40.0, 0.0))
	await _frames()
	check(near(wrapf(adapter.look_yaw - yaw_before, -PI, PI), -40.0 * SENS, 0.0005), "dragging on FIRE turns the camera")
	check((adapter.touch_held & Held.FIRE) != 0, "FIRE stays held while dragging")
	var move_before := adapter.touch_move
	_touch(3, Vector2(sz.x * 0.20, sz.y * 0.40), true)
	await _frames()
	check(touch.finger_kind(3) == TouchControls.Kind.LOOK and adapter.touch_move == move_before, "a second left finger looks; the stick keeps its owner")
	_drag(3, Vector2(sz.x * 0.20 + 10.0, sz.y * 0.40), Vector2(10.0, 0.0))
	await _frames()
	check(touch.finger_count() == 3, "three fingers are tracked at once")
	_touch(3, Vector2(sz.x * 0.20 + 10.0, sz.y * 0.40), false)
	_touch(0, start, false)
	await _frames()
	check(adapter.touch_move == Vector2.ZERO and (adapter.touch_held & Held.SPRINT) == 0 and (adapter.touch_held & Held.FIRE) != 0, "lifting move leaves FIRE held")
	_touch(2, fire_c, false)
	await _frames()
	check((adapter.touch_held & Held.FIRE) == 0 and touch.finger_count() == 0, "lifting FIRE releases the trigger")

	# --- Aim (scope) and crouch toggles ---
	var aim_c := touch.button_center("aim")
	_touch(4, aim_c, true)
	await _frames()
	_touch(4, aim_c, false)
	await _frames()
	check(adapter.aim_held(), "AIM tap turns the scope on")
	_touch(4, aim_c, true)
	await _frames()
	_touch(4, aim_c, false)
	await _frames()
	check(not adapter.aim_held(), "AIM tap again turns the scope off")
	var crouch_c := touch.button_center("crouch")
	_touch(4, crouch_c, true)
	await _frames()
	_touch(4, crouch_c, false)
	await _frames()
	check((adapter.touch_held & Held.CROUCH) != 0, "CROUCH tap crouches")

	# --- Action buttons: one tap, one press, the right action ---
	for pair: Array in [["jump", Action.JUMP], ["reload", Action.RELOAD], ["swap", Action.SWITCH], ["grenade", Action.GRENADE], ["knife", Action.MELEE]]:
		var action: int = int(pair[1])
		var before: int = adapter._presses[action]
		var pc := touch.button_center(str(pair[0]))
		_touch(5, pc, true)
		await _frames()
		_touch(5, pc, false)
		await _frames()
		check(adapter._presses[action] == ((before + 1) & 0xFF), "%s tap sends one press" % pair[0])
	var jump_c := touch.button_center("jump")
	var jump_r := touch.button_radius_px("jump")
	var jump_before: int = adapter._presses[Action.JUMP]
	_touch(5, jump_c + Vector2(jump_r * 1.10, 0.0), true)
	await _frames()
	_touch(5, jump_c + Vector2(jump_r * 1.10, 0.0), false)
	await _frames()
	check(adapter._presses[Action.JUMP] == ((jump_before + 1) & 0xFF), "a button accepts a touch just outside its circle")
	_touch(6, jump_c + Vector2(jump_r * 1.6, 0.0), true)
	await _frames()
	check(touch.finger_kind(6) == TouchControls.Kind.BUTTON or touch.finger_kind(6) == TouchControls.Kind.LOOK, "a finger well outside the cluster is not a button press")
	_touch(6, jump_c + Vector2(jump_r * 1.6, 0.0), false)
	await _frames()

	# --- Inactive controls, reset, stale lifts ---
	touch.set_active(false)
	_touch(7, fire_c, true)
	await _frames()
	check(touch.finger_count() == 0 and (adapter.touch_held & Held.FIRE) == 0, "inactive controls ignore touches")
	_touch(7, fire_c, false)
	await _frames()
	touch.set_active(true)
	_touch(0, start, true)
	await _frames()
	_drag(0, start + Vector2(0.0, -radius), Vector2(0.0, -radius))
	await _frames()
	_touch(2, fire_c, true)
	await _frames()
	_touch(4, aim_c, true)
	await _frames()
	_touch(4, aim_c, false)
	await _frames()
	touch.reset()
	await _frames()
	check(touch.finger_count() == 0 and adapter.touch_move == Vector2.ZERO and adapter.touch_held == 0, "reset() lets go of everything")
	check(not adapter.aim_held(), "reset() clears the scope toggle")
	_touch(0, start, false)
	_touch(2, fire_c, false)
	await _frames()
	check(touch.finger_count() == 0, "stale lifts are ignored")

	# --- Gyroscope aim (unit): axes, dead zone, sensitivity, zoom, spikes ---
	var gd := GyroAim.delta_angles(Vector3(0.0, 2.0, 0.0), 0.01, 1.0)
	check(near(gd.x, 0.02, 0.001) and near(gd.y, 0.0, 0.0005), "gyro around the up axis turns the view left (yaw=%.4f)" % gd.x)
	gd = GyroAim.delta_angles(Vector3(2.0, 0.0, 0.0), 0.01, 1.0)
	check(near(gd.y, 0.02, 0.001) and near(gd.x, 0.0, 0.0005), "gyro around the right axis looks up (pitch=%.4f)" % gd.y)
	check(GyroAim.delta_angles(Vector3(0.0, 0.01, 0.0), 0.01, 1.0) == Vector2.ZERO, "gyro dead zone ignores sensor drift")
	check(GyroAim.delta_angles(Vector3(0.0, 2.0, 0.0), 0.0, 1.0) == Vector2.ZERO, "no gyro turn without a frame time")
	gd = GyroAim.delta_angles(Vector3(0.0, 2.0, 0.0), 0.01, 2.0)
	check(near(gd.x, 0.04, 0.001), "gyro sensitivity scales the turn")
	gd = GyroAim.delta_angles(Vector3(0.0, 2.0, 0.0), 0.01, 1.0, 0.5)
	check(near(gd.x, 0.01, 0.0005), "gyro slows down with scope zoom")
	gd = GyroAim.delta_angles(Vector3(0.0, 500.0, 0.0), 0.01, 1.0)
	check(near(gd.x, GyroAim.MAX_RATE * 0.01, 0.001), "a gyro spike is clamped (yaw=%.4f)" % gd.x)

	# --- Layout editor ---
	touch.start_editing()
	await _frames()
	check(touch.editing, "edit mode opens")
	var old_pos: Vector2 = touch._buttons[0].pos
	var fc := touch.button_center("fire")
	_touch(8, fc, true)
	await _frames()
	_drag(8, fc + Vector2(-60.0, -40.0), Vector2(-60.0, -40.0))
	await _frames()
	check((touch._buttons[0].pos as Vector2).distance_to(old_pos) > 0.1, "dragging moves the button")
	check(adapter.touch_held == 0 and adapter.touch_move == Vector2.ZERO, "editing never presses a control")
	_touch(8, fc + Vector2(-60.0, -40.0), false)
	await _frames()
	var plus_rect := Rect2()
	var done_rect := Rect2()
	for it: Dictionary in touch._edit_items():
		if str(it.id) == "plus":
			plus_rect = it.rect
		elif str(it.id) == "done":
			done_rect = it.rect
	_touch(8, plus_rect.get_center(), true)
	await _frames()
	_touch(8, plus_rect.get_center(), false)
	await _frames()
	check(near(float(touch._buttons[0].scale), 1.08, 0.001), "the + bar button makes the selected button bigger")
	var saved: Variant = game.touch.get("layout", {})
	check(saved is Dictionary and (saved as Dictionary).has("fire"), "the layout is saved right away")
	var touch2 := TouchControls.new()
	touch2.input = adapter
	layer.add_child(touch2)
	await _frames()
	check(touch2.layout() == touch.layout(), "a new control loads the saved layout")
	touch2.set_active(false)
	_touch(8, done_rect.get_center(), true)
	await _frames()
	_touch(8, done_rect.get_center(), false)
	await _frames()
	check(not touch.editing, "Done closes the editor")
	touch.reset_layout()
	await _frames()
	check(near(float(touch._buttons[0].scale), 1.0, 0.0001) and (touch._buttons[0].pos as Vector2).is_equal_approx(TouchControls.DEFAULT_BUTTONS[0].pos), "reset layout returns the defaults")
	check((game.touch.get("layout", {}) as Dictionary).is_empty(), "reset layout is saved")
	touch2.queue_free()
	touch.queue_free()
	adapter.queue_free()
	layer.queue_free()
	await _frames(2)

	# --- Part B: a real touch match ---
	game.opts["team_size"] = 1
	game.opts["minutes"] = 1
	game.opts["primary"] = 0
	game.opts["difficulty"] = 0
	game.set_match(game.opts)
	change_scene_to_file("res://game/match.tscn")
	await _frames(2)
	var m: Node = current_scene
	for i in 900:
		await process_frame
		if m._started:
			break
	check(m._started and m._touch_mode, "the touch match starts (run with `-- --touch`)")
	if not m._started or not m._touch_mode:
		_finish(game)
		return
	var mt: TouchControls = m.touch
	var mi: InputAdapter = m.input
	for i in 900:
		await physics_frame
		if m.session.phase == MatchPhase.PLAYING:
			break
	await _frames(3)
	check(mt.visible and mt.active, "touch controls are on and active in the match")
	check(m.session.phase == MatchPhase.PLAYING, "the match is playing")
	# Keep the match from ending during the test.
	m.session.phase_ends_tick = m.session.world.tick + 3000
	mi.look_yaw = m.session.local_player().state.yaw

	# Weapon chips: tap the pistol, then the primary; no shot is fired.
	var slot0: Rect2 = m.hud._slot_btns[0].get_global_rect()
	var slot1: Rect2 = m.hud._slot_btns[1].get_global_rect()
	check(m.hud.slot_at(slot1.get_center()) == 1 and m.hud.slot_at(Vector2(sz.x * 0.55, sz.y * 0.40)) == -1, "the HUD weapon chips are hit-tested")
	_touch(0, slot1.get_center(), true)
	await _frames()
	_touch(0, slot1.get_center(), false)
	for i in 40:
		await physics_frame
		if m.session.local_player().state.weapon_slot == 1:
			break
	check(m.session.local_player().state.weapon_slot == 1, "tapping the pistol chip switches to the pistol")
	check((mi.touch_held & Held.FIRE) == 0 and mi._presses[Action.FIRE] == 0, "tapping a weapon chip never fires")
	_touch(0, slot0.get_center(), true)
	await _frames()
	_touch(0, slot0.get_center(), false)
	for i in 90:
		await physics_frame
		if m.session.local_player().state.weapon_slot == 0:
			break
	check(m.session.local_player().state.weapon_slot == 0, "tapping the primary chip switches back")
	for i in 90:
		await physics_frame
		if m.session.local_player().state.switch_ticks == 0:
			break

	# FIRE: one press at touch-down, the trigger holds, rounds leave the magazine.
	var fire_pos := mt.button_center("fire")
	var mag_before: int = m.session.local_player().state.mag[0]
	_touch(1, fire_pos, true)
	for i in 20:
		await physics_frame
	check((mi.touch_held & Held.FIRE) != 0, "holding FIRE holds the trigger")
	check(m.session.local_player().state.mag[0] < mag_before, "held FIRE shoots (mag %d -> %d)" % [mag_before, m.session.local_player().state.mag[0]])
	_touch(1, fire_pos, false)
	await _frames()
	check((mi.touch_held & Held.FIRE) == 0, "lifting FIRE releases the trigger")
	check(not m.view.scope_overlay_visible(), "no scope without AIM")

	# AIM: toggle the scope, the view zooms, the crosshair becomes the scope.
	var aim_pos := mt.button_center("aim")
	_touch(2, aim_pos, true)
	await _frames()
	_touch(2, aim_pos, false)
	await _frames()
	check(mi.aim_held(), "AIM scopes in the match")
	var t0 := Time.get_ticks_msec()
	while m.view.scope_amount < 0.6 and Time.get_ticks_msec() - t0 < 2500:
		await process_frame
	check(m.view.scope_amount >= 0.6 and m.hud._crosshair.visible == (not m.hud._scope.visible), "the scope zoom engages (amount=%.2f)" % m.view.scope_amount)
	_touch(2, aim_pos, true)
	await _frames()
	_touch(2, aim_pos, false)
	await _frames()
	check(not mi.aim_held(), "AIM again unscopes")

	# The pause button belongs to the HUD: the touch layer lets it through.
	var pause_c: Vector2 = m.hud._pause_btn.get_global_rect().get_center()
	check(m.hud.touch_blocks(pause_c) and not m.hud.touch_blocks(fire_pos), "only the pause button is passed to the HUD")
	_touch(3, pause_c, true)
	await _frames()
	_touch(3, pause_c, false)
	await _frames(3)
	check(m._paused and m.hud._pause.visible and not mt.active, "tapping pause pauses the match and turns touch play off")
	check(m.hud._touch_box.visible, "the pause panel shows the touch settings")
	var s0: float = mt.sensitivity()
	m.hud._change_sens(1)
	check(near(mt.sensitivity(), s0 + 0.01, 0.001), "the pause panel raises the sensitivity by 1%")
	m.hud._change_sens(-1)
	check(near(mt.sensitivity(), s0, 0.001), "the pause panel lowers it back")
	m.hud._auto_btn.pressed.emit()
	check(not mt.auto_sprint() and m.hud._auto_btn.text.contains(game.t("TOUCH_OFF")), "the pause panel toggles auto sprint")
	m.hud._auto_btn.pressed.emit()
	check(mt.auto_sprint(), "auto sprint is back on")
	m.hud._assist_btn.pressed.emit()
	check(not mt.aim_assist(), "the pause panel toggles aim assist")
	m.hud._assist_btn.pressed.emit()
	check(mt.aim_assist(), "aim assist is back on")
	# Gyroscope aim: off by default, toggled and saved from the pause panel.
	check(not mt.gyro(), "gyro aim is off by default")
	m.hud._gyro_btn.pressed.emit()
	await _frames()
	check(mt.gyro() and bool(game.touch.get("gyro", false)) and m.hud._gyro_btn.text.contains(game.t("TOUCH_ON")), "the pause panel turns gyro aim on and saves it")
	var gs0: float = mt.gyro_sensitivity()
	m.hud._change_gyro_sens(1)
	check(near(mt.gyro_sensitivity(), gs0 + 0.01, 0.001) and near(float(game.touch.get("gyro_sensitivity", 0.0)), gs0 + 0.01, 0.001) and m.hud._gyro_lbl.text.contains("%d%%" % roundi((gs0 + 0.01) * 100.0)), "the pause panel raises gyro sensitivity by 1% and saves it")
	m.hud._change_gyro_sens(-1)
	check(near(mt.gyro_sensitivity(), gs0, 0.001), "gyro sensitivity goes back")
	var probe := TouchControls.new()
	probe.input = mi
	root.add_child(probe)
	await _frames()
	check(probe.gyro() and near(probe.gyro_sensitivity(), gs0, 0.001), "a new control loads the saved gyro option from the device")
	probe.queue_free()
	await _frames()
	var pause_min: Vector2 = m.hud._pause_panel.get_combined_minimum_size()
	check(pause_min.y <= m.hud._root.size.y, "the pause panel fits the screen with the gyro options (%s on %s)" % [str(pause_min), str(m.hud._root.size)])

	# Layout editor from the pause panel: the match stays paused.
	m._on_edit_layout()
	await _frames(2)
	check(mt.editing and not m.hud._pause.visible and paused, "Edit layout opens from pause and keeps the match paused")
	var jump_pos := mt.button_center("jump")
	var jump_old: Vector2 = mt._buttons[2].pos
	_touch(4, jump_pos, true)
	await _frames()
	_drag(4, jump_pos + Vector2(0.0, -50.0), Vector2(0.0, -50.0))
	await _frames()
	_touch(4, jump_pos + Vector2(0.0, -50.0), false)
	await _frames()
	check((mt._buttons[2].pos as Vector2).distance_to(jump_old) > 0.05, "a button can be moved while the match is paused")
	check((mi.touch_held & Held.FIRE) == 0 and mi.touch_move == Vector2.ZERO, "editing in the match never fires or moves")
	var done_r := Rect2()
	for it: Dictionary in mt._edit_items():
		if str(it.id) == "done":
			done_r = it.rect
	_touch(4, done_r.get_center(), true)
	await _frames()
	_touch(4, done_r.get_center(), false)
	await _frames(2)
	check(not mt.editing and m.hud._pause.visible and m.hud._touch_box.visible, "Done returns to the pause panel")
	mt.reset_layout()
	await _frames()

	m._set_paused(false)
	await _frames(3)
	check(not m._paused and mt.active and not paused, "Resume turns the touch controls back on")

	# Gyroscope aiming in play: the sensor turns the view only while the option is on.
	check(bool(game.touch.get("gyro", false)) and mt.gyro(), "gyro aim is still on after resume")
	m.gyro.override_rate = Vector3(0.0, 2.0, 0.0)
	mi.look_yaw = m.session.local_player().state.yaw
	mi.look_pitch = 0.0
	var yaw_before_g := mi.look_yaw
	for i in 8:
		await process_frame
	var dyaw := wrapf(mi.look_yaw - yaw_before_g, -PI, PI)
	check(m.session.local_player().state.alive, "the player is alive during the gyro check")
	check(dyaw > 0.0005 and absf(mi.look_pitch) < 0.0005, "gyro on: turning the phone sideways turns the view (dyaw=%.4f)" % dyaw)
	mi.look_pitch = 0.0
	m.gyro.override_rate = Vector3(2.0, 0.0, 0.0)
	for i in 8:
		await process_frame
	check(mi.look_pitch > 0.0005, "gyro on: tilting the phone forward looks up (dpitch=%.4f)" % mi.look_pitch)
	m.gyro.override_rate = Vector3(0.0, 0.0, 0.0)
	await _frames()
	var yaw_still := mi.look_yaw
	var pitch_still := mi.look_pitch
	for i in 4:
		await process_frame
	check(near(wrapf(mi.look_yaw - yaw_still, -PI, PI), 0.0, 0.0001) and near(mi.look_pitch - pitch_still, 0.0, 0.0001), "still phone: the view stays still")
	m.gyro.override_rate = Vector3(0.0, 2.0, 0.0)
	mt.set_gyro(false)
	await _frames()
	yaw_still = mi.look_yaw
	for i in 8:
		await process_frame
	check(near(wrapf(mi.look_yaw - yaw_still, -PI, PI), 0.0, 0.0001), "gyro off: the sensor does not turn the view")
	mt.set_gyro(true)
	m._set_paused(true)
	await _frames()
	yaw_still = mi.look_yaw
	for i in 4:
		await process_frame
	check(near(wrapf(mi.look_yaw - yaw_still, -PI, PI), 0.0, 0.0001), "paused: the gyro does not turn the view")
	m._set_paused(false)
	await _frames()
	m.gyro.override_rate = null

	_finish(game)


func _finish(game: Node) -> void:
	# Leave the device settings at their defaults.
	game.touch = game.TOUCH_DEFAULTS.duplicate(true)
	game.save()
	print("TOUCH_CHECK %s (%d passed, %d failed)" % ["PASS" if _fail == 0 else "FAIL", _ok, _fail])
	quit(0 if _fail == 0 else 1)
