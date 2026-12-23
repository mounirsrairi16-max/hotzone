"""HOTZONE - render preview contact sheets of the built animation clips.

Run from the workspace root (after build_anims.py wrote anims_work.blend):
  tools/bin/blender -b --python friend_hotzone/docs/character/work/preview_anims.py -- <L|U|R|F|all> [frames_per_clip] [CLIP,CLIP]

Opens anims_work.blend, adds a grey rifle box rigidly bound to the right hand
(weapon frame reconstructed from the hand_r pose), a floor and lights, renders
each chosen frame with Cycles (CPU) and writes contact sheets to
docs/character/work/previews/<GROUP>_sheet.jpg (one row per clip, 79 clips):
  L  27 lower-body clips (paired with U_RIFLE_IDLE so the arms hold the weapon)
  U  30 upper-body clips (5 classes x IDLE/MOVE/SPRINT/AIM/AIR/RAISE)
  R  13 reloads (8), shotgun reload parts and bolt / lever / pump cycles
  F   9 full-body one-shots (melee, grenade, death, spawn)
"""
import bpy, os, sys, math, time
import numpy as np
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hz_anim_core as core

argv = sys.argv[sys.argv.index("--") + 1:]
GROUP = argv[0] if argv else "all"
NFR = int(argv[1]) if len(argv) > 1 else 6
OUT_DIR = os.path.join(HERE, "previews")
TMP = "/tmp/hz_prev"
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(TMP, exist_ok=True)

import json
ONLY = set(argv[2].split(",")) if len(argv) > 2 and argv[2] else None
REPORT_PATH = os.path.join(HERE, "anims_report.json")
REPORT = json.load(open(REPORT_PATH)) if os.path.exists(REPORT_PATH) else {}

CLS = ["RIFLE", "SHOTGUN", "BOLT", "LEVER", "PISTOL"]
L_CLIPS = ["L_IDLE", "L_WALK_F", "L_SPRINT_F", "L_CROUCH_IDLE", "L_CROUCH_F", "L_FALL", "L_JUMP", "L_LAND",
           "L_LAND_HARD", "L_TO_CROUCH", "L_TO_STAND",
           "L_WALK_FL", "L_WALK_FR", "L_WALK_L", "L_WALK_R", "L_WALK_B", "L_WALK_BL", "L_WALK_BR",
           "L_SPRINT_FL", "L_SPRINT_FR",
           "L_CROUCH_FL", "L_CROUCH_FR", "L_CROUCH_L", "L_CROUCH_R", "L_CROUCH_B", "L_CROUCH_BL", "L_CROUCH_BR"]
U_CLIPS = ["U_%s_%s" % (c, st) for c in CLS for st in ["IDLE", "MOVE", "SPRINT", "AIM", "AIR", "RAISE"]]
R_CLIPS = ["U_ak47_RELOAD", "U_mp5_RELOAD", "U_m14_RELOAD", "U_suomi_RELOAD", "U_m700_RELOAD", "U_lever_RELOAD",
           "U_m1911_RELOAD", "U_SHOTGUN_RELOAD_START", "U_SHOTGUN_RELOAD_SHELL", "U_SHOTGUN_RELOAD_END",
           "U_BOLT_RACK", "U_LEVER_RACK", "U_SHOTGUN_PUMP"]
F_CLIPS = ["F_MELEE_SLASH_R", "F_MELEE_SLASH_L", "F_MELEE_STAB", "F_GRENADE_OVER", "F_GRENADE_UNDER",
           "F_DEATH_FRONT", "F_DEATH_BACK", "F_DEATH_HEAD", "F_SPAWN"]

def reset_pose(arm):
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, "anims_work.blend"))
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
sc = bpy.context.scene
reset_pose(arm)
rig = core.Rig(arm)

REST_ROT_HR = rig.rest_rot["hand_r"]
G_REST_TO_W = rig.hand_frame["r"] @ core.GRIP_R.transposed()

# ------------------------------------------------------------------ preview weapon (boxes in the weapon frame)
def box(bm, center, size):
    import bmesh
    m = Matrix.Translation(center) @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)


