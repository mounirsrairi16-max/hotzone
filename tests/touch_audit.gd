extends SceneTree
## Touch-control audit against Call of Duty: Mobile (advanced mode).
## The reference level comes from CODM's advanced controls: sensitivity sliders
## 1-300 in 1-point steps, separate camera / ADS / firing sensitivity, a 180
## degree flick in one thumb swipe, floating or fixed joystick with a dead zone
## and auto sprint, two fire buttons that turn the camera while firing, ADS
## tap or hold, gyroscope (always / scope-only, invert axes), aim assist
## (slowdown + magnetism, blocked by walls), custom layout (move, resize,
## opacity), left-handed mode, and six or more fingers at once.
## Part A drives TouchControls and InputAdapter directly; Part B runs a real
## touch match (`-- --touch`) and checks the same features in play. All input
## is real InputEventScreenTouch / InputEventScreenDrag through the viewport.
## Usage: godot --headless --path projects/hotzone -s res://tests/touch_audit.gd -- --touch

const Action := PlayerCommand.Action
const Held := PlayerCommand.Held
const K := TouchControls.LOOK_RADIANS_PER_PIXEL
const ROTATE_180 := PI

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


## A measured value for the audit report.
func note(text: String) -> void:
	print("AUDIT  ", text)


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


## Geometry problems for a screen size: off-screen buttons, buttons on the
## wrong side (fire_l is the second fire button, on the other side), FIRE not
## the largest, overlaps. Mirrors the layout when `lefty` is true.
func _layout_problem(bs: Array, sz: Vector2, lefty: bool) -> String:
	var h := sz.y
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
	note("viewport %dx%d (16:9, like a 720p phone)" % [int(sz.x), int(sz.y)])
	check(near(sz.x / sz.y, 16.0 / 9.0, 0.01), "test viewport is 16:9 (%s)" % str(sz))

	# ================= A1: input latency =================
	var fc := touch.button_center("fire")
	var p0: int = adapter._presses[Action.FIRE]
	_touch(0, fc, true)
	# No frame is waited: the trigger must already be held now.
	check((adapter.touch_held & Held.FIRE) != 0, "A1 the trigger is held in the same frame as the touch-down (0-frame latency)")
	check(adapter._presses[Action.FIRE] == ((p0 + 1) & 0xFF), "A1 the shot press is counted at touch-down")
	_touch(0, fc, false)
	check((adapter.touch_held & Held.FIRE) == 0, "A1 lifting the finger releases the trigger immediately")
	await _frames()
	note("latency: touch event -> trigger state in the same input call (0 frames)")

	# ================= A2: sensitivity range and granularity =================
	check(TouchControls.MIN_SENS <= 0.2 and TouchControls.MAX_SENS >= 3.0, "A2 sensitivity covers at least 20%%-300%% (CODM sliders span 1-300)")
	check(near(TouchControls.SENS_STEP, 0.01, 0.0001), "A2 sensitivity step is 1%% (CODM: 1 point)")
	var steps := roundi((TouchControls.MAX_SENS - TouchControls.MIN_SENS) / TouchControls.SENS_STEP) + 1
	check(steps >= 281, "A2 %d sensitivity steps (CODM: 300)" % steps)
	note("sensitivity: %d steps, %d%% x %d%% (CODM: 1-300, 1-point steps)" % [steps, roundi(TouchControls.MIN_SENS * 100.0), roundi(TouchControls.MAX_SENS * 100.0)])
	touch.set_sensitivity(1.0)
	touch.bump_sensitivity(1)
	check(near(touch.sensitivity(), 1.01, 0.0001), "A2 one + press raises sensitivity by exactly 1%")
	touch.set_sensitivity(99.0)
	check(near(touch.sensitivity(), TouchControls.MAX_SENS, 0.0001), "A2 sensitivity clamps at 300%")
	touch.set_sensitivity(0.0)
	check(near(touch.sensitivity(), TouchControls.MIN_SENS, 0.0001), "A2 sensitivity clamps at 20%")
	touch.set_sensitivity(1.0)
	check(near(TouchControls.SENS_STEP, 0.01, 0.0001) and near(GyroAim.SENS_STEP, 0.01, 0.0001) and GyroAim.MIN_SENS <= 0.1 and GyroAim.MAX_SENS >= 3.0, "A2 gyro sensitivity is 10%%-300% in 1%% steps")

	# ================= A3: look precision =================
	adapter.look_yaw = 0.0
	adapter.look_pitch = 0.0
	var look_at := Vector2(sz.x * 0.60, sz.y * 0.42)
	_touch(1, look_at, true)
	await _frames()
	check(touch.finger_kind(1) == TouchControls.Kind.LOOK, "A3 a right-side touch is a look finger")
	_drag(1, look_at + Vector2(1.0, 0.0), Vector2(1.0, 0.0))
	await _frames()
	check(near(wrapf(adapter.look_yaw, -PI, PI), -K, 0.00005), "A3 a 1-pixel drag turns exactly one look step (%.5f rad)" % K)
	var before := adapter.look_yaw
	_drag(1, look_at + Vector2(101.0, 0.0), Vector2(100.0, 0.0))
	await _frames()
	check(near(wrapf(adapter.look_yaw - before, -PI, PI), -100.0 * K, 0.0005), "A3 100 px turns %.2f degrees (pixels x %.4f rad)" % [rad_to_deg(100.0 * K), K])
	_drag(1, look_at + Vector2(101.0, 50.0), Vector2(0.0, 50.0))
	await _frames()
	check(near(adapter.look_pitch, -50.0 * K, 0.0005), "A3 50 px down turns %.2f degrees down" % rad_to_deg(50.0 * K))
	_touch(1, look_at + Vector2(101.0, 50.0), false)
	await _frames()
	note("look: %.4f rad per pixel at 100%% (%.2f degrees per 100 px), linear and pixel-exact" % [K, rad_to_deg(100.0 * K)])
	# Same 100 px split into ten drags with frames between: same total turn.
	adapter.look_yaw = 0.0
	_touch(1, look_at, true)
	await _frames()
	for i in 10:
		_drag(1, look_at + Vector2(float(i + 1) * 10.0, 0.0), Vector2(10.0, 0.0))
		await _frames()
	check(near(wrapf(adapter.look_yaw, -PI, PI), -100.0 * K, 0.0005), "A3 ten 10-px drags with frames between equal one 100-px drag (frame-rate independent)")
	_touch(1, look_at + Vector2(100.0, 0.0), false)
	await _frames()
	# Pitch hard limit.
	adapter.look_pitch = 0.0
	_touch(1, look_at, true)
	await _frames()
	_drag(1, look_at + Vector2(0.0, 5000.0), Vector2(0.0, 5000.0))
	await _frames()
	check(near(adapter.look_pitch, -PlayerCommand.PITCH_LIMIT, 0.0005), "A3 pitch has a hard limit (%.1f degrees)" % rad_to_deg(PlayerCommand.PITCH_LIMIT))
	_touch(1, look_at + Vector2(0.0, 5000.0), false)
	adapter.look_pitch = 0.0
	await _frames()

	# ================= A4: 180-degree flick in one swipe =================
	for size: Vector2 in [Vector2(1280, 720), Vector2(1600, 720), Vector2(2400, 1080)]:
		var span: float = size.x * (1.0 - TouchControls.MOVE_ZONE)
		var deg := rad_to_deg(span * K)
		note("full swipe across the look side at 100%% on %dx%d: %.1f degrees" % [int(size.x), int(size.y), deg])
		check(deg >= 180.0, "A4 100%% turns >= 180 degrees in one full swipe on %dx%d (%.1f deg)" % [int(size.x), int(size.y), deg])
	var max_deg := rad_to_deg(sz.x * (1.0 - TouchControls.MOVE_ZONE) * K * TouchControls.MAX_SENS)
	check(max_deg >= 540.0, "A4 300%% turns %.0f degrees in one swipe on 16:9" % max_deg)
	var min_deg := rad_to_deg(sz.x * (1.0 - TouchControls.MOVE_ZONE) * K * TouchControls.MIN_SENS)
	check(min_deg <= 45.0, "A4 20%% turns %.1f degrees in one swipe (fine aim)" % min_deg)
	# A real swipe: touch-down at the left edge of the look side, drag to the right edge.
	adapter.look_yaw = 0.0
	var fx0 := sz.x * TouchControls.MOVE_ZONE + 2.0
	var fx1 := sz.x - 2.0
	_touch(2, Vector2(fx0, sz.y * 0.50), true)
	await _frames()
	check(touch.finger_kind(2) == TouchControls.Kind.LOOK, "A4 a touch at the left edge of the look side is a look finger")
	_drag(2, Vector2(fx1, sz.y * 0.50), Vector2(fx1 - fx0, 0.0))
	await _frames()
	check(touch.finger_kind(2) == TouchControls.Kind.LOOK and (adapter.touch_held & Held.FIRE) == 0, "A4 dragging across the button cluster keeps the look role and never fires")
	var applied := adapter.look_yaw
	_touch(2, Vector2(fx1, sz.y * 0.50), false)
	await _frames()
	var swipe_px := fx1 - fx0
	var swipe_rad := swipe_px * K
	note("measured real full-width swipe on 1280x720 at 100%%: %.1f degrees" % rad_to_deg(swipe_rad))
	check(swipe_rad >= ROTATE_180, "A4 the real full-width swipe covers %.1f degrees (>= 180)" % rad_to_deg(swipe_rad))
	check(near(applied, fposmod(-swipe_rad, TAU), 0.0005), "A4 the game applied the full swipe turn (yaw %.4f rad, want %.4f)" % [applied, fposmod(-swipe_rad, TAU)])

	# ================= A5: joystick resolution =================
	var radius := touch.joystick_radius_px()
	check(near(radius, TouchControls.JOYSTICK_RADIUS_H * h, 0.01), "A5 stick radius is %.0f px on 720p (17%% of screen height)" % radius)
	note("joystick: radius %.0f px on 720p, dead zone %d%% of travel, linear response to full speed" % [radius, roundi(TouchControls.DEADZONE * 100.0)])
	var start := Vector2(sz.x * 0.18, sz.y * 0.72)
	_touch(3, start, true)
	check(touch.finger_kind(3) == TouchControls.Kind.MOVE, "A5 a touch on the stick side starts the joystick")
	await _frames()
	var d0 := radius * (TouchControls.DEADZONE - 0.01)
	_drag(3, start + Vector2(0.0, -d0), Vector2.ZERO)
	check(adapter.touch_move == Vector2.ZERO, "A5 a push just inside the 12% dead zone gives no movement")
	var prev := -1.0
	var monotonic := true
	var step_min := INF
	for i in range(13, 101):
		var off := radius * float(i) / 100.0
		_drag(3, start + Vector2(0.0, -off), Vector2.ZERO)
		var y: float = adapter.touch_move.y
		if y <= prev:
			monotonic = false
		if i > 13:
			step_min = minf(step_min, y - prev)
		prev = y
	check(monotonic, "A5 every 1% more stick travel gives more speed (monotonic, no flat spots)")
	check(near(prev, 1.0, 0.001), "A5 a full push reaches exactly full speed (1.0)")
	var expect_step := 0.01 / (1.0 - TouchControls.DEADZONE)
	check(near(step_min, expect_step, 0.0015), "A5 1%% stick travel changes speed by %.4f (measured %.4f)" % [expect_step, step_min])
	check((adapter.touch_held & Held.SPRINT) != 0, "A5 a full forward push sprints (auto sprint)")
	_drag(3, start + Vector2(radius * 0.8, -radius * 0.6), Vector2.ZERO)
	check(adapter.touch_move.x > 0.0 and adapter.touch_move.length() <= 1.0001, "A5 a diagonal push stays inside the unit circle (no speed boost)")
	_touch(3, start + Vector2(radius * 0.8, -radius * 0.6), false)
	await _frames()
	check(adapter.touch_move == Vector2.ZERO and (adapter.touch_held & Held.SPRINT) == 0, "A5 lifting the thumb stops movement and sprint")

	# ================= A6: fixed joystick =================
	touch.set_fixed_stick(true)
	check(touch.fixed_stick() and bool(game.touch.get("fixed_stick", false)), "A6 fixed joystick turns on and is saved")
	var base := touch.stick_hint()
	var fixed_start := Vector2(sz.x * 0.10, sz.y * 0.80)
	_touch(4, fixed_start, true)
	check(touch.finger_kind(4) == TouchControls.Kind.MOVE, "A6 fixed stick: a touch on the stick side starts the stick")
	check(adapter.touch_move == Vector2.ZERO, "A6 fixed stick: touching away from the base does not jerk the character")
	check((touch._fingers[4].origin as Vector2).is_equal_approx(base), "A6 fixed stick: the base stays at the hint (%.0f, %.0f)" % [base.x, base.y])
	_drag(4, fixed_start + Vector2(0.0, -radius * 0.5), Vector2.ZERO)
	check(near(adapter.touch_move.y, (0.5 - TouchControls.DEADZONE) / (1.0 - TouchControls.DEADZONE), 0.01), "A6 fixed stick: a half-radius drag gives half speed (%.3f)" % adapter.touch_move.y)
	_drag(4, fixed_start + Vector2(0.0, -radius * 1.5), Vector2.ZERO)
	check(near(adapter.touch_move.y, 1.0, 0.001), "A6 fixed stick: a drag past the radius clamps to full speed")
	_touch(4, fixed_start + Vector2(0.0, -radius * 1.5), false)
	touch.set_fixed_stick(false)
	await _frames()

	# ================= A7: ADS and firing sensitivity =================
	touch.set_ads_sensitivity(2.0)
	touch.set_fire_sensitivity(0.5)
	check(near(touch.ads_sensitivity(), 2.0, 0.0001) and near(touch.fire_sensitivity(), 0.5, 0.0001), "A7 ADS sensitivity 200% and firing sensitivity 50% are set")
	adapter.look_yaw = 0.0
	var look_p := Vector2(sz.x * 0.60, sz.y * 0.42)
	_touch(5, look_p, true)
	await _frames()
	_drag(5, look_p + Vector2(100.0, 0.0), Vector2(100.0, 0.0))
	check(near(wrapf(adapter.look_yaw, -PI, PI), -100.0 * K, 0.0005), "A7 hip fire look uses the standard sensitivity (100 px -> %.4f rad)" % (100.0 * K))
	adapter.look_yaw = 0.0
	var aim_c := touch.button_center("aim")
	_touch(6, aim_c, true)
	_touch(6, aim_c, false)
	check(adapter.aim_held(), "A7 AIM tap turns the scope on (tap mode is the default)")
	_drag(5, look_p + Vector2(200.0, 0.0), Vector2(100.0, 0.0))
	check(near(wrapf(adapter.look_yaw, -PI, PI), -100.0 * K * 2.0, 0.0005), "A7 ADS 200%%: the same 100 px drag turns twice as far (-%.4f rad)" % (100.0 * K * 2.0))
	var fl_c := touch.button_center("fire_l")
	_touch(7, fl_c, true)
	check((adapter.touch_held & Held.FIRE) != 0, "A7 the left fire button holds the trigger")
	adapter.look_yaw = 0.0
	_drag(5, look_p + Vector2(300.0, 0.0), Vector2(100.0, 0.0))
	check(near(wrapf(adapter.look_yaw, -PI, PI), -100.0 * K * 2.0 * 0.5, 0.0005), "A7 ADS 200%% + firing 50%%: 100 px -> %.4f rad" % (100.0 * K))
	_touch(7, fl_c, false)
	adapter.look_yaw = 0.0
	_drag(5, look_p + Vector2(400.0, 0.0), Vector2(100.0, 0.0))
	check(near(wrapf(adapter.look_yaw, -PI, PI), -100.0 * K * 2.0, 0.0005), "A7 lifting the trigger restores the ADS-only sensitivity")
	_touch(6, aim_c, true)
	_touch(6, aim_c, false)
	_touch(5, look_p + Vector2(400.0, 0.0), false)
	await _frames()
	check(not adapter.aim_held(), "A7 a second AIM tap turns the scope off")
	touch.set_ads_sensitivity(1.0)
	touch.set_fire_sensitivity(1.0)
	note("sensitivity multipliers: ADS 20%-300%, firing 20%-300% (CODM: separate camera, ADS and firing sliders)")

	# ================= A8: hold to aim =================
	touch.set_ads_hold(true)
	check(touch.ads_hold(), "A8 hold-to-aim turns on")
	_touch(8, aim_c, true)
	check(adapter.aim_held(), "A8 hold-to-aim: the scope is on while the AIM finger is down")
	_touch(8, aim_c, false)
	check(not adapter.aim_held(), "A8 hold-to-aim: lifting the finger turns the scope off")
	touch.set_ads_hold(false)
	_touch(8, aim_c, true)
	_touch(8, aim_c, false)
	check(adapter.aim_held(), "A8 tap-to-aim is back when the option is turned off")
	_touch(8, aim_c, true)
	_touch(8, aim_c, false)
	check(not adapter.aim_held(), "A8 the second tap turns the scope off again")

	# ================= A9: six fingers at once =================
	touch.reset()
	await _frames()
	adapter.look_yaw = 0.0
	var jump_c := touch.button_center("jump")
	var reload_c := touch.button_center("reload")
	var jump0: int = adapter._presses[Action.JUMP]
	var reload0: int = adapter._presses[Action.RELOAD]
	var firep: int = adapter._presses[Action.FIRE]
	_touch(0, start, true)
	_drag(0, start + Vector2(0.0, -radius), Vector2.ZERO)
	_touch(1, look_p, true)
	_touch(2, fc, true)
	_touch(3, fl_c, true)
	_touch(4, jump_c, true)
	_touch(5, reload_c, true)
	check(touch.finger_count() == 6, "A9 six fingers are tracked at once")
	check(adapter.touch_move.y > 0.99 and (adapter.touch_held & Held.SPRINT) != 0, "A9 finger on the stick moves forward and sprints")
	check((adapter.touch_held & Held.FIRE) != 0 and touch.finger_kind(2) == TouchControls.Kind.FIRE and touch.finger_kind(3) == TouchControls.Kind.FIRE, "A9 both fire buttons fire together")
	check(adapter._presses[Action.FIRE] == ((firep + 2) & 0xFF), "A9 each fire finger sends exactly one shot press on its touch-down")
	check(adapter._presses[Action.JUMP] == ((jump0 + 1) & 0xFF) and adapter._presses[Action.RELOAD] == ((reload0 + 1) & 0xFF), "A9 jump and reload each fire once from their own finger")
	_drag(1, look_p + Vector2(50.0, 0.0), Vector2(50.0, 0.0))
	check(near(wrapf(adapter.look_yaw, -PI, PI), -50.0 * K, 0.0005), "A9 the look finger turns the view while all other fingers act")
	# Slide the look finger across the right FIRE button: it keeps its look role.
	_drag(1, fc, fc - (look_p + Vector2(50.0, 0.0)))
	check(touch.finger_kind(1) == TouchControls.Kind.LOOK and adapter._presses[Action.FIRE] == ((firep + 2) & 0xFF), "A9 sliding a look finger over a button never presses it")
	# Slide a fire finger off its button: it keeps firing until it lifts.
	_drag(2, fc + Vector2(-200.0, -100.0), Vector2(-200.0, -100.0))
	check((adapter.touch_held & Held.FIRE) != 0 and touch.finger_kind(2) == TouchControls.Kind.FIRE, "A9 sliding a fire finger off its button keeps firing")
	# Lift one fire finger: the other still holds the trigger.
	_touch(2, fc + Vector2(-200.0, -100.0), false)
	check((adapter.touch_held & Held.FIRE) != 0, "A9 lifting one fire finger keeps firing while the other fire finger is down")
	_touch(3, fl_c, false)
	check((adapter.touch_held & Held.FIRE) == 0, "A9 lifting the last fire finger releases the trigger")
	_touch(0, start + Vector2(0.0, -radius), false)
	_touch(1, fc, false)
	_touch(4, jump_c, false)
	_touch(5, reload_c, false)
	await _frames()
	check(touch.finger_count() == 0 and adapter.touch_move == Vector2.ZERO and adapter.touch_held == 0, "A9 lifting every finger clears all controls")
	note("multi-touch: six fingers at once, one role per finger from touch-down to lift-off")

	# ================= A10: left-handed mode =================
	touch.set_left_handed(true)
	await _frames()
	check(touch.left_handed() and bool(game.touch.get("left_handed", false)), "A10 left-handed mode turns on and is saved")
	var hint_l := touch.stick_hint()
	check(near(hint_l.x, sz.x - 0.30 * h, 0.5), "A10 the stick hint moves to the right side (x=%.0f)" % hint_l.x)
	var fire_lh := touch.button_center("fire")
	check(fire_lh.x < sz.x * 0.45, "A10 FIRE moves to the left side (x=%.0f)" % fire_lh.x)
	check(touch.button_center("aim").x < sz.x * 0.45, "A10 AIM moves to the left side next to FIRE")
	check(touch.button_center("fire_l").x > sz.x * 0.55, "A10 the second fire button moves to the right side")
	for size: Vector2 in [Vector2(1280, 720), Vector2(1600, 720), Vector2(2400, 1080), Vector2(1280, 768)]:
		var pr := _layout_problem(touch._buttons, size, false)
		check(pr.is_empty(), "A10 right-handed layout fits %s: %s" % [str(size), pr])
		var pl := _layout_problem(touch._buttons, size, true)
		check(pl.is_empty(), "A10 left-handed layout fits %s: %s" % [str(size), pl])
	_touch(0, Vector2(sz.x * 0.90, sz.y * 0.85), true)
	check(touch.finger_kind(0) == TouchControls.Kind.MOVE, "A10 left-handed: a right-side touch starts the stick")
	_drag(0, Vector2(sz.x * 0.90, sz.y * 0.85 - radius), Vector2.ZERO)
	check(adapter.touch_move.y > 0.99, "A10 left-handed: pushing the right stick forward moves forward")
	_touch(0, Vector2(sz.x * 0.90, sz.y * 0.85 - radius), false)
	adapter.look_yaw = 0.0
	_touch(1, Vector2(sz.x * 0.40, sz.y * 0.30), true)
	check(touch.finger_kind(1) == TouchControls.Kind.LOOK, "A10 left-handed: a left-side touch looks around")
	_drag(1, Vector2(sz.x * 0.40 + 50.0, sz.y * 0.30), Vector2(50.0, 0.0))
	check(near(wrapf(adapter.look_yaw, -PI, PI), -50.0 * K, 0.0005), "A10 left-handed: the left side turns the view")
	_touch(1, Vector2(sz.x * 0.40 + 50.0, sz.y * 0.30), false)
	_touch(2, fire_lh, true)
	check((adapter.touch_held & Held.FIRE) != 0, "A10 left-handed: the mirrored FIRE button fires")
	_touch(2, fire_lh, false)
	await _frames()
	touch.set_left_handed(false)
	await _frames()
	check(near(touch.stick_hint().x, 0.30 * h, 0.5) and touch.button_center("fire").x > sz.x * 0.65, "A10 leaving left-handed mode restores the right-handed layout")

	# ================= A11: sizes, layout editor, opacity, saving =================
	touch.reset_layout()
	await _frames()
	var fire_d := touch.button_radius_px("fire") * 2.0
	var small_d := touch.button_radius_px("knife") * 2.0
	note("buttons on 720p: FIRE diameter %.0f px (touch area %.0f px with 16%% slop), smallest button %.0f px, resize 0.75x-1.6x" % [fire_d, fire_d * TouchControls.HIT_SLOP, small_d])
	check(fire_d >= 120.0, "A11 FIRE is at least 120 px across on 720p (%.0f px)" % fire_d)
	check(small_d >= 66.0, "A11 the smallest button is at least 66 px across on 720p (%.0f px)" % small_d)
	check(near(TouchControls.HIT_SLOP, 1.16, 0.001), "A11 buttons accept a touch 16% outside the drawn circle")
	touch.start_editing()
	await _frames()
	check(touch.editing, "A11 the layout editor opens")
	var minus_rect := Rect2()
	var plus_rect := Rect2()
	var op_minus := Rect2()
	var op_plus := Rect2()
	var done_r := Rect2()
	var op_found := false
	var items := touch._edit_items()
	for it: Dictionary in items:
		match str(it.id):
			"minus":
				minus_rect = it.rect
			"plus":
				plus_rect = it.rect
			"op_minus":
				op_minus = it.rect
			"op_plus":
				op_plus = it.rect
			"op_label":
				op_found = true
			"done":
				done_r = it.rect
	check(items.size() == 7 and op_found, "A11 the editor bar has resize, reset, done and opacity controls (%d items)" % items.size())
	check(Rect2(Vector2.ZERO, sz).encloses(op_plus) and not op_plus.intersects(done_r), "A11 the opacity row is on screen and clear of the first row")
	var fire_c0 := touch.button_center("fire")
	_touch(9, fire_c0, true)
	await _frames()
	_touch(9, fire_c0, false)
	await _frames()
	check(touch._selected == "fire", "A11 tapping FIRE selects it")
	for i in 12:
		_touch(9, plus_rect.get_center(), true)
		_touch(9, plus_rect.get_center(), false)
	check(near(float(touch._buttons[0].scale), TouchControls.MAX_SCALE, 0.001), "A11 + stops at 1.6x (FIRE diameter %.0f px)" % (touch.button_radius_px("fire") * 2.0))
	var big_d := touch.button_radius_px("fire") * 2.0
	for i in 20:
		_touch(9, minus_rect.get_center(), true)
		_touch(9, minus_rect.get_center(), false)
	check(near(float(touch._buttons[0].scale), TouchControls.MIN_SCALE, 0.001), "A11 - stops at 0.75x (FIRE diameter %.0f px)" % (touch.button_radius_px("fire") * 2.0))
	check(big_d >= 200.0, "A11 a resized FIRE reaches at least 200 px across on 720p (%.0f px)" % big_d)
	var op0: float = touch.opacity()
	_touch(9, op_minus.get_center(), true)
	_touch(9, op_minus.get_center(), false)
	check(near(touch.opacity(), op0 - 0.05, 0.001) and near(float(game.touch.get("opacity", 0.0)), op0 - 0.05, 0.001), "A11 the editor lowers button opacity by 5% and saves it")
	_touch(9, op_plus.get_center(), true)
	_touch(9, op_plus.get_center(), false)
	check(near(touch.opacity(), op0, 0.001), "A11 the editor raises opacity back")
	for i in 20:
		_touch(9, op_plus.get_center(), true)
		_touch(9, op_plus.get_center(), false)
	check(near(touch.opacity(), TouchControls.OPACITY_MAX, 0.001), "A11 opacity stops at 100%")
	for i in 20:
		_touch(9, op_minus.get_center(), true)
		_touch(9, op_minus.get_center(), false)
	check(near(touch.opacity(), TouchControls.OPACITY_MIN, 0.001), "A11 opacity stops at 40%")
	touch.set_opacity(0.92)
	_touch(9, done_r.get_center(), true)
	_touch(9, done_r.get_center(), false)
	await _frames()
	check(not touch.editing, "A11 Done closes the editor")
	touch.reset_layout()
	await _frames()
	check(near(float(touch._buttons[0].scale), 1.0, 0.0001) and near(touch.opacity(), 0.92, 0.001), "A11 reset layout restores the default sizes")
	# Wide phones: the drag limit follows the real screen shape, and a screen
	# resize pulls every button back on screen.
	touch.apply_layout({"v": 1, "fire_l": [5.0, 0.55, 1.0]})
	check(near(float(touch._buttons[8].pos.x), sz.x / sz.y - TouchControls.BUTTON_MARGIN, 0.001), "A11 on 16:9 a button moves as far left as the edges allow (x=%.3f)" % float(touch._buttons[8].pos.x))
	touch.apply_layout({"v": 1, "fire_l": [1.74, 0.55, 1.0]})
	root.size = Vector2i(1024, 768)
	await _frames(4)
	var aspect_now: float = touch.screen_size().x / touch.screen_size().y
	check(near(aspect_now, 4.0 / 3.0, 0.01), "A11 the viewport can be resized in the test (%s)" % str(touch.screen_size()))
	check(near(float(touch._buttons[8].pos.x), minf(1.74, aspect_now - TouchControls.BUTTON_MARGIN), 0.001), "A11 a screen resize pulls the button back on screen (x=%.3f)" % float(touch._buttons[8].pos.x))
	root.size = Vector2i(1280, 720)
	await _frames(4)
	touch.reset_layout()
	await _frames()
	# Save and load every setting in a new control.
	touch.set_ads_sensitivity(1.75)
	touch.set_fire_sensitivity(0.6)
	touch.set_ads_hold(true)
	touch.set_fixed_stick(true)
	touch.set_left_handed(true)
	touch.set_gyro(true)
	touch.set_gyro_sensitivity(1.5)
	touch.set_gyro_scope_only(true)
	touch.set_gyro_invert_h(true)
	touch.set_gyro_invert_v(true)
	touch.set_opacity(0.7)
	var probe_a := TouchControls.new()
	probe_a.input = adapter
	layer.add_child(probe_a)
	await _frames()
	check(near(probe_a.ads_sensitivity(), 1.75, 0.001) and near(probe_a.fire_sensitivity(), 0.6, 0.001) and probe_a.ads_hold() and probe_a.fixed_stick() and probe_a.left_handed() and probe_a.gyro() and near(probe_a.gyro_sensitivity(), 1.5, 0.001) and probe_a.gyro_scope_only() and probe_a.gyro_invert_h() and probe_a.gyro_invert_v() and near(probe_a.opacity(), 0.7, 0.001), "A11 every new setting is saved on the device and loaded by a new control")
	probe_a.queue_free()
	await _frames()
	game.touch = game.TOUCH_DEFAULTS.duplicate(true)
	game.save()
	touch.refresh_settings()
	touch.reset()
	check(not touch.left_handed() and not touch.ads_hold() and not touch.fixed_stick() and not touch.gyro() and near(touch.opacity(), 0.92, 0.001), "A11 defaults are back after the reset")

	# --- free the part A scene ---
	touch.queue_free()
	adapter.queue_free()
	layer.queue_free()
	await _frames(2)

	# ================= Part B: a real touch match =================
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
	check(m._started and m._touch_mode, "the real touch match starts (run with `-- --touch`)")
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
	check(mt.visible and mt.active and m.session.phase == MatchPhase.PLAYING, "the touch match is playing with the touch controls active")
	m.session.phase_ends_tick = m.session.world.tick + 4000
	mi.look_yaw = m.session.local_player().state.yaw

	# ================= B0: aim assist (real physics world, real weapon) =================
	var me: SimPlayer = m.session.local_player()
	var space: PhysicsDirectSpaceState3D = m.view.get_world_3d().direct_space_state
	var weapon: WeaponData = me.current_weapon()
	var ppos: Vector3 = me.state.position
	var eye_down := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), ppos + Vector3(0.0, 14.0, 0.0))
	var t_air: Vector3 = eye_down.origin + Vector3(0.0, -3.0, 0.0)
	var r0: Vector2 = m.assist.update(0.2, eye_down, weapon, false, {1: t_air}, space)
	check(near(m.assist.slowdown, AimAssist.SLOWDOWN, 0.0001) and r0 == Vector2.ZERO, "B0 aim assist slows the look to %.0f%% on a target in clear sight" % (AimAssist.SLOWDOWN * 100.0))
	note("aim assist: slowdown x%.2f on a target in sight (%.0f%% of normal turn), magnetism %.0f%% while firing (cap %.3f rad/frame), cone %.0f deg, range %.0f m, never through walls" % [AimAssist.SLOWDOWN, AimAssist.SLOWDOWN * 100.0, AimAssist.MAGNETISM * 100.0, AimAssist.MAX_PULL, AimAssist.CONE_DEGREES, AimAssist.RANGE_CAP])
	var eye_side := eye_down.rotated_local(Vector3.UP, deg_to_rad(30.0))
	var r_side: Vector2 = m.assist.update(0.2, eye_side, weapon, false, {1: t_air}, space)
	check(near(m.assist.slowdown, 1.0, 0.0001) and r_side == Vector2.ZERO, "B0 no aim assist on a target 30 degrees off the crosshair")
	var r_far: Vector2 = m.assist.update(0.2, eye_down, weapon, false, {1: eye_down.origin + Vector3(0.0, -65.0, 0.0)}, space)
	check(near(m.assist.slowdown, 1.0, 0.0001) and r_far == Vector2.ZERO, "B0 no aim assist on a target beyond the %.0f m cap" % AimAssist.RANGE_CAP)
	# A wall between: eye below a surface, target above it (the ray crosses the surface).
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(ppos + Vector3(0.0, 40.0, 0.0), ppos - Vector3(0.0, 60.0, 0.0), Sim.LAYER_WORLD))
	check(not hit.is_empty(), "B0 found the ground under the player for the wall test")
	if not hit.is_empty():
		var g: Vector3 = hit.position
		var eye_up := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), g - Vector3(0.0, 3.0, 0.0))
		var r_wall: Vector2 = m.assist.update(0.2, eye_up, weapon, true, {1: eye_up.origin + Vector3(0.0, 6.0, 0.0)}, space)
		check(near(m.assist.slowdown, 1.0, 0.0001) and r_wall == Vector2.ZERO, "B0 a wall between the player and the target stops slowdown and magnetism")
	# Magnetism: a share of the target's angular motion, only while firing.
	var mright := eye_down.basis.x
	m.assist.update(0.2, eye_down, weapon, false, {1: t_air}, space)
	var pull1: Vector2 = m.assist.update(0.02, eye_down, weapon, true, {1: t_air + mright * 0.25}, space)
	check(pull1.length() > 0.003 and pull1.length() <= AimAssist.MAX_PULL + 0.0005, "B0 magnetism while firing follows the target's motion (%.4f rad/frame, cap %.3f)" % [pull1.length(), AimAssist.MAX_PULL])
	var pull2: Vector2 = m.assist.update(0.02, eye_down, weapon, false, {1: t_air + mright * 0.50}, space)
	check(pull2 == Vector2.ZERO, "B0 no magnetism when not firing")
	var pull3: Vector2 = m.assist.update(0.02, eye_down, weapon, true, {1: t_air + mright * 6.0}, space)
	check(pull3.length() <= AimAssist.MAX_PULL + 0.0005, "B0 magnetism per-frame pull is capped (%.4f rad)" % pull3.length())
	m.assist.clear()

	# ================= B1: ADS sensitivity in play =================
	var look_b := Vector2(sz.x * 0.60, sz.y * 0.26)
	mt.set_ads_sensitivity(2.0)
	mt.set_aim_assist(false)
	var aim_pos := mt.button_center("aim")
	_touch(0, aim_pos, true)
	await _frames()
	_touch(0, aim_pos, false)
	check(mi.aim_held(), "B1 AIM tap scopes in the match")
	var t0 := Time.get_ticks_msec()
	while m.view.scope_amount < 0.999 and Time.get_ticks_msec() - t0 < 4000:
		await process_frame
	await _frames(3)
	var scoped_scale: float = mi.look_scale
	check(scoped_scale < 0.8, "B1 the scope zooms the view (look scale %.3f -> zoom %.2fx)" % [scoped_scale, 1.0 / scoped_scale])
	mi.look_yaw = me.state.yaw
	_touch(1, look_b, true)
	await _frames()
	var yb := mi.look_yaw
	_drag(1, look_b + Vector2(100.0, 0.0), Vector2(100.0, 0.0))
	await _frames()
	var ls2: float = mi.look_scale
	_touch(1, look_b + Vector2(100.0, 0.0), false)
	await _frames()
	var got_ads := absf(wrapf(mi.look_yaw - yb, -PI, PI))
	var want_ads := 100.0 * K * 2.0 * ls2
	note("in play while scoped: 100 px turns %.2f degrees at ADS 200%% (zoom %.2fx, look scale %.3f)" % [rad_to_deg(got_ads), 1.0 / ls2, ls2])
	check(near(got_ads, want_ads, 0.0015), "B1 while scoped the ADS multiplier applies on top of the zoom compensation (got %.4f, want %.4f)" % [got_ads, want_ads])
	_touch(0, aim_pos, true)
	await _frames()
	_touch(0, aim_pos, false)
	await _frames(2)
	check(not mi.aim_held(), "B1 AIM tap again leaves the scope")
	mt.set_ads_sensitivity(1.0)
	mt.set_aim_assist(true)
	while m.view.scope_amount > 0.05:
		await process_frame

	# ================= B2: gyroscope scope-only and invert axes in play =================
	check(me.state.alive, "B2 the player is alive for the gyro checks")
	mt.set_gyro(true)
	mt.set_gyro_sensitivity(1.0)
	mt.set_gyro_scope_only(true)
	mt.set_gyro_invert_h(false)
	mt.set_gyro_invert_v(false)
	m.gyro.override_rate = Vector3(0.0, 2.0, 0.0)
	mi.look_yaw = me.state.yaw
	mi.look_pitch = 0.0
	await _frames(2)
	var y1 := mi.look_yaw
	for i in 8:
		await process_frame
	check(near(wrapf(mi.look_yaw - y1, -PI, PI), 0.0, 0.0002), "B2 gyro scope-only: no gyro turn while not aiming")
	_touch(0, aim_pos, true)
	await _frames()
	_touch(0, aim_pos, false)
	check(mi.aim_held(), "B2 AIM on for the gyro checks")
	await _frames(2)
	y1 = mi.look_yaw
	mi.look_pitch = 0.0
	for i in 8:
		await process_frame
	var dy := wrapf(mi.look_yaw - y1, -PI, PI)
	check(dy > 0.0005 and absf(mi.look_pitch) < 0.0005, "B2 gyro while aiming: turning the phone left turns the view left (dyaw=%.4f)" % dy)
	mt.set_gyro_invert_h(true)
	await _frames()
	y1 = mi.look_yaw
	for i in 8:
		await process_frame
	dy = wrapf(mi.look_yaw - y1, -PI, PI)
	check(dy < -0.0005, "B2 invert gyro horizontal: the same tilt turns the other way (dyaw=%.4f)" % dy)
	mt.set_gyro_invert_h(false)
	mt.set_gyro_invert_v(true)
	m.gyro.override_rate = Vector3(2.0, 0.0, 0.0)
	mi.look_pitch = 0.0
	for i in 8:
		await process_frame
	check(mi.look_pitch < -0.0005, "B2 invert gyro vertical: tilting the phone forward looks down (dpitch=%.4f)" % mi.look_pitch)
	mt.set_gyro_invert_v(false)
	_touch(0, aim_pos, true)
	await _frames()
	_touch(0, aim_pos, false)
	check(not mi.aim_held(), "B2 AIM off")
	mt.set_gyro_scope_only(false)
	m.gyro.override_rate = Vector3(0.0, 2.0, 0.0)
	mi.look_pitch = 0.0
	await _frames(2)
	y1 = mi.look_yaw
	for i in 8:
		await process_frame
	dy = wrapf(mi.look_yaw - y1, -PI, PI)
	check(dy > 0.0005, "B2 scope-only off: the gyro turns the view at any time while playing (dyaw=%.4f)" % dy)
	m.gyro.override_rate = Vector3.ZERO
	await _frames(2)
	y1 = mi.look_yaw
	mi.look_pitch = 0.0
	for i in 4:
		await process_frame
	check(near(wrapf(mi.look_yaw - y1, -PI, PI), 0.0, 0.0001) and near(mi.look_pitch, 0.0, 0.0001), "B2 a still phone keeps the view still (no drift)")
	m.gyro.override_rate = null
	mt.set_gyro(false)
	await _frames()

	# ================= B3: pause panel settings (UI) =================
	var pause_c: Vector2 = m.hud._pause_btn.get_global_rect().get_center()
	_touch(2, pause_c, true)
	await _frames()
	_touch(2, pause_c, false)
	await _frames(3)
	check(m._paused and m.hud._pause.visible and m.hud._touch_box.visible and not mt.active, "B3 the pause button opens the pause panel with the touch settings")
	var pause_min: Vector2 = m.hud._pause_panel.get_combined_minimum_size()
	note("pause panel: %dx%d px on a %dx%d screen (fits: %s)" % [int(pause_min.x), int(pause_min.y), int(m.hud._root.size.x), int(m.hud._root.size.y), str(pause_min.y <= m.hud._root.size.y)])
	check(pause_min.y <= m.hud._root.size.y, "B3 the pause panel fits the 720p screen with all options (%s on %s)" % [str(pause_min), str(m.hud._root.size)])
	var ads0: float = mt.ads_sensitivity()
	m.hud._change_ads_sens(1)
	check(near(mt.ads_sensitivity(), ads0 + 0.01, 0.001) and near(float(game.touch.get("ads_sensitivity", 0.0)), ads0 + 0.01, 0.001) and m.hud._ads_lbl.text.contains("%d%%" % roundi((ads0 + 0.01) * 100.0)) and m.hud._ads_lbl.text.begins_with(game.t("TOUCH_ADS_SENS")), "B3 the pause panel raises ADS sensitivity by 1%%, shows it and saves it")
	m.hud._change_ads_sens(-1)
	check(near(mt.ads_sensitivity(), ads0, 0.001), "B3 ADS sensitivity goes back")
	var fs0: float = mt.fire_sensitivity()
	m.hud._change_fire_sens(-1)
	check(near(mt.fire_sensitivity(), fs0 - 0.01, 0.001) and near(float(game.touch.get("fire_sensitivity", 0.0)), fs0 - 0.01, 0.001) and m.hud._fire_lbl.text.contains("%d%%" % roundi((fs0 - 0.01) * 100.0)), "B3 the pause panel lowers firing sensitivity by 1%% and saves it")
	m.hud._change_fire_sens(1)
	check(near(mt.fire_sensitivity(), fs0, 0.001), "B3 firing sensitivity goes back")
	var op0_b: float = mt.opacity()
	m.hud._change_opacity(-1)
	check(near(mt.opacity(), op0_b - 0.05, 0.001) and near(float(game.touch.get("opacity", 0.0)), op0_b - 0.05, 0.001) and m.hud._op_lbl.text.contains("%d%%" % roundi((op0_b - 0.05) * 100.0)), "B3 the pause panel lowers button opacity by 5%% and saves it")
	m.hud._change_opacity(1)
	check(near(mt.opacity(), op0_b, 0.001), "B3 button opacity goes back")
	var toggles := [
		[m.hud._ads_hold_btn, "ads_hold", "ads_hold", "TOUCH_ADS_HOLD"],
		[m.hud._left_btn, "left_handed", "left_handed", "TOUCH_LEFT_HANDED"],
		[m.hud._fixed_btn, "fixed_stick", "fixed_stick", "TOUCH_FIXED_STICK"],
		[m.hud._gyro_scope_btn, "gyro_scope_only", "gyro_scope_only", "TOUCH_GYRO_SCOPE"],
		[m.hud._gyro_inv_h_btn, "gyro_invert_h", "gyro_invert_h", "TOUCH_GYRO_INV_H"],
		[m.hud._gyro_inv_v_btn, "gyro_invert_v", "gyro_invert_v", "TOUCH_GYRO_INV_V"],
	]
	for t: Array in toggles:
		var btn: Button = t[0]
		var getter := str(t[1])
		var key := str(t[2])
		btn.pressed.emit()
		check(bool(mt.call(getter)) and bool(game.touch.get(key, false)) and btn.text.contains(game.t("TOUCH_ON")) and btn.text.begins_with(game.t(str(t[3]))), "B3 the pause panel turns on %s and saves it" % key)
		btn.pressed.emit()
		check(not bool(mt.call(getter)) and not bool(game.touch.get(key, true)) and btn.text.contains(game.t("TOUCH_OFF")), "B3 the pause panel turns off %s" % key)
	# Saved settings come back in a new control.
	mt.set_ads_sensitivity(1.5)
	mt.set_fire_sensitivity(0.8)
	mt.set_ads_hold(true)
	mt.set_fixed_stick(true)
	mt.set_left_handed(true)
	mt.set_gyro(true)
	mt.set_gyro_sensitivity(1.5)
	mt.set_gyro_scope_only(true)
	mt.set_gyro_invert_h(true)
	mt.set_gyro_invert_v(true)
	mt.set_opacity(0.7)
	var probe_b := TouchControls.new()
	probe_b.input = mi
	root.add_child(probe_b)
	await _frames()
	check(near(probe_b.ads_sensitivity(), 1.5, 0.001) and near(probe_b.fire_sensitivity(), 0.8, 0.001) and probe_b.ads_hold() and probe_b.fixed_stick() and probe_b.left_handed() and probe_b.gyro() and near(probe_b.gyro_sensitivity(), 1.5, 0.001) and probe_b.gyro_scope_only() and probe_b.gyro_invert_h() and probe_b.gyro_invert_v() and near(probe_b.opacity(), 0.7, 0.001), "B3 a new control loads every saved option from the device")
	probe_b.queue_free()
	await _frames()
	game.touch = game.TOUCH_DEFAULTS.duplicate(true)
	game.save()
	mt.refresh_settings()
	mt.reset()
	check(not mt.ads_hold() and not mt.left_handed() and not mt.fixed_stick() and not mt.gyro() and not mt.gyro_scope_only() and not mt.gyro_invert_h() and not mt.gyro_invert_v() and near(mt.ads_sensitivity(), 1.0, 0.001) and near(mt.fire_sensitivity(), 1.0, 0.001) and near(mt.opacity(), 0.92, 0.001), "B3 the touch settings are back to their defaults")

	# ================= B4: left-handed layout in play =================
	m._set_paused(false)
	await _frames(3)
	check(not m._paused and mt.active, "B4 Resume turns touch play back on")
	mt.set_left_handed(true)
	await _frames()
	check(mt.button_center("fire").x < sz.x * 0.45 and mt.stick_hint().x > sz.x * 0.5, "B4 left-handed mode mirrors FIRE to the left and the stick hint to the right in the match")
	mt.set_left_handed(false)
	await _frames()
	check(mt.button_center("fire").x > sz.x * 0.65 and mt.stick_hint().x < sz.x * 0.5, "B4 leaving left-handed mode puts FIRE and the stick hint back")

	_finish(game)


func _finish(game: Node) -> void:
	# Leave the device settings at their defaults.
	game.touch = game.TOUCH_DEFAULTS.duplicate(true)
	game.save()
	print("")
	print("TOUCH_AUDIT %s (%d passed, %d failed)" % ["PASS" if _fail == 0 else "FAIL", _ok, _fail])
	quit(0 if _fail == 0 else 1)
