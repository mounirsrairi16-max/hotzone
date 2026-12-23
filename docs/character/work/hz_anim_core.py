"""HOTZONE character animation core (Blender 4.5, run with tools/bin/blender --python).

- Rig: rest data of the 55-bone soldier rig (HZ_Soldier.rig), hand grip frames.
- Pose: hierarchical FK with world-axis delta rotations + analytic two-bone IK for
  legs (hip/knee/ankle) and arms (shoulder/elbow/wrist), finger curls, and a
  Weapon frame whose two grip points drive the hands.
- bake_action(): writes one Action per clip (rotation keys on every bone, location
  on Root/pelvis only), LINEAR interpolation, 30 fps, quaternion continuity kept.

Conventions (armature space, metres): +Z up, character faces -Y, left = +X.
A bone's final orientation is G * L (L = rest matrix). G is a world-axis delta
rotation accumulated down the hierarchy; D = delta relative to the parent.
"""
import bpy, math
from mathutils import Vector, Matrix, Quaternion

TAU = 2.0 * math.pi
FINGER_NAMES = ("thumb", "index", "middle", "ring", "pinky")
PALM_BONES = ("weapon_r", "ik_hand_l")


# ------------------------------------------------------------------ math helpers
def qx(a):
    return Quaternion((1.0, 0.0, 0.0), a)


def qy(a):
    return Quaternion((0.0, 1.0, 0.0), a)


def qz(a):
    return Quaternion((0.0, 0.0, 1.0), a)


def euler(pitch=0.0, yaw=0.0, roll=0.0):
    """World-axis delta: pitch +X (positive = lean forward), yaw +Z (positive =
    turn left), roll +Y (positive = left side drops)."""
    return qz(yaw) @ qx(pitch) @ qy(roll)


def clamp01(x):
    return 0.0 if x < 0.0 else (1.0 if x > 1.0 else x)


def ease(x):
    x = clamp01(x)
    return x * x * (3.0 - 2.0 * x)


def ease_in(x):
    x = clamp01(x)
    return x * x


def ease_out(x):
    x = clamp01(x)
    return 1.0 - (1.0 - x) * (1.0 - x)


def lerp(a, b, t):
    return a + (b - a) * t


def frame_from(a, n):
    """Right-handed orthonormal frame (columns e1, e2, e3) from an across axis `a`
    and a normal `n` (n is orthogonalised against a)."""
    e1 = Vector(a).normalized()
    e2 = Vector(n) - e1 * Vector(n).dot(e1)
    e2.normalize()
    e3 = e1.cross(e2)
    return Matrix((e1, e2, e3)).transposed()


def seg(t, a, b):
    """0 before a, 1 after b, smooth in between."""
    return ease((t - a) / (b - a)) if b > a else (1.0 if t >= b else 0.0)


def keys(t, pts):
    """Piecewise smooth interpolation. pts = [(time, value), ...] sorted; value is
    float or Vector; smoothstep between neighbours."""
    if t <= pts[0][0]:
        return pts[0][1]
    for i in range(len(pts) - 1):
        t0, v0 = pts[i]
        t1, v1 = pts[i + 1]
        if t <= t1:
            k = ease((t - t0) / (t1 - t0)) if t1 > t0 else 1.0
            return v0 + (v1 - v0) * k
    return pts[-1][1]


# ------------------------------------------------------------------ weapon grip frames
# Target frames of the hands expressed in the weapon frame: (right, forward, up).
# a = across-palm axis (index knuckle -> pinky knuckle), n = palm outward normal.
GRIP_R = frame_from(Vector((0.0, 0.30, -1.0)), Vector((-1.0, 0.22, 0.08)))
GRIP_L = frame_from(Vector((0.0, -1.0, -0.04)), Vector((0.30, 0.0, 1.0)))


class Weapon:
    """A rifle-sized frame: pos = right palm (pistol grip), f = muzzle direction,
    u = top of the receiver. r = right side of the weapon (character's right)."""

    def __init__(self, pos, fwd, up=Vector((0.0, 0.0, 1.0))):
        f = Vector(fwd).normalized()
        r = f.cross(Vector(up))
        r.normalize()
        u = r.cross(f)
        self.pos = Vector(pos)
        self.f, self.r, self.u = f, r, u
        self.rot = Matrix((r, f, u)).transposed()

    def point(self, right, fwd, up):
        return self.pos + self.r * right + self.f * fwd + self.u * up

    @staticmethod
    def blend(w0, w1, t):
        """Interpolate two weapon frames (position lerp, direction slerp)."""
        pos = w0.pos.lerp(w1.pos, t)
        f = w0.f.slerp(w1.f, t)
        up = w0.u.lerp(w1.u, t)
        return Weapon(pos, f, up if up.length > 1e-6 else w1.u)

    def tilted(self, dpitch=0.0, dyaw=0.0, droll=0.0, shift=Vector((0.0, 0.0, 0.0))):
        """Copy of the frame rotated by small angles around its own r / u / f axes
        (pitch + = muzzle up, yaw + = muzzle left, roll + = roll around the barrel)
        and shifted in armature space."""
        q = Quaternion(self.u, dyaw) @ Quaternion(self.r, dpitch) @ Quaternion(self.f, droll)
        return Weapon(self.pos + Vector(shift), q @ self.f, q @ self.u)


