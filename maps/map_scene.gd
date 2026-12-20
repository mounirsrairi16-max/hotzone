class_name MapScene
extends Node3D
## A real, Blender-built HOTZONE map: loads the map's GLB (visuals, static
## trimesh collision from the "*-col" groups, spawn markers), and sets the
## map's own lighting, sky and fog (golden-hour desert, overcast depot,
## bright city, cold mountain morning).

const SCENES := {
	"outpost": "res://assets/maps/outpost.glb",
	"depot": "res://assets/maps/depot.glb",
	"district": "res://assets/maps/district.glb",
	"camp": "res://assets/maps/camp.glb",
}

## Sky / sun / fog per map. All colours are linear-ish sRGB values.
const LOOKS := {
	"outpost": {
		"sky_top": Color(0.20, 0.33, 0.52), "sky_horizon": Color(0.88, 0.68, 0.46),
		"ground_bottom": Color(0.28, 0.22, 0.15), "ground_horizon": Color(0.70, 0.56, 0.38),
		"sun_rot": Vector3(-30.0, -55.0, 0.0), "sun_color": Color(1.0, 0.80, 0.58), "sun_energy": 1.55,
		"ambient": 0.70, "fog_color": Color(0.82, 0.66, 0.48), "fog_density": 0.0032, "exposure": 1.0,
	},
	"depot": {
		"sky_top": Color(0.30, 0.35, 0.42), "sky_horizon": Color(0.66, 0.69, 0.72),
		"ground_bottom": Color(0.19, 0.20, 0.21), "ground_horizon": Color(0.52, 0.54, 0.56),
		"sun_rot": Vector3(-54.0, 22.0, 0.0), "sun_color": Color(0.88, 0.92, 1.0), "sun_energy": 1.10,
		"ambient": 0.95, "fog_color": Color(0.60, 0.64, 0.68), "fog_density": 0.0055, "exposure": 1.05,
	},
	"district": {
		"sky_top": Color(0.16, 0.40, 0.72), "sky_horizon": Color(0.66, 0.78, 0.90),
		"ground_bottom": Color(0.20, 0.20, 0.20), "ground_horizon": Color(0.55, 0.60, 0.66),
		"sun_rot": Vector3(-58.0, 34.0, 0.0), "sun_color": Color(1.0, 0.97, 0.91), "sun_energy": 1.65,
		"ambient": 0.80, "fog_color": Color(0.70, 0.77, 0.86), "fog_density": 0.0018, "exposure": 0.95,
	},
	"camp": {
		"sky_top": Color(0.12, 0.21, 0.40), "sky_horizon": Color(0.62, 0.69, 0.80),
		"ground_bottom": Color(0.16, 0.17, 0.19), "ground_horizon": Color(0.46, 0.50, 0.56),
		"sun_rot": Vector3(-24.0, 42.0, 0.0), "sun_color": Color(1.0, 0.88, 0.78), "sun_energy": 1.35,
		"ambient": 0.85, "fog_color": Color(0.64, 0.70, 0.79), "fog_density": 0.0065, "exposure": 1.05,
	},
}

## District v4 only: GPU-instanced crashed cars + Soviet panel upper storeys.
const DISTRICT_V4 := preload("res://maps/district_v4_features.gd")
## Depot v5 only: new warehouse LODs + new container LODs / colour variants / box colliders.
const DEPOT_V5 := preload("res://maps/depot_v5_features.gd")

var id: String = "outpost"
var _spawns: Array[Transform3D] = []


func _init(map_id: String = "outpost") -> void:
	id = map_id


func _ready() -> void:
	var path: String = SCENES.get(id, SCENES["outpost"])
	var ps: PackedScene = load(path)
	if ps != null:
		var map_root: Node3D = ps.instantiate()
		add_child(map_root)
		if id == "district":
			DISTRICT_V4.apply(map_root)
		elif id == "depot":
			DEPOT_V5.apply(map_root)
	else:
		push_error("MapScene: missing map " + path)
	_collect_spawns()
	_setup_environment()


## Blue spawns first, then red, read from the map's spawn markers.
func _collect_spawns() -> void:
	var blue: Array[Transform3D] = []
	var red: Array[Transform3D] = []
	for n in find_children("spawn_*", "Node3D", true, false):
		var t: Transform3D = (n as Node3D).global_transform
		t.origin.y = 0.05
		if str(n.name).begins_with("spawn_blue"):
			blue.append(t)
		elif str(n.name).begins_with("spawn_red"):
			red.append(t)
	_spawns = blue + red


func _setup_environment() -> void:
	var look: Dictionary = LOOKS.get(id, LOOKS["outpost"])
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = look.sky_top
	sm.sky_horizon_color = look.sky_horizon
	sm.ground_bottom_color = look.ground_bottom
	sm.ground_horizon_color = look.ground_horizon
	sm.sun_angle_max = 18.0
	sm.sun_curve = 0.12
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(look.ambient)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(look.exposure)
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = look.fog_color
	env.fog_density = float(look.fog_density)
	env.fog_sky_affect = 0.35
	# Light filmic grade: slight contrast + saturation.
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = look.sun_rot
	sun.light_color = look.sun_color
	sun.light_energy = float(look.sun_energy)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 110.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)


func spawn_points() -> Array[Transform3D]:
	return _spawns


func pickup_spots() -> Array:
	return []
