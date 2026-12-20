extends SceneTree
## Checks the District v4 map scene: original collision nodes, spawn points, the GPU-instanced
## panel upper storeys and car LODs, and the simple car colliders.
## Usage: godot --headless --path . -s res://tests/inspect_district_v4.gd

func _initialize() -> void:
	_run()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var scene: Node = MapScene.new("district")
	root.add_child(scene)
	await process_frame
	await process_frame
	var load_ms := Time.get_ticks_msec() - t0
	print("V4_LOAD_MS %d" % load_ms)
	var ok := true
	# 1) Original map nodes + collision bodies.
	var spawns := 0
	for n in scene.find_children("spawn_*", "Node3D", true, false):
		spawns += 1
	print("V4_SPAWNS %d" % spawns)
	ok = ok and spawns == 10
	for suf in ["_Ground", "_Props", "_Walls"]:
		var node: Node = scene.find_child("district" + suf, true, false)
		var has_body: bool = node != null and node.find_child("StaticBody3D", false, false) != null
		print("V4_ORIG_COL %s%s body=%s" % ["district", suf, str(has_body)])
		ok = ok and has_body
	# 2) Materials used by the map (old car_* materials must be gone).
	var mats := {}
	_collect_mats(scene, mats)
	var old_car := 0
	for m in mats.keys():
		if str(m).begins_with("car_") and str(m) != "car_crashed":
			old_car += 1
	print("V4_MATERIALS %d %s" % [mats.size(), str(mats.keys())])
	print("V4_OLD_CAR_MATERIALS %d" % old_car)
	ok = ok and old_car == 0
	# 3) Panel MultiMesh.
	var panels: MultiMeshInstance3D = scene.find_child("DistrictV4_Panels", true, false)
	if panels == null or panels.multimesh == null:
		print("V4_PANELS MISSING"); ok = false
	else:
		var mm := panels.multimesh
		var mm_mesh := mm.mesh
		var tris := 0
		var surfaces := mm_mesh.get_surface_count() if mm_mesh != null else 0
		for s in surfaces:
			tris += mm_mesh.surface_get_array_index_len(s) / 3 if mm_mesh.surface_get_array_index_len(s) > 0 else mm_mesh.surface_get_array_len(s) / 3
		print("V4_PANELS instances=%d surfaces=%d tris_per_instance=%d custom_aabb=%s shadow=%s" % [mm.instance_count, surfaces, tris, str(panels.custom_aabb), str(panels.cast_shadow)])
		ok = ok and mm.instance_count == 8 and surfaces >= 1
	# 4) Car LOD nodes (3 LODs x 7 cars) all sharing their LOD mesh.
	var car_total := 0
	var shared0: Mesh = null
	var shared_ok := true
	var tris_by_lod := [0, 0, 0]
	for i in 7:
		for li in 3:
			var mi: MeshInstance3D = scene.find_child("Car%d_LOD%d" % [i, li], true, false)
			if mi == null or mi.mesh == null:
				print("V4_CAR MISSING %d LOD%d" % [i, li]); ok = false; continue
			car_total += 1
			if li == 0:
				if shared0 == null:
					shared0 = mi.mesh
				elif shared0 != mi.mesh:
					shared_ok = false
			var m: Mesh = mi.mesh
			var t := 0
			for s in m.get_surface_count():
				t += m.surface_get_array_index_len(s) / 3 if m.surface_get_array_index_len(s) > 0 else m.surface_get_array_len(s) / 3
			tris_by_lod[li] = t
			if i == 0:
				print("V4_CAR_LOD%d nodes=7 tris_per_car=%d surfaces=%d range=[%.1f,%.1f] shadow=%s" % [li, t, m.get_surface_count(), mi.visibility_range_begin, mi.visibility_range_end, str(mi.cast_shadow)])
	print("V4_CAR_NODES %d shared_mesh_lod0=%s tris_per_lod=%s" % [car_total, str(shared_ok), str(tris_by_lod)])
	ok = ok and car_total == 21 and shared_ok
	# 5) Car colliders.
	var cbody: StaticBody3D = scene.find_child("DistrictV4_CarColliders", true, false)
	var boxes := cbody.get_child_count() if cbody != null else 0
	if cbody != null and boxes > 0:
		var shp := (cbody.get_child(0) as CollisionShape3D).shape as BoxShape3D
		print("V4_CAR_COLLIDERS boxes=%d shape_size=%s layer=%d" % [boxes, str(shp.size), cbody.collision_layer])
	else:
		print("V4_CAR_COLLIDERS MISSING"); ok = false
	ok = ok and boxes == 7
	print("V4_STATIC_MEM_MB %.1f" % (OS.get_static_memory_usage() / 1048576.0))
	print("V4_CHECK %s" % ("PASS" if ok else "FAIL"))
	scene.queue_free()
	await process_frame
	quit(0 if ok else 1)


func _collect_mats(n: Node, out: Dictionary) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var m: Mesh = (n as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s)
			if mat != null:
				out[mat.resource_name] = true
	if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null and (n as MultiMeshInstance3D).multimesh.mesh != null:
		var mmesh: Mesh = (n as MultiMeshInstance3D).multimesh.mesh
		for s in mmesh.get_surface_count():
			var mat2 := mmesh.surface_get_material(s)
			if mat2 != null:
				out[mat2.resource_name] = true
	for c in n.get_children():
		_collect_mats(c, out)
