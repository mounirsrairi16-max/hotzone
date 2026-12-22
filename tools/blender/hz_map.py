"""HOTZONE map-building kit for Blender. Everything is authored in Blender
coordinates: X = Godot X, Y = -Godot Z (map "north"), Z = up. Blue team
spawns on -X. Colliding geometry is joined into "<map>_<group>-col" objects
(Godot's glTF importer turns "-col" nodes into static trimesh bodies on the
world layer); decoration goes to non-colliding objects. Spawn points are
empties "spawn_blue_N" / "spawn_red_N".
"""
import math, random
import bpy, bmesh
from mathutils import Vector, Matrix, Euler
import hz_common as C
from hz_common import box, cyl, sphere, prism, plane_poly, join, empty, export_glb

COLL_GROUPS = ("Ground", "Walls", "Props")


class MapBuilder:
    def __init__(self, mid):
        C.reset()
        self.mid = mid
        self.groups = {}
        self._spawn_n = {}

    # ---- low-level
    def add(self, group, ob):
        self.groups.setdefault(group, []).append(ob)
        return ob

    def box(self, group, cx, cy, z0, w, d, h, mat, bevel=0.0, rot=None, smooth=False):
        """Box with its BOTTOM at z0 (rotated about its centre)."""
        return self.add(group, box(self.mid + "_b", (cx, cy, z0 + h * 0.5), (w, d, h), mat, bevel, 1, rot, smooth))

    def cbox(self, group, c, s, mat, bevel=0.0, rot=None, smooth=False):
        return self.add(group, box(self.mid + "_b", c, s, mat, bevel, 1, rot, smooth))

    def cyl(self, group, cx, cy, z0, r, h, mat, r2=None, verts=16, bevel=0.0):
        return self.add(group, cyl(self.mid + "_c", (cx, cy, z0 + h * 0.5), r, h, mat, 'Z', verts, r2, bevel))

    def ccyl(self, group, c, r, depth, mat, axis='Y', r2=None, verts=16, bevel=0.0):
        return self.add(group, cyl(self.mid + "_c", c, r, depth, mat, axis, verts, r2, bevel))

    def sphere(self, group, c, r, mat, scale=(1, 1, 1), subdiv=2):
        return self.add(group, sphere(self.mid + "_s", c, r, mat, subdiv, scale))

    def prism(self, group, profile, extrude, origin, mat, axis='X', bevel=0.0):
        return self.add(group, prism(self.mid + "_p", profile, extrude, origin, mat, axis, False, False, bevel))

    def quad(self, group, pts, mat):
        return self.add(group, plane_poly(self.mid + "_q", pts, mat))

    def spawn(self, team, gx, gz, yaw_deg=0.0):
        """Spawn point in Godot coords (gx, gz) and yaw (deg, 0 = -Z)."""
        empty("spawn_%s_%d" % (team, self._spawn_n.get(team, 0)), (gx, -gz, 0.0), math.radians(yaw_deg))
        self._spawn_n[team] = self._spawn_n.get(team, 0) + 1

    # ---- composite props
    def wall(self, group, x0, y0, x1, y1, z0, h, thick, mat, openings=(), bevel=0.0):
        """Straight wall from (x0,y0) to (x1,y1) with rectangular openings
        given as (start_along_wall, width, z_bottom_relative, z_top_relative)."""
        dx, dy = x1 - x0, y1 - y0
        L = math.hypot(dx, dy)
        ang = math.atan2(dy, dx)
        ux, uy = dx / L, dy / L
        ops = sorted(openings)

        def seg(a, b, zb, zt):
            if b - a < 0.02 or zt - zb < 0.02:
                return
            mx = x0 + ux * (a + b) * 0.5
            my = y0 + uy * (a + b) * 0.5
            self.cbox(group, (mx, my, z0 + (zb + zt) * 0.5), (b - a, thick, zt - zb), mat, bevel, rot=(0, 0, ang))

        cur = 0.0
        for (s, w, zb, zt) in ops:
            seg(cur, s, 0, h)
            seg(s, s + w, 0, zb)
            seg(s, s + w, zt, h)
            cur = s + w
        seg(cur, L, 0, h)

    def room(self, group, cx, cy, w, d, h, wall_mat, floor_mat=None, roof_mat=None, thick=0.3,
             doors=(), windows=(), roof=True, floor=True, wall_h=None):
        """Rectangular building. doors/windows are (side, offset_from_centre, width[, sill, head])
        with side in 'N','S','E','W' (N = +Y wall)."""
        wall_h = wall_h or h
        if floor:
            self.box(group, cx, cy, 0.0, w + 0.5, d + 0.5, 0.12, floor_mat or wall_mat)
        x0, x1 = cx - w * 0.5, cx + w * 0.5
        y0, y1 = cy - d * 0.5, cy + d * 0.5
        for side, (a, b) in (("S", ((x0, y0), (x1, y0))), ("N", ((x1, y1), (x0, y1))),
                             ("W", ((x0, y1), (x0, y0))), ("E", ((x1, y0), (x1, y1)))):
            L = math.hypot(b[0] - a[0], b[1] - a[1])
            ops = []
            for dd in doors:
                if dd[0] == side:
                    off = dd[1] + L * 0.5
                    wd = dd[2] if len(dd) > 2 else 1.6
                    hh = dd[3] if len(dd) > 3 else 2.25
                    ops.append((off - wd * 0.5, wd, 0.0, hh - 0.0))
            for ww in windows:
                if ww[0] == side:
                    off = ww[1] + L * 0.5
                    wd = ww[2] if len(ww) > 2 else 1.4
                    sill = ww[3] if len(ww) > 3 else 1.05
                    head = ww[4] if len(ww) > 4 else 2.05
                    ops.append((off - wd * 0.5, wd, sill, head))
            self.wall(group, a[0], a[1], b[0], b[1], 0.0, wall_h, thick, wall_mat, ops)
        if roof:
            self.box("Details" if group == "Details" else group, cx, cy, wall_h, w + 0.7, d + 0.7, 0.22, roof_mat or wall_mat)
            # parapet
            for (sx, sy, sw, sd) in ((0, d * 0.5 + 0.25, w + 0.7, 0.16), (0, -d * 0.5 - 0.25, w + 0.7, 0.16),
                                     (w * 0.5 + 0.25, 0, 0.16, d + 0.7), (-w * 0.5 - 0.25, 0, 0.16, d + 0.7)):
                self.box(group, cx + sx, cy + sy, wall_h + 0.22, sw, sd, 0.42, roof_mat or wall_mat)

    def ramp(self, group, start, end, width, mat, thick=0.3):
        """Solid ramp from ground at `start` (x,y) to top at `end` (x,y,z_top)."""
        x0, y0 = start
        x1, y1, zt = end
        if abs(x1 - x0) >= abs(y1 - y0):
            self.prism(group, [(x0, 0.0), (x1, 0.0), (x1, zt)], width, (0, (y0 + y1) * 0.5, 0), mat, axis='Y')
        else:
            self.prism(group, [(y0, 0.0), (y1, 0.0), (y1, zt)], width, ((x0 + x1) * 0.5, 0, 0), mat, axis='X')

    def container(self, group, cx, cy, z0, L, W, H, mat, rotz=0.0, detail_mat=None):
        ang = math.radians(rotz)
        ca, sa = math.cos(ang), math.sin(ang)
        def P(lx, ly, lz):
            return (cx + lx * ca - ly * sa, cy + lx * sa + ly * ca, z0 + lz)
        self.cbox(group, P(0, 0, H * 0.5), (L - 0.12, W - 0.08, H - 0.1), mat, 0.03, rot=(0, 0, ang))
        frame = detail_mat or mat
        for sgn in (-1, 1):
            for i in range(int(L / 0.28)):
                lx = -L * 0.5 + 0.2 + i * 0.28
                if lx > L * 0.5 - 0.2:
                    break
                self.cbox("Details", P(lx, sgn * (W * 0.5 - 0.02), H * 0.5), (0.10, 0.06, H - 0.2), mat, 0.02, rot=(0, 0, ang))
        # corner posts, top/bottom rails, door bars at both ends
        for sx in (-1, 1):
            for sy in (-1, 1):
                self.cbox("Details", P(sx * (L * 0.5 - 0.06), sy * (W * 0.5 - 0.05), H * 0.5), (0.14, 0.14, H), frame, 0.02, rot=(0, 0, ang))
            for sy in (-0.12, 0.12):
                self.cbox("Details", P(sx * (L * 0.5 + 0.005), sy, H * 0.5), (0.04, 0.035, H - 0.12), frame, 0.008, rot=(0, 0, ang))
            self.cbox("Details", P(sx * (L * 0.5 + 0.02), -W * 0.32, H * 0.5), (0.03, 0.04, 0.22), frame, 0.008, rot=(0, 0, ang))

    def barrier(self, group, cx, cy, rotz=0.0, L=2.4, mat=None, h=0.95):
        prof = [(-0.30, 0.0), (0.30, 0.0), (0.17, 0.28), (0.085, h), (-0.085, h), (-0.17, 0.28)]
        ang = rotz
        ca, sa = math.cos(ang), math.sin(ang)
        self.prism(group, prof, L, (0, 0, 0), mat, axis='Y')
        ob = self.groups[group][-1]
        ob.data.transform(Matrix.Translation((cx, cy, 0)) @ Matrix.Rotation(ang + math.pi * 0.5, 4, 'Z'))

    def crate(self, group, cx, cy, z0, s, mat, rotz=0.0, trim_mat=None, h=None):
        h = h or s
        ang = rotz
        self.box(group, cx, cy, z0, s, s, h, mat, 0.04, rot=(0, 0, ang))
        tm = trim_mat or mat
        ca, sa = math.cos(ang), math.sin(ang)
        for lz in (0.06, h - 0.08):
            self.cbox("Details", (cx, cy, z0 + lz), (s + 0.03, s + 0.03, 0.08), tm, 0.01, rot=(0, 0, ang))
        for sgn in (-1, 1):
            self.cbox("Details", (cx - sa * sgn * (s * 0.5 + 0.01), cy + ca * sgn * (s * 0.5 + 0.01), z0 + h * 0.5), (0.06, 0.035, h), tm, 0.01, rot=(0, 0, ang))

    def barrel(self, group, cx, cy, z0, mat, r=0.29, h=0.88):
        self.cyl(group, cx, cy, z0, r, h, mat, verts=18)
        for lz in (0.02, h * 0.33, h * 0.66, h - 0.04):
            self.cyl("Details", cx, cy, z0 + lz, r + 0.018, 0.035, mat, verts=18)

    def sandbags(self, group, x0, y0, x1, y1, layers, mat, rot_off=0.0):
        """Stack of sandbag rows between two ground points."""
        dx, dy = x1 - x0, y1 - y0
        L = math.hypot(dx, dy)
        ang = math.atan2(dy, dx)
        bag_l, bag_h, bag_w = 0.62, 0.24, 0.34
        n = max(1, int(L / (bag_l * 0.92)))
        for k in range(layers):
            off = (k % 2) * bag_l * 0.45
            for i in range(n):
                t = (i + 0.5) / n
                lx = -L * 0.5 + off + t * (L - off) if off < L else -L * 0.5 + t * L
                bx = (x0 + x1) * 0.5 + math.cos(ang) * lx - math.sin(ang) * rot_off
                by = (y0 + y1) * 0.5 + math.sin(ang) * lx + math.cos(ang) * rot_off
                self.cbox(group, (bx, by, bag_h * 0.5 + k * bag_h * 0.92), (bag_l * (0.9 + 0.15 * ((i * 7 + k * 3) % 5) / 4.0), bag_w, bag_h),
                          mat, 0.085, rot=(0.0, 0.0, ang + 0.06 * ((i + k) % 3 - 1)))

    def rock(self, group, cx, cy, z0, sx, sy, sz, mat, seed=1, subdiv=2, rotz=0.0, flat=True):
        rnd = random.Random(seed)
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
        for v in bm.verts:
            n = 1.0 + rnd.uniform(-0.28, 0.28)
            v.co.x *= sx * n * (1.0 + 0.15 * math.sin(v.co.z * 2.3 + seed))
            v.co.y *= sy * n
            v.co.z *= sz * (1.0 + rnd.uniform(-0.15, 0.15))
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Euler((0, 0, rotz)).to_matrix())
        bmesh.ops.translate(bm, verts=bm.verts, vec=(cx, cy, z0 + sz * 0.72))
        tile = float(mat.get("tile", 3.0))
        ob = C._finish(bm, self.mid + "_rock", mat, tile, smooth=not flat, uv=True, coll=False)
        return self.add(group, ob)

    def pine(self, group, cx, cy, z0, s, mat_trunk, mat_leaf, seed=1):
        self.cyl(group, cx, cy, z0, 0.16 * s, 3.2 * s, mat_trunk, r2=0.10 * s, verts=10)
        for i, (zz, rr, hh) in enumerate(((2.0, 1.7, 2.6), (3.5, 1.35, 2.4), (4.8, 1.0, 2.2))):
            self.cyl(group, cx, cy, z0 + zz * s, rr * s, hh * s, mat_leaf, r2=0.04 * s, verts=9)

    def lamp(self, group, cx, cy, z0, h, mat, head_mat, rotz=0.0):
        self.cyl(group, cx, cy, z0, 0.07, h, mat, verts=10)
        self.cyl(group, cx, cy, z0, 0.16, 0.4, mat, verts=10)
        ca, sa = math.cos(rotz), math.sin(rotz)
        self.cbox("Details", (cx + ca * 0.55, cy + sa * 0.55, z0 + h), (1.2, 0.08, 0.08), mat, 0.01, rot=(0, 0, rotz))
        self.cbox("Details", (cx + ca * 1.1, cy + sa * 1.1, z0 + h - 0.06), (0.45, 0.22, 0.10), mat, 0.03, rot=(0, 0, rotz))
        self.cbox("Details", (cx + ca * 1.1, cy + sa * 1.1, z0 + h - 0.115), (0.38, 0.16, 0.02), head_mat, 0.0, rot=(0, 0, rotz))

    def car(self, group, cx, cy, z0, rotz, mat, glass_mat, tire_mat, L=4.3, W=1.8, H=1.42):
        ang = rotz
        ca, sa = math.cos(ang), math.sin(ang)
        def P(lx, ly, lz):
            return (cx + lx * ca - ly * sa, cy + lx * sa + ly * ca, z0 + lz)
        self.cbox(group, P(0, 0, 0.62), (L, W, 0.62), mat, 0.14, rot=(0, 0, ang))
        self.cbox(group, P(-0.25, 0, 1.12), (L * 0.52, W * 0.86, 0.52), mat, 0.16, rot=(0, 0, ang))
        for sgn in (-1, 1):
            self.cbox("Details", P(-0.25, sgn * (W * 0.43 + 0.005), 1.13), (L * 0.44, 0.03, 0.34), glass_mat, 0.01, rot=(0, 0, ang))
        self.cbox("Details", P(0.05 + L * 0.26 - 0.06, 0, 1.12), (0.06, W * 0.78, 0.38), glass_mat, 0.02, rot=(0, 0, ang))
        self.cbox("Details", P(-0.25 - L * 0.26, 0, 1.12), (0.06, W * 0.76, 0.34), glass_mat, 0.02, rot=(0, 0, ang))
        for sx in (-1, 1):
            for sy in (-1, 1):
                wx, wy = sx * L * 0.31, sy * (W * 0.5 - 0.08)
                self.add("Details", cyl(self.mid + "_wh", P(wx, wy, 0.34), 0.34, 0.24, tire_mat, axis='X', verts=18, bevel=0.03))
                self.add("Details", cyl(self.mid + "_wh", P(wx, wy, 0.34), 0.19, 0.26, C.mat_flat("tire_rim", (0.35, 0.36, 0.38), 0.8, 0.35), axis='X', verts=14))
        for sy in (-1, 1):
            self.cbox("Details", P(L * 0.5 + 0.01, sy * 0.6, 0.70), (0.06, 0.34, 0.14), C.mat_flat("headlight", (0.9, 0.88, 0.75), 0.1, 0.2, emission=(0.7, 0.68, 0.5)), 0.03, rot=(0, 0, ang))
            self.cbox("Details", P(-L * 0.5 - 0.01, sy * 0.6, 0.72), (0.06, 0.34, 0.12), C.mat_flat("taillight", (0.5, 0.05, 0.04), 0.1, 0.25, emission=(0.35, 0.02, 0.02)), 0.03, rot=(0, 0, ang))

    def tower(self, group, cx, cy, z0, w, h, mat_leg, mat_floor, mat_wall, mat_roof):
        hw = w * 0.5
        for sx in (-1, 1):
            for sy in (-1, 1):
                self.box(group, cx + sx * hw, cy + sy * hw, z0, 0.26, 0.26, h, mat_leg)
        # cross braces (decor)
        for sgn in (-1, 1):
            for lvl in range(0, int(h) - 1, 2):
                self.cbox("Details", (cx, cy + sgn * hw, z0 + lvl + 1.0), (w, 0.10, 0.14), mat_leg, 0.01, rot=(0, 0, 0))
                self.cbox("Details", (cx + sgn * hw, cy, z0 + lvl + 1.0), (0.10, w, 0.14), mat_leg, 0.01, rot=(0, 0, 0))
        self.box(group, cx, cy, z0 + h, w + 0.7, w + 0.7, 0.22, mat_floor)
        # parapet walls with a door on the -X side
        zt = z0 + h + 0.22
        self.wall(group, cx - hw - 0.25, cy - hw, cx - hw - 0.25, cy + hw, zt, 1.05, 0.18, mat_wall, [(hw - 0.5, 1.0, 0, 2.0)])
        self.wall(group, cx + hw + 0.25, cy - hw, cx + hw + 0.25, cy + hw, zt, 1.05, 0.18, mat_wall)
        self.wall(group, cx - hw, cy - hw - 0.25, cx + hw, cy - hw - 0.25, zt, 1.05, 0.18, mat_wall)
        self.wall(group, cx - hw, cy + hw + 0.25, cx + hw, cy + hw + 0.25, zt, 1.05, 0.18, mat_wall)
        # roof on 4 posts
        for sx in (-1, 1):
            for sy in (-1, 1):
                self.box("Details", cx + sx * hw, cy + sy * hw, zt, 0.14, 0.14, 2.25, mat_leg)
        self.box("Details", cx, cy, zt + 2.25, w + 1.3, w + 1.3, 0.14, mat_roof, rot=None)

    # ---- finish
    def finish(self, spawns_parent=True):
        root = empty(self.mid, (0, 0, 0), 0.0, 1.0)
        made = []
        for g in ("Ground", "Walls", "Props", "Details", "Far"):
            objs = self.groups.get(g, [])
            if not objs:
                continue
            suffix = "-col" if g in COLL_GROUPS else ""
            name = self.mid + "_" + g + suffix
            ob = join(objs, name)
            made.append(ob)
        for ob in list(bpy.data.objects):
            if ob.type == 'MESH':
                ob.parent = root
        for ob in bpy.data.objects:
            if ob.name.startswith("spawn_"):
                ob.parent = root
        for ob in made:
            print("MAP_GROUP", self.mid, ob.name, len(ob.data.polygons))
        return root