# ------------------------------------------------------------------ rig
class Rig:
    def __init__(self, arm):
        self.arm = arm
        B = arm.data.bones
        self.order = []

        def add(b):
            if b.name in self.order:
                return
            if b.parent:
                add(b.parent)
            self.order.append(b.name)

        for b in B:
            add(b)
        self.rest_head = {b.name: b.head_local.copy() for b in B}
        self.rest_tail = {b.name: b.tail_local.copy() for b in B}
        self.rest_rot = {b.name: b.matrix_local.to_3x3() for b in B}
        self.rest_inv = {n: self.rest_rot[n].inverted() for n in self.order}
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in B}
        self.dir = {n: (self.rest_tail[n] - self.rest_head[n]).normalized() for n in self.order}
        self.len = {n: (self.rest_tail[n] - self.rest_head[n]).length for n in self.order}
        self.wrist = {s: self.rest_head["hand_" + s].copy() for s in "lr"}
        self.palm = {"r": self.rest_head["weapon_r"].copy(), "l": self.rest_head["ik_hand_l"].copy()}
        self.hand_frame = {}
        self.curl_axis = {}
        self.thumb_axis = {}
        self.palm_dir = {}
        # left hand defines the curl axes; the right hand uses the mirrored
        # (pseudo-vector) axes so that a positive angle curls both hands inward.
        a_l = None
        ta_l = None
        for s in ("l", "r"):
            mcp = [self.rest_head["%s_01_%s" % (f, s)] for f in ("index", "middle", "ring", "pinky")]
            fd = (self.rest_tail["middle_03_" + s] - self.rest_head["middle_01_" + s]).normalized()
            a = (mcp[3] - mcp[0]).normalized()
            n = a.cross(fd) if s == "l" else fd.cross(a)
            n.normalize()
            self.hand_frame[s] = frame_from(a, n)
            td = (self.rest_tail["thumb_01_" + s] - self.rest_head["thumb_01_" + s]).normalized()
            to_palm = (self.palm[s] - self.rest_head["thumb_01_" + s]).normalized()
            if s == "l":
                a_l = a
                ta_l = td.cross(to_palm).normalized()
                self.curl_axis[s] = a_l.copy()
                self.thumb_axis[s] = ta_l.copy()
            else:
                self.curl_axis[s] = Vector((a_l.x, -a_l.y, -a_l.z))
                self.thumb_axis[s] = Vector((ta_l.x, -ta_l.y, -ta_l.z))
            self.palm_dir[s] = (self.palm[s] - self.wrist[s])

    def new_pose(self):
        return Pose(self)


def weapon_hands(rig, W, along_l=0.235, up_l=0.04, right_l=0.0):
    """Wrist target + world hand delta for both hands on the weapon frame W."""
    out = {}
    for s, Fw, palm in (("r", GRIP_R, W.pos.copy()),
                        ("l", GRIP_L, W.point(right_l, along_l, up_l))):
        G = (W.rot @ Fw @ rig.hand_frame[s].transposed()).to_quaternion()
        wrist = palm - G @ rig.palm_dir[s]
        out[s] = (wrist, G)
    return out


