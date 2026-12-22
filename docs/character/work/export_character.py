"""HOTZONE — stage 3: optimize for mobile, verify, export GLB.

Run (from projects/hotzone/docs/character/work):
  tools/bin/blender -b stage2_uniform.blend --python export_character.py

  - applies the body visibility mask, drops the invisible teeth mesh
  - decimates every mesh to a phone budget (UVs kept)
  - rebuilds clean PBR materials with resized textures (JPEG cloth / skin, PNG alpha hair)
  - joins everything into one skinned mesh, exports assets/models/characters/hotzone_soldier.glb
  - prints a verification report (triangles, weights, non-manifold, degenerate faces, size)
"""
import bpy, bmesh, os, sys, time, json, shutil
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
WS = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
HOT = os.path.join(WS, "projects", "hotzone")
UD = "/workspace/homes/4cde15cc992d1f39fa5fe350/.config/blender/4.5/extensions/.user/user_default/mpfb"
TEX_WORK = os.path.join(HERE, "tex")
TEX_OUT = os.path.join(HERE, "export_tex")
OUT_DIR = os.path.join(HOT, "assets", "models", "characters")
os.makedirs(TEX_OUT, exist_ok=True)
os.makedirs(OUT_DIR, exist_ok=True)
t0 = time.time()

body = bpy.data.objects["HZ_Soldier"]
rig = bpy.data.objects["HZ_Soldier.rig"]
scene = bpy.context.scene

# ---------------------------------------------------------------- 1. helpers
def run_op(op, **kw):
    op(**kw)


