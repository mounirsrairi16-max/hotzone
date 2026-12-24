"""HOTZONE character animation clips, batch 2 (procedural, IK-solved, 30 fps).

Adds every clip the game code still needs:
  L_* : 8-way walk / sprint diagonals / 8-way crouch, hard landing
  U_* : all 5 weapon classes (RIFLE, SHOTGUN, BOLT, LEVER, PISTOL)
  U_* : bolt / lever / pump cycles, all reloads (shotgun is per shell)
  F_* : melee (slash R/L, stab), grenade (over / under), deaths, spawn
Every generator returns one Pose per frame, frame 0..N. Loops repeat frame 0
at frame N exactly. Conventions are the same as hz_anim_clips.py.
"""
import math
from mathutils import Vector, Quaternion
from hz_anim_core import (TAU, qx, qy, qz, euler, clamp01, ease, ease_in, ease_out, lerp, seg, keys,
                          Weapon, weapon_hands, FINGER_NAMES, GRIP_R, GRIP_L)
from hz_anim_clips import (AZ, AX, AY, stand_params, crouch_params, copy_params, lerp_params, apply_lower,
                           FootCycle, CURLS_R_GRIP, CURLS_L_GRIP, POLE_R_HIP, POLE_L_HIP,
                           POLE_R_AIM, POLE_L_AIM, POLE_R_UP, POLE_L_UP, w_hip, w_sprint, w_aim, w_air, w_low,
                           upper_pose, upper_pose_reload, _reload_left_wrist, clip_U_RIFLE_RELOAD)

OPEN_CURLS = {"thumb": (0.10, 0.12, 0.08), "index": (0.15, 0.18, 0.10),
              "middle": (0.20, 0.25, 0.12), "ring": (0.22, 0.26, 0.14), "pinky": (0.24, 0.28, 0.15)}

# travel directions in armature space (forward = -Y, left = +X)
DIRS = {
    "F": Vector((0.0, -1.0)), "FL": Vector((0.70711, -0.70711)), "FR": Vector((-0.70711, -0.70711)),
    "L": Vector((1.0, 0.0)), "R": Vector((-1.0, 0.0)),
    "B": Vector((0.0, 1.0)), "BL": Vector((0.70711, 0.70711)), "BR": Vector((-0.70711, 0.70711)),
}


def _map_foot(local, d):
    """Maps a foot-cycle point (x = body lateral, y = along travel) into armature space."""
    return Vector((local.x - local.y * d.x, -local.y * d.y, local.z))


