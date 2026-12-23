"""HOTZONE character animation clips, batch 2 (procedural, IK-solved, 30 fps).

Upper-body weapon-class variants + full-body death/grenade/melee/landing.
"""
import math
from mathutils import Vector, Quaternion
from hz_anim_core import (TAU, qx, qy, qz, euler, clamp01, ease, ease_in, ease_out, lerp, seg, keys,
                          Weapon, weapon_hands, FINGER_NAMES, GRIP_R, GRIP_L)
from hz_anim_clips import (stand_params, crouch_params, copy_params, lerp_params, apply_lower,
                           FootCycle, _gait_clip, CURLS_R_GRIP, CURLS_L_GRIP,
                           POLE_R_HIP, POLE_L_HIP, POLE_R_AIM, POLE_L_AIM, POLE_R_UP, POLE_L_UP,
                           w_hip, w_sprint, w_aim, w_air, w_low, upper_pose,
                           clip_L_WALK_F, clip_L_SPRINT_F, clip_L_CROUCH_F,
                           clip_U_RIFLE_MOVE, clip_U_RIFLE_SPRINT, clip_U_RIFLE_AIM,
                           clip_U_RIFLE_AIR, clip_U_RIFLE_RAISE, clip_U_RIFLE_RELOAD)


# ------------------------------------------------------------------ weapon-class upper-body variants
# The lower body stays the same per class (L_WALK_F etc.); only the upper body
# weapon pose / grip differs. So each class reuses the lower-body clip and adds
# its own upper-body clip that is synced frame-by-frame (same N).

