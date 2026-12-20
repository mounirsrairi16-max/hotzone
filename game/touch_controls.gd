class_name TouchControls
extends Control
## On-screen touch controls, built in code: a left joystick (push forward far
## to sprint), drag anywhere on the right to look, and round buttons for
## fire, aim, jump, crouch, reload, weapon swap, grenade and knife. Also
## works with the mouse on desktop so the layout can be tried without a phone.

const Action := PlayerCommand.Action
const Held := PlayerCommand.Held
const JOY_RADIUS := 96.0
const TOUCH_SENS := 0.0042

var input: InputAdapter

var _look: Control
var _joy_zone: Control
var _joy_knob: Panel
var _pad: Control
var _pad_base: Panel
var _aim_btn: Button
var _crouch_btn: Button
var _look_id: int = -1  ## finger (or -2 for mouse) on the look area
var _joy_id: int = -1
var _aim_on: bool = false
var _crouch_on: bool = false


func _ready() -> void:
	theme = Game.ui_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 1) Look area: the whole screen, lowest in the input order.
	_look = Control.new()
	_look.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_look.mouse_filter = Control.MOUSE_FILTER_STOP
	_look.gui_input.connect(_on_look_input)
	add_child(_look)

	# 2) Joystick, bottom-left.
	_joy_zone = Control.new()
	_joy_zone.anchor_left = 0.0
	_joy_zone.anchor_top = 1.0
	_joy_zone.anchor_right = 0.0
	_joy_zone.anchor_bottom = 1.0
	_joy_zone.offset_left = 30.0
	_joy_zone.offset_top = -270.0
	_joy_zone.offset_right = 270.0
	_joy_zone.offset_bottom = -30.0
	_joy_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	_joy_zone.gui_input.connect(_on_joy_input)
	add_child(_joy_zone)
	_pad_base = Panel.new()
	_pad_base.size = Vector2(200, 200)
	_pad_base.position = Vector2(20, 20)
	_pad_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad_base.add_theme_stylebox_override("panel", _round_box(Color(0.05, 0.06, 0.08, 0.38), 100, Color(1, 1, 1, 0.25), 2))
	_joy_zone.add_child(_pad_base)
	_joy_knob = Panel.new()
	_joy_knob.size = Vector2(84, 84)
	_joy_knob.position = Vector2(58, 58)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_knob.add_theme_stylebox_override("panel", _round_box(Color(0.9, 0.92, 0.95, 0.55), 42, Color(1, 1, 1, 0.7), 2))
	_joy_zone.add_child(_joy_knob)

	# 3) Button pad, bottom-right.
	_pad = Control.new()
	_pad.anchor_left = 1.0
	_pad.anchor_top = 1.0
	_pad.anchor_right = 1.0
	_pad.anchor_bottom = 1.0
	_pad.offset_left = -500.0
	_pad.offset_top = -330.0
	_pad.offset_right = -16.0
	_pad.offset_bottom = -10.0
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pad)

	var fire := _make_button(Game.t("BTN_FIRE"), Vector2(338, 190), Vector2(124, 124), Color(0.85, 0.2, 0.16, 0.62), 26)
	fire.button_down.connect(func() -> void:
		_aim_release_noop()
		input.press(Action.FIRE)
		input.set_touch_bit(Held.FIRE, true))
	fire.button_up.connect(func() -> void: input.set_touch_bit(Held.FIRE, false))
	_aim_btn = _make_button(Game.t("BTN_AIM"), Vector2(208, 202), Vector2(100, 100), Color(0.2, 0.35, 0.55, 0.55), 22)
	_aim_btn.pressed.connect(_toggle_aim)
	_make_button(Game.t("BTN_RELOAD"), Vector2(98, 206), Vector2(94, 94), Color(0.12, 0.14, 0.17, 0.55), 18).pressed.connect(func() -> void: input.press(Action.RELOAD))
	_make_button(Game.t("BTN_JUMP"), Vector2(332, 84), Vector2(96, 96), Color(0.12, 0.14, 0.17, 0.55), 20).pressed.connect(func() -> void: input.press(Action.JUMP))
	_crouch_btn = _make_button(Game.t("BTN_CROUCH"), Vector2(218, 96), Vector2(92, 92), Color(0.12, 0.14, 0.17, 0.55), 17)
	_crouch_btn.pressed.connect(_toggle_crouch)
	_make_button(Game.t("BTN_SWITCH"), Vector2(112, 100), Vector2(94, 94), Color(0.12, 0.14, 0.17, 0.55), 19).pressed.connect(func() -> void: input.press(Action.SWITCH))
	_make_button(Game.t("BTN_KNIFE"), Vector2(10, 112), Vector2(84, 84), Color(0.12, 0.14, 0.17, 0.55), 18).pressed.connect(func() -> void: input.press(Action.MELEE))
	_make_button(Game.t("BTN_GRENADE"), Vector2(16, 16), Vector2(84, 84), Color(0.12, 0.14, 0.17, 0.55), 18).pressed.connect(func() -> void: input.press(Action.GRENADE))


