class_name Effects
extends Node3D
## Short-lived world effects: bullet tracers, impact puffs, explosions and
## rocket trails. Everything is a simple primitive mesh for now; real
## particle / flipbook effects from Blender replace the meshes later without
## changing this interface.

var _items: Array[Dictionary] = []


## A thin bright line from `from` to `to` that fades in ~60 ms.
func tracer(from: Vector3, to: Vector3) -> void:
	var d := to - from
	var length := d.length()
	if length < 0.6:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.022, 0.022, length)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.86, 0.55, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = from + d * 0.5
	var dir := d / length
	mi.look_at(from + d, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT)
	_items.append({"node": mi, "until": Time.get_ticks_msec() + 55, "grow": 0.0, "light": null})


## Small dust puff where a bullet meets the world.
func impact(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.1
	sm.height = 0.2
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.75, 0.7, 0.62, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = at
	_items.append({"node": mi, "until": Time.get_ticks_msec() + 160, "grow": 2.6, "light": null})


## Fireball + light pulse.
func explosion(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.6
	sm.height = 1.2
	sm.radial_segments = 14
	sm.rings = 7
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.55, 0.2, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = at
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 8.0
	light.omni_range = 14.0
	add_child(light)
	light.global_position = at + Vector3(0, 0.8, 0)
	_items.append({"node": mi, "until": Time.get_ticks_msec() + 380, "grow": 5.0, "light": light})


func _process(_delta: float) -> void:
	if _items.is_empty():
		return
	var now := Time.get_ticks_msec()
	for i in range(_items.size() - 1, -1, -1):
		var it: Dictionary = _items[i]
		var until: int = it.until
		if now >= until:
			(it.node as Node).queue_free()
			var l: Variant = it.light
			if l != null:
				(l as Node).queue_free()
			_items.remove_at(i)
			continue
		if it.grow > 0.0:
			var start: int = until - 380 if it.light != null else until - 160
			var frac: float = clampf(float(now - start) / float(until - start), 0.0, 1.0)
			(it.node as Node3D).scale = Vector3.ONE * lerpf(0.5, it.grow, frac)
			var mat := (it.node as MeshInstance3D).material_override as StandardMaterial3D
			if mat != null:
				mat.albedo_color.a = 1.0 - frac * 0.85
			if it.light != null:
				(it.light as OmniLight3D).light_energy = 8.0 * (1.0 - frac)