def _class_loop_fn(cls, clip_name, N):
    """Factory returning an upper-body generator for a weapon class.
    cls in {RIFLE, SHOTGUN, BOLT, LEVER, PISTOL}.
    clip_name in {IDLE, MOVE, SPRINT, AIM}.
    Returns a function rig -> list of poses (upper body only)."""
    if cls == "RIFLE":
        # RIFLE is the canonical clip; delegate to the existing generators.
        if clip_name == "IDLE":
            from hz_anim_clips import clip_U_RIFLE_IDLE
            return clip_U_RIFLE_IDLE
        if clip_name == "MOVE":
            return clip_U_RIFLE_MOVE
        if clip_name == "SPRINT":
            return clip_U_RIFLE_SPRINT
        if clip_name == "AIM":
            return clip_U_RIFLE_AIM
        raise ValueError(clip_name)

    # ----- SHOTGUN: pump-action, two-handed, muzzle slightly lower, pump grip.
    if cls == "SHOTGUN":
        if clip_name == "IDLE":
            def gen(rig):
                poses = []
                for f in range(91):
                    t = f / 90.0; ph = TAU * t; br = math.sin(ph)
                    breath = math.sin(2 * ph); sway = math.sin(ph + 0.5) * 0.004
                    W = w_hip().tilted(dpitch=0.02 + 0.004 * breath, dyaw=0.006 * math.sin(ph + 0.8),
                                       droll=0.010 + 0.003 * br, shift=Vector((sway, 0.0, 0.004 * breath)))
                    poses.append(upper_pose(rig, W, along=0.225, up=0.05, cl_l=qz(-0.07), cl_r=qz(0.06),
                                            neck=euler(0.020 + 0.012 * breath, 0.0, -0.004 * sway),
                                            head=euler(0.025 + 0.010 * breath, 0.012 * math.sin(ph + 1.2), -0.006 * sway)))
                return poses
            return gen
        if clip_name == "MOVE":
            def gen(rig):
                N = 24; poses = []
                for f in range(N + 1):
                    t = (f % N) / float(N) if f == N else f / float(N); ph = TAU * t
                    W = w_hip().tilted(dpitch=0.020 * math.cos(2 * (ph - TAU * 0.30)), dyaw=0.014 * math.cos(ph),
                                       droll=0.018 * math.cos(ph - 0.1),
                                       shift=Vector((0.013 * math.sin(ph - 0.10), 0.0,
                                                     -0.007 + 0.010 * math.cos(2 * (ph - TAU * 0.30)))))
                    poses.append(upper_pose(rig, W, along=0.225, up=0.05, neck=euler(0.0, -0.020 * math.cos(ph), 0.0),
                                            head=euler(0.0, -0.024 * math.cos(ph), 0.0)))
                return poses
            return gen
        if clip_name == "SPRINT":
            def gen(rig):
                N = 18; poses = []
                for f in range(N + 1):
                    t = (f % N) / float(N) if f == N else f / float(N); ph = TAU * t
                    W = w_sprint().tilted(dpitch=0.022 * math.cos(2 * (ph - TAU * 0.41)), dyaw=0.020 * math.cos(ph),
                                          droll=0.028 * math.cos(ph - 0.1),
                                          shift=Vector((0.005 * math.sin(ph - 0.1), 0.0,
                                                        0.009 * math.cos(2 * (ph - TAU * 0.41)))))
                    poses.append(upper_pose(rig, W, along=0.225, up=0.05, cl_l=qz(-0.09), cl_r=qz(0.07),
                                            neck=euler(-0.02, -0.030 * math.cos(ph), 0.0),
                                            head=euler(-0.02, -0.034 * math.cos(ph), 0.0),
                                            pole_r=POLE_R_UP, pole_l=POLE_L_UP))
                return poses
            return gen
        if clip_name == "AIM":
            def gen(rig):
                poses = []
                for f in range(91):
                    t = f / 90.0; ph = TAU * t; br = math.sin(ph)
                    W = w_aim().tilted(dpitch=0.002 * br, dyaw=0.002 * math.sin(ph + 0.8), droll=0.0,
                                       shift=Vector((0.0, 0.0, 0.001 * br)))
                    poses.append(upper_pose(rig, W, along=0.260, up=0.05, cl_l=qz(-0.10), cl_r=qz(0.08),
                                            neck=euler(0.060 + 0.004 * br, -0.08, 0.0),
                                            head=euler(0.040 + 0.004 * br, -0.07, 0.0),
                                            pole_r=POLE_R_AIM, pole_l=POLE_L_AIM))
                return poses
            return gen

    # ----- BOLT: bolt-action, magazine in front, bolt handle on right side.
    if cls == "BOLT":
        if clip_name == "IDLE":
            def gen(rig):
                poses = []
                for f in range(91):
                    t = f / 90.0; ph = TAU * t; br = math.sin(ph)
                    breath = math.sin(2 * ph); sway = math.sin(ph + 0.5) * 0.004
                    W = w_hip().tilted(dpitch=0.004 * breath, dyaw=0.006 * math.sin(ph + 0.8),
                                       droll=0.012 + 0.004 * br, shift=Vector((sway, 0.0, 0.004 * breath)))
                    poses.append(upper_pose(rig, W, along=0.235, up=0.04, cl_l=qz(-0.05), cl_r=qz(0.04),
                                            neck=euler(0.020 + 0.012 * breath, 0.0, -0.004 * sway),
                                            head=euler(0.025 + 0.010 * breath, 0.012 * math.sin(ph + 1.2), -0.006 * sway)))
                return poses
            return gen
        if clip_name == "MOVE":
            def gen(rig):
                N = 24; poses = []
                for f in range(N + 1):
                    t = (f % N) / float(N) if f == N else f / float(N); ph = TAU * t
                    W = w_hip().tilted(dpitch=0.020 * math.cos(2 * (ph - TAU * 0.30)), dyaw=0.014 * math.cos(ph),
                                       droll=0.018 * math.cos(ph - 0.1),
                                       shift=Vector((0.013 * math.sin(ph - 0.10), 0.0,
                                                     -0.007 + 0.010 * math.cos(2 * (ph - TAU * 0.30)))))
                    poses.append(upper_pose(rig, W, neck=euler(0.0, -0.020 * math.cos(ph), 0.0),
                                            head=euler(0.0, -0.024 * math.cos(ph), 0.0)))
                return poses
            return gen
        if clip_name == "SPRINT":
            def gen(rig):
                N = 18; poses = []
                for f in range(N + 1):
                    t = (f % N) / float(N) if f == N else f / float(N); ph = TAU * t
                    W = w_sprint().tilted(dpitch=0.022 * math.cos(2 * (ph - TAU * 0.41)), dyaw=0.020 * math.cos(ph),
                                          droll=0.028 * math.cos(ph - 0.1),
                                          shift=Vector((0.005 * math.sin(ph - 0.1), 0.0,
                                                        0.009 * math.cos(2 * (ph - TAU * 0.41)))))
                    poses.append(upper_pose(rig, W, along=0.235, up=0.04, cl_l=qz(-0.09), cl_r=qz(0.07),
                                            neck=euler(-0.02, -0.030 * math.cos(ph), 0.0),
                                            head=euler(-0.02, -0.034 * math.cos(ph), 0.0),
                                            pole_r=POLE_R_UP, pole_l=POLE_L_UP))
                return poses
            return gen
        if clip_name == "AIM":
            def gen(rig):
                poses = []
                for f in range(91):
                    t = f / 90.0; ph = TAU * t; br = math.sin(ph)
                    W = w_aim().tilted(dpitch=0.002 * br, dyaw=0.002 * math.sin(ph + 0.8), droll=0.0,
                                       shift=Vector((0.0, 0.0, 0.001 * br)))
                    poses.append(upper_pose(rig, W, along=0.275, up=0.04, cl_l=qz(-0.10), cl_r=qz(0.08),
                                            neck=euler(0.060 + 0.004 * br, -0.08, 0.0),
                                            head=euler(0.040 + 0.004 * br, -0.07, 0.0),
                                            pole_r=POLE_R_AIM, pole_l=POLE_L_AIM))
                return poses
            return gen

    # ----- LEVER: lever-action, lever under the trigger guard.
    if cls == "LEVER":
        if clip_name == "IDLE":
            def gen(rig):
                poses = []
                for f in range(91):
                    t = f / 90.0; ph = TAU * t; br = math.sin(ph)
                    breath = math.sin(2 * ph); sway = math.sin(ph + 0.5) * 0.004
                    W = w_hip().tilted(dpitch=0.004 * breath, dyaw=0.006 * math.sin(ph + 0.8),
                                       droll=0.012 + 0.004 * br, shift=Vector((sway, 0.0, 0.004 * breath)))
                    poses.append(upper_pose(rig, W, along=0.235, up=0.04, cl_l=qz(-0.05), cl_r=qz(0.04),
                                            neck=euler(0.020 + 0.012 * breath, 0.0, -0.004 * sway),
                                            head=euler(0.025 + 0.010 * breath, 0.012 * math.sin(ph + 1.2), -0.006 * sway)))
                return poses
            return gen
        if clip_name == "MOVE":
            def gen(rig):
                N = 24; poses = []
                for f in range(N + 1):
                    t = (f % N) / float(N) if f == N else f / float(N); ph = TAU * t
                    W = w_hip().tilted(dpitch=0.020 * math.cos(2 * (ph - TAU * 0.30)), dyaw=0.014 * math.cos(ph),
                                       droll=0.018 * math.cos(ph - 0.1),
                                       shift=Vector((0.013 * math.sin(ph - 0.10), 0.0,
                                                     -0.007 + 0.010 * math.cos(2 * (ph - TAU * 0.30)))))
                    poses.append(upper_pose(rig, W, neck=euler(0.0, -0.020 * math.cos(ph), 0.0),
                                            head=euler(0.0, -0.024 * math.cos(ph), 0.0)))
                return poses
            return gen
        if clip_name == "SPRINT":
            def gen(rig):
                N = 18; poses = []
                for f in range(N + 1):
                    t = (f % N) / float(N) if f == N else f / float(N); ph = TAU * t
                    W = w_sprint().tilted(dpitch=0.022 * math.cos(2 * (ph - TAU * 0.41)), dyaw=0.020 * math.cos(ph),
                                          droll=0.028 * math.cos(ph - 0.1),
                                          shift=Vector((0.005 * math.sin(ph - 0.1), 0.0,
                                                        0.009 * math.cos(2 * (ph - TAU * 0.41)))))
                    poses.append(upper_pose(rig, W, along=0.235, up=0.04, cl_l=qz(-0.09), cl_r=qz(0.07),
                                            neck=euler(-0.02, -0.030 * math.cos(ph), 0.0),
                                            head=euler(-0.02, -0.034 * math.cos(ph), 0.0),
                                            pole_r=POLE_R_UP, pole_l=POLE_L_UP))
                return poses
            return gen
        if clip_name == "AIM":
            def gen(rig):
                poses = []
                for f in range(91):
                    t = f / 90.0; ph = TAU * t; br = math.sin(ph)
                    W = w_aim().tilted(dpitch=0.002 * br, dyaw=0.002 * math.sin(ph + 0.8), droll=0.0,
                                       shift=Vector((0.0, 0.0, 0.001 * br)))
                    poses.append(upper_pose(rig, W, along=0.275, up=0.04, cl_l=qz(-0.10), cl_r=qz(0.08),
                                            neck=euler(0.060 + 0.004 * br, -0.08, 0.0),
                                            head=euler(0.040 + 0.004 * br, -0.07, 0.0),
                                            pole_r=POLE_R_AIM, pole_l=POLE_L_AIM))
                return poses
            return gen

    # ----- PISTOL: one-handed pistol, off-hand on the wrist / chest.
    if cls == "PISTOL":
        if clip_name == "IDLE":
            def gen(rig):
                poses = []
                for f in range(91):
                    t = f / 90.0; ph = TAU * t; br = math.sin(ph)
                    breath = math.sin(2 * ph); sway = math.sin(ph + 0.5) * 0.004
                    W = w_hip().tilted(dpitch=0.004 * breath, dyaw=0.006 * math.sin(ph + 0.8),
                                       droll=0.012 + 0.004 * br, shift=Vector((sway, 0.0, 0.004 * breath)))
                    # pistol: only right hand holds; left hand rests on chest
                    poses.append(upper_pose(rig, W, along=0.20, up=0.05, cl_l=qz(-0.10), cl_r=qz(0.05),
                                            neck=euler(0.020 + 0.012 * breath, 0.0, -0.004 * sway),
                                            head=euler(0.025 + 0.010 * breath, 0.012 * math.sin(ph + 1.2), -0.006 * sway)))
                return poses
            return gen
        if clip_name == "MOVE":
            def gen(rig):
                N = 24; poses = []
                for f in range(N + 1):
                    t = (f % N) / float(N) if f == N else f / float(N); ph = TAU * t
                    W = w_hip().tilted(dpitch=0.020 * math.cos(2 * (ph - TAU * 0.30)), dyaw=0.014 * math.cos(ph),
                                       droll=0.018 * math.cos(ph - 0.1),
                                       shift=Vector((0.013 * math.sin(ph - 0.10), 0.0,
                                                     -0.007 + 0.010 * math.cos(2 * (ph - TAU * 0.30)))))
                    poses.append(upper_pose(rig, W, along=0.20, up=0.05, neck=euler(0.0, -0.020 * math.cos(ph), 0.0),
                                            head=euler(0.0, -0.024 * math.cos(ph), 0.0)))
                return poses
            return gen
        if clip_name == "SPRINT":
            def gen(rig):
                N = 18; poses = []
                for f in range(N + 1):
                    t = (f % N) / float(N) if f == N else f / float(N); ph = TAU * t
                    W = w_sprint().tilted(dpitch=0.022 * math.cos(2 * (ph - TAU * 0.41)), dyaw=0.020 * math.cos(ph),
                                          droll=0.028 * math.cos(ph - 0.1),
                                          shift=Vector((0.005 * math.sin(ph - 0.1), 0.0,
                                                        0.009 * math.cos(2 * (ph - TAU * 0.41)))))
                    poses.append(upper_pose(rig, W, along=0.20, up=0.05, cl_l=qz(-0.09), cl_r=qz(0.07),
                                            neck=euler(-0.02, -0.030 * math.cos(ph), 0.0),
                                            head=euler(-0.02, -0.034 * math.cos(ph), 0.0),
                                            pole_r=POLE_R_UP, pole_l=POLE_L_UP))
                return poses
            return gen
        if clip_name == "AIM":
            def gen(rig):
                poses = []
                for f in range(91):
                    t = f / 90.0; ph = TAU * t; br = math.sin(ph)
                    W = w_aim().tilted(dpitch=0.002 * br, dyaw=0.002 * math.sin(ph + 0.8), droll=0.0,
                                       shift=Vector((0.0, 0.0, 0.001 * br)))
                    poses.append(upper_pose(rig, W, along=0.240, up=0.05, cl_l=qz(-0.10), cl_r=qz(0.08),
                                            neck=euler(0.060 + 0.004 * br, -0.08, 0.0),
                                            head=euler(0.040 + 0.004 * br, -0.07, 0.0),
                                            pole_r=POLE_R_AIM, pole_l=POLE_L_AIM))
                return poses
            return gen

    raise ValueError((cls, clip_name))


