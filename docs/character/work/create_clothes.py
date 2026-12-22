"""HOTZONE — stage 2: build the military uniform on the MPFB 2 character and fit it with MakeClothes.

Run (from projects/hotzone/docs/character/work):
  tools/bin/blender -b stage1_base.blend --python create_clothes.py

What it does:
  1. Builds every garment from the character's own body surface (inflated along the normals with
     fold/wrinkle fields, cut to shape, solidified where thickness matters) plus modelled details
     (plate carrier with straps/cummerbund/pouches, helmet with rails/shroud/chinstrap, laced boots
     with a footprint sole, tight tactical gloves, knee pads, belt).
  2. Each garment becomes an MPFB MakeClothes asset: validated with ClothesService.mesh_is_valid_as_clothes,
     matched to the basemesh (ClothesService.create_mhclo_from_clothes_matching) and written as
     .mhclo + .obj (so the same uniform can be re-fitted to any other MPFB body later).
  3. Sets up rigging with interpolated weights (ClothesService.set_up_rigging), saves stage2_uniform.blend.
"""
import bpy, bmesh, math, os, sys, time, uuid
from mathutils import Vector, Euler, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
WS = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(WS, "tools", "blender"))
import hz_common as C

CH_OUT = os.path.join(HERE, "clothes")
TEX_OUT = os.path.join(HERE, "tex")
os.makedirs(CH_OUT, exist_ok=True)

import addon_utils
addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.clothesservice import ClothesService
from bl_ext.user_default.mpfb.services.locationservice import LocationService
from bl_ext.user_default.mpfb.services.objectservice import ObjectService
from bl_ext.user_default.mpfb.entities.meshcrossref import MeshCrossRef

t0 = time.time()
base = bpy.data.objects["HZ_Soldier"]
rig = bpy.data.objects["HZ_Soldier.rig"]
scene = bpy.context.scene

# ------------------------------------------------------------------ materials
def make_mat(name, tex, color=(0.5, 0.5, 0.5), rough=0.86, metal=0.0, tile=0.5, nrm=None, nstrength=1.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    if tex:
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(TEX_OUT, tex))
        nt.links.new(n.outputs["Color"], b.inputs["Base Color"])
    else:
        b.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    if nrm:
        ni = nt.nodes.new("ShaderNodeTexImage")
        ni.image = bpy.data.images.load(os.path.join(TEX_OUT, nrm))
        ni.image.colorspace_settings.name = 'Non-Color'
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = nstrength
        nt.links.new(ni.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    m["tile"] = float(tile)
    return m


M_OLIVE = make_mat("HZ_Uniform_OliveFabric", "fabric_olive.png", tile=0.40, rough=0.86, nrm="fabric_olive_n.png")
M_CAMO = make_mat("HZ_Uniform_CamoFabric", "camo.png", tile=0.52, rough=0.86, nrm="camo_n.png")
M_CAMO_HELMET = make_mat("HZ_Uniform_CamoHelmet", "camo.png", tile=0.32, rough=0.86, nrm="camo_n.png")
M_TAN = make_mat("HZ_Uniform_TanFabric", "fabric_tan.png", tile=0.34, rough=0.84, nrm="fabric_tan_n.png")
M_BLACK = make_mat("HZ_Uniform_BlackFabric", "fabric_black.png", tile=0.22, rough=0.78, nrm="fabric_black_n.png")
M_OD = make_mat("HZ_Uniform_DarkOliveFabric", "fabric_od.png", tile=0.28, rough=0.85, nrm="fabric_od_n.png")
M_BOOT = make_mat("HZ_Uniform_BootLeather", "leather_boot.png", tile=0.26, rough=0.62, nrm="leather_boot_n.png")
M_LACE = make_mat("HZ_Uniform_Lace", "fabric_black.png", tile=0.08, rough=0.70)
M_RUBBER = make_mat("HZ_Uniform_Rubber", "rubber_black.png", tile=0.14, rough=0.60, nrm="rubber_black_n.png")
M_METAL = make_mat("HZ_Uniform_DarkMetal", None, color=(0.045, 0.047, 0.05), rough=0.38, metal=0.9, tile=0.2)

# ------------------------------------------------------------------ body reference helpers
dg = bpy.context.evaluated_depsgraph_get()
_ev = base.evaluated_get(dg)
_body_me = bpy.data.meshes.new_from_object(_ev)
BODY = [v.co.copy() for v in _body_me.vertices]
bpy.data.meshes.remove(_body_me)
print("BODY evaluated verts", len(BODY))

ARM_PTS = {
    1: [Vector((0.193, -0.019, 1.523)), Vector((0.386, -0.028, 1.304)), Vector((0.520, -0.222, 1.174)), Vector((0.585, -0.350, 1.075))],
    -1: [Vector((-0.193, -0.019, 1.523)), Vector((-0.386, -0.028, 1.304)), Vector((-0.520, -0.222, 1.174)), Vector((-0.585, -0.350, 1.075))],
}
NECK_C = Vector((0.0, -0.032))


def arm_param(p):
    """(param 0..3 along shoulder->elbow->wrist->fingertips, distance to that polyline)."""
    best = (9.0, 0.0)
    for pts in ARM_PTS.values():
        for i in range(3):
            a, b = pts[i], pts[i + 1]
            ab = b - a
            t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
            d = (a + ab * t - p).length
            if d < best[0]:
                best = (d, i + t)
    return best[1], best[0]


def front_y(x, z, r=0.06, default=-0.12):
    ys = [p.y for p in BODY if abs(p.x - x) < r and abs(p.z - z) < r]
    return min(ys) if ys else default


def back_y(x, z, r=0.06, default=0.08):
    ys = [p.y for p in BODY if abs(p.x - x) < r and abs(p.z - z) < r]
    return max(ys) if ys else default


def torso_side(sgn, y, z, r=0.05, default=0.15):
    """Half width of the torso (arms excluded) near (y, z)."""
    xs = [abs(p.x) for p in BODY if p.x * sgn > 0 and abs(p.y - y) < r and abs(p.z - z) < r and arm_param(p)[1] > 0.17]
    return max(xs) if xs else default


def lerp_tab(z, table):
    """Piecewise-linear lookup. table = [(z, value), ...] sorted ascending by z."""
    if z <= table[0][0]:
        return table[0][1]
    for (z0, v0), (z1, v1) in zip(table, table[1:]):
        if z <= z1:
            return v0 + (v1 - v0) * (z - z0) / (z1 - z0)
    return table[-1][1]


def in_neck(co, rx=0.071, ry=0.066):
    return co.z > 1.57 and (co.x / rx) ** 2 + ((co.y - NECK_C.y) / ry) ** 2 < 1.0


_BODY_GRID = {}
for _p in BODY:
    _BODY_GRID.setdefault((int(math.floor(_p.x / 0.04)), int(math.floor(_p.y / 0.04)), int(math.floor(_p.z / 0.04))), []).append(_p)


def near_body(co, dmax=0.17):
    """True when a body vertex is within dmax of co (grid accelerated)."""
    gx, gy, gz = int(math.floor(co.x / 0.04)), int(math.floor(co.y / 0.04)), int(math.floor(co.z / 0.04))
    r = int(dmax / 0.04) + 1
    d2 = dmax * dmax
    for ix in range(gx - r, gx + r + 1):
        for iy in range(gy - r, gy + r + 1):
            for iz in range(gz - r, gz + r + 1):
                for p in _BODY_GRID.get((ix, iy, iz), ()):
                    if (p.x - co.x) ** 2 + (p.y - co.y) ** 2 + (p.z - co.z) ** 2 <= d2:
                        return True
    return False


def off_hands(co):
    """True for torso/leg geometry (not the forearms/hands that sit at hip height in the A-pose)."""
    prm, d = arm_param(co)
    return d > 0.13 or prm < 1.4


def gauss(x, c, w):
    d = (x - c) / w
    return math.exp(-d * d)


def vnoise(co, s=1.0):
    """Cheap smooth pseudo-noise in [-1, 1]."""
    return 0.5 * (math.sin(co.x * 37.1 * s + 1.3) * math.sin(co.y * 31.7 * s + 0.7)
                  + math.sin(co.z * 41.3 * s + 2.1) * math.sin(co.x * 23.9 * s + 0.4))


# ------------------------------------------------------------------ mesh helpers
def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def decimate_to(ob, target):
    cur = tris(ob)
    if cur <= target * 1.03:
        return
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    mod = ob.modifiers.new("HZD", 'DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = target / cur
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)


def body_bmesh():
    dg2 = bpy.context.evaluated_depsgraph_get()
    ev = base.evaluated_get(dg2)
    me = bpy.data.meshes.new_from_object(ev)
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    return bm


def clear_deform(bm):
    """Drop the basemesh deform weights copied with the body surface (they would leave stale group indices)."""
    dl = bm.verts.layers.deform.active
    if dl:
        for v in bm.verts:
            v[dl].clear()


def set_mat(ob, mat):
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    return ob


def shell(name, keep, cuts=(), inflate=None, smooth=(1, 0.45), subdiv=0, sub_smooth=0.6, solidify=0.0,
          decimate=None, mat=None):
    """Garment piece grown from the body surface: keep -> plane cuts -> subdivide -> inflate -> solidify."""
    bm = body_bmesh()
    clear_deform(bm)
    kill = [v for v in bm.verts if not keep(v.co.copy())]
    if kill:
        bmesh.ops.delete(bm, geom=kill, context='VERTS')
    bm.normal_update()
    for co, no, clear_outer, clear_inner in cuts:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0008, plane_co=Vector(co), plane_no=Vector(no),
                               clear_outer=clear_outer, clear_inner=clear_inner)
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context='VERTS')
    if not bm.verts:
        bm.free()
        raise RuntimeError("empty shell " + name)
    bm.normal_update()
    if subdiv:
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=subdiv, use_grid_fill=True, smooth=sub_smooth)
        bm.normal_update()
    if inflate:
        moves = []
        for v in bm.verts:
            co = v.co.copy()
            n = v.normal.copy()
            moves.append((v, n * inflate(co, n)))
        for v, d in moves:
            v.co += d
    if smooth and smooth[0] > 0:
        bmesh.ops.smooth_vert(bm, verts=bm.verts[:], factor=smooth[1], use_axis_x=True, use_axis_y=True, use_axis_z=True)
    if solidify:
        add_thickness(bm, abs(solidify))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    if mat is not None:
        set_mat(ob, mat)
    if decimate:
        decimate_to(ob, decimate)
    return ob


