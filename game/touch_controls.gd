class_name TouchControls
extends Control
## Touch controls for the local player (phone, landscape), built to the
## standard of the strongest mobile shooters (Call of Duty: Mobile, advanced
## mode):
## - every finger owns one role from touch-down to lift-off (move, look,
##   fire, button), so actions never steal another finger's control;
## - floating left joystick: any touch on the left side starts the stick
##   under the thumb, with a dead zone, a smooth response curve, and a sprint
##   latch with hysteresis when the stick is pushed forward;
## - the right side looks around; the FIRE button also turns the camera when
##   its finger drags, so one thumb can aim while it fires;
## - the right-hand button cluster is drawn in screen heights (the same shape
##   on 16:9 and 20:9 screens) with vector icons, push-in feedback, and
##   toggles for aim (scope) and crouch;
## - weapon chips in the HUD switch weapons; a tap on a chip never fires;
## - layout editor: every button can be dragged and resized, button opacity
##   is adjustable, saved on the device; sensitivity, ADS sensitivity, firing
##   sensitivity, auto sprint, aim assist, gyroscope options and opacity are
##   saved too;
## - two fire buttons (right thumb and a second one on the other side), both
##   with drag-to-turn;
## - joystick: floating under the thumb or fixed at the hint base; left-handed
##   mode mirrors the buttons and swaps the stick and look sides;
## - ADS: tap to toggle or hold to aim; separate ADS and firing sensitivity;
## - gyroscope aim: sensitivity, scope-only mode, invert horizontal / vertical;
## - raw input events are read directly (no GUI buttons), so a press reaches
##   the simulation on the same frame.
## It also works with the mouse on desktop (run with `-- --touch`).

## Emitted when the layout editor opens (true) or closes (false).
signal editing_changed(on: bool)

## One finger's job for its whole life (CODM-style finger ownership).
enum Kind { MOVE, LOOK, FIRE, BUTTON }

const Action := PlayerCommand.Action
const Held := PlayerCommand.Held

const MOUSE_FINGER := -2
## Radians of turn per pixel of drag, at 100 % sensitivity and 1x zoom. One
## full swipe across the look side (58% of a 16:9 screen) turns the view more
## than 180 degrees at 100% sensitivity.
const LOOK_RADIANS_PER_PIXEL := 0.0043
## Joystick and knob sizes as a share of the screen height.
const JOYSTICK_RADIUS_H := 0.17
const KNOB_RADIUS_H := 0.050
const DEADZONE := 0.12
const SPRINT_ENTER := 0.88
const SPRINT_ENTER_AUTO := 0.62
const SPRINT_EXIT := 0.70
const SPRINT_EXIT_AUTO := 0.44
const SPRINT_MAX_SIDE := 0.55
## Touches on this left share of the screen start the joystick.
const MOVE_ZONE := 0.42
## Buttons accept a touch a little outside their drawn circle.
const HIT_SLOP := 1.16
## Resting hint of the floating stick (share of screen height from top-left).
const STICK_HINT := Vector2(0.30, 0.70)
const MIN_SENS := 0.2
const MAX_SENS := 3.0
const SENS_STEP := 0.01
const OPACITY_MIN := 0.4
const OPACITY_MAX := 1.0
const OPACITY_STEP := 0.05
const LAYOUT_VERSION := 1
const MIN_SCALE := 0.75
const MAX_SCALE := 1.6
const BUTTON_MARGIN := 0.025  ## screen heights kept free at every screen edge

## Button cluster. `pos` is the centre's offset from the bottom-right corner
## and `radius` the circle's size, both in screen heights. `press` actions
## fire on touch-down; `toggle` flags stay set until tapped again; the FIRE
## button keeps firing while its finger is down and turns the camera as it
## drags.
const DEFAULT_BUTTONS := [
	{"id": "fire", "icon": "fire", "pos": Vector2(0.30, 0.30), "radius": 0.090, "kind": Kind.FIRE, "tint": Color(0.86, 0.25, 0.18)},
	{"id": "aim", "icon": "aim", "pos": Vector2(0.505, 0.255), "radius": 0.063, "toggle": Held.AIM, "tint": Color(0.22, 0.46, 0.78)},
	{"id": "jump", "icon": "jump", "pos": Vector2(0.095, 0.115), "radius": 0.068, "press": Action.JUMP, "tint": Color(0.30, 0.34, 0.40)},
	{"id": "crouch", "icon": "crouch", "pos": Vector2(0.285, 0.105), "radius": 0.055, "toggle": Held.CROUCH, "tint": Color(0.30, 0.34, 0.40)},
	{"id": "reload", "icon": "reload", "pos": Vector2(0.115, 0.335), "radius": 0.052, "press": Action.RELOAD, "tint": Color(0.30, 0.34, 0.40)},
	{"id": "swap", "icon": "swap", "pos": Vector2(0.385, 0.520), "radius": 0.052, "press": Action.SWITCH, "tint": Color(0.30, 0.34, 0.40)},
	{"id": "grenade", "icon": "grenade", "pos": Vector2(0.115, 0.560), "radius": 0.052, "press": Action.GRENADE, "tint": Color(0.34, 0.36, 0.24)},
	{"id": "knife", "icon": "knife", "pos": Vector2(0.545, 0.475), "radius": 0.050, "press": Action.MELEE, "tint": Color(0.30, 0.34, 0.40)},
	{"id": "fire_l", "icon": "fire", "pos": Vector2(1.58, 0.55), "radius": 0.070, "kind": Kind.FIRE, "tint": Color(0.86, 0.25, 0.18)},
]

