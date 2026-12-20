class_name MapScene
extends Node3D
## A real, Blender-built HOTZONE map: loads the map's GLB (visuals, static
## trimesh collision from the "*-col" groups, spawn markers), and sets the
## map's own lighting, sky, fog and grade. Every map has its own mood:
## golden-hour desert outpost, blue-hour industrial depot, warm late-afternoon
## city district, cold mountain sunrise camp. All of it is code-only (no new
## textures or meshes), so it adds no size to the game and is cheap enough for
## the mobile renderer.

const SCENES := {
	"outpost": "res://assets/maps/outpost.glb",
	"depot": "res://assets/maps/depot.glb",
	"district": "res://assets/maps/district.glb",
	"camp": "res://assets/maps/camp.glb",
}

## Per-map look. Colours are sRGB-ish values.
##   sky_*        : procedural sky colours
##   sun_*        : key light (direction, colour, energy)
##   ambient      : sky ambient energy
##   fill_*       : soft shadowless bounce light (opposite the sun)
##   fog_*        : depth fog colour / density / sun scatter
##   exposure, contrast, saturation, brightness : tonemap + grade
##   glow_*       : bloom on bright sunlit spots and lamps
const LOOKS := {
	"outpost": {
		# Golden hour over dusty sand: deep blue sky, amber sun, warm haze.
		"sky_top": Color(0.15, 0.31, 0.60), "sky_horizon": Color(0.98, 0.68, 0.40),
		"ground_bottom": Color(0.24, 0.17, 0.11), "ground_horizon": Color(0.80, 0.55, 0.32),
		"sun_rot": Vector3(-26.0, -55.0, 0.0), "sun_color": Color(1.0, 0.77, 0.52), "sun_energy": 2.1,
		"ambient": 0.56, "ambient_color": Color(0.62, 0.70, 0.95),
		"fill_rot": Vector3(-52.0, 125.0, 0.0), "fill_color": Color(1.0, 0.74, 0.50), "fill_energy": 0.34,
		"fog_color": Color(0.95, 0.69, 0.44), "fog_density": 0.0030, "fog_sun_scatter": 0.32,
		"exposure": 0.97, "contrast": 1.10, "saturation": 1.10, "brightness": 1.0,
		"glow_intensity": 0.34, "glow_bloom": 0.04, "glow_threshold": 1.05,
	},
	"depot": {
		# Blue hour in an industrial yard: cold dusk sky, low amber sun on the
		# brick and steel, warm lamps inside the warehouses (see depot_v5_features).
		"sky_top": Color(0.10, 0.16, 0.31), "sky_horizon": Color(0.66, 0.55, 0.58),
		"ground_bottom": Color(0.10, 0.11, 0.15), "ground_horizon": Color(0.38, 0.37, 0.44),
		"sun_rot": Vector3(-19.0, 22.0, 0.0), "sun_color": Color(1.0, 0.79, 0.60), "sun_energy": 1.55,
		"ambient": 0.62, "ambient_color": Color(0.56, 0.66, 0.95),
		"fill_rot": Vector3(-46.0, -158.0, 0.0), "fill_color": Color(0.58, 0.70, 1.0), "fill_energy": 0.30,
		"fog_color": Color(0.46, 0.50, 0.64), "fog_density": 0.0062, "fog_sun_scatter": 0.22,
		"exposure": 1.02, "contrast": 1.10, "saturation": 1.16, "brightness": 1.0,
		"glow_intensity": 0.44, "glow_bloom": 0.06, "glow_threshold": 0.95,
	},
	"district": {
		# Clear late afternoon in the city: crisp blue sky, warm low sun, long
		# shadows and a soft cool sky fill on the shaded facades.
		"sky_top": Color(0.11, 0.31, 0.68), "sky_horizon": Color(0.95, 0.77, 0.58),
		"ground_bottom": Color(0.18, 0.18, 0.19), "ground_horizon": Color(0.58, 0.60, 0.64),
		"sun_rot": Vector3(-36.0, 34.0, 0.0), "sun_color": Color(1.0, 0.86, 0.68), "sun_energy": 2.2,
		"ambient": 0.60, "ambient_color": Color(0.60, 0.72, 0.98),
		"fill_rot": Vector3(-42.0, -146.0, 0.0), "fill_color": Color(0.62, 0.75, 1.0), "fill_energy": 0.30,
		"fog_color": Color(0.82, 0.77, 0.72), "fog_density": 0.0015, "fog_sun_scatter": 0.16,
		"exposure": 0.95, "contrast": 1.10, "saturation": 1.14, "brightness": 1.0,
		"glow_intensity": 0.26, "glow_bloom": 0.03, "glow_threshold": 1.12,
	},
	"camp": {
		# Cold mountain sunrise: pink-gold light on the cliffs and tents, blue
		# shade in the valley, light valley haze.
		"sky_top": Color(0.10, 0.21, 0.46), "sky_horizon": Color(1.0, 0.72, 0.52),
		"ground_bottom": Color(0.12, 0.14, 0.19), "ground_horizon": Color(0.52, 0.47, 0.52),
		"sun_rot": Vector3(-22.0, 42.0, 0.0), "sun_color": Color(1.0, 0.80, 0.60), "sun_energy": 2.35,
		"ambient": 0.88, "ambient_color": Color(0.62, 0.74, 1.0),
		"fill_rot": Vector3(-40.0, -138.0, 0.0), "fill_color": Color(0.64, 0.76, 1.0), "fill_energy": 0.50,
		"fog_color": Color(0.88, 0.74, 0.68), "fog_density": 0.0040, "fog_sun_scatter": 0.36,
		"exposure": 1.16, "contrast": 1.08, "saturation": 1.12, "brightness": 1.0,
		"glow_intensity": 0.34, "glow_bloom": 0.05, "glow_threshold": 1.05,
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
	sm.sky_energy_multiplier = float(look.get("sky_energy", 1.0))
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Sky light for ambient + reflections, tinted per map (blue shade, warm bounce).
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = look.get("ambient_color", Color(0.6, 0.66, 0.8))
	env.ambient_light_sky_contribution = 0.5
	env.ambient_light_energy = float(look.ambient)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(look.exposure)
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = look.fog_color
	env.fog_density = float(look.fog_density)
	env.fog_sun_scatter = float(look.get("fog_sun_scatter", 0.0))
	env.fog_sky_affect = 0.35
	env.fog_aerial_perspective = 0.25
	# Bloom: sunlit metal, sand glints and depot lamps get a soft filmic glow.
	env.glow_enabled = true
	env.glow_intensity = float(look.get("glow_intensity", 0.3))
	env.glow_strength = 1.0
	env.glow_bloom = float(look.get("glow_bloom", 0.04))
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = float(look.get("glow_threshold", 1.05))
	env.glow_hdr_scale = 2.0
	env.set_glow_level(1, 0.0)
	env.set_glow_level(2, 0.6)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.6)
	env.set_glow_level(5, 0.0)
	# Filmic grade per map.
	env.adjustment_enabled = true
	env.adjustment_brightness = float(look.get("brightness", 1.0))
	env.adjustment_contrast = float(look.get("contrast", 1.08))
	env.adjustment_saturation = float(look.get("saturation", 1.1))
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = look.sun_rot
	sun.light_color = look.sun_color
	sun.light_energy = float(look.sun_energy)
	sun.light_specular = 0.7
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 110.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	# Shadowless bounce fill opposite the sun: lifts shaded faces with the
	# mood colour of the map instead of leaving them flat black.
	if float(look.get("fill_energy", 0.0)) > 0.0:
		var fill := DirectionalLight3D.new()
		fill.name = "Fill"
		fill.rotation_degrees = look.get("fill_rot", Vector3(-40.0, 0.0, 0.0))
		fill.light_color = look.get("fill_color", Color(1, 1, 1))
		fill.light_energy = float(look.fill_energy)
		fill.light_specular = 0.0
		fill.shadow_enabled = false
		add_child(fill)


func spawn_points() -> Array[Transform3D]:
	return _spawns


func pickup_spots() -> Array:
	return []
