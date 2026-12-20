extends SceneTree
## Quick inspection of imported asset scenes (node names, collision bodies,
## spawn markers, animations, materials). Dev tool, not part of the game.

func _initialize() -> void:
	for path in ["res://assets/maps/outpost.glb", "res://assets/models/soldier.glb", "res://assets/models/weapons/rifle.glb"]:
		var ps: PackedScene = load(path)
		if ps == null:
			print("FAILED load ", path)
			continue
		var n: Node = ps.instantiate()
		print("== ", path, " root=", n.name, " (", n.get_class(), ") children=", n.get_child_count())
		_dump(n, 0, 3)
		if path.ends_with("soldier.glb"):
			for c in n.find_children("*", "AnimationPlayer", true, false):
				var ap: AnimationPlayer = c
				print("  animations=", ap.get_animation_list())
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var mesh: Mesh = (mi as MeshInstance3D).mesh
				var names := []
				for s in mesh.get_surface_count():
					var m: Material = mesh.surface_get_material(s)
					names.append(m.resource_name if m else "null")
				print("  mesh ", mi.name, " parent=", mi.get_parent().name, " mats=", names)
				break
		n.free()
	quit(0)


func _dump(n: Node, depth: int, max_depth: int) -> void:
	if depth > max_depth:
		return
	var extra := ""
	if n is StaticBody3D:
		var shapes := []
		for c in n.get_children():
			if c is CollisionShape3D:
				shapes.append(c.shape.get_class() if c.shape else "null")
		extra = " shapes=" + str(shapes)
	if n is Node3D and str(n.name).begins_with("spawn"):
		extra = " pos=" + str((n as Node3D).position) + " rot=" + str((n as Node3D).rotation_degrees)
	print("  ".repeat(depth + 1), n.name, " [", n.get_class(), "]", extra)
	for c in n.get_children():
		_dump(c, depth + 1, max_depth)
