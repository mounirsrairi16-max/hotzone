"""HOTZONE - first-person arms (gloved hands + forearms) built from the soldier rig.

Run from the workspace root:
  tools/bin/blender -b --python friend_hotzone/docs/character/work/build_fp_arms.py -- <out.glb>

Opens rig_ready.blend, poses the two arms with the same grip frames the clips
use (GRIP_R / GRIP_L: right palm on the weapon origin, left palm 0.235 m along
the barrel and 0.04 m up), keeps only the lowerarm + hand + finger geometry of
each side, applies the pose and exports a static GLB with two nodes:
  ArmR  origin = right grip (weapon origin)
  ArmL  origin = left grip  (weapon-local (0, +0.04, -0.235))
Mesh coordinates are in the weapon model space (same convention as the weapon
GLBs: barrel -Z, up +Y, shooter right +X), so the game parent both nodes under
the first-person weapon root and places ArmL at (0, up, -along) per weapon.
"""
import bpy, os, sys, bmesh, json, struct, math
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hz_anim_core as core

argv = sys.argv[sys.argv.index("--") + 1:]
OUT_GLB = argv[0]
GRIP_Z = 1.30
ALONG_L, UP_L = 0.235, 0.04
CURLS_R_GRIP = {"thumb": (0.32, 0.36, 0.26), "index": (0.20, 0.24, 0.14),
                "middle": (1.00, 1.32, 0.72), "ring": (1.05, 1.36, 0.76), "pinky": (1.10, 1.38, 0.78)}
CURLS_L_GRIP = {"thumb": (0.32, 0.32, 0.22), "index": (0.90, 1.20, 0.65),
                "middle": (0.95, 1.25, 0.68), "ring": (0.98, 1.27, 0.70), "pinky": (1.00, 1.28, 0.70)}
POLE_R = Vector((-0.55, 0.55, -0.62))
POLE_L = Vector((0.55, 0.50, -0.66))
FINGERS = ("thumb", "index", "middle", "ring", "pinky")

bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, "rig_ready.blend"))
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
mesh = [o for o in bpy.data.objects if o.type == 'MESH' and o.parent == arm][0]
for pb in arm.pose.bones:
    pb.rotation_mode = 'QUATERNION'
rig = core.Rig(arm)

# Character faces -Y in the rig; the weapon frame points the barrel along -Y.
W = core.Weapon((0.0, 0.0, GRIP_Z), (0.0, -1.0, 0.0), (0.0, 0.0, 1.0))
pose = rig.new_pose()
pose.hold(W, along_l=ALONG_L, up_l=UP_L, pole_r=POLE_R, pole_l=POLE_L,
          curls_r=CURLS_R_GRIP, curls_l=CURLS_L_GRIP)
print("CLAMPS", pose.clamped)

# Apply the solved pose to the armature so the evaluated mesh is the held pose.
for b in rig.order:
    par = rig.parent[b]
    pb = arm.pose.bones[b]
    if par is None:
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
        continue
    D = pose.G[par].inverted() @ pose.G[b]
    pb.rotation_quaternion = (rig.rest_inv[b] @ D.to_matrix() @ rig.rest_rot[b]).to_quaternion()
    base = pose.H[par] + pose.G[par] @ (rig.rest_head[b] - rig.rest_head[par])
    pb.location = rig.rest_inv[b] @ (pose.H[b] - base)
bpy.context.view_layer.update()

# Per-vertex weight on the forearm + hand + finger bones of each side.
names = {g.index: g.name for g in mesh.vertex_groups}
w_side = {"r": [], "l": []}
for s in ("r", "l"):
    keep_bones = {"lowerarm_" + s, "hand_" + s}
    for fn in FINGERS:
        for j in (1, 2, 3):
            keep_bones.add("%s_0%d_%s" % (fn, j, s))
    for v in mesh.data.vertices:
        w = 0.0
        for g in v.groups:
            if names[g.group] in keep_bones:
                w += g.weight
        w_side[s].append(w)