var input: InputAdapter
## The HUD (typed as Node so this class does not depend on hud.gd at compile
## time): weapon chips (tap to switch) and the pause button (pass it through
## so the HUD handles it).
var hud: Node
## Aim assist slowdown on look fingers (AimAssist.slowdown).
var assist_scale: float = 1.0
var editing: bool = false
var active: bool = true

var _buttons: Array = []  ## DEFAULT_BUTTONS with the saved layout applied
var _fingers: Dictionary = {}  ## touch index -> {kind, origin, pos, button}
var _sens: float = 1.0
var _ads_sens: float = 1.0
var _fire_sens: float = 1.0
var _auto_sprint: bool = true
var _aim_assist: bool = true
var _gyro: bool = false
var _gyro_sens: float = 1.0
var _gyro_scope_only: bool = false
var _gyro_invert_h: bool = false
var _gyro_invert_v: bool = false
var _ads_hold: bool = false
var _fixed_stick: bool = false
var _left_handed: bool = false
var _opacity: float = 0.92
var _sprint_latched: bool = false
var _selected: String = ""
var _drag_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	var g := _game()
	theme = g.ui_theme() if g != null else null
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	refresh_settings()
	apply_layout(g.touch.get("layout", {}) if g != null else {})
	get_viewport().size_changed.connect(_on_viewport_size_changed)


## Keeps every button on screen after the screen changes shape.
func _on_viewport_size_changed() -> void:
	_reclamp_layout()
	queue_redraw()


## The "Game" autoload, found at run time: scripts run with `-s` (tests) load
## before autoload names exist, and must still compile this class.
static func _game() -> Node:
	var loop := Engine.get_main_loop() as SceneTree
	return loop.root.get_node_or_null("Game") if loop != null else null


func _set_touch(key: String, value: Variant) -> void:
	var g := _game()
	if g != null:
		g.set_touch(key, value)


func _t(key: String) -> String:
	var g := _game()
	return str(g.t(key)) if g != null else key


## Reloads the saved settings (sensitivity, ADS sensitivity, firing
## sensitivity, auto sprint, aim assist, gyroscope options, ADS mode,
## joystick, handedness, opacity).
func refresh_settings() -> void:
	var g := _game()
	var tc: Dictionary = g.touch if g != null else {}
	_sens = clampf(float(tc.get("sensitivity", 1.0)), MIN_SENS, MAX_SENS)
	_ads_sens = clampf(float(tc.get("ads_sensitivity", 1.0)), MIN_SENS, MAX_SENS)
	_fire_sens = clampf(float(tc.get("fire_sensitivity", 1.0)), MIN_SENS, MAX_SENS)
	_auto_sprint = bool(tc.get("auto_sprint", true))
	_aim_assist = bool(tc.get("aim_assist", true))
	_gyro = bool(tc.get("gyro", false))
	_gyro_sens = clampf(float(tc.get("gyro_sensitivity", 1.0)), GyroAim.MIN_SENS, GyroAim.MAX_SENS)
	_gyro_scope_only = bool(tc.get("gyro_scope_only", false))
	_gyro_invert_h = bool(tc.get("gyro_invert_h", false))
	_gyro_invert_v = bool(tc.get("gyro_invert_v", false))
	_ads_hold = bool(tc.get("ads_hold", false))
	_fixed_stick = bool(tc.get("fixed_stick", false))
	_left_handed = bool(tc.get("left_handed", false))
	_opacity = clampf(float(tc.get("opacity", 0.92)), OPACITY_MIN, OPACITY_MAX)
	queue_redraw()


# --- Settings ---

func sensitivity() -> float:
	return _sens


func set_sensitivity(value: float) -> void:
	_sens = clampf(snappedf(value, SENS_STEP), MIN_SENS, MAX_SENS)
	_set_touch("sensitivity", _sens)


func bump_sensitivity(dir: int) -> void:
	set_sensitivity(_sens + float(dir) * SENS_STEP)


## Look sensitivity while aiming down sights: a multiplier of the standard
## sensitivity, on top of the scope zoom compensation.
func ads_sensitivity() -> float:
	return _ads_sens


func set_ads_sensitivity(value: float) -> void:
	_ads_sens = clampf(snappedf(value, SENS_STEP), MIN_SENS, MAX_SENS)
	_set_touch("ads_sensitivity", _ads_sens)


