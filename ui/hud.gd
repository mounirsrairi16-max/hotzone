class_name Hud
extends CanvasLayer
## In-match HUD and overlays, built in code: crosshair, hit marker, team
## score + timer, health, ammo / weapon, weapon slots, kill feed, banner
## (countdown / GO / death), damage flash, sniper scope mask, pause menu,
## scoreboard and the end-of-match results screen.

signal pause_pressed
signal resume_pressed
signal again_pressed
signal menu_pressed
signal edit_layout_pressed

const FEED_SECONDS := 5.0
const FEED_ROWS := 5

var _input: InputAdapter
var _touch: TouchControls
var _touch_mode: bool = false
var _root: Control
var _crosshair: Control
var _hit: Control
var _hit_until: int = 0
var _blue_lbl: Label
var _timer_lbl: Label
var _red_lbl: Label
var _banner: Label
var _sub: Label
var _health_bar: ProgressBar
var _health_lbl: Label
var _ammo_lbl: Label
var _weapon_lbl: Label
var _slot_btns: Array[Button] = []
var _kill_feed: VBoxContainer
var _kill_rows: Array = []
var _pause_btn: Button
var _damage: ColorRect
var _damage_alpha: float = 0.0
var _scope: ScopeOverlay
var _results: Control
var _results_title: Label
var _results_score: Label
var _results_grid: GridContainer
var _results_note: Label
var _pause: Control
var _board: Control
var _board_grid: GridContainer
var _board_title: Label
var _touch_box: VBoxContainer
var _sens_lbl: Label
var _ads_lbl: Label
var _fire_lbl: Label
var _op_lbl: Label
var _auto_btn: Button
var _assist_btn: Button
var _gyro_btn: Button
var _gyro_scope_btn: Button
var _gyro_inv_h_btn: Button
var _gyro_inv_v_btn: Button
var _ads_hold_btn: Button
var _left_btn: Button
var _fixed_btn: Button
var _gyro_lbl: Label
var _pause_panel: PanelContainer
var _feed_max_rows: int = FEED_ROWS


## Sniper scope: black mask around a square window with cross lines.
class ScopeOverlay extends Control:
	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.36
		var c := size * 0.5
		var black := Color(0.0, 0.0, 0.0, 0.97)
		draw_rect(Rect2(0.0, 0.0, size.x, c.y - r), black)
		draw_rect(Rect2(0.0, c.y + r, size.x, size.y - c.y - r), black)
		draw_rect(Rect2(0.0, c.y - r, c.x - r, r * 2.0), black)
		draw_rect(Rect2(c.x + r, c.y - r, size.x - c.x - r, r * 2.0), black)
		var lc := Color(0.03, 0.03, 0.03, 0.95)
		draw_line(Vector2(0.0, c.y), Vector2(c.x - 14.0, c.y), lc, 1.5)
		draw_line(Vector2(c.x + 14.0, c.y), Vector2(size.x, c.y), lc, 1.5)
		draw_line(Vector2(c.x, 0.0), Vector2(c.x, c.y - 14.0), lc, 1.5)
		draw_line(Vector2(c.x, c.y + 14.0), Vector2(c.x, size.y), lc, 1.5)
		draw_line(Vector2(c.x - 9.0, c.y), Vector2(c.x + 9.0, c.y), lc, 1.5, true)
		draw_line(Vector2(c.x, c.y - 9.0), Vector2(c.x, c.y + 9.0), lc, 1.5, true)
		draw_arc(c, r * 1.06, 0.0, TAU, 64, Color(0.0, 0.0, 0.0, 0.6), 10.0, true)


func _ready() -> void:
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = Game.ui_theme()
	add_child(_root)
	_build_crosshair()
	_build_top()
	_build_banner()
	_build_health()
	_build_ammo()
	_build_slots()
	_build_feed()
	_build_pause_button()
	_build_damage()
	_scope = ScopeOverlay.new()
	_scope.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope.visible = false
	_scope.resized.connect(_scope.queue_redraw)
	_root.add_child(_scope)
	_build_results()
	_build_pause()


