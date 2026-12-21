class_name MapScene
extends Node3D
## A real, Blender-built HOTZONE map: loads the map's GLB (visuals, static
## trimesh collision from the "*-col" groups, spawn markers), and sets the
## map's own realistic lighting, sky, haze and film grade. Every map has its
## own weather and time of day: dusty desert afternoon (outpost), overcast
## blue-hour industrial yard (depot), clear city afternoon with broken clouds
## (district), cold misty mountain morning (camp). All of it is code-only
## (a sky shader + environment values, no new textures or meshes), so it adds
## no size to the game and stays cheap for the mobile renderer.

const SCENES := {
	"outpost": "res://assets/maps/outpost.glb",
	"depot": "res://assets/maps/depot.glb",
	"district": "res://assets/maps/district.glb",
	"camp": "res://assets/maps/camp.glb",
}

const SKY_SHADER := preload("res://maps/sky_realistic.gdshader")

## Per-map look. Colours are sRGB-ish values.
##   sky_* / cloud_* / haze / sun_glow / sun_disc_size : sky shader
##   sun_*        : key light (direction, colour, energy, softness in degrees)
##   ambient, ambient_color, ambient_sky : sky light
##   fill_*       : soft shadowless bounce light (opposite the sun)
##   fog_*        : depth haze colour / density / aerial perspective / sun scatter
##   tonemap      : "agx" (filmic, natural highlights) or "aces"
##   exposure, contrast, saturation, brightness : tonemap + grade
##   grade_shadow / grade_highlight / grade_lift : film colour grade (1D LUT)
##   glow_*       : weak bloom on lamps and the sun disc only
const LOOKS := {
	"outpost": {
		# Dusty desert afternoon: pale blue sky with thin high cloud, a hard
		# warm sun, neutral warm-grey dust haze in the distance.
		"sky_top": Color(0.14, 0.34, 0.66), "sky_horizon": Color(0.74, 0.78, 0.82),
		"horizon_tint": Color(1.0, 0.86, 0.70), "ground_color": Color(0.52, 0.46, 0.38),
		"cloud_light": Color(0.93, 0.93, 0.92), "cloud_dark": Color(0.50, 0.52, 0.56),
		"cloud_cover": 0.46, "cloud_scale": 0.9, "cloud_sharpness": 0.5, "cloud_offset": Vector2(3.1, 1.7),
		"sun_glow": 0.5, "sun_disc_size": 0.8, "haze": 0.55, "horizon_curve": 0.35, "gradient_power": 2.2,
		"sun_rot": Vector3(-32.0, -55.0, 0.0), "sun_color": Color(1.0, 0.86, 0.70), "sun_energy": 2.15, "sun_softness": 1.0,
		"ambient": 0.46, "ambient_color": Color(0.78, 0.80, 0.88), "ambient_sky": 0.7,
		"fill_rot": Vector3(-52.0, 125.0, 0.0), "fill_color": Color(0.82, 0.80, 0.74), "fill_energy": 0.30,
		"fog_color": Color(0.74, 0.67, 0.56), "fog_density": 0.0026, "fog_aerial": 0.55, "fog_sun_scatter": 0.15,
		"tonemap": "agx", "exposure": 0.84, "contrast": 1.12, "saturation": 0.86, "brightness": 1.0,
		"grade_shadow": Color(0.96, 0.99, 1.04), "grade_highlight": Color(1.03, 1.0, 0.96), "grade_lift": 0.012,
		"glow_intensity": 0.14, "glow_bloom": 0.0, "glow_threshold": 1.35,
	},
	"depot": {
		# Overcast blue hour in an industrial yard: heavy grey cloud deck, cold
		# ambient, one low warm sun break, warm lamps inside the warehouses
		# (see depot_v5_features).
		"sky_top": Color(0.17, 0.23, 0.36), "sky_horizon": Color(0.52, 0.54, 0.60),
		"horizon_tint": Color(1.0, 0.82, 0.66), "ground_color": Color(0.24, 0.25, 0.29),
		"cloud_light": Color(0.72, 0.74, 0.80), "cloud_dark": Color(0.26, 0.29, 0.37),
		"cloud_cover": 0.72, "cloud_scale": 1.1, "cloud_sharpness": 0.6, "cloud_offset": Vector2(8.3, 2.4),
		"sun_glow": 0.4, "sun_disc_size": 1.2, "haze": 0.6, "horizon_curve": 0.5, "gradient_power": 2.0,
		"sun_rot": Vector3(-22.0, 22.0, 0.0), "sun_color": Color(1.0, 0.82, 0.64), "sun_energy": 1.6, "sun_softness": 1.5,
		"ambient": 0.60, "ambient_color": Color(0.66, 0.74, 0.92), "ambient_sky": 0.7,
		"fill_rot": Vector3(-46.0, -158.0, 0.0), "fill_color": Color(0.60, 0.70, 0.92), "fill_energy": 0.24,
		"fog_color": Color(0.44, 0.48, 0.58), "fog_density": 0.0038, "fog_aerial": 0.5, "fog_sun_scatter": 0.10,
		"tonemap": "agx", "exposure": 0.98, "contrast": 1.12, "saturation": 0.84, "brightness": 1.0,
		"grade_shadow": Color(0.95, 0.99, 1.06), "grade_highlight": Color(1.04, 1.0, 0.94), "grade_lift": 0.012,
		"glow_intensity": 0.28, "glow_bloom": 0.02, "glow_threshold": 1.15,
	},
	"district": {
		# Clear late afternoon in the city: blue sky with broken white clouds,
		# crisp sun, long cool shadows, light grey-blue distance haze.
		"sky_top": Color(0.15, 0.36, 0.70), "sky_horizon": Color(0.75, 0.80, 0.86),
		"horizon_tint": Color(1.0, 0.90, 0.78), "ground_color": Color(0.50, 0.50, 0.52),
		"cloud_light": Color(0.96, 0.96, 0.95), "cloud_dark": Color(0.52, 0.55, 0.62),
		"cloud_cover": 0.48, "cloud_scale": 1.0, "cloud_sharpness": 0.5, "cloud_offset": Vector2(1.3, 6.2),
		"sun_glow": 0.45, "sun_disc_size": 0.8, "haze": 0.45, "horizon_curve": 0.3, "gradient_power": 2.3,
		"sun_rot": Vector3(-38.0, 34.0, 0.0), "sun_color": Color(1.0, 0.91, 0.80), "sun_energy": 2.35, "sun_softness": 1.0,
		"ambient": 0.48, "ambient_color": Color(0.70, 0.80, 0.96), "ambient_sky": 0.7,
		"fill_rot": Vector3(-42.0, -146.0, 0.0), "fill_color": Color(0.68, 0.78, 0.95), "fill_energy": 0.22,
		"fog_color": Color(0.62, 0.68, 0.76), "fog_density": 0.0017, "fog_aerial": 0.6, "fog_sun_scatter": 0.08,
		"tonemap": "agx", "exposure": 0.86, "contrast": 1.12, "saturation": 0.88, "brightness": 1.0,
		"grade_shadow": Color(0.96, 0.99, 1.04), "grade_highlight": Color(1.03, 1.0, 0.96), "grade_lift": 0.010,
		"glow_intensity": 0.12, "glow_bloom": 0.0, "glow_threshold": 1.4,
	},
	"camp": {
		# Cold, misty mountain morning: pale overcast sky with a bright warm
		# break low behind the peaks, heavy low valley mist, cold blue shade,
		# warm rim light on the cliffs and tents.
		"sky_top": Color(0.22, 0.30, 0.46), "sky_horizon": Color(0.74, 0.74, 0.76),
		"horizon_tint": Color(1.0, 0.84, 0.68), "ground_color": Color(0.40, 0.42, 0.46),
		"cloud_light": Color(0.86, 0.85, 0.84), "cloud_dark": Color(0.38, 0.42, 0.50),
		"cloud_cover": 0.66, "cloud_scale": 1.15, "cloud_sharpness": 0.6, "cloud_offset": Vector2(5.4, 9.1),
		"sun_glow": 0.55, "sun_disc_size": 1.4, "haze": 0.7, "horizon_curve": 0.55, "gradient_power": 2.0,
		"sun_rot": Vector3(-24.0, 42.0, 0.0), "sun_color": Color(1.0, 0.86, 0.70), "sun_energy": 2.7, "sun_softness": 1.8,
		"ambient": 0.82, "ambient_color": Color(0.72, 0.80, 0.94), "ambient_sky": 0.7,
		"fill_rot": Vector3(-40.0, -138.0, 0.0), "fill_color": Color(0.70, 0.78, 0.94), "fill_energy": 0.36,
		"fog_color": Color(0.66, 0.66, 0.68), "fog_density": 0.0016, "fog_aerial": 0.5, "fog_sun_scatter": 0.20,
		"tonemap": "agx", "exposure": 1.08, "contrast": 1.12, "saturation": 0.78, "brightness": 1.0,
		"grade_shadow": Color(0.95, 0.99, 1.06), "grade_highlight": Color(1.04, 1.0, 0.95), "grade_lift": 0.014,
		"glow_intensity": 0.14, "glow_bloom": 0.0, "glow_threshold": 1.35,
	},
}

