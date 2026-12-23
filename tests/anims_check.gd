extends SceneTree
## Headless check for the character animation library
## (assets/models/characters/hotzone_anims.glb): every batch-1 clip imports with
## its exact name and length (30 fps) and respects its layer: lower-body (L_*)
## clips animate only lower-body bones (arm tracks are constant at rest) and
## upper-body (U_*) clips animate only upper-body bones (leg tracks constant).
## Run: tools/bin/godot --headless --path . -s res://tests/anims_check.gd

const GLB := "res://assets/models/characters/hotzone_anims.glb"

# clip name -> [frames, layer ("L" | "U")]
const EXPECT := {
	"F_DEATH_BACK": [45, "F"], "F_DEATH_FRONT": [45, "F"], "F_DEATH_HEAD": [40, "F"], "F_GRENADE_OVER": [20, "F"],
	"F_GRENADE_UNDER": [20, "F"], "F_MELEE_SLASH_L": [24, "F"], "F_MELEE_SLASH_R": [24, "F"], "F_MELEE_STAB": [24, "F"],
	"F_SPAWN": [30, "F"], "L_CROUCH_B": [20, "L"], "L_CROUCH_BL": [20, "L"], "L_CROUCH_BR": [20, "L"],
	"L_CROUCH_F": [20, "L"], "L_CROUCH_FL": [20, "L"], "L_CROUCH_FR": [20, "L"], "L_CROUCH_IDLE": [90, "L"],
	"L_CROUCH_L": [20, "L"], "L_CROUCH_R": [20, "L"], "L_FALL": [30, "L"], "L_IDLE": [90, "L"], "L_JUMP": [10, "L"],
	"L_LAND": [12, "L"], "L_LAND_HARD": [20, "L"], "L_SPRINT_F": [18, "L"], "L_SPRINT_FL": [18, "L"],
	"L_SPRINT_FR": [18, "L"], "L_TO_CROUCH": [12, "L"], "L_TO_STAND": [12, "L"], "L_WALK_B": [22, "L"],
	"L_WALK_BL": [22, "L"], "L_WALK_BR": [22, "L"], "L_WALK_F": [22, "L"], "L_WALK_FL": [22, "L"],
	"L_WALK_FR": [22, "L"], "L_WALK_L": [22, "L"], "L_WALK_R": [22, "L"], "U_BOLT_AIM": [90, "U"],
	"U_BOLT_AIR": [18, "U"], "U_BOLT_RACK": [24, "U"], "U_BOLT_IDLE": [90, "U"], "U_BOLT_MOVE": [24, "U"],
	"U_BOLT_RAISE": [18, "U"], "U_BOLT_SPRINT": [18, "U"], "U_LEVER_AIM": [90, "U"], "U_LEVER_AIR": [18, "U"],
	"U_LEVER_RACK": [18, "U"], "U_LEVER_IDLE": [90, "U"], "U_LEVER_MOVE": [24, "U"], "U_LEVER_RAISE": [16, "U"],
	"U_LEVER_SPRINT": [18, "U"], "U_PISTOL_AIM": [90, "U"], "U_PISTOL_AIR": [18, "U"], "U_PISTOL_IDLE": [90, "U"],
	"U_PISTOL_MOVE": [24, "U"], "U_PISTOL_RAISE": [9, "U"], "U_PISTOL_SPRINT": [18, "U"], "U_RIFLE_AIM": [90, "U"],
	"U_RIFLE_AIR": [18, "U"], "U_RIFLE_IDLE": [90, "U"], "U_RIFLE_MOVE": [24, "U"], "U_RIFLE_RAISE": [12, "U"],
	"U_RIFLE_SPRINT": [18, "U"], "U_SHOTGUN_AIM": [90, "U"], "U_SHOTGUN_AIR": [18, "U"], "U_SHOTGUN_IDLE": [90, "U"],
	"U_SHOTGUN_MOVE": [24, "U"], "U_SHOTGUN_PUMP": [16, "U"], "U_SHOTGUN_RAISE": [12, "U"],
	"U_SHOTGUN_RELOAD_END": [8, "U"], "U_SHOTGUN_RELOAD_SHELL": [15, "U"], "U_SHOTGUN_RELOAD_START": [8, "U"],
	"U_SHOTGUN_SPRINT": [18, "U"], "U_ak47_RELOAD": [69, "U"], "U_lever_RELOAD": [105, "U"], "U_m14_RELOAD": [75, "U"],
	"U_m1911_RELOAD": [45, "U"], "U_m700_RELOAD": [90, "U"], "U_mp5_RELOAD": [51, "U"], "U_suomi_RELOAD": [135, "U"],
}