# --- Builders ---

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.75))
	l.add_theme_constant_override("outline_size", maxi(4, size / 6))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _panel_style(color: Color, radius: int, border: Color = Color(1, 1, 1, 0.12)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.anti_aliasing = true
	return sb


func _button(text: String, min_size: Vector2, font_size: int, color: Color = Color(0.16, 0.18, 0.21, 0.9)) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", _panel_style(color, 8, Color(1, 1, 1, 0.22)))
	b.add_theme_stylebox_override("hover", _panel_style(color.lightened(0.12), 8, Color(1, 1, 1, 0.4)))
	b.add_theme_stylebox_override("pressed", _panel_style(color.lightened(0.28), 8, Color(1, 1, 1, 0.6)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func _build_crosshair() -> void:
	_crosshair = Control.new()
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_crosshair)
	for r in [Rect2(-1.5, -15, 3, 8), Rect2(-1.5, 7, 3, 8), Rect2(-15, -1.5, 8, 3), Rect2(7, -1.5, 8, 3), Rect2(-1.5, -1.5, 3, 3)]:
		var c := ColorRect.new()
		c.color = Color(1.0, 1.0, 1.0, 0.92)
		c.position = r.position
		c.size = r.size
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(c)
	# Hit marker: four short diagonal bars around the centre.
	_hit = Control.new()
	_hit.anchor_left = 0.5
	_hit.anchor_top = 0.5
	_hit.anchor_right = 0.5
	_hit.anchor_bottom = 0.5
	_hit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit.visible = false
	_root.add_child(_hit)
	for i in 4:
		var ang := PI * 0.25 + i * PI * 0.5
		var bar := ColorRect.new()
		bar.size = Vector2(15, 3)
		bar.pivot_offset = Vector2(7.5, 1.5)
		bar.position = Vector2(cos(ang), sin(ang)) * 17.0 - bar.size * 0.5
		bar.rotation = ang
		bar.color = Color.WHITE
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hit.add_child(bar)


func _build_top() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -190.0
	panel.offset_right = 190.0
	panel.offset_top = 10.0
	panel.offset_bottom = 70.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.05, 0.07, 0.72), 12, Color(1, 1, 1, 0.14)))
	_root.add_child(panel)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	_blue_lbl = _label("0", 40, GameMode.TEAM_PALETTE[0].lightened(0.25))
	_blue_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_blue_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_blue_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_blue_lbl)
	_timer_lbl = _label("0:00", 36, Color(0.96, 0.95, 0.9))
	_timer_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_timer_lbl)
	_red_lbl = _label("0", 40, GameMode.TEAM_PALETTE[1].lightened(0.2))
	_red_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_red_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_red_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_red_lbl)


func _build_banner() -> void:
	_banner = _label("", 76, Color.WHITE)
	_banner.anchor_left = 0.5
	_banner.anchor_top = 0.5
	_banner.anchor_right = 0.5
	_banner.anchor_bottom = 0.5
	_banner.offset_left = -520.0
	_banner.offset_right = 520.0
	_banner.offset_top = -240.0
	_banner.offset_bottom = -80.0
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.visible = false
	_root.add_child(_banner)
	_sub = _label("", 38, Color.WHITE)
	_sub.anchor_left = 0.5
	_sub.anchor_top = 0.5
	_sub.anchor_right = 0.5
	_sub.anchor_bottom = 0.5
	_sub.offset_left = -520.0
	_sub.offset_right = 520.0
	_sub.offset_top = -76.0
	_sub.offset_bottom = -8.0
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.visible = false
	_root.add_child(_sub)