## Flat-shaded (= low-poly looking) rock surfaces per map. Their normals are
## recomputed smooth at load time so the rock reads as real stone, not facets.
const SMOOTH_ROCK := {
	"camp": ["camp_cliff", "camp_snow"],
	"outpost": ["desert_rock"],
}

## Runtime material fixes (code-only, nothing is added to the game size):
##  - the shared rock albedo texture is near-black (0.13); a >1 albedo tint
##    lifts it to sunlit rock (warm sandstone in outpost, grey granite in camp)
##  - camp grass ground is tinted drier / greyer so it stops looking toy green
## Tints multiply the albedo texture (values above 1 are allowed in Godot).
const MAT_TINT := {
	"camp": {"camp_cliff": Color(2.25, 2.12, 1.95), "camp_ground": Color(0.88, 0.86, 0.76), "pine_foliage": Color(0.95, 0.98, 0.80)},
	"outpost": {"desert_rock": Color(2.35, 2.15, 1.90), "sandstone": Color(0.84, 0.74, 0.62), "sand": Color(0.90, 0.82, 0.70), "concrete_wall": Color(0.54, 0.55, 0.55)},
	"depot": {"depot_wood": Color(0.78, 0.80, 0.78)},
	"district": {"city_white": Color(0.86, 0.84, 0.80), "city_plaster": Color(0.90, 0.87, 0.82), "awning_red": Color(0.72, 0.64, 0.60), "urban_foliage": Color(0.82, 0.86, 0.66)},
}
## Camp tents: the shipped canvas albedo is a flat 512 px colour with no detail,
## so it is swapped for a procedural woven-canvas albedo + normal (generated at
## load, tileable, 256 px). Values multiply the generated canvas colour.
const MAT_CANVAS := {
	"camp": {"tent_canvas_dark": Color(1.06, 1.04, 0.98), "tent_canvas": Color(1.12, 1.09, 1.0)},
}
## Baked vertex ambient occlusion (contact shadows in corners and dark bases
## on walls, crates, rocks and tents). Rays are cast against the map's own
## static collision at load. Code-only, adds no size to the game.
##   strength : how dark a fully occluded vertex gets (0 = off)
##   dist     : ray length in metres (how far occlusion reaches)
##   floor    : lowest albedo multiplier a vertex can get
const AO_SETTINGS := {
	"outpost": {"strength": 0.80, "dist": 2.6, "floor": 0.45},
	"depot": {"strength": 0.85, "dist": 2.4, "floor": 0.42},
	"district": {"strength": 0.80, "dist": 2.2, "floor": 0.50},
	"camp": {"strength": 0.75, "dist": 2.6, "floor": 0.48},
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
	_fix_materials()
	_smooth_rock_normals()
	_weather_materials()
	_collect_spawns()
	_setup_environment()
	_bake_vertex_ao()


## Applies MAT_TINT (albedo colour) and MAT_CANVAS (procedural canvas albedo +
## normal) per material name, as per-surface material overrides.
func _fix_materials() -> void:
	var tints: Dictionary = MAT_TINT.get(id, {})
	var canvases: Dictionary = MAT_CANVAS.get(id, {})
	if tints.is_empty() and canvases.is_empty():
		return
	var canvas_tex: Array = []
	for n in find_children("*", "MeshInstance3D", true, false):
		var inst := n as MeshInstance3D
		var mesh: Mesh = inst.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat: Material = mesh.surface_get_material(s)
			if mat == null:
				continue
			var mname := mat.resource_name
			var do_tint: bool = tints.has(mname)
			var do_canvas: bool = canvases.has(mname)
			if not (do_tint or do_canvas):
				continue
			var dup: BaseMaterial3D = mat.duplicate() as BaseMaterial3D
			if dup == null:
				continue
			if do_tint:
				var c: Color = dup.albedo_color
				var t: Color = tints[mname]
				dup.albedo_color = Color(c.r * t.r, c.g * t.g, c.b * t.b, c.a)
			if do_canvas:
				if canvas_tex.is_empty():
					canvas_tex = _make_canvas_textures()
				dup.albedo_texture = canvas_tex[0]
				dup.normal_texture = canvas_tex[1]
				dup.normal_enabled = true
				var ct: Color = canvases[mname]
				dup.albedo_color = Color(ct.r, ct.g, ct.b, 1.0)
			inst.set_surface_override_material(s, dup)


## Tileable military canvas (256 px): woven threads, hanging folds, seams with
## stitch dashes and dirt stains. Returns [albedo, normal].
func _make_canvas_textures() -> Array:
	var n := 256
	var col := Image.create(n, n, false, Image.FORMAT_RGB8)
	var hgt := PackedFloat32Array()
	hgt.resize(n * n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7331
	# Low-frequency tileable fields (integer-frequency sinusoids): folds, stains, grime.
	var fields: Array = []
	for spec in [[5, 1, 3, 0.22], [7, 1, 6, 0.20], [4, 2, 2, 0.12]]:
		var terms: Array = []
		var tot := 0.0
		for i in int(spec[0]):
			var kx := rng.randi_range(int(spec[1]), int(spec[2]))
			var ky := rng.randi_range(0, int(spec[2]))
			var a := 1.0 / float(kx + ky + 1)
			terms.append([kx, ky, rng.randf() * TAU, a])
			tot += a
		fields.append([terms, float(spec[3]) / tot])
	# Per-axis thread ridges (pitch 2 px = 128 threads, tiles at 256).
	var ridge := PackedFloat32Array()
	ridge.resize(n)
	for i in n:
		ridge[i] = sin(PI * fposmod(i * 0.5, 1.0))
	var base := Color(0.45, 0.42, 0.34)
	var dirt := Color(0.20, 0.175, 0.13)
	var tau_n := TAU / float(n)
	for y in n:
		for x in n:
			var fold := 0.0
			var stain := 0.0
			var grime := 0.0
			for fi in fields.size():
				var terms: Array = fields[fi][0]
				var acc := 0.0
				for t in terms:
					acc += float(t[3]) * sin(tau_n * (int(t[0]) * x + int(t[1]) * y) + float(t[2]))
				acc *= float(fields[fi][1])
				if fi == 0:
					fold = acc
				elif fi == 1:
					stain = acc
				else:
					grime = acc
			var strip := (x >> 6) & 3
			var strip_tone := 1.0 + (float(strip) - 1.5) * 0.03
			var rx := ridge[x]
			var ry := ridge[y]
			var weave := 0.0
			if (((x >> 1) + (y >> 1)) & 1) == 0:
				weave = rx * (0.55 + 0.45 * ry)
			else:
				weave = ry * (0.55 + 0.45 * rx)
			var gap := clampf(1.0 - minf(rx, ry) * 6.0, 0.0, 1.0)
			var shade := 1.0 + 0.26 * fold + (weave - 0.5) * 0.20 - gap * 0.14 + rng.randf_range(-0.02, 0.02)
			# Vertical seams every 64 px: 1 px dark seam + stitch dashes beside it.
			var sx := x & 63
			if sx < 1:
				shade *= 0.55
			elif (sx == 2 or sx == 3) and (y & 7) < 4:
				shade *= 1.14
			shade *= strip_tone
			var r := base.r * shade
			var g := base.g * shade
			var b := base.b * shade
			var d := clampf(stain * 0.9 + grime * 0.35, 0.0, 1.0) * 0.34
			r = r * (1.0 - d) + dirt.r * shade * 0.85 * d
			g = g * (1.0 - d) + dirt.g * shade * 0.85 * d
			b = b * (1.0 - d) + dirt.b * shade * 0.85 * d
			col.set_pixel(x, y, Color(clampf(r, 0.0, 1.0), clampf(g, 0.0, 1.0), clampf(b, 0.0, 1.0)))
			hgt[y * n + x] = weave * 0.65 - gap * 0.20 + fold * 0.55
	# Normal map from the height field (wrap at the edges).
	var nrm := Image.create(n, n, false, Image.FORMAT_RGB8)
	var strength := 1.5
	for y in n:
		var y0 := (y - 1 + n) % n
		var y1 := (y + 1) % n
		for x in n:
			var x0 := (x - 1 + n) % n
			var x1 := (x + 1) % n
			var dx := (hgt[y * n + x1] - hgt[y * n + x0]) * strength
			var dy := (hgt[y1 * n + x] - hgt[y0 * n + x]) * strength
			var nv := Vector3(-dx, dy, 1.0).normalized()
			nrm.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5))
	# Mipmaps: without them the 2 px weave shimmers / moires at distance.
	col.generate_mipmaps()
	nrm.generate_mipmaps()
	return [ImageTexture.create_from_image(col), ImageTexture.create_from_image(nrm)]