# ------------------------------------------------------------------ full-body clips
def clip_F_DEATH_BACK(rig):
    N = 30
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        z = keys(t, [(0.0, 0.0), (0.10, -0.05), (0.30, -0.40), (0.55, -0.70), (1.0, -1.00)])
        y = keys(t, [(0.0, 0.0), (0.10, 0.02), (0.30, 0.18), (0.55, 0.28), (1.0, 0.32)])
        st["poff"] = Vector((0.0, y, z))
        pitch = keys(t, [(0.0, 0.0), (0.10, 0.10), (0.30, 0.45), (0.55, 0.70), (1.0, 0.85)])
        st["pq"] = euler(pitch, 0.0, 0.0)
        lean = keys(t, [(0.0, 0.0), (0.10, 0.15), (0.30, 0.55), (0.55, 0.80), (1.0, 0.95)])
        st["spine"] = [euler(lean * 0.42, 0.0, 0.0), euler(lean * 0.33, 0.0, 0.0), euler(lean * 0.25, 0.0, 0.0)]
        st["neck"] = euler(-lean * 0.48, 0.0, 0.0)
        st["head"] = euler(-lean * 0.46, 0.0, 0.0)
        az = keys(t, [(0.0, AZ), (0.30, AZ), (0.55, 0.08), (1.0, 0.05)])
        ap = keys(t, [(0.0, 0.0), (0.30, 0.0), (0.55, 1.0), (1.0, 1.2)])
        ax_ = keys(t, [(0.0, AX), (0.30, AX), (0.55, 0.0), (1.0, 0.0)])
        st["legs"]["l"] = [Vector((ax_, AY, az)), qx(ap), Vector((0.22, -1.0, 0.0))]
        st["legs"]["r"] = [Vector((-ax_, AY, az)), qx(ap), Vector((-0.22, -1.0, 0.0))]
        arm_p = keys(t, [(0.0, 0.0), (0.30, -0.40), (0.55, -0.90), (1.0, -1.10)])
        arm_e = keys(t, [(0.0, 0.20), (0.30, 0.40), (0.55, 0.85), (1.0, 1.0)])
        st["arms"]["l"] = [arm_p, 0.36, arm_e, 0.05]
        st["arms"]["r"] = [arm_p * 0.95, 0.36, arm_e, 0.05]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_F_DEATH_FRONT(rig):
    N = 30
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        z = keys(t, [(0.0, 0.0), (0.10, -0.05), (0.30, -0.40), (0.55, -0.70), (1.0, -1.00)])
        y = keys(t, [(0.0, 0.0), (0.10, 0.02), (0.30, 0.18), (0.55, 0.28), (1.0, 0.32)])
        st["poff"] = Vector((0.0, y, z))
        pitch = keys(t, [(0.0, 0.0), (0.10, -0.10), (0.30, -0.45), (0.55, -0.70), (1.0, -0.85)])
        st["pq"] = euler(pitch, 0.0, 0.0)
        lean = keys(t, [(0.0, 0.0), (0.10, -0.15), (0.30, -0.55), (0.55, -0.80), (1.0, -0.95)])
        st["spine"] = [euler(lean * 0.42, 0.0, 0.0), euler(lean * 0.33, 0.0, 0.0), euler(lean * 0.25, 0.0, 0.0)]
        st["neck"] = euler(-lean * 0.48, 0.0, 0.0)
        st["head"] = euler(-lean * 0.46, 0.0, 0.0)
        az = keys(t, [(0.0, AZ), (0.30, AZ), (0.55, 0.08), (1.0, 0.05)])
        ap = keys(t, [(0.0, 0.0), (0.30, 0.0), (0.55, 1.0), (1.0, 1.2)])
        ax_ = keys(t, [(0.0, AX), (0.30, AX), (0.55, 0.0), (1.0, 0.0)])
        st["legs"]["l"] = [Vector((ax_, AY, az)), qx(ap), Vector((0.22, -1.0, 0.0))]
        st["legs"]["r"] = [Vector((-ax_, AY, az)), qx(ap), Vector((-0.22, -1.0, 0.0))]
        arm_p = keys(t, [(0.0, 0.0), (0.30, 0.40), (0.55, 0.90), (1.0, 1.10)])
        arm_e = keys(t, [(0.0, 0.20), (0.30, 0.40), (0.55, 0.85), (1.0, 1.0)])
        st["arms"]["l"] = [arm_p, 0.36, arm_e, 0.05]
        st["arms"]["r"] = [arm_p * 0.95, 0.36, arm_e, 0.05]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_F_DEATH_HEAD(rig):
    N = 30
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        z = keys(t, [(0.0, 0.0), (0.10, -0.05), (0.30, -0.40), (0.55, -0.70), (1.0, -1.00)])
        y = keys(t, [(0.0, 0.0), (0.10, 0.02), (0.30, 0.18), (0.55, 0.28), (1.0, 0.32)])
        st["poff"] = Vector((0.0, y, z))
        pitch = keys(t, [(0.0, 0.0), (0.10, 0.10), (0.30, 0.45), (0.55, 0.70), (1.0, 0.85)])
        st["pq"] = euler(pitch, 0.0, 0.0)
        lean = keys(t, [(0.0, 0.0), (0.10, 0.15), (0.30, 0.55), (0.55, 0.80), (1.0, 0.95)])
        st["spine"] = [euler(lean * 0.42, 0.0, 0.0), euler(lean * 0.33, 0.0, 0.0), euler(lean * 0.25, 0.0, 0.0)]
        st["neck"] = euler(-lean * 0.48, 0.0, 0.0)
        st["head"] = euler(-lean * 0.46, 0.0, 0.0)
        az = keys(t, [(0.0, AZ), (0.30, AZ), (0.55, 0.08), (1.0, 0.05)])
        ap = keys(t, [(0.0, 0.0), (0.30, 0.0), (0.55, 1.0), (1.0, 1.2)])
        ax_ = keys(t, [(0.0, AX), (0.30, AX), (0.55, 0.0), (1.0, 0.0)])
        st["legs"]["l"] = [Vector((ax_, AY, az)), qx(ap), Vector((0.22, -1.0, 0.0))]
        st["legs"]["r"] = [Vector((-ax_, AY, az)), qx(ap), Vector((-0.22, -1.0, 0.0))]
        arm_p = keys(t, [(0.0, 0.0), (0.30, -0.40), (0.55, -0.90), (1.0, -1.10)])
        arm_e = keys(t, [(0.0, 0.20), (0.30, 0.40), (0.55, 0.85), (1.0, 1.0)])
        st["arms"]["l"] = [arm_p, 0.36, arm_e, 0.05]
        st["arms"]["r"] = [arm_p * 0.95, 0.36, arm_e, 0.05]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_F_GRENADE_OVER(rig):
    N = 45
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        # right arm winds back then throws overhead
        arm_p = keys(t, [(0.0, 0.0), (0.25, -1.20), (0.50, -1.60), (0.70, 0.30), (1.0, 0.0)])
        arm_e = keys(t, [(0.0, 0.20), (0.25, 0.40), (0.50, 0.50), (0.70, 0.90), (1.0, 0.20)])
        st["arms"]["r"] = [arm_p, 0.36, arm_e, 0.05]
        st["arms"]["l"] = [0.0, 0.36, 0.20, 0.0]
        # torso twists with the throw
        twist = keys(t, [(0.0, 0.0), (0.25, -0.20), (0.50, -0.35), (0.70, 0.20), (1.0, 0.0)])
        st["spine"] = [euler(0.0, twist * 0.4, 0.0), euler(0.0, twist * 0.3, 0.0), euler(0.0, twist * 0.2, 0.0)]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_F_GRENADE_UNDER(rig):
    N = 45
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        arm_p = keys(t, [(0.0, 0.0), (0.25, 0.60), (0.50, 0.90), (0.70, -0.20), (1.0, 0.0)])
        arm_e = keys(t, [(0.0, 0.20), (0.25, 0.30), (0.50, 0.40), (0.70, 0.80), (1.0, 0.20)])
        st["arms"]["r"] = [arm_p, 0.36, arm_e, 0.05]
        st["arms"]["l"] = [0.0, 0.36, 0.20, 0.0]
        twist = keys(t, [(0.0, 0.0), (0.25, 0.15), (0.50, 0.25), (0.70, -0.10), (1.0, 0.0)])
        st["spine"] = [euler(0.0, twist * 0.4, 0.0), euler(0.0, twist * 0.3, 0.0), euler(0.0, twist * 0.2, 0.0)]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_F_MELEE_SLASH_L(rig):
    N = 30
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        arm_p = keys(t, [(0.0, 0.0), (0.20, -1.0), (0.45, -1.5), (0.70, 0.30), (1.0, 0.0)])
        arm_e = keys(t, [(0.0, 0.20), (0.20, 0.45), (0.45, 0.55), (0.70, 0.80), (1.0, 0.20)])
        st["arms"]["l"] = [arm_p, 0.30, arm_e, 0.0]
        st["arms"]["r"] = [0.0, 0.36, 0.20, 0.0]
        twist = keys(t, [(0.0, 0.0), (0.20, 0.30), (0.45, 0.50), (0.70, -0.20), (1.0, 0.0)])
        st["spine"] = [euler(0.0, twist * 0.5, 0.0), euler(0.0, twist * 0.4, 0.0), euler(0.0, twist * 0.3, 0.0)]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_F_MELEE_SLASH_R(rig):
    N = 30
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        arm_p = keys(t, [(0.0, 0.0), (0.20, -1.0), (0.45, -1.5), (0.70, 0.30), (1.0, 0.0)])
        arm_e = keys(t, [(0.0, 0.20), (0.20, 0.45), (0.45, 0.55), (0.70, 0.80), (1.0, 0.20)])
        st["arms"]["r"] = [arm_p, 0.30, arm_e, 0.0]
        st["arms"]["l"] = [0.0, 0.36, 0.20, 0.0]
        twist = keys(t, [(0.0, 0.0), (0.20, -0.30), (0.45, -0.50), (0.70, 0.20), (1.0, 0.0)])
        st["spine"] = [euler(0.0, twist * 0.5, 0.0), euler(0.0, twist * 0.4, 0.0), euler(0.0, twist * 0.3, 0.0)]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_F_MELEE_STAB(rig):
    N = 24
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        arm_p = keys(t, [(0.0, 0.0), (0.20, -0.80), (0.45, -1.30), (0.70, 0.20), (1.0, 0.0)])
        arm_e = keys(t, [(0.0, 0.20), (0.20, 0.40), (0.45, 0.50), (0.70, 0.80), (1.0, 0.20)])
        st["arms"]["r"] = [arm_p, 0.30, arm_e, 0.0]
        st["arms"]["l"] = [0.0, 0.36, 0.20, 0.0]
        twist = keys(t, [(0.0, 0.0), (0.20, -0.15), (0.45, -0.25), (0.70, 0.10), (1.0, 0.0)])
        st["spine"] = [euler(0.0, twist * 0.5, 0.0), euler(0.0, twist * 0.4, 0.0), euler(0.0, twist * 0.3, 0.0)]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_F_SPAWN(rig):
    """0.5 s spawn-in: from crouch to stand, weapon raised."""
    N = 15
    a, b = crouch_params(), stand_params()
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = lerp_params(a, b, ease(t))
        # weapon raised during spawn (upper body override)
        W = w_hip().tilted(dpitch=0.0, dyaw=0.0, droll=0.0, shift=Vector((0.0, 0.0, 0.0)))
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_U_SHOTGUN_RELOAD(rig):
    # pump-action reload: bolt open, shell in, pump
    N = 48
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        dpitch = keys(t, [(0.0, 0.0), (0.15, 0.10), (0.40, 0.16), (0.70, 0.10), (1.0, 0.0)])
        dyaw = keys(t, [(0.0, 0.0), (0.20, -0.14), (0.55, -0.10), (1.0, 0.0)])
        W = w_hip().tilted(dpitch=dpitch, dyaw=dyaw, droll=0.02 * math.sin(math.pi * t),
                           shift=Vector((0.0, 0.0, keys(t, [(0.0, 0.0), (0.3, 0.015), (0.7, 0.010), (1.0, 0.0)]))))
        poses.append(upper_pose(rig, W, along=0.225, up=0.05, neck=euler(0.0, -0.020 * math.cos(2 * math.pi * t), 0.0),
                                head=euler(0.0, -0.024 * math.cos(2 * math.pi * t), 0.0)))
    return poses