func _build_health() -> void:
	_health_lbl = _label("100", 30, Color(0.92, 0.96, 0.92))
	_health_lbl.anchor_top = 1.0
	_health_lbl.anchor_bottom = 1.0
	_health_lbl.offset_left = 36.0
	_health_lbl.offset_right = 336.0
	_health_lbl.offset_top = -378.0
	_health_lbl.offset_bottom = -340.0
	_root.add_child(_health_lbl)
	_health_bar = ProgressBar.new()
	_health_bar.anchor_top = 1.0
	_health_bar.anchor_bottom = 1.0
	_health_bar.offset_left = 36.0
	_health_bar.offset_right = 336.0
	_health_bar.offset_top = -338.0
	_health_bar.offset_bottom = -316.0
	_health_bar.max_value = 100.0
	_health_bar.value = 100.0
	_health_bar.show_percentage = false
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_bar.add_theme_stylebox_override("background", _panel_style(Color(0.02, 0.03, 0.04, 0.6), 5, Color(1, 1, 1, 0.15)))
	_health_bar.add_theme_stylebox_override("fill", _panel_style(Color(0.36, 0.8, 0.46, 0.95), 5, Color(0, 0, 0, 0)))
	_root.add_child(_health_bar)


func _build_ammo() -> void:
	_ammo_lbl = _label("", 46, Color(0.96, 0.95, 0.9))
	_ammo_lbl.anchor_left = 1.0
	_ammo_lbl.anchor_right = 1.0
	_ammo_lbl.anchor_top = 1.0
	_ammo_lbl.anchor_bottom = 1.0
	_ammo_lbl.offset_left = -420.0
	_ammo_lbl.offset_right = -24.0
	_ammo_lbl.offset_top = -412.0
	_ammo_lbl.offset_bottom = -356.0
	_ammo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(_ammo_lbl)
	_weapon_lbl = _label("", 21, Color(0.86, 0.86, 0.82))
	_weapon_lbl.anchor_left = 1.0
	_weapon_lbl.anchor_right = 1.0
	_weapon_lbl.anchor_top = 1.0
	_weapon_lbl.anchor_bottom = 1.0
	_weapon_lbl.offset_left = -470.0
	_weapon_lbl.offset_right = -24.0
	_weapon_lbl.offset_top = -354.0
	_weapon_lbl.offset_bottom = -328.0
	_weapon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(_weapon_lbl)


func _build_slots() -> void:
	var box := HBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = -170.0
	box.offset_right = 170.0
	box.offset_top = -62.0
	box.offset_bottom = -14.0
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	for i in 2:
		var b := _button("", Vector2(150, 44), 19, Color(0.08, 0.09, 0.11, 0.6))
		b.clip_text = true
		var slot := i
		b.pressed.connect(func() -> void:
			if _input != null:
				_input.select_slot(slot))
		box.add_child(b)
		_slot_btns.append(b)


func _build_feed() -> void:
	_kill_feed = VBoxContainer.new()
	_kill_feed.anchor_left = 1.0
	_kill_feed.anchor_right = 1.0
	_kill_feed.offset_left = -520.0
	_kill_feed.offset_right = -18.0
	_kill_feed.offset_top = 84.0
	_kill_feed.offset_bottom = 320.0
	_kill_feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	_kill_feed.add_theme_constant_override("separation", 2)
	_kill_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_kill_feed)


func _build_pause_button() -> void:
	_pause_btn = _button("II", Vector2(58, 56), 24, Color(0.08, 0.09, 0.11, 0.55))
	_pause_btn.anchor_left = 1.0
	_pause_btn.anchor_right = 1.0
	_pause_btn.offset_left = -76.0
	_pause_btn.offset_right = -18.0
	_pause_btn.offset_top = 14.0
	_pause_btn.offset_bottom = 70.0
	_pause_btn.pressed.connect(func() -> void: pause_pressed.emit())
	_root.add_child(_pause_btn)


func _build_damage() -> void:
	_damage = ColorRect.new()
	_damage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_damage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage.color = Color(0.75, 0.05, 0.05, 0.0)
	_root.add_child(_damage)


func _overlay_base() -> Array:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.visible = false
	_root.add_child(layer)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.04, 0.88)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.08, 0.1, 0.96), 16, Color(1, 1, 1, 0.16)))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for m in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(m, 20)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)
	return [layer, vbox, panel]


