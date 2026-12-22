"""HOTZONE — rig preparation before animating.

Run (from the workspace root):
  tools/bin/blender -b --python friend_hotzone/docs/character/work/prepare_rig.py -- <in.glb> <out.glb>

  - imports the soldier GLB (backup/hotzone_soldier_orig.glb)
  - adds two weapon-bind bones: weapon_r (child of hand_r, right palm center)
    and ik_hand_l (child of hand_l, left palm center)
  - scales the whole character uniformly to TARGET_HEIGHT (1.80 m): mesh
    vertices and every rest bone, feet stay on the floor (z = 0)
  - saves docs/character/work/rig_ready.blend and exports the GLB with the
    same options as export_character.py (textures, skin, no animation clips)
  - prints a verification report
"""
import bpy, os, sys, json, struct
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
IN_GLB, OUT_GLB = argv[0], argv[1]
TARGET_HEIGHT = 1.80
HERE = os.path.dirname(os.path.abspath(__file__))
BLEND = os.path.join(HERE, "rig_ready.blend")

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=IN_GLB)

arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
mesh = [o for o in bpy.data.objects if o.type == 'MESH' and o.parent == arm][0]
# the glTF importer adds a helper "Icosphere" used as bone display shape
for o in list(bpy.data.objects):
    if o not in (arm, mesh):
        bpy.data.objects.remove(o, do_unlink=True)
print("IMPORT arm=%s (%d bones) mesh=%s (%d verts)" % (arm.name, len(arm.data.bones), mesh.name, len(mesh.data.vertices)))

# ---------------------------------------------------------------- 1. measure + scale factor
zs = [v.co.z for v in mesh.data.vertices]
zmin, zmax = min(zs), max(zs)
s = TARGET_HEIGHT / (zmax - zmin)
print("SCALE source height %.4f m -> target %.3f m, factor %.6f (zmin %.5f)" % (zmax - zmin, TARGET_HEIGHT, s, zmin))

# ---------------------------------------------------------------- 2. scale mesh data + rest bones about the world origin
mesh.data.transform(Matrix.Scale(s, 4))
for vg in list(mesh.vertex_groups):
    if vg.name not in {b.name for b in arm.data.bones}:
        mesh.vertex_groups.remove(vg)

bpy.context.view_layer.objects.active = arm
arm.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
ebs = arm.data.edit_bones
for eb in ebs:
    eb.head = eb.head * s
    eb.tail = eb.tail * s
print("SCALED %d edit bones" % len(ebs))

# ---------------------------------------------------------------- 3. add weapon-bind bones
FINGERS = ("index", "middle", "ring", "pinky")


def palm(side):
    """Grip center = 55% of the way from the wrist to the finger roots; the
    return value is (grip, direction toward the fingers)."""
    wrist = ebs["hand_" + side].head.copy()
    mcps = [ebs["%s_01_%s" % (f, side)].head for f in FINGERS if "%s_01_%s" % (f, side) in ebs]
    assert mcps, "no finger bones for side " + side
    avg = sum(mcps, Vector()) / len(mcps)
    return wrist.lerp(avg, 0.55), (avg - wrist).normalized()


for name, parent, side in (("weapon_r", "hand_r", "r"), ("ik_hand_l", "hand_l", "l")):
    if name in ebs:
        ebs.remove(ebs[name])
    grip, d = palm(side)
    eb = ebs.new(name)
    eb.head = grip
    eb.tail = grip + d * 0.08
    eb.roll = 0.0
    eb.parent = ebs[parent]
    eb.use_connect = False
    eb.use_deform = False
    print("BONE %-10s parent=%-7s head=(%.4f, %.4f, %.4f) tail=(%.4f, %.4f, %.4f)" % (name, parent, *eb.head, *eb.tail))
bpy.ops.object.mode_set(mode='OBJECT')

# ---------------------------------------------------------------- 4. verify
me = mesh.data
xs = [v.co.x for v in me.vertices]
ys = [v.co.y for v in me.vertices]
zs = [v.co.z for v in me.vertices]
tris = sum(len(p.vertices) - 2 for p in me.polygons)
print("VERIFY verts %d tris %d materials %d" % (len(me.vertices), tris, len(me.materials)))
print("VERIFY bounds x[%.3f, %.3f] y[%.3f, %.3f] z[%.3f, %.3f] height %.4f m" % (min(xs), max(xs), min(ys), max(ys), min(zs), max(zs), max(zs) - min(zs)))
print("VERIFY bones %d: %s" % (len(arm.data.bones), [b.name for b in arm.data.bones if b.name in ("Root", "pelvis", "head", "hand_l", "hand_r", "weapon_r", "ik_hand_l")]))
for bn in ("pelvis", "neck_01", "head", "weapon_r", "ik_hand_l", "foot_l", "ball_l"):
    b = arm.data.bones[bn]
    print("  bone %-10s head z %.4f  tail z %.4f  world head (%.4f, %.4f, %.4f)" % (bn, b.head_local.z, b.tail_local.z, *b.head_local))
print("VERIFY object transforms arm loc=%s scale=%s | mesh loc=%s scale=%s" % (tuple(arm.location), tuple(arm.scale), tuple(mesh.location), tuple(mesh.scale)))

# ---------------------------------------------------------------- 5. save blend + export GLB
bpy.ops.wm.save_as_mainfile(filepath=BLEND)
os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
mesh.select_set(True)
arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.gltf(
    filepath=OUT_GLB, export_format='GLB', use_selection=True, export_apply=False, export_yup=True,
    export_texcoords=True, export_normals=True, export_tangents=False, export_materials='EXPORT',
    export_image_format='AUTO', export_skins=True, export_animations=False, export_cameras=False,
    export_lights=False, export_extras=False, export_all_influences=False, export_def_bones=False,
)
print("GLB", OUT_GLB, os.path.getsize(OUT_GLB), "bytes")
print("BLEND", BLEND, os.path.getsize(BLEND), "bytes")

# ---------------------------------------------------------------- 6. GLB JSON report
d = open(OUT_GLB, "rb").read()
l, = struct.unpack('<I', d[12:16])
j = json.loads(d[20:20 + l])
print("GLBJSON nodes=%d meshes=%d prims=%d materials=%d images=%d skins=%d joints=%d animations=%d" % (
    len(j['nodes']), len(j['meshes']), len(j['meshes'][0]['primitives']), len(j.get('materials', [])),
    len(j.get('images', [])), len(j.get('skins', [])), len(j['skins'][0]['joints']), len(j.get('animations', []))))
print("GLBJSON new bones in nodes:", [n['name'] for n in j['nodes'] if n.get('name') in ('weapon_r', 'ik_hand_l')])