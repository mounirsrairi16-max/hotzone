extends RefCounted
## Depot v5 set dressing (visual meshes + container colliders only):
## - 2 Abandoned Warehouse Interior buildings (Tevy, CC0) replacing the old warehouses.
##   Each LOD mesh is loaded once and shared by both buildings; per-node visibility ranges
##   LOD0 near -> LOD2 far. Their collision is inside the map GLB node "depot_v5-col"
##   (trimesh StaticBody3D, layer 1), so the player, bots and the navmesh bake use it.
## - 10 Grab3D Shipping Container LODs (CC0) on the old 10 container spots (7 ground + 3
##   stacked). 3 shared LOD meshes, 5 colour variants by albedo-texture swap (normal and
##   roughness/metal textures are shared), and one simple BoxShape3D collider each
##   (layer 1 = Sim.LAYER_WORLD).

const DIR := "res://assets/maps/depot_v5/"
const TEX_DIR := "res://assets/maps/depot_v5/tex/"
## Warehouse LODs (LOD0/1/2 = 24,778 / 14,866 / 4,924 tris). Visibility range [begin_m, end_m].
const WH_LOD_FILES := ["warehouse_lod0.glb", "warehouse_lod1.glb", "warehouse_lod2.glb"]
const WH_LOD_RANGES := [[0.0, 30.0], [30.0, 60.0], [60.0, 170.0]]
## [x, z, yaw_deg]: gable doorway side. Left warehouse door faces south (-z), right faces north (+z).
const WAREHOUSES := [[-24.0, 0.0, 0.0], [24.0, 0.0, 180.0]]

## Container LODs (LOD0/1/2 = 4,208 / 1,683 / 730 tris), texture size per LOD.
const CT_LOD_FILES := ["container_lod0.glb", "container_lod1.glb", "container_lod2.glb"]
const CT_LOD_RANGES := [[0.0, 22.0], [22.0, 46.0], [46.0, 130.0]]
const CT_TEX_SIZE := [1024, 512, 256]
## Container box collider (body only) and centre height above the container base.
## It matches the visual container body: 5.70 long x 2.41 high x 2.27 wide.
const CT_BOX := Vector3(5.70, 2.41, 2.27)
const CT_BOX_Y := 1.205
const CT_STACK_Y := 2.409
## [x, z, yaw_deg, base_y, colour]. Same 10 spots as the old containers (7 ground + 3 stacked),
## clear of spawn points, warehouse doorways and the main movement lanes.
const CONTAINERS := [
	[-7.0, -7.4, 90.0, 0.0, "red"],
	[-7.0, 6.1, 90.0, 0.0, "blue"],
	[-7.0, 6.1, 90.0, 2.409, "green"],
	[-0.1, 15.0, 0.0, 0.0, "sand"],
	[-0.1, -15.0, 0.0, 0.0, "blue"],
	[-0.1, 0.0, 0.0, 0.0, "grey"],
	[-0.1, 0.0, 0.0, 2.409, "rust"],
	[7.0, -5.9, 90.0, 0.0, "red"],
	[7.0, -5.9, 90.0, 2.409, "blue"],
	[7.0, 7.6, -90.0, 0.0, "green"],
]


static func apply(root: Node3D) -> void:
	# The map GLB node "depot_v5-col" (Godot name "depot_v5") is collision only: hide its
	# collision shell mesh so it never draws over the new warehouse visuals.
	var col := root.find_child("depot_v5", true, false) as MeshInstance3D
	if col != null:
		col.visible = false
		col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_warehouses(root)
	_add_containers(root)


static func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return n as MeshInstance3D
	for c in n.get_children():
		var r := _first_mesh(c)
		if r != null:
			return r
	return null


static func _mesh_of(file_name: String) -> Mesh:
	var path := DIR + file_name
	var ps: PackedScene = load(path)
	if ps == null:
		push_error("DepotV5: missing " + path)
		return null
	var tmp := ps.instantiate()
	var mi := _first_mesh(tmp)
	var mesh: Mesh = mi.mesh if mi != null else null
	tmp.free()
	return mesh


static func _basis(yaw_deg: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(yaw_deg))


static func _add_warehouses(root: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "DepotV5_Warehouses"
	root.add_child(holder)
	for li in WH_LOD_FILES.size():
		var mesh := _mesh_of(WH_LOD_FILES[li])
		if mesh == null:
			continue
		for wi in WAREHOUSES.size():
			var w: Array = WAREHOUSES[wi]
			var mi := MeshInstance3D.new()
			mi.name = "Warehouse%d_LOD%d" % [wi, li]
			mi.mesh = mesh
			mi.transform = Transform3D(_basis(float(w[2])), Vector3(float(w[0]), 0.0, float(w[1])))
			mi.visibility_range_begin = float(WH_LOD_RANGES[li][0])
			mi.visibility_range_end = float(WH_LOD_RANGES[li][1])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if li < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)


static func _add_containers(root: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "DepotV5_Containers"
	root.add_child(holder)
	# Simple static box colliders (one per container). Layer 1 = Sim.LAYER_WORLD.
	var body := StaticBody3D.new()
	body.name = "DepotV5_ContainerColliders"
	body.collision_layer = 1
	body.collision_mask = 0
	holder.add_child(body)
	var shape := BoxShape3D.new()
	shape.size = CT_BOX
	for c in CONTAINERS:
		var cs := CollisionShape3D.new()
		cs.name = "ContainerBox"
		cs.shape = shape
		cs.transform = Transform3D(_basis(float(c[2])), Vector3(float(c[0]), float(c[3]) + CT_BOX_Y, float(c[1])))
		body.add_child(cs)
	# Per-container LOD meshes; each LOD mesh is loaded once and shared by all 10 containers.
	# Colour variants only swap the albedo texture of a duplicated mesh material.
	for li in CT_LOD_FILES.size():
		var mesh := _mesh_of(CT_LOD_FILES[li])
		if mesh == null:
			continue
		var base_mat := mesh.surface_get_material(0) as BaseMaterial3D
		var vmat := {}
		var size: int = CT_TEX_SIZE[li]
		for c in CONTAINERS:
			var col := str(c[4])
			var mi := MeshInstance3D.new()
			mi.name = "Container%d_LOD%d" % [CONTAINERS.find(c), li]
			mi.mesh = mesh
			if col != "blue" and base_mat != null:
				if not vmat.has(col):
					var tex_path := TEX_DIR + "container_base_%s_%d.jpg" % [col, size]
					var tex: Texture2D = load(tex_path)
					if tex == null:
						push_error("DepotV5: missing " + tex_path)
					var m := base_mat.duplicate() as BaseMaterial3D
					m.resource_name = "container_%s_lod%d" % [col, li]
					m.albedo_texture = tex
					vmat[col] = m
				mi.set_surface_override_material(0, vmat[col])
			mi.transform = Transform3D(_basis(float(c[2])), Vector3(float(c[0]), float(c[3]), float(c[1])))
			mi.visibility_range_begin = float(CT_LOD_RANGES[li][0])
			mi.visibility_range_end = float(CT_LOD_RANGES[li][1])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if li < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)