func _build_results() -> void:
	var parts := _overlay_base()
	_results = parts[0]
	var vbox: VBoxContainer = parts[1]
	_results_title = _label("", 64, Color.WHITE)
	_results_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_results_title)
	_results_score = _label("", 46, Color(0.96, 0.95, 0.9))
	_results_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_results_score)
	_results_grid = GridContainer.new()
	_results_grid.columns = 4
	_results_grid.add_theme_constant_override("h_separation", 44)
	_results_grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(_results_grid)
	_results_note = _label("", 22, Color(0.75, 0.75, 0.72))
	_results_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_results_note)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	vbox.add_child(row)
	var again := _button(Game.t("AGAIN"), Vector2(240, 60), 26, Color(0.2, 0.36, 0.24, 0.95))
	again.pressed.connect(func() -> void: again_pressed.emit())
	row.add_child(again)
	var menu := _button(Game.t("MENU"), Vector2(240, 60), 26)
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	row.add_child(menu)


func _build_pause() -> void:
	var parts := _overlay_base()
	_pause = parts[0]
	_pause_panel = parts[2]
	var vbox: VBoxContainer = parts[1]
	vbox.add_theme_constant_override("separation", 8)
	var title := _label(Game.t("PAUSED"), 34, Color.WHITE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var resume := _button(Game.t("RESUME"), Vector2(320, 46), 23, Color(0.2, 0.36, 0.24, 0.95))
	resume.pressed.connect(func() -> void: resume_pressed.emit())
	vbox.add_child(resume)
	var menu := _button(Game.t("MENU"), Vector2(320, 46), 23)
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	vbox.add_child(menu)
	_build_touch_settings(vbox)
	# Scoreboard: a separate small panel shown while Tab is held.
	_board = Control.new()
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.visible = false
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_board)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.06, 0.08, 0.9), 14, Color(1, 1, 1, 0.16)))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for m in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(m, 22)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	margin.add_child(v)
	_board_title = _label(Game.t("SCOREBOARD"), 30, Color.WHITE)
	_board_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_board_title)
	_board_grid = GridContainer.new()
	_board_grid.columns = 5
	_board_grid.add_theme_constant_override("h_separation", 34)
	v.add_child(_board_grid)


# --- Runtime API used by the match scene ---

## Touch settings inside the pause panel (phones only), in two columns.
## Left column: sensitivity, ADS sensitivity, firing sensitivity, gyro
## sensitivity, opacity (− / +). Right column: auto sprint, aim assist,
## gyroscope aim, gyro only when aiming, invert gyro horizontal / vertical,
## hold to aim, left-handed layout, fixed joystick, the layout editor and a
## layout reset.
func _build_touch_settings(vbox: VBoxContainer) -> void:
	_touch_box = VBoxContainer.new()
	_touch_box.visible = false
	_touch_box.add_theme_constant_override("separation", 6)
	vbox.add_child(_touch_box)
	var cap := _label(Game.t("TOUCH_SETTINGS"), 21, Color(0.85, 0.86, 0.82))
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_touch_box.add_child(cap)
	var cols := HBoxContainer.new()
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	cols.add_theme_constant_override("separation", 18)
	_touch_box.add_child(cols)
	var sliders := VBoxContainer.new()
	sliders.add_theme_constant_override("separation", 6)
	cols.add_child(sliders)
	var toggles := VBoxContainer.new()
	toggles.add_theme_constant_override("separation", 3)
	cols.add_child(toggles)
	_sens_lbl = _slider_row(sliders, func(dir: int) -> void: _change_sens(dir))
	_ads_lbl = _slider_row(sliders, func(dir: int) -> void: _change_ads_sens(dir))
	_fire_lbl = _slider_row(sliders, func(dir: int) -> void: _change_fire_sens(dir))
	_gyro_lbl = _slider_row(sliders, func(dir: int) -> void: _change_gyro_sens(dir))
	_op_lbl = _slider_row(sliders, func(dir: int) -> void: _change_opacity(dir))
	_auto_btn = _toggle_row(toggles, func() -> void: _toggle_touch("set_auto_sprint", "auto_sprint"))
	_assist_btn = _toggle_row(toggles, func() -> void: _toggle_touch("set_aim_assist", "aim_assist"))
	_gyro_btn = _toggle_row(toggles, func() -> void: _toggle_touch("set_gyro", "gyro"))
	_gyro_scope_btn = _toggle_row(toggles, func() -> void: _toggle_touch("set_gyro_scope_only", "gyro_scope_only"))
	_gyro_inv_h_btn = _toggle_row(toggles, func() -> void: _toggle_touch("set_gyro_invert_h", "gyro_invert_h"))
	_gyro_inv_v_btn = _toggle_row(toggles, func() -> void: _toggle_touch("set_gyro_invert_v", "gyro_invert_v"))
	_ads_hold_btn = _toggle_row(toggles, func() -> void: _toggle_touch("set_ads_hold", "ads_hold"))
	_left_btn = _toggle_row(toggles, func() -> void: _toggle_touch("set_left_handed", "left_handed"))
	_fixed_btn = _toggle_row(toggles, func() -> void: _toggle_touch("set_fixed_stick", "fixed_stick"))
	var edit := _button(Game.t("TOUCH_EDIT"), Vector2(356, 38), 19, Color(0.18, 0.30, 0.46, 0.95))
	edit.clip_text = true
	edit.pressed.connect(func() -> void: edit_layout_pressed.emit())
	toggles.add_child(edit)
	var reset := _button(Game.t("TOUCH_RESET"), Vector2(356, 34), 18)
	reset.clip_text = true
	reset.pressed.connect(func() -> void:
		if _touch != null:
			_touch.reset_layout())
	toggles.add_child(reset)