func bump_ads_sensitivity(dir: int) -> void:
	set_ads_sensitivity(_ads_sens + float(dir) * SENS_STEP)


## Look sensitivity while the trigger is held: a multiplier of the standard
## sensitivity, for recoil control while firing.
func fire_sensitivity() -> float:
	return _fire_sens


func set_fire_sensitivity(value: float) -> void:
	_fire_sens = clampf(snappedf(value, SENS_STEP), MIN_SENS, MAX_SENS)
	_set_touch("fire_sensitivity", _fire_sens)


func bump_fire_sensitivity(dir: int) -> void:
	set_fire_sensitivity(_fire_sens + float(dir) * SENS_STEP)


func auto_sprint() -> bool:
	return _auto_sprint


func set_auto_sprint(on: bool) -> void:
	_auto_sprint = on
	_set_touch("auto_sprint", on)


func aim_assist() -> bool:
	return _aim_assist


func set_aim_assist(on: bool) -> void:
	_aim_assist = on
	_set_touch("aim_assist", on)


## Hold the AIM button to stay scoped (false = one tap toggles the scope).
func ads_hold() -> bool:
	return _ads_hold


func set_ads_hold(on: bool) -> void:
	_ads_hold = on
	_set_touch("ads_hold", on)


## Fixed joystick: the stick base stays at the hint and drags relative to the
## touch-down point (false = the base appears under the thumb).
func fixed_stick() -> bool:
	return _fixed_stick


func set_fixed_stick(on: bool) -> void:
	_fixed_stick = on
	_set_touch("fixed_stick", on)
	reset()


## Left-handed mode: the buttons mirror to the left, the stick moves to the
## right side and the left side turns the view.
func left_handed() -> bool:
	return _left_handed


func set_left_handed(on: bool) -> void:
	_left_handed = on
	_set_touch("left_handed", on)
	reset()


## Gyroscope aim: the phone's rotation turns the view while the option is on.
func gyro() -> bool:
	return _gyro


func set_gyro(on: bool) -> void:
	_gyro = on
	_set_touch("gyro", on)


func gyro_sensitivity() -> float:
	return _gyro_sens


func set_gyro_sensitivity(value: float) -> void:
	_gyro_sens = clampf(snappedf(value, GyroAim.SENS_STEP), GyroAim.MIN_SENS, GyroAim.MAX_SENS)
	_set_touch("gyro_sensitivity", _gyro_sens)


func bump_gyro_sensitivity(dir: int) -> void:
	set_gyro_sensitivity(_gyro_sens + float(dir) * GyroAim.SENS_STEP)


## Gyroscope only while aiming down sights (false = always while playing).
func gyro_scope_only() -> bool:
	return _gyro_scope_only


func set_gyro_scope_only(on: bool) -> void:
	_gyro_scope_only = on
	_set_touch("gyro_scope_only", on)


func gyro_invert_h() -> bool:
	return _gyro_invert_h


func set_gyro_invert_h(on: bool) -> void:
	_gyro_invert_h = on
	_set_touch("gyro_invert_h", on)


func gyro_invert_v() -> bool:
	return _gyro_invert_v


func set_gyro_invert_v(on: bool) -> void:
	_gyro_invert_v = on
	_set_touch("gyro_invert_v", on)


## Button opacity (40%..100%).
func opacity() -> float:
	return _opacity


func set_opacity(value: float) -> void:
	_opacity = clampf(snappedf(value, 0.01), OPACITY_MIN, OPACITY_MAX)
	_set_touch("opacity", _opacity)
	queue_redraw()


func bump_opacity(dir: int) -> void:
	set_opacity(_opacity + float(dir) * OPACITY_STEP)


# --- Layout ---

## Applies a saved layout ({v, id: [x, y, scale]}) to the default buttons.
func apply_layout(layout: Variant) -> void:
	_buttons = []
	var valid: bool = layout is Dictionary and int(layout.get("v", 0)) == LAYOUT_VERSION
	for d: Dictionary in DEFAULT_BUTTONS:
		var b: Dictionary = d.duplicate()
		b["base_radius"] = d.radius
		b["scale"] = 1.0
		if valid and layout.has(d.id) and layout[d.id] is Array and (layout[d.id] as Array).size() == 3:
			var o: Array = layout[d.id]
			b.pos = _clamp_pos(Vector2(float(o[0]), float(o[1])))
			b.scale = clampf(float(o[2]), MIN_SCALE, MAX_SCALE)
			b.radius = float(d.radius) * float(b.scale)
		_buttons.append(b)
	queue_redraw()


## The current layout, for saving: {v, id: [x, y, scale]}.
func layout() -> Dictionary:
	var out := {"v": LAYOUT_VERSION}
	for b: Dictionary in _buttons:
		out[b.id] = [snappedf(float(b.pos.x), 0.001), snappedf(float(b.pos.y), 0.001), snappedf(float(b.scale), 0.01)]
	return out


func reset_layout() -> void:
	_selected = ""
	apply_layout({})
	_set_touch("layout", {})


