"""HOTZONE - independent QA of the built animation clips (Blender evaluate, not the solver).

Run from the workspace root:
  tools/bin/blender -b --python friend_hotzone/docs/character/work/verify_anims.py

Opens anims_work.blend fresh for each clip (so only that clip is evaluated), then
evaluates the real pose + skinned mesh frame by frame. Reports:
  - ground: lowest deformed-mesh z over the clip (penetration must stay > -0.02 on grounded clips)
  - head: head-centre z range (standing clips ~1.62 m, crouch clips ~1.05 m)
  - loop: max bone-matrix difference between frame 0 and the last frame (loops must be 0)
  - root: max Root bone displacement (must be 0 = in place)
  - layer: which bone groups are keyed (L: lower only, U: upper only)
Exit code 1 when a hard rule fails.
"""
import bpy, os, sys, json
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hz_anim_core as core

HERE = os.path.dirname(os.path.abspath(__file__))
BLEND = os.path.join(HERE, "anims_work.blend")
REPORT = json.load(open(os.path.join(HERE, "anims_report.json")))
LOOP_NAMES = {k for k, v in REPORT.items() if v.get("loop")}
FREE_HAND = ("RELOAD", "RACK", "CYCLE", "PUMP", "SHELL", "START", "END")


def reset_pose(arm):
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)


AIRBORNE = {"L_FALL": (0, 30), "L_JUMP": (6, 10), "L_LAND": (0, 2)}


def head_center(head_z):
    return head_z + 0.047


def bones_keyed(act):
    paths = set()
    if hasattr(act, "fcurves"):
        fcurves = list(act.fcurves)
    else:  # Blender 5.x slotted/layered actions
        fcurves = [fc for layer in act.layers for strip in layer.strips
                   for bag in strip.channelbags for fc in bag.fcurves]
    for fc in fcurves:
        p = fc.data_path
        if p.startswith('pose.bones["'):
            paths.add(p.split('"')[1])
    return paths