func _slider_row(parent: VBoxContainer, on_step: Callable) -> Label:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var minus := _button("−", Vector2(48, 38), 22)
	minus.pressed.connect(func() -> void: on_step.call(-1))
	row.add_child(minus)
	var lbl := _label("", 19, Color(0.95, 0.95, 0.92))
	lbl.custom_minimum_size.x = 246
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	var plus := _button("+", Vector2(48, 38), 22)
	plus.pressed.connect(func() -> void: on_step.call(1))
	row.add_child(plus)
	return lbl


func _toggle_row(parent: VBoxContainer, on_press: Callable, height: int = 32) -> Button:
	var b := _button("", Vector2(356, height), 18)
	b.clip_text = true
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _toggle_touch(setter: String, getter: String) -> void:
	if _touch == null:
		return
	_touch.call(setter, not bool(_touch.call(getter)))
	refresh_touch_labels()


func _change_sens(dir: int) -> void:
	if _touch == null:
		return
	_touch.bump_sensitivity(dir)
	refresh_touch_labels()


func _change_ads_sens(dir: int) -> void:
	if _touch == null:
		return
	_touch.bump_ads_sensitivity(dir)
	refresh_touch_labels()


func _change_fire_sens(dir: int) -> void:
	if _touch == null:
		return
	_touch.bump_fire_sensitivity(dir)
	refresh_touch_labels()


func _change_gyro_sens(dir: int) -> void:
	if _touch == null:
		return
	_touch.bump_gyro_sensitivity(dir)
	refresh_touch_labels()


func _change_opacity(dir: int) -> void:
	if _touch == null:
		return
	_touch.bump_opacity(dir)
	refresh_touch_labels()


