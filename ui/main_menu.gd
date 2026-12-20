extends Control
## Main menu: choose team size (1v1, 2v2, 3v3), match time (1-8 min), map,
## primary weapon, bot difficulty and language (Arabic / English), then start.

const MATCH_SCENE := "res://game/match.tscn"
const TEAM_LABELS := ["1 vs 1", "2 vs 2", "3 vs 3"]

var _team_opt: OptionButton
var _time_opt: OptionButton
var _map_opt: OptionButton
var _primary_opt: OptionButton
var _diff_opt: OptionButton
var _lang_opt: OptionButton
var _start_btn: Button
var _title: Label
var _subtitle: Label
var _row_labels: Dictionary = {}  ## key -> Label
var _grid: GridContainer
var _music: AudioStreamPlayer

const MUSIC_PATH := "res://assets/audio/music/menu_theme.ogg"
const BG_PATH := "res://assets/ui/menu_bg.png"


func _ready() -> void:
	theme = Game.ui_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	_start_music()
	_fill_options()
	Game.language_changed.connect(_apply_texts)
	_apply_texts()


func _build() -> void:
	# Key art rendered in Blender (docs/previews/keyart_outpost.png) behind a
	# dark cinematic shade so the controls stay readable.
	var bg := TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BG_PATH):
		bg.texture = load(BG_PATH)
	add_child(bg)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.025, 0.03, 0.58)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var band := ColorRect.new()
	band.anchor_right = 1.0
	band.anchor_bottom = 0.5
	band.color = Color(0.0, 0.0, 0.0, 0.28)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(band)
	var accent := ColorRect.new()
	accent.anchor_left = 0.5
	accent.anchor_right = 0.5
	accent.anchor_top = 0.06
	accent.anchor_bottom = 0.94
	accent.offset_left = -1.5
	accent.offset_right = 1.5
	accent.color = Color(0.85, 0.72, 0.42, 0.45)
	add_child(accent)

	# Scroll container: on short screens (phones with system bars) every row and
	# the Start button stay reachable. On tall screens the column is centered.
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	scroll.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	_title = Label.new()
	_title.text = "HOTZONE"
	_title.add_theme_font_size_override("font_size", 72)
	_title.add_theme_color_override("font_color", Color(0.94, 0.9, 0.82))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_title)
	_subtitle = Label.new()
	_subtitle.add_theme_font_size_override("font_size", 22)
	_subtitle.add_theme_color_override("font_color", Color(0.7, 0.68, 0.62))
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	vbox.add_child(spacer)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 22)
	_grid.add_theme_constant_override("v_separation", 8)
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(_grid)

	_team_opt = _add_option("L_TEAM")
	_time_opt = _add_option("L_TIME")
	_map_opt = _add_option("L_MAP")
	_primary_opt = _add_option("L_PRIMARY")
	_diff_opt = _add_option("L_DIFFICULTY")
	_lang_opt = _add_option("L_LANGUAGE")

	var spacer2 := Control.new()
	spacer2.custom_minimum_size = Vector2(0, 6)
	vbox.add_child(spacer2)

	_start_btn = _big_button("START", Color(0.74, 0.52, 0.2, 0.95))
	_start_btn.pressed.connect(_on_start)
	vbox.add_child(_start_btn)
	if not OS.has_feature("mobile"):
		var quit := Button.new()
		quit.text = "Quit"
		quit.focus_mode = Control.FOCUS_NONE
		quit.custom_minimum_size = Vector2(300, 40)
		quit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		quit.add_theme_font_size_override("font_size", 22)
		quit.add_theme_color_override("font_color", Color(0.7, 0.7, 0.68))
		quit.pressed.connect(func() -> void: get_tree().quit())
		vbox.add_child(quit)


func _start_music() -> void:
	if not ResourceLoader.exists(MUSIC_PATH):
		return
	var st: AudioStream = load(MUSIC_PATH)
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	_music = AudioStreamPlayer.new()
	_music.stream = st
	_music.volume_db = -15.0
	add_child(_music)
	_music.play()


func _add_option(key: String) -> OptionButton:
	var lbl := Label.new()
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", Color(0.88, 0.86, 0.8))
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_grid.add_child(lbl)
	_row_labels[key] = lbl
	var opt := OptionButton.new()
	opt.focus_mode = Control.FOCUS_NONE
	opt.custom_minimum_size = Vector2(360, 46)
	opt.add_theme_font_size_override("font_size", 22)
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(opt)
	return opt


func _big_button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(400, 58)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 30)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", sb)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = color.lightened(0.15)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func _clear(opt: OptionButton) -> void:
	opt.clear()