dg = bpy.context.evaluated_depsgraph_get()
ev = mesh.evaluated_get(dg)
me_eval = ev.to_mesh()
print("EVAL verts", len(me_eval.vertices), "polys", len(me_eval.polygons))
assert len(me_eval.vertices) == len(mesh.data.vertices)

RZ = Matrix.Rotation(math.pi, 4, 'Z')
# grip points in rig space -> final (weapon) space
grip_r_final = RZ @ Vector((0.0, 0.0, GRIP_Z)) + Vector((0.0, 0.0, -GRIP_Z))
grip_l_rig = W.point(0.0, ALONG_L, UP_L)
grip_l_final = RZ @ grip_l_rig + Vector((0.0, 0.0, -GRIP_Z))
print("GRIPS final r=%s l=%s" % (tuple(round(v, 4) for v in grip_r_final), tuple(round(v, 4) for v in grip_l_final)))

objs = []
for s, oname, grip in (("r", "ArmR", grip_r_final), ("l", "ArmL", grip_l_final)):
    new_me = me_eval.copy()
    obj = bpy.data.objects.new(oname, new_me)
    bpy.context.scene.collection.objects.link(obj)
    ws = w_side[s]
    keep = [all(ws[vi] >= 0.55 for vi in p.vertices) for p in me_eval.polygons]
    bm = bmesh.new()
    bm.from_mesh(new_me)
    bm.faces.ensure_lookup_table()
    dele = [f for f in bm.faces if not keep[f.index]]
    bmesh.ops.delete(bm, geom=dele, context='FACES')
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context='VERTS')
    bm.to_mesh(new_me)
    bm.free()
    # keep only the materials the arm uses
    used = sorted({p.material_index for p in new_me.polygons})
    old_mats = list(new_me.materials)
    old_idx = [p.material_index for p in new_me.polygons]
    remap = {old: new for new, old in enumerate(used)}
    # clear() resets every polygon to slot 0, so remap after appending the kept slots
    new_me.materials.clear()
    for old in used:
        new_me.materials.append(old_mats[old])
    for p, old in zip(new_me.polygons, old_idx):
        p.material_index = remap[old]
    # to weapon-local coordinates: rotate 180 about Z, shift the grip to the origin
    new_me.transform(Matrix.Translation(-grip) @ RZ @ Matrix.Translation((0.0, 0.0, -GRIP_Z)))
    obj.location = grip
    obj["vgroups"] = None
    xs = [v.co.x for v in new_me.vertices]
    ys = [v.co.y for v in new_me.vertices]
    zs = [v.co.z for v in new_me.vertices]
    print("ARM %s verts=%d polys=%d mats=%s bounds x[%.3f, %.3f] y[%.3f, %.3f] z[%.3f, %.3f] origin=%s"
          % (oname, len(new_me.vertices), len(new_me.polygons), [m.name for m in new_me.materials],
             min(xs), max(xs), min(ys), max(ys), min(zs), max(zs), tuple(round(v, 4) for v in grip)))
    objs.append(obj)
ev.to_mesh_clear()

# hide/delete everything else so the export holds only the two arm objects
for o in list(bpy.data.objects):
    if o not in objs:
        bpy.data.objects.remove(o, do_unlink=True)

os.makedirs(os.path.dirname(os.path.abspath(OUT_GLB)), exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in objs:
    o.select_set(True)
bpy.context.view_layer.objects.active = objs[0]
bpy.ops.export_scene.gltf(
    filepath=OUT_GLB, export_format='GLB', use_selection=True, export_apply=False, export_yup=True,
    export_texcoords=True, export_normals=True, export_tangents=False, export_materials='EXPORT',
    export_image_format='AUTO', export_skins=False, export_animations=False, export_cameras=False,
    export_lights=False, export_extras=False,
)
d = open(OUT_GLB, "rb").read()
l, = struct.unpack('<I', d[12:16])
j = json.loads(d[20:20 + l])
print("GLB %s bytes=%d nodes=%s meshes=%d materials=%s images=%d" % (
    OUT_GLB, len(d), [n.get("name") for n in j["nodes"]], len(j["meshes"]),
    [m.get("name") for m in j.get("materials", [])], len(j.get("images", []))))
print("DONE")