func refresh_touch_labels() -> void:
	if _touch == null or _sens_lbl == null:
		return
	_sens_lbl.text = "%s: %d%%" % [Game.t("TOUCH_SENS"), roundi(_touch.sensitivity() * 100.0)]
	_ads_lbl.text = "%s: %d%%" % [Game.t("TOUCH_ADS_SENS"), roundi(_touch.ads_sensitivity() * 100.0)]
	_fire_lbl.text = "%s: %d%%" % [Game.t("TOUCH_FIRE_SENS"), roundi(_touch.fire_sensitivity() * 100.0)]
	_gyro_lbl.text = "%s: %d%%" % [Game.t("TOUCH_GYRO_SENS"), roundi(_touch.gyro_sensitivity() * 100.0)]
	_op_lbl.text = "%s: %d%%" % [Game.t("TOUCH_OPACITY"), roundi(_touch.opacity() * 100.0)]
	var rows := [
		[_auto_btn, "TOUCH_AUTO_SPRINT", _touch.auto_sprint()],
		[_assist_btn, "TOUCH_ASSIST", _touch.aim_assist()],
		[_gyro_btn, "TOUCH_GYRO", _touch.gyro()],
		[_gyro_scope_btn, "TOUCH_GYRO_SCOPE", _touch.gyro_scope_only()],
		[_gyro_inv_h_btn, "TOUCH_GYRO_INV_H", _touch.gyro_invert_h()],
		[_gyro_inv_v_btn, "TOUCH_GYRO_INV_V", _touch.gyro_invert_v()],
		[_ads_hold_btn, "TOUCH_ADS_HOLD", _touch.ads_hold()],
		[_left_btn, "TOUCH_LEFT_HANDED", _touch.left_handed()],
		[_fixed_btn, "TOUCH_FIXED_STICK", _touch.fixed_stick()],
	]
	for r: Array in rows:
		(r[0] as Button).text = "%s: %s" % [Game.t(str(r[1])), Game.t("TOUCH_ON" if bool(r[2]) else "TOUCH_OFF")]


func bind_touch(touch: TouchControls) -> void:
	_touch = touch
	refresh_touch_labels()


## True when this touch belongs to a HUD control (the pause button): the
## touch layer lets it pass through instead of using it as look or fire.
func touch_blocks(pos: Vector2) -> bool:
	return _pause_btn.visible and _pause_btn.get_global_rect().grow(10.0).has_point(pos)


## Index of the weapon chip under `pos`, or -1.
func slot_at(pos: Vector2) -> int:
	for i in _slot_btns.size():
		var b := _slot_btns[i]
		if b.visible and b.get_global_rect().grow(8.0).has_point(pos):
			return i
	return -1


func bind_input(input: InputAdapter) -> void:
	_input = input


func set_touch_mode(on: bool) -> void:
	_touch_mode = on
	if _input == null:
		return
	for i in _slot_btns.size():
		_slot_btns[i].set_meta("touch", on)
	_feed_max_rows = 3 if on else FEED_ROWS
	# Keep the health and ammo readouts clear of the thumbs and the buttons.
	_health_lbl.offset_top = -436.0 if on else -378.0
	_health_lbl.offset_bottom = -398.0 if on else -340.0
	_health_bar.offset_top = -396.0 if on else -338.0
	_health_bar.offset_bottom = -374.0 if on else -316.0
	_ammo_lbl.offset_top = -548.0 if on else -412.0
	_ammo_lbl.offset_bottom = -496.0 if on else -356.0
	_weapon_lbl.offset_top = -492.0 if on else -354.0
	_weapon_lbl.offset_bottom = -466.0 if on else -328.0
	if on:
		# A larger pause target for a thumb.
		_pause_btn.offset_left = -96.0
		_pause_btn.offset_top = 12.0
		_pause_btn.offset_bottom = 84.0
		_pause_btn.add_theme_font_size_override("font_size", 30)
	refresh_touch_labels()


func set_top(phase: int, secs_left: int, blue: int, red: int, total_secs: int) -> void:
	_blue_lbl.text = str(blue)
	_red_lbl.text = str(red)
	var show_secs := total_secs if phase == MatchPhase.COUNTDOWN else secs_left
	_timer_lbl.text = "%d:%02d" % [show_secs / 60, show_secs % 60]


func set_banner(text: String, color: Color = Color.WHITE) -> void:
	if text.is_empty():
		if _banner.visible:
			_banner.visible = false
		return
	if _banner.text != text or _banner.visible == false:
		_banner.text = text
		_banner.visible = true
	_banner.add_theme_color_override("font_color", color)