import bmesh
bm = bmesh.new()
box(bm, (0.0, 0.13, 0.055), (0.045, 0.50, 0.085))      # receiver
box(bm, (0.0, -0.20, 0.045), (0.040, 0.26, 0.100))     # stock
box(bm, (0.0, 0.50, 0.075), (0.024, 0.30, 0.024))      # barrel
box(bm, (0.0, 0.30, 0.010), (0.030, 0.22, 0.045))      # handguard
box(bm, (0.0, 0.165, -0.050), (0.028, 0.075, 0.150))   # magazine
box(bm, (0.0, -0.005, -0.045), (0.036, 0.050, 0.110))  # grip
pv_mesh = bpy.data.meshes.new("PVWeaponMesh")
bm.to_mesh(pv_mesh)
bm.free()
pv = bpy.data.objects.new("PVWeapon", pv_mesh)
sc.collection.objects.link(pv)
pmat = bpy.data.materials.new("PVGunMat")
pmat.use_nodes = True
bsdf = pmat.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Base Color"].default_value = (0.035, 0.035, 0.038, 1.0)
bsdf.inputs["Roughness"].default_value = 0.45
bsdf.inputs["Metallic"].default_value = 0.6
pv_mesh.materials.append(pmat)

# ------------------------------------------------------------------ floor, lights, world
fm = bpy.data.meshes.new("PVFloorMesh")
bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=3.0)
bm.to_mesh(fm)
bm.free()
floor = bpy.data.objects.new("PVFloor", fm)
sc.collection.objects.link(floor)
fmat = bpy.data.materials.new("PVFloorMat")
fmat.use_nodes = True
fb = fmat.node_tree.nodes["Principled BSDF"]
fb.inputs["Base Color"].default_value = (0.42, 0.44, 0.46, 1.0)
fb.inputs["Roughness"].default_value = 0.9
fm.materials.append(fmat)

world = bpy.data.worlds.new("PVWorld")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.60, 0.68, 1.0)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.55
sc.world = world
sun = bpy.data.lights.new("PVSun", 'SUN')
sun.energy = 3.2
sun.angle = math.radians(8.0)
sun_o = bpy.data.objects.new("PVSun", sun)
sun_o.rotation_euler = (math.radians(52.0), 0.0, math.radians(-35.0))
sc.collection.objects.link(sun_o)
fill = bpy.data.lights.new("PVFill", 'SUN')
fill.energy = 1.0
fill.angle = math.radians(30.0)
fill_o = bpy.data.objects.new("PVFill", fill)
fill_o.rotation_euler = (math.radians(65.0), 0.0, math.radians(140.0))
sc.collection.objects.link(fill_o)

cam_d = bpy.data.cameras.new("PVCam")
cam_d.type = 'ORTHO'
cam = bpy.data.objects.new("PVCam", cam_d)
sc.collection.objects.link(cam)
sc.camera = cam

sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = 10
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 3
sc.cycles.diffuse_bounces = 2
sc.cycles.glossy_bounces = 2
sc.cycles.transmission_bounces = 2
sc.cycles.use_adaptive_sampling = False
sc.render.film_transparent = False
sc.view_settings.view_transform = 'Standard'
sc.render.image_settings.file_format = 'PNG'
sc.render.image_settings.color_mode = 'RGB'
sc.render.image_settings.compression = 40
sc.render.fps = 30


def set_side_camera():
    cam_d.ortho_scale = 2.30
    cam.location = (3.2, -0.16, 0.94)
    cam.rotation_euler = (math.pi / 2.0, 0.0, math.pi / 2.0)
    sc.render.resolution_x = 270
    sc.render.resolution_y = 340


def set_upper_camera():
    cam_d.ortho_scale = 1.55
    cam.location = (2.70, -1.90, 1.25)
    target = Vector((-0.04, -0.24, 1.06))
    d = target - Vector(cam.location)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    sc.render.resolution_x = 300
    sc.render.resolution_y = 320


