"""Builds HOTZONE's modern soldier in Blender: a detailed rigid-part character
(helmet, goggles, plate carrier with mag pouches, radio, backpack, knee pads,
boots, gloves, drop-leg holster) in a ready-to-fire rifle pose, attached to a
16-bone armature with two looping actions (Idle, Run). Exports
assets/models/soldier.glb. The "TeamColor" material (helmet band, shoulder
patches, armband) is re-coloured per team by Godot.
Run: tools/bin/blender -b --factory-startup --python tools/blender/build_soldier.py
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix, Euler, Quaternion
import hz_common as C
from hz_common import box, cyl, sphere, export_glb

OUT = os.path.join(C.ROOT, "assets", "models", "soldier.glb")


def mats():
    return {
        "uniform": C.mat_flat("uniform", (0.070, 0.085, 0.055), 0.0, 0.88),
        "gear": C.mat_flat("gear", (0.020, 0.021, 0.019), 0.0, 0.82),
        "vest": C.mat_flat("vest", (0.100, 0.085, 0.058), 0.0, 0.86),
        "helmet": C.mat_flat("helmet", (0.052, 0.062, 0.040), 0.05, 0.70),
        "skin": C.mat_flat("skin", (0.33, 0.22, 0.15), 0.0, 0.62),
        "gloves": C.mat_flat("gloves", (0.013, 0.013, 0.012), 0.0, 0.85),
        "boots": C.mat_flat("boots", (0.032, 0.025, 0.017), 0.0, 0.72),
        "goggles": C.mat_flat("goggles", (0.018, 0.026, 0.032), 0.85, 0.08),
        "gun": C.mat_flat("soldier_gun", (0.020, 0.022, 0.026), 0.8, 0.38),
        "gun_tan": C.mat_flat("soldier_gun_tan", (0.23, 0.18, 0.12), 0.05, 0.68),
        "team": C.mat_flat("TeamColor", (0.08, 0.20, 0.55), 0.0, 0.75),
        "lens": C.mat_flat("soldier_lens", (0.03, 0.08, 0.12), 0.9, 0.05),
    }


def limb(name, p0, p1, r, mat, r2=None, verts=14):
    """Cylinder between two 3D points (capsule-like limb segment)."""
    p0 = Vector(p0); p1 = Vector(p1)
    d = p1 - p0
    L = d.length
    ob = cyl(name, (0, 0, 0), r, L, M[mat], axis='Z', verts=verts, radius2=r2, smooth=True)
    me = ob.data
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    MT = Matrix.Translation((p0 + p1) * 0.5) @ q.to_matrix().to_4x4()
    me.transform(MT)
    return ob


def build():
    global M
    C.reset()
    M = mats()
    parts = {}  # bone -> [objects]

    def add(bone, ob):
        parts.setdefault(bone, []).append(ob)

    S = lambda name, c, r, mat, scale=(1, 1, 1), rot=None, sub=2: sphere(name, c, r, M[mat], sub, scale, True, False, rot)
    B = lambda name, c, s, mat, bevel=0.006, rot=None, seg=2: box(name, c, s, M[mat], bevel, seg, rot)
    Cy = lambda name, c, r, d, mat, axis='Z', r2=None, bevel=0.0, verts=16: cyl(name, c, r, d, M[mat], axis=axis, verts=verts, radius2=r2, bevel=bevel, smooth=True)

    # ---------------- hips
    add("hips", B("pelvis", (0, 0, 1.00), (0.34, 0.22, 0.19), "uniform", 0.03))
    add("hips", B("belt", (0, 0, 1.085), (0.36, 0.245, 0.055), "gear", 0.012))
    add("hips", B("buckle", (0, 0.125, 1.085), (0.06, 0.02, 0.05), "gun", 0.004))
    add("hips", B("holster", (0.195, 0.02, 0.86), (0.05, 0.10, 0.20), "gear", 0.012, rot=(0.0, 0.12, 0)))
    add("hips", B("holster_pistol", (0.205, 0.03, 0.97), (0.035, 0.055, 0.09), "gun", 0.006, rot=(0.0, 0.12, 0)))
    add("hips", B("pouch_r", (-0.13, -0.125, 1.05), (0.09, 0.055, 0.11), "vest", 0.014))
    add("hips", B("pouch_l", (0.13, -0.125, 1.05), (0.09, 0.055, 0.11), "vest", 0.014))
    add("hips", B("dump_pouch", (0.0, -0.14, 0.98), (0.16, 0.06, 0.14), "uniform", 0.014))

    # ---------------- spine
    add("spine", B("abdomen", (0, 0, 1.20), (0.33, 0.205, 0.17), "uniform", 0.03))
    add("spine", B("cummerbund", (0, 0.005, 1.25), (0.375, 0.25, 0.15), "vest", 0.02))
    for i, x in enumerate((-0.11, 0.0, 0.11)):
        add("spine", B("mag_pouch_%d" % i, (x, 0.14, 1.235), (0.085, 0.05, 0.135), "vest", 0.012))
        add("spine", B("mag_top_%d" % i, (x, 0.145, 1.30), (0.06, 0.035, 0.03), "gun", 0.004))
    add("spine", B("radio", (-0.15, 0.14, 1.36), (0.065, 0.045, 0.12), "gear", 0.01))
    add("spine", Cy("antenna", (-0.175, 0.14, 1.50), 0.006, 0.22, "gear", 'Z', 0.003, verts=8))

    # ---------------- chest
    add("chest", B("torso", (0, 0, 1.40), (0.40, 0.235, 0.28), "uniform", 0.035))
    add("chest", B("plate_carrier", (0, 0.005, 1.40), (0.415, 0.30, 0.34), "vest", 0.03))
    add("chest", B("front_plate", (0, 0.155, 1.40), (0.30, 0.035, 0.27), "vest", 0.02))
    add("chest", B("admin_pouch", (0, 0.175, 1.47), (0.17, 0.03, 0.09), "uniform", 0.012))
    add("chest", B("back_plate", (0, -0.155, 1.40), (0.30, 0.04, 0.29), "vest", 0.02))
    add("chest", B("backpack", (0, -0.235, 1.36), (0.28, 0.13, 0.33), "uniform", 0.03))
    add("chest", B("backpack_pocket", (0, -0.30, 1.33), (0.21, 0.045, 0.18), "vest", 0.014))
    add("chest", Cy("hydration_tube", (0.13, -0.19, 1.56), 0.008, 0.28, "gear", 'X', verts=8))
    add("chest", B("shoulder_strap_l", (-0.13, 0.02, 1.565), (0.075, 0.30, 0.035), "vest", 0.012))
    add("chest", B("shoulder_strap_r", (0.13, 0.02, 1.565), (0.075, 0.30, 0.035), "vest", 0.012))
    add("chest", S("shoulder_pad_l", (-0.245, 0.0, 1.49), 0.085, "uniform", (1.0, 1.1, 0.9)))
    add("chest", S("shoulder_pad_r", (0.245, 0.0, 1.49), 0.085, "uniform", (1.0, 1.1, 0.9)))
    add("chest", B("team_patch_l", (-0.215, 0.0, 1.49), (0.022, 0.10, 0.07), "team", 0.006))
    add("chest", B("team_patch_r", (0.215, 0.0, 1.49), (0.022, 0.10, 0.07), "team", 0.006))
    add("chest", B("radio_pouch", (-0.25, -0.10, 1.36), (0.07, 0.10, 0.14), "vest", 0.014))
    # grenade on vest
    add("chest", S("grenade_1", (0.10, 0.155, 1.33), 0.032, "gear", (1, 1, 1.3)))
    add("chest", S("grenade_2", (0.17, 0.145, 1.33), 0.030, "gear", (1, 1, 1.3)))

    # ---------------- head
    add("head", Cy("neck", (0, 0.01, 1.535), 0.058, 0.10, "skin", 'Z', verts=14))
    add("head", B("balaclava", (0, 0.0, 1.62), (0.175, 0.19, 0.13), "gear", 0.045))
    add("head", S("head", (0, 0.005, 1.70), 0.105, "skin", (0.86, 0.95, 1.05)))
    add("head", S("helmet", (0, -0.005, 1.745), 0.128, "helmet", (1.0, 1.12, 0.84), sub=3))
    add("head", B("helmet_brim", (0, 0.095, 1.715), (0.21, 0.09, 0.022), "helmet", 0.01, rot=(0.22, 0, 0)))
    add("head", B("helmet_band", (0, -0.005, 1.742), (0.262, 0.292, 0.032), "team", 0.016))
    add("head", B("nvg_mount", (0, 0.128, 1.765), (0.05, 0.03, 0.045), "gear", 0.008))
    add("head", Cy("nvg_tube", (0.03, 0.16, 1.79), 0.017, 0.07, "gear", 'Y', verts=12))
    add("head", Cy("nvg_lens", (0.03, 0.197, 1.79), 0.014, 0.006, "lens", 'Y', verts=12))
    add("head", B("goggles_frame", (0, 0.092, 1.705), (0.175, 0.045, 0.055), "gear", 0.014))
    add("head", B("goggles_glass", (0, 0.118, 1.705), (0.145, 0.014, 0.036), "goggles", 0.008, rot=(0.1, 0, 0)))
    add("head", B("goggle_strap", (0, -0.01, 1.705), (0.215, 0.225, 0.028), "gear", 0.008))
    add("head", B("ear_pro", (0.112, 0.0, 1.70), (0.035, 0.075, 0.085), "gear", 0.014))
    add("head", B("ear_pro_l", (-0.112, 0.0, 1.70), (0.035, 0.075, 0.085), "gear", 0.014))
    add("head", Cy("mic_boom", (-0.09, 0.07, 1.66), 0.005, 0.13, "gear", 'X', verts=8, bevel=0.0))
    add("head", B("team_helmet_side", (0.132, -0.02, 1.745), (0.012, 0.07, 0.05), "team", 0.004))

    # ---------------- arms (rigid with chest, holding the rifle)
    def arm(side, sh, el, hand):
        sx = 1.0 if side == "R" else -1.0
        add("chest", S("shoulder_" + side, sh, 0.075, "uniform"))
        add("chest", limb("upper_arm_" + side, sh, el, 0.058, "uniform", r2=0.050))
        add("chest", S("elbow_" + side, el, 0.052, "uniform"))
        add("chest", limb("forearm_" + side, el, hand, 0.046, "uniform", r2=0.038))
        # forearm pocket + team armband
        mid = Vector(el).lerp(Vector(hand), 0.35)
        add("chest", limb("armband_" + side, Vector(el).lerp(Vector(hand), 0.12), Vector(el).lerp(Vector(hand), 0.26), 0.050, "team"))
        add("chest", S("glove_" + side, hand, 0.048, "gloves", (1.0, 1.15, 0.95)))
        add("chest", B("glove_knuckle_" + side, (hand[0], hand[1] + 0.025, hand[2] + 0.03), (0.06, 0.06, 0.03), "gloves", 0.012))
        return sx

    G = Vector((0.085, 0.20, 1.315))  # rifle grip origin
    hand_r = G + Vector((0.01, 0.0, 0.02))
    hand_l = G + Vector((0.0, 0.34, 0.035))
    sh_r = Vector((0.245, 0.0, 1.475)); el_r = Vector((0.255, 0.075, 1.22))
    sh_l = Vector((-0.245, 0.0, 1.475)); el_l = Vector((-0.175, 0.225, 1.225))
    arm("R", sh_r, el_r, hand_r)
    arm("L", sh_l, el_l, hand_l)

    # ---------------- rifle in the hands (simplified, detailed)
    def gb(n, c, s, mat, bevel=0.004, rot=None):
        add("chest", B(n, tuple(G + Vector(c)), s, mat, bevel, rot))
    def gc(n, c, r, d, mat, axis='Y', r2=None):
        add("chest", Cy(n, tuple(G + Vector(c)), r, d, mat, axis, r2, 0.0, 16))
    gb("g_receiver", (0, 0.07, 0.050), (0.046, 0.30, 0.058), "gun", 0.006)
    gb("g_lower", (0, 0.02, 0.008), (0.042, 0.24, 0.046), "gun", 0.005)
    gb("g_handguard", (0, 0.35, 0.050), (0.052, 0.28, 0.056), "gun_tan", 0.010)
    gb("g_rail", (0, 0.21, 0.082), (0.024, 0.50, 0.007), "gun", 0.002)
    gc("g_barrel", (0, 0.58, 0.050), 0.0095, 0.24, "gun")
    gc("g_muzzle", (0, 0.72, 0.050), 0.015, 0.06, "gun")
    gb("g_grip", (0, -0.06, -0.065), (0.034, 0.05, 0.11), "gun", 0.008, rot=(0.35, 0, 0))
    gb("g_mag1", (0, 0.095, -0.10), (0.026, 0.060, 0.11), "gun", 0.005, rot=(-0.18, 0, 0))
    gb("g_mag2", (0, 0.078, -0.18), (0.026, 0.058, 0.095), "gun", 0.005, rot=(-0.38, 0, 0))
    gc("g_stock_tube", (0, -0.16, 0.052), 0.014, 0.22, "gun")
    gb("g_stock", (0, -0.27, 0.030), (0.040, 0.17, 0.10), "gun_tan", 0.012)
    gb("g_stock_pad", (0, -0.36, 0.018), (0.044, 0.022, 0.132), "gun", 0.006)
    gb("g_sight_base", (0, 0.050, 0.092), (0.032, 0.075, 0.016), "gun", 0.003)
    gb("g_sight_l", (0.019, 0.050, 0.120), (0.005, 0.058, 0.042), "gun", 0.002)
    gb("g_sight_r", (-0.019, 0.050, 0.120), (0.005, 0.058, 0.042), "gun", 0.002)
    gb("g_sight_top", (0, 0.050, 0.143), (0.042, 0.058, 0.006), "gun", 0.002)
    gb("g_sight_glass", (0, 0.024, 0.120), (0.030, 0.003, 0.036), "lens", 0.0)
    gb("g_foregrip", (0, 0.33, 0.005), (0.028, 0.05, 0.075), "gun", 0.01, rot=(0.0, 0, 0))

    # ---------------- legs
    def leg(side, hip, knee, ankle, toe_off):
        sx = 1.0 if side == "R" else -1.0
        add("thigh." + side, S("hip_ball_" + side, hip, 0.095, "uniform"))
        add("thigh." + side, limb("thigh_mesh_" + side, hip, knee, 0.092, "uniform", r2=0.072))
        add("thigh." + side, B("thigh_pocket_" + side, (hip[0] + sx * 0.085, hip[1], (hip[2] + knee[2]) * 0.5 + 0.05), (0.045, 0.15, 0.17), "vest", 0.014))
        add("shin." + side, S("knee_" + side, knee, 0.074, "uniform"))
        add("shin." + side, B("knee_pad_" + side, (knee[0], knee[1] + 0.065, knee[2]), (0.115, 0.06, 0.135), "gear", 0.022))
        add("shin." + side, limb("shin_mesh_" + side, knee, (ankle[0], ankle[1] - 0.02, ankle[2] + 0.04), 0.068, "uniform", r2=0.055))
        add("foot." + side, B("boot_" + side, (ankle[0], ankle[1] + 0.045, 0.075), (0.115, 0.29, 0.13), "boots", 0.035))
        add("foot." + side, B("boot_toe_" + side, (ankle[0], ankle[1] + 0.16, 0.05), (0.11, 0.10, 0.075), "boots", 0.025))
        add("foot." + side, B("boot_sole_" + side, (ankle[0], ankle[1] + 0.06, 0.018), (0.12, 0.31, 0.036), "gear", 0.012))
        add("foot." + side, Cy("boot_cuff_" + side, (ankle[0], ankle[1], ankle[2] + 0.04), 0.070, 0.12, "boots", 'Z', verts=14))

    leg("L", Vector((-0.115, 0.0, 0.96)), Vector((-0.125, 0.02, 0.53)), Vector((-0.125, 0.0, 0.09)), 0)
    leg("R", Vector((0.115, 0.0, 0.96)), Vector((0.135, 0.06, 0.53)), Vector((0.135, 0.02, 0.09)), 0)

    # ---------------- armature
    arm_data = bpy.data.armatures.new("SoldierRig")
    rig = bpy.data.objects.new("Soldier", arm_data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm_data.edit_bones

    def bone(name, head, tail, parent=None):
        b = eb.new(name)
        b.head = Vector(head); b.tail = Vector(tail)
        if parent:
            b.parent = eb[parent]
        return b

    bone("root", (0, 0, 0), (0, 0, 0.2))
    bone("hips", (0, 0, 0.98), (0, 0, 1.10), "root")
    bone("spine", (0, 0, 1.10), (0, 0, 1.30), "hips")
    bone("chest", (0, 0, 1.30), (0, 0, 1.52), "spine")
    bone("head", (0, 0, 1.52), (0, 0, 1.86), "chest")
    bone("thigh.L", (-0.115, 0, 0.96), (-0.125, 0.02, 0.53), "hips")
    bone("shin.L", (-0.125, 0.02, 0.53), (-0.125, 0.0, 0.09), "thigh.L")
    bone("foot.L", (-0.125, 0.0, 0.09), (-0.125, 0.18, 0.04), "shin.L")
    bone("thigh.R", (0.115, 0, 0.96), (0.135, 0.06, 0.53), "hips")
    bone("shin.R", (0.135, 0.06, 0.53), (0.135, 0.02, 0.09), "thigh.R")
    bone("foot.R", (0.135, 0.02, 0.09), (0.135, 0.20, 0.04), "shin.R")
    bpy.ops.object.mode_set(mode='OBJECT')

    # ---------------- join parts per bone → bone-parent
    for bname, objs in parts.items():
        world = [o.matrix_world.copy() for o in objs]
        # keep material variety: join all parts of a bone into one mesh object
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = "Mesh_" + bname
        ob.data.name = "Mesh_" + bname
        for m in list(ob.modifiers):
            ob.modifiers.remove(m)
        ob.parent = rig
        ob.parent_type = 'BONE'
        ob.parent_bone = bname
        bpy.context.view_layer.update()
        ob.matrix_world = world[0]

    # ---------------- animations
    def set_rot(pb, axis_world, angle):
        """Rotate pose bone about a world/armature axis by angle (radians)."""
        B = pb.bone.matrix_local.to_3x3()
        R = Matrix.Rotation(angle, 3, axis_world)
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = (B.inverted() @ R @ B).to_quaternion()

    def make_action(name, length, frames, loop=True):
        rig.animation_data_create()
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        rig.animation_data.action = act
        for pb in rig.pose.bones:
            pb.rotation_mode = 'QUATERNION'
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)
        for fr in range(1, length + 1):
            pose = frames(fr)
            for bname, vals in pose.items():
                pb = rig.pose.bones[bname]
                if isinstance(vals, dict):
                    if "rot" in vals:
                        a = vals["rot"]
                        q = Quaternion((1, 0, 0, 0))
                        for axis, ang in zip(("X", "Y", "Z"), a):
                            if abs(ang) > 1e-6:
                                B = pb.bone.matrix_local.to_3x3()
                                R = Matrix.Rotation(ang, 3, axis)
                                q = (B.inverted() @ R @ B).to_quaternion() @ q
                        pb.rotation_quaternion = q
                    if "loc" in vals:
                        pb.location = vals["loc"]
                pb.keyframe_insert("rotation_quaternion", frame=fr)
                pb.keyframe_insert("location", frame=fr)
        return act

    def idle_frames(fr):
        t = (fr - 1) / 60.0
        br = math.sin(t * math.tau)
        return {
            "chest": {"rot": (0.025 * br + 0.03, 0, 0)},
            "spine": {"rot": (0.012 * br, 0, 0)},
            "head": {"rot": (-0.02 * br, 0.05 * math.sin(t * math.tau * 0.5), 0)},
            "hips": {"rot": (0, 0, 0.015 * math.sin(t * math.tau * 0.5)), "loc": (0, 0, 0.008 * br)},
            "thigh.L": {"rot": (0.04, 0, 0.03)},
            "thigh.R": {"rot": (-0.03, 0, -0.03)},
            "shin.L": {"rot": (-0.06, 0, 0)},
            "shin.R": {"rot": (-0.04, 0, 0)},
        }

    def run_frames(fr):
        t = (fr - 1) / 24.0 * math.tau
        s = math.sin(t)
        c = math.cos(t)
        def leg(ph):
            th = 0.75 * math.sin(t + ph)
            # knee bends most while the leg swings forward under the body
            bend = -(0.25 + 0.95 * max(0.0, math.sin(t + ph + 1.9)))
            return th, bend
        thL, shL = leg(0.0)
        thR, shR = leg(math.pi)
        return {
            "hips": {"rot": (0.10, 0.0, 0.10 * s), "loc": (0, 0, 0.035 * abs(c) - 0.02)},
            "spine": {"rot": (0.12, 0, -0.06 * s)},
            "chest": {"rot": (0.10, 0, -0.10 * s)},
            "head": {"rot": (-0.16, 0, 0.05 * s)},
            "thigh.L": {"rot": (thL, 0, 0.02)},
            "shin.L": {"rot": (shL, 0, 0)},
            "foot.L": {"rot": (-0.25 * s, 0, 0)},
            "thigh.R": {"rot": (thR, 0, -0.02)},
            "shin.R": {"rot": (shR, 0, 0)},
            "foot.R": {"rot": (0.25 * s, 0, 0)},
        }

    a1 = make_action("Idle", 60, idle_frames)
    a2 = make_action("Run", 24, run_frames)
    rig.animation_data.action = a1
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = 60
    for a in (a1, a2):
        a.use_frame_range = True
        a.frame_start = 1
        a.frame_end = 60 if a.name == "Idle" else 24
    export_glb(OUT, animations=True)
    faces = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
    print("SOLDIER faces", faces, "actions", [a.name for a in bpy.data.actions])


if __name__ == "__main__":
    build()