def add_thickness(bm, t):
    """Close an open shell into a solid: inner copy offset along -normal + rim quads along boundary edges."""
    bm.normal_update()
    src_v = list(bm.verts)
    src_f = list(bm.faces)
    # snapshot the open boundary before adding anything (inner faces create new open edges)
    bnd = [(e.verts[0], e.verts[1], e.link_faces[0].material_index) for e in bm.edges if len(e.link_faces) == 1]
    inner = {}
    for v in src_v:
        n = v.normal.copy()
        if n.length < 0.5:
            n = Vector((0, 0, 1))
        inner[v] = bm.verts.new(v.co - n.normalized() * t)
    for f in src_f:
        try:
            nf = bm.faces.new([inner[v] for v in reversed(f.verts)])
            nf.material_index = f.material_index
            nf.smooth = f.smooth
        except ValueError:
            pass
    for v0, v1, mi in bnd:
        try:
            rf = bm.faces.new([v0, v1, inner[v1], inner[v0]])
        except ValueError:
            rf = bm.faces.new([v1, v0, inner[v0], inner[v1]])
        rf.material_index = mi
        rf.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])


def _new_obj(bm, name, mat, smooth=True):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for f in bm.faces:
        f.smooth = smooth
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    if mat is not None:
        set_mat(ob, mat)
    return ob


def icosphere(name, center, radius, scale, mat, subdiv=3, keep=None):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    for v in bm.verts:
        v.co.x *= scale[0]
        v.co.y *= scale[1]
        v.co.z *= scale[2]
        v.co += Vector(center)
    if keep is not None:
        kill = [v for v in bm.verts if not keep(v.co.copy())]
        if kill:
            bmesh.ops.delete(bm, geom=kill, context='VERTS')
    return _new_obj(bm, name, mat, True)


def rod(name, p1, p2, r, mat, verts=8, r2=None):
    p1, p2 = Vector(p1), Vector(p2)
    d = p2 - p1
    return C.cyl(name, (p1 + p2) * 0.5, r, d.length, mat, axis='Z', verts=verts, radius2=r2,
                 rot=d.to_track_quat('Z', 'Y').to_euler(), smooth=True)


# ---- profiles + sweeps (straps, webbing, cords, laces) ----
def rect(w, t, r=0.0, k=2):
    """Rounded rectangle profile as (side, out) offsets."""
    if r <= 0:
        return [(-w / 2, -t / 2), (w / 2, -t / 2), (w / 2, t / 2), (-w / 2, t / 2)]
    pts = []
    hw, ht = w / 2 - r, t / 2 - r
    for (cx, cy, a0) in [(hw, ht, 0), (-hw, ht, 90), (-hw, -ht, 180), (hw, -ht, 270)]:
        for i in range(k + 1):
            a = math.radians(a0 + 90.0 * i / k)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def circle(r, sides=8):
    return [(r * math.cos(2 * math.pi * i / sides), r * math.sin(2 * math.pi * i / sides)) for i in range(sides)]


def sweep(name, path, normals, profile, mat, closed=False, caps=True, smooth=True):
    """Loft a closed 2D profile (side, out) along a path with outward normals."""
    bm = bmesh.new()
    P = [Vector(p) for p in path]
    N = [Vector(n).normalized() for n in normals]
    m = len(P)
    rings = []
    for i in range(m):
        if closed:
            t = P[(i + 1) % m] - P[(i - 1) % m]
        else:
            t = P[min(i + 1, m - 1)] - P[max(i - 1, 0)]
        t.normalize()
        side = t.cross(N[i])
        if side.length < 1e-6:
            side = Vector((1, 0, 0))
        side.normalize()
        n2 = side.cross(t).normalized()
        rings.append([bm.verts.new(P[i] + side * a + n2 * b) for a, b in profile])
    k = len(profile)
    for i in range(m if closed else m - 1):
        r0, r1 = rings[i], rings[(i + 1) % m]
        for j in range(k):
            j2 = (j + 1) % k
            try:
                bm.faces.new([r0[j], r0[j2], r1[j2], r1[j]])
            except ValueError:
                pass
    if not closed and caps:
        try:
            bm.faces.new(rings[0][::-1])
        except ValueError:
            pass
        try:
            bm.faces.new(rings[-1])
        except ValueError:
            pass
    return _new_obj(bm, name, mat, smooth)


def pt_normals(P, closed=False):
    """Parallel-transport normals along a polyline (for round tubes)."""
    m = len(P)
    T = []
    for i in range(m):
        t = (P[(i + 1) % m] - P[(i - 1) % m]) if closed else (P[min(i + 1, m - 1)] - P[max(i - 1, 0)])
        T.append(t.normalized())
    n = T[0].cross(Vector((0, 0, 1)))
    if n.length < 1e-4:
        n = T[0].cross(Vector((0, 1, 0)))
    n.normalize()
    N = []
    for i in range(m):
        if i > 0:
            n = n - T[i] * n.dot(T[i])
            if n.length < 1e-5:
                n = T[i].cross(Vector((0, 1, 0)))
            n.normalize()
        N.append(n.copy())
    return N


def tube(name, path, r, mat, sides=8, closed=False, smooth=True):
    P = [Vector(p) for p in path]
    return sweep(name, P, pt_normals(P, closed), circle(r, sides), mat, closed=closed, caps=not closed, smooth=smooth)


