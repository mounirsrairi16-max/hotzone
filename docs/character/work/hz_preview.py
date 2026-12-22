"""Studio preview helper for the HOTZONE character work (Cycles CPU, headless)."""
import bpy, os, math
from mathutils import Vector

VIEWS = {
    # name: (cam loc, look at, lens, (w, h))
    "front": ((0.0, -4.6, 1.00), (0.0, 0.0, 0.93), 62.0, (620, 1000)),
    "three_quarter": ((-2.5, -3.7, 1.10), (0.0, 0.0, 0.93), 62.0, (620, 1000)),
    "back": ((0.0, 4.6, 1.00), (0.0, 0.0, 0.93), 62.0, (620, 1000)),
    "side": ((-4.6, 0.0, 1.00), (0.0, 0.0, 0.93), 62.0, (620, 1000)),
    "upper": ((-0.80, -1.95, 1.52), (0.0, 0.0, 1.44), 66.0, (820, 900)),
    "face": ((0.0, -1.15, 1.76), (0.0, 0.0, 1.74), 85.0, (760, 760)),
    "face_34": ((-0.60, -1.00, 1.76), (0.0, 0.0, 1.73), 85.0, (760, 760)),
    "legs": ((-0.9, -2.2, 0.55), (0.0, 0.0, 0.45), 70.0, (820, 760)),
    "boots": ((-0.62, -1.25, 0.30), (0.0, -0.06, 0.16), 70.0, (840, 660)),
    "boots_side": ((1.10, -0.10, 0.18), (0.0, -0.075, 0.13), 80.0, (840, 660)),
    "boots_top": ((0.25, -0.32, 0.85), (0.0, -0.075, 0.08), 70.0, (840, 660)),
    "boots_back": ((-0.45, 0.85, 0.28), (0.0, -0.02, 0.12), 75.0, (840, 660)),
    "toe_close": ((0.46, -0.82, 0.13), (0.19, -0.21, 0.045), 110.0, (760, 560)),
    "heel_close": ((-0.34, 0.62, 0.16), (0.0, 0.06, 0.05), 100.0, (760, 560)),
    "hand": ((0.98, -0.95, 1.24), (0.55, -0.31, 1.10), 90.0, (760, 620)),
    "vest": ((-0.50, -1.55, 1.46), (0.0, 0.0, 1.33), 70.0, (820, 860)),
    "shoulder": ((-0.85, -0.75, 1.72), (0.08, -0.02, 1.55), 80.0, (820, 760)),
    "back_upper": ((0.6, 1.8, 1.45), (0.0, 0.0, 1.35), 70.0, (820, 900)),
}


def _mat(name, color, rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    b.inputs["Roughness"].default_value = rough
    return m


def _area(name, loc, look_at, energy, size, color=(1, 1, 1)):
    d = bpy.data.lights.new(name, 'AREA')
    d.energy = energy
    d.size = size
    d.color = color
    ob = bpy.data.objects.new(name, d)
    ob.location = loc
    ob.rotation_euler = (Vector(look_at) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(ob)
    return ob


def setup_scene(backdrop=True, floor_z=0.0):
    """Adds a gray studio backdrop, 3 area lights and a neutral world. Idempotent."""
    sc = bpy.context.scene
    if sc.get("hz_studio"):
        return
    sc["hz_studio"] = True
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 4
    sc.cycles.diffuse_bounces = 2
    sc.cycles.glossy_bounces = 2
    sc.cycles.transmission_bounces = 2
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGB'
    sc.view_settings.view_transform = 'Filmic'
    sc.view_settings.look = 'Medium High Contrast'
    sc.view_settings.exposure = -0.35

    w = bpy.data.worlds.new("HZ_StudioWorld")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.32, 0.34, 0.37, 1.0)
    bg.inputs[1].default_value = 0.30

    if backdrop:
        # curved-look backdrop: floor + back wall
        bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, floor_z))
        fl = bpy.context.active_object
        fl.name = "HZ_StudioFloor"
        fl.data.materials.append(_mat("HZ_StudioFloorMat", (0.20, 0.21, 0.23), 0.85))
        bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 3.2, 6.0), rotation=(math.radians(90), 0, 0))
        wl = bpy.context.active_object
        wl.name = "HZ_StudioWall"
        wl.data.materials.append(_mat("HZ_StudioWallMat", (0.24, 0.25, 0.27), 0.9))

    _area("HZ_Key", (-2.6, -3.2, 2.9), (0, 0, 1.15), 330.0, 2.4, (1.0, 0.96, 0.90))
    _area("HZ_Fill", (3.0, -2.4, 2.0), (0, 0, 1.1), 95.0, 3.0, (0.86, 0.92, 1.0))
    _area("HZ_Rim", (1.6, 3.0, 2.8), (0, 0, 1.3), 300.0, 1.6, (1.0, 0.97, 0.92))
    _area("HZ_Top", (0.0, -0.4, 3.6), (0, 0, 1.2), 60.0, 2.0, (1.0, 1.0, 1.0))


def render_views(prefix, views, samples=48, res=None, lens_scale=1.0):
    """Renders the given view names to <prefix>_<view>.png (or <prefix>.png when one view)."""
    sc = bpy.context.scene
    sc.cycles.samples = samples
    cam_data = bpy.data.cameras.new("HZ_Cam")
    cam_data.clip_start = 0.03
    cam_data.clip_end = 200.0
    cam = bpy.data.objects.new("HZ_Cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    out = []
    wall = bpy.data.objects.get("HZ_StudioWall")
    for v in views:
        if wall is not None:
            wall.hide_render = v.startswith("back")
        loc, look, lens, (w, h) = VIEWS[v]
        cam.location = loc
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        cam_data.lens = lens * lens_scale
        if res is not None:
            w, h = res
        sc.render.resolution_x = w
        sc.render.resolution_y = h
        path = prefix if len(views) == 1 and prefix.endswith(".png") else "%s_%s.png" % (prefix, v)
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        print("RENDERED", path)
        out.append(path)
    return out
