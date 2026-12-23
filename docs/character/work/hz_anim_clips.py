"""HOTZONE character animation clips, batch 1 (procedural, IK-solved, 30 fps).

L_* : lower body layer (Root, pelvis, spine_01..03, legs) - shared by all weapons.
U_* : upper body layer per weapon class (clavicles, arms, hands, fingers, neck, head).
F_* : full body (all bones).
Every generator returns a list of Pose objects, one per frame (frame 0..N).
Loops repeat frame 0 at frame N exactly (all curves are periodic in the phase).
"""
import math
from mathutils import Vector, Quaternion
from hz_anim_core import (TAU, qx, qy, qz, euler, clamp01, ease, ease_in, ease_out, lerp, seg, keys,
                          Weapon, weapon_hands, FINGER_NAMES, GRIP_R, GRIP_L)

# rest reference values (armature space, metres)
AZ = 0.07084   # ankle (foot bone head) height when the foot is flat on the floor
AX = 0.17526   # ankle |x|
AY = -0.00167  # ankle y


# ------------------------------------------------------------------ lower-body parameter sets
def stand_params():
    return {
        "poff": Vector((0.0, 0.0, -0.008)),
        "pq": qx(0.02),
        "spine": [qx(0.010), qx(0.008), qx(0.004)],
        "neck": qx(0.0), "head": qx(0.0),
        "legs": {"l": [Vector((AX, AY, AZ)), Quaternion(), Vector((0.18, -1.0, 0.0))],
                 "r": [Vector((-AX, AY, AZ)), Quaternion(), Vector((-0.18, -1.0, 0.0))]},
        "arms": {"l": [0.0, 0.36, 0.20, 0.0], "r": [0.0, 0.36, 0.20, 0.0]},
    }


def crouch_params():
    """Tactical crouch (TC 3-22.9): hips back and down (~35 deg), both knees bent,
    feet flat, weapon in shoulder pocket, elbows rest in front of knees,
    body slightly bent forward. Head centre ~1.05 m."""
    return {
        "poff": Vector((0.0, 0.100, -0.460)),
        "pq": qx(0.20),
        "spine": [qx(0.24), qx(0.17), qx(0.12)],
        "neck": qx(-0.20), "head": qx(-0.24),
        "legs": {"l": [Vector((AX, AY, AZ)), Quaternion(), Vector((0.34, -1.0, 0.0))],
                 "r": [Vector((-AX, AY, AZ)), Quaternion(), Vector((-0.34, -1.0, 0.0))]},
        "arms": {"l": [-0.40, 0.38, 0.95, 0.0], "r": [-0.40, 0.38, 0.95, 0.0]},
    }


def copy_params(p):
    return {
        "poff": p["poff"].copy(), "pq": p["pq"].copy(),
        "spine": [q.copy() for q in p["spine"]], "neck": p["neck"].copy(), "head": p["head"].copy(),
        "legs": {s: [p["legs"][s][0].copy(), p["legs"][s][1].copy(), p["legs"][s][2].copy()] for s in "lr"},
        "arms": {s: list(p["arms"][s]) for s in "lr"},
    }


def lerp_params(a, b, t):
    out = copy_params(a)
    out["poff"] = a["poff"].lerp(b["poff"], t)
    out["pq"] = a["pq"].slerp(b["pq"], t)
    out["spine"] = [a["spine"][i].slerp(b["spine"][i], t) for i in range(3)]
    out["neck"] = a["neck"].slerp(b["neck"], t)
    out["head"] = a["head"].slerp(b["head"], t)
    for s in "lr":
        out["legs"][s][0] = a["legs"][s][0].lerp(b["legs"][s][0], t)
        out["legs"][s][1] = a["legs"][s][1].slerp(b["legs"][s][1], t)
        out["legs"][s][2] = a["legs"][s][2].lerp(b["legs"][s][2], t)
        out["arms"][s] = [lerp(a["arms"][s][i], b["arms"][s][i], t) for i in range(4)]
    return out


def apply_lower(p, st):
    p.pelvis_off = Vector(st["poff"])
    p.D["pelvis"] = st["pq"].copy()
    for i, b in enumerate(("spine_01", "spine_02", "spine_03")):
        p.D[b] = st["spine"][i].copy()
    p.D["neck_01"] = st["neck"].copy()
    p.D["head"] = st["head"].copy()
    p.refresh()
    for s in "lr":
        ankle, fq, pole = st["legs"][s]
        p.leg(s, ankle, fq, pole)
    for s in "lr":
        a = st["arms"].get(s)
        if a:
            p.arm_ref(s, pitch=a[0], tuck=a[1], elbow=a[2], out=a[3])
    return p