## The largest x offset (in screen heights) with room left at every edge.
## A wide phone (20:9) has more room on the sides than a 16:9 screen, so the
## limit follows the current screen shape.
func _max_x() -> float:
	var screen := _screen()
	if screen.y <= 0.0:
		return 1.62
	return maxf(BUTTON_MARGIN, screen.x / screen.y - BUTTON_MARGIN)


func _clamp_pos(o: Vector2) -> Vector2:
	return Vector2(clampf(o.x, BUTTON_MARGIN, _max_x()), clampf(o.y, BUTTON_MARGIN, 0.96))


## Re-clamps every button after the screen is resized or rotated.
func _reclamp_layout() -> void:
	for b: Dictionary in _buttons:
		b.pos = _clamp_pos(b.pos)


func start_editing() -> void:
	if editing:
		return
	reset()
	editing = true
	_selected = ""
	_drag_offset = Vector2.ZERO
	visible = true
	editing_changed.emit(true)
	queue_redraw()


func stop_editing() -> void:
	if not editing:
		return
	editing = false
	_selected = ""
	_drag_offset = Vector2.ZERO
	_set_touch("layout", layout())
	editing_changed.emit(false)
	queue_redraw()


# --- State ---

## Enables or disables play input (off while paused or after the match).
func set_active(on: bool) -> void:
	active = on
	if not on and not editing:
		reset()


## Someone died, paused, or the match ended: let go of every held control and
## clear the toggles.
func reset() -> void:
	_fingers.clear()
	_sprint_latched = false
	if input != null:
		input.touch_move = Vector2.ZERO
		input.set_touch_bit(Held.FIRE, false)
		input.set_touch_bit(Held.SPRINT, false)
		input.set_touch_bit(Held.AIM, false)
		input.set_touch_bit(Held.CROUCH, false)
	queue_redraw()


# --- Input ---

func _input(event: InputEvent) -> void:
	if editing:
		_edit_input(event)
		return
	if not active or not visible or input == null or not input.enabled:
		return
	if event is InputEventScreenTouch:
		var handled := _on_down(event.index, event.position) if event.pressed else _on_up(event.index)
		if handled:
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _on_drag(event.index, event.position, event.relative):
			get_viewport().set_input_as_handled()
	# The mouse plays the role of one finger on desktop (`-- --touch`).
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		var handled := _on_down(MOUSE_FINGER, event.position) if event.pressed else _on_up(MOUSE_FINGER)
		if handled:
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if _on_drag(MOUSE_FINGER, event.position, event.relative):
			get_viewport().set_input_as_handled()


## A finger (or the mouse) went down. Returns false when the touch belongs to
## a HUD control and must pass through to it.
func _on_down(index: int, pos: Vector2) -> bool:
	if _fingers.has(index):
		return true
	if hud != null and hud.touch_blocks(pos):
		return false
	# Weapon chips first: a tap on a chip switches the weapon and never fires.
	if hud != null:
		var slot: int = hud.slot_at(pos)
		if slot >= 0:
			input.select_slot(slot)
			_fingers[index] = {"kind": Kind.BUTTON, "origin": pos, "pos": pos, "button": {"id": "slot"}}
			queue_redraw()
			return true
	var b := _button_at(pos)
	if not b.is_empty():
		var kind: int = b.get("kind", Kind.BUTTON)
		_fingers[index] = {"kind": kind, "origin": pos, "grab": pos, "pos": pos, "button": b}
		if kind == Kind.FIRE:
			input.press(Action.FIRE)
			input.set_touch_bit(Held.FIRE, true)
		elif b.has("toggle"):
			if str(b.id) == "aim" and _ads_hold:
				input.set_touch_bit(Held.AIM, true)
			else:
				_toggle_bit(int(b.toggle))
		elif b.has("press"):
			input.press(int(b.press))
		queue_redraw()
		return true
	# Stick side: the floating stick starts under the thumb (or a fixed base
	# drags relative to the touch-down point). Anywhere else: look.
	if _in_stick_zone(pos) and not _has_kind(Kind.MOVE):
		var origin: Vector2 = stick_hint() if _fixed_stick else pos
		_fingers[index] = {"kind": Kind.MOVE, "origin": origin, "grab": pos, "pos": pos}
		queue_redraw()
		return true
	_fingers[index] = {"kind": Kind.LOOK, "origin": pos, "grab": pos, "pos": pos}
	return true


func _on_drag(index: int, pos: Vector2, relative: Vector2) -> bool:
	if not _fingers.has(index):
		return false
	var f: Dictionary = _fingers[index]
	f.pos = pos
	var kind := int(f.kind)
	if kind == Kind.MOVE:
		_update_move(f)
		queue_redraw()
	elif kind == Kind.LOOK or kind == Kind.FIRE:
		_add_look(relative)
	return true


func _on_up(index: int) -> bool:
	if not _fingers.has(index):
		return false
	var f: Dictionary = _fingers[index]
	_fingers.erase(index)
	_release(f)
	queue_redraw()
	return true


