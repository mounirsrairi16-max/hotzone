extends Node
## Autoload "Game": language, saved options, the next match's settings and
## the shared UI theme (Cairo font: Arabic + Latin).

signal language_changed

const SAVE_PATH := "user://hotzone.cfg"
const DEFAULT_OPTS := {"team_size": 2, "minutes": 5, "primary": 0, "difficulty": 1, "map": "outpost"}
## Touch control settings, saved on the device. `layout` (button positions and
## sizes) is added by TouchControls when the player edits it.
const TOUCH_DEFAULTS := {
	"sensitivity": 1.0, "ads_sensitivity": 1.0, "fire_sensitivity": 1.0,
	"auto_sprint": true, "aim_assist": true,
	"gyro": false, "gyro_sensitivity": 1.0, "gyro_scope_only": false,
	"gyro_invert_h": false, "gyro_invert_v": false,
	"ads_hold": false, "fixed_stick": false, "left_handed": false,
	"opacity": 0.92,
}
const FONT_PATH := "res://assets/fonts/Cairo.ttf"

var language: String = "ar"
var opts: Dictionary = DEFAULT_OPTS.duplicate()
var touch: Dictionary = TOUCH_DEFAULTS.duplicate()
## What the match scene should start (filled by the menu, read by the match).
var pending: Dictionary = {}

var _theme: Theme