# ------------------------------------------------------------------ gait foot cycle
class FootCycle:
    """In-place treadmill foot path for one leg over phase p in [0, 1).

    Stance: heel strike (pivot on the heel contact) -> flat -> toe-off (pivot on
    the toe contact). Swing: lifted arc from toe-off to the next heel strike."""

    def __init__(self, period_s, speed, stance=0.60, hs=0.08, to=0.17, theta_hs=-0.24, theta_to=0.44,
                 toe=0.17, heel=0.055, lift=0.10, lift_pow=1.0, x=0.12, y_center=0.0, az=AZ):
        self.T = period_s
        self.v = speed
        self.stance = stance
        self.hs = hs
        self.to = to
        self.theta_hs = theta_hs
        self.theta_to = theta_to
        self.toe = toe
        self.heel = heel
        self.lift = lift
        self.lift_pow = lift_pow
        self.x = x
        self.az = az
        self.S = speed * period_s * (stance - hs - to)   # flat-phase ankle travel
        # The planted contact point slides backwards in root space at ground speed
        # (in-place treadmill). yA is shifted so the whole ankle path is centred on
        # y_center.
        self.vT = speed * period_s
        y0 = 0.0
        a_hs, _ = self._heel_ankle(theta_hs)
        a_to, _ = self._toe_ankle(theta_to)
        ys_front = y0 + heel - self.vT * hs + a_hs
        ys_back = y0 + self.S - toe + self.vT * to + a_to
        self.yA = y_center - 0.5 * (ys_front + ys_back)

    def _heel_ankle(self, theta):
        HB, az = self.heel, self.az
        return HB * (-math.cos(theta)) - az * math.sin(theta), -HB * math.sin(theta) + az * math.cos(theta)

    def _toe_ankle(self, theta):
        T, az = self.toe, self.az
        return T * math.cos(theta) - az * math.sin(theta), T * math.sin(theta) + az * math.cos(theta)

    def sample(self, p, side_sign=1.0):
        p = p % 1.0
        hs, to, st = self.hs, self.to, self.stance
        yB = self.yA + self.S
        if p < hs:                                   # heel strike, pivot on the moving heel contact
            k = p / hs
            theta = lerp(self.theta_hs, 0.0, ease_out(k))
            dy, dz = self._heel_ankle(theta)
            y_contact = self.yA + self.heel - self.vT * (hs - p)
            pos = Vector((0.0, y_contact + dy, dz))
            pitch = theta
        elif p < st - to:                            # flat
            k = (p - hs) / (st - to - hs)
            pos = Vector((0.0, self.yA + self.S * k, self.az))
            pitch = 0.0
        elif p < st:                                 # toe-off, pivot on the moving toe contact
            k = (p - (st - to)) / to
            theta = self.theta_to * (0.35 * k + 0.65 * ease_in(k))
            dy, dz = self._toe_ankle(theta)
            y_contact = yB - self.toe + self.vT * (p - (st - to))
            pos = Vector((0.0, y_contact + dy, dz))
            pitch = theta
        else:                                        # swing
            k = (p - st) / (1.0 - st)
            dy, dz = self._toe_ankle(self.theta_to)
            p_end = Vector((0.0, yB - self.toe + self.vT * to + dy, dz))
            dy0, dz0 = self._heel_ankle(self.theta_hs)
            p_start = Vector((0.0, self.yA + self.heel - self.vT * hs + dy0, dz0))
            base = p_end.lerp(p_start, ease(k))
            lift = self.lift * math.sin(math.pi * (k ** 0.85)) ** self.lift_pow
            pos = Vector((0.0, base.y, base.z + lift))
            pitch = lerp(self.theta_to, self.theta_hs, ease(k))
        pos.x = self.x * side_sign
        return pos, Quaternion((1.0, 0.0, 0.0), pitch)


def _gait_clip(rig, N, cyc, poff_fn, pq_fn, spine_fn, neck_fn, head_fn, arm_fn):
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
        st["legs"]["l"] = [b_, fq2, Vector((0.16, -1.0, 0.0))]
        st["legs"]["r"] = [a, fq, Vector((-0.16, -1.0, 0.0))]
        al, ar = arm_fn(t, ph)
        st["arms"]["l"] = al
        st["arms"]["r"] = ar
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


