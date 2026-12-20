extends SceneTree
## Headless measurements for the District map: load time, scene triangles, unique meshes/materials,
## texture memory estimate, nodes and spawn points. Works on the original and the v4 project.
## Usage: godot --headless --path . -s res://tests/measure_district.gd

func _initialize() -> void:
	_run()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var scene: Node = MapScene.new("district")
	root.add_child(scene)
	await process_frame
	await process_frame
	var load_ms := Time.get_ticks_msec() - t0
	var st := {"mesh_nodes": 0, "mm_nodes": 0, "tris_total": 0, "tris_by_group": {}, "meshes": {}, "mats": {}, "texs": {}}
	_walk(scene, st)
	var tex_px := 0
	var tex_mb := 0.0
	for id in st.texs.keys():
		var t: Texture2D = instance_from_id(id)
		if t == null:
			continue
		var w := t.get_width()
		var h := t.get_height()
		tex_px += w * h
		tex_mb += float(w * h) * 4.0 / 1048576.0
	var spawns := scene.find_children("spawn_*", "Node3D", true, false).size()
	print("MEASURE load_ms=%d static_mem_mb=%.1f spawns=%d mesh_nodes=%d multimesh_nodes=%d tris_total=%d unique_meshes=%d unique_materials=%d unique_textures=%d tex_megapixels=%.1f tex_vram_uncompressed_mb=%.1f" % [
		load_ms, OS.get_static_memory_usage() / 1048576.0, spawns, st.mesh_nodes, st.mm_nodes, st.tris_total, st.meshes.size(), st.mats.size(), st.texs.size(), tex_px / 1000000.0, tex_mb])
	for g in st.tris_by_group.keys():
		print("MEASURE_GROUP %s tris=%d" % [g, st.tris_by_group[g]])
	print("MEASURE_DONE")
	scene.queue_free()
	await process_frame
	quit(0)


func _walk(n: Node, st: Dictionary) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var m: Mesh = (n as MeshInstance3D).mesh
		st.mesh_nodes += 1
		st.meshes[m.get_instance_id()] = true
		var t := _mesh_tris(m)
		st.tris_total += t
		var g := _group(n)
		st.tris_by_group[g] = int(st.tris_by_group.get(g, 0)) + t
		_track_mesh(m, st)
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null and (n as MultiMeshInstance3D).multimesh.mesh != null:
		var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
		var m2: Mesh = mm.mesh
		st.mm_nodes += 1
		st.meshes[m2.get_instance_id()] = true
		var t2 := _mesh_tris(m2) * mm.instance_count
		st.tris_total += t2
		var g2 := _group(n)
		st.tris_by_group[g2] = int(st.tris_by_group.get(g2, 0)) + t2
		_track_mesh(m2, st)
	if n is CollisionShape3D and (n as CollisionShape3D).shape is BoxShape3D:
		st.tris_by_group["car_boxes"] = int(st.tris_by_group.get("car_boxes", 0)) + 1
	for c in n.get_children():
		_walk(c, st)


func _group(n: Node) -> String:
	var nm := str(n.name)
	if nm.begins_with("DistrictV4_Panels"):
		return "v4_panels_instanced"
	if nm.begins_with("Car") and nm.contains("_LOD"):
		return "v4_cars_LOD" + nm.right(1)
	return "map_" + nm


func _mesh_tris(m: Mesh) -> int:
	var t: int = 0
	for s in m.get_surface_count():
		var il: int = m.surface_get_array_index_len(s)
		t += il / 3 if il > 0 else m.surface_get_array_len(s) / 3
	return t


func _track_mesh(m: Mesh, st: Dictionary) -> void:
	for s in m.get_surface_count():
		var mat := m.surface_get_material(s)
		if mat == null:
			continue
		st.mats[mat.get_instance_id()] = true
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			for tex in [bm.albedo_texture, bm.normal_texture, bm.roughness_texture, bm.metallic_texture, bm.ao_texture, bm.emission_texture]:
				if tex != null:
					st.texs[tex.get_instance_id()] = true