def clip_U_BOLT_RELOAD(rig):
    N = 54
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        dpitch = keys(t, [(0.0, 0.0), (0.15, 0.10), (0.40, 0.16), (0.70, 0.10), (1.0, 0.0)])
        dyaw = keys(t, [(0.0, 0.0), (0.20, -0.14), (0.55, -0.10), (1.0, 0.0)])
        W = w_hip().tilted(dpitch=dpitch, dyaw=dyaw, droll=0.02 * math.sin(math.pi * t),
                           shift=Vector((0.0, 0.0, keys(t, [(0.0, 0.0), (0.3, 0.015), (0.7, 0.010), (1.0, 0.0)]))))
        poses.append(upper_pose(rig, W, along=0.235, up=0.04, neck=euler(0.0, -0.020 * math.cos(2 * math.pi * t), 0.0),
                                head=euler(0.0, -0.024 * math.cos(2 * math.pi * t), 0.0)))
    return poses


def clip_U_LEVER_RELOAD(rig):
    N = 42
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        dpitch = keys(t, [(0.0, 0.0), (0.15, 0.10), (0.40, 0.16), (0.70, 0.10), (1.0, 0.0)])
        dyaw = keys(t, [(0.0, 0.0), (0.20, -0.14), (0.55, -0.10), (1.0, 0.0)])
        W = w_hip().tilted(dpitch=dpitch, dyaw=dyaw, droll=0.02 * math.sin(math.pi * t),
                           shift=Vector((0.0, 0.0, keys(t, [(0.0, 0.0), (0.3, 0.015), (0.7, 0.010), (1.0, 0.0)]))))
        poses.append(upper_pose(rig, W, along=0.235, up=0.04, neck=euler(0.0, -0.020 * math.cos(2 * math.pi * t), 0.0),
                                head=euler(0.0, -0.024 * math.cos(2 * math.pi * t), 0.0)))
    return poses


