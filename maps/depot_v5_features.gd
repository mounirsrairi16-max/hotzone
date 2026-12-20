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
## Look fix for the warehouse: the source albedo maps are very dark, so under the depot's
## overcast light the brick/roof read as near-black and the shaded side as colourless.
## 1) Each textured warehouse material gets a brighter albedo tint (multiplier over its map).
## 2) A soft, shadowless cool fill light lifts the faces that the depot sun does not reach.
## 3) Two warm, shadowless lamps per warehouse light the hall so the interior keeps its colour.
const WH_ALBEDO_TINT := {
	"brick_abandoned-warehouse": Color(1.65, 1.37, 1.26),
	"wall_high_abandoned-warehouse": Color(1.30, 1.18, 1.10),
	"wall_low_abandoned-warehouse": Color(1.35, 1.45, 1.25),
	"roof_abandoned-warehouse": Color(1.40, 1.25, 1.15),
	"wood_abandoned-warehouse": Color(1.45, 1.30, 1.15),
	"steel_abandoned-warehouse": Color(1.35, 1.28, 1.20),
	"rack_abandoned-warehouse": Color(1.35, 1.25, 1.15),
	"beam_abandoned-warehouse": Color(1.35, 1.25, 1.15),
	"office_abandoned-warehouse": Color(1.30, 1.22, 1.15),
	"shutter_abandoned-warehouse": Color(1.35, 1.22, 1.12),
	"floor_abandoned-warehouse": Color(1.40, 1.28, 1.16),
}
const WH_TINT_DEFAULT := Color(1.30, 1.22, 1.15)
## Opposite to the depot sun (depot look: sun rot -54, 22) so it only fills shaded faces.
const WH_FILL_ROT := Vector3(-35.0, -22.0, 0.0)
const WH_FILL_COLOR := Color(0.80, 0.86, 0.96)
const WH_FILL_ENERGY := 0.45
const WH_LAMP_COLOR := Color(1.0, 0.86, 0.70)
const WH_LAMP_ENERGY := 1.8
const WH_LAMP_RANGE := 15.0
## Lamp positions in warehouse-local space [x, y, z] (two per hall, under the roof beams).
const WH_LAMPS := [[0.0, 4.8, -5.5], [0.0, 4.8, 5.5]]
## Old loading ramps of the previous warehouse are still inside the map GLB mesh "depot_Props"
## (material depot_plate) and its collision. In Depot v5 they poke out of the new warehouse
## corners at the spawn ends and read as big black diagonal walls. Each box [x0, x1, z0, z1]
## holds nothing but ramp triangles, so those are cut out of the mesh and its collision.
const OLD_RAMP_BOXES := [[-33.05, -29.75, 9.75, 15.85], [29.75, 33.05, -15.85, -9.75]]
const OLD_RAMP_Y_MIN := -0.05
const OLD_RAMP_Y_MAX := 3.1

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
	# The map GLB carries the collision-only shell of both warehouses. Godot imports the two
	# "depot_v5-col" nodes as "depot_v5" and "depot_v52"; hide every one of them, otherwise
	# the second shell draws its dark collision mesh over the real warehouse (black gable
	# walls and dark patches over the brick).
	for n in root.find_children("depot_v5*", "MeshInstance3D", true, false):
		var col := n as MeshInstance3D
		col.visible = false
		col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_remove_old_ramps(root)
	_add_warehouses(root)
	_add_containers(root)
	_add_warehouse_lighting(root)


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
	if mesh != null:
		_tint_warehouse_materials(mesh)
	return mesh


## Brighter albedo tint for every textured warehouse material (shared mesh -> done once).
static func _tint_warehouse_materials(mesh: Mesh) -> void:
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as BaseMaterial3D
		if mat == null or mat.albedo_texture == null:
			continue
		if WH_ALBEDO_TINT.has(mat.resource_name):
			mat.albedo_color = WH_ALBEDO_TINT[mat.resource_name]
		else:
			mat.albedo_color = WH_TINT_DEFAULT