def ribbon(name, path, normals, width, thick, mat, r=0.0):
    return sweep(name, path, normals, rect(width, thick, r, 2 if r > 0 else 0), mat)


def loft(rings, name, mat, closed=False, cap_start=True, cap_end=True, smooth=True):
    """Loft through a list of closed rings (each a list of points)."""
    bm = bmesh.new()
    rr = [[bm.verts.new(Vector(p)) for p in ring] for ring in rings]
    k = len(rr[0])
    m = len(rr)
    for i in range(m if closed else m - 1):
        r0, r1 = rr[i], rr[(i + 1) % m]
        for j in range(k):
            j2 = (j + 1) % k
            try:
                bm.faces.new([r0[j], r0[j2], r1[j2], r1[j]])
            except ValueError:
                pass
    if not closed:
        if cap_start:
            bm.faces.new(rr[0][::-1])
        if cap_end:
            bm.faces.new(rr[-1])
    return _new_obj(bm, name, mat, smooth)


def ering(cx, cy, z, rx, ry, n=20):
    return [Vector((cx + rx * math.cos(2 * math.pi * i / n), cy + ry * math.sin(2 * math.pi * i / n), z)) for i in range(n)]


# ------------------------------------------------------------------ finalize + MakeClothes export
def _boundary_loops(bm):
    """Return list of edge-lists, one per open boundary loop."""
    unused = set(e for e in bm.edges if len(e.link_faces) == 1)
    loops = []
    while unused:
        start = next(iter(unused))
        loop = [start]
        unused.discard(start)
        cur_v = start.verts[1]
        prev_e = start
        guard = 0
        while guard < 10000:
            guard += 1
            cand = [ee for ee in cur_v.link_edges if ee is not prev_e and len(ee.link_faces) == 1 and ee in unused]
            if not cand:
                break
            nxt = cand[0]
            if nxt is start:
                break
            loop.append(nxt)
            unused.discard(nxt)
            cur_v = nxt.verts[0] if nxt.verts[1] == cur_v else nxt.verts[1]
            prev_e = nxt
        loops.append(loop)
    return loops


def finalize(objs, name, group="helper-tights", cap_small=False):
    ob = C.join([o for o in objs if o is not None], name)
    me = ob.data
    tiles = [(s.material.get("tile", 0.5) if s.material else 0.5) for s in ob.material_slots]
    bm = bmesh.new()
    bm.from_mesh(me)
    clear_deform(bm)
    # safety net: drop any geometry that is not close to the body (bad offsets / decimation spikes)
    far = [v for v in bm.verts if not near_body(v.co)]
    if far:
        print("CLEAN %s: removing %d far vertices" % (name, len(far)))
        bmesh.ops.delete(bm, geom=far, context='VERTS')
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:])
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context='VERTS')
    if cap_small:
        small_edges = []
        for loop in _boundary_loops(bm):
            if 3 <= len(loop) <= 16:
                small_edges.extend(loop)
        if small_edges:
            try:
                bmesh.ops.holes_fill(bm, edges=small_edges, sides=0)
                print("CAP %s: filled %d small boundary loops" % (name, len(small_edges)))
            except Exception as exc:
                print("CAP %s: failed %s" % (name, exc))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    uvl = bm.loops.layers.uv.verify()
    for f in bm.faces:
        f.normal_update()
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        tile = tiles[f.material_index] if f.material_index < len(tiles) else 0.5
        for l in f.loops:
            c = l.vert.co
            if ax == 0:
                u, v = c.y, c.z
            elif ax == 1:
                u, v = c.x, c.z
            else:
                u, v = c.x, c.y
            l[uvl].uv = (u / tile, v / tile)
    uv_name = uvl.name
    bm.to_mesh(me)
    bm.free()
    for lyr in list(me.uv_layers):
        if lyr.name != uv_name:
            me.uv_layers.remove(lyr)
    me.uv_layers[0].name = "UVMap"
    me.uv_layers[0].active = True
    me.uv_layers[0].active_render = True
    for g in list(ob.vertex_groups):
        ob.vertex_groups.remove(g)
    vg = ob.vertex_groups.new(name=group)
    vg.add(list(range(len(me.vertices))), 1.0, 'REPLACE')
    return ob


def export_and_rig(ob, name):
    """Validate as MPFB clothes, write .mhclo + .obj (MakeClothes), then rig with interpolated weights."""
    me = ob.data
    report = ClothesService.mesh_is_valid_as_clothes(ob, base)
    ok = report["all_checks_ok"]
    print("CHECK %-12s ok=%s verts=%d tris=%d issues=%s" % (name, ok, len(me.vertices), len(me.polygons), report["warnings"]))
    if not ok:
        raise RuntimeError("clothes check failed for %s: %s" % (name, report))
    props = {
        "name": name, "author": "HOTZONE project", "license": "CC0",
        "description": "HOTZONE military uniform piece, original procedural model (built on the MPFB basemesh)",
        "homepage": "", "uuid": str(uuid.uuid4()),
    }
    mhclo = ClothesService.create_mhclo_from_clothes_matching(base, ob, properties_dict=props, delete_group=None, allow_exact=True)
    path = os.path.join(CH_OUT, name + ".mhclo")
    mhclo.write_mhclo(path, reference_scale=ClothesService.get_reference_scale(base), also_export_obj=True)
    ClothesService.set_up_rigging(base, ob, rig, mhclo, interpolate_weights=True, import_subrig=False, import_weights=False)
    bone_names = {b.name for b in rig.data.bones}
    unweighted = 0
    for v in me.vertices:
        if not any(ob.vertex_groups[g.group].name in bone_names and g.weight > 0.01 for g in v.groups):
            unweighted += 1
    print("EXPORTED", name, "->", os.path.basename(path), "unweighted", unweighted, "t=%.1f" % (time.time() - t0))
    if unweighted:
        raise RuntimeError("unweighted vertices in " + name)
    return mhclo


# make sure the basemesh xref cache exists (fast MakeClothes matching)
cache_dir = LocationService.get_user_cache("basemesh_xref")
if not os.path.exists(cache_dir):
    os.makedirs(cache_dir, exist_ok=True)
    MeshCrossRef(base, after_modifiers=False, build_faces_by_group_reference=True, cache_dir=cache_dir, write_cache=True, read_cache=False)
    print("XREF cache built t=%.1f" % (time.time() - t0))
else:
    print("XREF cache present", cache_dir)

garments = []   # (object, name)

# ================================================================== 1. COMBAT SHIRT
def shirt_keep(co):
    if co.z < 1.005 or co.z > 1.66:
        return False
    prm, d = arm_param(co)
    if prm > 1.38 and d < 0.16:
        r = 0.135 if prm < 0.80 else 0.112
        if d > r:
            return False
    if in_neck(co):
        return False
    return True


