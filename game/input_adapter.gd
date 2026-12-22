class_name InputAdapter
extends Node
## Turns device input into PlayerCommands. Gameplay never reads devices
## directly. Look angles update every render frame (mouse and touch alike),
## so the camera turns at the display's refresh rate; each command carries
## the latest angles. Adapted from IONFALL's InputAdapter (desktop keyboard +
## mouse, and the touch values TouchControls writes).

const Action := PlayerCommand.Action
const Held := PlayerCommand.Held
const MOUSE_RADIANS_PER_PIXEL := 0.0022
const SLOT_REQUEST_MS := 3000

var look_yaw: float = 0.0
var look_pitch: float = 0.0
## Written by TouchControls.
var touch_move := Vector2.ZERO
var touch_held: int = 0
var enabled: bool = true
## Lowered while scoped so the zoomed view turns at the same on-screen speed.
var look_scale: float = 1.0
## The cursor is wanted (pause / results): a click does not capture the mouse.
var keep_cursor: bool = false
## True on phones: the match captures the mouse on desktop only.
var touch_mode: bool = false

var _presses := PackedByteArray([0, 0, 0, 0, 0, 0, 0])
var _mouse_fire: bool = false
var _mouse_aim: bool = false
var _slot_request: int = -1
var _slot_request_until: int = 0
## Toggle modes for keyboard players.
var _crouch_on: bool = false
var _sprint_on: bool = false


func _ready() -> void:
	ensure_actions()
	apply_default_keys()


func press(action: int) -> void:
	_presses[action] = (_presses[action] + 1) & 0xFF
	if action == Action.SWITCH:
		_slot_request = -1


func add_look(delta_yaw: float, delta_pitch: float) -> void:
	look_yaw = fposmod(look_yaw + delta_yaw, TAU)
	look_pitch = clampf(look_pitch + delta_pitch, -PlayerCommand.PITCH_LIMIT, PlayerCommand.PITCH_LIMIT)


func reset_held() -> void:
	_mouse_fire = false
	_mouse_aim = false
	_crouch_on = false
	_sprint_on = false
	touch_move = Vector2.ZERO
	touch_held = 0


func set_touch_bit(bit: int, on: bool) -> void:
	if on:
		touch_held |= bit
	else:
		touch_held &= ~bit


func select_slot(slot: int) -> void:
	_slot_request = slot
	_slot_request_until = Time.get_ticks_msec() + SLOT_REQUEST_MS


func confirm_slot(slot: int) -> void:
	if slot == _slot_request:
		_slot_request = -1


func aim_held() -> bool:
	return enabled and (_mouse_aim or (touch_held & Held.AIM) != 0)


func fire_held() -> bool:
	return enabled and (_mouse_fire or (touch_held & Held.FIRE) != 0)


func release_mouse() -> void:
	_mouse_fire = false
	_mouse_aim = false


func build_command(tick: int) -> PlayerCommand:
	var c := PlayerCommand.new()
	c.tick = tick
	c.set_look(look_yaw, look_pitch)
	c.presses = _presses.duplicate()
	if not enabled:
		return c
	var kb := Vector2.ZERO
	if not touch_mode:
		kb = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	c.set_move((kb + touch_move).limit_length(1.0))
	var held := touch_held
	if _mouse_fire:
		held |= Held.FIRE
	if _mouse_aim:
		held |= Held.AIM
	if _sprint_on or Input.is_action_pressed("sprint"):
		held |= Held.SPRINT
	if _crouch_on or Input.is_action_pressed("crouch"):
		held |= Held.CROUCH
	if Input.is_action_pressed("jump"):
		held |= Held.JUMP
	c.held = held
	if _slot_request >= 0 and Time.get_ticks_msec() > _slot_request_until:
		_slot_request = -1
	c.weapon_slot = _slot_request
	return c


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or touch_mode:
		return
	# Mouse events Godot emulates from touches must not double-handle input.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		add_look(-event.relative.x * MOUSE_RADIANS_PER_PIXEL * look_scale,
				-event.relative.y * MOUSE_RADIANS_PER_PIXEL * look_scale)
	elif event is InputEventMouseButton:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not keep_cursor:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			elif not event.pressed:
				release_mouse()
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_mouse_fire = event.pressed
				if event.pressed:
					press(Action.FIRE)
			MOUSE_BUTTON_RIGHT:
				_mouse_aim = event.pressed
			MOUSE_BUTTON_MIDDLE:
				if event.pressed:
					press(Action.MELEE)
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					press(Action.SWITCH)
	elif event.is_action_pressed("crouch"):
		_crouch_on = not _crouch_on
	elif event.is_action_pressed("sprint"):
		_sprint_on = not _sprint_on
		_crouch_on = false
	elif event.is_action_pressed("jump"):
		press(Action.JUMP)
	elif event.is_action_pressed("reload"):
		press(Action.RELOAD)
	elif event.is_action_pressed("switch_weapon"):
		press(Action.SWITCH)
	elif event.is_action_pressed("weapon_1"):
		select_slot(0)
	elif event.is_action_pressed("weapon_2"):
		select_slot(1)
	elif event.is_action_pressed("grenade"):
		press(Action.GRENADE)
	elif event.is_action_pressed("melee"):
		press(Action.MELEE)


const DEFAULT_KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"sprint": [KEY_SHIFT],
	"crouch": [KEY_CTRL, KEY_C],
	"reload": [KEY_R],
	"switch_weapon": [KEY_Q],
	"weapon_1": [KEY_1],
	"weapon_2": [KEY_2],
	"grenade": [KEY_G],
	"melee": [KEY_V, KEY_F],
	"scoreboard": [KEY_TAB],
}


static func ensure_actions() -> void:
	for action in DEFAULT_KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)


static func apply_default_keys() -> void:
	ensure_actions()
	for action in DEFAULT_KEYS:
		InputMap.action_erase_events(action)
		for key in DEFAULT_KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = int(key)
			InputMap.action_add_event(action, ev)