func set_sub(text: String) -> void:
	if text.is_empty():
		if _sub.visible:
			_sub.visible = false
		return
	if _sub.text != text or not _sub.visible:
		_sub.text = text
		_sub.visible = true


func refresh_local(s: PlayerSimState, weapon: WeaponData, slot: int) -> void:
	_health_bar.value = clampf(s.health, 0.0, 100.0)
	_health_lbl.text = str(ceili(maxf(s.health, 0.0)))
	if weapon == null:
		_ammo_lbl.text = ""
		_weapon_lbl.text = ""
	else:
		if weapon.id == &"melee":
			_ammo_lbl.text = "—"
		elif s.weapon_slot < s.mag.size():
			_ammo_lbl.text = "%d / %d" % [s.mag[s.weapon_slot], s.reserve[s.weapon_slot]]
		_weapon_lbl.text = "%s   •   %s ×%d" % [Game.weapon_name(weapon.id), Game.t("BTN_GRENADE"), s.grenades]
	for i in _slot_btns.size():
		var b := _slot_btns[i]
		if i < s.weapons.size():
			b.visible = true
			var w := Weapons.at(s.weapons[i])
			var t := Game.weapon_name(w.id) if w != null else ""
			if b.text != t:
				b.text = t
			b.modulate = Color(1.0, 0.93, 0.7, 1.0) if i == slot else Color(0.8, 0.8, 0.8, 0.75)
		else:
			b.visible = false


func hit_marker(headshot: bool, killed: bool) -> void:
	_hit.visible = true
	_hit_until = Time.get_ticks_msec() + 170
	var c := Color(1.0, 1.0, 1.0)
	if killed:
		c = Color(1.0, 0.3, 0.25)
	elif headshot:
		c = Color(1.0, 0.85, 0.35)
	for bar in _hit.get_children():
		(bar as ColorRect).color = c


func damage_flash() -> void:
	_damage_alpha = minf(_damage_alpha + 0.42, 0.65)