def shirt_offset(co, n):
    prm, d = arm_param(co)
    v = 0.016
    if co.z < 1.11:
        v += 0.014 * (1.11 - co.z) / 0.105          # bloused hem over the belt
    if co.z > 1.52:
        v += 0.004
    if prm > 1.45 and d < 0.135:                     # sleeve tapers into the cuff
        v -= 0.008 * min(1.0, (prm - 1.45) / 0.40)
    if prm > 0.30 and d < 0.135 and co.z > 1.0:      # sleeve (upper arm, elbow, forearm, cuff)
        s = prm * 0.281                               # approx arc length in metres
        g = gauss(prm, 1.00, 0.20) + 0.75 * gauss(prm, 0.42, 0.15) + 0.70 * gauss(prm, 1.72, 0.11)
        ph = 2.2 * vnoise(co) + 1.0
        f = math.sin(2 * math.pi * s / 0.062 + ph) + 0.24 * math.sin(2 * math.pi * s / 0.031 + 1.7 * ph)
        v += 0.0105 * g * f
    else:                                             # torso
        g = gauss(co.z, 1.085, 0.055)                 # bunching above the belt
        v += 0.0100 * g * math.sin(2 * math.pi * co.z / 0.058 + 1.8 * vnoise(co))
        g = gauss(abs(co.x), 0.12, 0.055) * gauss(co.z, 1.30, 0.11)   # diagonal pulls from the armpits
        v += 0.0075 * g * math.sin(2 * math.pi * (0.9 * abs(co.x) + co.z) / 0.085 + 1.2 * vnoise(co))
        g = gauss(co.z, 1.20, 0.07) * gauss(abs(co.x), 0.12, 0.045)   # side folds above the belt
        v += 0.0070 * g * math.sin(2 * math.pi * co.y / 0.07 + 1.5 * vnoise(co))
        g = gauss(co.z, 1.47, 0.07) * max(0.0, -n.y)                  # chest folds between the straps
        v += 0.0050 * g * math.sin(2 * math.pi * co.x / 0.06 + 1.4 * vnoise(co))
    return max(v, 0.008)          # never sink into the body (avoids skin poking through the sleeve/elbow)


SLEEVE_A = ARM_PTS[1][1] + 0.94 * (ARM_PTS[1][2] - ARM_PTS[1][1])     # sleeve end (prm 1.94)
SLEEVE_D = (ARM_PTS[1][2] - ARM_PTS[1][1]).normalized()
shirt = shell("SH_Shirt", shirt_keep,
              cuts=[((0, 0, 1.010), (0, 0, 1), False, True),
                    ((0, 0, 1.66), (0, 0, 1), True, False),
                    (SLEEVE_A, SLEEVE_D, True, False),
                    (Vector((-SLEEVE_A.x, SLEEVE_A.y, SLEEVE_A.z)), Vector((-SLEEVE_D.x, SLEEVE_D.y, SLEEVE_D.z)), True, False)],
              inflate=shirt_offset, smooth=(1, 0.10), subdiv=1, sub_smooth=0.55, decimate=6200, mat=M_OLIVE)

sh_det = []


def collar_keep(co):
    if not (1.556 <= co.z <= 1.642):
        return False
    if co.y < -0.094 and co.z > 1.612:          # stay clear of the jaw / chin
        return False
    return (co.x / 0.105) ** 2 + ((co.y - NECK_C.y) / 0.105) ** 2 < 1.0


# snug stand collar grown from the neck base: starts under the shirt neckline, rises over the trapezius
sh_det.append(shell("SH_Collar", collar_keep, inflate=lambda co, n: 0.008 + 0.007 * max(0.0, co.z - 1.560) / 0.080,
                    smooth=(1, 0.2), solidify=0.007, decimate=520, mat=M_OLIVE))
# quarter zip down the centre front + pull
zp = [Vector((0.0, front_y(0, z, r=0.05) - shirt_offset(Vector((0, front_y(0, z, r=0.05), z)), Vector((0, -1, 0))) + 0.001, z)) for z in (1.44, 1.48, 1.52, 1.555, 1.585)]
sh_det.append(tube("SH_Zip", zp, 0.0038, M_BLACK, sides=6))
sh_det.append(C.box("SH_ZipPull", (0.0, zp[3].y - 0.006, 1.545), (0.012, 0.008, 0.026), M_METAL, bevel=0.002))
garments.append((finalize([shirt] + sh_det, "HZ_Shirt"), "HZ_Shirt"))

# ================================================================== 2. CARGO TROUSERS
TROUSER_TAB = [(0.250, 0.030), (0.30, 0.029), (0.40, 0.028), (0.52, 0.031), (0.64, 0.033), (0.90, 0.034), (1.02, 0.028), (1.10, 0.020)]


def trousers_offset(co, n):
    v = lerp_tab(co.z, TROUSER_TAB)
    xa = abs(co.x)
    g = gauss(co.z, 0.29, 0.05)                                   # bunching over the boot
    v += 0.0072 * g * math.sin(2 * math.pi * co.z / 0.055 + 1.6 * vnoise(co))
    g = gauss(co.z, 0.50, 0.08) * (0.5 + 0.5 * max(0.0, n.y))    # folds behind the knee
    v += 0.0076 * g * math.sin(2 * math.pi * co.z / 0.052 + 1.9 * vnoise(co))
    g = gauss(co.z, 0.88, 0.09)                                   # diagonal crotch / hip pulls
    v += 0.0062 * g * math.sin(2 * math.pi * (co.z + 0.55 * xa) / 0.085 + 1.3 * vnoise(co))
    g = gauss(co.z, 0.68, 0.11)                                   # long vertical drape folds
    v += 0.0046 * g * math.sin(2 * math.pi * co.y / 0.065 + 0.8 * math.sin(co.x * 30) + 1.4 * vnoise(co))
    return v


trousers = shell("SH_Trousers", lambda co: 0.24 <= co.z <= 1.15 and off_hands(co),
                 cuts=[((0, 0, 1.10), (0, 0, 1), True, False), ((0, 0, 0.250), (0, 0, 1), False, True)],
                 inflate=trousers_offset, smooth=(1, 0.10), subdiv=1, sub_smooth=0.55, decimate=6000, mat=M_CAMO)
tp = []
for sgn in (1, -1):
    ox = torso_side(sgn, -0.012, 0.67) + 0.018
    tp.append(C.box("SH_CargoPocket", (sgn * ox, -0.012, 0.668), (0.050, 0.150, 0.180), M_CAMO, bevel=0.014, seg=2))
    tp.append(C.box("SH_CargoFlap", (sgn * (ox + 0.004), -0.012, 0.752), (0.056, 0.158, 0.044), M_CAMO, bevel=0.012, seg=2))
    tp.append(C.box("SH_CargoTab", (sgn * (ox + 0.006), -0.012, 0.722), (0.012, 0.022, 0.024), M_BLACK, bevel=0.003))
garments.append((finalize([trousers] + tp, "HZ_Trousers"), "HZ_Trousers"))

# ================================================================== 3. PLATE CARRIER VEST
vp = []


def plate(front):
    ycut = 0.010 if front else -0.010
    if front:
        keep = lambda co: 1.14 <= co.z <= 1.45 and co.y < 0.04 and abs(co.x) < 0.18
        cuts = [((0, ycut, 0), (0, 1, 0), True, False)]
    else:
        keep = lambda co: 1.14 <= co.z <= 1.45 and co.y > -0.04 and abs(co.x) < 0.18
        cuts = [((0, ycut, 0), (0, -1, 0), True, False)]
    cuts += [((0, 0, 1.160), (0, 0, 1), False, True), ((0, 0, 1.430), (0, 0, 1), True, False),
             ((0.156, 0, 0), (1, 0, 0), True, False), ((-0.156, 0, 0), (-1, 0, 0), True, False)]
    return shell("SH_VestPlateF" if front else "SH_VestPlateB", keep, cuts=cuts,
                 inflate=lambda co, n: 0.030, smooth=(1, 0.3), solidify=0.020, decimate=1500, mat=M_TAN)


vp.append(plate(True))
vp.append(plate(False))
# cummerbund around the waist sides (under the plate bags)
vp.append(shell("SH_Cummerbund", lambda co: 1.160 <= co.z <= 1.318 and 0.085 <= abs(co.x) <= 0.30,
                cuts=[((0, 0, 1.160), (0, 0, 1), False, True), ((0, 0, 1.318), (0, 0, 1), True, False)],
                inflate=lambda co, n: 0.026, smooth=(1, 0.3), solidify=0.010, decimate=900, mat=M_TAN))
