"""Cycles (CPU) preview renders of HOTZONE assets: weapon line-up, soldier,
each map overview, and the ground-level key art used on the main menu.
Run: tools/bin/blender -b --factory-startup --python tools/blender/render_previews.py -- <what>
what: weapons | soldier | outpost | depot | district | camp | keyart | all
Output: projects/hotzone/docs/previews/<name>.png
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector
import hz_common as C

OUT = os.path.join(C.ROOT, "docs", "previews")
WEAPONS = os.path.join(C.ROOT, "assets", "models", "weapons")
MAPS = os.path.join(C.ROOT, "assets", "maps")
LOOKS = {
    "outpost": ((1.0, 0.80, 0.58), 4.0, (-30.0, -55.0, 0.0), (0.82, 0.66, 0.48), 0.55),
    "depot": ((0.88, 0.92, 1.0), 3.0, (-54.0, 22.0, 0.0), (0.62, 0.66, 0.70), 0.85),
    "district": ((1.0, 0.97, 0.91), 4.5, (-58.0, 34.0, 0.0), (0.62, 0.74, 0.88), 0.7),
    "camp": ((1.0, 0.88, 0.78), 3.5, (-24.0, 42.0, 0.0), (0.60, 0.67, 0.78), 0.6),
}


def setup_render(w, h, samples=24):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 4
    sc.cycles.diffuse_bounces = 2
    sc.cycles.glossy_bounces = 2
    sc.cycles.transmission_bounces = 2
    sc.render.resolution_x = w
    sc.render.resolution_y = h
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'
    sc.view_settings.view_transform = 'Filmic'
    sc.view_settings.look = 'Medium High Contrast'
    sc.view_settings.exposure = 0.0
    os.makedirs(OUT, exist_ok=True)


def world(color, strength):
    w = bpy.data.worlds.new("W")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (color[0], color[1], color[2], 1.0)
    bg.inputs[1].default_value = strength


def sun(rot_deg, color, energy):
    d = bpy.data.lights.new("Sun", 'SUN')
    d.energy = energy
    d.color = color
    d.angle = math.radians(2.0)
    ob = bpy.data.objects.new("Sun", d)
    ob.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def area(loc, look_at, energy, size, color=(1, 1, 1)):
    d = bpy.data.lights.new("Area", 'AREA')
    d.energy = energy
    d.size = size
    d.color = color
    ob = bpy.data.objects.new("Area", d)
    ob.location = loc
    ob.rotation_euler = (Vector(look_at) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(ob)


def camera(loc, look_at, lens=35.0):
    cd = bpy.data.cameras.new("Cam")
    cd.lens = lens
    cd.clip_start = 0.05
    cd.clip_end = 500.0
    ob = bpy.data.objects.new("Cam", cd)
    ob.location = loc
    ob.rotation_euler = (Vector(look_at) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.scene.camera = ob
    return ob


def render(name):
    p = os.path.join(OUT, name + ".png")
    bpy.context.scene.render.filepath = p
    bpy.ops.render.render(write_still=True)
    print("RENDERED", p)


def studio_floor(z=-0.16, color=(0.16, 0.17, 0.18)):
    m = C.mat_flat("studio_floor", color, 0.0, 0.55)
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, z))
    ob = bpy.context.active_object
    ob.data.materials.append(m)


def do_weapons():
    C.reset()
    setup_render(1100, 560, 24)
    order = ["rifle", "smg", "shotgun", "marksman", "sniper", "lmg", "pistol", "launcher", "knife", "frag_grenade"]
    xs = [-1.95, -1.42, -0.9, -0.32, 0.36, 0.92, 1.42, 1.74, 2.08, 2.32]
    for i, w in enumerate(order):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(WEAPONS, w + ".glb"))
        for ob in set(bpy.data.objects) - before:
            if ob.parent is None and ob.type == 'EMPTY' and ob.name.startswith(w):
                pass
        new = [o for o in bpy.data.objects if o not in before and o.parent is None]
        for ob in new:
            sc = 1.0 if w not in ("knife", "frag_grenade", "pistol", "launcher") else 1.7
            ob.location = Vector((xs[i], 0.0, 0.0))
            ob.scale = (sc, sc, sc)
            ob.rotation_euler = (0, 0, math.radians(-35 if i % 2 == 0 else -145) if w in ("knife", "frag_grenade") else 0)
    studio_floor()
    world((0.16, 0.17, 0.19), 0.5)
    sun((50, 15, 25), (1.0, 0.96, 0.9), 2.2)
    area((-1.5, -2.8, 1.8), (0, 0, 0), 120, 2.5)
    area((2.2, -2.0, 1.2), (0.5, 0, 0), 60, 2.0, (0.75, 0.85, 1.0))
    camera((0.25, -4.4, 1.85), (0.25, 0.2, -0.05), 38)
    render("weapons")


def do_soldier():
    C.reset()
    setup_render(560, 760, 28)
    bpy.ops.import_scene.gltf(filepath=os.path.join(C.ROOT, "assets", "models", "soldier.glb"))
    bpy.context.scene.frame_set(1)
    studio_floor(0.0, (0.13, 0.14, 0.15))
    world((0.18, 0.19, 0.21), 0.5)
    sun((55, 160, 20), (1.0, 0.96, 0.9), 2.4)
    area((1.8, 2.6, 2.2), (0, 0, 1.1), 140, 2.0)
    area((-2.2, 1.4, 1.6), (0, 0, 1.2), 55, 1.6, (0.7, 0.82, 1.0))
    camera((1.25, 2.9, 1.35), (0.0, 0.0, 1.02), 50)
    render("soldier")


def do_map(mid, cam_loc, look_at, lens, name=None, samples=20, res=(960, 540), extra=None):
    C.reset()
    setup_render(res[0], res[1], samples)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MAPS, mid + ".glb"))
    col, en, rot, fog, wstr = LOOKS[mid]
    world(fog, wstr)
    sun(rot, col, en)
    camera(cam_loc, look_at, lens)
    if extra:
        extra()
    render(name or mid)


def do_maps():
    do_map("outpost", (-56, -50, 36), (0, 0, 1), 24)
    do_map("depot", (48, -46, 38), (0, 0, 2), 22)
    do_map("district", (-36, -32, 28), (2, 2, 2), 22)
    do_map("camp", (16, -25, 25), (0, 1, 1.5), 17)


def do_keyart():
    """Ground-level key art: soldier on the outpost road, golden hour."""
    def extra():
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(C.ROOT, "assets", "models", "soldier.glb"))
        new = [o for o in bpy.data.objects if o not in before and o.parent is None]
        for ob in new:
            ob.location = Vector((-27.0, -2.6, 0.0))
            ob.rotation_euler = (0, 0, math.radians(128))
        # team-colour the accents blue by recolouring the TeamColor material
        for m in bpy.data.materials:
            if m.name.startswith("TeamColor"):
                bsdf = m.node_tree.nodes.get("Principled BSDF")
                if bsdf:
                    bsdf.inputs["Base Color"].default_value = (0.06, 0.16, 0.55, 1.0)
    do_map("outpost", (-30.5, -3.2, 1.55), (-6.0, 3.0, 2.3), 30, name="keyart_outpost", samples=32, res=(1280, 720), extra=extra)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]
    what = args[0]
    if what in ("weapons", "all"):
        do_weapons()
    if what in ("soldier", "all"):
        do_soldier()
    if what in ("outpost", "depot", "district", "camp", "maps", "all"):
        if what == "maps" or what == "all":
            do_maps()
        else:
            cams = {"outpost": ((-56, -50, 36), (0, 0, 1), 24), "depot": ((48, -46, 38), (0, 0, 2), 22),
                    "district": ((-36, -32, 28), (2, 2, 2), 22), "camp": ((16, -25, 25), (0, 1, 1.5), 17)}
            c = cams[what]
            do_map(what, c[0], c[1], c[2])
    if what in ("keyart", "all"):
        do_keyart()