## Adds a generated dirt / wear overlay (detail texture, multiply blend) to
## every opaque textured surface. Real walls, roofs, concrete and ground are
## never one clean colour: stains, grime and dust patches break the flat look.
## Code-only: the 256 px tileable texture is generated at load.
func _weather_materials() -> void:
	var grunge: Texture2D = _make_grunge_texture()
	var cache := {}
	for n in find_children("*", "MeshInstance3D", true, false):
		var inst := n as MeshInstance3D
		var mesh: Mesh = inst.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat: Material = inst.get_surface_override_material(s)
			if mat == null:
				mat = mesh.surface_get_material(s)
			if mat == null or not (mat is BaseMaterial3D):
				continue
			var b := mat as BaseMaterial3D
			if b.albedo_texture == null or b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or b.emission_enabled:
				continue
			var key := b.get_instance_id()
			if not cache.has(key):
				if b.detail_enabled:
					cache[key] = b
				else:
					var dup := b.duplicate() as BaseMaterial3D
					dup.detail_enabled = true
					dup.detail_albedo = grunge
					dup.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
					dup.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
					cache[key] = dup
			var worn: BaseMaterial3D = cache[key]
			# Surfaces that use the mesh's own material get the new material on
			# the mesh (no override), so shared LOD meshes keep their shared
			# original material slots where other systems expect them.
			if inst.get_surface_override_material(s) != null:
				inst.set_surface_override_material(s, worn)
			elif mesh.surface_get_material(s) != worn:
				mesh.surface_set_material(s, worn)