# shoulder straps (padded, swept over the real shoulder profile)
for sgn in (1, -1):
    x0 = 0.100
    y_c, z_c = -0.005, 1.425
    pts = [p for p in BODY if abs(p.x - sgn * x0) < 0.024 and 1.36 < p.z < 1.63 and -0.16 < p.y < 0.11]
    angs = [math.radians(88 - i * 176.0 / 18) for i in range(19)]
    rs = []
    for a in angs:
        uy, uz = -math.sin(a), math.cos(a)
        rs.append(max(((p.y - y_c) * uy + (p.z - z_c) * uz) for p in pts))
    for _ in range(2):
        rs = [(rs[max(0, i - 1)] + 2 * rs[i] + rs[min(len(rs) - 1, i + 1)]) / 4 for i in range(len(rs))]
    path, nrms = [], []
    for a, r in zip(angs, rs):
        u = Vector((0, -math.sin(a), math.cos(a)))
        path.append(Vector((sgn * x0, y_c, z_c)) + u * (r + 0.034))
        nrms.append(u)
    vp.append(ribbon("SH_VestStrap", path, nrms, 0.064, 0.026, M_TAN, r=0.010))

# sternum strap + buckle
fy = front_y(0, 1.405) - 0.044
vp.append(C.box("SH_Sternum", (0.0, fy, 1.405), (0.20, 0.009, 0.024), M_TAN, bevel=0.003))
vp.append(C.box("SH_SternumBuckle", (0.0, fy - 0.006, 1.405), (0.032, 0.014, 0.034), M_RUBBER, bevel=0.004))

# cummerbund side webbing + side-release buckles
for sgn in (1, -1):
    sx = torso_side(sgn, -0.01, 1.24) + 0.029
    for z in (1.190, 1.230, 1.270):
        vp.append(C.box("SH_SideWeb", (sgn * sx, -0.010, z), (0.009, 0.150, 0.020), M_TAN, bevel=0.003))
    vp.append(C.box("SH_SideBuckle", (sgn * (sx + 0.004), -0.030, 1.240), (0.018, 0.048, 0.062), M_RUBBER, bevel=0.006))

# three magazine pouches (front, lower)
for px in (-0.090, 0.0, 0.090):
    y0 = front_y(px, 1.245) - 0.048
    vp.append(C.box("SH_MagPouch", (px, y0, 1.248), (0.080, 0.052, 0.130), M_TAN, bevel=0.013, seg=2))
    vp.append(C.box("SH_MagFlap", (px, y0 - 0.002, 1.306), (0.086, 0.058, 0.040), M_TAN, bevel=0.011, seg=2))
    cord = [(px + 0.022, y0 - 0.027, 1.294), (px + 0.022, y0 - 0.031, 1.258), (px + 0.010, y0 - 0.033, 1.236),
            (px - 0.010, y0 - 0.033, 1.236), (px - 0.022, y0 - 0.031, 1.258), (px - 0.022, y0 - 0.027, 1.294)]
    vp.append(tube("SH_MagCord", cord, 0.0042, M_RUBBER, sides=6))
    vp.append(C.box("SH_MagTab", (px, y0 - 0.033, 1.224), (0.018, 0.008, 0.036), M_RUBBER, bevel=0.003))

# admin pouch (right chest)
ax_, az_ = -0.085, 1.360
ay_ = front_y(ax_, az_) - 0.044
vp.append(C.box("SH_AdminPouch", (ax_, ay_, az_), (0.118, 0.030, 0.062), M_TAN, bevel=0.011, seg=2))
vp.append(tube("SH_AdminZip", [(ax_ - 0.050, ay_ - 0.014, az_ + 0.022), (ax_ + 0.050, ay_ - 0.014, az_ + 0.022)], 0.003, M_RUBBER, sides=6))
vp.append(C.box("SH_AdminPull", (ax_ + 0.030, ay_ - 0.017, az_ + 0.012), (0.012, 0.006, 0.022), M_RUBBER, bevel=0.002))

# radio pouch + radio + antenna (left chest)
rx = 0.098
ry = front_y(rx, 1.370) - 0.050
vp.append(C.box("SH_RadioPouch", (rx, ry, 1.362), (0.064, 0.044, 0.105), M_TAN, bevel=0.011, seg=2))
vp.append(C.box("SH_RadioPouchFlap", (rx, ry - 0.001, 1.408), (0.068, 0.048, 0.022), M_TAN, bevel=0.008, seg=2))
vp.append(C.box("SH_Radio", (rx, ry - 0.008, 1.393), (0.048, 0.034, 0.078), M_RUBBER, bevel=0.006))
vp.append(C.cyl("SH_RadioKnob", (rx + 0.014, ry - 0.012, 1.438), 0.0085, 0.014, M_RUBBER, axis='Z', verts=10))
vp.append(tube("SH_Antenna", [(rx + 0.008, ry - 0.010, 1.440), (rx + 0.012, ry - 0.004, 1.520), (rx + 0.016, ry + 0.004, 1.612)], 0.0048, M_RUBBER, sides=6))

# MOLLE webbing on the back + vertical bars, and one row on the front plate bottom
for z in (1.186, 1.228, 1.270, 1.312, 1.354, 1.396):
    vp.append(C.box("SH_MolleBack", (0.0, back_y(0, z) + 0.033, z), (0.280, 0.010, 0.020), M_TAN, bevel=0.003))
for x in (-0.108, -0.036, 0.036, 0.108):
    vp.append(C.box("SH_MolleBackV", (x, back_y(x, 1.29) + 0.039, 1.291), (0.012, 0.008, 0.250), M_TAN, bevel=0.003))
vp.append(C.box("SH_MolleFrontLow", (0.0, front_y(0, 1.172) - 0.036, 1.172), (0.290, 0.009, 0.018), M_TAN, bevel=0.003))
# drag handle on the back
by = back_y(0, 1.43) + 0.034
vp.append(tube("SH_DragHandle", [(-0.045, by, 1.418), (-0.045, by + 0.004, 1.462), (0.045, by + 0.004, 1.462), (0.045, by, 1.418)], 0.0075, M_TAN, sides=8))
garments.append((finalize(vp, "HZ_Vest"), "HZ_Vest"))

# ================================================================== 4. HELMET + HEADSET
hp = []
HC = Vector((0.0, -0.024, 1.834))
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.132)
for v in bm.verts:
    v.co.x *= 1.02
    v.co.y *= 1.14
    v.co.z *= 0.98
    v.co += HC
bm.normal_update()
# clean rim: horizontal cut at the ears + sloped brow plane
for co, no in [((0, 0, 0), (0, 0, 1)), ((0, -0.165, 1.800), (0, 0.38, 0.92))]:
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0008, plane_co=Vector((0, 0, 1.738)) if co == (0, 0, 0) else Vector(co),
                           plane_no=Vector(no), clear_outer=False, clear_inner=True)
bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.012)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
hp.append(_new_obj(bm, "SH_HelmetDome", M_CAMO_HELMET, True))
hp.append(C.box("SH_NVGMount", (0.0, -0.169, 1.850), (0.050, 0.030, 0.058), M_RUBBER, bevel=0.008, seg=2))
hp.append(C.box("SH_NVGPlate", (0.0, -0.180, 1.866), (0.030, 0.012, 0.024), M_METAL, bevel=0.004))
for sgn in (1, -1):
    hp.append(C.box("SH_HelmetRail", (sgn * 0.131, -0.035, 1.800), (0.020, 0.115, 0.030), M_RUBBER, bevel=0.006, seg=2))
    for yy in (-0.070, -0.025):
        hp.append(C.box("SH_RailSlot", (sgn * 0.141, yy, 1.800), (0.006, 0.028, 0.012), M_METAL, bevel=0.002))
hp.append(C.box("SH_HelmetRear", (0.0, 0.116, 1.785), (0.100, 0.036, 0.060), M_TAN, bevel=0.012, seg=2))