func _release(f: Dictionary) -> void:
	if input == null:
		return
	match int(f.kind):
		Kind.MOVE:
			if not _has_kind(Kind.MOVE):
				input.touch_move = Vector2.ZERO
				_sprint_latched = false
				input.set_touch_bit(Held.SPRINT, false)
		Kind.FIRE:
			# A second fire button keeps the trigger held.
			input.set_touch_bit(Held.FIRE, _has_kind(Kind.FIRE))
		Kind.BUTTON:
			var b: Dictionary = f.get("button", {})
			if str(b.get("id", "")) == "aim" and _ads_hold:
				input.set_touch_bit(Held.AIM, _finger_on_button("aim"))


func _toggle_bit(bit: int) -> void:
	input.set_touch_bit(bit, (input.touch_held & bit) == 0)
	queue_redraw()


# --- Joystick ---

func _update_move(f: Dictionary) -> void:
	var radius := JOYSTICK_RADIUS_H * _screen().y
	var v: Vector2 = ((f.pos as Vector2) - (f.grab as Vector2)) / radius
	var length := v.length()
	if length <= DEADZONE:
		v = Vector2.ZERO
	else:
		var mag := clampf((minf(length, 1.0) - DEADZONE) / (1.0 - DEADZONE), 0.0, 1.0)
		v = v / length * mag
	input.touch_move = Vector2(v.x, -v.y)
	# Sprint: a forward push, latched with hysteresis so it never flickers at
	# the threshold.
	var forward := -v.y
	var side := absf(v.x)
	var enter := SPRINT_ENTER_AUTO if _auto_sprint else SPRINT_ENTER
	var leave := SPRINT_EXIT_AUTO if _auto_sprint else SPRINT_EXIT
	if _sprint_latched:
		if forward < leave or side > SPRINT_MAX_SIDE + 0.15:
			_sprint_latched = false
	elif forward >= enter and side <= SPRINT_MAX_SIDE:
		_sprint_latched = true
	input.set_touch_bit(Held.SPRINT, _sprint_latched)


# --- Look ---

func _add_look(relative: Vector2) -> void:
	var s := _sens * assist_scale * input.look_scale
	if input.aim_held():
		s *= _ads_sens
	if input.fire_held():
		s *= _fire_sens
	input.add_look(-relative.x * LOOK_RADIANS_PER_PIXEL * s, -relative.y * LOOK_RADIANS_PER_PIXEL * s)


# --- Geometry ---

func _screen() -> Vector2:
	return get_viewport_rect().size


## A button's centre on screen. Left-handed mode mirrors the whole cluster to
## the left edge.
func _center(b: Dictionary) -> Vector2:
	var screen := _screen()
	var p: Vector2 = b.pos
	if _left_handed:
		return Vector2(p.x * screen.y, screen.y - p.y * screen.y)
	return screen - p * screen.y


## True when `pos` is on the stick's side (left normally, right when
## left-handed).
func _in_stick_zone(pos: Vector2) -> bool:
	var w := _screen().x
	if _left_handed:
		return pos.x >= w * (1.0 - MOVE_ZONE)
	return pos.x <= w * MOVE_ZONE


func _finger_on_button(id: String) -> bool:
	for f: Dictionary in _fingers.values():
		if f.has("button") and str((f.button as Dictionary).get("id", "")) == id:
			return true
	return false


## Nearest button whose touch area (circle plus slop) holds `pos`.
func _button_at(pos: Vector2) -> Dictionary:
	var screen := _screen()
	var best := {}
	var best_d := INF
	for b: Dictionary in _buttons:
		var d := pos.distance_to(_center(b))
		if d <= float(b.radius) * screen.y * HIT_SLOP and d < best_d:
			best_d = d
			best = b
	return best


func _has_kind(kind: int) -> bool:
	for f: Dictionary in _fingers.values():
		if int(f.kind) == kind:
			return true
	return false


func _is_pressed(b: Dictionary) -> bool:
	if b.has("toggle"):
		return input != null and (input.touch_held & int(b.toggle)) != 0
	for f: Dictionary in _fingers.values():
		if f.has("button") and str((f.button as Dictionary).get("id", "")) == str(b.id):
			return true
	return false


# --- Public helpers (tests and the match) ---

func screen_size() -> Vector2:
	return _screen()


func stick_hint() -> Vector2:
	var screen := _screen()
	var x := (screen.x - STICK_HINT.x * screen.y) if _left_handed else STICK_HINT.x * screen.y
	return Vector2(x, STICK_HINT.y * screen.y)


func joystick_radius_px() -> float:
	return JOYSTICK_RADIUS_H * _screen().y


func button_center(id: String) -> Vector2:
	for b: Dictionary in _buttons:
		if str(b.id) == id:
			return _center(b)
	return Vector2(-1.0, -1.0)


func button_radius_px(id: String) -> float:
	for b: Dictionary in _buttons:
		if str(b.id) == id:
			return float(b.radius) * _screen().y
	return 0.0


