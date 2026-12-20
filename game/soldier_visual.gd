class_name SoldierVisual
extends Node3D
## Another fighter as seen in the world: the Blender-built soldier model
## (helmet, plate carrier, pouches, boots, rifle) with looping Idle / Run
## animations and the team colour applied to its "TeamColor" material.

const SCENE_PATH := "res://assets/models/soldier.glb"
const TEAM_COLORS: Array[Color] = [Color(0.10, 0.30, 0.80), Color(0.72, 0.12, 0.08)]

static var _scene: PackedScene

var _prev_pos := Vector3.ZERO
var _curr_pos := Vector3.ZERO
var _prev_yaw: float = 0.0
var _curr_yaw: float = 0.0
var _snap: bool = true
var _last_life: int = -1
var _tag: Label3D
var _anim: AnimationPlayer
var _moving: bool = false
var _model: Node3D


func setup(display_name: String, color: Color) -> void:
	if _scene == null and ResourceLoader.exists(SCENE_PATH):
		_scene = load(SCENE_PATH)
	if _scene != null:
		_model = _scene.instantiate()
		add_child(_model)
		_tint(color)
		_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if _anim != null:
			for clip in ["Idle", "Run"]:
				if _anim.has_animation(clip):
					_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			if _anim.has_animation("Idle"):
				_anim.play("Idle")
	_tag = Label3D.new()
	_tag.text = display_name
	_tag.position = Vector3(0, 2.12, 0)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.font_size = 30
	_tag.pixel_size = 0.0035
	_tag.outline_size = 8
	_tag.modulate = color.lightened(0.45)
	_tag.no_depth_test = false
	add_child(_tag)


## Recolour the per-team material surfaces (instance overrides only).
func _tint(color: Color) -> void:
	var accent: Color = color
	# Use the bright, readable team colour for the cloth accents.
	if color.r > color.b:
		accent = TEAM_COLORS[1]
	else:
		accent = TEAM_COLORS[0]
	for n in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(i)
			if m != null and m.resource_name == "TeamColor":
				var dup := m.duplicate() as StandardMaterial3D
				dup.albedo_color = accent
				dup.metallic = 0.0
				dup.roughness = 0.72
				mi.set_surface_override_material(i, dup)


## `prev` null: `curr` is already at its place (immediate).
func update_from(prev: PlayerSimState, curr: PlayerSimState, alpha: float) -> void:
	if prev == null:
		_snap = true
	elif prev.life_gen != _last_life or prev.discontinuity_gen != curr.discontinuity_gen:
		_snap = true
	_prev_pos = prev.position if prev != null and not _snap else curr.position
	_prev_yaw = prev.yaw if prev != null and not _snap else curr.yaw
	_curr_pos = curr.position
	_curr_yaw = curr.yaw
	_last_life = curr.life_gen
	_snap = false
	global_position = _prev_pos.lerp(_curr_pos, alpha)
	rotation.y = lerp_angle(_prev_yaw, _curr_yaw, alpha)
	visible = curr.alive
	# Animation: walk/run cycle while moving on the ground, idle otherwise.
	if _anim != null and curr.alive:
		var speed := Vector2(curr.velocity.x, curr.velocity.z).length()
		var move := speed > 0.5 and curr.is_on_floor()
		if move:
			_anim.speed_scale = clampf(speed / 5.2, 0.55, 1.45)
		if move != _moving or not _anim.is_playing():
			_moving = move
			var clip := "Run" if move else "Idle"
			if _anim.has_animation(clip):
				_anim.play(clip, 0.18)