# chin strap: thin webbing that hugs the cheeks and closes under the jaw (no chin cup)
for sgn in (1, -1):
    cpath = []
    for (cx, cz) in [(0.089, 1.742), (0.088, 1.722), (0.082, 1.700), (0.070, 1.678), (0.054, 1.660), (0.036, 1.646), (0.018, 1.638), (0.0, 1.636)]:
        yy = front_y(sgn * cx, cz, r=0.018, default=-0.05) - 0.0025
        cpath.append(Vector((sgn * cx, yy, cz)))
    cn = [Vector((sgn * 0.55, -0.82, 0.12)).normalized() for _ in cpath]
    hp.append(ribbon("SH_ChinStrap", cpath, cn, 0.010, 0.0022, M_BLACK))
# small buckle on the left cheek strap
bx, bz = 0.0835, 1.708
hp.append(C.box("SH_ChinBuckle", (bx, front_y(bx, bz, r=0.018) - 0.007, bz), (0.010, 0.008, 0.020), M_METAL, bevel=0.002))

# headset ear cups + slim boom mic with a small windscreen
for sgn in (1, -1):
    hp.append(C.cyl("SH_EarCup", (sgn * 0.102, -0.030, 1.722), 0.041, 0.034, M_RUBBER, axis='X', verts=20, bevel=0.007))
    hp.append(C.cyl("SH_EarCupPad", (sgn * 0.085, -0.030, 1.722), 0.044, 0.012, M_BLACK, axis='X', verts=20))
hp.append(tube("SH_MicBoom", [(0.100, -0.062, 1.704), (0.080, -0.120, 1.680), (0.056, -0.170, 1.668), (0.042, -0.186, 1.666)], 0.0032, M_RUBBER, sides=6))
hp.append(tube("SH_MicTip", [(0.042, -0.186, 1.666), (0.030, -0.194, 1.665), (0.020, -0.198, 1.664)], 0.0068, M_RUBBER, sides=10))
garments.append((finalize(hp, "HZ_Helmet"), "HZ_Helmet"))

# ================================================================== 5. COMBAT BOOTS
bp = []
# The boot is built from a parametric "last" (shoe form) measured on the body's own foot and
# ankle (probe_foot.py): superellipse cross-sections lofted toe->heel form the foot, a lofted
# ellipse stack forms the shaft. Both are fused with a voxel remesh into ONE watertight leather
# shell, so the bare toes can never show. The rubber sole lofts the same footprint outline, so
# it always follows the boot instead of sticking out around it.
BOOT_ZB = 0.024          # cross-section base (hidden inside the sole)
BOOT_P = 2.15            # superellipse exponent, top half (2 = ellipse, higher = fuller toe box)
BOOT_PB = 3.6            # lower half: boxier, so full-width leather covers the foot at the sole line
# station tables (ascending y = heel -> toe): centre x (+X foot), half width, top height
BOOT_CX = [(-0.2530, 0.1800), (-0.2460, 0.1810), (-0.2250, 0.1850), (-0.1950, 0.1935), (-0.1700, 0.1962), (-0.1400, 0.1962), (-0.0800, 0.1965),
           (0.0000, 0.1960), (0.0400, 0.1935), (0.0580, 0.1920), (0.0780, 0.1905), (0.0910, 0.1900)]
BOOT_W = [(-0.2530, 0.004), (-0.2460, 0.018), (-0.2380, 0.029), (-0.2280, 0.038), (-0.2150, 0.046), (-0.1950, 0.054), (-0.1750, 0.058), (-0.1550, 0.060),
          (-0.1300, 0.0597), (-0.1050, 0.057), (-0.0800, 0.054), (-0.0550, 0.0515), (-0.0300, 0.0495), (-0.0050, 0.0485),
          (0.0200, 0.047), (0.0420, 0.0465), (0.0580, 0.0425), (0.0680, 0.035), (0.0740, 0.025), (0.0780, 0.012), (0.0830, 0.009), (0.0890, 0.006)]
BOOT_T = [(-0.2460, 0.042), (-0.2350, 0.050), (-0.2200, 0.058), (-0.2000, 0.065), (-0.1800, 0.072), (-0.1600, 0.080), (-0.1400, 0.088),
          (-0.1200, 0.095), (-0.1000, 0.101), (-0.0800, 0.107), (-0.0600, 0.114), (-0.0400, 0.120), (-0.0200, 0.123), (0.0000, 0.125),
          (0.0300, 0.126), (0.0600, 0.112), (0.0720, 0.100), (0.0780, 0.082)]
# shaft rings around the ankle: (z, centre x, centre y, radius x, radius y) — body ankle + clearance
SHAFT = [(0.030, 0.196, -0.002, 0.036, 0.066), (0.055, 0.196, -0.001, 0.038, 0.070), (0.080, 0.196, 0.000, 0.040, 0.066),
         (0.100, 0.197, 0.000, 0.044, 0.060), (0.125, 0.197, 0.001, 0.042, 0.054), (0.150, 0.196, 0.001, 0.040, 0.050),
         (0.185, 0.194, 0.001, 0.041, 0.049), (0.220, 0.190, 0.002, 0.046, 0.052), (0.260, 0.186, 0.002, 0.052, 0.056),
         (0.295, 0.183, 0.002, 0.058, 0.060)]
SHAFT_ZTOP = 0.295


def shaft_at(z):
    z = max(SHAFT[0][0], min(SHAFT_ZTOP, z))
    return tuple(lerp_tab(z, [(r[0], r[k]) for r in SHAFT]) for k in (1, 2, 3, 4))


def boot_pt(sgn, y, a, grow=0.0):
    """Point on the boot last at station y, angle a (superellipse, rounder top, boxier base)."""
    cx = sgn * lerp_tab(y, BOOT_CX)
    w = max(0.004, lerp_tab(y, BOOT_W) + grow)
    t = lerp_tab(y, BOOT_T) + grow
    zc, hz = 0.5 * (BOOT_ZB + t), 0.5 * (t - BOOT_ZB)
    c, s = math.cos(a), math.sin(a)
    p = BOOT_P if s >= 0.0 else BOOT_PB
    return Vector((cx + w * math.copysign(abs(c) ** (2.0 / p), c), y,
                   zc + hz * math.copysign(abs(s) ** (2.0 / p), s)))


def boot_section(sgn, y, grow=0.0, n=30, a0=0.0, a1=2.0 * math.pi):
    """One closed cross-section ring of the boot last at station y."""
    return [boot_pt(sgn, y, a0 + (a1 - a0) * i / n, grow) for i in range(n)]