func _fill_options() -> void:
	var o := Game.opts
	# Team size: 1v1, 2v2, 3v3
	_clear(_team_opt)
	for i in 3:
		_team_opt.add_item(TEAM_LABELS[i], i + 1)
	_team_opt.select(clampi(int(o.team_size) - 1, 0, 2))
	_team_opt.item_selected.connect(func(idx: int) -> void: _set_opt("team_size", idx + 1))
	# Match time: 1..8 minutes
	_clear(_time_opt)
	for i in GameMode.DURATIONS.size():
		_time_opt.add_item("", GameMode.DURATIONS[i])
		_time_opt.set_item_metadata(i, GameMode.DURATIONS[i])
	_time_opt.select(maxi(GameMode.DURATIONS.find(int(o.minutes)), 0))
	_time_opt.item_selected.connect(func(idx: int) -> void: _set_opt("minutes", GameMode.DURATIONS[idx]))
	# Map
	_clear(_map_opt)
	for i in Maps.LIST.size():
		_map_opt.add_item("", i)
		_map_opt.set_item_disabled(i, not Maps.LIST[i].ready)
	_map_opt.select(Maps.index_of(str(o.map)))
	_map_opt.item_selected.connect(func(idx: int) -> void:
		if Maps.LIST[idx].ready:
			_set_opt("map", Maps.LIST[idx].id))
	# Primary weapon
	_clear(_primary_opt)
	for i in Loadouts.PRIMARIES.size():
		_primary_opt.add_item("", i)
	_primary_opt.select(clampi(int(o.primary), 0, Loadouts.PRIMARIES.size() - 1))
	_primary_opt.item_selected.connect(func(idx: int) -> void: _set_opt("primary", idx))
	# Difficulty
	_clear(_diff_opt)
	for i in 4:
		_diff_opt.add_item("", i)
	_diff_opt.select(clampi(int(o.difficulty), 0, 3))
	_diff_opt.item_selected.connect(func(idx: int) -> void: _set_opt("difficulty", idx))
	# Language
	_clear(_lang_opt)
	_lang_opt.add_item("العربية", 0)
	_lang_opt.add_item("English", 1)
	_lang_opt.select(0 if Game.language == "ar" else 1)
	_lang_opt.item_selected.connect(func(idx: int) -> void: Game.set_language("ar" if idx == 0 else "en"))


func _set_opt(key: String, value: Variant) -> void:
	Game.opts[key] = value
	Game.save()


func _apply_texts() -> void:
	_subtitle.text = Game.t("SUBTITLE")
	for key in _row_labels:
		(_row_labels[key] as Label).text = Game.t(key)
	_start_btn.text = Game.t("START")
	for i in GameMode.DURATIONS.size():
		_time_opt.set_item_text(i, Game.t("MIN_S") % GameMode.DURATIONS[i])
	for i in Maps.LIST.size():
		var m: Dictionary = Maps.LIST[i]
		var nm := Game.t(m.name_key)
		_map_opt.set_item_text(i, nm if m.ready else "%s (%s)" % [nm, Game.t("SOON")])
		_map_opt.set_item_disabled(i, not m.ready)
	for i in Loadouts.PRIMARIES.size():
		_primary_opt.set_item_text(i, Game.weapon_name(Loadouts.PRIMARIES[i].id))
	for i in 4:
		_diff_opt.set_item_text(i, Game.t(["DIFF_EASY", "DIFF_NORMAL", "DIFF_HARD", "DIFF_INSANE"][i]))
	# Keep the current choices after texts changed.
	_team_opt.select(clampi(int(Game.opts.team_size) - 1, 0, 2))
	_time_opt.select(maxi(GameMode.DURATIONS.find(int(Game.opts.minutes)), 0))
	_map_opt.select(Maps.index_of(str(Game.opts.map)))
	_primary_opt.select(clampi(int(Game.opts.primary), 0, Loadouts.PRIMARIES.size() - 1))
	_diff_opt.select(clampi(int(Game.opts.difficulty), 0, 3))
	_lang_opt.select(0 if Game.language == "ar" else 1)


func _on_start() -> void:
	var o := Game.opts
	var cfg := {
		"team_size": clampi(int(o.team_size), 1, 3),
		"minutes": clampi(int(o.minutes), 1, 8),
		"map": str(o.map),
		"primary": clampi(int(o.primary), 0, Loadouts.PRIMARIES.size() - 1),
		"difficulty": clampi(int(o.difficulty), 0, 3),
	}
	Game.set_match(cfg)
	get_tree().change_scene_to_file(MATCH_SCENE)