## Tileable grime map (256 px, white with darker dirt patches): grime, dust
## and stains. Multiply-blended over albedo as a detail texture.
func _make_grunge_texture() -> ImageTexture:
	var n := 256
	var rng := RandomNumberGenerator.new()
	rng.seed = 9187
	var acc := PackedFloat32Array()
	acc.resize(n * n)
	for oct in [[8, 0.35], [16, 0.30], [32, 0.22], [64, 0.13]]:
		var freq: int = oct[0]
		var amp: float = oct[1]
		var grid := PackedFloat32Array()
		grid.resize(freq * freq)
		for i in freq * freq:
			grid[i] = rng.randf()
		var cell := float(n) / float(freq)
		for y in n:
			var gy := float(y) / cell
			var y0 := int(floor(gy)) % freq
			var y1 := (y0 + 1) % freq
			var fy := gy - floorf(gy)
			fy = fy * fy * (3.0 - 2.0 * fy)
			for x in n:
				var gx := float(x) / cell
				var x0 := int(floor(gx)) % freq
				var x1 := (x0 + 1) % freq
				var fx := gx - floorf(gx)
				fx = fx * fx * (3.0 - 2.0 * fx)
				var v := lerpf(lerpf(grid[y0 * freq + x0], grid[y0 * freq + x1], fx), lerpf(grid[y1 * freq + x0], grid[y1 * freq + x1], fx), fy)
				acc[y * n + x] += v * amp
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var v := acc[y * n + x]
			var dirt := smoothstep(0.50, 0.86, v)
			var m := 1.0 - 0.20 * dirt + rng.randf_range(-0.012, 0.012)
			img.set_pixel(x, y, Color(clampf(m, 0.0, 1.0), clampf(m * 0.985, 0.0, 1.0), clampf(m * 0.94, 0.0, 1.0)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Bakes ambient occlusion into vertex colours (multiplied into albedo). Each
## unique vertex casts a few cosine-weighted rays against the map's collision;
## corners, wall bases, under roofs and where ground meets walls get darker,
## which gives the contact shadows a real game has. Async (waits for physics).
func _bake_vertex_ao() -> void:
	var cfg: Dictionary = AO_SETTINGS.get(id, {})
	var strength: float = float(cfg.get("strength", 0.0))
	if strength <= 0.0:
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return
	var maxd: float = float(cfg.get("dist", 2.4))
	var floorv: float = float(cfg.get("floor", 0.45))
	var rays := 9
	var dirs: Array[Vector3] = []
	for i in rays:
		var r := sqrt((float(i) + 0.5) / float(rays))
		var phi := float(i) * 2.39996323
		dirs.append(Vector3(r * cos(phi), sqrt(maxf(0.0, 1.0 - r * r)), r * sin(phi)))
	var q := PhysicsRayQueryParameters3D.new()
	var ao_cache := {}
	var mat_cache := {}
	# Meshes shared by several instances (car / container / building LODs,
	# instanced panels) are skipped so their mesh data stays shared and memory
	# does not grow.
	var mesh_users := {}
	for n in find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			mesh_users[mi.mesh] = int(mesh_users.get(mi.mesh, 0)) + 1
	for n in find_children("*", "MeshInstance3D", true, false):
		var inst := n as MeshInstance3D
		var mesh: Mesh = inst.mesh
		if mesh == null or int(mesh_users.get(mesh, 0)) > 1:
			continue
		var xf := inst.global_transform
		var xf_b := xf.basis
		var out := ArrayMesh.new()
		var changed := false
		for s in mesh.get_surface_count():
			var mat: Material = inst.get_surface_override_material(s)
			if mat == null:
				mat = mesh.surface_get_material(s)
			var arrays: Array = mesh.surface_get_arrays(s)
			var verts = arrays[Mesh.ARRAY_VERTEX]
			var normals = arrays[Mesh.ARRAY_NORMAL]
			var use: bool = mat is BaseMaterial3D and verts != null and normals != null and normals.size() == verts.size()
			if use:
				var b := mat as BaseMaterial3D
				if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or b.emission_enabled:
					use = false
			if use:
				var colors := PackedColorArray()
				colors.resize(verts.size())
				for i in verts.size():
					var p: Vector3 = xf * verts[i]
					var key := Vector3i(roundi(p.x * 50.0), roundi(p.y * 50.0), roundi(p.z * 50.0))
					var ao: float = float(ao_cache.get(key, -1.0))
					if ao < 0.0:
						var nn: Vector3 = (xf_b * normals[i]).normalized()
						var t: Vector3 = nn.cross(Vector3(0.0, 1.0, 0.0))
						if t.length_squared() < 0.01:
							t = nn.cross(Vector3(1.0, 0.0, 0.0))
						t = t.normalized()
						var bt: Vector3 = t.cross(nn)
						var ang := float(i) * 2.39996323
						var ca := cos(ang)
						var sa := sin(ang)
						var t2: Vector3 = t * ca + bt * sa
						var b2: Vector3 = bt * ca - t * sa
						var origin: Vector3 = p + nn * 0.06
						var occ := 0.0
						for d in dirs:
							q.from = origin
							q.to = origin + (t2 * d.x + nn * d.y + b2 * d.z) * maxd
							var hit: Dictionary = space.intersect_ray(q)
							if not hit.is_empty():
								occ += 1.0 - 0.55 * (origin.distance_to(hit.position) / maxd)
						ao = clampf(1.0 - occ / float(rays) * strength, floorv, 1.0)
						ao_cache[key] = ao
					colors[i] = Color(ao, ao, ao, 1.0)
				arrays[Mesh.ARRAY_COLOR] = colors
				changed = true
			out.add_surface_from_arrays(mesh.surface_get_primitive_type(s), arrays)
			out.surface_set_material(s, mesh.surface_get_material(s))
			if use:
				var b2m := mat as BaseMaterial3D
				var mkey := b2m.get_instance_id()
				if not mat_cache.has(mkey):
					var dup := b2m.duplicate() as BaseMaterial3D
					dup.vertex_color_use_as_albedo = true
					mat_cache[mkey] = dup
				inst.set_surface_override_material(s, mat_cache[mkey])
		if changed:
			inst.mesh = out


## Rebuilds smooth (area-weighted, position-merged) normals on the rock
## surfaces listed in SMOOTH_ROCK. Code-only; nothing is added to the game size.
func _smooth_rock_normals() -> void:
	var wanted: Array = SMOOTH_ROCK.get(id, [])
	if wanted.is_empty():
		return
	for n in find_children("*", "MeshInstance3D", true, false):
		var inst := n as MeshInstance3D
		var mesh: Mesh = inst.mesh
		if mesh == null:
			continue
		var changed := false
		var out := ArrayMesh.new()
		for s in mesh.get_surface_count():
			var mat: Material = mesh.surface_get_material(s)
			var arrays: Array = mesh.surface_get_arrays(s)
			if mat != null and wanted.has(mat.resource_name) and arrays[Mesh.ARRAY_VERTEX] != null:
				arrays[Mesh.ARRAY_NORMAL] = _smooth_normals(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX])
				changed = true
			out.add_surface_from_arrays(mesh.surface_get_primitive_type(s), arrays)
			out.surface_set_material(s, mat)
		if changed:
			inst.mesh = out


func _smooth_normals(verts: PackedVector3Array, indices: Variant) -> PackedVector3Array:
	var acc := {}
	var keys: Array = []
	keys.resize(verts.size())
	for i in verts.size():
		var k := Vector3i(roundi(verts[i].x * 100.0), roundi(verts[i].y * 100.0), roundi(verts[i].z * 100.0))
		keys[i] = k
		if not acc.has(k):
			acc[k] = Vector3.ZERO
	var idx: PackedInt32Array = indices if indices != null else PackedInt32Array()
	var count: int = idx.size() if idx.size() > 0 else verts.size()
	var i := 0
	while i + 2 < count:
		var a: int = idx[i] if idx.size() > 0 else i
		var b: int = idx[i + 1] if idx.size() > 0 else i + 1
		var c: int = idx[i + 2] if idx.size() > 0 else i + 2
		var fn: Vector3 = (verts[b] - verts[a]).cross(verts[c] - verts[a])
		acc[keys[a]] += fn
		acc[keys[b]] += fn
		acc[keys[c]] += fn
		i += 3
	var res := PackedVector3Array()
	res.resize(verts.size())
	for j in verts.size():
		var nn: Vector3 = acc[keys[j]]
		res[j] = nn.normalized() if nn.length_squared() > 1e-12 else Vector3.UP
	return res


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


func _make_sky(look: Dictionary) -> Sky:
	var mat := ShaderMaterial.new()
	mat.shader = SKY_SHADER
	for key in ["sky_top", "sky_horizon", "horizon_tint", "ground_color", "cloud_light", "cloud_dark",
			"cloud_cover", "cloud_scale", "cloud_sharpness", "cloud_offset", "sun_glow", "sun_disc_size",
			"haze", "horizon_curve", "gradient_power"]:
		if look.has(key):
			mat.set_shader_parameter(key, look[key])
	mat.set_shader_parameter("sun_color_tint", look.get("horizon_tint", Color(1.0, 0.86, 0.70)))
	var sky := Sky.new()
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	return sky


## 1D film grade LUT (256x1): cool shadows, warm highlights, slight lift and
## a gentle S-curve. Applied after tonemapping, so it works on display values.
func _make_grade_lut(look: Dictionary) -> ImageTexture:
	var shadow: Color = look.get("grade_shadow", Color(1, 1, 1))
	var high: Color = look.get("grade_highlight", Color(1, 1, 1))
	var lift: float = float(look.get("grade_lift", 0.0))
	var img := Image.create(256, 1, false, Image.FORMAT_RGB8)
	for i in 256:
		var t := float(i) / 255.0
		var v := lift + (1.0 - lift) * t
		v = lerpf(v, v * v * (3.0 - 2.0 * v), 0.18)
		var tint: Color = high.lerp(shadow, pow(1.0 - t, 1.6))
		img.set_pixel(i, 0, Color(clampf(v * tint.r, 0.0, 1.0), clampf(v * tint.g, 0.0, 1.0), clampf(v * tint.b, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


func _setup_environment() -> void:
	var look: Dictionary = LOOKS.get(id, LOOKS["outpost"])
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = _make_sky(look)
	# Sky light for ambient + reflections, tinted per map (blue shade, warm bounce).
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = look.get("ambient_color", Color(0.7, 0.78, 0.92))
	env.ambient_light_sky_contribution = float(look.get("ambient_sky", 0.7))
	env.ambient_light_energy = float(look.ambient)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Filmic tonemap: AgX rolls highlights off naturally (no clipped whites).
	if str(look.get("tonemap", "agx")) == "aces":
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
	else:
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = float(look.exposure)
	env.tonemap_white = float(look.get("white", 4.5))
	# Neutral distance haze; the sky shader paints its own horizon haze, so the
	# fog does not tint the sky. Aerial perspective pulls far fog to sky colour.
	env.fog_enabled = true
	env.fog_light_color = look.fog_color
	env.fog_density = float(look.fog_density)
	env.fog_sun_scatter = float(look.get("fog_sun_scatter", 0.0))
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = float(look.get("fog_aerial", 0.5))
	# Weak bloom: only the sun disc and bright lamps should glow.
	env.glow_enabled = true
	env.glow_intensity = float(look.get("glow_intensity", 0.15))
	env.glow_strength = 1.0
	env.glow_bloom = float(look.get("glow_bloom", 0.0))
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = float(look.get("glow_threshold", 1.3))
	env.glow_hdr_scale = 2.0
	env.set_glow_level(1, 0.0)
	env.set_glow_level(2, 0.5)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.5)
	env.set_glow_level(5, 0.0)
	# Film grade per map: desaturated, contrasty, cool shadows, warm highlights.
	env.adjustment_enabled = true
	env.adjustment_brightness = float(look.get("brightness", 1.0))
	env.adjustment_contrast = float(look.get("contrast", 1.1))
	env.adjustment_saturation = float(look.get("saturation", 0.86))
	env.adjustment_color_correction = _make_grade_lut(look)
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = look.sun_rot
	sun.light_color = look.sun_color
	sun.light_energy = float(look.sun_energy)
	sun.light_specular = 0.55
	sun.light_angular_distance = float(look.get("sun_softness", 1.0))
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 110.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.4
	sun.shadow_blur = 1.2
	add_child(sun)
	# Shadowless bounce fill opposite the sun: lifts shaded faces with the
	# cool sky colour of the map instead of leaving them flat black.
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