def fuse_shell(name, objs, voxel, mat, passes=2, fac=0.5, target=None):
    """Voxel-fuse overlapping closed parts into one watertight, smoothly blended shell."""
    ob = C.join(objs, name)
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    mod = ob.modifiers.new("HZ_Vox", 'REMESH')
    mod.mode = 'VOXEL'
    mod.voxel_size = voxel
    mod.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for _ in range(passes):
        bmesh.ops.smooth_vert(bm, verts=bm.verts[:], factor=fac, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(ob.data)
    bm.free()
    set_mat(ob, mat)
    if target:
        decimate_to(ob, target)
    return ob


def loft_strip(rings, name, mat, smooth=True):
    """Loft closed rings whose first / last ring is 'left half + reversed right half' (mirror pairs).
    Caps are quad strips between each point and its mirror instead of one huge non-planar ngon,
    so the caps triangulate cleanly (no flipped triangles, no creases at the sole tips)."""
    bm = bmesh.new()
    rr = [[bm.verts.new(Vector(p)) for p in ring] for ring in rings]
    k = len(rr[0])
    h = k // 2
    m = len(rr)
    for i in range(m - 1):
        r0, r1 = rr[i], rr[i + 1]
        for j in range(k):
            j2 = (j + 1) % k
            bm.faces.new([r0[j], r0[j2], r1[j2], r1[j]])
    for r, flip in ((rr[0], True), (rr[-1], False)):
        for j in range(h - 1):
            a, b = r[j], r[j + 1]                     # left side, next point
            c, d = r[k - 1 - j], r[k - 2 - j]         # right side, mirrors of a and b
            try:
                bm.faces.new([a, c, d, b] if flip else [a, b, d, c])
            except ValueError:
                pass
    return _new_obj(bm, name, mat, smooth)


def boot_toe_cap(sgn, grow=0.0024, y0=-0.248, y1=-0.158, curve=0.052):
    """Closed solid hugging the toe of the boot last (raised toe cap); voxel-fused into the upper,
    so it has no open rims — the rear edge becomes a soft stitched seam, the tip blends into the toe."""
    rings = []
    for i in range(10):
        f = i / 9.0
        ring = []
        for j in range(30):
            a = 2.0 * math.pi * j / 30.0
            ye = y1 + curve * max(0.0, math.sin(a) - 0.35)
            ring.append(boot_pt(sgn, y0 + (ye - y0) * f, a, grow))
        rings.append(ring)
    return loft(rings, "SH_ToeCap", M_BOOT)


for sgn in (1, -1):
    # --- leather upper: foot last (toe -> heel) + ankle shaft, voxel-fused into one shell
    foot = loft([boot_section(sgn, -0.246 + 0.324 * i / 33.0) for i in range(34)], "SH_BootFoot", M_BOOT)
    shaft = loft([ering(sgn * shaft_at(z)[0], shaft_at(z)[1], z, shaft_at(z)[2], shaft_at(z)[3], 28)
                  for z in (0.030, 0.055, 0.080, 0.100, 0.125, 0.150, 0.175, 0.200, 0.230, 0.260, 0.280, SHAFT_ZTOP)],
                 "SH_BootShaft", M_BOOT)
    bp.append(fuse_shell("SH_BootUpper", [foot, shaft, boot_toe_cap(sgn)], 0.0032, M_BOOT, passes=3, fac=0.55, target=3600))
    # --- rubber sole: ONE closed loft (outsole cap on the ground, stepped midsole, bevelled top edge).
    # Outline = the upper's own footprint + 5.8 mm; toe and heel close with angle-sampled elliptical
    # arcs, so the curvature is spread over evenly turning faces (no crease at the heel).
    def hull_w(y):
        return lerp_tab(y, BOOT_W) + 0.0058

    toe_R, toe_r, heel_R, heel_r = hull_w(-0.2460), 0.0086, hull_w(0.0780), 0.0128
    # footprint outline, heel tip -> toe tip: (y, half width, tip weight, tip direction).
    # The tip weight pulls the top rings back at the toe / heel tips, so the sole edge is rounded.
    prof = [(0.0780 + heel_r * math.cos(math.radians(t)), heel_R * math.sin(math.radians(t)), math.cos(math.radians(t)), -1.0) for t in (9, 19, 30, 42, 54, 66, 78)]
    prof += [(-0.2460 + 0.324 * i / 26.0, hull_w(-0.2460 + 0.324 * i / 26.0), 0.0, 0.0) for i in range(26, -1, -1)]
    prof += [(-0.2460 - toe_r * math.cos(math.radians(t)), toe_R * math.sin(math.radians(t)), math.cos(math.radians(t)), 1.0) for t in (78, 62, 46, 30, 15, 5)]

    def sole_ring(zfun, grow):
        def p(y, hw, wt, dr, side):
            z = zfun(y)
            yy = y + dr * wt * 0.0060 * (max(0.0, z) / 0.034) ** 2
            return Vector((sgn * lerp_tab(y, BOOT_CX) + side * max(0.0006, hw + grow), yy, z))
        return [p(y, hw, wt, dr, -1.0) for y, hw, wt, dr in prof] + [p(y, hw, wt, dr, 1.0) for y, hw, wt, dr in prof[::-1]]

    def toe_spring(y, h):
        t = max(0.0, min(1.0, (-0.185 - y) / 0.068))
        return h * t * t

    bp.append(loft_strip([sole_ring(lambda y: toe_spring(y, 0.006), -0.0030),
                          sole_ring(lambda y: 0.010 + toe_spring(y, 0.005), -0.0022),
                          sole_ring(lambda y: 0.013 + toe_spring(y, 0.003), 0.0005),
                          sole_ring(lambda y: 0.021 + toe_spring(y, 0.0015), 0.0005),
                          sole_ring(lambda y: 0.030, -0.0015), sole_ring(lambda y: 0.034, -0.0040)], "SH_Sole", M_RUBBER, smooth=True))
    # --- back seam (raised stitch line on the rear of the shaft)
    seam = []
    for z in (0.105, 0.130, 0.155, 0.185, 0.215, 0.245, 0.270, SHAFT_ZTOP):
        cx, cy, rx, ry = shaft_at(z)
        seam.append(Vector((sgn * cx, cy + ry + 0.0012, z)))
    bp.append(tube("SH_ShaftSeam", seam, 0.0022, M_BOOT, sides=5))
    # --- padded collar
    cx, cy, rx, ry = shaft_at(SHAFT_ZTOP)
    bp.append(tube("SH_BootCollar", ering(sgn * cx, cy, SHAFT_ZTOP, rx + 0.002, ry + 0.002, 24), 0.0085, M_BLACK, sides=8, closed=True))
    # --- tongue
    tpath = []
    for z in (0.108, 0.130, 0.155, 0.180, 0.208, 0.238, 0.265, 0.288, 0.300):
        cx, cy, rx, ry = shaft_at(z)
        tpath.append(Vector((sgn * cx, cy - ry - 0.0025, z)))
    bp.append(ribbon("SH_Tongue", tpath, [Vector((0, -1, 0.10)).normalized() for _ in tpath], 0.042, 0.007, M_BOOT, r=0.003))
    # --- eyelets + criss-cross laces
    rows = [0.125, 0.150, 0.175, 0.200, 0.225, 0.248]
    pts_lr = []
    for z in rows:
        cx, cy, rx, ry = shaft_at(z)
        pair = []
        for dx in (-0.0235, 0.0235):
            xx = sgn * cx + dx
            yy = cy - ry * math.sqrt(max(0.0, 1.0 - (dx / rx) ** 2)) - 0.0020
            pair.append(Vector((xx, yy, z)))
            bp.append(C.cyl("SH_Eyelet", (xx, yy + 0.002, z), 0.0052, 0.007, M_METAL, axis='Y', verts=8))
        pts_lr.append(pair)
    def lace(a, b, bulge):
        pts = []
        for t in (0.0, 0.2, 0.4, 0.5, 0.6, 0.8, 1.0):
            p = a.lerp(b, t)
            p.y += bulge * math.sin(math.pi * t)
            pts.append(p)
        return tube("SH_Lace", pts, 0.0026, M_LACE, sides=6)

    for i in range(len(rows) - 1):
        for (a0, b0, dy) in ((pts_lr[i][0], pts_lr[i + 1][1], -0.013), (pts_lr[i][1], pts_lr[i + 1][0], -0.018)):
            bp.append(lace(a0 + Vector((0, -0.006, 0)), b0 + Vector((0, -0.006, 0)), dy))
    a, b = pts_lr[-1]
    bp.append(lace(a + Vector((0, -0.006, 0)), b + Vector((0, -0.006, 0)), -0.014))
garments.append((finalize(bp, "HZ_Boots"), "HZ_Boots"))

if os.environ.get("HZ_BOOT_ONLY"):
    # dev helper: save a boots-only scene (boot_test.blend) for a fast preview render
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "boot_test.blend"))
    print("BOOT_TEST saved t=%.1f" % (time.time() - t0))
    sys.exit(0)

# ================================================================== 6. TACTICAL GLOVES
def arm_cut(co, t, dmax=0.095, prm_lo=None, prm_hi=None):
    """True when co lies on the hand side of the plane at arm param t (per-arm, clean cuff line)."""
    prm, d = arm_param(co)
    if d > dmax:
        return False
    if prm_lo is not None and prm < prm_lo:
        return False
    if prm_hi is not None and prm > prm_hi:
        return False
    sgn = 1 if co.x > 0 else -1
    P = ARM_PTS[sgn][1] + t * (ARM_PTS[sgn][2] - ARM_PTS[sgn][1])
    D = (ARM_PTS[sgn][2] - ARM_PTS[sgn][1]).normalized()
    return (co - P).dot(D) >= 0.0