func add_kill(killer_name: String, killer_team: int, weapon: WeaponData, victim_name: String,
		victim_team: int, headshot: bool, local_killer: bool, local_victim: bool) -> void:
	var wname := Game.weapon_name(weapon.id) if weapon != null else ""
	if headshot:
		wname += " ★"
	var text := ""
	if killer_name.is_empty():
		text = "%s  [%s]" % [victim_name, wname]
	else:
		text = Game.t("KILL_FEED") % [killer_name, wname, victim_name]
	var col := Color(0.9, 0.9, 0.86)
	if local_killer:
		col = Color(1.0, 0.86, 0.4)
	elif local_victim:
		col = Color(1.0, 0.45, 0.4)
	elif killer_team == GameMode.TEAM_RED and victim_team == GameMode.TEAM_BLUE:
		col = Color(0.95, 0.72, 0.68)
	elif killer_team == GameMode.TEAM_BLUE:
		col = Color(0.72, 0.86, 1.0)
	var l := _label(text, 21, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_kill_feed.add_child(l)
	_kill_rows.append({"label": l, "until": Time.get_ticks_msec() + int(FEED_SECONDS * 1000.0)})
	while _kill_rows.size() > _feed_max_rows:
		var old: Dictionary = _kill_rows.pop_front()
		(old.label as Label).queue_free()


func set_scope(overlay_visible: bool) -> void:
	if _scope.visible != overlay_visible:
		_scope.visible = overlay_visible
		if overlay_visible:
			_scope.queue_redraw()
	_crosshair.visible = not overlay_visible


func set_board(rows: Array, local_id: int, visible_now: bool) -> void:
	if _board.visible != visible_now:
		_board.visible = visible_now
	if not visible_now:
		return
	for c in _board_grid.get_children():
		c.queue_free()
	for title in [Game.t("COL_NAME"), Game.t("COL_KILLS"), Game.t("COL_DEATHS"), Game.t("COL_ASSISTS"), ""]:
		_board_grid.add_child(_label(title, 22, Color(0.7, 0.72, 0.75)))
	for r in rows:
		var team_col: Color = GameMode.team_color(r.team)
		var nm: String = r.name if r.id != local_id else "%s (%s)" % [r.name, Game.t("YOU")]
		var name_lbl := _label(nm, 24, team_col.lightened(0.35) if r.id != local_id else Color(1.0, 0.88, 0.5))
		name_lbl.custom_minimum_size.x = 190
		_board_grid.add_child(name_lbl)
		for v in [r.kills, r.deaths, r.assists]:
			var l := _label(str(v), 24, Color(0.92, 0.92, 0.9))
			l.custom_minimum_size.x = 60
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_board_grid.add_child(l)
		_board_grid.add_child(_label("", 24, Color.WHITE))


## While the tree is paused the match node gets no input, so the HUD closes the
## pause menu itself when Esc (ui_cancel) is pressed again.
func _unhandled_input(event: InputEvent) -> void:
	if _pause != null and _pause.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		resume_pressed.emit()


func show_pause(paused: bool) -> void:
	_pause.visible = paused
	if paused:
		_board.visible = false
		_crosshair.visible = false
		refresh_touch_labels()
	else:
		_crosshair.visible = not _scope.visible
	_touch_box.visible = paused and _touch_mode


func show_results(results: Dictionary) -> void:
	_banner.visible = false
	_sub.visible = false
	_crosshair.visible = false
	_scope.visible = false
	_hit.visible = false
	_pause.visible = false
	_board.visible = false
	_results.visible = true
	var winner: int = results.winner_team
	if winner == GameMode.TEAM_BLUE:
		_results_title.text = Game.t("VICTORY")
		_results_title.add_theme_color_override("font_color", GameMode.TEAM_PALETTE[0].lightened(0.3))
	elif winner == GameMode.TEAM_RED:
		_results_title.text = Game.t("DEFEAT")
		_results_title.add_theme_color_override("font_color", GameMode.TEAM_PALETTE[1].lightened(0.2))
	else:
		_results_title.text = Game.t("DRAW")
		_results_title.add_theme_color_override("font_color", Color(0.92, 0.92, 0.9))
	var scores: Array = results.team_scores
	_results_score.text = Game.t("HUD_SCORE") % [scores[0], scores[1]]
	for c in _results_grid.get_children():
		c.queue_free()
	for title in [Game.t("COL_NAME"), Game.t("COL_KILLS"), Game.t("COL_DEATHS"), Game.t("COL_ASSISTS")]:
		var h := _label(title, 22, Color(0.7, 0.72, 0.75))
		h.custom_minimum_size.x = 150 if title == Game.t("COL_NAME") else 80
		_results_grid.add_child(h)
	for r in results.rows:
		var is_me: bool = not r.bot
		var nm: String = r.name + (" (%s)" % Game.t("YOU") if is_me else "")
		var col: Color = GameMode.team_color(r.team).lightened(0.35)
		var name_lbl := _label(nm, 26, Color(1.0, 0.88, 0.5) if is_me else col)
		name_lbl.custom_minimum_size.x = 170
		_results_grid.add_child(name_lbl)
		for v in [r.kills, r.deaths, r.assists]:
			var l := _label(str(v), 26, Color(0.94, 0.94, 0.92))
			l.custom_minimum_size.x = 80
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_results_grid.add_child(l)


func _process(delta: float) -> void:
	if _hit.visible and Time.get_ticks_msec() >= _hit_until:
		_hit.visible = false
	if _damage_alpha > 0.0:
		_damage_alpha = maxf(_damage_alpha - delta * 1.3, 0.0)
		_damage.color.a = _damage_alpha
	var now := Time.get_ticks_msec()
	for i in range(_kill_rows.size() - 1, -1, -1):
		var row: Dictionary = _kill_rows[i]
		var left: int = row.until - now
		if left <= 0:
			(row.label as Label).queue_free()
			_kill_rows.remove_at(i)
		elif left < 800:
			(row.label as Label).modulate.a = left / 800.0