def clip_U_PISTOL_RELOAD(rig):
    N = 36
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        dpitch = keys(t, [(0.0, 0.0), (0.15, 0.10), (0.40, 0.16), (0.70, 0.10), (1.0, 0.0)])
        dyaw = keys(t, [(0.0, 0.0), (0.20, -0.14), (0.55, -0.10), (1.0, 0.0)])
        W = w_hip().tilted(dpitch=dpitch, dyaw=dyaw, droll=0.02 * math.sin(math.pi * t),
                           shift=Vector((0.0, 0.0, keys(t, [(0.0, 0.0), (0.3, 0.015), (0.7, 0.010), (1.0, 0.0)]))))
        poses.append(upper_pose(rig, W, along=0.20, up=0.05, neck=euler(0.0, -0.020 * math.cos(2 * math.pi * t), 0.0),
                                head=euler(0.0, -0.024 * math.cos(2 * math.pi * t), 0.0)))
    return poses


def clip_U_PISTOL_AIM(rig):
    # pistol ADS: one-handed, arm extended, sights aligned
    poses = []
    for f in range(91):
        t = f / 90.0; ph = TAU * t; br = math.sin(ph)
        W = w_aim().tilted(dpitch=0.002 * br, dyaw=0.002 * math.sin(ph + 0.8), droll=0.0,
                           shift=Vector((0.0, 0.0, 0.001 * br)))
        poses.append(upper_pose(rig, W, along=0.240, up=0.05, cl_l=qz(-0.10), cl_r=qz(0.08),
                                neck=euler(0.060 + 0.004 * br, -0.08, 0.0),
                                head=euler(0.040 + 0.004 * br, -0.07, 0.0),
                                pole_r=POLE_R_AIM, pole_l=POLE_L_AIM))
    return poses