func finger_kind(index: int) -> int:
	return int(_fingers[index].kind) if _fingers.has(index) else -1


func finger_count() -> int:
	return _fingers.size()


# --- Layout editor ---

func _edit_items() -> Array:
	var screen := _screen()
	var h := screen.y
	var bh := 0.085 * h
	var gap := 0.012 * h
	var y := 0.018 * h
	var items := [
		{"id": "minus", "text": "−", "w": 0.075 * h, "color": Color(0.18, 0.20, 0.24, 0.95)},
		{"id": "plus", "text": "+", "w": 0.075 * h, "color": Color(0.18, 0.20, 0.24, 0.95)},
		{"id": "reset", "text": _t("TOUCH_RESET"), "w": 0.25 * h, "color": Color(0.22, 0.24, 0.28, 0.95)},
		{"id": "done", "text": _t("TOUCH_DONE"), "w": 0.15 * h, "color": Color(0.18, 0.46, 0.28, 0.97)},
	]
	_place_row(items, screen.x * 0.5, y, bh, gap)
	# Second row: button opacity (− label +).
	var opacity_row := [
		{"id": "op_minus", "text": "−", "w": 0.075 * h, "color": Color(0.18, 0.20, 0.24, 0.95)},
		{"id": "op_label", "text": "%s: %d%%" % [_t("TOUCH_OPACITY"), roundi(_opacity * 100.0)], "w": 0.30 * h, "color": Color(0.0, 0.0, 0.0, 0.0), "label": true},
		{"id": "op_plus", "text": "+", "w": 0.075 * h, "color": Color(0.18, 0.20, 0.24, 0.95)},
	]
	_place_row(opacity_row, screen.x * 0.5, y + bh + gap, bh, gap)
	items.append_array(opacity_row)
	return items


static func _place_row(items: Array, center_x: float, y: float, bh: float, gap: float) -> void:
	var total := gap * float(items.size() - 1)
	for it: Dictionary in items:
		total += float(it.w)
	var x := center_x - total * 0.5
	for it: Dictionary in items:
		it["rect"] = Rect2(x, y, float(it.w), bh)
		x += float(it.w) + gap


func _edit_input(event: InputEvent) -> void:
	var down := false
	var up := false
	var drag := false
	var pos := Vector2.ZERO
	if event is InputEventScreenTouch:
		down = event.pressed
		up = not event.pressed
		pos = event.position
	elif event is InputEventScreenDrag:
		drag = true
		pos = event.position
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		down = event.pressed
		up = not event.pressed
		pos = event.position
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		drag = true
		pos = event.position
	else:
		return
	if down:
		for it: Dictionary in _edit_items():
			if bool(it.get("label", false)):
				continue
			if (it.rect as Rect2).grow(6.0).has_point(pos):
				_edit_command(str(it.id))
				get_viewport().set_input_as_handled()
				return
		var b := _button_at(pos)
		if not b.is_empty():
			_selected = str(b.id)
			_drag_offset = _center(b) - pos
		else:
			_selected = ""
		get_viewport().set_input_as_handled()
	elif drag and not _selected.is_empty():
		var screen := _screen()
		for b: Dictionary in _buttons:
			if str(b.id) == _selected:
				var r: float = float(b.radius) * screen.y
				var c: Vector2 = pos + _drag_offset
				c.x = clampf(c.x, r + 6.0, screen.x - r - 6.0)
				c.y = clampf(c.y, r + 6.0, screen.y - r - 6.0)
				if _left_handed:
					b.pos = _clamp_pos(Vector2(c.x / screen.y, 1.0 - c.y / screen.y))
				else:
					b.pos = _clamp_pos((screen - c) / screen.y)
		get_viewport().set_input_as_handled()
	elif up:
		_drag_offset = Vector2.ZERO
		get_viewport().set_input_as_handled()
	queue_redraw()


func _edit_command(id: String) -> void:
	match id:
		"done":
			stop_editing()
		"reset":
			reset_layout()
		"minus":
			_scale_selected(-1)
		"plus":
			_scale_selected(1)
		"op_minus":
			bump_opacity(-1)
		"op_plus":
			bump_opacity(1)


func _scale_selected(dir: int) -> void:
	if _selected.is_empty():
		return
	for b: Dictionary in _buttons:
		if str(b.id) == _selected:
			b.scale = clampf(float(b.scale) + float(dir) * 0.08, MIN_SCALE, MAX_SCALE)
			b.radius = float(b.base_radius) * float(b.scale)
	_set_touch("layout", layout())
	queue_redraw()


# --- Drawing ---