def pair_for(name):
    """The clip of the other layer to play with `name` (None: play it alone)."""
    if name.startswith("U_"):
        if name.endswith("_MOVE"):
            return "L_WALK_F"
        if name.endswith("_SPRINT"):
            return "L_SPRINT_F"
        if name.endswith("_AIR"):
            return "L_FALL"
        return "L_IDLE"
    if name.startswith("L_"):
        return "U_RIFLE_IDLE"
    return None


def place_weapon():
    pb = arm.pose.bones["hand_r"]
    P = pb.matrix.copy()
    G_hand = P.to_3x3() @ REST_ROT_HR.inverted()
    wrist = P.translation
    palm = wrist + G_hand @ rig.palm_dir["r"]
    W_rot = G_hand @ G_REST_TO_W
    M = W_rot.to_4x4()
    M.translation = palm
    pv.matrix_world = M


def render_clip(track, frames, tag):
    files = []
    # Full-body clips (knife, grenade, death, spawn) carry their own hand action:
    # the placeholder rifle is hidden there (the in-engine sheet shows the knife
    # and grenade models instead).
    pv.hide_render = track.name.startswith("F_")
    for f in frames:
        sc.frame_set(f)
        bpy.context.view_layer.update()
        place_weapon()
        path = os.path.join(TMP, "%s_%s_%03d.png" % (tag, track.name, f))
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        files.append(path)
    return files


def load_png(path):
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(h, w, 4)


def save_sheet(rows, out_path):
    imgs = [[load_png(p) for p in row] for row in rows]
    h, w = imgs[0][0].shape[:2]
    ncol = max(len(r) for r in rows)
    sheet = np.ones((h * len(rows), w * ncol, 4), dtype=np.float32)
    for ri, row in enumerate(rows):
        for ci, p in enumerate(row):
            a = load_png(p)
            sheet[(len(rows) - 1 - ri) * h:(len(rows) - ri) * h, ci * w:(ci + 1) * w] = a
    img = bpy.data.images.new("sheet", w * ncol, h * len(rows), alpha=False)
    img.pixels.foreach_set(sheet.ravel())
    sc.render.image_settings.file_format = 'JPEG'
    sc.render.image_settings.quality = 86
    img.file_format = 'JPEG'
    img.filepath_raw = out_path.replace(".png", ".jpg")
    img.save()
    out_path = out_path.replace(".png", ".jpg")
    bpy.data.images.remove(img)
    print("SHEET %s %dx%d" % (out_path, w * ncol, h * len(rows)))


t0 = time.time()
for group, names, cam_fn in (("L", L_CLIPS, set_side_camera), ("U", U_CLIPS, set_upper_camera),
                             ("R", R_CLIPS, set_upper_camera), ("F", F_CLIPS, set_side_camera)):
    if GROUP not in ("all", group):
        continue
    if ONLY:
        names = [n for n in names if n in ONLY]
        if not names:
            continue
    cam_fn()
    rows = []
    for name in names:
        tr = [t for t in arm.animation_data.nla_tracks if t.name == name]
        if not tr:
            print("PREVIEW MISSING %s" % name)
            continue
        tr = tr[0]
        pair = pair_for(name)
        for t2 in arm.animation_data.nla_tracks:
            t2.mute = (t2 != tr and t2.name != pair)
        n = int(round(tr.strips[0].frame_end - tr.strips[0].frame_start))
        loop = REPORT.get(name, {}).get("loop", name.startswith("L_"))
        if loop:
            frames = [int(round(n * k / float(NFR))) for k in range(NFR)]
        else:
            frames = [int(round(n * k / float(NFR - 1))) for k in range(NFR)]
        files = render_clip(tr, frames, group)
        rows.append(files)
        print("PREVIEW %-24s frames=%s t=%.0fs" % (name, frames, time.time() - t0))
    if rows:
        save_sheet(rows, os.path.join(OUT_DIR, "%s_sheet.png" % group))
print("PREVIEW_DONE t=%.0fs" % (time.time() - t0))