## Cool shadowless fill for the shaded warehouse faces + two warm shadowless lamps per hall.
static func _add_warehouse_lighting(root: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "DepotV5_Lighting"
	root.add_child(holder)
	var fill := DirectionalLight3D.new()
	fill.name = "WarehouseFill"
	fill.rotation_degrees = WH_FILL_ROT
	fill.light_color = WH_FILL_COLOR
	fill.light_energy = WH_FILL_ENERGY
	fill.light_specular = 0.0
	fill.shadow_enabled = false
	holder.add_child(fill)
	for wi in WAREHOUSES.size():
		var w: Array = WAREHOUSES[wi]
		var origin := Vector3(float(w[0]), 0.0, float(w[1]))
		var basis := _basis(float(w[2]))
		for li in WH_LAMPS.size():
			var p: Array = WH_LAMPS[li]
			var lamp := OmniLight3D.new()
			lamp.name = "Warehouse%d_Lamp%d" % [wi, li]
			lamp.position = origin + basis * Vector3(float(p[0]), float(p[1]), float(p[2]))
			lamp.light_color = WH_LAMP_COLOR
			lamp.light_energy = WH_LAMP_ENERGY
			lamp.omni_range = WH_LAMP_RANGE
			lamp.omni_attenuation = 1.0
			lamp.light_specular = 0.2
			lamp.shadow_enabled = false
			holder.add_child(lamp)


static func _in_old_ramp_box(v: Vector3) -> bool:
	if v.y < OLD_RAMP_Y_MIN or v.y > OLD_RAMP_Y_MAX:
		return false
	for b in OLD_RAMP_BOXES:
		if v.x >= float(b[0]) and v.x <= float(b[1]) and v.z >= float(b[2]) and v.z <= float(b[3]):
			return true
	return false


## Cut the two old loading ramps out of the map mesh "depot_Props" and its trimesh collider.
static func _remove_old_ramps(root: Node3D) -> void:
	var props := root.find_child("depot_Props", true, false) as MeshInstance3D
	if props == null or props.mesh == null:
		return
	var src: Mesh = props.mesh
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var src_idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var tri_count: int = (src_idx.size() / 3) if src_idx.size() > 0 else verts.size() / 3
		var new_idx := PackedInt32Array()
		var removed := 0
		for t in tri_count:
			var ia: int = src_idx[t * 3] if src_idx.size() > 0 else t * 3
			var ib: int = src_idx[t * 3 + 1] if src_idx.size() > 0 else t * 3 + 1
			var ic: int = src_idx[t * 3 + 2] if src_idx.size() > 0 else t * 3 + 2
			if _in_old_ramp_box(verts[ia]) and _in_old_ramp_box(verts[ib]) and _in_old_ramp_box(verts[ic]):
				removed += 1
				continue
			new_idx.append(ia)
			new_idx.append(ib)
			new_idx.append(ic)
		if removed == 0:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		else:
			arrays[Mesh.ARRAY_INDEX] = new_idx
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(s))
	props.mesh = out
	for n in props.find_children("*", "CollisionShape3D", true, false):
		var shape := (n as CollisionShape3D).shape
		if shape is ConcavePolygonShape3D:
			var faces: PackedVector3Array = (shape as ConcavePolygonShape3D).get_faces()
			var kept := PackedVector3Array()
			for f in range(0, faces.size() - 2, 3):
				if _in_old_ramp_box(faces[f]) and _in_old_ramp_box(faces[f + 1]) and _in_old_ramp_box(faces[f + 2]):
					continue
				kept.append(faces[f])
				kept.append(faces[f + 1])
				kept.append(faces[f + 2])
			if kept.size() != faces.size():
				var new_shape := ConcavePolygonShape3D.new()
				new_shape.set_faces(kept)
				(n as CollisionShape3D).shape = new_shape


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