# ================================================================== L clips
def clip_L_IDLE(rig):
    base = stand_params()
    poses = []
    for f in range(91):
        t = f / 90.0
        ph = TAU * t
        br = math.sin(ph)
        sway = math.sin(ph + 0.5)
        breath = math.sin(2 * ph)
        st = copy_params(base)
        # athletic ready stance: weight slightly forward (on balls of feet),
        # subtle left-right weight transfer, deeper breathing in the chest.
        st["poff"] = Vector((0.006 * sway, 0.006 * breath, -0.006 + 0.004 * breath))
        st["pq"] = euler(0.025 + 0.008 * breath, 0.008 * sway, 0.010 * sway)
        st["spine"] = [euler(0.012 + 0.006 * breath, 0.004 * sway), euler(0.010 + 0.006 * breath, 0.005 * sway),
                       euler(0.006 + 0.004 * breath, 0.003 * sway)]
        st["neck"] = euler(0.012 + 0.010 * breath, 0.0, -0.005 * sway)
        st["head"] = euler(0.016 * breath, 0.025 * math.sin(ph + 1.5), -0.008 * sway)
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_L_WALK_F(rig):
    # 4.2 m/s jog at 22 frames per cycle, 1.54 m per step: short ground contact with
    # two short flight phases (the game's WALK speed is a fast jog; see ANIMATION_LIST 7).
    N = 22
    cyc = FootCycle(N / 30.0, 4.2, stance=0.26, hs=0.04, to=0.12, theta_hs=-0.16, theta_to=0.60,
                    toe=0.185, heel=0.05, lift=0.16, x=0.110, y_center=0.05)

    def poff(t, ph):
        # Heel-to-toe gait: smaller vertical bob, smoother; rifle restricts
        # forward lean (ATP 3-21.18: rifle moves COM anteriorly, restricts arm swing).
        return Vector((0.012 * math.sin(ph - 0.10), -0.008, -0.055 + 0.035 * math.cos(2 * (ph - TAU * 0.40))))

    def pq(t, ph):
        c = math.cos(ph)
        # hip rotation with each stride (FM 21-75: hips rotate with each stride)
        return euler(0.060, -0.120 * c, -0.050 * math.sin(ph - 0.10))

    def spine(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        # torso stays level (knees absorb); counter-rotation against hip yaw
        return [euler(0.040, 0.050 * c, 0.010 * s), euler(0.030, 0.070 * c, 0.010 * s),
                euler(0.020, 0.055 * c, 0.008 * s)]

    def neck(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        # head counter-rotates to stay level (no head bob)
        return euler(-0.050, -0.040 * c, -0.010 * s)

    def head(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        return euler(-0.045, -0.035 * c, -0.012 * s)

    def arms(t, ph):
        c = math.cos(ph)
        # rifle restricts arm swing (ATP 3-21.18): smaller amplitude, no midline crossing
        return [0.10 + 0.35 * c, 0.38, 0.95, 0.0], [0.10 - 0.35 * c, 0.38, 0.95, 0.0]

    return _gait_clip(rig, N, cyc, poff, pq, spine, neck, head, arms)


def clip_L_SPRINT_F(rig):
    # 6.2 m/s run: 18 frames per cycle (0.60 s) = 1.86 m per step. Longer ground
    # contact (25 %), a lower knee lift, a slightly lower hip and a much smaller
    # vertical bob (0.024 m instead of 0.05) so the run reads as a fast stride,
    # not a bounce. The stride stays inside the leg's reach (no IK clamp).
    N = 18
    cyc = FootCycle(N / 30.0, 6.2, stance=0.25, hs=0.045, to=0.12, theta_hs=-0.14, theta_to=0.60,
                    toe=0.19, heel=0.05, lift=0.15, lift_pow=1.3, x=0.088, y_center=0.048)

    def poff(t, ph):
        # Sprint: low CG, forward lean, smaller vertical bob (Fort Benning Rush).
        return Vector((0.008 * math.sin(ph - 0.10), -0.015, -0.040 + 0.020 * math.cos(2 * (ph - TAU * 0.375))))

    def pq(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        # deeper forward lean during sprint
        return euler(0.200 + 0.012 * math.cos(2 * ph), -0.160 * c, -0.045 * s)

    def spine(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        return [euler(0.110 + 0.006 * math.cos(2 * ph), 0.100 * c, 0.020 * s), euler(0.080, 0.085 * c, 0.018 * s),
                euler(0.055, 0.065 * c, 0.014 * s)]

    def neck(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        return euler(-0.130, -0.140 * c, -0.016 * s)

    def head(t, ph):
        c, s = math.cos(ph), math.sin(ph - 0.10)
        return euler(-0.135, -0.130 * c, -0.020 * s)

    def arms(t, ph):
        c = math.cos(ph)
        # arms drive hard from the shoulders (90 deg elbows)
        return [0.35 + 1.00 * c, 0.42, 1.50, 0.0], [0.35 - 1.00 * c, 0.42, 1.50, 0.0]

    return _gait_clip(rig, N, cyc, poff, pq, spine, neck, head, arms)


def _crouch_gait_pose(rig, f, N, cyc, params):
    t = (f % N) / float(N) if f == N else f / float(N)
    ph = TAU * t
    st = copy_params(params)
    st["poff"] = Vector((0.026 * math.sin(ph - 0.10), 0.070, -0.436 - 0.016 + 0.016 * math.cos(2 * (ph - TAU * 0.32))))
    c, s = math.cos(ph), math.sin(ph - 0.10)
    st["pq"] = euler(0.18, -0.050 * c, -0.032 * s)
    st["spine"] = [euler(0.22, 0.022 * c, 0.012 * s), euler(0.15, 0.032 * c, 0.012 * s),
                   euler(0.11, 0.028 * c, 0.010 * s)]
    st["neck"] = euler(-0.22, -0.042 * c, -0.010 * s)
    st["head"] = euler(-0.26, -0.040 * c, -0.014 * s)
    a, fq = cyc.sample(t + 0.5, -1.0)
    b_, fq2 = cyc.sample(t, 1.0)
    st["legs"]["l"] = [b_, fq2, Vector((0.32, -1.0, 0.0))]
    st["legs"]["r"] = [a, fq, Vector((-0.32, -1.0, 0.0))]
    st["arms"]["l"] = [-0.42 + 0.16 * c, 0.40, 0.95, 0.0]
    st["arms"]["r"] = [-0.42 - 0.16 * c, 0.40, 0.95, 0.0]
    return apply_lower(rig.new_pose(), st)


def clip_L_CROUCH_IDLE(rig):
    base = crouch_params()
    poses = []
    for f in range(91):
        t = f / 90.0
        ph = TAU * t
        br = math.sin(ph)
        sway = math.sin(ph + 0.5)
        st = copy_params(base)
        st["poff"] = Vector((0.008 * sway, 0.090, -0.448 + 0.004 * math.sin(2 * ph)))
        st["pq"] = euler(0.18 + 0.008 * br, 0.008 * sway, 0.010 * sway)
        st["spine"] = [euler(0.22 - 0.010 * br, 0.004 * sway), euler(0.15 - 0.014 * br, 0.004 * sway),
                       euler(0.11 - 0.012 * br, 0.0)]
        st["neck"] = euler(-0.22 + 0.012 * br, 0.0, -0.004 * sway)
        st["head"] = euler(-0.26 + 0.012 * br, 0.014 * math.sin(ph + 1.2), -0.008 * sway)
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_L_CROUCH_F(rig):
    # 2.2 m/s crouched jog: quick short steps, 20 frames per cycle = 0.73 m per step
    N = 20
    cyc = FootCycle(N / 30.0, 2.2, stance=0.64, hs=0.07, to=0.17, theta_hs=-0.10, theta_to=0.30,
                    toe=0.165, heel=0.05, lift=0.050, x=AX, y_center=-0.02)
    base = crouch_params()
    return [_crouch_gait_pose(rig, f, N, cyc, base) for f in range(N + 1)]


def clip_L_FALL(rig):
    N = 30
    poses = []
    for f in range(N + 1):
        t = (f % N) / float(N)
        ph = TAU * t
        st = stand_params()
        dz = 0.055 + 0.010 * math.sin(ph)
        st["poff"] = Vector((0.0, 0.015, dz))
        st["pq"] = euler(0.07, 0.02 * math.sin(ph), 0.02 * math.cos(ph))
        st["spine"] = [euler(0.055, 0.02 * math.sin(ph + 0.4), 0.0), euler(0.045, 0.02 * math.sin(ph + 0.4), 0.0),
                       euler(0.030, 0.015 * math.sin(ph + 0.4), 0.0)]
        st["neck"] = euler(-0.24, 0.0, 0.0)
        st["head"] = euler(-0.26, 0.0, 0.0)
        st["legs"]["l"] = [Vector((0.165, -0.245 + 0.020 * math.sin(ph), 0.515 + 0.014 * math.cos(ph))),
                           qx(0.28 + 0.05 * math.sin(ph)), Vector((0.20, -1.0, 0.2))]
        st["legs"]["r"] = [Vector((-0.150, 0.055 + 0.020 * math.sin(ph + 1.6), 0.385 + 0.014 * math.cos(ph + 1.6))),
                           qx(0.50 + 0.05 * math.sin(ph + 1.6)), Vector((-0.20, -1.0, 0.2))]
        st["arms"]["l"] = [-0.55 + 0.06 * math.sin(ph), 0.12, 1.05, 0.10]
        st["arms"]["r"] = [-0.50 + 0.06 * math.sin(ph + 0.8), 0.12, 1.05, 0.10]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_L_JUMP(rig):
    """0.33 s take-off: load (dip) -> full extension on the toes -> airborne pose (matches L_FALL)."""
    N = 10
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        z = keys(t, [(0.0, -0.02), (0.22, -0.115), (0.50, 0.045), (0.80, 0.105), (1.0, 0.115)])
        y = keys(t, [(0.0, 0.0), (0.22, 0.055), (0.55, 0.02), (1.0, 0.015)])
        st["poff"] = Vector((0.0, y, z))
        pitch = keys(t, [(0.0, 0.05), (0.22, 0.20), (0.55, 0.05), (1.0, 0.07)])
        st["pq"] = euler(pitch, 0.0, 0.0)
        lean = keys(t, [(0.0, 0.04), (0.22, 0.24), (0.55, 0.02), (1.0, 0.055)])
        st["spine"] = [euler(lean * 0.42, 0.0, 0.0), euler(lean * 0.33, 0.0, 0.0), euler(lean * 0.25, 0.0, 0.0)]
        st["neck"] = euler(-lean * 0.45, 0.0, 0.0)
        st["head"] = euler(-lean * 0.45, 0.0, 0.0)
        la = keys(t, [(0.0, Vector((AX, AY, AZ))), (0.22, Vector((AX, AY + 0.01, AZ))),
                      (0.52, Vector((0.14, 0.035, 0.185))), (1.0, Vector((0.165, -0.245, 0.515)))])
        lp = keys(t, [(0.0, 0.0), (0.22, 0.0), (0.52, 0.50), (1.0, 0.28)])
        ra = keys(t, [(0.0, Vector((-AX, AY, AZ))), (0.22, Vector((-AX, AY + 0.01, AZ))),
                      (0.52, Vector((-0.145, 0.045, 0.170))), (1.0, Vector((-0.150, 0.055, 0.385)))])
        rp = keys(t, [(0.0, 0.0), (0.22, 0.0), (0.52, 0.55), (1.0, 0.50)])
        st["legs"]["l"] = [la, qx(lp), Vector((0.20, -1.0, 0.2))]
        st["legs"]["r"] = [ra, qx(rp), Vector((-0.20, -1.0, 0.2))]
        ap = keys(t, [(0.0, 0.0), (0.22, 0.55), (0.55, -0.75), (1.0, -0.55)])
        ae = keys(t, [(0.0, 0.20), (0.22, 0.55), (0.55, 0.75), (1.0, 1.05)])
        st["arms"]["l"] = [ap, 0.25, ae, 0.08]
        st["arms"]["r"] = [ap * 0.95, 0.25, ae, 0.08]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_L_LAND(rig):
    """0.40 s landing from a ~0.7 m jump: contact -> absorb -> recover to stand."""
    N = 12
    poses = []
    for f in range(N + 1):
        t = f / float(N)
        st = stand_params()
        z = keys(t, [(0.0, 0.050), (0.16, -0.010), (0.42, -0.215), (0.62, -0.130), (1.0, -0.008)])
        y = keys(t, [(0.0, 0.0), (0.16, 0.02), (0.42, 0.085), (1.0, 0.0)])
        st["poff"] = Vector((0.0, y, z))
        pitch = keys(t, [(0.0, 0.06), (0.16, 0.10), (0.42, 0.24), (1.0, 0.02)])
        st["pq"] = euler(pitch, 0.0, 0.0)
        lean = keys(t, [(0.0, 0.06), (0.16, 0.10), (0.42, 0.36), (0.62, 0.24), (1.0, 0.022)])
        st["spine"] = [euler(lean * 0.42, 0.0, 0.0), euler(lean * 0.33, 0.0, 0.0), euler(lean * 0.25, 0.0, 0.0)]
        st["neck"] = euler(-lean * 0.48, 0.0, 0.0)
        st["head"] = euler(-lean * 0.46, 0.0, 0.0)
        az = keys(t, [(0.0, 0.118), (0.10, 0.098), (0.20, AZ), (1.0, AZ)])
        ap = keys(t, [(0.0, 0.30), (0.20, 0.05), (0.42, 0.0), (1.0, 0.0)])
        ax_ = keys(t, [(0.0, 0.150), (0.20, AX), (1.0, AX)])
        st["legs"]["l"] = [Vector((ax_, AY, az)), qx(ap), Vector((0.22, -1.0, 0.0))]
        st["legs"]["r"] = [Vector((-ax_, AY, az)), qx(ap), Vector((-0.22, -1.0, 0.0))]
        arm_p = keys(t, [(0.0, -0.70), (0.42, -0.80), (0.7, -0.30), (1.0, 0.0)])
        arm_e = keys(t, [(0.0, 0.80), (0.42, 0.95), (1.0, 0.20)])
        arm_t = keys(t, [(0.0, 0.25), (0.42, 0.30), (1.0, 0.36)])
        st["arms"]["l"] = [arm_p, arm_t, arm_e, 0.05]
        st["arms"]["r"] = [arm_p * 0.95, arm_t, arm_e, 0.05]
        poses.append(apply_lower(rig.new_pose(), st))
    return poses


def clip_L_TO_CROUCH(rig):
    N = 12
    a, b = stand_params(), crouch_params()
    return [apply_lower(rig.new_pose(), lerp_params(a, b, ease(f / float(N)))) for f in range(N + 1)]


def clip_L_TO_STAND(rig):
    N = 12
    a, b = crouch_params(), stand_params()
    return [apply_lower(rig.new_pose(), lerp_params(a, b, ease(f / float(N)))) for f in range(N + 1)]


# ================================================================== U clips (RIFLE class)
CURLS_R_GRIP = {"thumb": (0.32, 0.36, 0.26), "index": (0.20, 0.24, 0.14),
                "middle": (1.00, 1.32, 0.72), "ring": (1.05, 1.36, 0.76), "pinky": (1.10, 1.38, 0.78)}
CURLS_L_GRIP = {"thumb": (0.32, 0.32, 0.22), "index": (0.90, 1.20, 0.65),
                "middle": (0.95, 1.25, 0.68), "ring": (0.98, 1.27, 0.70), "pinky": (1.00, 1.28, 0.70)}

POLE_R_HIP = Vector((-0.55, 0.55, -0.62))
POLE_L_HIP = Vector((0.55, 0.50, -0.66))
POLE_R_AIM = Vector((-0.80, 0.28, -0.55))
POLE_L_AIM = Vector((0.55, 0.35, -0.75))
POLE_R_UP = Vector((-0.62, 0.45, -0.65))
POLE_L_UP = Vector((0.62, 0.40, -0.68))


def w_hip():
    # Combat-ready / alert carry (realism batch): stock near the shoulder pocket,
    # muzzle angled ~20 deg down toward the sector of fire (low-ready / alert),
    # so the soldier looks over the sights. Matches TC 3-22.9 low-ready /
    # alert-carry posture; the barrel-lock in game only partially follows the
    # look line in idle (weight 0) so this pose shows as authored.
    return Weapon((-0.070, -0.095, 1.260), (0.05, -0.940, -0.335))


def w_sprint():
    return Weapon((-0.100, -0.140, 1.160), (0.85, -0.25, 0.45))


def w_aim():
    # ADS: stock in shoulder pocket, muzzle on the aim line, cheek weld.
    return Weapon((-0.050, -0.090, 1.340), (0.0, -1.0, 0.0))


def w_air():
    return Weapon((-0.100, -0.130, 1.190), (0.06, -0.99, -0.10))


def w_low():
    return Weapon((-0.100, -0.100, 1.130), (0.20, -0.75, -0.63))


def upper_pose(rig, W, along=0.235, up=0.04, right_l=0.0, cl_l=None, cl_r=None, neck=None, head=None,
               pole_r=POLE_R_HIP, pole_l=POLE_L_HIP, curls_r=None, curls_l=None):
    p = rig.new_pose()
    p.D["clavicle_l"] = (cl_l if cl_l is not None else qz(-0.05)).copy()
    p.D["clavicle_r"] = (cl_r if cl_r is not None else qz(0.04)).copy()
    p.D["neck_01"] = (neck if neck is not None else Quaternion()).copy()
    p.D["head"] = (head if head is not None else Quaternion()).copy()
    p.refresh()
    p.hold(W, along_l=along, up_l=up, right_l=right_l, pole_r=pole_r, pole_l=pole_l,
           curls_r=curls_r or CURLS_R_GRIP, curls_l=curls_l or CURLS_L_GRIP)
    return p


def clip_U_RIFLE_IDLE(rig):
    # Realistic alert-ready idle: stock near shoulder pocket, muzzle ~20 deg down,
    # subtle breathing (chest rise/fall), chin tucked to look over the sights,
    # shoulders square and pulled back, slight weapon cant (right-handed cant).
    poses = []
    for f in range(91):
        t = f / 90.0
        ph = TAU * t
        br = math.sin(ph)
        # breathing: slow, deep chest rise (2 cycles per 3 s loop)
        breath = math.sin(2 * ph)
        # subtle weight sway: tiny left-right transfer
        sway = math.sin(ph + 0.5) * 0.004
        W = w_hip().tilted(dpitch=0.004 * breath, dyaw=0.006 * math.sin(ph + 0.8), droll=0.012 + 0.004 * br,
                           shift=Vector((sway, 0.0, 0.004 * breath)))
        poses.append(upper_pose(rig, W,
                                cl_l=qz(-0.06), cl_r=qz(0.05),
                                neck=euler(0.020 + 0.012 * breath, 0.0, -0.004 * sway),
                                head=euler(0.025 + 0.010 * breath, 0.012 * math.sin(ph + 1.2), -0.006 * sway)))
    return poses


def clip_U_RIFLE_MOVE(rig):
    N = 24
    poses = []
    for f in range(N + 1):
        t = (f % N) / float(N) if f == N else f / float(N)
        ph = TAU * t
        W = w_hip().tilted(dpitch=0.020 * math.cos(2 * (ph - TAU * 0.30)), dyaw=0.014 * math.cos(ph),
                           droll=0.018 * math.cos(ph - 0.1),
                           shift=Vector((0.013 * math.sin(ph - 0.10), 0.0,
                                         -0.007 + 0.010 * math.cos(2 * (ph - TAU * 0.30)))))
        poses.append(upper_pose(rig, W, neck=euler(0.0, -0.020 * math.cos(ph), 0.0),
                                head=euler(0.0, -0.024 * math.cos(ph), 0.0)))
    return poses


def clip_U_RIFLE_SPRINT(rig):
    N = 18
    poses = []
    for f in range(N + 1):
        t = (f % N) / float(N) if f == N else f / float(N)
        ph = TAU * t
        W = w_sprint().tilted(dpitch=0.022 * math.cos(2 * (ph - TAU * 0.41)), dyaw=0.020 * math.cos(ph),
                              droll=0.028 * math.cos(ph - 0.1),
                              shift=Vector((0.005 * math.sin(ph - 0.1), 0.0,
                                            0.009 * math.cos(2 * (ph - TAU * 0.41)))))
        poses.append(upper_pose(rig, W, along=0.235, up=0.04, cl_l=qz(-0.09), cl_r=qz(0.07),
                                neck=euler(-0.02, -0.030 * math.cos(ph), 0.0),
                                head=euler(-0.02, -0.034 * math.cos(ph), 0.0), pole_r=POLE_R_UP, pole_l=POLE_L_UP))
    return poses


def clip_U_RIFLE_AIM(rig):
    # ADS: cheek weld (head weight on stock), head erect, eye relief consistent,
    # butt in shoulder pocket, support elbow straight down (TC 3-22.9 / MCRP 3-01A).
    poses = []
    for f in range(91):
        t = f / 90.0
        ph = TAU * t
        br = math.sin(ph)
        # aiming is stable: minimal sway
        W = w_aim().tilted(dpitch=0.002 * br, dyaw=0.002 * math.sin(ph + 0.8), droll=0.0,
                           shift=Vector((0.0, 0.0, 0.001 * br)))
        poses.append(upper_pose(rig, W, along=0.275, up=0.04, cl_l=qz(-0.10), cl_r=qz(0.08),
                                neck=euler(0.060 + 0.004 * br, -0.08, 0.0),
                                head=euler(0.040 + 0.004 * br, -0.07, 0.0),
                                pole_r=POLE_R_AIM, pole_l=POLE_L_AIM))
    return poses


def clip_U_RIFLE_AIR(rig):
    N = 18
    poses = []
    for f in range(N + 1):
        t = (f % N) / float(N) if f == N else f / float(N)
        ph = TAU * t
        W = w_air().tilted(dpitch=0.040 * math.sin(ph), dyaw=0.030 * math.sin(ph + 0.6), droll=0.03 * math.sin(ph + 1.2),
                           shift=Vector((0.004 * math.sin(ph + 0.4), 0.0, 0.008 * math.sin(ph))))
        poses.append(upper_pose(rig, W, cl_l=qz(-0.08), cl_r=qz(0.06),
                                neck=euler(0.02, 0.0, 0.0), head=euler(-0.06, 0.0, 0.0),
                                pole_r=POLE_R_UP, pole_l=POLE_L_UP))
    return poses


def clip_U_RIFLE_RAISE(rig):
    N = 12
    poses = []
    a, b = w_low(), w_hip()
    for f in range(N + 1):
        t = f / float(N) if f < N else 1.0
        # settle with a small overshoot in the last third (weapon rises then drops into the hip pose)
        k = ease_out(t)
        over = 0.0
        if t > 0.55:
            over = 0.035 * math.sin(math.pi * (t - 0.55) / 0.45)
        W = Weapon.blend(a, b, clamp01(k))
        W = W.tilted(dpitch=over, shift=Vector((0.0, 0.0, over * 0.4)))
        poses.append(upper_pose(rig, W, along=lerp(0.20, 0.235, k), up=0.04,
                                neck=euler(lerp(0.05, 0.0, k), 0.0, 0.0), head=euler(lerp(0.03, 0.0, k), 0.0, 0.0)))
    return poses


# ------------------------------------------------------------------ reload (RIFLE class, upper body only)
def _reload_left_wrist(t, W, empty=False):
    # Handguard / mag well / seat / charging handle are weapon-frame points (the
    # same spots as before, now expressed relative to W so they follow the
    # weapon pose); the pouch stays on the belt.
    hg = W.point(0.098, 0.256, 0.113)   # handguard
    mw = W.point(-0.016, 0.078, -0.032)  # mag well
    pz = Vector((0.20, -0.52, 0.92))     # pouch (belt, right side)
    sl = W.point(-0.025, 0.044, -0.022)  # slap / seat
    ch = W.point(0.073, -0.082, 0.083)   # charging handle
    if not empty:
        pts = [(0.0, hg), (0.12, mw), (0.28, mw), (0.40, pz), (0.55, pz),
               (0.68, mw), (0.78, sl), (0.90, hg), (1.0, hg)]
    else:
        pts = [(0.0, hg), (0.10, mw), (0.22, mw), (0.32, pz), (0.46, pz),
               (0.58, mw), (0.68, sl), (0.78, ch), (0.88, ch), (0.95, hg), (1.0, hg)]
    return keys(t, pts)


def upper_pose_reload(rig, W, left_wrist, curls_l):
    p = rig.new_pose()
    p.D["clavicle_l"] = qz(-0.05).copy()
    p.D["clavicle_r"] = qz(0.04).copy()
    p.D["neck_01"] = Quaternion().copy()
    p.D["head"] = Quaternion().copy()
    p.refresh()
    t = weapon_hands(rig, W, along_l=0.235, up_l=0.04, right_l=0.0)
    p.arm("r", t["r"][0], t["r"][1], POLE_R_HIP)
    lhq = (W.rot @ GRIP_L @ rig.hand_frame["l"].transposed()).to_quaternion()
    p.arm("l", left_wrist, lhq, POLE_L_HIP)
    p.fingers("r", CURLS_R_GRIP)
    p.fingers("l", curls_l)
    return p


def clip_U_RIFLE_RELOAD(rig, N=60, empty=False):
    OPEN_CURLS = {"thumb": (0.10, 0.12, 0.08), "index": (0.15, 0.18, 0.10),
                  "middle": (0.20, 0.25, 0.12), "ring": (0.22, 0.26, 0.14),
                  "pinky": (0.24, 0.28, 0.15)}
    poses = []
    for f in range(N + 1):
        t = f / float(N) if N > 0 else 1.0
        dpitch = keys(t, [(0.0, 0.0), (0.15, 0.10), (0.40, 0.16), (0.70, 0.10), (1.0, 0.0)])
        dyaw = keys(t, [(0.0, 0.0), (0.20, -0.14), (0.55, -0.10), (1.0, 0.0)])
        droll = 0.02 * math.sin(math.pi * t)
        shz = keys(t, [(0.0, 0.0), (0.3, 0.015), (0.7, 0.010), (1.0, 0.0)])
        shift = Vector((0.0, 0.0, shz))
        W = w_hip().tilted(dpitch=dpitch, dyaw=dyaw, droll=droll, shift=shift)
        lw = _reload_left_wrist(t, W, empty)
        if t < 0.12 or t > 0.88:
            cl = CURLS_L_GRIP
        elif 0.28 <= t <= 0.78:
            cl = OPEN_CURLS
        else:
            cl = CURLS_L_GRIP
        poses.append(upper_pose_reload(rig, W, lw, cl))
    return poses


def clip_U_ak47_RELOAD(rig):
    return clip_U_RIFLE_RELOAD(rig, 69, False)


def clip_U_mp5_RELOAD(rig):
    return clip_U_RIFLE_RELOAD(rig, 51, False)


def clip_U_m14_RELOAD(rig):
    return clip_U_RIFLE_RELOAD(rig, 75, False)


def clip_U_suomi_RELOAD(rig):
    return clip_U_RIFLE_RELOAD(rig, 135, True)



CLIPS = [
    {"name": "L_IDLE", "fn": clip_L_IDLE, "layer": "L", "loop": True},
    {"name": "L_WALK_F", "fn": clip_L_WALK_F, "layer": "L", "loop": True},
    {"name": "L_SPRINT_F", "fn": clip_L_SPRINT_F, "layer": "L", "loop": True},
    {"name": "L_CROUCH_IDLE", "fn": clip_L_CROUCH_IDLE, "layer": "L", "loop": True},
    {"name": "L_CROUCH_F", "fn": clip_L_CROUCH_F, "layer": "L", "loop": True},
    {"name": "L_FALL", "fn": clip_L_FALL, "layer": "L", "loop": True},
    {"name": "L_JUMP", "fn": clip_L_JUMP, "layer": "L", "loop": False},
    {"name": "L_LAND", "fn": clip_L_LAND, "layer": "L", "loop": False},
    {"name": "L_TO_CROUCH", "fn": clip_L_TO_CROUCH, "layer": "L", "loop": False},
    {"name": "L_TO_STAND", "fn": clip_L_TO_STAND, "layer": "L", "loop": False},
    {"name": "U_RIFLE_IDLE", "fn": clip_U_RIFLE_IDLE, "layer": "U", "loop": True},
    {"name": "U_RIFLE_MOVE", "fn": clip_U_RIFLE_MOVE, "layer": "U", "loop": True},
    {"name": "U_RIFLE_SPRINT", "fn": clip_U_RIFLE_SPRINT, "layer": "U", "loop": True},
    {"name": "U_RIFLE_AIM", "fn": clip_U_RIFLE_AIM, "layer": "U", "loop": True},
    {"name": "U_RIFLE_AIR", "fn": clip_U_RIFLE_AIR, "layer": "U", "loop": True},
    {"name": "U_RIFLE_RAISE", "fn": clip_U_RIFLE_RAISE, "layer": "U", "loop": False},
    {"name": "U_ak47_RELOAD", "fn": clip_U_ak47_RELOAD, "layer": "U", "loop": False},
    {"name": "U_mp5_RELOAD", "fn": clip_U_mp5_RELOAD, "layer": "U", "loop": False},
    {"name": "U_m14_RELOAD", "fn": clip_U_m14_RELOAD, "layer": "U", "loop": False},
    {"name": "U_suomi_RELOAD", "fn": clip_U_suomi_RELOAD, "layer": "U", "loop": False},
]