def gloves_keep(co):
    return arm_cut(co, 0.800, prm_lo=1.50, dmax=0.16)


def gloves_offset(co, n):
    prm, d = arm_param(co)
    if prm < 2.00:
        return 0.0042
    if prm < 2.48:
        return 0.0052         # reinforced knuckle/back area
    return 0.0034             # tight fingers

gloves = shell("SH_Gloves", gloves_keep, inflate=gloves_offset, smooth=(1, 0.75), subdiv=1, sub_smooth=0.6, solidify=0.0050, decimate=3600, mat=M_BLACK)
gp = [gloves]
# wrist closure strap (raised band around the wrist)
gp.append(shell("SH_GloveStrap", lambda co: arm_cut(co, 0.945, prm_lo=1.90, prm_hi=2.05) and (co - (ARM_PTS[1 if co.x > 0 else -1][1] + 0.992 * (ARM_PTS[1 if co.x > 0 else -1][2] - ARM_PTS[1 if co.x > 0 else -1][1]))).dot((ARM_PTS[1 if co.x > 0 else -1][2] - ARM_PTS[1 if co.x > 0 else -1][1]).normalized()) <= 0.0,
                inflate=lambda co, n: 0.0040, smooth=(0, 0), solidify=0.0025, decimate=260, mat=M_BLACK))
garments.append((finalize(gp, "HZ_Gloves", cap_small=True), "HZ_Gloves"))

# ================================================================== 7. KNEE PADS (smooth shields + wrap-around straps, lofted around the leg)
LEG_TAB = [(0.42, 0.166, 0.002, 0.054, 0.062), (0.45, 0.163, -0.004, 0.052, 0.060), (0.50, 0.155, -0.013, 0.047, 0.057),
           (0.55, 0.144, -0.023, 0.050, 0.060), (0.60, 0.140, -0.030, 0.052, 0.060)]


def leg_at(z):
    for (z0, cx0, cy0, rx0, ry0), (z1, cx1, cy1, rx1, ry1) in zip(LEG_TAB, LEG_TAB[1:]):
        if z <= z1:
            t = (z - z0) / (z1 - z0)
            return (cx0 + (cx1 - cx0) * t, cy0 + (cy1 - cy0) * t, rx0 + (rx1 - rx0) * t, ry0 + (ry1 - ry0) * t)
    return LEG_TAB[-1][1:]


def pad_sheet(name, sgn, levels, mat, thick, decimate, n=13, base=0.003):
    """Curved knee shield: arc sheet around the leg, thin at its border, with real thickness."""
    rings = []
    for (z, amax, extra) in levels:
        cx, cy, rx, ry = leg_at(z)
        t = lerp_tab(z, TROUSER_TAB) + base
        ring = []
        for i in range(n):
            ar = math.radians(-amax + 2 * amax * i / (n - 1.0))
            ef = extra * (max(0.0, math.cos(0.5 * math.pi * abs(ar) / math.radians(amax))) ** 0.6)
            off = t + ef
            ring.append(Vector((sgn * (cx + (rx + off) * math.sin(ar)), cy - (ry + off) * math.cos(ar), z)))
        rings.append(ring)
    ob = loft(rings, name, mat, closed=False, cap_start=False, cap_end=False)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    if sum((f.normal.y for f in bm.faces), 0.0) > 0:      # front normals must point forward (-y)
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        bm.normal_update()
    add_thickness(bm, thick)                              # thickness goes inward, underneath
    bm.to_mesh(ob.data)
    bm.free()
    decimate_to(ob, decimate)
    return ob


def leg_band(name, sgn, z, h, mat, sides=20):
    cx, cy, rx, ry = leg_at(z)
    off = lerp_tab(z, TROUSER_TAB) + 0.009
    path, nrm = [], []
    for i in range(sides):
        a = 2 * math.pi * i / sides
        n = Vector((ry * math.sin(a), -rx * math.cos(a), 0)).normalized()
        path.append(Vector((sgn * (cx + (rx + off) * math.sin(a)), cy - (ry + off) * math.cos(a), z)))
        nrm.append(Vector((sgn * n.x, n.y, 0)))
    return sweep(name, path, nrm, rect(h, 0.007, 0.002, 1), mat, closed=True)


kp = []
for sgn in (1, -1):
    kp.append(pad_sheet("SH_KneePad", sgn, [(0.456, 42, 0.000), (0.466, 66, 0.004), (0.484, 80, 0.007), (0.512, 84, 0.008),
                                             (0.538, 80, 0.007), (0.556, 66, 0.004), (0.566, 42, 0.000)], M_OD, 0.008, 220))
    kp.append(pad_sheet("SH_KneeCap", sgn, [(0.484, 40, 0.004), (0.494, 54, 0.007), (0.512, 58, 0.008), (0.530, 54, 0.007),
                                            (0.540, 40, 0.004)], M_RUBBER, 0.006, 110, n=9, base=0.011))
    kp.append(leg_band("SH_KneeStrapL", sgn, 0.468, 0.024, M_BLACK))
    kp.append(leg_band("SH_KneeStrapU", sgn, 0.554, 0.024, M_BLACK))
garments.append((finalize(kp, "HZ_KneePads"), "HZ_KneePads"))

# ================================================================== 8. TACTICAL BELT
belt = shell("SH_Belt", lambda co: 1.045 <= co.z <= 1.093 and off_hands(co),
             cuts=[((0, 0, 1.045), (0, 0, 1), False, True), ((0, 0, 1.093), (0, 0, 1), True, False)],
             inflate=lambda co, n: 0.038, smooth=(1, 0.3), solidify=0.006, decimate=700, mat=M_BLACK)
blp = [belt]
fy = front_y(0, 1.069) - 0.046
blp.append(C.box("SH_BeltBuckle", (0.0, fy, 1.069), (0.060, 0.016, 0.046), M_METAL, bevel=0.006, seg=2))
blp.append(C.box("SH_BeltBuckleIn", (0.0, fy - 0.007, 1.069), (0.034, 0.008, 0.028), M_RUBBER, bevel=0.004))
for sgn in (1, -1):
    px = sgn * 0.135
    yaw = sgn * math.radians(22)
    py = front_y(px, 1.069, r=0.05) - 0.022
    blp.append(C.box("SH_BeltPouch", (px, py, 1.066), (0.064, 0.042, 0.082), M_TAN, bevel=0.012, seg=2, rot=(0, 0, yaw)))
    blp.append(C.box("SH_BeltPouchFlap", (px - sgn * 0.002, py - 0.003, 1.100), (0.068, 0.046, 0.024), M_TAN, bevel=0.009, seg=2, rot=(0, 0, yaw)))
    # belt keepers
    kx = sgn * 0.052
    blp.append(C.box("SH_BeltKeeper", (kx, front_y(kx, 1.069, r=0.03) - 0.040, 1.069), (0.016, 0.010, 0.056), M_BLACK, bevel=0.003))
garments.append((finalize(blp, "HZ_Belt"), "HZ_Belt"))

# ================================================================== export (MakeClothes) + rig
for ob, name in garments:
    print("GARMENT %-12s verts=%d tris=%d" % (name, len(ob.data.vertices), tris(ob)))
for ob, name in garments:
    export_and_rig(ob, name)

# tidy names and save
for ob, name in garments:
    ob.name = name
    ob.data.name = name

out = os.path.join(HERE, "stage2_uniform.blend")
bpy.ops.wm.save_as_mainfile(filepath=out)
tot_v = sum(len(o.data.vertices) for o, _ in garments)
tot_t = sum(len(o.data.polygons) for o, _ in garments)
print("SAVED", out, "garments", len(garments), "cloth verts", tot_v, "cloth tris", tot_t, "t=%.1f" % (time.time() - t0))