# ================================================================== L clips (batch 2)
def _gait_dir_clip(rig, N, cyc, d, poff_fn, pq_fn, spine_fn, neck_fn, head_fn, arm_fn):
    poses = []
    for f in range(N + 1):
        t = (f % N) / float(N) if f == N else f / float(N)
        ph = TAU * t
        st = stand_params()
        st["poff"] = poff_fn(t, ph)
        st["pq"] = pq_fn(t, ph)
        st["spine"] = spine_fn(t, ph)
        st["neck"], st["head"] = neck_fn(t, ph), head_fn(t, ph)
        a, fq = cyc.sample(t + 0.5, -1.0)
        b_, fq2 = cyc.sample(t, 1.0)
        st["legs"]["l"] = [_map_foot(b_, d), fq2, Vector((0.16, -1.0, 0.0))]
        st["legs"]["r"] = [_map_foot(a, d), fq, Vector((-0.16, -1.0, 0.0))]
        al, ar = arm_fn(t, ph)
        st["arms"]["l"] = al
        st["arms"]["r"] = ar
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def _walk_dir(rig, d):
    N = 22
    fw = -d.y
    cyc = FootCycle(N / 30.0, 4.2, stance=0.26, hs=0.04, to=0.12, theta_hs=-0.16, theta_to=0.60,
                    toe=0.185, heel=0.05, lift=0.16, x=0.110, y_center=0.05)

    def poff(t, ph):
        return Vector((0.016 * math.sin(ph - 0.10), -0.010,
                       -0.065 + 0.050 * math.cos(2 * (ph - TAU * 0.40))))

    def pq(t, ph):
        c = math.cos(ph)
        return euler(0.075, -0.100 * c * fw, -0.045 * math.sin(ph - 0.10) * abs(fw) + 0.030 * d.x)

    def spine(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        return [euler(0.045, 0.045 * c * fw, 0.012 * s), euler(0.035, 0.065 * c * fw, 0.012 * s),
                euler(0.025, 0.050 * c * fw, 0.010 * s)]

    def neck(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        return euler(-0.075, -0.032 * c * fw, -0.012 * s)

    def head(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        return euler(-0.070, -0.028 * c * fw, -0.016 * s)

    def arms(t, ph):
        c = math.cos(ph)
        return [0.10 + 0.52 * c, 0.38, 0.95, 0.0], [0.10 - 0.52 * c, 0.38, 0.95, 0.0]

    return _gait_dir_clip(rig, N, cyc, d, poff, pq, spine, neck, head, arms)


def _sprint_dir(rig, d):
    """Diagonal run (FL / FR): same stride as L_SPRINT_F (see hz_anim_clips.py) with
    the foot path turned to the travel direction, the torso rolled into the travel
    side and the hips rotated so the runner leans and cuts instead of shuffling."""
    N = 18
    fw = -d.y
    lat = d.x
    cyc = FootCycle(N / 30.0, 6.2, stance=0.25, hs=0.045, to=0.12, theta_hs=-0.14, theta_to=0.60,
                    toe=0.19, heel=0.05, lift=0.15, lift_pow=1.3, x=0.095, y_center=0.048)

    def poff(t, ph):
        return Vector((0.010 * math.sin(ph - 0.10) + 0.012 * lat, -0.012,
                       -0.044 + 0.024 * math.cos(2 * (ph - TAU * 0.375))))

    def pq(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        return euler(0.150 + 0.012 * math.cos(2 * ph), -0.135 * c * fw, -0.040 * s * abs(fw) + 0.10 * lat)

    def spine(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        return [euler(0.092 + 0.006 * math.cos(2 * ph), 0.088 * c * fw, 0.016 * s + 0.055 * lat),
                euler(0.068, 0.075 * c * fw, 0.014 * s + 0.040 * lat),
                euler(0.048, 0.056 * c * fw, 0.012 * s + 0.025 * lat)]

    def neck(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        return euler(-0.110, -0.115 * c * fw, -0.012 * s - 0.045 * lat)

    def head(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        return euler(-0.115, -0.108 * c * fw, -0.016 * s - 0.050 * lat)

    def arms(t, ph):
        c = math.cos(ph)
        return [0.30 + 0.90 * c, 0.42, 1.45, 0.0], [0.30 - 0.90 * c, 0.42, 1.45, 0.0]

    return _gait_dir_clip(rig, N, cyc, d, poff, pq, spine, neck, head, arms)


def _crouch_dir(rig, d):
    N = 20
    fw = -d.y
    cyc = FootCycle(N / 30.0, 2.2, stance=0.64, hs=0.07, to=0.17, theta_hs=-0.10, theta_to=0.30,
                    toe=0.165, heel=0.05, lift=0.050, x=AX, y_center=-0.02)
    base = crouch_params()
    poses = []
    for f in range(N + 1):
        t = (f % N) / float(N) if f == N else f / float(N)
        ph = TAU * t
        st = copy_params(base)
        st["poff"] = Vector((0.026 * math.sin(ph - 0.10), 0.070,
                             -0.436 - 0.016 + 0.016 * math.cos(2 * (ph - TAU * 0.32))))
        c, s = math.cos(ph), math.sin(ph - 0.10)
        st["pq"] = euler(0.18, -0.050 * c * fw, -0.032 * s * abs(fw) + 0.020 * d.x)
        st["spine"] = [euler(0.22, 0.022 * c * fw, 0.012 * s), euler(0.15, 0.032 * c * fw, 0.012 * s),
                       euler(0.11, 0.028 * c * fw, 0.010 * s)]
        st["neck"] = euler(-0.22, -0.042 * c * fw, -0.010 * s)
        st["head"] = euler(-0.26, -0.040 * c * fw, -0.014 * s)
        a, fq = cyc.sample(t + 0.5, -1.0)
        b_, fq2 = cyc.sample(t, 1.0)
        st["legs"]["l"] = [_map_foot(b_, d), fq2, Vector((0.32, -1.0, 0.0))]
        st["legs"]["r"] = [_map_foot(a, d), fq, Vector((-0.32, -1.0, 0.0))]
        st["arms"]["l"] = [-0.42 + 0.16 * c, 0.40, 0.95, 0.0]
        st["arms"]["r"] = [-0.42 - 0.16 * c, 0.40, 0.95, 0.0]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_L_LAND_HARD(rig):
    """0.67 s landing from > 2.5 m: deep absorb with one knee, slow recovery."""
    N = 20
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        z = keys(t, [(0.0, 0.060), (0.14, -0.020), (0.40, -0.360), (0.62, -0.270), (1.0, -0.008)])
        y = keys(t, [(0.0, 0.0), (0.14, 0.03), (0.40, 0.11), (0.62, 0.08), (1.0, 0.0)])
        st["poff"] = Vector((0.0, y, z))
        pitch = keys(t, [(0.0, 0.08), (0.14, 0.14), (0.40, 0.42), (0.62, 0.30), (1.0, 0.02)])
        st["pq"] = euler(pitch, 0.0, 0.0)
        lean = keys(t, [(0.0, 0.08), (0.14, 0.14), (0.40, 0.52), (0.62, 0.34), (1.0, 0.022)])
        st["spine"] = [euler(lean * 0.42, 0.0, 0.0), euler(lean * 0.33, 0.0, 0.0), euler(lean * 0.25, 0.0, 0.0)]
        st["neck"] = euler(-lean * 0.48, 0.0, 0.0)
        st["head"] = euler(-lean * 0.46, 0.0, 0.0)
        az = keys(t, [(0.0, 0.125), (0.10, 0.100), (0.20, AZ), (1.0, AZ)])
        ap = keys(t, [(0.0, 0.34), (0.20, 0.05), (0.40, 0.0), (1.0, 0.0)])
        ax_ = keys(t, [(0.0, 0.155), (0.20, AX), (1.0, AX)])
        st["legs"]["l"] = [Vector((ax_, AY, az)), qx(ap), Vector((0.22, -1.0, 0.0))]
        st["legs"]["r"] = [Vector((-ax_, AY, az)), qx(ap), Vector((-0.22, -1.0, 0.0))]
        arm_p = keys(t, [(0.0, -0.78), (0.40, -0.95), (0.7, -0.35), (1.0, 0.0)])
        arm_e = keys(t, [(0.0, 0.85), (0.40, 1.10), (1.0, 0.20)])
        arm_t = keys(t, [(0.0, 0.22), (0.40, 0.30), (1.0, 0.36)])
        st["arms"]["l"] = [arm_p, arm_t, arm_e, 0.05]
        st["arms"]["r"] = [arm_p * 0.95, arm_t, arm_e, 0.05]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


# ================================================================== U clips (batch 2) - 5 classes
# Batch 3: IDLE / MOVE / AIR carry is now a combat-ready pose (lower chest, barrel
# along the look line) instead of the low hip carry. The hip value is
# (pos x, y, z, fwd x, y, z) in rig space (character faces -Y): the old carry
# pointed 18.6 deg down and 18.4 deg left, so the visible muzzle sat ~30 deg off
# the shot line on every third-person shot while moving.
UCLASS = {
    "RIFLE": dict(along=0.235, up=0.04, raise_n=12,
                  hip=(-0.095, -0.130, 1.205, 0.03, -0.997, -0.08),
                  sprint=(-0.100, -0.140, 1.160, 0.85, -0.25, 0.45),
                  aim=(-0.055, -0.105, 1.325, 0.0, -1.0, 0.0),
                  air=(-0.100, -0.130, 1.190, 0.06, -0.99, -0.10),
                  low=(-0.100, -0.100, 1.130, 0.20, -0.75, -0.63)),
    "SHOTGUN": dict(along=0.30, up=0.04, raise_n=12,
                    hip=(-0.095, -0.130, 1.200, 0.03, -0.997, -0.08),
                    sprint=(-0.100, -0.140, 1.155, 0.82, -0.28, 0.42),
                    aim=(-0.055, -0.110, 1.315, 0.0, -1.0, 0.0),
                    air=(-0.100, -0.130, 1.185, 0.06, -0.99, -0.10),
                    low=(-0.100, -0.100, 1.125, 0.20, -0.75, -0.63)),
    "BOLT": dict(along=0.25, up=0.04, raise_n=18,
                 hip=(-0.095, -0.130, 1.205, 0.03, -0.997, -0.08),
                 sprint=(-0.100, -0.140, 1.155, 0.80, -0.30, 0.40),
                 aim=(-0.055, -0.100, 1.330, 0.0, -1.0, 0.0),
                 air=(-0.100, -0.130, 1.190, 0.06, -0.99, -0.10),
                 low=(-0.100, -0.100, 1.130, 0.20, -0.75, -0.63)),
    "LEVER": dict(along=0.24, up=0.04, raise_n=16,
                  hip=(-0.095, -0.130, 1.200, 0.03, -0.997, -0.08),
                  sprint=(-0.100, -0.140, 1.155, 0.82, -0.28, 0.42),
                  aim=(-0.055, -0.100, 1.325, 0.0, -1.0, 0.0),
                  air=(-0.100, -0.130, 1.190, 0.06, -0.99, -0.10),
                  low=(-0.100, -0.100, 1.130, 0.20, -0.75, -0.63)),
    "PISTOL": dict(along=0.0, up=0.04, raise_n=9,
                   hip=(-0.110, -0.180, 1.195, 0.03, -0.997, -0.07),
                   sprint=(-0.110, -0.170, 1.160, 0.35, -0.55, 0.75),
                   aim=(-0.055, -0.185, 1.335, 0.0, -1.0, 0.0),
                   air=(-0.110, -0.170, 1.150, 0.08, -0.95, -0.12),
                   low=(-0.115, -0.160, 1.060, 0.18, -0.85, -0.50)),
}


def wf(cls, key):
    v = UCLASS[cls][key]
    return Weapon((v[0], v[1], v[2]), (v[3], v[4], v[5]))


def hand_at(rig, W, side, right, along, up):
    """Wrist target + world hand delta for one hand placed on the weapon frame."""
    Fw = GRIP_L if side == "l" else GRIP_R
    G = (W.rot @ Fw @ rig.hand_frame[side].transposed()).to_quaternion()
    wrist = W.point(right, along, up) - G @ rig.palm_dir[side]
    return wrist, G


def upper_pose_hands(rig, W, along=0.235, up=0.04, right_pos=None, right_q=None, left_pos=None, left_q=None,
                     curls_r=None, curls_l=None, cl_l=None, cl_r=None, neck=None, head=None,
                     pole_r=POLE_R_HIP, pole_l=POLE_L_HIP):
    p = rig.new_pose()
    p.D["clavicle_l"] = (cl_l if cl_l is not None else qz(-0.05)).copy()
    p.D["clavicle_r"] = (cl_r if cl_r is not None else qz(0.04)).copy()
    p.D["neck_01"] = (neck if neck is not None else Quaternion()).copy()
    p.D["head"] = (head if head is not None else Quaternion()).copy()
    p.refresh()
    t = weapon_hands(rig, W, along_l=along, up_l=up)
    rp = right_pos if right_pos is not None else t["r"][0]
    rq = right_q if right_q is not None else t["r"][1]
    lp = left_pos if left_pos is not None else t["l"][0]
    lq = left_q if left_q is not None else t["l"][1]
    p.arm("r", rp, rq, pole_r)
    p.arm("l", lp, lq, pole_l)
    p.fingers("r", curls_r or CURLS_R_GRIP)
    p.fingers("l", curls_l or CURLS_L_GRIP)
    return p


def _class_loop_fn(cls, kind):
    c = UCLASS[cls]

    def fn(rig):
        poses = []
        if kind == "IDLE":
            # Stage 1 (realism pass): same alert-ready idle as the rifle class
            # (chest breath, slight cant, shoulders square, chin tucked).
            for f in range(91):
                ph = TAU * f / 90.0
                br = math.sin(ph)
                breath = math.sin(2 * ph)
                sway = math.sin(ph + 0.5)
                W = wf(cls, "hip").tilted(dpitch=0.005 * br, dyaw=0.006 * math.sin(ph + 0.8),
                                          droll=0.004 * br,
                                          shift=Vector((0.002 * sway, 0.0, 0.003 * br)))
                # Pass 2: head held up on the sector + slow left-right scan.
                scan = math.sin(ph - 0.25)
                poses.append(upper_pose(rig, W, along=c["along"], up=c["up"],
                                        cl_l=qz(-0.055), cl_r=qz(0.045),
                                        neck=euler(-0.034 + 0.010 * breath, 0.030 * scan, -0.004 * sway),
                                        head=euler(-0.030 + 0.008 * breath, 0.085 * scan, -0.006 * sway)))
        elif kind == "MOVE":
            N = 24
            for f in range(N + 1):
                ph = TAU * (f % N) / float(N)
                W = wf(cls, "hip").tilted(dpitch=0.020 * math.cos(2 * (ph - TAU * 0.30)), dyaw=0.014 * math.cos(ph),
                                          droll=0.018 * math.cos(ph - 0.1),
                                          shift=Vector((0.013 * math.sin(ph - 0.10), 0.0,
                                                        -0.007 + 0.010 * math.cos(2 * (ph - TAU * 0.30)))))
                poses.append(upper_pose(rig, W, along=c["along"], up=c["up"],
                                        neck=euler(0.0, -0.020 * math.cos(ph), 0.0),
                                        head=euler(0.0, -0.024 * math.cos(ph), 0.0)))
        elif kind == "SPRINT":
            N = 18
            for f in range(N + 1):
                ph = TAU * (f % N) / float(N)
                W = wf(cls, "sprint").tilted(dpitch=0.022 * math.cos(2 * (ph - TAU * 0.41)), dyaw=0.020 * math.cos(ph),
                                             droll=0.028 * math.cos(ph - 0.1),
                                             shift=Vector((0.005 * math.sin(ph - 0.1), 0.0,
                                                           0.009 * math.cos(2 * (ph - TAU * 0.41)))))
                poses.append(upper_pose(rig, W, along=c["along"], up=c["up"], cl_l=qz(-0.09), cl_r=qz(0.07),
                                        neck=euler(-0.02, -0.030 * math.cos(ph), 0.0),
                                        head=euler(-0.02, -0.034 * math.cos(ph), 0.0),
                                        pole_r=POLE_R_UP, pole_l=POLE_L_UP))
        elif kind == "AIM":
            for f in range(91):
                ph = TAU * f / 90.0
                br = math.sin(ph)
                W = wf(cls, "aim").tilted(dpitch=0.004 * br, dyaw=0.003 * math.sin(ph + 0.8), droll=0.03,
                                          shift=Vector((0.0, 0.0, 0.0015 * br)))
                poses.append(upper_pose(rig, W, along=c["along"], up=c["up"], cl_l=qz(-0.12), cl_r=qz(0.10),
                                        neck=euler(0.075 + 0.008 * br, -0.10, 0.02),
                                        head=euler(0.055 + 0.008 * br, -0.09, 0.06),
                                        pole_r=POLE_R_AIM, pole_l=POLE_L_AIM))
        elif kind == "AIR":
            N = 18
            for f in range(N + 1):
                ph = TAU * (f % N) / float(N)
                W = wf(cls, "air").tilted(dpitch=0.040 * math.sin(ph), dyaw=0.030 * math.sin(ph + 0.6),
                                          droll=0.03 * math.sin(ph + 1.2),
                                          shift=Vector((0.004 * math.sin(ph + 0.4), 0.0, 0.008 * math.sin(ph))))
                poses.append(upper_pose(rig, W, along=c["along"], up=c["up"], cl_l=qz(-0.08), cl_r=qz(0.06),
                                        neck=euler(0.02, 0.0, 0.0), head=euler(-0.06, 0.0, 0.0),
                                        pole_r=POLE_R_UP, pole_l=POLE_L_UP))
        elif kind == "RAISE":
            N = c["raise_n"]
            a, b = wf(cls, "low"), wf(cls, "hip")
            for f in range(N + 1):
                t = f / float(N) if f < N else 1.0
                k = ease_out(t)
                over = 0.035 * math.sin(math.pi * (t - 0.55) / 0.45) if t > 0.55 else 0.0
                W = Weapon.blend(a, b, clamp01(k)).tilted(dpitch=over, shift=Vector((0.0, 0.0, over * 0.4)))
                poses.append(upper_pose(rig, W, along=c["along"], up=c["up"],
                                        neck=euler(lerp(0.05, 0.0, k), 0.0, 0.0), head=euler(lerp(0.03, 0.0, k), 0.0, 0.0)))
        return poses
    return fn


# ------------------------------------------------------------------ weapon cycles (upper body)
def clip_U_BOLT_CYCLE(rig):
    """0.80 s bolt cycle: right hand leaves the grip, lifts the bolt handle, pulls
    it back, pushes forward, closes and returns to the grip. Left hand supports."""
    N = 24
    poses = []
    c = UCLASS["BOLT"]
    for f in range(N + 1):
        t = f / float(N)
        W = wf("BOLT", "aim").tilted(dpitch=keys(t, [(0.0, 0.0), (0.20, -0.03), (0.50, -0.05), (0.80, -0.02), (1.0, 0.0)]),
                                     dyaw=keys(t, [(0.0, 0.0), (0.5, 0.05), (1.0, 0.0)]))
        t_h = weapon_hands(rig, W, along_l=c["along"], up_l=c["up"])
        grip_w, grip_q = t_h["r"]
        up_bolt = W.point(0.045, -0.02, 0.060)
        back_bolt = W.point(0.045, -0.110, 0.050)
        rp = keys(t, [(0.0, grip_w), (0.10, grip_w + Vector((0.0, 0.0, 0.02))), (0.22, up_bolt), (0.34, up_bolt),
                      (0.52, back_bolt), (0.68, up_bolt), (0.82, up_bolt), (1.0, grip_w)])
        cr = OPEN_CURLS if 0.14 < t < 0.84 else CURLS_R_GRIP
        poses.append(upper_pose_hands(rig, W, along=c["along"], up=c["up"], right_pos=rp, right_q=grip_q,
                                      curls_r=cr, cl_l=qz(-0.12), cl_r=qz(0.10),
                                      neck=euler(0.06, -0.06, 0.0), head=euler(0.05, -0.06, 0.03),
                                      pole_r=POLE_R_AIM, pole_l=POLE_L_AIM))
    return poses


def clip_U_LEVER_CYCLE(rig):
    """0.60 s lever cycle: right hand drops the lever loop down/back, then up."""
    N = 18
    poses = []
    c = UCLASS["LEVER"]
    for f in range(N + 1):
        t = f / float(N)
        W = wf("LEVER", "aim").tilted(dpitch=keys(t, [(0.0, 0.0), (0.25, -0.04), (0.60, -0.02), (1.0, 0.0)]))
        t_h = weapon_hands(rig, W, along_l=c["along"], up_l=c["up"])
        grip_w, grip_q = t_h["r"]
        loop = W.point(0.0, -0.050, -0.075)
        loop_down = W.point(0.0, -0.095, -0.140)
        rp = keys(t, [(0.0, grip_w), (0.14, loop), (0.36, loop), (0.54, loop_down), (0.76, loop),
                      (0.88, loop + Vector((0.0, 0.0, 0.02))), (1.0, grip_w)])
        cr = OPEN_CURLS if 0.16 < t < 0.84 else CURLS_R_GRIP
        poses.append(upper_pose_hands(rig, W, along=c["along"], up=c["up"], right_pos=rp, right_q=grip_q,
                                      curls_r=cr, cl_l=qz(-0.12), cl_r=qz(0.10),
                                      neck=euler(0.06, -0.08, 0.0), head=euler(0.05, -0.08, 0.03),
                                      pole_r=POLE_R_AIM, pole_l=POLE_L_AIM))
    return poses


def clip_U_SHOTGUN_PUMP(rig):
    """0.53 s pump: left hand pulls the fore-end back, pushes it forward, seats it."""
    N = 16
    poses = []
    c = UCLASS["SHOTGUN"]
    for f in range(N + 1):
        t = f / float(N)
        W = wf("SHOTGUN", "hip").tilted(dpitch=keys(t, [(0.0, 0.0), (0.30, -0.05), (0.55, 0.02), (0.80, 0.0), (1.0, 0.0)]),
                                        dyaw=keys(t, [(0.0, 0.0), (0.35, -0.05), (0.70, -0.02), (1.0, 0.0)]))
        t_h = weapon_hands(rig, W, along_l=c["along"], up_l=c["up"])
        grip_w, grip_q = t_h["r"]
        along = keys(t, [(0.0, 0.30), (0.14, 0.30), (0.44, 0.16), (0.52, 0.16), (0.84, 0.30), (1.0, 0.30)])
        lw, lq = hand_at(rig, W, "l", 0.0, along, 0.04)
        poses.append(upper_pose_hands(rig, W, along=c["along"], up=c["up"], right_pos=grip_w, right_q=grip_q,
                                      left_pos=lw, left_q=lq, curls_l=CURLS_L_GRIP,
                                      neck=euler(0.0, -0.04, 0.0), head=euler(0.0, -0.04, 0.0)))
    return poses


# ------------------------------------------------------------------ reloads (batch 2)
def clip_U_m700_RELOAD(rig):
    return clip_U_RIFLE_RELOAD(rig, 90, False)


def clip_U_lever_RELOAD(rig):
    """3.50 s: three rounds fed one by one from the belt into the top port."""
    N = 105
    c = UCLASS["LEVER"]
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        W = wf("LEVER", "hip").tilted(dpitch=keys(t, [(0.0, 0.0), (0.15, 0.14), (0.85, 0.12), (1.0, 0.0)]),
                                       dyaw=keys(t, [(0.0, 0.0), (0.20, -0.16), (0.80, -0.14), (1.0, 0.0)]),
                                       droll=0.03 * math.sin(math.pi * t),
                                       shift=Vector((0.0, 0.0, keys(t, [(0.0, 0.0), (0.3, 0.02), (0.8, 0.015), (1.0, 0.0)]))))
        t_h = weapon_hands(rig, W, along_l=c["along"], up_l=c["up"])
        grip_w, grip_q = t_h["r"]
        hg, _ = hand_at(rig, W, "l", 0.0, c["along"], c["up"])
        port, _ = hand_at(rig, W, "l", 0.0, -0.02, 0.085)
        pouch = Vector((0.19, -0.44, 0.98))
        pts = [(0.0, hg), (0.07, port)]
        for k in range(3):
            b0 = 0.14 + k * 0.27
            pts += [(b0, port + Vector((0.0, 0.0, 0.04))), (b0 + 0.06, pouch), (b0 + 0.14, pouch),
                    (b0 + 0.22, port), (b0 + 0.27, port)]
        pts += [(0.97, port), (1.0, hg)]
        lw = keys(t, pts)
        lq = (W.rot @ GRIP_L @ rig.hand_frame["l"].transposed()).to_quaternion()
        cl = OPEN_CURLS if 0.16 < t < 0.90 else CURLS_L_GRIP
        poses.append(upper_pose_hands(rig, W, along=c["along"], up=c["up"], right_pos=grip_w, right_q=grip_q,
                                      left_pos=lw, left_q=lq, curls_l=cl))
    return poses


def clip_U_m1911_RELOAD(rig):
    """1.50 s pistol reload: mag out, new mag in, slide pulled."""
    N = 45
    c = UCLASS["PISTOL"]
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        W = wf("PISTOL", "hip").tilted(dpitch=keys(t, [(0.0, 0.0), (0.15, 0.12), (0.55, 0.12), (0.80, 0.05), (1.0, 0.0)]),
                                        dyaw=keys(t, [(0.0, 0.0), (0.20, -0.14), (0.60, -0.10), (1.0, 0.0)]))
        t_h = weapon_hands(rig, W, along_l=c["along"], up_l=c["up"])
        grip_w, grip_q = t_h["r"]
        grip_l, _ = hand_at(rig, W, "l", 0.0, 0.0, 0.04)
        mag_l, _ = hand_at(rig, W, "l", -0.01, 0.045, -0.095)
        seat, _ = hand_at(rig, W, "l", 0.0, 0.0, -0.05)
        slide, _ = hand_at(rig, W, "l", 0.0, 0.10, 0.075)
        slide_back, _ = hand_at(rig, W, "l", 0.0, 0.035, 0.075)
        pouch = Vector((0.19, -0.44, 0.98))
        lw = keys(t, [(0.0, grip_l), (0.10, mag_l), (0.24, mag_l), (0.38, pouch), (0.52, pouch),
                      (0.66, mag_l), (0.78, seat), (0.86, slide), (0.93, slide_back), (1.0, grip_l)])
        lq = (W.rot @ GRIP_L @ rig.hand_frame["l"].transposed()).to_quaternion()
        cl = CURLS_L_GRIP if (t < 0.10 or t > 0.95) else OPEN_CURLS
        poses.append(upper_pose_hands(rig, W, along=c["along"], up=c["up"], right_pos=grip_w, right_q=grip_q,
                                      left_pos=lw, left_q=lq, curls_l=cl,
                                      neck=euler(0.10, -0.10, 0.0), head=euler(0.09, -0.09, 0.02)))
    return poses


def _shotgun_tilt(t, N):
    return wf("SHOTGUN", "hip").tilted(dpitch=keys(t, [(0.0, 0.0), (0.20, 0.16), (0.80, 0.14), (1.0, 0.0)]),
                                        dyaw=keys(t, [(0.0, 0.0), (0.25, -0.18), (0.75, -0.14), (1.0, 0.0)]),
                                        droll=keys(t, [(0.0, 0.0), (0.30, 0.20), (0.75, 0.16), (1.0, 0.0)]),
                                        shift=Vector((0.0, 0.0, keys(t, [(0.0, 0.0), (0.3, 0.02), (0.8, 0.015), (1.0, 0.0)]))))


def clip_U_SHOTGUN_RELOAD_START(rig):
    N = 8
    c = UCLASS["SHOTGUN"]
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        W = _shotgun_tilt(t * 0.6, N)
        t_h = weapon_hands(rig, W, along_l=c["along"], up_l=c["up"])
        grip_w, grip_q = t_h["r"]
        port, _ = hand_at(rig, W, "l", 0.0, -0.02, -0.055)
        pump, _ = hand_at(rig, W, "l", 0.0, c["along"], c["up"])
        lw = keys(t, [(0.0, pump), (0.55, port), (1.0, port)])
        lq = (W.rot @ GRIP_L @ rig.hand_frame["l"].transposed()).to_quaternion()
        poses.append(upper_pose_hands(rig, W, along=c["along"], up=c["up"], right_pos=grip_w, right_q=grip_q,
                                      left_pos=lw, left_q=lq,
                                      curls_l=OPEN_CURLS if t > 0.4 else CURLS_L_GRIP))
    return poses


def _shotgun_shell_pose(rig, t):
    c = UCLASS["SHOTGUN"]
    W = _shotgun_tilt(0.6 + 0.4 * t, 15)
    t_h = weapon_hands(rig, W, along_l=c["along"], up_l=c["up"])
    grip_w, grip_q = t_h["r"]
    port, _ = hand_at(rig, W, "l", 0.0, -0.02, -0.055)
    pouch = Vector((0.19, -0.44, 0.98))
    lw = keys(t, [(0.0, port), (0.16, port + Vector((0.0, 0.03, 0.03))), (0.42, pouch), (0.58, pouch),
                  (0.80, port + Vector((0.0, 0.0, 0.02))), (1.0, port)])
    lq = (W.rot @ GRIP_L @ rig.hand_frame["l"].transposed()).to_quaternion()
    cl = OPEN_CURLS if 0.2 < t < 0.86 else CURLS_L_GRIP
    return upper_pose_hands(rig, W, along=c["along"], up=c["up"], right_pos=grip_w, right_q=grip_q,
                            left_pos=lw, left_q=lq, curls_l=cl)


def clip_U_SHOTGUN_RELOAD_SHELL(rig):
    N = 15
    return [_shotgun_shell_pose(rig, (f % N) / float(N) if f == N else f / float(N)) for f in range(N + 1)]


def clip_U_SHOTGUN_RELOAD_END(rig):
    N = 8
    c = UCLASS["SHOTGUN"]
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        W = _shotgun_tilt(1.0, N)
        t_h = weapon_hands(rig, W, along_l=c["along"], up_l=c["up"])
        grip_w, grip_q = t_h["r"]
        port, _ = hand_at(rig, W, "l", 0.0, -0.02, -0.055)
        pump, _ = hand_at(rig, W, "l", 0.0, c["along"], c["up"])
        lw = keys(t, [(0.0, port), (0.45, port + Vector((0.0, 0.03, 0.04))), (1.0, pump)])
        lq = (W.rot @ GRIP_L @ rig.hand_frame["l"].transposed()).to_quaternion()
        poses.append(upper_pose_hands(rig, W, along=c["along"], up=c["up"], right_pos=grip_w, right_q=grip_q,
                                      left_pos=lw, left_q=lq,
                                      curls_l=CURLS_L_GRIP if t > 0.6 else OPEN_CURLS))
    return poses


# ================================================================== F clips (full body, batch 2)
def _f_pose(rig, st, W=None, curls_r=None, curls_l=None, pole_r=POLE_R_HIP, pole_l=POLE_L_HIP,
            hand_r=None, hand_l=None):
    p = apply_lower(rig.new_pose(), st)
    if W is not None:
        t = weapon_hands(rig, W)
        p.arm("r", t["r"][0], t["r"][1], pole_r)
        p.fingers("r", curls_r or CURLS_R_GRIP)
    elif hand_r is not None:
        p.arm("r", hand_r[0], hand_r[1], pole_r)
        p.fingers("r", curls_r or OPEN_CURLS)
    if hand_l is not None:
        p.arm("l", hand_l[0], hand_l[1], pole_l)
        p.fingers("l", curls_l or OPEN_CURLS)
    return p


W_READY_POS = Vector((-0.115, -0.125, 1.075))
W_READY_FWD = Vector((0.30, -0.90, -0.32))


def _melee_pose(rig, t, pos_pts, fwd_pts, yaw_keys, lean_keys, drop_keys, lstep_keys, heel_keys,
                left_balance=True):
    """Knife pose from explicit weapon-frame keys.
    lstep_keys: forward travel (m) of the left (lead) foot; heel_keys: Vector(y, z, pitch)
    added to the right (rear) ankle so the heel lifts and drives during the cut."""
    st = stand_params()
    pv = keys(t, yaw_keys)
    pz = keys(t, lean_keys)
    dz = keys(t, drop_keys)
    ls = keys(t, lstep_keys)
    hr = keys(t, heel_keys)
    st["poff"] = Vector((0.02 * pv, -0.28 * ls, -0.02 - dz + 0.03 * pz))
    st["pq"] = euler(0.04 + 0.24 * pz, pv, 0.0)
    sy = 1.30 * pv
    st["spine"] = [euler(0.06 + 0.38 * pz, sy * 0.40, 0.0), euler(0.04 + 0.26 * pz, sy * 0.34, 0.0),
                   euler(0.03 + 0.16 * pz, sy * 0.26, 0.0)]
    st["neck"] = euler(-0.06 - 0.28 * pz, -sy * 0.45, 0.0)
    st["head"] = euler(-0.05 - 0.26 * pz, -sy * 0.40, 0.0)
    st["legs"]["l"] = [Vector((0.150, AY - ls, AZ)), Quaternion(), Vector((0.20, -1.0, 0.0))]
    st["legs"]["r"] = [Vector((-0.160, AY + 0.10 - 0.30 * ls + hr[0], AZ + hr[1])), qx(hr[2]),
                       Vector((-0.20, -1.0, 0.0))]
    if left_balance:
        st["arms"]["l"] = [keys(t, [(0.0, 0.10), (0.18, -0.50), (0.42, -0.30), (0.70, 0.05), (1.0, 0.10)]), 0.28,
                           keys(t, [(0.0, 0.55), (0.18, 0.80), (0.42, 1.05), (0.70, 0.60), (1.0, 0.55)]), 0.10]
    W = Weapon(keys(t, pos_pts), keys(t, fwd_pts))
    return _f_pose(rig, st, W=W)


def clip_F_MELEE_SLASH_R(rig):
    """0.80 s right-hand knife slash: hand cocked high by the right ear while the
    chest opens, diagonal cut down across the body, lead foot steps in, rear heel
    drives, then back to the low ready frame (matches the U-layer hold)."""
    N = 24
    pos = [(0.0, W_READY_POS), (0.12, Vector((-0.42, 0.06, 1.46))), (0.20, Vector((-0.40, 0.00, 1.54))),
           (0.30, Vector((-0.24, -0.28, 1.50))), (0.40, Vector((-0.06, -0.46, 1.24))),
           (0.50, Vector((0.14, -0.38, 1.02))), (0.66, Vector((0.08, -0.34, 1.00))),
           (0.84, Vector((-0.04, -0.24, 1.06))), (1.0, W_READY_POS)]
    fwd = [(0.0, W_READY_FWD), (0.12, Vector((-0.45, 0.45, 0.77))), (0.20, Vector((-0.20, -0.10, 0.97))),
           (0.30, Vector((0.25, -0.65, 0.72))), (0.40, Vector((0.45, -0.84, -0.30))),
           (0.50, Vector((0.90, -0.38, -0.22))), (0.66, Vector((0.80, -0.55, -0.22))),
           (0.84, Vector((0.45, -0.88, -0.05))), (1.0, W_READY_FWD)]
    yaw = [(0.0, 0.0), (0.12, -0.32), (0.20, -0.30), (0.40, 0.14), (0.50, 0.38), (0.66, 0.28),
           (0.84, 0.08), (1.0, 0.0)]
    lean = [(0.0, 0.0), (0.12, -0.10), (0.20, -0.06), (0.40, 0.34), (0.50, 0.44), (0.66, 0.30),
            (0.84, 0.10), (1.0, 0.0)]
    drop = [(0.0, 0.0), (0.12, 0.02), (0.40, 0.05), (0.50, 0.09), (0.66, 0.07), (1.0, 0.0)]
    lstep = [(0.0, 0.0), (0.20, 0.02), (0.36, 0.24), (0.62, 0.24), (0.90, 0.0), (1.0, 0.0)]
    heel = [(0.0, Vector((0.0, 0.0, 0.0))), (0.26, Vector((0.0, 0.02, 0.15))),
            (0.44, Vector((0.0, 0.06, 0.40))), (0.62, Vector((0.0, 0.05, 0.34))),
            (0.88, Vector((0.0, 0.0, 0.0))), (1.0, Vector((0.0, 0.0, 0.0)))]
    return [_melee_pose(rig, f / float(N), pos, fwd, yaw, lean, drop, lstep, heel) for f in range(N + 1)]


def clip_F_MELEE_SLASH_L(rig):
    """0.80 s backhand slash: the hand crosses to the left shoulder, cuts left to
    right, the chest follows through and the lead foot steps in."""
    N = 24
    pos = [(0.0, W_READY_POS), (0.12, Vector((0.12, -0.14, 1.40))), (0.20, Vector((0.16, -0.20, 1.46))),
           (0.30, Vector((-0.02, -0.40, 1.44))), (0.40, Vector((-0.26, -0.42, 1.22))),
           (0.50, Vector((-0.36, -0.24, 1.06))), (0.66, Vector((-0.32, -0.20, 1.04))),
           (0.84, Vector((-0.20, -0.18, 1.06))), (1.0, W_READY_POS)]
    fwd = [(0.0, W_READY_FWD), (0.12, Vector((0.62, -0.15, 0.77))), (0.20, Vector((0.35, -0.45, 0.82))),
           (0.30, Vector((-0.30, -0.75, 0.60))), (0.40, Vector((-0.60, -0.76, -0.25))),
           (0.50, Vector((-0.92, -0.30, -0.24))), (0.66, Vector((-0.85, -0.48, -0.20))),
           (0.84, Vector((-0.35, -0.90, 0.05))), (1.0, W_READY_FWD)]
    yaw = [(0.0, 0.0), (0.12, 0.30), (0.20, 0.30), (0.40, -0.12), (0.50, -0.34), (0.66, -0.26),
           (0.84, -0.08), (1.0, 0.0)]
    lean = [(0.0, 0.0), (0.12, -0.08), (0.20, -0.04), (0.40, 0.30), (0.50, 0.40), (0.66, 0.28),
            (0.84, 0.10), (1.0, 0.0)]
    drop = [(0.0, 0.0), (0.12, 0.02), (0.40, 0.05), (0.50, 0.08), (0.66, 0.06), (1.0, 0.0)]
    lstep = [(0.0, 0.0), (0.20, 0.02), (0.36, 0.22), (0.62, 0.22), (0.90, 0.0), (1.0, 0.0)]
    heel = [(0.0, Vector((0.0, 0.0, 0.0))), (0.26, Vector((0.0, 0.02, 0.15))),
            (0.44, Vector((0.0, 0.055, 0.36))), (0.62, Vector((0.0, 0.045, 0.30))),
            (0.88, Vector((0.0, 0.0, 0.0))), (1.0, Vector((0.0, 0.0, 0.0)))]
    return [_melee_pose(rig, f / float(N), pos, fwd, yaw, lean, drop, lstep, heel) for f in range(N + 1)]


def clip_F_MELEE_STAB(rig):
    """0.80 s forward knife thrust (played while charging forward): hand chambers
    at the ribs with the blade level, the lead foot lunges, the blade punches
    straight out along the aim, holds, then recovers to the ready frame."""
    N = 24
    pos = [(0.0, W_READY_POS), (0.16, Vector((-0.26, 0.04, 1.16))), (0.24, Vector((-0.26, 0.06, 1.18))),
           (0.38, Vector((-0.10, -0.50, 1.30))), (0.52, Vector((-0.10, -0.52, 1.30))),
           (0.70, Vector((-0.14, -0.20, 1.14))), (0.86, Vector((-0.12, -0.14, 1.09))), (1.0, W_READY_POS)]
    fwd = [(0.0, W_READY_FWD), (0.16, Vector((0.05, -0.90, 0.42))), (0.24, Vector((0.0, -0.98, 0.18))),
           (0.38, Vector((0.0, -1.0, 0.06))), (0.52, Vector((0.0, -1.0, 0.04))),
           (0.70, Vector((0.12, -0.95, 0.10))), (1.0, W_READY_FWD)]
    yaw = [(0.0, 0.0), (0.16, -0.24), (0.26, -0.20), (0.40, 0.26), (0.52, 0.28), (0.72, 0.10), (1.0, 0.0)]
    lean = [(0.0, 0.0), (0.16, -0.08), (0.26, -0.04), (0.40, 0.40), (0.52, 0.42), (0.72, 0.16), (1.0, 0.0)]
    drop = [(0.0, 0.0), (0.16, 0.02), (0.26, 0.02), (0.40, 0.07), (0.52, 0.07), (0.72, 0.03), (1.0, 0.0)]
    lstep = [(0.0, 0.0), (0.24, 0.0), (0.38, 0.30), (0.58, 0.30), (0.88, 0.0), (1.0, 0.0)]
    heel = [(0.0, Vector((0.0, 0.0, 0.0))), (0.26, Vector((0.0, 0.09, 0.48))),
            (0.56, Vector((0.0, 0.09, 0.46))), (0.88, Vector((0.0, 0.0, 0.0))), (1.0, Vector((0.0, 0.0, 0.0)))]
    return [_melee_pose(rig, f / float(N), pos, fwd, yaw, lean, drop, lstep, heel) for f in range(N + 1)]


def _grenade_pose(rig, t, pos_pts, fwd_pts, pitch_keys, poff_keys, yaw_keys, larm_keys, feet_fn):
    st = stand_params()
    pv = keys(t, pitch_keys)
    yw = keys(t, yaw_keys)
    st["poff"] = keys(t, poff_keys)
    st["pq"] = euler(0.03 + pv * 0.35, yw, 0.0)
    st["spine"] = [euler(0.05 + pv * 0.40, yw * 0.45, 0.0), euler(0.035 + pv * 0.30, yw * 0.35, 0.0),
                   euler(0.02 + pv * 0.22, yw * 0.28, 0.0)]
    st["neck"] = euler(-0.05 - pv * 0.30, -yw * 0.45, 0.0)
    st["head"] = euler(-0.04 - pv * 0.26, -yw * 0.40, 0.0)
    lv = keys(t, larm_keys)
    st["arms"]["l"] = [lv[0], lv[1], lv[2], lv[3]]
    feet_fn(t, st)
    W = Weapon(keys(t, pos_pts), keys(t, fwd_pts))
    return _f_pose(rig, st, W=W)


def _over_feet(t, st):
    """Staggered throwing stance: left foot leads, right foot back; the right heel
    lifts and pushes off through the throw while the left foot takes the weight."""
    h = keys(t, [(0.0, 0.0), (0.18, 0.0), (0.30, 0.45), (0.44, 0.40), (0.62, 0.0), (1.0, 0.0)])
    ly = keys(t, [(0.0, -0.02), (0.26, -0.02), (0.34, -0.16), (0.50, -0.18), (0.62, -0.14),
                  (0.86, -0.02), (1.0, -0.02)])
    ry = keys(t, [(0.0, 0.02), (0.20, 0.13), (0.32, 0.10), (0.50, 0.03), (0.62, 0.02), (0.86, 0.02), (1.0, 0.02)])
    st["legs"]["l"] = [Vector((0.150, AY + ly, AZ)), Quaternion(), Vector((0.22, -1.0, 0.0))]
    st["legs"]["r"] = [Vector((-0.165, AY + ry, AZ + 0.165 * h)), qx(h * 0.85), Vector((-0.22, -1.0, 0.0))]


def _under_feet(t, st):
    """Right foot steps in for the toss; the left heel lifts a little as the hips
    dip and the arm swings through."""
    step = keys(t, [(0.0, 0.0), (0.06, 0.0), (0.30, 0.20), (0.60, 0.20), (0.88, 0.0), (1.0, 0.0)])
    lift = keys(t, [(0.0, 0.0), (0.08, 0.0), (0.19, 0.13), (0.30, 0.0), (1.0, 0.0)])
    h = keys(t, [(0.0, 0.0), (0.24, 0.0), (0.36, 0.30), (0.56, 0.0), (1.0, 0.0)])
    # the toe pitch follows the lift, so the ball of the foot stays on the floor
    st["legs"]["r"] = [Vector((-0.155, AY + 0.02 - step, AZ + lift)), qx(0.35 * clamp01(lift / 0.13) if lift > 0.005 else 0.0),
                       Vector((-0.20, -1.0, 0.0))]
    st["legs"]["l"] = [Vector((0.150, AY + 0.10, AZ + 0.165 * h)), qx(h * 0.85), Vector((0.20, -1.0, 0.0))]


def clip_F_GRENADE_OVER(rig):
    """0.67 s overhand throw: the grenade is cocked behind the head while the
    weight shifts to the back foot, the hips and chest turn, the arm whips over
    and the right heel drives into the throw. Release at t ~ 0.30 (frame 6)."""
    N = 20
    pos = [(0.0, W_READY_POS), (0.16, Vector((-0.38, 0.14, 1.54))), (0.24, Vector((-0.40, 0.18, 1.62))),
           (0.30, Vector((-0.20, -0.38, 1.66))), (0.42, Vector((-0.16, -0.52, 1.28))),
           (0.58, Vector((-0.20, -0.32, 1.06))), (0.80, Vector((-0.16, -0.20, 1.06))), (1.0, W_READY_POS)]
    fwd = [(0.0, W_READY_FWD), (0.16, Vector((0.05, 0.55, 0.83))), (0.24, Vector((0.0, 0.70, 0.70))),
           (0.30, Vector((0.0, -0.95, 0.30))), (0.42, Vector((0.0, -0.70, -0.70))),
           (0.58, Vector((0.0, -0.85, -0.45))), (0.80, Vector((0.20, -0.90, -0.30))), (1.0, W_READY_FWD)]
    pitch = [(0.0, 0.0), (0.16, -0.28), (0.24, -0.34), (0.30, 0.10), (0.42, 0.55), (0.58, 0.30), (1.0, 0.0)]
    poff = [(0.0, Vector((0.0, 0.0, -0.01))), (0.20, Vector((0.0, 0.05, 0.0))),
            (0.30, Vector((0.0, -0.06, -0.02))), (0.42, Vector((0.0, -0.10, -0.06))),
            (0.62, Vector((0.0, -0.04, -0.03))), (1.0, Vector((0.0, 0.0, -0.01)))]
    yaw = [(0.0, 0.0), (0.16, -0.34), (0.24, -0.38), (0.30, 0.06), (0.42, 0.36), (0.58, 0.24), (1.0, 0.0)]
    larm = [(0.0, Vector((-0.30, 0.36, 0.95, 0.0))), (0.16, Vector((-0.62, 0.26, 0.65, 0.06))),
            (0.24, Vector((-0.68, 0.24, 0.60, 0.08))), (0.32, Vector((-0.20, 0.30, 0.80, 0.05))),
            (0.44, Vector((0.18, 0.36, 1.05, 0.04))), (0.62, Vector((0.05, 0.36, 0.90, 0.0))),
            (1.0, Vector((-0.30, 0.36, 0.95, 0.0)))]
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        p = _grenade_pose(rig, t, pos, fwd, pitch, poff, yaw, larm, _over_feet)
        if t > 0.31:
            p.fingers("r", OPEN_CURLS)
        poses.append(p)
    return poses


def clip_F_GRENADE_UNDER(rig):
    """0.67 s underhand toss (steep downward view): the right foot steps in, the
    hips dip and the arm swings low and forward, the wrist flips the grenade up
    and out. Release at t ~ 0.32 (frame 6-7)."""
    N = 20
    pos = [(0.0, W_READY_POS), (0.16, Vector((-0.26, 0.10, 0.90))), (0.26, Vector((-0.24, 0.12, 0.84))),
           (0.32, Vector((-0.14, -0.42, 0.90))), (0.44, Vector((-0.12, -0.50, 1.26))),
           (0.60, Vector((-0.18, -0.34, 1.16))), (0.82, Vector((-0.15, -0.20, 1.08))), (1.0, W_READY_POS)]
    fwd = [(0.0, W_READY_FWD), (0.16, Vector((0.0, -0.45, -0.88))), (0.26, Vector((0.0, -0.58, -0.80))),
           (0.32, Vector((0.0, -0.98, 0.15))), (0.44, Vector((0.0, -0.90, 0.42))),
           (0.60, Vector((0.0, -0.90, -0.05))), (0.82, Vector((0.15, -0.92, -0.25))), (1.0, W_READY_FWD)]
    pitch = [(0.0, 0.0), (0.16, 0.55), (0.26, 0.70), (0.32, 0.45), (0.44, 0.12), (0.60, 0.05), (1.0, 0.0)]
    poff = [(0.0, Vector((0.0, 0.0, -0.01))), (0.16, Vector((0.0, 0.04, -0.14))),
            (0.26, Vector((0.0, 0.06, -0.22))), (0.32, Vector((0.0, -0.03, -0.20))),
            (0.44, Vector((0.0, -0.05, -0.10))), (0.60, Vector((0.0, -0.02, -0.04))),
            (1.0, Vector((0.0, 0.0, -0.01)))]
    yaw = [(0.0, 0.0), (0.16, 0.16), (0.26, 0.18), (0.32, -0.08), (0.44, -0.16), (0.60, -0.06), (1.0, 0.0)]
    larm = [(0.0, Vector((-0.30, 0.36, 0.95, 0.0))), (0.16, Vector((-0.48, 0.30, 0.80, 0.06))),
            (0.26, Vector((-0.52, 0.28, 0.78, 0.08))), (0.32, Vector((-0.34, 0.30, 0.90, 0.05))),
            (0.44, Vector((-0.40, 0.32, 0.95, 0.04))), (1.0, Vector((-0.30, 0.36, 0.95, 0.0)))]
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        p = _grenade_pose(rig, t, pos, fwd, pitch, poff, yaw, larm, _under_feet)
        if t > 0.33:
            p.fingers("r", OPEN_CURLS)
        poses.append(p)
    return poses


def _death_clip(rig, kind):
    """Authored collapse. All three end lying on the floor, in place (Root = 0)."""
    N = 40 if kind == "HEAD" else 45
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        if kind == "FRONT":
            z = keys(t, [(0.0, -0.02), (0.12, -0.14), (0.30, -0.32), (0.55, -0.56), (0.75, -0.61), (1.0, -0.61)])
            y = keys(t, [(0.0, 0.0), (0.12, 0.02), (0.30, 0.08), (0.55, 0.14), (1.0, 0.15)])
            pit = keys(t, [(0.0, 0.02), (0.12, 0.20), (0.30, 0.55), (0.55, 1.12), (0.75, 1.40), (1.0, 1.45)])
            st["spine"] = [qx(keys(t, [(0.0, 0.01), (0.30, 0.10), (0.6, 0.06), (1.0, 0.0)])),
                           qx(keys(t, [(0.0, 0.01), (0.30, 0.06), (0.6, 0.03), (1.0, 0.0)])), qx(0.0)]
            st["neck"] = qx(keys(t, [(0.0, 0.0), (0.4, -0.25), (0.75, -0.42), (1.0, -0.30)]))
            st["head"] = qx(keys(t, [(0.0, 0.0), (0.4, -0.20), (0.75, -0.35), (1.0, -0.28)]))
            st["poff"] = Vector((0.0, y, z))
            st["pq"] = euler(pit, 0.0, 0.0)
            for s, sg in (("l", 1.0), ("r", -1.0)):
                ay = keys(t, [(0.0, -0.002), (0.30, 0.18), (0.55, 0.62), (0.75, 0.94), (1.0, 1.00)])
                az = keys(t, [(0.0, AZ), (0.30, 0.14), (0.55, 0.13), (1.0, 0.12)])
                ax = keys(t, [(0.0, AX), (0.30, 0.17), (1.0, 0.17)])
                fq = qx(keys(t, [(0.0, 0.0), (0.30, 0.12), (0.55, 0.25), (1.0, 0.20)]))
                st["legs"][s] = [Vector((sg * ax, ay, az)), fq, Vector((sg * 0.35, 0.0, 0.0))]
                hx = keys(t, [(0.0, sg * 0.42), (0.30, sg * 0.44), (0.60, sg * 0.36), (1.0, sg * 0.32)])
                hz = keys(t, [(0.0, 1.00), (0.30, 0.62), (0.60, 0.16), (1.0, 0.11)])
                hy = keys(t, [(0.0, -0.14), (0.30, -0.42), (0.60, -0.54), (1.0, -0.52)])
                st["_hands"] = st.get("_hands", {})
                st["_hands"][s] = Vector((hx, hy, hz))
        else:
            # BACK or HEAD: fall onto the back
            z = keys(t, [(0.0, -0.02), (0.12, -0.18), (0.30, -0.40), (0.55, -0.64), (0.75, -0.71), (1.0, -0.71)])
            y = keys(t, [(0.0, 0.0), (0.12, -0.02), (0.30, -0.06), (0.55, -0.10), (1.0, -0.12)])
            pit = keys(t, [(0.0, 0.02), (0.12, -0.16), (0.30, -0.50), (0.55, -1.10), (0.75, -1.38), (1.0, -1.42)])
            hp = keys(t, [(0.0, 0.0), (0.08, -0.55), (0.25, -0.30), (0.60, -0.05), (1.0, 0.10)]) if kind == "HEAD" else \
                keys(t, [(0.0, 0.0), (0.25, -0.25), (0.60, -0.10), (1.0, 0.0)])
            st["spine"] = [qx(keys(t, [(0.0, 0.01), (0.30, -0.12), (0.6, -0.06), (1.0, 0.0)])),
                           qx(keys(t, [(0.0, 0.01), (0.30, -0.06), (0.6, -0.03), (1.0, 0.0)])), qx(0.0)]
            st["neck"] = qx(keys(t, [(0.0, 0.0), (0.30, -0.35), (0.60, 0.12), (1.0, 0.15)]) + hp * 0.5)
            st["head"] = qx(keys(t, [(0.0, 0.0), (0.30, -0.25), (0.60, 0.08), (1.0, 0.10)]) + hp * 0.6)
            st["poff"] = Vector((0.0, y, z))
            st["pq"] = euler(pit, 0.0, 0.0)
            for s, sg in (("l", 1.0), ("r", -1.0)):
                ay = keys(t, [(0.0, -0.002), (0.30, -0.28), (0.55, -0.56), (1.0, -0.70)])
                az = keys(t, [(0.0, AZ), (0.30, 0.12), (0.55, 0.10), (1.0, 0.09)])
                ax = keys(t, [(0.0, AX), (0.30, 0.17), (1.0, 0.17)])
                fq = qx(keys(t, [(0.0, 0.0), (0.30, -0.25), (0.70, -0.55), (1.0, -0.55)]))
                st["legs"][s] = [Vector((sg * ax, ay, az)), fq, Vector((sg * 0.28, -0.25, 1.0))]
                hx = keys(t, [(0.0, sg * 0.42), (0.30, sg * 0.48), (0.60, sg * 0.55), (1.0, sg * 0.55)])
                hz = keys(t, [(0.0, 1.00), (0.30, 0.70), (0.60, 0.19), (1.0, 0.15)])
                hy = keys(t, [(0.0, -0.14), (0.30, -0.22), (0.60, -0.10), (1.0, 0.10)])
                st["_hands"] = st.get("_hands", {})
                st["_hands"][s] = Vector((hx, hy, hz))

        p = apply_lower(rig.new_pose(), st)
        hands = st.get("_hands", {})
        for s in "lr":
            if s in hands:
                if kind == "FRONT":
                    hqk = ease(keys(t, [(0.0, 0.0), (0.45, 0.0), (0.75, 1.0), (1.0, 1.0)]))
                    hq = Quaternion().slerp(qx(-1.05), hqk)
                    pole_h = Vector((0.25 if s == "l" else -0.25, 0.0, -1.0))
                else:
                    hq = Quaternion()
                    pole_h = Vector((0.30 if s == "l" else -0.30, -0.2, 1.0))
                p.arm(s, hands[s], hq, pole_h)
                p.fingers(s, {"thumb": (0.20, 0.20, 0.15), "index": (0.30, 0.35, 0.20), "middle": (0.40, 0.50, 0.25),
                              "ring": (0.45, 0.55, 0.30), "pinky": (0.50, 0.60, 0.35)})
        poses.append(p)
    return poses


def clip_F_DEATH_FRONT(rig):
    return _death_clip(rig, "FRONT")


def clip_F_DEATH_BACK(rig):
    return _death_clip(rig, "BACK")


def clip_F_DEATH_HEAD(rig):
    return _death_clip(rig, "HEAD")


def clip_F_SPAWN(rig):
    """1.0 s: rise from the crouch to the standing ready pose."""
    N = 30
    a, b = crouch_params(), stand_params()
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        k = ease(t)
        st = lerp_params(a, b, k)
        st["poff"] = st["poff"] + Vector((0.0, 0.0, -0.06 * math.sin(math.pi * t)))
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


# ================================================================== registry
CLIPS2 = [
    {"name": "L_WALK_FL", "fn": lambda r: _walk_dir(r, DIRS["FL"]), "layer": "L", "loop": True},
    {"name": "L_WALK_FR", "fn": lambda r: _walk_dir(r, DIRS["FR"]), "layer": "L", "loop": True},
    {"name": "L_WALK_L", "fn": lambda r: _walk_dir(r, DIRS["L"]), "layer": "L", "loop": True},
    {"name": "L_WALK_R", "fn": lambda r: _walk_dir(r, DIRS["R"]), "layer": "L", "loop": True},
    {"name": "L_WALK_B", "fn": lambda r: _walk_dir(r, DIRS["B"]), "layer": "L", "loop": True},
    {"name": "L_WALK_BL", "fn": lambda r: _walk_dir(r, DIRS["BL"]), "layer": "L", "loop": True},
    {"name": "L_WALK_BR", "fn": lambda r: _walk_dir(r, DIRS["BR"]), "layer": "L", "loop": True},
    {"name": "L_SPRINT_FL", "fn": lambda r: _sprint_dir(r, DIRS["FL"]), "layer": "L", "loop": True},
    {"name": "L_SPRINT_FR", "fn": lambda r: _sprint_dir(r, DIRS["FR"]), "layer": "L", "loop": True},
    {"name": "L_CROUCH_FL", "fn": lambda r: _crouch_dir(r, DIRS["FL"]), "layer": "L", "loop": True},
    {"name": "L_CROUCH_FR", "fn": lambda r: _crouch_dir(r, DIRS["FR"]), "layer": "L", "loop": True},
    {"name": "L_CROUCH_L", "fn": lambda r: _crouch_dir(r, DIRS["L"]), "layer": "L", "loop": True},
    {"name": "L_CROUCH_R", "fn": lambda r: _crouch_dir(r, DIRS["R"]), "layer": "L", "loop": True},
    {"name": "L_CROUCH_B", "fn": lambda r: _crouch_dir(r, DIRS["B"]), "layer": "L", "loop": True},
    {"name": "L_CROUCH_BL", "fn": lambda r: _crouch_dir(r, DIRS["BL"]), "layer": "L", "loop": True},
    {"name": "L_CROUCH_BR", "fn": lambda r: _crouch_dir(r, DIRS["BR"]), "layer": "L", "loop": True},
    {"name": "L_LAND_HARD", "fn": clip_L_LAND_HARD, "layer": "L", "loop": False},
]

for _cls in ("SHOTGUN", "BOLT", "LEVER", "PISTOL"):
    for _kind in ("IDLE", "MOVE", "SPRINT", "AIM", "AIR"):
        CLIPS2.append({"name": "U_%s_%s" % (_cls, _kind), "fn": _class_loop_fn(_cls, _kind), "layer": "U", "loop": True})
    CLIPS2.append({"name": "U_%s_RAISE" % _cls, "fn": _class_loop_fn(_cls, "RAISE"), "layer": "U", "loop": False})

CLIPS2 += [
    {"name": "U_BOLT_RACK", "fn": clip_U_BOLT_CYCLE, "layer": "U", "loop": False},
    {"name": "U_LEVER_RACK", "fn": clip_U_LEVER_CYCLE, "layer": "U", "loop": False},
    {"name": "U_SHOTGUN_PUMP", "fn": clip_U_SHOTGUN_PUMP, "layer": "U", "loop": False},
    {"name": "U_m700_RELOAD", "fn": clip_U_m700_RELOAD, "layer": "U", "loop": False},
    {"name": "U_lever_RELOAD", "fn": clip_U_lever_RELOAD, "layer": "U", "loop": False},
    {"name": "U_m1911_RELOAD", "fn": clip_U_m1911_RELOAD, "layer": "U", "loop": False},
    {"name": "U_SHOTGUN_RELOAD_START", "fn": clip_U_SHOTGUN_RELOAD_START, "layer": "U", "loop": False},
    {"name": "U_SHOTGUN_RELOAD_SHELL", "fn": clip_U_SHOTGUN_RELOAD_SHELL, "layer": "U", "loop": True},
    {"name": "U_SHOTGUN_RELOAD_END", "fn": clip_U_SHOTGUN_RELOAD_END, "layer": "U", "loop": False},
    {"name": "F_MELEE_SLASH_R", "fn": clip_F_MELEE_SLASH_R, "layer": "F", "loop": False},
    {"name": "F_MELEE_SLASH_L", "fn": clip_F_MELEE_SLASH_L, "layer": "F", "loop": False},
    {"name": "F_MELEE_STAB", "fn": clip_F_MELEE_STAB, "layer": "F", "loop": False},
    {"name": "F_GRENADE_OVER", "fn": clip_F_GRENADE_OVER, "layer": "F", "loop": False},
    {"name": "F_GRENADE_UNDER", "fn": clip_F_GRENADE_UNDER, "layer": "F", "loop": False},
    {"name": "F_DEATH_FRONT", "fn": clip_F_DEATH_FRONT, "layer": "F", "loop": False},
    {"name": "F_DEATH_BACK", "fn": clip_F_DEATH_BACK, "layer": "F", "loop": False},
    {"name": "F_DEATH_HEAD", "fn": clip_F_DEATH_HEAD, "layer": "F", "loop": False},
    {"name": "F_SPAWN", "fn": clip_F_SPAWN, "layer": "F", "loop": False},
]