const STRINGS := {
	"en": {
		"SUBTITLE": "Tactical team shooter",
		"L_TEAM": "Team size", "L_TIME": "Match time", "L_MAP": "Map", "L_PRIMARY": "Primary weapon",
		"L_DIFFICULTY": "Bot difficulty", "L_LANGUAGE": "Language",
		"START": "START MATCH", "RESUME": "Resume", "MENU": "Main menu", "AGAIN": "Play again", "QUIT": "Quit",
		"MIN_S": "%d min", "SOON": "soon",
		"TEAM_BLUE": "Blue Team", "TEAM_RED": "Red Team",
		"DIFF_EASY": "Easy", "DIFF_NORMAL": "Normal", "DIFF_HARD": "Hard", "DIFF_INSANE": "Insane",
		"W_AK47": "AK-47", "W_MP5": "MP5", "W_SHOTGUN": "Shotgun",
		"W_M14": "M14", "W_M700": "M700", "W_SUOMI": "Suomi KP",
		"W_LEVER": "Lever Action", "W_M1911": "1911", "W_FRAG": "Frag Grenade", "W_KNIFE": "Combat Knife",
		"MAP_RANGE": "Test Yard", "MAP_OUTPOST": "Desert Outpost", "MAP_DEPOT": "Industrial Depot",
		"MAP_DISTRICT": "City District", "MAP_CAMP": "Mountain Camp",
		"GET_READY": "GET READY", "GO": "GO!", "TIME_UP": "TIME UP",
		"VICTORY": "VICTORY", "DEFEAT": "DEFEAT", "DRAW": "DRAW",
		"YOU": "You", "YOU_DIED": "YOU WERE KILLED", "RESPAWN_IN": "Respawn in %d",
		"KILL_FEED": "%s  [%s]  %s", "PAUSED": "PAUSED", "SCOREBOARD": "SCOREBOARD",
		"COL_NAME": "Name", "COL_KILLS": "Kills", "COL_DEATHS": "Deaths", "COL_ASSISTS": "Assists",
		"BTN_FIRE": "FIRE", "BTN_AIM": "AIM", "BTN_JUMP": "JUMP", "BTN_CROUCH": "CROUCH",
		"BTN_RELOAD": "RELOAD", "BTN_SWITCH": "SWAP", "BTN_GRENADE": "NADE", "BTN_KNIFE": "KNIFE",
		"TOUCH_SETTINGS": "Touch controls", "TOUCH_SENS": "Sensitivity", "TOUCH_AUTO_SPRINT": "Auto sprint",
		"TOUCH_ASSIST": "Aim assist", "TOUCH_EDIT": "Edit button layout", "TOUCH_RESET": "Reset layout",
		"TOUCH_GYRO": "Gyroscope aim", "TOUCH_GYRO_SENS": "Gyro sensitivity",
		"TOUCH_ADS_SENS": "ADS sensitivity", "TOUCH_FIRE_SENS": "Firing sensitivity", "TOUCH_OPACITY": "Opacity",
		"TOUCH_GYRO_SCOPE": "Gyro only when aiming", "TOUCH_GYRO_INV_H": "Invert gyro horizontal",
		"TOUCH_GYRO_INV_V": "Invert gyro vertical", "TOUCH_ADS_HOLD": "Hold to aim (ADS)",
		"TOUCH_LEFT_HANDED": "Left-handed layout", "TOUCH_FIXED_STICK": "Fixed joystick",
		"TOUCH_DONE": "Done", "TOUCH_ON": "On", "TOUCH_OFF": "Off",
		"TOUCH_EDIT_HINT": "Drag any button to move it. Select a button, then use − and + to resize it. The second row sets button opacity.",
		"HUD_SCORE": "%d : %d", "LOADING": "Loading...",
	},
	"ar": {
		"SUBTITLE": "لعبة تصويب تكتيكية جماعية",
		"L_TEAM": "حجم الفريق", "L_TIME": "مدة المباراة", "L_MAP": "الخريطة", "L_PRIMARY": "السلاح الأساسي",
		"L_DIFFICULTY": "صعوبة البوتات", "L_LANGUAGE": "اللغة",
		"START": "ابدأ المعركة", "RESUME": "متابعة", "MENU": "القائمة الرئيسية", "AGAIN": "العب مرة أخرى", "QUIT": "خروج",
		"MIN_S": "%d دقيقة", "SOON": "قريبًا",
		"TEAM_BLUE": "الفريق الأزرق", "TEAM_RED": "الفريق الأحمر",
		"DIFF_EASY": "سهل", "DIFF_NORMAL": "عادي", "DIFF_HARD": "صعب", "DIFF_INSANE": "مستحيل",
		"W_AK47": "AK-47", "W_MP5": "MP5", "W_SHOTGUN": "بندقية خرطوش",
		"W_M14": "M14", "W_M700": "M700", "W_SUOMI": "Suomi KP",
		"W_LEVER": "Lever Action", "W_M1911": "1911", "W_FRAG": "قنبلة يدوية", "W_KNIFE": "سكين قتال",
		"MAP_RANGE": "ساحة الاختبار", "MAP_OUTPOST": "الموقع الصحراوي", "MAP_DEPOT": "المستودع الصناعي",
		"MAP_DISTRICT": "الحي الحضري", "MAP_CAMP": "المعسكر الجبلي",
		"GET_READY": "استعد", "GO": "ابدأ!", "TIME_UP": "انتهى الوقت",
		"VICTORY": "انتصار", "DEFEAT": "هزيمة", "DRAW": "تعادل",
		"YOU": "أنت", "YOU_DIED": "لقد قُتلت", "RESPAWN_IN": "العودة بعد %d",
		"KILL_FEED": "%s  [%s]  %s", "PAUSED": "إيقاف مؤقت", "SCOREBOARD": "لوحة النتائج",
		"COL_NAME": "الاسم", "COL_KILLS": "قتلات", "COL_DEATHS": "وفيات", "COL_ASSISTS": "مساعدات",
		"BTN_FIRE": "إطلاق", "BTN_AIM": "تصويب", "BTN_JUMP": "قفز", "BTN_CROUCH": "انحناء",
		"BTN_RELOAD": "تلقيم", "BTN_SWITCH": "تبديل", "BTN_GRENADE": "قنبلة", "BTN_KNIFE": "سكين",
		"TOUCH_SETTINGS": "التحكم باللمس", "TOUCH_SENS": "الحساسية", "TOUCH_AUTO_SPRINT": "الجري التلقائي",
		"TOUCH_ASSIST": "مساعدة التصويب", "TOUCH_EDIT": "تعديل أماكن الأزرار", "TOUCH_RESET": "إعادة ضبط الأزرار",
		"TOUCH_GYRO": "التصويب بالجايروسكوب", "TOUCH_GYRO_SENS": "حساسية الجايروسكوب",
		"TOUCH_ADS_SENS": "حساسية التصويب", "TOUCH_FIRE_SENS": "حساسية الإطلاق", "TOUCH_OPACITY": "الشفافية",
		"TOUCH_GYRO_SCOPE": "الجايروسكوب عند التصويب", "TOUCH_GYRO_INV_H": "عكس الجايرو الأفقي",
		"TOUCH_GYRO_INV_V": "عكس الجايرو العمودي", "TOUCH_ADS_HOLD": "الإمساك للتصويب",
		"TOUCH_LEFT_HANDED": "وضع اليد اليسرى", "TOUCH_FIXED_STICK": "عصا حركة ثابتة",
		"TOUCH_DONE": "تم", "TOUCH_ON": "مفعّل", "TOUCH_OFF": "متوقف",
		"TOUCH_EDIT_HINT": "اسحب أي زر لتغيير مكانه. اختر زرًا ثم استخدم − و + لتغيير حجمه، والصف الثاني لتغيير شفافية الأزرار.",
		"HUD_SCORE": "%d : %d", "LOADING": "جاري التحميل...",
	},
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var font: Font = load(FONT_PATH)
	_theme = Theme.new()
	if font != null:
		_theme.default_font = font
	_theme.default_font_size = 24
	_load()


## Shared UI theme with the Cairo font.
func ui_theme() -> Theme:
	return _theme


func t(key: String) -> String:
	var table: Dictionary = STRINGS.get(language, STRINGS["en"])
	if table.has(key):
		return table[key]
	return STRINGS["en"].get(key, key)


func weapon_name(id: StringName) -> String:
	if id == &"melee":
		return t("W_KNIFE")
	return t("W_" + String(id).to_upper())


func set_language(lang: String) -> void:
	language = "ar" if lang == "ar" else "en"
	TranslationServer.set_locale(language)
	save()
	language_changed.emit()


## The menu fills this before switching to the match scene.
func set_match(cfg: Dictionary) -> void:
	pending = cfg.duplicate()
	opts = cfg.duplicate()
	save()


func take_match() -> Dictionary:
	var cfg: Dictionary = pending.duplicate() if not pending.is_empty() else opts.duplicate()
	cfg["language"] = language
	return cfg


## Changes one touch control setting and saves it.
func set_touch(key: String, value: Variant) -> void:
	touch[key] = value
	save()


func save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("ui", "language", language)
	for k in opts:
		cf.set_value("opts", k, opts[k])
	cf.set_value("touch", "settings", JSON.stringify(touch))
	cf.save(SAVE_PATH)


func _load() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	language = "en" if str(cf.get_value("ui", "language", "ar")) == "en" else "ar"
	for k in DEFAULT_OPTS:
		var v: Variant = cf.get_value("opts", k, DEFAULT_OPTS[k])
		if typeof(v) == typeof(DEFAULT_OPTS[k]):
			opts[k] = v
	var raw: Variant = cf.get_value("touch", "settings", "")
	if raw is String and not (raw as String).is_empty():
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			for k in TOUCH_DEFAULTS:
				if parsed.has(k) and typeof(parsed[k]) == typeof(TOUCH_DEFAULTS[k]):
					touch[k] = parsed[k]
			if parsed.get("layout") is Dictionary:
				touch["layout"] = parsed["layout"]
	TranslationServer.set_locale(language)