func _draw() -> void:
	var screen := _screen()
	var h := screen.y
	var op := _opacity
	for b: Dictionary in _buttons:
		var c := _center(b)
		var r: float = float(b.radius) * h
		var pressed := _is_pressed(b)
		var tint: Color = b.get("tint", Color(0.30, 0.34, 0.40))
		var is_fire := int(b.get("kind", Kind.BUTTON)) == Kind.FIRE
		var rr := r * (0.93 if pressed else 1.0)
		# Soft shadow, glass fill, ring. `op` is the player's button opacity.
		draw_circle(c + Vector2(0.0, rr * 0.05 + 2.0), rr + 1.5, Color(0.0, 0.0, 0.0, 0.28 * op))
		var fill := Color(tint.lerp(Color(0.02, 0.03, 0.05), 0.45), 0.50 * op)
		if pressed:
			fill = Color(tint.lerp(Color(1.0, 1.0, 1.0), 0.12), 0.80 * op)
		draw_circle(c, rr, fill)
		var ring := Color(tint.lightened(0.35), 0.95 * op) if pressed else Color(1.0, 1.0, 1.0, 0.42 * op)
		draw_arc(c, rr - 1.5, 0.0, TAU, 56, ring, 3.0 if is_fire else 2.2, true)
		if is_fire:
			draw_arc(c, rr * 0.84, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, (0.32 if pressed else 0.16) * op), 1.6, true)
		_draw_icon(str(b.icon), c, rr * (0.50 if is_fire else 0.60), Color(1.0, 1.0, 1.0, (0.96 if pressed else 0.86) * op))
		if editing and str(b.id) == _selected:
			draw_arc(c, r + 0.014 * h, 0.0, TAU, 56, Color(1.0, 0.78, 0.25, 0.95), 3.0, true)
	_draw_stick(screen)
	if editing:
		_draw_edit_bar(screen)


func _draw_stick(screen: Vector2) -> void:
	var h := screen.y
	var radius := JOYSTICK_RADIUS_H * h
	var knob_r := KNOB_RADIUS_H * h
	var op := _opacity
	var move_f: Dictionary = {}
	for f: Dictionary in _fingers.values():
		if int(f.kind) == Kind.MOVE:
			move_f = f
			break
	if move_f.is_empty():
		# Ghost stick where the thumb rests; any touch on the stick side starts
		# the real one under the thumb (or at the fixed base).
		var hint := stick_hint()
		var idle_r := radius * 0.84
		draw_circle(hint, idle_r, Color(0.02, 0.03, 0.05, 0.22 * op))
		draw_arc(hint, idle_r, 0.0, TAU, 56, Color(1.0, 1.0, 1.0, 0.26 * op), 2.0, true)
		draw_arc(hint, idle_r + 0.012 * h, -PI * 0.5 - 0.30, -PI * 0.5 + 0.30, 14, Color(1.0, 0.74, 0.3, 0.55 * op), 3.5, true)
		_draw_icon("sprint", hint + Vector2(0.0, -idle_r + 0.040 * h), idle_r * 0.14, Color(1.0, 1.0, 1.0, 0.5 * op))
		draw_circle(hint, knob_r * 0.9, Color(0.75, 0.80, 0.86, 0.28 * op))
		draw_arc(hint, knob_r * 0.9, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.40 * op), 2.0, true)
		return
	var origin: Vector2 = move_f.origin
	var offset: Vector2 = ((move_f.pos as Vector2) - (move_f.grab as Vector2)).limit_length(radius)
	var spr := _sprint_latched
	draw_circle(origin, radius, Color(0.02, 0.03, 0.05, 0.30 * op))
	draw_arc(origin, radius, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.42 * op), 2.4, true)
	draw_arc(origin, radius * DEADZONE, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.16 * op), 1.5, true)
	draw_arc(origin, radius + 0.012 * h, -PI * 0.5 - 0.34, -PI * 0.5 + 0.34, 18,
			Color(1.0, 0.74, 0.3, (1.0 if spr else 0.4) * op), 4.0, true)
	_draw_icon("sprint", origin + Vector2(0.0, -radius + 0.050 * h), radius * 0.14,
			Color(1.0, 0.78, 0.35, (1.0 if spr else 0.55) * op))
	var knob := origin + offset
	draw_circle(knob, knob_r, Color(0.85, 0.90, 0.96, (0.60 if spr else 0.42) * op))
	draw_arc(knob, knob_r, 0.0, TAU, 44, Color(1.0, 1.0, 1.0, 0.75 * op), 2.4, true)


func _draw_edit_bar(screen: Vector2) -> void:
	var h := screen.y
	var font := get_theme_default_font()
	var fs := int(0.032 * h)
	for it: Dictionary in _edit_items():
		var rect: Rect2 = it.rect
		if not bool(it.get("label", false)):
			var sb := StyleBoxFlat.new()
			sb.bg_color = it.color
			sb.set_corner_radius_all(int(rect.size.y * 0.35))
			sb.border_color = Color(1.0, 1.0, 1.0, 0.3)
			sb.set_border_width_all(2)
			draw_style_box(sb, rect)
		if font != null:
			var text := str(it.text)
			var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var tp := Vector2(rect.position.x + (rect.size.x - ts.x) * 0.5, rect.position.y + rect.size.y * 0.5 + ts.y * 0.30)
			draw_string(font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.96, 0.96, 0.94))
	if font != null:
		var hw := minf(screen.x * 0.86, 1.10 * h)
		draw_string(font, Vector2(screen.x * 0.5 - hw * 0.5, 0.232 * h), _t("TOUCH_EDIT_HINT"),
				HORIZONTAL_ALIGNMENT_CENTER, hw, int(0.026 * h), Color(1.0, 0.96, 0.88, 0.95))


