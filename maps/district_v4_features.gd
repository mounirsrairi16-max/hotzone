extends RefCounted
## District v4 set dressing (map-specific, visual + car colliders only):
## - USSR panel upper storeys on the 8 enterable buildings (ground floors untouched).
##   All 8 copies share ONE Mesh + Material through a MultiMesh (GPU instancing, 2 draw calls).
## - 7 crashed abandoned cars replacing the 10 old box cars.
##   Every car uses 3 shared LOD meshes with per-node visibility ranges (LOD0 near -> LOD2 far)
##   and one simple BoxShape3D collider (layer 1 = Sim.LAYER_WORLD, so player, bots and the
##   runtime navmesh bake see it like the old car colliders).

const DIR := "res://assets/maps/district_v4/"
const PANEL_FILE := "ussr_panel_section.glb"
const CAR_LOD_FILES := ["car_lod0.glb", "car_lod1.glb", "car_lod2.glb"]
## Visibility range [begin_m, end_m] per car LOD (exact hand-over, no object pop-in/out).
const CAR_LOD_RANGES := [[0.0, 27.0], [27.0, 54.0], [54.0, 120.0]]
## Bounds of the 8 placed panel storeys (custom AABB so culling never drops the MultiMesh).
const PANEL_AABB := AABB(Vector3(-41.5, 3.0, -24.5), Vector3(83.0, 19.5, 49.0))

## Cars: [x, z, yaw_deg]. yaw 0 = length along Z. Kept on the road edges, clear of the
## central crossroads, spawn points and building entrances.
const CARS := [
	[-17.5, 2.45, 188.0],
	[-26.5, -2.55, 12.0],
	[14.5, -2.55, -12.0],
	[26.0, 2.45, 168.0],
	[2.65, 15.5, 96.0],
	[-2.65, -16.0, -96.0],
	[2.75, -23.0, 108.0],
]
## Simple car collider (body only, without the open doors): size and centre height.
const CAR_BOX := Vector3(2.05, 1.45, 4.05)
const CAR_BOX_Y := 0.725

## Panel upper storeys: [x, z, yaw_deg, scale, base_y].
## The detailed facade + real gable face the two streets at the central crossroads;
## the plain concrete cut faces point to the perimeter wall.
const PANELS := [
	[-18.5, 17.0, 180.0, 1.02, 3.80],
	[18.5, 17.0, -90.0, 1.02, 3.80],
	[-18.5, -17.0, 90.0, 1.02, 3.80],
	[18.5, -17.0, 0.0, 1.02, 3.80],
	[-32.0, 13.5, 180.0, 0.82, 3.58],
	[32.0, 13.5, 180.0, 0.82, 3.58],
	[-32.0, -13.5, 0.0, 0.82, 3.58],
	[32.0, -13.5, 0.0, 0.82, 3.58],
]


static func apply(root: Node3D) -> void:
	_add_panels(root)
	_add_cars(root)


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
		push_error("DistrictV4: missing " + path)
		return null
	var tmp := ps.instantiate()
	var mi := _first_mesh(tmp)
	var mesh: Mesh = mi.mesh if mi != null else null
	tmp.free()
	return mesh


static func _basis(yaw_deg: float, scale: float = 1.0) -> Basis:
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	if not is_equal_approx(scale, 1.0):
		b = b.scaled(Vector3(scale, scale, scale))
	return b


static func _add_panels(root: Node3D) -> void:
	var mesh := _mesh_of(PANEL_FILE)
	if mesh == null:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = PANELS.size()
	for i in PANELS.size():
		var p: Array = PANELS[i]
		mm.set_instance_transform(i, Transform3D(_basis(float(p[2]), float(p[3])), Vector3(float(p[0]), float(p[4]), float(p[1]))))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "DistrictV4_Panels"
	mmi.multimesh = mm
	mmi.custom_aabb = PANEL_AABB
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mmi)


static func _add_cars(root: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "DistrictV4_Cars"
	root.add_child(holder)
	# Simple static box colliders (one per car). Layer 1 = Sim.LAYER_WORLD.
	var body := StaticBody3D.new()
	body.name = "DistrictV4_CarColliders"
	body.collision_layer = 1
	body.collision_mask = 0
	holder.add_child(body)
	var shape := BoxShape3D.new()
	shape.size = CAR_BOX
	for c in CARS:
		var cs := CollisionShape3D.new()
		cs.name = "CarBox"
		cs.shape = shape
		cs.transform = Transform3D(_basis(float(c[2])), Vector3(float(c[0]), CAR_BOX_Y, float(c[1])))
		body.add_child(cs)
	# Per-car LOD meshes. Meshes are loaded once and shared by all cars that use that LOD.
	for li in CAR_LOD_FILES.size():
		var mesh := _mesh_of(CAR_LOD_FILES[li])
		if mesh == null:
			continue
		for i in CARS.size():
			var c: Array = CARS[i]
			var mi := MeshInstance3D.new()
			mi.name = "Car%d_LOD%d" % [i, li]
			mi.mesh = mesh
			mi.transform = Transform3D(_basis(float(c[2])), Vector3(float(c[0]), 0.0, float(c[1])))
			mi.visibility_range_begin = float(CAR_LOD_RANGES[li][0])
			mi.visibility_range_end = float(CAR_LOD_RANGES[li][1])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if li < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)