func _aim_release_noop() -> void:
	pass


func _make_button(text: String, pos: Vector2, size_px: Vector2, color: Color, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.position = pos
	b.size = size_px
	b.add_theme_font_size_override("font_size", font_size)
	var radius := int(minf(size_px.x, size_px.y) * 0.5)
	b.add_theme_stylebox_override("normal", _round_box(color, radius, Color(1, 1, 1, 0.35), 2))
	b.add_theme_stylebox_override("hover", _round_box(color.lightened(0.12), radius, Color(1, 1, 1, 0.5), 2))
	b.add_theme_stylebox_override("pressed", _round_box(color.lightened(0.3), radius, Color(1, 1, 1, 0.8), 3))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color(0.96, 0.96, 0.94, 0.95))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 1))
	_pad.add_child(b)
	return b


static func _round_box(color: Color, radius: int, border: Color, border_width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.anti_aliasing = true
	return sb


func _toggle_aim() -> void:
	_aim_on = not _aim_on
	input.set_touch_bit(Held.AIM, _aim_on)
	_aim_btn.modulate = Color(0.55, 0.85, 1.0, 1.0) if _aim_on else Color(1, 1, 1, 1)


func _toggle_crouch() -> void:
	_crouch_on = not _crouch_on
	input.set_touch_bit(Held.CROUCH, _crouch_on)
	_crouch_btn.modulate = Color(0.6, 0.9, 0.65, 1.0) if _crouch_on else Color(1, 1, 1, 1)


## Someone died or the match ended: let go of every held control.
func reset() -> void:
	_aim_on = false
	_crouch_on = false
	_aim_btn.modulate = Color(1, 1, 1, 1)
	_crouch_btn.modulate = Color(1, 1, 1, 1)
	_look_id = -1
	_joy_id = -1
	_reset_joy()


# --- Look ---

func _on_look_input(ev: InputEvent) -> void:
	if input == null:
		return
	if ev is InputEventScreenTouch:
		if ev.pressed and _look_id < 0:
			_look_id = ev.index
		elif not ev.pressed and ev.index == _look_id:
			_look_id = -1
	elif ev is InputEventScreenDrag and ev.index == _look_id:
		_add_look(ev.relative)
	elif ev is InputEventMouseMotion and ev.device != InputEvent.DEVICE_ID_EMULATION \
			and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and _joy_id != -2:
		_add_look(ev.relative)


func _add_look(relative: Vector2) -> void:
	input.add_look(-relative.x * TOUCH_SENS * input.look_scale, -relative.y * TOUCH_SENS * input.look_scale)


# --- Joystick ---

func _on_joy_input(ev: InputEvent) -> void:
	if input == null:
		return
	if ev is InputEventScreenTouch:
		if ev.pressed and _joy_id < 0:
			_joy_id = ev.index
			_update_joy(ev.position)
		elif not ev.pressed and ev.index == _joy_id:
			_joy_id = -1
			_reset_joy()
	elif ev is InputEventScreenDrag and ev.index == _joy_id:
		_update_joy(ev.position)
	elif ev is InputEventMouseButton and ev.device != InputEvent.DEVICE_ID_EMULATION and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed and _joy_id < 0:
			_joy_id = -2
			_update_joy(ev.position)
		elif not ev.pressed and _joy_id == -2:
			_joy_id = -1
			_reset_joy()
	elif ev is InputEventMouseMotion and ev.device != InputEvent.DEVICE_ID_EMULATION and _joy_id == -2:
		_update_joy(ev.position)


func _update_joy(pos: Vector2) -> void:
	var center := _joy_zone.size * 0.5
	var d := (pos - center).limit_length(JOY_RADIUS)
	_joy_knob.position = center + d - _joy_knob.size * 0.5
	var v := d / JOY_RADIUS
	input.touch_move = Vector2(v.x, -v.y)
	# Push almost straight forward to sprint.
	input.set_touch_bit(Held.SPRINT, v.y > 0.82 and absf(v.x) < 0.45)


func _reset_joy() -> void:
	_joy_knob.position = _joy_zone.size * 0.5 - _joy_knob.size * 0.5
	if input != null:
		input.touch_move = Vector2.ZERO
		input.set_touch_bit(Held.SPRINT, false)