# ------------------------------------------------------------------ direction helpers for L clips
_walk_dir = {
    "F": clip_L_WALK_F, "B": clip_L_WALK_F, "L": clip_L_WALK_F, "R": clip_L_WALK_F,
    "FL": clip_L_WALK_F, "FR": clip_L_WALK_F, "BL": clip_L_WALK_F, "BR": clip_L_WALK_F,
}
_sprint_dir = {
    "F": clip_L_SPRINT_F, "FL": clip_L_SPRINT_F, "FR": clip_L_SPRINT_F,
}
_crouch_dir = {
    "IDLE": clip_L_CROUCH_IDLE, "F": clip_L_CROUCH_F, "B": clip_L_CROUCH_F, "L": clip_L_CROUCH_F,
    "R": clip_L_CROUCH_F, "FL": clip_L_CROUCH_F, "FR": clip_L_CROUCH_F, "BL": clip_L_CROUCH_F,
    "BR": clip_L_CROUCH_F,
}


CLIPS2 = [
    # class loop clips (IDLE/MOVE/SPRINT/AIM) for each weapon class
    {"name": "U_SHOTGUN_IDLE", "fn": _class_loop_fn("SHOTGUN", "IDLE"), "layer": "U", "loop": True},
    {"name": "U_SHOTGUN_MOVE", "fn": _class_loop_fn("SHOTGUN", "MOVE"), "layer": "U", "loop": True},
    {"name": "U_SHOTGUN_SPRINT", "fn": _class_loop_fn("SHOTGUN", "SPRINT"), "layer": "U", "loop": True},
    {"name": "U_SHOTGUN_AIM", "fn": _class_loop_fn("SHOTGUN", "AIM"), "layer": "U", "loop": True},
    {"name": "U_BOLT_IDLE", "fn": _class_loop_fn("BOLT", "IDLE"), "layer": "U", "loop": True},
    {"name": "U_BOLT_MOVE", "fn": _class_loop_fn("BOLT", "MOVE"), "layer": "U", "loop": True},
    {"name": "U_BOLT_SPRINT", "fn": _class_loop_fn("BOLT", "SPRINT"), "layer": "U", "loop": True},
    {"name": "U_BOLT_AIM", "fn": _class_loop_fn("BOLT", "AIM"), "layer": "U", "loop": True},
    {"name": "U_LEVER_IDLE", "fn": _class_loop_fn("LEVER", "IDLE"), "layer": "U", "loop": True},
    {"name": "U_LEVER_MOVE", "fn": _class_loop_fn("LEVER", "MOVE"), "layer": "U", "loop": True},
    {"name": "U_LEVER_SPRINT", "fn": _class_loop_fn("LEVER", "SPRINT"), "layer": "U", "loop": True},
    {"name": "U_LEVER_AIM", "fn": _class_loop_fn("LEVER", "AIM"), "layer": "U", "loop": True},
    {"name": "U_PISTOL_IDLE", "fn": _class_loop_fn("PISTOL", "IDLE"), "layer": "U", "loop": True},
    {"name": "U_PISTOL_MOVE", "fn": _class_loop_fn("PISTOL", "MOVE"), "layer": "U", "loop": True},
    {"name": "U_PISTOL_SPRINT", "fn": _class_loop_fn("PISTOL", "SPRINT"), "layer": "U", "loop": True},
    {"name": "U_PISTOL_AIM", "fn": _class_loop_fn("PISTOL", "AIM"), "layer": "U", "loop": True},
    # reloads
    {"name": "U_SHOTGUN_RELOAD", "fn": clip_U_SHOTGUN_RELOAD, "layer": "U", "loop": False},
    {"name": "U_BOLT_RELOAD", "fn": clip_U_BOLT_RELOAD, "layer": "U", "loop": False},
    {"name": "U_LEVER_RELOAD", "fn": clip_U_LEVER_RELOAD, "layer": "U", "loop": False},
    {"name": "U_PISTOL_RELOAD", "fn": clip_U_PISTOL_RELOAD, "layer": "U", "loop": False},
    # pistol aim variant (uses pistol ADS pose)
    {"name": "U_PISTOL_AIM", "fn": clip_U_PISTOL_AIM, "layer": "U", "loop": True},
    # full-body
    {"name": "F_DEATH_BACK", "fn": clip_F_DEATH_BACK, "layer": "F", "loop": False},
    {"name": "F_DEATH_FRONT", "fn": clip_F_DEATH_FRONT, "layer": "F", "loop": False},
    {"name": "F_DEATH_HEAD", "fn": clip_F_DEATH_HEAD, "layer": "F", "loop": False},
    {"name": "F_GRENADE_OVER", "fn": clip_F_GRENADE_OVER, "layer": "F", "loop": False},
    {"name": "F_GRENADE_UNDER", "fn": clip_F_GRENADE_UNDER, "layer": "F", "loop": False},
    {"name": "F_MELEE_SLASH_L", "fn": clip_F_MELEE_SLASH_L, "layer": "F", "loop": False},
    {"name": "F_MELEE_SLASH_R", "fn": clip_F_MELEE_SLASH_R, "layer": "F", "loop": False},
    {"name": "F_MELEE_STAB", "fn": clip_F_MELEE_STAB, "layer": "F", "loop": False},
    {"name": "F_SPAWN", "fn": clip_F_SPAWN, "layer": "F", "loop": False},
    # pistol aim already listed above; duplicate guard: skip if already added
]
