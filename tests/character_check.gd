extends SceneTree
## Headless check for the MPFB 2 soldier model (assets/models/characters/hotzone_soldier.glb).
## Run: tools/bin/godot --headless --path projects/hotzone -s res://tests/character_check.gd

const GLB := "res://assets/models/characters/hotzone_soldier.glb"

func _init() -> void:
	var fails := 0
	var ps: PackedScene = load(GLB)
	if ps == null:
		print("CHARACTER_CHECK FAIL cannot load ", GLB)
		quit(1)
		return
	var root: Node = ps.instantiate()
	var skels := root.find_children("*", "Skeleton3D", true, false)
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	var total_tris := 0
	var surfaces := 0
	var mats := {}
	var aabb := AABB()
	var has_uv := true
	var has_normals := true
	var has_bones := true
	for mi in meshes:
		var m: Mesh = mi.mesh
		aabb = mi.get_aabb() if aabb.size == Vector3.ZERO else aabb.merge(mi.get_aabb())
		for s in m.get_surface_count():
			surfaces += 1
			var arr := m.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			total_tris += (idx.size() / 3) if idx != null else 0
			if arr[Mesh.ARRAY_TEX_UV] == null:
				has_uv = false
			if arr[Mesh.ARRAY_NORMAL] == null:
				has_normals = false
			if arr[Mesh.ARRAY_BONES] == null or arr[Mesh.ARRAY_WEIGHTS] == null:
				has_bones = false
			var mat := m.surface_get_material(s)
			if mat != null:
				mats[mat.resource_name] = true
	var bones := 0
	if skels.size() > 0:
		bones = (skels[0] as Skeleton3D).get_bone_count()
	var name_res: int = (skels[0] as Skeleton3D).find_bone("hand_r") if skels.size() > 0 else -1
	var checks := [
		["skeleton has bones", bones >= 40],
		["hand_r bone present", name_res >= 0],
		["single skinned mesh", meshes.size() == 1],
		["triangles under 55000", total_tris > 0 and total_tris <= 55000],
		["material count under 20", mats.size() <= 20],
		["has UVs", has_uv],
		["has normals", has_normals],
		["has skin weights", has_bones],
		["height 1.9-2.1 m (with helmet)", aabb.size.y > 1.9 and aabb.size.y < 2.1],
		["feet at origin", absf(aabb.position.y) < 0.05],
	]
	print("CHARACTER_CHECK glb bounds=", aabb, " size=", aabb.size)
	print("CHARACTER_CHECK bones=", bones, " meshes=", meshes.size(), " surfaces=", surfaces, " tris=", total_tris, " materials=", mats.size())
	for c in checks:
		print("  %s %s" % ["PASS" if c[1] else "FAIL", c[0]])
		if not c[1]:
			fails += 1
	print("CHARACTER_CHECK %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", checks.size(), fails])
	root.free()
	quit(0 if fails == 0 else 1)