# ------------------------------------------------------------------ pose
class Pose:
    def __init__(self, rig):
        self.rig = rig
        self.D = {b: Quaternion() for b in rig.order}
        self.pelvis_off = Vector((0.0, 0.0, 0.0))
        self.G = {}
        self.H = {}
        self.clamped = []
        self.refresh()

    # ---- FK
    def refresh(self):
        r = self.rig
        G, H = {}, {}
        for b in r.order:
            par = r.parent[b]
            D = self.D[b]
            if par is None:
                G[b] = D.copy()
                H[b] = r.rest_head[b].copy()
            else:
                Gp, Hp = G[par], H[par]
                G[b] = Gp @ D
                H[b] = Hp + Gp @ (r.rest_head[b] - r.rest_head[par])
                if b == "pelvis":
                    H[b] = H[b] + self.pelvis_off
        self.G, self.H = G, H

    def rot(self, bone, q):
        self.D[bone] = q
        return self

    def pelvis(self, off=Vector((0.0, 0.0, 0.0)), q=None):
        self.pelvis_off = Vector(off)
        if q is not None:
            self.D["pelvis"] = q
        self.refresh()
        return self

    # ---- legs
    def leg(self, side, ankle, foot_q=None, pole=None, knee_out=0.0):
        """IK the leg so the ankle (foot bone head) reaches `ankle`; foot world
        orientation = foot_q (default rest = flat). `pole` = knee direction hint."""
        r = self.rig
        th, ca, fo = "thigh_" + side, "calf_" + side, "foot_" + side
        self.refresh()
        hip = self.H[th]
        l1, l2 = r.len[th], r.len[ca]
        ankle = Vector(ankle)
        u = ankle - hip
        dist = u.length
        reach = l1 + l2 - 0.003
        if dist > reach:
            self.clamped.append((th, dist - reach))
            dist = reach
        lo = abs(l1 - l2) + 0.02
        if dist < lo:
            self.clamped.append((th, dist - lo))
            dist = lo
        u.normalize()
        ankle_eff = hip + u * dist
        a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
        h = math.sqrt(max(0.0, l1 * l1 - a * a))
        pv = Vector(pole) if pole is not None else Vector((0.0, -1.0, 0.0))
        pv = pv - u * pv.dot(u)
        if pv.length < 1e-5:
            pv = Vector((0.0, -1.0, 0.0))
        pv.normalize()
        knee = hip + u * a + pv * h
        # global deltas: each segment's rest direction is mapped straight onto its
        # solved direction (shortest arc), so the chain reaches the target exactly
        G_th = r.dir[th].rotation_difference((knee - hip).normalized())
        G_ca = r.dir[ca].rotation_difference((ankle_eff - knee).normalized())
        G_fo = foot_q.copy() if foot_q is not None else Quaternion()
        Gp = self.G[r.parent[th]]
        self.D[th] = Gp.inverted() @ G_th
        self.D[ca] = G_th.inverted() @ G_ca
        self.D[fo] = G_ca.inverted() @ G_fo
        self.refresh()
        return self

    # ---- arms
    def arm(self, side, wrist, hand_q, pole=None):
        r = self.rig
        ua, la, ha = "upperarm_" + side, "lowerarm_" + side, "hand_" + side
        cl = "clavicle_" + side
        self.refresh()
        sh = self.H[ua]
        l1, l2 = r.len[ua], r.len[la]
        wrist = Vector(wrist)
        u = wrist - sh
        dist = u.length
        reach = l1 + l2 - 0.004
        if dist > reach:
            self.clamped.append((ua, dist - reach))
            dist = reach
        lo = abs(l1 - l2) + 0.03
        if dist < lo:
            self.clamped.append((ua, dist - lo))
            dist = lo
        u.normalize()
        wrist_eff = sh + u * dist
        a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
        h = math.sqrt(max(0.0, l1 * l1 - a * a))
        pv = Vector(pole) if pole is not None else Vector((0.0, 0.3, -1.0))
        pv = pv - u * pv.dot(u)
        if pv.length < 1e-5:
            pv = Vector((0.0, 0.3, -1.0))
        pv.normalize()
        elbow = sh + u * a + pv * h
        G_ua = r.dir[ua].rotation_difference((elbow - sh).normalized())
        G_la = r.dir[la].rotation_difference((wrist_eff - elbow).normalized())
        G_ha = hand_q.copy()
        self.D[ua] = self.G[cl].inverted() @ G_ua
        self.D[la] = G_ua.inverted() @ G_la
        self.D[ha] = G_la.inverted() @ G_ha
        self.refresh()
        return self

    # ---- weapon hold
    def hold(self, W, along_l=0.235, up_l=0.04, right_l=0.0, pole_r=None, pole_l=None,
             curls_r=None, curls_l=None):
        t = weapon_hands(self.rig, W, along_l, up_l, right_l)
        self.arm("r", t["r"][0], t["r"][1], pole_r)
        self.arm("l", t["l"][0], t["l"][1], pole_l)
        if curls_r is not None:
            self.fingers("r", curls_r)
        if curls_l is not None:
            self.fingers("l", curls_l)
        return self

    # ---- fingers
    def fingers(self, side, curls):
        r = self.rig
        for fn in FINGER_NAMES:
            ang = curls.get(fn, (0.0, 0.0, 0.0))
            axis = r.thumb_axis[side] if fn == "thumb" else r.curl_axis[side]
            for j in range(3):
                self.D["%s_0%d_%s" % (fn, j + 1, side)] = Quaternion(axis, ang[j])
        self.refresh()
        return self

    def rest_fingers(self):
        for s in ("l", "r"):
            self.fingers(s, {})
        return self

    # ---- reference arm swing (L clips: arms are masked by the U layer in game)
    def arm_ref(self, side, pitch=0.0, tuck=0.0, elbow=0.0, out=0.0):
        """Simple reference arm pose: pitch swings the whole arm fore/aft (+ =
        back), tuck brings the A-pose arm down to the side of the body, elbow
        bends the forearm forward (+ = flexed)."""
        sgn = 1.0 if side == "l" else -1.0
        # tuck turns the A-pose arm inward toward the body; out raises it sideways
        self.D["upperarm_" + side] = qx(pitch) @ qy(sgn * (tuck - out))
        self.D["lowerarm_" + side] = qx(-elbow)
        self.refresh()
        return self