def activate(ob):
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def tri_count(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


ARM_PTS = {
    1: [Vector((0.193, -0.019, 1.523)), Vector((0.386, -0.028, 1.304)), Vector((0.520, -0.222, 1.174)), Vector((0.585, -0.350, 1.075))],
    -1: [Vector((-0.193, -0.019, 1.523)), Vector((-0.386, -0.028, 1.304)), Vector((-0.520, -0.222, 1.174)), Vector((-0.585, -0.350, 1.075))],
}

def arm_param(p):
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

# ---------------------------------------------------------------- 1b. clothes weights
# The MakeClothes step left most clothing vertices bound to the pelvis (the
# default group), so the helmet, gloves, boots and gear did not follow the
# head / arms / legs when posed. Rebind every clothing vertex to the body's own
# deform weights: take the 6 nearest body vertices (full body, before the
# hands/feet are hidden below), blend their bone weights with an inverse-cube
# distance falloff (so the closest surface wins), keep the 4 strongest bones
# and normalise.
from mathutils.kdtree import KDTree

gname = {g.index: g.name for g in body.vertex_groups}
bone_names = {b.name for b in rig.data.bones}
body_v = body.data.vertices
kd = KDTree(len(body_v))
body_w = []
for i, v in enumerate(body_v):
    kd.insert(v.co, i)
    body_w.append([(gname[g.group], g.weight) for g in v.groups if g.weight > 0.001 and gname[g.group] in bone_names])
kd.balance()
clothes = [o for o in bpy.data.objects if o.type == 'MESH' and o is not body]
for ob in clothes:
    nb = len(ob.data.vertices)
    new_w = []
    for v in ob.data.vertices:
        acc = {}
        tot = 0.0
        for co, idx, dist in kd.find_n(v.co, 6):
            k = 1.0 / (max(dist, 1e-4) ** 3)
            tot += k
            for bn, w in body_w[idx]:
                acc[bn] = acc.get(bn, 0.0) + k * w
        items = sorted(acc.items(), key=lambda kv: -kv[1])[:4]
        s = sum(w for _, w in items) or 1.0
        new_w.append([(bn, w / s) for bn, w in items])
    ob.vertex_groups.clear()
    vgs = {bn: ob.vertex_groups.new(name=bn) for bn in sorted({b for infl in new_w for b, _ in infl})}
    for vi, infl in enumerate(new_w):
        for bn, w in infl:
            vgs[bn].add([vi], w, 'REPLACE')
    print("REWEIGHT %-24s %5d verts" % (ob.name, nb))

# hide body parts that are covered by gloves/boots (prevents skin peeking through openings)
me = body.data
bm = bmesh.new()
bm.from_mesh(me)
to_del = []
for v in bm.verts:
    co = v.co
    if co.z < 0.13:
        to_del.append(v)
        continue
    prm, d = arm_param(co)
    if prm > 1.6 and d < 0.16:
        to_del.append(v)
if to_del:
    bmesh.ops.delete(bm, geom=to_del, context='VERTS')
bm.to_mesh(me)
bm.free()
print("HID body verts %d -> remaining %d" % (len(to_del), len(body.data.vertices)))

# ---------------------------------------------------------------- 2. body: apply the helper mask, decimate
activate(body)
for m in list(body.modifiers):
    if m.type != 'ARMATURE':
        bpy.ops.object.modifier_apply(modifier=m.name)
print("BODY mask applied: verts", len(body.data.vertices), "tris", tri_count(body))

# drop the teeth (never visible behind closed lips)
teeth = bpy.data.objects.get("HZ_Soldier.teeth_base")
if teeth:
    bpy.data.objects.remove(teeth, do_unlink=True)

# ---------------------------------------------------------------- 3. images: resize + convert, build clean materials
def export_image(src, name, size, jpeg=True, tint=None, srgb=True):
    """Load an image, resize, optional linear tint (r,g,b multipliers), save into export_tex."""
    img = bpy.data.images.load(src, check_existing=False)
    if tuple(img.size) != (size, size):
        img.scale(size, size)
    if tint is not None:
        w, h = img.size
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(-1, 4)
        px[:, 0] *= tint[0]
        px[:, 1] *= tint[1]
        px[:, 2] *= tint[2]
        img.pixels.foreach_set(px.ravel())
        img.update()
    ext = ".jpg" if jpeg else ".png"
    out = os.path.join(TEX_OUT, name + ext)
    img.file_format = 'JPEG' if jpeg else 'PNG'
    img.filepath_raw = out
    if jpeg:
        try:
            scene.render.image_settings.quality = 86
        except Exception:
            pass
    img.save()
    print("IMG %-22s %dx%d %s %d KB" % (name, size, size, ext, os.path.getsize(out) // 1024))
    img2 = bpy.data.images.load(out, check_existing=False)
    img2.name = name
    if not srgb:
        img2.colorspace_settings.name = 'Non-Color'
    return img2


def exp_mat(name, image, rough=0.85, metallic=0.0, alpha=False, normal=None, nstrength=1.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    n = nt.nodes.new("ShaderNodeTexImage")
    n.image = image
    nt.links.new(n.outputs["Color"], b.inputs["Base Color"])
    if alpha:
        nt.links.new(n.outputs["Alpha"], b.inputs["Alpha"])
        try:
            m.blend_method = 'BLEND'
        except Exception:
            pass
    if normal is not None:
        ni = nt.nodes.new("ShaderNodeTexImage")
        ni.image = normal
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = nstrength
        nt.links.new(ni.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in b.inputs:
        b.inputs["Specular IOR Level"].default_value = 0.4
    m.use_backface_culling = True
    return m


i_skin = export_image(os.path.join(UD, "skins", "young_caucasian_male", "young_lightskinned_male_diffuse.png"), "hz_skin_diffuse", 1024, jpeg=True, tint=(1.0, 0.83, 0.72))
i_eye = export_image(os.path.join(UD, "eyes", "materials", "brownlight_eye.png"), "hz_eye_diffuse", 256, jpeg=True, tint=(0.54, 0.46, 0.41))
i_hair = export_image(os.path.join(UD, "hair", "short01", "short01_diffuse.png"), "hz_hair_diffuse", 512, jpeg=False)
i_brow = export_image(os.path.join(UD, "eyebrows", "eyebrow001", "eyebrow001.png"), "hz_eyebrow_diffuse", 256, jpeg=False)
i_lash = export_image(os.path.join(UD, "eyelashes", "eyelashes01", "eyelashes01.png"), "hz_eyelash_diffuse", 256, jpeg=False)
i_camo = export_image(os.path.join(TEX_WORK, "camo.png"), "hz_camo", 512, jpeg=True)
i_olive = export_image(os.path.join(TEX_WORK, "fabric_olive.png"), "hz_fabric_olive", 256, jpeg=True)
i_black = export_image(os.path.join(TEX_WORK, "fabric_black.png"), "hz_fabric_black", 256, jpeg=True)
i_tan = export_image(os.path.join(TEX_WORK, "fabric_tan.png"), "hz_fabric_tan", 256, jpeg=True)
i_od = export_image(os.path.join(TEX_WORK, "fabric_od.png"), "hz_fabric_od", 256, jpeg=True)
i_boot = export_image(os.path.join(TEX_WORK, "leather_boot.png"), "hz_boot_leather", 256, jpeg=True)
i_rubber = export_image(os.path.join(TEX_WORK, "rubber_black.png"), "hz_rubber", 128, jpeg=True)
# normal maps (tangent space, PNG to avoid JPEG artefacts on slopes)
i_camo_n = export_image(os.path.join(TEX_WORK, "camo_n.png"), "hz_camo_n", 256, jpeg=False, srgb=False)
i_olive_n = export_image(os.path.join(TEX_WORK, "fabric_olive_n.png"), "hz_fabric_olive_n", 128, jpeg=False, srgb=False)
i_black_n = export_image(os.path.join(TEX_WORK, "fabric_black_n.png"), "hz_fabric_black_n", 128, jpeg=False, srgb=False)
i_tan_n = export_image(os.path.join(TEX_WORK, "fabric_tan_n.png"), "hz_fabric_tan_n", 128, jpeg=False, srgb=False)
i_od_n = export_image(os.path.join(TEX_WORK, "fabric_od_n.png"), "hz_fabric_od_n", 128, jpeg=False, srgb=False)
i_boot_n = export_image(os.path.join(TEX_WORK, "leather_boot_n.png"), "hz_boot_leather_n", 128, jpeg=False, srgb=False)
i_rubber_n = export_image(os.path.join(TEX_WORK, "rubber_black_n.png"), "hz_rubber_n", 64, jpeg=False, srgb=False)

X = {
    "HZ_Soldier.body": exp_mat("HZEX_Skin", i_skin, rough=0.55),
    "HZ_Soldier.low-poly": exp_mat("HZEX_Eyes", i_eye, rough=0.38),
    "HZ_Soldier.short01": exp_mat("HZEX_Hair", i_hair, rough=0.62, alpha=True),
    "HZ_Soldier.eyebrow001": exp_mat("HZEX_Eyebrows", i_brow, rough=0.7, alpha=True),
    "HZ_Soldier.eyelashes01": exp_mat("HZEX_Eyelashes", i_lash, rough=0.7, alpha=True),
    "HZ_Uniform_OliveFabric": exp_mat("HZEX_OliveFabric", i_olive, rough=0.90, normal=i_olive_n, nstrength=0.45),
    "HZ_Uniform_CamoFabric": exp_mat("HZEX_CamoFabric", i_camo, rough=0.88, normal=i_camo_n, nstrength=0.55),
    "HZ_Uniform_CamoHelmet": exp_mat("HZEX_CamoHelmet", i_camo, rough=0.88, normal=i_camo_n, nstrength=0.55),
    "HZ_Uniform_TanFabric": exp_mat("HZEX_TanFabric", i_tan, rough=0.86, normal=i_tan_n, nstrength=0.50),
    "HZ_Uniform_BlackFabric": exp_mat("HZEX_BlackFabric", i_black, rough=0.80, normal=i_black_n, nstrength=0.40),
    "HZ_Uniform_Lace": exp_mat("HZEX_Lace", i_black, rough=0.72),
    "HZ_Uniform_DarkOliveFabric": exp_mat("HZEX_DarkOliveFabric", i_od, rough=0.87, normal=i_od_n, nstrength=0.45),
    "HZ_Uniform_BootLeather": exp_mat("HZEX_BootLeather", i_boot, rough=0.60, normal=i_boot_n),
    "HZ_Uniform_Rubber": exp_mat("HZEX_Rubber", i_rubber, rough=0.58, normal=i_rubber_n),
    "HZ_Uniform_DarkMetal": exp_mat("HZEX_DarkMetal", i_rubber, rough=0.36, metallic=0.9),
}

# ---------------------------------------------------------------- 4. decimate the clothes (body handled below)
DECIMATE = {
    "HZ_Soldier": 0.42,
}
meshes = [o for o in bpy.data.objects if o.type == 'MESH']
for ob in meshes:
    ratio = DECIMATE.get(ob.name)
    if ratio is None:
        continue
    before = tri_count(ob)
    activate(ob)
    mod = ob.modifiers.new("HZ_Decimate", 'DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    # move first so it applies on the rest-pose mesh
    try:
        bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
    except Exception:
        pass
    bpy.ops.object.modifier_apply(modifier=mod.name)
    print("DECIMATE %-22s %6d -> %6d tris (ratio %.2f)" % (ob.name, before, tri_count(ob), ratio))

# ---------------------------------------------------------------- 5. swap to clean export materials
for ob in bpy.data.objects:
    if ob.type != 'MESH' or not ob.material_slots:
        continue
    for slot in ob.material_slots:
        old = slot.material.name if slot.material else None
        new = X.get(old)
        if new:
            slot.material = new
        elif old:
            print("WARN no export material for", old, "on", ob.name)

# ---------------------------------------------------------------- 6. join everything into one skinned mesh
for ob in meshes:
    ob.select_set(False)
active = body
activate(active)
for ob in meshes:
    ob.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
soldier = bpy.context.view_layer.objects.active
soldier.name = "HZ_Soldier"
soldier.data.name = "HZ_SoldierMesh"
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# remove any leftover vertex groups that are not bones (MakeClothes helper group)
bone_names = {b.name for b in rig.data.bones}
for g in list(soldier.vertex_groups):
    if g.name not in bone_names:
        soldier.vertex_groups.remove(g)

# ---------------------------------------------------------------- 7. verification
me = soldier.data
tris = tri_count(soldier)
print("=== VERIFY ===")
print("MESH verts %d tris %d materials %d" % (len(me.vertices), tris, len(me.materials)))
print("MATERIALS", [m.name for m in me.materials])
# weights
bad_w, max_inf = 0, 0
for v in me.vertices:
    s = sum(g.weight for g in v.groups if soldier.vertex_groups[g.group].name in bone_names)
    if not v.groups or s < 0.5:
        bad_w += 1
    max_inf = max(max_inf, len(v.groups))
print("WEIGHTS unweighted %d  max influences %d" % (bad_w, max_inf))
# Clothes must follow the limb they sit on: no helmet/glove/boot vertex may be
# driven by the pelvis, and the helmet must be driven by the head.
far_pelvis, helmet_head, helmet_n = 0, 0, 0
for v in me.vertices:
    for g in v.groups:
        if soldier.vertex_groups[g.group].name == "pelvis" and g.weight > 0.5 and (v.co.z > 1.30 or v.co.z < 0.80):
            far_pelvis += 1
            break
    if v.co.z > 1.78:
        helmet_n += 1
        for g in v.groups:
            if soldier.vertex_groups[g.group].name == "head" and g.weight > 0.5:
                helmet_head += 1
                break
print("WEIGHTS far-pelvis %d  helmet-on-head %d/%d" % (far_pelvis, helmet_head, helmet_n))
# geometry checks
bm = bmesh.new()
bm.from_mesh(me)
bm.verts.ensure_lookup_table()
loose_v = sum(1 for v in bm.verts if not v.link_faces)
zero_faces = sum(1 for f in bm.faces if f.calc_area() < 1e-9)
multi_edges = sum(1 for e in bm.edges if len(e.link_faces) > 2)
boundary_edges = sum(1 for e in bm.edges if len(e.link_faces) == 1)
inconsistent = sum(1 for e in bm.edges if len(e.link_faces) == 2 and not e.is_contiguous)
bm.free()
print("GEOMETRY loose_verts %d zero_area_faces %d non_manifold_edges(>2 faces) %d open_boundary_edges %d inconsistent_normals %d"
      % (loose_v, zero_faces, multi_edges, boundary_edges, inconsistent))
# bounds
xs = [v.co.x for v in me.vertices]
ys = [v.co.y for v in me.vertices]
zs = [v.co.z for v in me.vertices]
print("BOUNDS x[%.3f, %.3f] y[%.3f, %.3f] z[%.3f, %.3f]  (height %.3f m)" % (min(xs), max(xs), min(ys), max(ys), min(zs), max(zs), max(zs) - min(zs)))
uv_ok = len(me.uv_layers) > 0
print("UV layers", [u.name for u in me.uv_layers], "ok", uv_ok)
print("OBJECTS", [(o.name, o.type) for o in bpy.data.objects])
print("IMAGES", [(i.name, tuple(i.size), i.packed_file is not None) for i in bpy.data.images if i.users > 0])

# ---------------------------------------------------------------- 8. save blend + export GLB
blend = os.path.join(HERE, "stage3_final.blend")
bpy.ops.wm.save_as_mainfile(filepath=blend)
glb = os.path.join(OUT_DIR, "hotzone_soldier.glb")
bpy.ops.object.select_all(action='DESELECT')
soldier.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(
    filepath=glb, export_format='GLB', use_selection=True, export_apply=False, export_yup=True,
    export_texcoords=True, export_normals=True, export_tangents=False, export_materials='EXPORT',
    export_image_format='AUTO', export_skins=True, export_animations=False, export_cameras=False,
    export_lights=False, export_extras=False, export_all_influences=False,
)
print("GLB", glb, os.path.getsize(glb), "bytes", "t=%.1f" % (time.time() - t0))
