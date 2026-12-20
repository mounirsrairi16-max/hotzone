extends SceneTree
## Checks the Depot v5 map scene: original collision nodes + spawns, new warehouse collision
## node, warehouse LOD nodes (shared meshes, visibility ranges), container LOD nodes, colour
## variants and box colliders, and that no old container material remains in the map GLB.
## Usage: godot --headless --path . -s res://tests/inspect_depot_v5.gd

func _initialize() -> void:
	_run()


func _tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		t += m.surface_get_array_index_len(s) / 3 if m.surface_get_array_index_len(s) > 0 else m.surface_get_array_len(s) / 3
	return t


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var scene: Node = MapScene.new("depot")
	root.add_child(scene)
	await process_frame
	await process_frame
	var load_ms := Time.get_ticks_msec() - t0
	print("D5_LOAD_MS %d" % load_ms)
	var ok := true
	# 1) Spawns + map collision bodies.
	var spawns := 0
	for n in scene.find_children("spawn_*", "Node3D", true, false):
		spawns += 1
	print("D5_SPAWNS %d" % spawns)
	ok = ok and spawns == 10
	# Godot strips the "-col" suffix from the node name: GLB node "depot_v5-col" -> "depot_v5".
	for cname in ["depot_Ground", "depot_Props", "depot_Walls", "depot_v5"]:
		var node: Node = scene.find_child(cname, true, false)
		var sb: StaticBody3D = node.find_child("StaticBody3D", false, false) if node != null else null
		var faces := 0
		if sb != null:
			for ch in sb.get_children():
				if ch is CollisionShape3D and (ch as CollisionShape3D).shape is ConcavePolygonShape3D:
					faces += ((ch as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces().size() / 3
		print("D5_COL %s body=%s faces=%d layer=%d" % [cname, str(sb != null), faces, sb.collision_layer if sb != null else -1])
		ok = ok and sb != null and faces > 0
		if cname == "depot_v5":
			var cm := node as MeshInstance3D
			print("D5_COL depot_v5 visible=%s shadow=%s" % [str(cm.visible), str(cm.cast_shadow)])
			ok = ok and not cm.visible and cm.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 1b) Every collision shell mesh ("depot_v5-col" x2 -> Godot names "depot_v5", "depot_v52")
	# must be hidden so none draws over the new warehouse visuals.
	var shells := scene.find_children("depot_v5*", "MeshInstance3D", true, false)
	var shells_ok := shells.size() >= 1
	for sh in shells:
		var sm := sh as MeshInstance3D
		print("D5_SHELL %s visible=%s shadow=%s" % [sm.name, str(sm.visible), str(sm.cast_shadow)])
		shells_ok = shells_ok and not sm.visible and sm.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("D5_SHELLS %d hidden_all=%s" % [shells.size(), str(shells_ok)])
	ok = ok and shells_ok
	# 2) Map materials: old container_* materials must be gone from the map visual mesh.
	var map_root: Node = scene.get_child(0)
	var mats := {}
	_collect_mats(map_root, mats)
	var old_ct := 0
	for m in mats.keys():
		if str(m).begins_with("container_") and str(m) != "container_body":
			old_ct += 1
	print("D5_MAP_MATERIALS %d old_container=%d %s" % [mats.size(), old_ct, str(mats.keys())])
	ok = ok and old_ct == 0
	# 3) Warehouse LODs: 2 buildings x 3 LODs, one shared mesh per LOD, ranges, tris.
	var w_tris := []
	var w_shared := true
	var wh_nodes := 0
	for li in 3:
		var first: Mesh = null
		for wi in 2:
			var mi: MeshInstance3D = scene.find_child("Warehouse%d_LOD%d" % [wi, li], true, false)
			if mi == null or mi.mesh == null:
				print("D5_WH MISSING %d LOD%d" % [wi, li]); ok = false; continue
			wh_nodes += 1
			if li == 0:
				if first == null:
					first = mi.mesh
				elif first != mi.mesh:
					w_shared = false
			if wi == 0:
				w_tris.append(_tris(mi.mesh))
				print("D5_WH_LOD%d nodes=2 tris=%d surfaces=%d range=[%.1f,%.1f] shadow=%s" % [li, w_tris[li], mi.mesh.get_surface_count(), mi.visibility_range_begin, mi.visibility_range_end, str(mi.cast_shadow)])
	print("D5_WH_NODES %d shared=%s tris=%s" % [wh_nodes, str(w_shared), str(w_tris)])
	ok = ok and wh_nodes == 6 and w_shared and w_tris[0] > w_tris[1] and w_tris[1] > w_tris[2]
	# 4) Container LODs: 10 x 3 nodes sharing 3 meshes, variant materials, ranges, tris.
	var c_tris := []
	var c_shared := true
	var ct_nodes := 0
	var vmat_names := {}
	for li in 3:
		var first2: Mesh = null
		for i in 10:
			var mi: MeshInstance3D = scene.find_child("Container%d_LOD%d" % [i, li], true, false)
			if mi == null or mi.mesh == null:
				print("D5_CT MISSING %d LOD%d" % [i, li]); ok = false; continue
			ct_nodes += 1
			if li == 0:
				if first2 == null:
					first2 = mi.mesh
				elif first2 != mi.mesh:
					c_shared = false
			if i == 0:
				c_tris.append(_tris(mi.mesh))
				print("D5_CT_LOD%d nodes=10 tris=%d surfaces=%d range=[%.1f,%.1f] shadow=%s" % [li, c_tris[li], mi.mesh.get_surface_count(), mi.visibility_range_begin, mi.visibility_range_end, str(mi.cast_shadow)])
			var om := mi.get_surface_override_material(0)
			if om != null:
				vmat_names[om.resource_name] = true
	print("D5_CT_NODES %d shared=%s tris=%s variants=%d %s" % [ct_nodes, str(c_shared), str(c_tris), vmat_names.size(), str(vmat_names.keys())])
	ok = ok and ct_nodes == 30 and c_shared and c_tris[0] > c_tris[1] and c_tris[1] > c_tris[2]
	ok = ok and vmat_names.size() == 15  # 5 non-blue colours (red, green, sand, grey, rust) x 3 LODs = 15 variant materials (blue uses the GLB material)
	# 5) Container box colliders.
	var cbody: StaticBody3D = scene.find_child("DepotV5_ContainerColliders", true, false)
	var boxes := cbody.get_child_count() if cbody != null else 0
	if cbody != null and boxes > 0:
		var shp := (cbody.get_child(0) as CollisionShape3D).shape as BoxShape3D
		print("D5_CT_COLLIDERS boxes=%d shape_size=%s layer=%d" % [boxes, str(shp.size), cbody.collision_layer])
	else:
		print("D5_CT_COLLIDERS MISSING"); ok = false
	ok = ok and boxes == 10
	print("D5_STATIC_MEM_MB %.1f" % (OS.get_static_memory_usage() / 1048576.0))
	print("D5_CHECK %s" % ("PASS" if ok else "FAIL"))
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
	for c in n.get_children():
		_collect_mats(c, out)