# --- Vector icons (drawn, no image files) ---

func _poly(c: Vector2, s: float, pts: Array, col: Color) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(c + p * s)
	draw_colored_polygon(out, col)


func _line(c: Vector2, s: float, pts: Array, col: Color, w: float) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(c + p * s)
	draw_polyline(out, col, w, true)


func _ring(c: Vector2, r: float, col: Color, w: float) -> void:
	draw_arc(c, r, 0.0, TAU, 40, col, w, true)


func _draw_icon(id: String, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(2.0, s * 0.11)
	match id:
		"fire":
			# A rifle round pointing up.
			_poly(c, s, [Vector2(0.0, -0.92), Vector2(0.26, -0.52), Vector2(0.26, 0.62), Vector2(0.16, 0.82),
					Vector2(-0.16, 0.82), Vector2(-0.26, 0.62), Vector2(-0.26, -0.52)], col)
			_line(c, s, [Vector2(-0.26, 0.44), Vector2(0.26, 0.44)], Color(0.0, 0.0, 0.0, 0.38), w * 0.8)
			_line(c, s, [Vector2(0.0, -0.62), Vector2(0.0, 0.30)], Color(0.0, 0.0, 0.0, 0.25), w * 0.7)
		"aim":
			_ring(c, s * 0.60, col, w * 1.1)
			for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				_line(c, s, [d * 0.62, d * 0.98], col, w * 1.1)
			draw_circle(c, s * 0.13, col)
		"jump":
			_line(c, s, [Vector2(-0.55, 0.14), Vector2(0.0, -0.46), Vector2(0.55, 0.14)], col, w * 1.35)
			_line(c, s, [Vector2(-0.60, 0.62), Vector2(0.60, 0.62)], col, w * 1.35)
		"sprint":
			_line(c, s, [Vector2(-0.50, -0.14), Vector2(0.0, -0.64), Vector2(0.50, -0.14)], col, w * 1.3)
			_line(c, s, [Vector2(-0.50, 0.36), Vector2(0.0, -0.14), Vector2(0.50, 0.36)], col, w * 1.3)
		"crouch":
			_line(c, s, [Vector2(-0.55, -0.46), Vector2(0.0, 0.08), Vector2(0.55, -0.46)], col, w * 1.35)
			_line(c, s, [Vector2(-0.60, 0.62), Vector2(0.60, 0.62)], col, w * 1.35)
		"reload":
			var r := s * 0.56
			draw_arc(c, r, -PI * 0.85, PI * 0.35, 28, col, w * 1.15, true)
			var a := PI * 0.35
			var nrm := Vector2(cos(a), sin(a))
			var tng := Vector2(-sin(a), cos(a))
			var pos := c + nrm * r
			draw_colored_polygon(PackedVector2Array([
				pos + tng * (s * 0.36), pos - tng * (s * 0.06) + nrm * (s * 0.30),
				pos - tng * (s * 0.06) - nrm * (s * 0.30)]), col)
		"swap":
			_line(c, s, [Vector2(-0.62, -0.26), Vector2(0.52, -0.26)], col, w * 1.2)
			_poly(c, s, [Vector2(0.84, -0.26), Vector2(0.44, -0.56), Vector2(0.44, 0.04)], col)
			_line(c, s, [Vector2(0.62, 0.30), Vector2(-0.52, 0.30)], col, w * 1.2)
			_poly(c, s, [Vector2(-0.84, 0.30), Vector2(-0.44, 0.60), Vector2(-0.44, 0.0)], col)
		"grenade":
			draw_circle(c + Vector2(0.0, s * 0.22), s * 0.44, col)
			_poly(c, s, [Vector2(-0.17, -0.22), Vector2(0.17, -0.22), Vector2(0.17, -0.42), Vector2(-0.17, -0.42)], col)
			_line(c, s, [Vector2(0.0, -0.42), Vector2(0.0, -0.62), Vector2(0.36, -0.62), Vector2(0.50, -0.40)], col, w * 1.1)
		"knife":
			_poly(c, s, [Vector2(0.10, -0.20), Vector2(0.55, -0.17), Vector2(0.95, 0.04), Vector2(0.55, 0.24), Vector2(0.10, 0.24)], col)
			_line(c, s, [Vector2(-0.86, 0.06), Vector2(-0.02, 0.06)], col, w * 2.5)
			_line(c, s, [Vector2(-0.02, -0.30), Vector2(-0.02, 0.36)], col, w * 1.5)
		_:
			draw_circle(c, s * 0.3, col)
