extends SceneTree
## HOTZONE - verifies that every map GLB keeps its node/group structure after the asset update:
## <map>_Details, <map>_Far, <map>_Ground-col, <map>_Props-col, <map>_Walls-col,
## spawn_blue_0..4, spawn_red_0..4. Run: godot --headless --path . -s res://tests/inspect_hotzone_maps.gd
func _init() -> void:
	var all_ok := true
	for map_id in ["outpost", "depot", "district", "camp"]:
		var ps: PackedScene = load("res://assets/maps/%s.glb" % map_id)
		if ps == null:
			print("MAPCHECK %s FAIL load" % map_id); all_ok = false; continue
		var root: Node = ps.instantiate()
		var names := {}
		_collect(root, names)
		var missing := []
		# GLB node names keep the "-col" suffix; Godot names the mesh node "<map>_Ground" / "_Props" / "_Walls"
		# and adds a StaticBody3D child (trimesh collision) for each "-col" mesh.
		if not names.has("%s_Details" % map_id): missing.append("%s_Details" % map_id)
		if map_id in ["outpost", "camp"] and not names.has("%s_Far" % map_id): missing.append("%s_Far" % map_id)  # depot and district have no Far node in the originals
		var body_ok := 0
		for suf in ["_Ground", "_Props", "_Walls"]:
			var node: Node = root.find_child("%s%s" % [map_id, suf], true, false)
			if node != null and node.find_child("StaticBody3D", false, false) != null: body_ok += 1
			else: missing.append("%s%s(-col)" % [map_id, suf])
		if body_ok != 3: missing.append("StaticBody3D(%d/3)" % body_ok)
		for i in 5:
			for p in ["spawn_blue_%d", "spawn_red_%d"]:
				var sp: String = p % i
				if not names.has(sp): missing.append(sp)
		var tris := 0
		var colliders := 0
		var mat_names := {}
		_tally(root, mat_names, [tris, colliders])
		print("MAPCHECK %s ok=%s nodes=%d materials=%d missing=%s" % [map_id, str(missing.is_empty()), names.size(), mat_names.size(), str(missing)])
		print("  materials: %s" % str(mat_names.keys()))
		root.free()
		if not missing.is_empty(): all_ok = false
	print("MAPCHECK_ALL %s" % ("PASS" if all_ok else "FAIL"))
	quit(0 if all_ok else 1)

func _collect(n: Node, out: Dictionary) -> void:
	out[n.name] = true
	for c in n.get_children(): _collect(c, out)

func _tally(n: Node, mats: Dictionary, _acc: Array) -> void:
	if n is MeshInstance3D and n.mesh != null:
		for s in n.mesh.get_surface_count():
			var m: Material = n.mesh.surface_get_material(s)
			if m != null: mats[m.resource_name] = true
	for c in n.get_children(): _tally(c, mats, _acc)