# ------------------------------------------------------------------ keying / baking
def upper_bones(rig):
    out = []
    for b in rig.order:
        if b in ("clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r",
                 "hand_l", "hand_r", "neck_01", "head"):
            out.append(b)
    for s in ("l", "r"):
        for fn in FINGER_NAMES:
            for j in (1, 2, 3):
                out.append("%s_0%d_%s" % (fn, j, s))
    return out


def lower_bones(rig):
    out = ["Root", "pelvis", "spine_01", "spine_02", "spine_03"]
    for s in ("l", "r"):
        for b in ("thigh", "calf", "foot", "ball"):
            out.append("%s_%s" % (b, s))
    return out


def all_bones(rig):
    return [b for b in rig.order if b not in PALM_BONES]


def bake_action(rig, name, poses, bones, fps=30):
    """Create one Action: rotation_quaternion on every listed bone at every frame
    (LINEAR), location on Root and pelvis only. Returns the action."""
    arm = rig.arm
    act = bpy.data.actions.new(name)
    # Blender 4.5 exposes act.fcurves directly; Blender 5.x uses slotted/layered
    # actions, where the F-Curves live in a channelbag of a keyframe strip.
    if hasattr(act, "fcurves"):
        def new_fcurve(path, index, group):
            return act.fcurves.new(path, index=index, action_group=group)
    else:
        slot = act.slots.new(id_type='OBJECT', name=arm.name)
        layer = act.layers.new("Layer")
        strip = layer.strips.new(type='KEYFRAME')
        bag = strip.channelbag(slot, ensure=True)

        def new_fcurve(path, index, group):
            return bag.fcurves.new(path, index=index, group_name=group)
    n = len(poses)
    curves = {}
    for b in bones:
        for i in range(4):
            curves[(b, "rotation_quaternion", i)] = new_fcurve(
                'pose.bones["%s"].rotation_quaternion' % b, i, b)
        if b in ("Root", "pelvis"):
            for i in range(3):
                curves[(b, "location", i)] = new_fcurve(
                    'pose.bones["%s"].location' % b, i, b)
    quat_series = {}
    loc_series = {}
    prev = {}
    for b in bones:
        qs, ls = [], []
        pq = None
        for p in poses:
            if b == "Root":
                q = Quaternion((1.0, 0.0, 0.0, 0.0))
                loc = Vector((0.0, 0.0, 0.0))
            else:
                par = rig.parent[b]
                D = p.G[par].inverted() @ p.G[b]
                q = (rig.rest_inv[b] @ D.to_matrix() @ rig.rest_rot[b]).to_quaternion()
                base = p.H[par] + p.G[par] @ (rig.rest_head[b] - rig.rest_head[par])
                loc = rig.rest_inv[b] @ (p.H[b] - base)
            if pq is not None and q.dot(pq) < 0.0:
                q.negate()
            pq = q
            qs.append(q)
            ls.append(loc)
        quat_series[b] = qs
        loc_series[b] = ls
    frames = list(range(n))
    for (b, ch, i), fc in curves.items():
        src = quat_series[b] if ch == "rotation_quaternion" else loc_series[b]
        vals = []
        for f in frames:
            v = src[f][i]
            vals.extend((float(f), float(v)))
        kp = fc.keyframe_points
        kp.add(n)
        kp.foreach_set("co", vals)
        kp.foreach_set("interpolation", [1] * n)
        fc.update()
    act.use_fake_user = True
    return act


def push_nla(arm, act, name):
    ad = arm.animation_data or arm.animation_data_create()
    tr = ad.nla_tracks.new()
    tr.name = name
    st = tr.strips.new(name, 0, act)
    st.name = name
    try:
        if hasattr(st, "action_slot") and hasattr(act, "slots") and len(act.slots):
            st.action_slot = act.slots[0]
    except Exception:
        pass
    tr.mute = False
    return tr