def evaluate_one(name):
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
    mesh = [o for o in bpy.data.objects if o.type == 'MESH' and o.parent == arm][0]
    sc = bpy.context.scene
    sc.render.fps = 30
    ad = arm.animation_data
    tracks = list(ad.nla_tracks)
    tr = [t for t in tracks if t.name == name][0]
    # remove all other tracks so only this clip evaluates
    for t in tracks:
        if t != tr:
            ad.nla_tracks.remove(t)
    act = tr.strips[0].action
    n_frames = int(round(tr.strips[0].frame_end - tr.strips[0].frame_start))
    reset_pose(arm)
    keyed = bones_keyed(act)
    lower = {"Root", "pelvis", "spine_01", "spine_02", "spine_03", "thigh_l", "calf_l", "foot_l", "ball_l",
             "thigh_r", "calf_r", "foot_r", "ball_r"}
    upper = {"clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l",
             "hand_r", "neck_01", "head"} | {"%s_0%d_%s" % (f, j, s) for s in "lr" for f in
                                              ("thumb", "index", "middle", "ring", "pinky") for j in (1, 2, 3)}
    kind = "U" if keyed <= upper else ("L" if keyed <= lower else "F")

    rig = core.Rig(arm)
    REST_ROOT = arm.data.bones["Root"].head_local.copy()
    REST_HR = rig.rest_rot["hand_r"]
    REST_HL = rig.rest_rot["hand_l"]
    core.GRIP_XF = rig.hand_frame["r"] @ core.GRIP_R.transposed()

    lo_z, worst = 9.0, 0
    head_lo, head_hi = 9.0, -9.0
    root_max = 0.0
    first = last = None
    air = AIRBORNE.get(name)
    lo_air = lo_ground = 9.0
    grip_err = 0.0
    grip_along = []
    for f in range(n_frames + 1):
        sc.frame_set(f)
        bpy.context.view_layer.update()
        pb = arm.pose.bones
        hz = head_center(pb["head"].matrix.translation.z)
        head_lo, head_hi = min(head_lo, hz), max(head_hi, hz)
        rt = pb["Root"].matrix.translation
        root_max = max(root_max, (rt - REST_ROOT).length)
        dg = bpy.context.evaluated_depsgraph_get()
        ev = mesh.evaluated_get(dg)
        me = ev.to_mesh()
        arr = np.empty(len(me.vertices) * 3, dtype=np.float32)
        me.vertices.foreach_get("co", arr)
        z = arr.reshape(-1, 3)[:, 2]
        mz = float(z.min())
        ev.to_mesh_clear()
        lo_z = min(lo_z, mz)
        if mz < lo_z:
            worst = f
        if air and air[0] <= f <= air[1]:
            lo_air = min(lo_air, mz)
        else:
            lo_ground = min(lo_ground, mz)
        if kind == "U":
            dh = pb["hand_r"].matrix.to_3x3() @ REST_HR.inverted()
            wh = dh @ core.GRIP_XF
            palm_r = pb["hand_r"].matrix.translation + dh @ rig.palm_dir["r"]
            palm_l = pb["hand_l"].matrix.translation + (pb["hand_l"].matrix.to_3x3() @ REST_HL.inverted()) @ rig.palm_dir["l"]
            rel = wh.inverted() @ (palm_l - palm_r)
            grip_err = max(grip_err, abs(rel.x), abs(rel.z - 0.04))
            grip_along.append(rel.y)
        snap = np.array([list(pb[b].matrix.translation) + list(pb[b].matrix.to_quaternion()) for b in
                         ("pelvis", "spine_03", "head", "foot_l", "foot_r", "hand_l", "hand_r")])
        if f == 0:
            first = snap
        last = snap
    loop_diff = 0.0
    if name in LOOP_NAMES:
        loop_diff = float(np.abs(first - last).max())
    along_avg = (sum(grip_along) / len(grip_along)) if grip_along else 0.0
    return (name, n_frames, kind, lo_ground if lo_ground < 8 else 0.0,
            lo_air if lo_air < 8 else 0.0, worst, head_lo, head_hi, loop_diff, root_max, grip_err, along_avg)


def main():
    # get clip names from blend
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    ad = bpy.context.scene and [o for o in bpy.data.objects if o.type == 'ARMATURE'][0].animation_data
    names = [t.name for t in ad.nla_tracks]
    print("CLIPS:", len(names))

    summary = []
    for name in names:
        row = evaluate_one(name)
        summary.append(row)
        name, n, kind, lg, la, wf, hlo, hhi, ld, rm, ge, ga = row
        print("VERIFY %-18s f=%3d kind=%s ground_min=%+.3f air_min=%+.3f worst_f=%d head=[%.3f, %.3f] loop_diff=%.5f root=%.4f"
              % (name, n, kind, lg, la, wf, hlo, hhi, ld, rm))
        if kind == "U":
            print("     grip_err=%.3f along=%.3f" % (ge, ga))

    print("--- RULES ---")
    fails = 0
    for row in summary:
        name, n, kind, lg, la, wf, hlo, hhi, ld, rm, ge, ga = row
        rules = []
        rules.append(("ground", lg > -0.022, "ground_min=%.3f" % lg))
        rules.append(("root in place", rm < 1e-4, "root=%.5f" % rm))
        if name in LOOP_NAMES:
            rules.append(("loop closed", ld < 1e-3, "loop_diff=%.5f" % ld))
        if kind == "U" and not any(tok in name for tok in FREE_HAND):
            rules.append(("left hand on weapon", ge < 0.035 and -0.005 < ga < 0.34,
                          "grip_err=%.3f along=%.3f" % (ge, ga)))
        for rule, ok, val in rules:
            if not ok:
                fails += 1
                print("  FAIL %-18s %-14s %s" % (name, rule, val))
    print("VERIFY_SUMMARY clips=%d fails=%d" % (len(summary), fails))
    sys.exit(0 if fails == 0 else 1)


main()