const LOWER := ["Root", "pelvis", "spine_01", "spine_02", "spine_03", "thigh_l", "calf_l", "foot_l", "ball_l",
	"thigh_r", "calf_r", "foot_r", "ball_r"]
const UPPER_HEAD := ["clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r",
	"hand_l", "hand_r", "neck_01", "head"]

var _fails := 0


func _init() -> void:
	var ps: PackedScene = load(GLB)
	if ps == null:
		print("ANIMS_CHECK FAIL cannot load ", GLB)
		quit(1)
		return
	var root: Node = ps.instantiate()
	var skels := root.find_children("*", "Skeleton3D", true, false)
	var players := root.find_children("*", "AnimationPlayer", true, false)
	var sk: Skeleton3D = skels[0] as Skeleton3D if not skels.is_empty() else null
	var ap: AnimationPlayer = players[0] as AnimationPlayer if not players.is_empty() else null
	_check("skeleton present (55 bones)", sk != null and sk.get_bone_count() == 55)
	_check("animation player present", ap != null)
	if ap == null:
		print("ANIMS_CHECK FAIL (%d failed)" % _fails)
		quit(1)
		return
	var names := ap.get_animation_list()
	print("ANIMS_CHECK clips=%d: %s" % [names.size(), ", ".join(names)])
	var upper_set := {}
	for b in UPPER_HEAD:
		upper_set[b] = true
	for f in ["thumb", "index", "middle", "ring", "pinky"]:
		for j in [1, 2, 3]:
			for s in ["l", "r"]:
				upper_set["%s_0%d_%s" % [f, j, s]] = true
	for clip in EXPECT:
		var frames: int = EXPECT[clip][0]
		var layer: String = EXPECT[clip][1]
		if not ap.has_animation(clip):
			_check("%s exists" % clip, false)
			continue
		var anim := ap.get_animation(clip)
		var ok_len := absf(anim.length - float(frames) / 30.0) <= 0.02
		var upper_moving := 0
		var lower_moving := 0
		var upper_static := 0
		var lower_static := 0
		for t in anim.get_track_count():
			var path := str(anim.track_get_path(t))
			var bone := path.get_slice(":", path.get_slice_count(":") - 1)
			var moving := not _is_const(anim, t)
			if bone in LOWER:
				if moving:
					lower_moving += 1
				else:
					lower_static += 1
			elif upper_set.has(bone):
				if moving:
					upper_moving += 1
				else:
					upper_static += 1
		var ok_layer := (upper_moving == 0 and lower_moving >= 6) if layer == "L" else ((lower_moving == 0 and upper_moving >= 6) if layer == "U" else (lower_moving >= 6 and upper_moving >= 6))
		print("  %-15s len=%.3fs frames=%d ok_len=%s tracks=%d upper(moving/static)=%d/%d lower(moving/static)=%d/%d" % [
			clip, anim.length, frames, str(ok_len), anim.get_track_count(),
			upper_moving, upper_static, lower_moving, lower_static])
		_check("%s length %.3fs" % [clip, float(frames) / 30.0], ok_len)
		_check("%s layer %s" % [clip, layer], ok_layer)
	_check("no unexpected clips", names.size() == EXPECT.size())
	print("ANIMS_CHECK %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	root.free()
	quit(0 if _fails == 0 else 1)


func _is_const(anim: Animation, t: int) -> bool:
	var kc := anim.track_get_key_count(t)
	if kc <= 1:
		return true
	var first = anim.track_get_key_value(t, 0)
	for k in range(1, kc):
		var v = anim.track_get_key_value(t, k)
		if v is Quaternion:
			if not (v as Quaternion).is_equal_approx(first):
				return false
		elif v is Vector3:
			if not (v as Vector3).is_equal_approx(first):
				return false
		elif v != first:
			return false
	return true


func _check(text: String, ok: bool) -> void:
	if not ok:
		_fails += 1
		print("  FAIL ", text)
